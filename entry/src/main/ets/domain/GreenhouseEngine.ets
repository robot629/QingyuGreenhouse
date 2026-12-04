import {
  Comparison, COMPARISONS, CONDITION_LIMIT, DecisionStatus, Device, DEVICES, deviceName, HISTORY_LIMIT,
  LogKind, LOG_KINDS, MatchMode, readDevice, readSensor, ruleConditions, SENSORS, sensorMax, SNAPSHOT_VERSION
} from './Models';
import type {
  ConditionCheck, DeviceState, PreviewResult, Reading, Rule, RuleDecision, RuleDraft, SensorCondition, Snapshot
} from './Models';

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
    const source = label.trim();
    if (!source || source.length > 64) {
      throw new Error('采样来源格式无效');
    }
    const next = this.copy(state);
    next.reading = { temperature: reading.temperature, humidity: reading.humidity, light: reading.light };
    const at = this.clock();
    next.history.unshift({ id: next.nextId++, at: at, label: source, reading: next.reading });
    if (next.history.length > HISTORY_LIMIT) {
      next.history.length = HISTORY_LIMIT;
    }
    this.addLog(next, LogKind.Simulation, source + ' · ' + reading.temperature + ' °C / ' +
      reading.humidity + '% / ' + reading.light + ' lx', at);
    this.applyRules(next);
    return next;
  }

  stagePlatformSample(state: Snapshot, id: string, reading: Reading, label: string): Snapshot {
    if (state.pendingDelivery?.sampleId === id) {
      return state;
    }
    const next = this.simulate(state, reading, '平台 · ' + label);
    next.pendingDelivery = { sampleId: id, label: label, devices: next.devices };
    return next;
  }

  finishPlatformDelivery(state: Snapshot): Snapshot {
    const next = this.copy(state);
    next.pendingDelivery = null;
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
    if (!validDraft(draft)) {
      throw new Error('请输入 1–24 字的规则名称和有效的整数阈值，每条规则最多 3 个条件。');
    }
    const clean: RuleDraft = { name: draft.name.trim(), sensor: draft.sensor, comparison: draft.comparison,
      threshold: draft.threshold, device: draft.device, turnOn: draft.turnOn };
    if (draft.additionalConditions && draft.additionalConditions.length > 0) {
      clean.additionalConditions = draft.additionalConditions.map((condition: SensorCondition): SensorCondition => {
        return { sensor: condition.sensor, comparison: condition.comparison, threshold: condition.threshold };
      });
      clean.matchMode = draft.matchMode ?? MatchMode.All;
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
      rules: state.rules.slice(), logs: state.logs.slice(), history: state.history.slice(),
      pendingDelivery: state.pendingDelivery
    };
  }

  private setDevice(devices: DeviceState, device: Device, turnOn: boolean): void {
    switch (device) {
      case Device.Fan: devices.fan = turnOn; break;
      case Device.Pump: devices.pump = turnOn; break;
      case Device.Lamp: devices.lamp = turnOn; break;
    }
  }

  preview(state: Snapshot, reading: Reading = state.reading): PreviewResult {
    if (!validReading(reading)) {
      throw new Error('预演读数超出范围');
    }
    const result: PreviewResult = {
      devices: { fan: state.devices.fan, pump: state.devices.pump, lamp: state.devices.lamp },
      decisions: [], matched: 0, changed: 0, skipped: 0
    };
    const winners: Map<Device, string> = new Map<Device, string>();
    for (const rule of state.rules) {
      const draft = rule.condition;
      const decision: RuleDecision = {
        ruleId: rule.id, name: draft.name, target: draft.device, turnOn: draft.turnOn,
        status: DecisionStatus.Disabled, checks: [], blockedBy: ''
      };
      result.decisions.push(decision);
      if (!rule.enabled) {
        continue;
      }
      decision.checks = ruleConditions(draft).map((condition: SensorCondition): ConditionCheck => {
        const value = readSensor(reading, condition.sensor);
        const matched = condition.comparison === Comparison.AtLeast ? value >= condition.threshold :
          value <= condition.threshold;
        return { condition: condition, value: value, matched: matched };
      });
      const matches = draft.matchMode === MatchMode.Any ?
        decision.checks.some((item: ConditionCheck): boolean => item.matched) :
        decision.checks.every((item: ConditionCheck): boolean => item.matched);
      if (!matches) {
        decision.status = DecisionStatus.NotMatched;
        continue;
      }
      result.matched++;
      const blockedBy = winners.get(draft.device);
      if (blockedBy !== undefined) {
        decision.status = DecisionStatus.Shadowed;
        decision.blockedBy = blockedBy;
        result.skipped++;
        continue;
      }
      winners.set(draft.device, draft.name);
      if (readDevice(result.devices, draft.device) === draft.turnOn) {
        decision.status = DecisionStatus.Unchanged;
        continue;
      }
      this.setDevice(result.devices, draft.device, draft.turnOn);
      decision.status = DecisionStatus.Change;
      result.changed++;
    }
    return result;
  }

  private applyRules(next: Snapshot): void {
    const result = this.preview(next);
    next.devices = result.devices;
    for (const decision of result.decisions) {
      if (decision.status === DecisionStatus.Change) {
        this.addLog(next, LogKind.Automation, '「' + decision.name + '」触发 · ' + deviceName(decision.target) +
          (decision.turnOn ? '已开启' : '已关闭'));
      }
    }
    this.addLog(next, LogKind.Automation, '评估完成 · 匹配 ' + result.matched + ' 条，切换 ' + result.changed +
      ' 台，低优先级跳过 ' + result.skipped + ' 条');
  }

  private addLog(next: Snapshot, kind: LogKind, message: string, at: number = this.clock()): void {
    next.logs.unshift({ id: next.nextId++, at: at, kind: kind, message: message });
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

function validCondition(condition: SensorCondition): boolean {
  return !!condition && SENSORS.includes(condition.sensor) && COMPARISONS.includes(condition.comparison) &&
    inRange(condition.threshold, sensorMax(condition.sensor));
}

function validDraft(draft: RuleDraft): boolean {
  if (!draft || typeof draft.name !== 'string' || draft.name.trim().length < 1 || draft.name.trim().length > 24 ||
    !DEVICES.includes(draft.device) || typeof draft.turnOn !== 'boolean' || !validCondition(draft)) {
    return false;
  }
  if (draft.matchMode !== undefined && draft.matchMode !== MatchMode.All && draft.matchMode !== MatchMode.Any) {
    return false;
  }
  const extra = draft.additionalConditions;
  return extra === undefined ||
    (Array.isArray(extra) && extra.length < CONDITION_LIMIT && extra.every(validCondition));
}

export function decodeSnapshot(raw: string): Snapshot {
  const data = JSON.parse(raw) as Snapshot;
  if (!data || (data.version !== 1 && data.version !== SNAPSHOT_VERSION) ||
    !Number.isSafeInteger(data.nextId) || data.nextId < 1 ||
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
  if (data.version === 1) {
    data.version = SNAPSHOT_VERSION;
    data.history = [];
    data.pendingDelivery = null;
  }
  if (!Array.isArray(data.history) || data.history.length > HISTORY_LIMIT) {
    throw new Error('采样历史格式无效');
  }
  let previousId = data.nextId;
  for (const sample of data.history) {
    if (!sample || !validId(sample.id, data.nextId, ids) || sample.id >= previousId ||
      !Number.isSafeInteger(sample.at) || sample.at < 0 || typeof sample.label !== 'string' ||
      !sample.label.trim() || sample.label.length > 64 || !validReading(sample.reading)) {
      throw new Error('采样历史格式无效');
    }
    ids.add(sample.id);
    previousId = sample.id;
  }
  const pending = data.pendingDelivery;
  if (pending === undefined || pending === null) {
    data.pendingDelivery = null;
  } else if (typeof pending.sampleId !== 'string' || pending.sampleId.length === 0 || pending.sampleId.length > 64 ||
    typeof pending.label !== 'string' || !pending.label.trim() || pending.label.length > 32 ||
    !pending.devices || typeof pending.devices.fan !== 'boolean' || typeof pending.devices.pump !== 'boolean' ||
    typeof pending.devices.lamp !== 'boolean') {
    throw new Error('待回传采样格式无效');
  }
  return data;
}

function validId(id: number, nextId: number, ids: Set<number>): boolean {
  return Number.isSafeInteger(id) && id > 0 && id < nextId && !ids.has(id);
}
