import { LengthMetrics } from '@kit.ArkUI';
import { intl } from '@kit.LocalizationKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GreenhouseEngine, RULE_LIMIT } from '../domain/GreenhouseEngine';
import {
  Comparison, CONDITION_LIMIT, Device, DEVICES, deviceName, EventLog, HISTORY_LIMIT, initialSnapshot,
  logLabel, LogKind, LOG_KINDS, MatchMode, PreviewResult, Reading, readDevice, Rule, ruleAction,
  ruleCondition, ruleConditions, RuleDraft, defaultDraft, Sensor, SensorCondition, sensorMax,
  sensorName, sensorUnit, SENSORS, Snapshot
} from '../domain/Models';
import { PreferencesStore } from '../data/PreferencesStore';
import { RulePreview, TrendPanel } from '../components/InsightPanels';
import { SimulatorClient } from '../data/SimulatorClient';
import { PlatformSampleOutdatedError, SimulatorHttpTransport } from '../data/SimulatorHttpTransport';

const BG = '#F1F6EE';
const PAPER = '#F8FCF6';
const INK = '#16382C';
const MUTED = '#4D6B60';
const FOREST = '#245944';
const MINT = '#E3EEE4';
const LINE = '#D3E2D6';
const WARN = '#9B382A';
const WARM = '#F8E4CC';
const READING_FORMAT = new intl.NumberFormat('zh-Hans-CN');
const NAV_ICONS: Resource[] = [
  $r('sys.symbol.house'), $r('sys.symbol.slider_horizontal_2'), $r('sys.symbol.histogram'),
  $r('sys.symbol.doc_plaintext')
];

class Preset {
  readonly name: string;
  readonly reading: Reading;

  constructor(name: string, reading: Reading) {
    this.name = name;
    this.reading = reading;
  }
}
interface DeviceRowState {
  id: Device;
  isOn: boolean;
  revision: number;
}

interface ConditionInput {
  id: number;
  sensor: Sensor;
  comparison: Comparison;
  threshold: string;
}

const SENSOR_OPTIONS: SelectOption[] = SENSORS.map((sensor: Sensor): SelectOption => {
  return { value: sensorName(sensor) };
});
const DEVICE_OPTIONS: SelectOption[] = DEVICES.map((device: Device): SelectOption => {
  return { value: deviceName(device) };
});

const PRESETS: Preset[] = [
  new Preset('日常环境', { temperature: 24, humidity: 54, light: 4200 }),
  new Preset('晴热干燥', { temperature: 34, humidity: 28, light: 6400 }),
  new Preset('阴雨低光', { temperature: 23, humidity: 68, light: 1100 })
];
const CURRENT_READING_OPTION: SelectOption = { value: '当前读数' };
const PREVIEW_OPTIONS: SelectOption[] = [CURRENT_READING_OPTION].concat(
  PRESETS.map((preset: Preset): SelectOption => { return { value: preset.name }; }));

@Component
struct SensorTile {
  @Prop caption: string = '';
  @Prop value: number = 0;
  @Prop unit: string = '';
  @Prop accent: string = FOREST;

  build() {
    Column({ space: 4 }) {
      Row({ space: 5 }) {
        Circle().width(6).height(6).fill(this.accent)
        Text(this.caption).fontSize(12).fontColor(MUTED)
      }
      Row({ space: 3 }) {
        Text(READING_FORMAT.format(this.value)).fontSize(23).fontWeight(FontWeight.Bold).fontColor(INK).maxLines(1)
          .minFontSize(15).maxFontSize(23)
        Text(this.unit).fontSize(11).fontColor(MUTED).margin({ bottom: 3 })
      }.alignItems(VerticalAlign.Bottom)
    }.alignItems(HorizontalAlign.Start).padding({ left: 10, right: 7, top: 8, bottom: 8 }).layoutWeight(1)
      .backgroundColor(PAPER).border({ width: 1, color: LINE }).borderRadius(13)
  }
}

