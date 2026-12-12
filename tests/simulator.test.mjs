import assert from 'node:assert/strict';
import { once } from 'node:events';
import { test } from 'node:test';
import { createFetchTransport, loadApplicationLogic, request } from '../simulator/app-bridge.mjs';
import { createSimulator } from '../simulator/server.mjs';
import { linkedScene } from '../simulator/web/scene-model.mjs';

const { GreenhouseEngine, initialSnapshot, SimulatorClient } = await loadApplicationLogic();

async function setup(t) {
  const server = createSimulator();
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve())));
  const base = 'http://127.0.0.1:' + server.address().port;
  const client = new SimulatorClient(createFetchTransport(base));
  return { base, client };
}

async function select(base, scenario) {
  return JSON.parse(await request(base, '/api/scenario', 'POST', JSON.stringify({ scenario })));
}

async function status(base) {
  return JSON.parse(await request(base, '/api/state'));
}

async function custom(base, body) {
  return JSON.parse(await request(base, '/api/sample', 'POST', JSON.stringify(body)));
}

test('平台联动：五个预设场景均完整回传', async t => {
  const { base, client } = await setup(t);
  const engine = new GreenhouseEngine(() => 1800000000000);
  let snapshot = initialSnapshot();
  const cases = [
    ['sunny', { fan: true, pump: true, lamp: false }],
    ['rainy', { fan: false, pump: false, lamp: true }],
    ['threshold', { fan: true, pump: true, lamp: true }],
    ['hotWet', { fan: true, pump: false, lamp: false }],
    ['normal', { fan: false, pump: false, lamp: false }]
  ];
  const before = await status(base);
  const presets = JSON.parse(await request(base, '/api/scenarios'));
  assert.deepEqual(await status(base), before, '预览场景不应触发读取或发布');
  for (const [scenario, expected] of cases) {
    const selected = await select(base, scenario);
    assert.deepEqual(presets[scenario], { label: selected.label, reading: selected.reading });
    const sample = await client.readSample();
    assert.deepEqual(sample, selected);
    assert.equal((await status(base)).currentSampleApplied, false);
    snapshot = engine.simulate(snapshot, sample.reading, sample.label);
    assert.deepEqual(snapshot.devices, expected);
    await client.publish(sample.id, snapshot.devices);
    const platform = await status(base);
    assert.equal(platform.currentSampleApplied, true);
    assert.deepEqual(platform.lastApplied.devices, expected);
    assert.equal(platform.lastApplied.sampleId, sample.id);
  }
});

test('仿真面板：主页、脚本与样式可用，源码路径返回 404', async t => {
  const { base } = await setup(t);
  for (const [path, type, content] of [['/', 'text/html', '发布自定义采样'],
    ['/base.css', 'text/css', '.site-header'], ['/panel.css', 'text/css', '.stages'], ['/panel.mjs', 'text/javascript', '/api/state']]) {
    const response = await fetch(base + path);
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('content-type'), type + '; charset=utf-8');
    assert.ok((await response.text()).includes(content));
  }
  const hidden = await fetch(base + '/server.mjs');
  assert.equal(hidden.status, 404);
  await hidden.text();
});

test('动态温室：仿真台入口、场景页、绘制和交互模块均可访问', async t => {
  const { base } = await setup(t);
  assert.ok((await request(base, '/')).includes('href="/greenhouse/"'));
  const paths = [['/greenhouse/', 'text/html', '手动演示'], ['/greenhouse/scene.css', 'text/css', '.stage'],
    ['/greenhouse/scene.mjs', 'text/javascript', 'drawGreenhouse'],
    ['/greenhouse/scene-model.mjs', 'text/javascript', 'linkedScene'], ['/greenhouse/draw.mjs', 'text/javascript', 'growLight']];
  for (const [path, type, content] of paths) {
    const response = await fetch(base + path);
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('content-type'), type + '; charset=utf-8');
    assert.ok((await response.text()).includes(content));
  }
});

test('动态温室：首次读取、等待新轮次及历史淘汰时均显示相应的环境和设备', async t => {
  const { base, client } = await setup(t);
  const initial = linkedScene(await status(base));
  assert.equal(initial.status, '等待首次设备回传');
  assert.deepEqual(initial.devices, { fan: false, pump: false, lamp: false });

  const sunny = await select(base, 'sunny');
  const devices = { fan: true, pump: true, lamp: false };
  await client.publish(sunny.id, devices);
  const { appliedSample, ...previousServerState } = await status(base);
  assert.deepEqual(linkedScene(previousServerState).reading, sunny.reading);
  for (let index = 0; index < 12; index++) await select(base, 'rainy');
  const waiting = await status(base);
  assert.ok(waiting.rounds.every(round => round.sample.id !== sunny.id));
  const scene = linkedScene(waiting);
  assert.equal(scene.label, '晴热干燥');
  assert.deepEqual(scene.reading, sunny.reading);
  assert.deepEqual(scene.devices, devices);
  assert.match(scene.status, /阴雨低光.*待回传/);

  await client.publish(waiting.sample.id, { fan: false, pump: false, lamp: true });
  const next = linkedScene(await status(base));
  assert.equal(next.label, '阴雨低光');
  assert.deepEqual(next.reading, waiting.sample.reading);
  assert.deepEqual(next.devices, { fan: false, pump: false, lamp: true });
  assert.match(next.status, /已同步/);
});

