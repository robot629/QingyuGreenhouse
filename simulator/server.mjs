import { randomUUID } from 'node:crypto';
import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';

const SCENARIOS = {
  normal: { label: '日常环境', reading: { temperature: 24, humidity: 54, light: 4200 } },
  sunny: { label: '晴热干燥', reading: { temperature: 34, humidity: 28, light: 6400 } },
  rainy: { label: '阴雨低光', reading: { temperature: 23, humidity: 68, light: 1100 } },
  threshold: { label: '阈值边界', reading: { temperature: 30, humidity: 35, light: 1800 } }
};

class RequestError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function scenarioSample(name) {
  const scenario = SCENARIOS[name];
  return { id: randomUUID(), label: scenario.label, reading: scenario.reading };
}

function send(response, status, payload) {
  response.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
  response.end(JSON.stringify(payload));
}

async function readJson(request) {
  const mediaType = request.headers['content-type']?.split(';', 1)[0].trim();
  if (mediaType !== 'application/json') {
    request.resume();
    throw new RequestError(415, '请求应使用 application/json。');
  }

  let size = 0;
  const chunks = [];
  for await (const chunk of request.iterator({ destroyOnReturn: false })) {
    size += chunk.length;
    if (size > 2048) {
      request.resume();
      throw new RequestError(413, '请求内容过大。');
    }
    chunks.push(chunk);
  }
  try {
    return JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch {
    throw new RequestError(400, 'JSON 格式无效。');
  }
}

function validDevices(devices) {
  return devices !== null && typeof devices === 'object' && ['fan', 'pump', 'lamp']
    .every(name => typeof devices[name] === 'boolean');
}

export function createSimulator() {
  let sample = scenarioSample('normal');
  let lastApplied = null;

  return createServer({ requestTimeout: 8000 }, async (request, response) => {
    try {
      if (request.method === 'GET' && request.url === '/api/sample') {
        send(response, 200, sample);
        return;
      }
      if (request.method === 'GET' && request.url === '/api/state') {
        send(response, 200, { sample, lastApplied, currentSampleApplied: lastApplied?.sampleId === sample.id });
        return;
      }
      if (request.method === 'POST' && request.url === '/api/scenario') {
        const body = await readJson(request);
        if (typeof body?.scenario !== 'string' || !Object.hasOwn(SCENARIOS, body.scenario)) {
          throw new RequestError(400, '场景应为 normal、sunny、rainy 或 threshold。');
        }
        sample = scenarioSample(body.scenario);
        send(response, 200, sample);
        return;
      }
      if (request.method === 'PUT' && request.url === '/api/devices') {
        const body = await readJson(request);
        if (typeof body?.sampleId !== 'string' || !validDevices(body.devices)) {
          throw new RequestError(400, '需要采样 ID 和三台设备的布尔状态。');
        }
        if (body.sampleId !== sample.id) {
          throw new RequestError(409, '采样已更新，请重新读取。');
        }
        const { fan, pump, lamp } = body.devices;
        lastApplied = { sampleId: sample.id, receivedAt: new Date().toISOString(), devices: { fan, pump, lamp } };
        send(response, 200, lastApplied);
        return;
      }
      send(response, 404, { error: '接口不存在。' });
    } catch (error) {
      if (error instanceof RequestError) {
        send(response, error.status, { error: error.message });
      } else if (!response.destroyed) {
        send(response, 500, { error: '仿真服务处理请求失败。' });
      }
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const server = createSimulator();
  server.on('error', error => {
    console.error('无法启动仿真平台：' + error.message);
    process.exitCode = 1;
  });
  server.listen(8787, '127.0.0.1', () => {
    console.log('青屿温室仿真平台运行中：http://127.0.0.1:8787/api/state');
  });
}
