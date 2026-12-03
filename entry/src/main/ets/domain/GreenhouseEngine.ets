import {
  Comparison, COMPARISONS, Device, DEVICES, deviceName, LogKind, LOG_KINDS,
  readDevice, readSensor, SENSORS, sensorMax
} from './Models';
import type { DeviceState, Reading, Rule, RuleDraft, Snapshot } from './Models';

export const RULE_LIMIT = 24;
export const LOG_LIMIT = 60;

export class GreenhouseEngine {
  private readonly clock: () => number;

  constructor(clock: () => number = () => Date.now()) {
    this.clock = clock;
  }

  simulate(state: Snapshot, reading: Reading, label: string): Snapshot {
    if (!validReading(reading)) {
      throw new Error('模拟读数超出范围');
    }
    const next = this.copy(state);
    next.reading = { temperature: reading.temperature, humidity: reading.humidity, light: reading.light };
    this.addLog(next, LogKind.Simulation, label + ' · ' + reading.temperature + ' °C / ' +
      reading.humidity + '% / ' + reading.light + ' lx');
    this.applyRules(next);
    return next;
  }

  evaluate(state: Snapshot): Snapshot {
    const next = this.copy(state);
    this.applyRules(next);
    return next;
  }

  manual(state: Snapshot, device: Device, turnOn: boolean): Snapshot {
    if (!DEVICES.includes(device)) {
      throw new Error('设备不存在');
    }
    const next = this.copy(state);
    this.setDevice(next.devices, device, turnOn);
    this.addLog(next, LogKind.Manual, deviceName(device) + (turnOn ? '已手动开启' : '已手动关闭'));
    return next;
  }

  saveRule(state: Snapshot, id: number, draft: RuleDraft): Snapshot {
    const clean: RuleDraft = { name: draft.name.trim(), sensor: draft.sensor, comparison: draft.comparison,
      threshold: draft.threshold, device: draft.device, turnOn: draft.turnOn };
    if (!validDraft(clean)) {
      throw new Error('请输入 1–24 字的规则名称和有效的整数阈值');
    }
    const next = this.copy(state);
    if (id === 0) {
      if (next.rules.length >= RULE_LIMIT) {
        throw new Error('最多保存 24 条规则');
      }
      next.rules.push({ id: next.nextId++, enabled: true, condition: clean });
    } else {
      const index = this.findRule(next, id);
      const original = next.rules[index];
      next.rules[index] = { id: id, enabled: original.enabled, condition: clean };
    }
    this.addLog(next, LogKind.Configuration, (id === 0 ? '新增「' : '更新「') + clean.name + '」');
    return next;
  }

  enableRule(state: Snapshot, id: number): Snapshot {
    const next = this.copy(state);
    const index = this.findRule(next, id);
    const rule = next.rules[index];
    next.rules[index] = { id: id, enabled: !rule.enabled, condition: rule.condition };
    this.addLog(next, LogKind.Configuration, (rule.enabled ? '停用「' : '启用「') + rule.condition.name + '」');
    return next;
  }

  deleteRule(state: Snapshot, id: number): Snapshot {
    const next = this.copy(state);
    const index = this.findRule(next, id);
    const removed = next.rules.splice(index, 1)[0];
    this.addLog(next, LogKind.Configuration, '删除「' + removed.condition.name + '」');
    return next;
  }

  moveRule(state: Snapshot, id: number, offset: number): Snapshot {
    const next = this.copy(state);
    const index = this.findRule(next, id);
    const to = index + offset;
    if ((offset !== -1 && offset !== 1) || to < 0 || to >= next.rules.length) {
      throw new Error('已到达排序边界');
    }
    const rule = next.rules.splice(index, 1)[0];
    next.rules.splice(to, 0, rule);
    this.addLog(next, LogKind.Configuration, '「' + rule.condition.name + '」移至第 ' + (to + 1) + ' 位');
    return next;
  }

  private findRule(state: Snapshot, id: number): number {
    const index = state.rules.findIndex((rule: Rule): boolean => rule.id === id);
    if (index < 0) {
      throw new Error('规则已不存在');
    }
    return index;
  }

