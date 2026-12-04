import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { stripTypeScriptTypes } from 'node:module';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { after, test } from 'node:test';

const source = new URL('../entry/src/main/ets/domain/', import.meta.url);
const temp = await mkdtemp(join(tmpdir(), 'qingyu-engine-'));
after(async () => { await rm(temp, { recursive: true, force: true }); });
for (const name of ['Models', 'GreenhouseEngine']) {
  const text = await readFile(new URL(name + '.ets', source), 'utf8');
  const rewritten = text.replace("'./Models'", "'./Models.mjs'");
  await writeFile(join(temp, name + '.mjs'), stripTypeScriptTypes(rewritten, { mode: 'transform' }));
}
const { Comparison, DecisionStatus, Device, HISTORY_LIMIT, initialSnapshot, LogKind, MatchMode, Sensor, summarizeSamples } =
  await import(pathToFileURL(join(temp, 'Models.mjs')).href);
const { decodeSnapshot, GreenhouseEngine, LOG_LIMIT, RULE_LIMIT } =
  await import(pathToFileURL(join(temp, 'GreenhouseEngine.mjs')).href);

const now = 1800000000000;
const engine = new GreenhouseEngine(() => now);
const sunny = { temperature: 34, humidity: 28, light: 6400 };
const rainy = { temperature: 23, humidity: 68, light: 1100 };
const normal = { temperature: 24, humidity: 54, light: 4200 };
const fanOff = {
  name: '后备关风', sensor: Sensor.Temperature, comparison: Comparison.AtLeast,
  threshold: 30, device: Device.Fan, turnOn: false
};

test('正常：晴热开风开泵，阴雨关风关泵并补光，恢复日常后关灯', () => {
  const initial = initialSnapshot();
  const hot = engine.simulate(initial, sunny, '晴热');
  assert.deepEqual(hot.devices, { fan: true, pump: true, lamp: false });
  const wet = engine.simulate(hot, rainy, '阴雨');
  assert.deepEqual(wet.devices, { fan: false, pump: false, lamp: true });
  const final = engine.simulate(wet, normal, '日常');
  assert.deepEqual(final.devices, initial.devices);
  assert.equal(hot.logs.at(-1).kind, LogKind.Simulation);
  assert.ok(final.logs.every(log => log.at === now));
  assert.deepEqual(initial, initialSnapshot());
});

test('边界：读数等于阈值时，两种比较条件均命中', () => {
  const initial = initialSnapshot();
  const state = engine.simulate(initial, { temperature: 30, humidity: 35, light: 1800 }, '等于阈值');
  assert.deepEqual(state.devices, { fan: true, pump: true, lamp: true });
  const restore = engine.simulate(state, { temperature: 26, humidity: 50, light: 3000 }, '关闭阈值');
  assert.deepEqual(restore.devices, initial.devices);
});

test('边界：死区保持设备原状态，重复评估不增加设备切换', () => {
  const on = engine.simulate(initialSnapshot(), sunny, '晴热');
  const deadband = engine.simulate(on, { temperature: 28, humidity: 42, light: 2300 }, '死区');
  assert.deepEqual(deadband.devices, on.devices);
  const evaluated = engine.evaluate(deadband);
  assert.equal(evaluated.logs.length, deadband.logs.length + 1);
  assert.match(evaluated.logs[0].message, /切换 0 台/);
});

test('正常：同一设备命中多条规则时按顺序执行，调整规则顺序改变结果', () => {
  let state = engine.saveRule(initialSnapshot(), 0, fanOff);
  const lower = state.rules.at(-1);
  state = engine.simulate(state, sunny, '冲突');
  assert.equal(state.devices.fan, true);
  assert.match(state.logs[0].message, /跳过 1 条/);
  state = engine.moveRule(state, lower.id, -1);
  for (let i = 0; i < 5; i++) state = engine.moveRule(state, lower.id, -1);
  assert.equal(state.rules[0].id, lower.id);
  const reprioritized = engine.evaluate(state);
  assert.equal(reprioritized.devices.fan, false);
});

test('正常：禁用规则不参与联动，编辑保留禁用状态，删除生效', () => {
  const disabled = engine.enableRule(initialSnapshot(), 1);
  const edited = engine.saveRule(disabled, 1, { ...disabled.rules[0].condition, name: '  自动排风  ' });
  assert.equal(edited.rules[0].enabled, false);
  assert.equal(edited.rules[0].condition.name, '自动排风');
  const hot = engine.simulate(edited, sunny, '禁用规则');
  assert.equal(hot.devices.fan, false);
  assert.ok(!engine.deleteRule(hot, 1).rules.some(rule => rule.id === 1));
});

test('正常：手动状态保留到下一次命中规则，完整快照可还原', () => {
  const custom = engine.saveRule(initialSnapshot(), 0, fanOff);
  const disabled = engine.enableRule(custom, custom.rules.at(-1).id);
  const switched = engine.manual(disabled, Device.Lamp, true);
  const recovered = decodeSnapshot(JSON.stringify(switched));
  assert.deepEqual(recovered, switched);
  assert.equal(recovered.devices.lamp, true);
  assert.equal(recovered.logs[0].kind, LogKind.Manual);
  assert.equal(engine.evaluate(recovered).devices.lamp, false);
});

