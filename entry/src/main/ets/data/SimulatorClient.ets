import { validReading } from '../domain/GreenhouseEngine';
import type { DeviceState, Reading } from '../domain/Models';

export const SIMULATOR_URL = 'http://127.0.0.1:8787';

export interface PlatformSample {
  id: string;
  label: string;
  reading: Reading;
}

interface PlatformResult {
  sampleId: string;
  devices: DeviceState;
}

export interface SimulatorTransport {
  get(path: string): Promise<string>;
  put(path: string, body: string): Promise<void>;
}

export class SimulatorClient {
  private readonly transport: SimulatorTransport;

  constructor(transport: SimulatorTransport) {
    this.transport = transport;
  }

  async readSample(): Promise<PlatformSample> {
    const raw = await this.transport.get('/api/sample');
    const sample = JSON.parse(raw) as PlatformSample;
    if (!sample || typeof sample.id !== 'string' || sample.id.length === 0 || sample.id.length > 64 ||
      typeof sample.label !== 'string' || sample.label.trim().length === 0 || sample.label.length > 32 ||
      !validReading(sample.reading)) {
      throw new Error('仿真平台读数格式无效');
    }
    return sample;
  }

  async publish(sampleId: string, devices: DeviceState): Promise<void> {
    const result: PlatformResult = { sampleId: sampleId, devices: devices };
    await this.transport.put('/api/devices', JSON.stringify(result));
  }
}
