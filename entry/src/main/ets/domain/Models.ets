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

export interface RuleDraft {
  name: string;
  sensor: Sensor;
  comparison: Comparison;
  threshold: number;
  device: Device;
  turnOn: boolean;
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

export interface Snapshot {
  version: number;
  nextId: number;
  reading: Reading;
  devices: DeviceState;
  rules: Rule[];
  logs: EventLog[];
}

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

export function ruleCondition(draft: RuleDraft): string {
  const symbol = draft.comparison === Comparison.AtLeast ? '≥' : '≤';
  return sensorName(draft.sensor) + ' ' + symbol + ' ' + draft.threshold + ' ' + sensorUnit(draft.sensor);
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

export function defaultDraft(): RuleDraft {
  return { name: '', sensor: Sensor.Temperature, comparison: Comparison.AtLeast,
    threshold: 30, device: Device.Fan, turnOn: true };
}

export function initialSnapshot(): Snapshot {
  return {
    version: 1,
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
    logs: []
  };
}