  private copy(state: Snapshot): Snapshot {
    return {
      version: state.version, nextId: state.nextId, reading: state.reading,
      devices: { fan: state.devices.fan, pump: state.devices.pump, lamp: state.devices.lamp },
      rules: state.rules.slice(), logs: state.logs.slice()
    };
  }

  private setDevice(devices: DeviceState, device: Device, turnOn: boolean): void {
    switch (device) {
      case Device.Fan: devices.fan = turnOn; break;
      case Device.Pump: devices.pump = turnOn; break;
      case Device.Lamp: devices.lamp = turnOn; break;
    }
  }

  private applyRules(next: Snapshot): void {
    const claimed: Set<Device> = new Set<Device>();
    let matched = 0;
    let changed = 0;
    let skipped = 0;
    for (const rule of next.rules) {
      const draft = rule.condition;
      const value = readSensor(next.reading, draft.sensor);
      const fits = draft.comparison === Comparison.AtLeast ? value >= draft.threshold : value <= draft.threshold;
      if (!rule.enabled || !fits) {
        continue;
      }
      matched++;
      if (claimed.has(draft.device)) {
        skipped++;
        continue;
      }
      claimed.add(draft.device);
      if (readDevice(next.devices, draft.device) !== draft.turnOn) {
        changed++;
        this.setDevice(next.devices, draft.device, draft.turnOn);
        this.addLog(next, LogKind.Automation, '「' + draft.name + '」触发 · ' + deviceName(draft.device) +
          (draft.turnOn ? '已开启' : '已关闭'));
      }
    }
    this.addLog(next, LogKind.Automation, '评估完成 · 匹配 ' + matched + ' 条，切换 ' + changed +
      ' 台，低优先级跳过 ' + skipped + ' 条');
  }

  private addLog(next: Snapshot, kind: LogKind, message: string): void {
    next.logs.unshift({ id: next.nextId++, at: this.clock(), kind: kind, message: message });
    if (next.logs.length > LOG_LIMIT) {
      next.logs.length = LOG_LIMIT;
    }
  }
}

function inRange(value: number, max: number): boolean {
  return Number.isInteger(value) && value >= 0 && value <= max;
}

export function validReading(reading: Reading): boolean {
  return !!reading && SENSORS.every((sensor): boolean => inRange(readSensor(reading, sensor), sensorMax(sensor)));
}

function validDraft(draft: RuleDraft): boolean {
  return !!draft && typeof draft.name === 'string' && draft.name.trim().length > 0 && draft.name.length <= 24 &&
    SENSORS.includes(draft.sensor) && COMPARISONS.includes(draft.comparison) && DEVICES.includes(draft.device) &&
    typeof draft.turnOn === 'boolean' && inRange(draft.threshold, sensorMax(draft.sensor));
}

export function decodeSnapshot(raw: string): Snapshot {
  const data = JSON.parse(raw) as Snapshot;
  if (!data || data.version !== 1 || !Number.isSafeInteger(data.nextId) || data.nextId < 1 ||
    !validReading(data.reading) || !data.devices || typeof data.devices.fan !== 'boolean' ||
    typeof data.devices.pump !== 'boolean' || typeof data.devices.lamp !== 'boolean' ||
    !Array.isArray(data.rules) || data.rules.length > RULE_LIMIT ||
    !Array.isArray(data.logs) || data.logs.length > LOG_LIMIT) {
    throw new Error('快照格式无效');
  }
  const ids: Set<number> = new Set<number>();
  for (const rule of data.rules) {
    if (!rule || !validId(rule.id, data.nextId, ids) || typeof rule.enabled !== 'boolean' ||
      !validDraft(rule.condition)) {
      throw new Error('规则快照格式无效');
    }
    ids.add(rule.id);
  }
  for (const log of data.logs) {
    if (!log || !validId(log.id, data.nextId, ids) || !Number.isSafeInteger(log.at) || log.at < 0 ||
      typeof log.message !== 'string' || !LOG_KINDS.includes(log.kind)) {
      throw new Error('日志快照格式无效');
    }
    ids.add(log.id);
  }
  return data;
}

function validId(id: number, nextId: number, ids: Set<number>): boolean {
  return Number.isSafeInteger(id) && id > 0 && id < nextId && !ids.has(id);
}
