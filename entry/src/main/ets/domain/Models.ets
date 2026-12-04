export enum Sensor {
  Temperature = 'temperature',
  Humidity = 'humidity',
  Light = 'light'
}

export enum Device {
  Fan = 'fan',
  Pump = 'pump',
  Lamp = 'lamp'
}

export enum Comparison {
  AtLeast = 'atLeast',
  AtMost = 'atMost'
}

export enum MatchMode {
  All = 'all',
  Any = 'any'
}

export enum DecisionStatus {
  Disabled = 'disabled',
  NotMatched = 'notMatched',
  Shadowed = 'shadowed',
  Unchanged = 'unchanged',
  Change = 'change'
}

export enum LogKind {
  Simulation = 'simulation',
  Automation = 'automation',
  Manual = 'manual',
  Configuration = 'configuration'
}

export interface Reading {
  temperature: number;
  humidity: number;
  light: number;
}

export interface DeviceState {
  fan: boolean;
  pump: boolean;
  lamp: boolean;
}

export interface PendingPlatformDelivery {
  sampleId: string;
  label: string;
  devices: DeviceState;
}

export interface SensorCondition {
  sensor: Sensor;
  comparison: Comparison;
  threshold: number;
}

export interface RuleDraft extends SensorCondition {
  name: string;
  device: Device;
  turnOn: boolean;
  additionalConditions?: SensorCondition[];
  matchMode?: MatchMode;
}

export interface Rule {
  id: number;
  enabled: boolean;
  condition: RuleDraft;
}

export interface EventLog {
  id: number;
  at: number;
  kind: LogKind;
  message: string;
}

export interface SampleRecord {
  id: number;
  at: number;
  label: string;
  reading: Reading;
}

export interface SamplePoint {
  id: number;
  value: number;
}

export interface SampleSeries {
  points: SamplePoint[];
  minimum: number;
  maximum: number;
  average: number;
}

export interface ConditionCheck {
  condition: SensorCondition;
  value: number;
  matched: boolean;
}

export interface RuleDecision {
  ruleId: number;
  name: string;
  target: Device;
  turnOn: boolean;
  status: DecisionStatus;
  checks: ConditionCheck[];
  blockedBy: string;
}

export interface PreviewResult {
  devices: DeviceState;
  decisions: RuleDecision[];
  matched: number;
  changed: number;
  skipped: number;
}

export interface Snapshot {
  version: number;
  nextId: number;
  reading: Reading;
  devices: DeviceState;
  rules: Rule[];
  logs: EventLog[];
  history: SampleRecord[];
  pendingDelivery: PendingPlatformDelivery | null;
}

export const SNAPSHOT_VERSION = 2;
export const CONDITION_LIMIT = 3;
export const HISTORY_LIMIT = 48;

export const SENSORS: Sensor[] = [Sensor.Temperature, Sensor.Humidity, Sensor.Light];
export const DEVICES: Device[] = [Device.Fan, Device.Pump, Device.Lamp];
export const COMPARISONS: Comparison[] = [Comparison.AtLeast, Comparison.AtMost];
export const LOG_KINDS: LogKind[] = [
  LogKind.Simulation, LogKind.Automation, LogKind.Manual, LogKind.Configuration
];

export function sensorName(sensor: Sensor): string {
  switch (sensor) {
    case Sensor.Temperature: return '温度';
    case Sensor.Humidity: return '土壤湿度';
    case Sensor.Light: return '光照';
  }
}

export function sensorUnit(sensor: Sensor): string {
  switch (sensor) {
    case Sensor.Temperature: return '°C';
    case Sensor.Humidity: return '%';
    case Sensor.Light: return 'lx';
  }
}

export function sensorMax(sensor: Sensor): number {
  switch (sensor) {
    case Sensor.Temperature: return 60;
    case Sensor.Humidity: return 100;
    case Sensor.Light: return 10000;
  }
}

export function deviceName(device: Device): string {
  switch (device) {
    case Device.Fan: return '排风扇';
    case Device.Pump: return '灌溉泵';
    case Device.Lamp: return '补光灯';
  }
}