test('边界：规则与日志有容量上限，越界排序被拒绝', () => {
  let state = initialSnapshot();
  assert.throws(() => engine.moveRule(state, 1, -1), /排序边界/);
  for (let i = state.rules.length; i < RULE_LIMIT; i++) state = engine.saveRule(state, 0, fanOff);
  assert.equal(state.rules.length, RULE_LIMIT);
  assert.throws(() => engine.saveRule(state, 0, fanOff), /最多保存/);
  for (let i = 0; i < LOG_LIMIT + 4; i++) state = engine.manual(state, Device.Pump, i % 2 === 0);
  assert.equal(state.logs.length, LOG_LIMIT);
  assert.equal(state.logs[0].id, state.nextId - 1);
});

test('异常：拒绝无效读数、空名称、越界阈值和不存在的规则', () => {
  const initial = initialSnapshot();
  assert.throws(() => engine.simulate(initial, { ...sunny, humidity: 101 }, 'invalid'), /超出范围/);
  assert.throws(() => engine.saveRule(initial, 0, { ...fanOff, name: ' ' }), /名称/);
  assert.throws(() => engine.saveRule(initial, 0, { ...fanOff, threshold: 61 }), /阈值/);
  assert.throws(() => engine.saveRule(initial, 0, { ...fanOff, threshold: NaN }), /阈值/);
  assert.throws(() => engine.deleteRule(initial, 999), /不存在/);
  assert.deepEqual(initial, initialSnapshot());
});

test('异常：拒绝损坏快照、不支持的版本、重复规则 ID 和无效字段', () => {
  assert.throws(() => decodeSnapshot('{'));
  assert.throws(() => decodeSnapshot('null'), /格式无效/);
  const state = initialSnapshot();
  assert.throws(() => decodeSnapshot(JSON.stringify({ ...state, version: 3 })), /格式无效/);
  assert.throws(() => decodeSnapshot(JSON.stringify({ ...state, rules: [state.rules[0], state.rules[0]] })),
    /规则快照格式无效/);
  state.devices.fan = 'off';
  assert.throws(() => decodeSnapshot(JSON.stringify(state)), /格式无效/);
});


test('组合规则：全部满足与任一满足在同一读数上产生不同结果', () => {
  const base = { ...initialSnapshot(), rules: [] };
  const rule = {
    ...fanOff, name: '高温或偏干开风', turnOn: true,
    additionalConditions: [{ sensor: Sensor.Humidity, comparison: Comparison.AtMost, threshold: 35 }]
  };
  const oneMatch = { temperature: 30, humidity: 36, light: 4200 };
  const all = engine.saveRule(base, 0, { ...rule, matchMode: MatchMode.All });
  const any = engine.saveRule(base, 0, { ...rule, matchMode: MatchMode.Any });
  assert.equal(engine.preview(all, oneMatch).decisions[0].status, DecisionStatus.NotMatched);
  assert.equal(engine.simulate(all, oneMatch, '湿度偏高').devices.fan, false);
  assert.equal(engine.simulate(any, oneMatch, '只命中温度').devices.fan, true);
  assert.equal(engine.simulate(all, { ...oneMatch, humidity: 35 }, '两个边界均命中').devices.fan, true);
});

test('组合规则：第三项参与判断，保存校验条件数量、阈值和模式', () => {
  const base = { ...initialSnapshot(), rules: [] };
  const humidity = { sensor: Sensor.Humidity, comparison: Comparison.AtMost, threshold: 35 };
  const light = { sensor: Sensor.Light, comparison: Comparison.AtMost, threshold: 1800 };
  const recipe = { ...fanOff, turnOn: true, additionalConditions: [humidity, light], matchMode: MatchMode.All };
  const saved = engine.saveRule(base, 0, recipe);
  assert.equal(engine.preview(saved, sunny).changed, 0);
  assert.equal(engine.preview(saved, { ...sunny, light: 1800 }).changed, 1);
  assert.throws(() => engine.saveRule(base, 0, { ...recipe, additionalConditions: [humidity, light, humidity] }), /最多/);
  assert.throws(() => engine.saveRule(base, 0, { ...recipe, additionalConditions: [{ ...light, threshold: 10001 }] }), /阈值/);
  assert.throws(() => engine.saveRule(base, 0, { ...recipe, matchMode: 'invalid' }), /阈值/);
});