@Entry
@Component
struct Index {
  @State snapshot: Snapshot = initialSnapshot();
  @State ready: boolean = false;
  @State loading: boolean = true;
  @State busy: boolean = false;
  @State message: string = '';
  @State hasError: boolean = false;
  @State tab: number = 0;
  @State editing: boolean = false;
  @State editingId: number = 0;
  @State ruleName: string = '';
  @State conditionInputs: ConditionInput[] = [];
  @State matchMode: MatchMode = MatchMode.All;
  @State previewCase: number = 0;
  @State previewResult: PreviewResult | undefined = undefined;
  @State device: Device = Device.Fan;
  @State turnOn: boolean = true;
  @State custom: boolean = false;
  @State simTemp: number = 24;
  @State simHumidity: number = 54;
  @State simLight: number = 4200;
  @State logFilter: string = 'all';
  @State controlRevision: number = 0;

  private readonly engine: GreenhouseEngine = new GreenhouseEngine();
  private readonly simulator: SimulatorClient = new SimulatorClient(new SimulatorHttpTransport());
  private store: PreferencesStore | undefined;
  private nextConditionId: number = 0;

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.message = '';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.store = new PreferencesStore(context);
      this.snapshot = await this.store.load();
      this.ready = true;
    } catch (_) {
      this.ready = false;
      this.setMessage('无法读取本地存档，请重试。', true);
    } finally {
      this.loading = false;
    }
  }

  private setMessage(message: string, isError: boolean): void {
    this.message = message;
    this.hasError = isError;
  }

  private async commit(update: (state: Snapshot) => Snapshot, message: string): Promise<boolean> {
    const store = this.store;
    if (!store || !this.ready || this.busy) {
      return false;
    }
    this.busy = true;
    try {
      const next = update(this.snapshot);
      await store.save(next);
      this.snapshot = next;
      this.setMessage(message, false);
      return true;
    } catch (error) {
      const reason = error as Error;
      hilog.warn(0x1600, 'Qingyu', '%{public}s', reason.message);
      this.controlRevision++;
      this.setMessage(reason.message || '操作失败，请重试。', true);
      return false;
    } finally {
      this.busy = false;
    }
  }

  private openCustom(): void {
    if (!this.custom) {
      this.simTemp = this.snapshot.reading.temperature;
      this.simHumidity = this.snapshot.reading.humidity;
      this.simLight = this.snapshot.reading.light;
    }
    this.custom = !this.custom;
  }

  private async runSample(reading: Reading, label: string): Promise<void> {
    if (await this.commit(state => this.engine.simulate(state, reading, label), '读数已采样，联动结果见执行记录。')) {
      this.custom = false;
    }
  }

  private async syncPlatform(readNew: boolean): Promise<void> {
    const store = this.store;
    if (!store || !this.ready || this.busy) {
      return;
    }
    this.busy = true;
    let failureMessage = '平台采样失败。请检查电脑端服务和调试端口。';
    try {
      if (readNew) {
        const sample = await this.simulator.readSample();
        const next = this.engine.stagePlatformSample(this.snapshot, sample.id, sample.reading, sample.label);
        if (next !== this.snapshot) {
          failureMessage = '平台数据已读取，本地存档失败。请再试一次。';
          await store.save(next);
          this.snapshot = next;
        }
      }
      const pending = this.snapshot.pendingDelivery;
      if (!pending) {
        return;
      }
      failureMessage = '本地联动已保存。连接恢复后可重发回传。';
      await this.simulator.publish(pending.sampleId, pending.devices);
      failureMessage = '平台已收到结果，本地确认写入失败。可再次重发。';
      const completed = this.engine.finishPlatformDelivery(this.snapshot);
      await store.save(completed);
      this.snapshot = completed;
      this.setMessage('平台采样已联动，设备状态已回传。', false);
    } catch (error) {
      const reason = error as Error;
      hilog.warn(0x1600, 'Qingyu', 'Simulator: %{public}s', reason.message);
      this.setMessage(reason instanceof PlatformSampleOutdatedError ? '平台已发布新采样，请点击「采样并回传」。' :
        failureMessage, true);
    } finally {
      this.busy = false;
    }
  }

  private startEditor(rule?: Rule): void {
    const draft: RuleDraft = rule ? rule.condition : defaultDraft();
    this.editingId = rule ? rule.id : 0;
    this.ruleName = draft.name;
    this.conditionInputs = ruleConditions(draft).map((condition: SensorCondition, index: number): ConditionInput => {
      return { id: index, sensor: condition.sensor, comparison: condition.comparison,
        threshold: condition.threshold.toString() };
    });
    this.nextConditionId = this.conditionInputs.length;
    this.matchMode = draft.matchMode ?? MatchMode.All;
    this.device = draft.device;
    this.turnOn = draft.turnOn;
    this.message = '';
    this.editing = true;
  }

  private addCondition(): void {
    if (this.conditionInputs.length >= CONDITION_LIMIT) {
      return;
    }
    const previous = this.conditionInputs[this.conditionInputs.length - 1];
    const sensor = SENSORS[(SENSORS.indexOf(previous.sensor) + 1) % SENSORS.length];
    const thresholds: number[] = [30, 35, 1800];
    const comparison = sensor === Sensor.Temperature ? Comparison.AtLeast : Comparison.AtMost;
    const added: ConditionInput = { id: this.nextConditionId++, sensor: sensor,
      comparison: comparison, threshold: thresholds[SENSORS.indexOf(sensor)].toString() };
    this.conditionInputs = this.conditionInputs.concat([added]);
  }

  private updateCondition(id: number, sensor: Sensor, comparison: Comparison, threshold: string): void {
    this.conditionInputs = this.conditionInputs.map((item: ConditionInput): ConditionInput => {
      if (item.id !== id) {
        return item;
      }
      return { id: id, sensor: sensor, comparison: comparison, threshold: threshold };
    });
  }

  private async finishEditor(): Promise<void> {
    const inputs = this.conditionInputs;
    const invalid = inputs.findIndex((item: ConditionInput): boolean =>
      !/^\d+$/.test(item.threshold.trim()) || Number(item.threshold) > sensorMax(item.sensor));
    if (invalid >= 0) {
      this.setMessage('条件 ' + (invalid + 1) + ' 的阈值须为 0–' + sensorMax(inputs[invalid].sensor) +
        ' 的整数。', true);
      return;
    }
    const conditions = inputs.map((item: ConditionInput): SensorCondition => {
      return { sensor: item.sensor, comparison: item.comparison, threshold: Number(item.threshold) };
    });
    const first = conditions[0];
    const draft: RuleDraft = { name: this.ruleName, sensor: first.sensor, comparison: first.comparison,
      threshold: first.threshold, device: this.device, turnOn: this.turnOn,
      matchMode: this.matchMode, additionalConditions: conditions.slice(1) };
    if (await this.commit(state => this.engine.saveRule(state, this.editingId, draft), '规则已保存。')) {
      this.editing = false;
    }
  }

  private showPreview(index: number): void {
    this.previewCase = index;
    const reading = index === 0 ? this.snapshot.reading : PRESETS[index - 1].reading;
    this.previewResult = this.engine.preview(this.snapshot, reading);
  }

  private confirmDelete(rule: Rule): void {
    this.getUIContext().showAlertDialog({
      title: '删除规则',
      message: '删除「' + rule.condition.name + '」？',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除', fontColor: WARN,
        action: () => { this.commit(state => this.engine.deleteRule(state, rule.id), '规则已删除。'); }
      }
    });
  }

  private visibleLogs(): EventLog[] {
    return this.snapshot.logs.filter((log: EventLog): boolean =>
      this.logFilter === 'all' || this.logFilter === log.kind);
  }

  private displayTime(at: number): string {
    const date = new Date(at);
    const min = date.getMinutes().toString().padStart(2, '0');
    const sec = date.getSeconds().toString().padStart(2, '0');
    return (date.getMonth() + 1) + '/' + date.getDate() + ' ' + date.getHours().toString().padStart(2, '0') +
      ':' + min + ':' + sec;
  }

  @Builder smallButton(label: string, tap: () => void, strong: boolean = false, enabled: boolean = true) {
    Button(label, { type: ButtonType.Capsule })
      .height(38).padding({ left: 13, right: 13 }).fontSize(13).fontWeight(FontWeight.Medium)
      .fontColor(strong ? '#FFFFFF' : FOREST).backgroundColor(strong ? FOREST : MINT)
      .enabled(!this.busy && enabled).opacity(enabled ? 1 : 0.42).onClick(tap)
  }

  @Builder header(title: string, subtitle: string) {
    Column({ space: 5 }) {
      Text(title).fontSize(29).fontWeight(FontWeight.Bold).fontColor(INK)
      Text(subtitle).fontSize(13).fontColor(MUTED)
    }.alignItems(HorizontalAlign.Start).width('100%').padding({ top: 12, bottom: 4 })
  }

  @Builder banner() {
    if (this.message.length > 0) {
      Text(this.message).width('100%').padding(12).borderRadius(12).fontSize(13)
        .fontColor(this.hasError ? WARN : FOREST).backgroundColor(this.hasError ? '#F9E7E0' : MINT)
    }
  }

  @Builder hero() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Image(this.snapshot.devices.lamp ? $rawfile('greenhouse_lit.jpg') : $rawfile('greenhouse_unlit.jpg'))
        .width('100%').height('100%').objectFit(ImageFit.Cover).alt($rawfile('greenhouse_unlit.jpg'))
        .accessibilityLevel('no')
      Column().width('100%').height('100%').linearGradient({
        direction: GradientDirection.Bottom,
        colors: [['#000B241B', 0.25], ['#620B241B', 0.59], ['#F20B241B', 1]]
      })
      Column({ space: 5 }) {
        Text(this.snapshot.history[0]?.label ?? '当前环境').fontSize(12).fontColor('#E7F6E7')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ top: 4, bottom: 4, left: 8, right: 8 })
          .backgroundColor('#C02C4B3C').border({ width: 1, color: '#628C77' }).borderRadius(7)
        Text(this.runningDeviceNames().length + ' 台设备运行中')
          .fontSize(28).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
        Text(this.runningDeviceText()).fontSize(13).fontColor('#E0EDE0').maxLines(2)
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 15, right: 15, bottom: 15 })
    }.width('100%').height(164).clip(true).backgroundColor(FOREST).borderRadius(20)
  }

  private runningDeviceNames(): string[] {
    return DEVICES.filter((device: Device): boolean => readDevice(this.snapshot.devices, device))
      .map((device: Device): string => deviceName(device));
  }

  private runningDeviceText(): string {
    const names = this.runningDeviceNames();
    return names.length > 0 ? names.join('、') + '已开启' : '排风、灌溉与补光均已关闭';
  }

  private latestDeviceEvent(): EventLog | undefined {
    return this.snapshot.logs.find((event: EventLog): boolean =>
      event.kind === LogKind.Automation || event.kind === LogKind.Manual);
  }

  @Builder consoleHeader() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Image($r('app.media.app_icon')).width(27).height(27).borderRadius(8).accessibilityLevel('no')
        Text('青屿温室').fontColor(INK).fontSize(15).fontWeight(FontWeight.Bold)
      }.width('100%')
      Text('控制台').fontColor(INK).fontSize(30).fontWeight(FontWeight.Bold)
    }.alignItems(HorizontalAlign.Start).width('100%').padding({ top: 10 })
  }

  @Builder automationStatus() {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        Circle().width(7).height(7).fill(this.latestDeviceEvent() ? '#4D886D' : '#879B91')
        Text(this.latestDeviceEvent()?.kind === LogKind.Manual ? '手动控制' : '自动联动')
          .fontSize(15).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
        if (this.latestDeviceEvent()) {
          Text(this.displayTime(this.latestDeviceEvent()?.at ?? 0)).fontSize(11).fontColor(MUTED)
        }
      }.width('100%')
      if (this.latestDeviceEvent()?.kind === LogKind.Automation) {
        Text('环境读数  →  规则判断  →  设备响应').fontSize(11).fontColor(FOREST)
          .padding({ left: 8, right: 8, top: 2, bottom: 2 }).backgroundColor('#F1F8EF').borderRadius(6)
      }
      Text(this.latestDeviceEvent()?.message ?? '选择一个采样场景，查看规则执行结果。')
        .fontSize(12).fontColor(FOREST)
    }.width('100%').alignItems(HorizontalAlign.Start).padding(10)
      .backgroundColor('#DFEDE3').border({ width: 1, color: '#C4DCCD' }).borderRadius(13)
  }

  private visibleDevices(): DeviceRowState[] {
    const devices = this.snapshot.devices;
    const revision = this.controlRevision;
    return DEVICES.map((id: Device): DeviceRowState => {
      return { id: id, isOn: readDevice(devices, id), revision: revision };
    });
  }

  @Builder deviceRow(id: Device, isOn: boolean) {
    Row({ space: 8 }) {
      Text(deviceName(id)).fontSize(14).fontWeight(FontWeight.Medium).fontColor(INK).layoutWeight(1)
      Text(isOn ? '运行中' : '已关闭').fontSize(11).fontColor(isOn ? FOREST : MUTED)
      Toggle({ type: ToggleType.Switch, isOn: isOn }).selectedColor('#38765B')
        .switchStyle({ unselectedColor: '#CCDCD0' })
        .accessibilityText(deviceName(id)).enabled(!this.busy)
        .onChange((on: boolean) => {
          if (on !== readDevice(this.snapshot.devices, id)) {
            this.commit(state => this.engine.manual(state, id, on), deviceName(id) + '状态已保存。');
          }
        })
    }.width('100%').constraintSize({ minHeight: 40 })
  }

  @Builder sliderRow(sensor: Sensor, value: number, change: (value: number) => void) {
    Column({ space: 1 }) {
      Row() {
        Text(sensorName(sensor)).fontColor(INK).fontSize(14).layoutWeight(1)
        Text(value + ' ' + sensorUnit(sensor)).fontColor(FOREST).fontSize(14)
      }.width('100%')
      Slider({ value: value, min: 0, max: sensorMax(sensor), step: sensor === Sensor.Light ? 100 : 1 })
        .selectedColor(FOREST).trackColor(MINT).accessibilityText(sensorName(sensor))
        .onChange((next: number) => { change(next); })
    }.width('100%')
  }

  @Builder dashboard() {
    Scroll() {
      Column({ space: 9 }) {
        this.consoleHeader()
        this.hero()
        Row({ space: 8 }) {
          SensorTile({ caption: '温度', value: this.snapshot.reading.temperature, unit: '°C', accent: '#B77051' })
          SensorTile({ caption: '土壤湿度', value: this.snapshot.reading.humidity, unit: '%', accent: '#59888D' })
          SensorTile({ caption: '光照', value: this.snapshot.reading.light, unit: 'lx', accent: '#AA792D' })
        }.width('100%')
        Column({ space: 7 }) {
          Row() {
            Text('模拟采样').fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
            Button(this.custom ? '收起' : '自定义', { type: ButtonType.Capsule })
              .height(32).fontSize(12).fontColor(FOREST).backgroundColor(MINT)
              .padding({ left: 11, right: 11 }).enabled(!this.busy).onClick(() => { this.openCustom(); })
          }.width('100%')
          Row({ space: 3 }) {
            ForEach(PRESETS, (preset: Preset) => {
              Button(preset.name, { type: ButtonType.Normal }).layoutWeight(1).height(34).borderRadius(8)
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor(INK).padding({ left: 2, right: 2 })
                .backgroundColor(this.snapshot.history[0]?.label === preset.name ? PAPER : MINT)
                .enabled(!this.busy).onClick(() => { this.runSample(preset.reading, preset.name); })
            }, (preset: Preset): string => preset.name)
          }.width('100%').padding(4).backgroundColor(MINT).borderRadius(11)
          if (this.custom) {
            this.sliderRow(Sensor.Temperature, this.simTemp, (value: number) => { this.simTemp = value; })
            this.sliderRow(Sensor.Humidity, this.simHumidity, (value: number) => { this.simHumidity = value; })
            this.sliderRow(Sensor.Light, this.simLight, (value: number) => { this.simLight = value; })
            this.smallButton('应用当前读数', () => {
              const reading: Reading = { temperature: this.simTemp, humidity: this.simHumidity, light: this.simLight };
              this.runSample(reading, '自定义采样');
            }, true)
          }
        }.width('100%').padding(11).borderRadius(14).border({ width: 1, color: LINE })
          .backgroundColor(PAPER).alignItems(HorizontalAlign.Start)
        this.automationStatus()
        Column({ space: 2 }) {
          Text('设备控制').fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK).margin({ bottom: 3 })
          ForEach(this.visibleDevices(), (device: DeviceRowState, index: number) => {
            if (index > 0) {
              Divider().color(LINE)
            }
            this.deviceRow(device.id, device.isOn)
          }, (device: DeviceRowState): string => device.id + '-' + device.isOn + '-' + device.revision)
        }.width('100%').alignItems(HorizontalAlign.Start).padding(11)
          .backgroundColor(PAPER).border({ width: 1, color: LINE }).borderRadius(14)
        Column({ space: 8 }) {
          Row({ space: 10 }) {
            Column({ space: 3 }) {
              Text('电脑仿真平台').fontSize(16).fontWeight(FontWeight.Bold).fontColor(INK)
              Text('读取平台读数并回传设备状态').fontSize(12).fontColor(MUTED)
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            this.smallButton('采样并回传', () => { this.syncPlatform(true); }, true)
          }.width('100%')
          if (this.snapshot.pendingDelivery) {
            Row({ space: 10 }) {
              Text('待回传 · ' + this.snapshot.pendingDelivery?.label).fontSize(12).fontColor(INK).layoutWeight(1)
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
              this.smallButton('重发回传', () => { this.syncPlatform(false); })
            }.width('100%').padding(8).backgroundColor(WARM).borderRadius(10)
          }
        }.width('100%').padding(11).backgroundColor(PAPER).border({ width: 1, color: LINE }).borderRadius(14)
        this.banner()
      }.padding({ left: 16, right: 16, bottom: 20 })
        .constraintSize({ maxWidth: 580 }).width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.Top)
  }

  @Builder choice(label: string, selected: boolean, choose: () => void) {
    Button(label).padding({ left: 12, right: 12 }).height(38).fontSize(13)
      .fontColor(selected ? '#FFFFFF' : FOREST).backgroundColor(selected ? FOREST : MINT)
      .enabled(!this.busy).onClick(choose)
  }

  @Builder conditionInput(item: ConditionInput, index: number) {
    Column({ space: 8 }) {
      Row() {
        Text('条件 ' + (index + 1)).fontSize(14).fontWeight(FontWeight.Medium).fontColor(INK).layoutWeight(1)
        if (this.conditionInputs.length > 1) {
          this.smallButton('移除', () => {
            this.conditionInputs = this.conditionInputs.filter((input: ConditionInput): boolean => input.id !== item.id);
          })
        }
      }.width('100%')
      Row({ space: 6 }) {
        Select(SENSOR_OPTIONS).selected(SENSORS.indexOf(item.sensor)).value(sensorName(item.sensor))
          .accessibilityText('条件 ' + (index + 1) + ' 的传感指标')
          .onSelect((option: number) => {
            const sensor = SENSORS[option];
            if (sensor !== item.sensor) {
                this.updateCondition(item.id, sensor, item.comparison, '');
              }
          })
        Select([{ value: '≥' }, { value: '≤' }])
          .selected(item.comparison === Comparison.AtLeast ? 0 : 1)
          .value(item.comparison === Comparison.AtLeast ? '≥' : '≤')
          .accessibilityText('条件 ' + (index + 1) + ' 的比较符号')
          .onSelect((option: number) => {
            const input = this.conditionInputs.find((row: ConditionInput): boolean => row.id === item.id);
            if (input) {
              this.updateCondition(item.id, item.sensor, option === 0 ? Comparison.AtLeast : Comparison.AtMost,
                input.threshold);
            }
          })
        TextInput({ placeholder: '0–' + sensorMax(item.sensor), text: item.threshold }).type(InputType.Number)
          .height(42).backgroundColor(PAPER).fontColor(INK).layoutWeight(1).maxLength(5)
          .accessibilityText('条件 ' + (index + 1) + ' 的阈值')
          .onChange((value: string) => { this.updateCondition(item.id, item.sensor, item.comparison, value); })
        Text(sensorUnit(item.sensor)).fontSize(12).fontColor(MUTED)
      }.width('100%')
    }.width('100%').padding(10).backgroundColor(BG).borderRadius(12)
  }

  @Builder editor() {
    Column({ space: 10 }) {
      Text(this.editingId === 0 ? '新建规则' : '编辑规则').fontSize(19).fontWeight(FontWeight.Bold).fontColor(INK)
      TextInput({ placeholder: '规则名称', text: this.ruleName }).height(46).backgroundColor(BG)
        .fontColor(INK).maxLength(24).onChange((value: string) => { this.ruleName = value; })
      Row() {
        Text('触发条件').fontSize(14).fontColor(MUTED).layoutWeight(1)
        if (this.conditionInputs.length > 1) {
          Select([{ value: '全部满足' }, { value: '任一满足' }])
            .value(this.matchMode === MatchMode.All ? '全部满足' : '任一满足')
            .selected(this.matchMode === MatchMode.All ? 0 : 1).accessibilityText('条件组合')
            .onSelect((index: number) => { this.matchMode = index === 0 ? MatchMode.All : MatchMode.Any; })
        }
      }.width('100%')
      ForEach(this.conditionInputs, (item: ConditionInput, index: number) => {
        this.conditionInput(item, index)
      }, (item: ConditionInput, index: number): string => item.id + ':' + index + ':' + item.sensor + ':' +
        item.comparison + ':' + (this.conditionInputs.length > 1))
      this.smallButton('添加条件', () => { this.addCondition(); }, false,
        this.conditionInputs.length < CONDITION_LIMIT)
      Text('执行设备动作').fontSize(13).fontColor(MUTED)
      Row({ space: 8 }) {
        Select(DEVICE_OPTIONS).selected(DEVICES.indexOf(this.device)).value(deviceName(this.device))
          .accessibilityText('目标设备').onSelect((index: number) => { this.device = DEVICES[index]; })
        Select([{ value: '开启' }, { value: '关闭' }]).value(this.turnOn ? '开启' : '关闭')
          .selected(this.turnOn ? 0 : 1).accessibilityText('设备动作')
          .onSelect((index: number) => { this.turnOn = index === 0; })
      }
      Row({ space: 8 }) {
        this.smallButton('取消', () => { this.editing = false; this.message = ''; })
        this.smallButton('保存规则', () => { this.finishEditor(); }, true)
      }.width('100%').justifyContent(FlexAlign.End).margin({ top: 4 })
    }.width('100%').alignItems(HorizontalAlign.Start).padding(15).backgroundColor(PAPER).borderRadius(18)
  }

  @Builder ruleCard(rule: Rule, index: number) {
    Column({ space: 9 }) {
      Row({ space: 8 }) {
        Column({ space: 4 }) {
          Text('优先级 ' + (index + 1)).fontSize(11).fontColor(MUTED)
          Text(rule.condition.name).fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: rule.enabled }).selectedColor(FOREST)
          .accessibilityText(rule.condition.name + '启用状态').enabled(!this.busy)
          .onChange((on: boolean) => {
            if (on !== rule.enabled) {
              this.commit(state => this.engine.enableRule(state, rule.id), on ? '规则已启用。' : '规则已停用。');
            }
          })
      }.width('100%')
      Text(ruleCondition(rule.condition) + '  →  ' + ruleAction(rule.condition)).fontSize(14).fontColor(FOREST)
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
        this.smallButton('上移', () => {
          this.commit(state => this.engine.moveRule(state, rule.id, -1), '优先级已调整。');
        }, false, index > 0)
        this.smallButton('下移', () => {
          this.commit(state => this.engine.moveRule(state, rule.id, 1), '优先级已调整。');
        }, false, index < this.snapshot.rules.length - 1)
        this.smallButton('编辑', () => { this.startEditor(rule); })
        this.smallButton('删除', () => { this.confirmDelete(rule); })
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start).padding(14).backgroundColor(PAPER).borderRadius(16)
  }

  @Builder rulesPage() {
    Scroll() {
      Column({ space: 12 }) {
        if (this.previewResult) {
          this.header('规则预演', '以当前规则试算设备状态')
          Row({ space: 8 }) {
            Select(PREVIEW_OPTIONS).selected(this.previewCase)
              .value(this.previewCase === 0 ? '当前读数' : PRESETS[this.previewCase - 1].name)
              .accessibilityText('预演场景').onSelect((index: number) => { this.showPreview(index); })
            Blank()
            this.smallButton('返回规则', () => { this.previewResult = undefined; })
          }.width('100%')
          RulePreview({ report: this.previewResult })
        } else if (this.editing) {
          this.header('联动规则', '同一设备只执行最靠前的匹配规则')
          this.banner()
          this.editor()
        } else {
          this.header('联动规则', '同一设备只执行最靠前的匹配规则')
          this.banner()
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(7), cross: LengthMetrics.vp(7) } }) {
            this.smallButton('新建规则', () => { this.startEditor(); }, true, this.snapshot.rules.length < RULE_LIMIT)
            this.smallButton('评估当前读数', () => {
              this.commit(state => this.engine.evaluate(state), '已评估当前读数，结果见执行记录。');
            })
            this.smallButton('规则预演', () => { this.showPreview(0); })
          }.width('100%')
          Text('规则 ' + this.snapshot.rules.length + ' / ' + RULE_LIMIT).fontSize(12).fontColor(MUTED)
          if (this.snapshot.rules.length === 0) {
            Text('还没有规则，可以新建一条自动联动规则。').fontSize(14).fontColor(MUTED)
              .padding(16).width('100%').borderRadius(16).backgroundColor(PAPER)
          }
          ForEach(this.snapshot.rules, (rule: Rule, index: number) => {
            this.ruleCard(rule, index)
          }, (rule: Rule, index: number): string => JSON.stringify(rule) + ':' + index + ':' +
            this.snapshot.rules.length + '-' + this.controlRevision)
        }
      }.padding({ left: 16, right: 16, bottom: 20 })
        .constraintSize({ maxWidth: 580 }).width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.Top)
  }

  @Builder trendPage() {
    Scroll() {
      Column({ space: 12 }) {
        this.header('环境趋势', '本地保留最近 ' + HISTORY_LIMIT + ' 次环境采样')
        TrendPanel({ samples: this.snapshot.history })
      }.padding({ left: 16, right: 16, bottom: 20 })
        .constraintSize({ maxWidth: 580 }).width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.Top)
  }

  @Builder logsPage() {
    Scroll() {
      Column({ space: 11 }) {
        this.header('执行记录', '本地保存最近 60 条记录')
        Scroll() {
          Row({ space: 7 }) {
            this.choice('全部', this.logFilter === 'all', () => { this.logFilter = 'all'; })
            ForEach(LOG_KINDS, (item: LogKind) => {
              this.choice(logLabel(item), this.logFilter === item, () => { this.logFilter = item; })
            }, (item: LogKind): string => item)
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
        if (this.visibleLogs().length === 0) {
          Text('暂无此类记录').fontSize(14).fontColor(MUTED)
            .padding(16).width('100%').backgroundColor(PAPER).borderRadius(16)
        }
        ForEach(this.visibleLogs(), (log: EventLog) => {
          Column({ space: 7 }) {
            Row() {
              Text(logLabel(log.kind)).fontSize(12).fontWeight(FontWeight.Bold).fontColor(FOREST)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(8).backgroundColor(MINT)
              Blank()
              Text(this.displayTime(log.at)).fontSize(12).fontColor(MUTED)
            }.width('100%')
            Text(log.message).fontSize(14).fontColor(INK)
          }.width('100%').alignItems(HorizontalAlign.Start).padding(13).borderRadius(15).backgroundColor(PAPER)
        }, (log: EventLog): string => log.id.toString())
      }.padding({ left: 16, right: 16, bottom: 20 })
        .constraintSize({ maxWidth: 580 }).width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.Top)
  }

  @Builder navLabel(label: string, index: number) {
    Column({ space: 3 }) {
      SymbolGlyph(NAV_ICONS[index]).fontSize(18).fontColor([this.tab === index ? FOREST : MUTED])
        .accessibilityLevel('no')
      Text(label).fontSize(12).fontWeight(this.tab === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.tab === index ? FOREST : MUTED)
    }.justifyContent(FlexAlign.Center).height(47).width('88%')
      .borderRadius(11).backgroundColor(this.tab === index ? MINT : PAPER)
  }

  build() {
    Column() {
      if (this.ready) {
        Tabs({ barPosition: BarPosition.End, index: this.tab }) {
          TabContent() { this.dashboard() }.tabBar(this.navLabel('控制台', 0))
          TabContent() { this.rulesPage() }.tabBar(this.navLabel('规则', 1))
          TabContent() { this.trendPage() }.tabBar(this.navLabel('趋势', 2))
          TabContent() { this.logsPage() }.tabBar(this.navLabel('记录', 3))
        }.width('100%').height('100%').barHeight(62).barBackgroundColor(PAPER)
          .divider({ strokeWidth: 1, color: LINE }).scrollable(false)
          .onChange((index: number) => {
            this.tab = index;
            if (index !== 1) {
              this.previewResult = undefined;
            }
          })
      } else {
        Column({ space: 14 }) {
          Text('青屿温室').fontSize(29).fontWeight(FontWeight.Bold).fontColor(INK)
          Text(this.loading ? '正在读取本地存档…' : this.message).fontSize(14).fontColor(MUTED)
          if (!this.loading) {
            this.smallButton('重新读取', () => { this.load(); }, true)
          }
        }.width('100%').height('100%').justifyContent(FlexAlign.Center)
      }
    }.width('100%').height('100%').backgroundColor(BG)
  }
}
