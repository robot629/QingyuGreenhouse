import { http } from '@kit.NetworkKit';
import { SIMULATOR_URL } from './SimulatorClient';
import type { SimulatorTransport } from './SimulatorClient';

export class PlatformSampleOutdatedError extends Error {
  constructor() {
    super('平台采样已更新，请重新读取。');
  }
}

export class SimulatorHttpTransport implements SimulatorTransport {
  async get(path: string): Promise<string> {
    return this.request(path, http.RequestMethod.GET);
  }

  async put(path: string, body: string): Promise<void> {
    await this.request(path, http.RequestMethod.PUT, body);
  }

  private async request(path: string, method: http.RequestMethod, body?: string): Promise<string> {
    const request = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: method,
        header: { 'Content-Type': 'application/json' },
        expectDataType: http.HttpDataType.STRING,
        usingCache: false,
        connectTimeout: 3000,
        readTimeout: 3000
      };
      if (body !== undefined) {
        options.extraData = body;
      }

      let response: http.HttpResponse;
      try {
        response = await request.request(SIMULATOR_URL + path, options);
      } catch (_) {
        throw new Error('无法连接仿真平台，请检查服务与端口转发。');
      }

      if (response.responseCode === 409) {
        throw new PlatformSampleOutdatedError();
      }
      if (response.responseCode !== 200 || typeof response.result !== 'string') {
        throw new Error('仿真平台返回异常（HTTP ' + response.responseCode + '）。');
      }
      return response.result;
    } finally {
      request.destroy();
    }
  }
}
