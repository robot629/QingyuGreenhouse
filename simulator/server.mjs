import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';

const SCENARIOS = {
  normal: { label: '日常环境', reading: { temperature: 24, humidity: 54, light: 4200 } },
  sunny: { label: '晴热干燥', reading: { temperature: 34, humidity: 28, light: 6400 } },
  rainy: { label: '阴雨低光', reading: { temperature: 23, humidity: 68, light: 1100 } },
  threshold: { label: '阈值边界', reading: { temperature: 30, humidity: 35, light: 1800 } },
  hotWet: { label: '高温湿润', reading: { temperature: 34, humidity: 65, light: 4200 } }
};

const ROUND_LIMIT = 12;
const ASSETS = new Map([
  ['/', ['index.html', 'text/html']],
  ['/base.css', ['base.css', 'text/css']],
  ['/panel.css', ['panel.css', 'text/css']],
  ['/panel.mjs', ['panel.mjs', 'text/javascript']],
  ['/greenhouse/', ['greenhouse.html', 'text/html']],
  ['/greenhouse/scene.css', ['scene.css', 'text/css']],
  ['/greenhouse/scene.mjs', ['scene.mjs', 'text/javascript']],
  ['/greenhouse/scene-model.mjs', ['scene-model.mjs', 'text/javascript']],
  ['/greenhouse/draw.mjs', ['draw.mjs', 'text/javascript']]
].map(([path, [file, type]]) => [path, {
  type, body: readFileSync(new URL('./web/' + file, import.meta.url))
}]));

class RequestError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function customScenario(body) {
  const label = body?.label === undefined ? '' : body.label;
  if (typeof label !== 'string' || label.trim().length > 32) {
    throw new RequestError(400, '采样名称最多 32 个字符。');
  }
  const { temperature, humidity, light } = body?.reading ?? {};
  if (![[temperature, 60], [humidity, 100], [light, 10000]]
    .every(([value, max]) => Number.isInteger(value) && value >= 0 && value <= max)) {
    throw new RequestError(400, '请填写范围内的整数：温度 0–60 °C、湿度 0–100%、光照 0–10000 lx。');
  }
  return { label: label.trim() || '自定义采样', reading: { temperature, humidity, light } };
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
  const rounds = [];
  let lastApplied = null;
  let appliedSample = null;

  function publish({ label, reading }) {
    const sample = { id: randomUUID(), label, reading };
    rounds.unshift({ sample, publishedAt: new Date().toISOString(), readAt: null, result: null });
    if (rounds.length > ROUND_LIMIT) {
      rounds.length = ROUND_LIMIT;
    }
    return sample;
  }

  publish(SCENARIOS.normal);

  return createServer({ requestTimeout: 8000 }, async (request, response) => {
    try {
      const asset = request.method === 'GET' && ASSETS.get(request.url);
      if (asset) {
        response.writeHead(200, { 'Content-Type': asset.type + '; charset=utf-8', 'Cache-Control': 'no-store',
          'X-Content-Type-Options': 'nosniff' });
        response.end(asset.body);
        return;
      }
      if (request.method === 'GET' && request.url === '/api/sample') {
        const round = rounds[0];
        round.readAt ??= new Date().toISOString();
        send(response, 200, round.sample);
        return;
      }
      if (request.method === 'GET' && request.url === '/api/scenarios') {
        send(response, 200, SCENARIOS);
        return;
      }
      if (request.method === 'GET' && request.url === '/api/state') {
        const { sample, result } = rounds[0];
        send(response, 200, { sample, lastApplied, appliedSample, currentSampleApplied: result !== null, rounds });
        return;
      }
      if (request.method === 'POST' && request.url === '/api/scenario') {
        const body = await readJson(request);
        if (typeof body?.scenario !== 'string' || !Object.hasOwn(SCENARIOS, body.scenario)) {
          throw new RequestError(400, '场景应为 ' + Object.keys(SCENARIOS).join('、') + '。');
        }
        send(response, 200, publish(SCENARIOS[body.scenario]));
        return;
      }
      if (request.method === 'POST' && request.url === '/api/sample') {
        send(response, 200, publish(customScenario(await readJson(request))));
        return;
      }
      if (request.method === 'PUT' && request.url === '/api/devices') {
        const body = await readJson(request);
        if (typeof body?.sampleId !== 'string' || !validDevices(body.devices)) {
          throw new RequestError(400, '需要采样 ID 和三台设备的布尔状态。');
        }
        const round = rounds[0];
        if (body.sampleId !== round.sample.id) {
          throw new RequestError(409, '采样已更新，请重新读取。');
        }
        const { fan, pump, lamp } = body.devices;
        lastApplied = { sampleId: body.sampleId, receivedAt: new Date().toISOString(), devices: { fan, pump, lamp } };
        appliedSample = round.sample;
        round.result = lastApplied;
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
    console.log('青屿温室仿真台：http://127.0.0.1:8787/');
  });
}
