import assert from 'node:assert/strict';
import { once } from 'node:events';
import { test } from 'node:test';
import { createFetchTransport, loadApplicationLogic, request } from '../simulator/app-bridge.mjs';
import { createSimulator } from '../simulator/server.mjs';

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

test('平台联动：晴热、阴雨、等值阈值和日常场景均完整回传', async t => {
  const { base, client } = await setup(t);
  const engine = new GreenhouseEngine(() => 1800000000000);
  let snapshot = initialSnapshot();
  const cases = [
    ['sunny', { fan: true, pump: true, lamp: false }],
    ['rainy', { fan: false, pump: false, lamp: true }],
    ['threshold', { fan: true, pump: true, lamp: true }],
    ['normal', { fan: false, pump: false, lamp: false }]
  ];
  for (const [scenario, expected] of cases) {
    const selected = await select(base, scenario);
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
