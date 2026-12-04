import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { stripTypeScriptTypes } from 'node:module';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { after, test } from 'node:test';

const source = new URL('../entry/src/main/ets/', import.meta.url);
const temp = await mkdtemp(join(tmpdir(), 'qingyu-preferences-'));
after(async () => { await rm(temp, { recursive: true, force: true }); });

for (const path of ['domain/Models', 'domain/GreenhouseEngine', 'data/PreferencesStore']) {
  const text = await readFile(new URL(path + '.ets', source), 'utf8');
  const rewritten = text
    .replace("import { common } from '@kit.AbilityKit';", '')
    .replace("'@kit.ArkData'", "'./ArkDataMock.mjs'")
    .replace(/'\.\.\/domain\/(Models|GreenhouseEngine)'|'\.\/(Models)'/g,
      (_, domainFile, localFile) => "'./" + (domainFile ?? localFile) + ".mjs'")
    .replace('import { initialSnapshot, Snapshot }', 'import { initialSnapshot }');
  await writeFile(join(temp, path.split('/').at(-1) + '.mjs'),
    stripTypeScriptTypes(rewritten, { mode: 'transform' }));
}

await writeFile(join(temp, 'ArkDataMock.mjs'), `
export const preferences = {
  async getPreferences(context, { name }) {
    return context.open(name);
  }
};
`);

const { PreferencesStore } = await import(pathToFileURL(join(temp, 'PreferencesStore.mjs')).href);
const { GreenhouseEngine } = await import(pathToFileURL(join(temp, 'GreenhouseEngine.mjs')).href);
const { Device, initialSnapshot } = await import(pathToFileURL(join(temp, 'Models.mjs')).href);

class DiskPreferencesMock {
  constructor(file) {
    this.file = file;
    this.failNextFlush = false;
  }

  async open(name) {
    assert.equal(name, 'qingyu_greenhouse');
    let cache;
    try {
      cache = JSON.parse(await readFile(this.file, 'utf8'));
    } catch (error) {
      if (error.code !== 'ENOENT') throw error;
      cache = {};
    }
    return {
      get: async (key, fallback) => Object.hasOwn(cache, key) ? cache[key] : fallback,
      put: async (key, value) => { cache[key] = value; },
      flush: async () => {
        if (this.failNextFlush) {
          this.failNextFlush = false;
          throw new Error('模拟磁盘写入失败');
        }
        await writeFile(this.file, JSON.stringify(cache), 'utf8');
      }
    };
  }
}

test('首次读取：Preferences 文件缺失时返回默认快照', async () => {
  const preferences = new DiskPreferencesMock(join(temp, 'first-read.json'));
  assert.deepEqual(await new PreferencesStore(preferences).load(), initialSnapshot());
});

test('模拟重开：独立存储实例从磁盘读回读数、规则顺序、设备和日志', async () => {
  const file = join(temp, 'reopen.json');
  const engine = new GreenhouseEngine(() => 1800000000000);
  const store = new PreferencesStore(new DiskPreferencesMock(file));
  const baseline = await store.load();
  const sampled = engine.simulate(baseline, { temperature: 34, humidity: 28, light: 6400 }, '晴热');
  const configured = engine.enableRule(engine.moveRule(sampled, 2, -1), 2);
  const saved = engine.manual(configured, Device.Lamp, true);
  await store.save(saved);

  const reopened = new PreferencesStore(new DiskPreferencesMock(file));
  const actual = await reopened.load();
  assert.deepEqual(actual, saved);
  assert.equal(actual.reading.temperature, 34);
  assert.equal(actual.rules[0].id, 2);
  assert.equal(actual.rules[0].enabled, false);
  assert.deepEqual(actual.devices, { fan: true, pump: true, lamp: true });
  assert.ok(actual.logs.length > 0);
  assert.equal(actual.history[0].label, '晴热');
});

test('刷盘异常：返回失败，既有快照可读取，重试成功后能恢复新快照', async () => {
  const file = join(temp, 'failed-flush.json');
  const preferences = new DiskPreferencesMock(file);
  const store = new PreferencesStore(preferences);
  const engine = new GreenhouseEngine(() => 1800000000000);
  const baseline = await store.load();
  await store.save(baseline);
  const changed = engine.manual(baseline, Device.Fan, true);
  preferences.failNextFlush = true;
  await assert.rejects(store.save(changed), /存档写入失败/);
  assert.deepEqual(await store.load(), baseline);
  assert.deepEqual(await new PreferencesStore(new DiskPreferencesMock(file)).load(), baseline);
  await store.save(changed);
  assert.deepEqual(await new PreferencesStore(new DiskPreferencesMock(file)).load(), changed);
});

test('回传恢复：读回未确认的结果，确认后重开保留单条采样', async () => {
  const disk = new DiskPreferencesMock(join(temp, 'pending-delivery.json'));
  const engine = new GreenhouseEngine(() => 1800000000000);
  const store = new PreferencesStore(disk);
  const next = engine.stagePlatformSample(await store.load(), 'pending',
    { temperature: 34, humidity: 65, light: 4200 }, '高温湿润');
  await store.save(next);
  const reopened = new PreferencesStore(disk);
  const pending = await reopened.load();
  assert.deepEqual(pending.pendingDelivery, next.pendingDelivery);
  await reopened.save(engine.finishPlatformDelivery(pending));
  const completed = await new PreferencesStore(disk).load();
  assert.equal(completed.pendingDelivery, null);
  assert.deepEqual(completed.history, next.history);
  assert.equal(completed.history.length, 1);
});

test('损坏存档：读取失败并保留原文件字节', async () => {
  const file = join(temp, 'invalid-snapshot.json');
  const damaged = JSON.stringify({ snapshot: '{"version":2}' });
  await writeFile(file, damaged, 'utf8');
  await assert.rejects(new PreferencesStore(new DiskPreferencesMock(file)).load(), /快照格式无效/);
  assert.equal(await readFile(file, 'utf8'), damaged);
});