export function logLabel(kind: LogKind): string {
  switch (kind) {
    case LogKind.Simulation: return '模拟采样';
    case LogKind.Automation: return '自动联动';
    case LogKind.Manual: return '手动控制';
    case LogKind.Configuration: return '规则配置';
  }
}

export function conditionText(condition: SensorCondition): string {
  const symbol = condition.comparison === Comparison.AtLeast ? '≥' : '≤';
  return sensorName(condition.sensor) + ' ' + symbol + ' ' + condition.threshold + ' ' + sensorUnit(condition.sensor);
}

export function ruleConditions(draft: RuleDraft): SensorCondition[] {
  const first: SensorCondition = { sensor: draft.sensor, comparison: draft.comparison, threshold: draft.threshold };
  return [first].concat(draft.additionalConditions ?? []);
}

export function ruleCondition(draft: RuleDraft): string {
  const joiner = draft.matchMode === MatchMode.Any ? ' 或 ' : ' 且 ';
  return ruleConditions(draft).map((item: SensorCondition): string => conditionText(item)).join(joiner);
}

export function ruleAction(draft: RuleDraft): string {
  return deviceName(draft.device) + (draft.turnOn ? '开启' : '关闭');
}

export function readSensor(reading: Reading, sensor: Sensor): number {
  switch (sensor) {
    case Sensor.Temperature: return reading.temperature;
    case Sensor.Humidity: return reading.humidity;
    case Sensor.Light: return reading.light;
  }
}

export function readDevice(devices: DeviceState, device: Device): boolean {
  switch (device) {
    case Device.Fan: return devices.fan;
    case Device.Pump: return devices.pump;
    case Device.Lamp: return devices.lamp;
  }
}

export function summarizeSamples(samples: SampleRecord[], sensor: Sensor, limit: number): SampleSeries {
  const recent = samples.slice(0, limit).reverse();
  const points: SamplePoint[] = recent.map((sample: SampleRecord): SamplePoint => {
    return { id: sample.id, value: readSensor(sample.reading, sensor) };
  });
  if (points.length === 0) {
    return { points: points, minimum: 0, maximum: 0, average: 0 };
  }
  let minimum = points[0].value;
  let maximum = minimum;
  let total = 0;
  for (const point of points) {
    minimum = Math.min(minimum, point.value);
    maximum = Math.max(maximum, point.value);
    total += point.value;
  }
  return { points: points, minimum: minimum, maximum: maximum, average: total / points.length };
}

export function defaultDraft(): RuleDraft {
  return { name: '', sensor: Sensor.Temperature, comparison: Comparison.AtLeast,
    threshold: 30, device: Device.Fan, turnOn: true };
}

export function initialSnapshot(): Snapshot {
  return {
    version: SNAPSHOT_VERSION,
    nextId: 7,
    reading: { temperature: 24, humidity: 54, light: 4200 },
    devices: { fan: false, pump: false, lamp: false },
    rules: [
      { id: 1, enabled: true, condition: { name: '高温排风', sensor: Sensor.Temperature,
        comparison: Comparison.AtLeast, threshold: 30, device: Device.Fan, turnOn: true } },
      { id: 2, enabled: true, condition: { name: '降温后停风', sensor: Sensor.Temperature,
        comparison: Comparison.AtMost, threshold: 26, device: Device.Fan, turnOn: false } },
      { id: 3, enabled: true, condition: { name: '土壤偏干时灌溉', sensor: Sensor.Humidity,
        comparison: Comparison.AtMost, threshold: 35, device: Device.Pump, turnOn: true } },
      { id: 4, enabled: true, condition: { name: '湿度恢复后停泵', sensor: Sensor.Humidity,
        comparison: Comparison.AtLeast, threshold: 50, device: Device.Pump, turnOn: false } },
      { id: 5, enabled: true, condition: { name: '光照不足时补光', sensor: Sensor.Light,
        comparison: Comparison.AtMost, threshold: 1800, device: Device.Lamp, turnOn: true } },
      { id: 6, enabled: true, condition: { name: '光照充足后关灯', sensor: Sensor.Light,
        comparison: Comparison.AtLeast, threshold: 3000, device: Device.Lamp, turnOn: false } }
    ],
    logs: [],
    history: [],
    pendingDelivery: null
  };
}
