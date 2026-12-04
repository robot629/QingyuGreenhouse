import assert from 'node:assert/strict';
import { createFetchTransport, loadApplicationLogic, request } from './app-bridge.mjs';

const { GreenhouseEngine, initialSnapshot, SimulatorClient, SIMULATOR_URL } = await loadApplicationLogic();
const engine = new GreenhouseEngine();
const client = new SimulatorClient(createFetchTransport(SIMULATOR_URL));
let snapshot = initialSnapshot();

for (const scenario of ['sunny', 'rainy', 'threshold', 'hotWet', 'normal']) {
  await request(SIMULATOR_URL, '/api/scenario', 'POST', JSON.stringify({ scenario }));
  const sample = await client.readSample();
  snapshot = engine.simulate(snapshot, sample.reading, '平台 · ' + sample.label);
  await client.publish(sample.id, snapshot.devices);

  const status = JSON.parse(await request(SIMULATOR_URL, '/api/state'));
  assert.equal(status.currentSampleApplied, true);
  assert.deepEqual(status.lastApplied.devices, snapshot.devices);
  const { temperature, humidity, light } = sample.reading;
  const { fan, pump, lamp } = status.lastApplied.devices;
  const statusText = value => value ? '开' : '关';
  console.log(`${sample.label} · ${temperature} °C / ${humidity}% / ${light} lx · 风扇${statusText(fan)}，水泵${statusText(pump)}，补光灯${statusText(lamp)} · 平台已确认`);
}
