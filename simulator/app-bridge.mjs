import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { stripTypeScriptTypes } from 'node:module';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

const source = new URL('../entry/src/main/ets/', import.meta.url);
const modules = ['domain/Models', 'domain/GreenhouseEngine', 'data/SimulatorClient'];

export async function loadApplicationLogic() {
  const temp = await mkdtemp(join(tmpdir(), 'qingyu-simulator-'));
  try {
    for (const path of modules) {
      const name = path.split('/').at(-1);
      const text = await readFile(new URL(path + '.ets', source), 'utf8');
      const rewritten = text.replace(/'\.\/(Models)'|'\.\.\/domain\/(Models|GreenhouseEngine)'/g,
        (_, localFile, domainFile) => "'./" + (localFile ?? domainFile) + ".mjs'");
      const js = stripTypeScriptTypes(rewritten, { mode: 'transform' });
      await writeFile(join(temp, name + '.mjs'), js);
    }
    const { GreenhouseEngine } = await import(pathToFileURL(join(temp, 'GreenhouseEngine.mjs')).href);
    const { initialSnapshot } = await import(pathToFileURL(join(temp, 'Models.mjs')).href);
    const { SimulatorClient, SIMULATOR_URL } = await import(pathToFileURL(join(temp, 'SimulatorClient.mjs')).href);
    return { GreenhouseEngine, initialSnapshot, SimulatorClient, SIMULATOR_URL };
  } finally {
    await rm(temp, { recursive: true, force: true });
  }
}

export async function request(base, path, method = 'GET', body) {
  const response = await fetch(base + path, {
    method,
    headers: body === undefined ? {} : { 'Content-Type': 'application/json' },
    body,
    signal: AbortSignal.timeout(3000)
  });
  if (!response.ok) {
    const failure = await response.json();
    throw new Error('HTTP ' + response.status + ' · ' + failure.error);
  }
  return response.text();
}

export function createFetchTransport(base) {
  return {
    get: path => request(base, path),
    put: async (path, body) => { await request(base, path, 'PUT', body); }
  };
}