test('预演：报告命中、覆盖和停用，与实际决策一致，原快照不变', () => {
  const disabled = engine.enableRule(initialSnapshot(), 5);
  const state = engine.saveRule(disabled, 0, fanOff);
  const raw = JSON.stringify(state);
  const preview = engine.preview(state, sunny);
  assert.equal(preview.decisions.find(item => item.ruleId === 5).status, DecisionStatus.Disabled);
  const shadowed = preview.decisions.at(-1);
  assert.equal(shadowed.status, DecisionStatus.Shadowed);
  assert.equal(shadowed.blockedBy, '高温排风');
  assert.equal(shadowed.checks[0].value, 34);
  assert.equal(preview.skipped, 1);
  assert.equal(JSON.stringify(state), raw);
  assert.deepEqual(engine.simulate(state, sunny, '晴热').devices, preview.devices);
  const fanAlreadyOn = engine.manual(state, Device.Fan, true);
  assert.equal(engine.preview(fanAlreadyOn, sunny).decisions[0].status, DecisionStatus.Unchanged);
  assert.equal(engine.preview(fanAlreadyOn, sunny).decisions.at(-1).status, DecisionStatus.Shadowed);
});

test('趋势：只记录采样，保留 48 条，按采样顺序计算统计值', () => {
  let state = initialSnapshot();
  for (let index = 0; index <= HISTORY_LIMIT; index++) {
    state = engine.simulate(state, { ...normal, temperature: index }, '读数 ' + index);
  }
  const evaluated = engine.evaluate(state);
  const controlled = engine.manual(evaluated, Device.Pump, true);
  assert.deepEqual(controlled.history, state.history);
  assert.equal(state.history.length, HISTORY_LIMIT);
  assert.equal(state.history[0].label, '读数 48');
  assert.equal(state.history.at(-1).label, '读数 1');
  const trend = summarizeSamples(controlled.history, Sensor.Temperature, 12);
  assert.deepEqual(trend.points.map(point => point.value), Array.from({ length: 12 }, (_, index) => 37 + index));
  assert.deepEqual([trend.minimum, trend.average, trend.maximum], [37, 42.5, 48]);
  assert.equal(summarizeSamples([], Sensor.Temperature, 12).points.length, 0);
});

test('迁移：保留一代快照的规则、日志和设备，以空历史开启二代采样', () => {
  const { history, pendingDelivery, ...state } = engine.manual(initialSnapshot(), Device.Lamp, true);
  const legacy = { ...state, version: 1 };
  const upgraded = decodeSnapshot(JSON.stringify(legacy));
  assert.deepEqual(upgraded, { ...legacy, version: 2, history: [], pendingDelivery: null });
  const sampled = engine.simulate(upgraded, sunny, '升级后采样');
  assert.equal(sampled.history.length, 1);
  assert.ok(sampled.logs.some(entry => entry.kind === LogKind.Manual));
});

test('平台回传：同一待回传采样只执行一次，重发保留原设备结果', () => {
  const staged = engine.stagePlatformSample(initialSnapshot(), 'sample-a', sunny, '高温测试');
  assert.deepEqual(staged.pendingDelivery, { sampleId: 'sample-a', label: '高温测试',
    devices: { fan: true, pump: true, lamp: false } });
  const manuallyChanged = engine.manual(staged, Device.Fan, false);
  const restored = decodeSnapshot(JSON.stringify(manuallyChanged));
  assert.equal(restored.devices.fan, false);
  assert.equal(restored.pendingDelivery.devices.fan, true);
  assert.strictEqual(engine.stagePlatformSample(restored, 'sample-a', sunny, '高温测试'), restored);
  const cleared = engine.finishPlatformDelivery(restored);
  assert.deepEqual(cleared.history, restored.history);
  assert.deepEqual(cleared.logs, restored.logs);
  assert.equal(cleared.pendingDelivery, null);
  const replaced = engine.stagePlatformSample(restored, 'sample-b', rainy, '阴雨测试');
  assert.equal(replaced.pendingDelivery.sampleId, 'sample-b');
  assert.equal(replaced.history.length, 2);
});

test('平台回传存档：兼容缺少队列字段的快照并拒绝错误状态', () => {
  const { pendingDelivery, ...v11 } = engine.simulate(initialSnapshot(), sunny, '旧版历史');
  assert.deepEqual(decodeSnapshot(JSON.stringify(v11)), { ...v11, pendingDelivery: null });
  const staged = engine.stagePlatformSample(initialSnapshot(), 'sample-a', sunny, '高温测试');
  staged.pendingDelivery.devices = { fan: 'on', pump: true, lamp: false };
  assert.throws(() => decodeSnapshot(JSON.stringify(staged)), /待回传采样/);
});

test('持久化校验：组合规则和采样历史往返一致，拒绝失序或越界记录', () => {
  const rule = { ...fanOff, matchMode: MatchMode.Any,
    additionalConditions: [{ sensor: Sensor.Light, comparison: Comparison.AtMost, threshold: 1800 }] };
  let state = engine.saveRule(initialSnapshot(), 0, rule);
  state = engine.simulate(engine.simulate(state, sunny, '晴热'), rainy, '阴雨');
  assert.deepEqual(decodeSnapshot(JSON.stringify(state)), state);
  assert.throws(() => decodeSnapshot(JSON.stringify({ ...state, history: state.history.slice().reverse() })), /采样历史/);
  const damaged = { ...state.history[0], reading: { ...rainy, humidity: 101 } };
  assert.throws(() => decodeSnapshot(JSON.stringify({ ...state, history: [damaged] })), /采样历史/);
});