test('自定义读数：状态查询不触发采样，回传与本轮读数关联', async t => {
  const { base, client } = await setup(t);
  const reading = { temperature: 32, humidity: 60, light: 4201 };
  const sample = await custom(base, { label: '  只触发高温  ', reading });
  assert.equal(sample.label, '只触发高温');
  const published = (await status(base)).rounds[0];
  assert.deepEqual((await status(base)).rounds[0], published);
  assert.equal(published.readAt, null);
  assert.equal(published.result, null);
  const received = await client.readSample();
  assert.deepEqual(received, sample);
  const seen = (await status(base)).rounds[0];
  assert.ok(Date.parse(seen.readAt) >= Date.parse(seen.publishedAt));
  const engine = new GreenhouseEngine();
  const staged = engine.stagePlatformSample(initialSnapshot(), received.id, received.reading, received.label);
  assert.deepEqual(staged.devices, { fan: true, pump: false, lamp: false });
  await client.publish(received.id, staged.devices);
  const delivered = (await status(base)).rounds[0];
  assert.ok(Date.parse(delivered.result.receivedAt) >= Date.parse(seen.readAt));
  assert.deepEqual(delivered.result.devices, staged.devices);
  const next = await select(base, 'normal');
  const { rounds, currentSampleApplied } = await status(base);
  assert.equal(currentSampleApplied, false);
  assert.equal(rounds[0].sample.id, next.id);
  assert.equal(rounds[0].result, null);
  assert.deepEqual(rounds[1], delivered);
});

test('自定义校验：接收上下界整数，错误请求保留原采样和轮次', async t => {
  const { base } = await setup(t);
  const low = { temperature: 0, humidity: 0, light: 0 };
  assert.equal((await custom(base, { reading: low })).label, '自定义采样');
  const high = { temperature: 60, humidity: 100, light: 10000 };
  assert.deepEqual((await custom(base, { label: '边界', reading: high })).reading, high);
  const baseline = await status(base);
  for (const invalid of [null, {}, { reading: { ...low, light: -1 } }, { reading: { ...high, temperature: 61 } },
    { reading: { ...low, humidity: 35.5 } }, { reading: { ...low, temperature: '0' } },
    { label: '长'.repeat(33), reading: low }, { label: null, reading: low }]) {
    await assert.rejects(custom(base, invalid), /HTTP 400/);
  }
  assert.deepEqual(await status(base), baseline);
});

test('轮次历史：仅保留最近 12 轮，按发布时间倒序', async t => {
  const { base } = await setup(t);
  const ids = [];
  for (let index = 0; index < 15; index++) {
    ids.unshift((await select(base, 'normal')).id);
  }
  const { rounds } = await status(base);
  assert.deepEqual(rounds.map(round => round.sample.id), ids.slice(0, 12));
});

test('采样冲突：切换场景后拒绝旧采样回传，保留最近成功结果', async t => {
  const { base, client } = await setup(t);
  const first = await select(base, 'sunny');
  const devices = { fan: true, pump: true, lamp: false };
  await client.publish(first.id, devices);
  await select(base, 'rainy');
  await assert.rejects(client.publish(first.id, { fan: false, pump: false, lamp: true }), /HTTP 409/);
  const platform = await status(base);
  assert.equal(platform.currentSampleApplied, false);
  assert.equal(platform.lastApplied.sampleId, first.id);
  assert.deepEqual(platform.lastApplied.devices, devices);
});

test('服务输入校验：拒绝未定义场景、错误设备状态及超大请求', async t => {
  const { base, client } = await setup(t);
  const sample = await client.readSample();
  await assert.rejects(select(base, 'toString'), /HTTP 400/);
  await assert.rejects(request(base, '/api/scenario', 'POST', '{'), /HTTP 400/);
  await assert.rejects(request(base, '/api/scenario', 'POST', JSON.stringify({ scenario: 'x'.repeat(2100) })), /HTTP 413/);
  await assert.rejects(client.publish(sample.id, { fan: 'on', pump: true, lamp: false }), /HTTP 400/);
  const platform = await status(base);
  assert.deepEqual(platform.sample, sample);
  assert.equal(platform.lastApplied, null);
});

test('应用输入校验：平台读数越界时终止联动', async () => {
  const client = new SimulatorClient({
    get: async () => JSON.stringify({ id: 'test', label: '越界',
      reading: { temperature: 61, humidity: 35, light: 1800 } }),
    put: async () => { throw new Error('不应回传'); }
  });
  await assert.rejects(client.readSample(), /读数格式无效/);
});
