import { LengthMetrics } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GreenhouseEngine, RULE_LIMIT } from '../domain/GreenhouseEngine';
import {
  Comparison, Device, DEVICES, deviceName, EventLog, initialSnapshot, logLabel, LogKind, LOG_KINDS,
  Reading, readDevice, readSensor, Rule, ruleAction, ruleCondition, RuleDraft, defaultDraft,
  Sensor, sensorMax, sensorName, sensorUnit, SENSORS, Snapshot
} from '../domain/Models';
import { PreferencesStore } from '../data/PreferencesStore';
import { SimulatorClient } from '../data/SimulatorClient';
import { SimulatorHttpTransport } from '../data/SimulatorHttpTransport';

const BG = '#F4F6EE';
const PAPER = '#FFFFFF';
const INK = '#15342A';
const MUTED = '#52665D';
const FOREST = '#104B3D';
const MINT = '#E1EEDD';
const LIME = '#D6EEA4';
const LINE = '#E3E9DE';
const WARN = '#9B382A';
const WARM = '#F8E4CC';
const BLUE = '#DFEBED';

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

const PRESETS: Preset[] = [
  new Preset('晴热干燥', { temperature: 34, humidity: 28, light: 6400 }),
  new Preset('阴雨低光', { temperature: 23, humidity: 68, light: 1100 }),
  new Preset('日常环境', { temperature: 24, humidity: 54, light: 4200 })
];

@Component
struct SensorTile {
  @Prop caption: string = '';
  @Prop value: string = '';
  @Prop unit: string = '';
  @Prop tint: string = MINT;

  build() {
    Column({ space: 8 }) {
      Text(this.caption).fontSize(13).fontColor(MUTED).maxLines(1)
      Row({ space: 4 }) {
        Text(this.value).fontSize(24).fontWeight(FontWeight.Bold).fontColor(INK).maxLines(1)
          .minFontSize(16).maxFontSize(24)
        Text(this.unit).fontSize(11).fontColor(MUTED)
      }.alignItems(VerticalAlign.Bottom)
    }.alignItems(HorizontalAlign.Start).padding(12).layoutWeight(1)
      .constraintSize({ minHeight: 77 }).backgroundColor(this.tint).borderRadius(16)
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
  @State sensor: Sensor = Sensor.Temperature;
  @State comparison: Comparison = Comparison.AtLeast;
  @State threshold: string = '';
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

  private async samplePlatform(): Promise<void> {
    const store = this.store;
    if (!store || !this.ready || this.busy) {
      return;
    }
    this.busy = true;
    let failureMessage = '平台采样失败。请检查电脑端服务和调试端口。';
    try {
      const sample = await this.simulator.readSample();
      const next = this.engine.simulate(this.snapshot, sample.reading, '平台 · ' + sample.label);
      failureMessage = '平台数据已读取，本地存档失败。请再试一次。';
      await store.save(next);
      this.snapshot = next;
      failureMessage = '本地联动已保存，平台回传失败。请再试一次。';
      await this.simulator.publish(sample.id, next.devices);
      this.setMessage('平台采样已联动，设备状态已回传。', false);
    } catch (error) {
      const reason = error as Error;
      hilog.warn(0x1600, 'Qingyu', 'Simulator: %{public}s', reason.message);
      this.setMessage(failureMessage, true);
    } finally {
      this.busy = false;
    }
  }

  private startEditor(rule?: Rule): void {
    const draft: RuleDraft = rule ? rule.condition : defaultDraft();
    this.editingId = rule ? rule.id : 0;
    this.ruleName = draft.name;
    this.sensor = draft.sensor;
    this.comparison = draft.comparison;
    this.threshold = draft.threshold.toString();
    this.device = draft.device;
    this.turnOn = draft.turnOn;
    this.message = '';
    this.editing = true;
  }

  private async finishEditor(): Promise<void> {
    if (!/^\d+$/.test(this.threshold.trim())) {
      this.setMessage('请输入有效的整数阈值。', true);
      return;
    }
    const draft: RuleDraft = { name: this.ruleName, sensor: this.sensor, comparison: this.comparison,
      threshold: Number(this.threshold), device: this.device, turnOn: this.turnOn };
    if (await this.commit(state => this.engine.saveRule(state, this.editingId, draft), '规则已保存。')) {
      this.editing = false;
    }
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
    Stack({ alignContent: Alignment.End }) {
      Circle().width(174).height(174).fill('#216352').position({ x: '65%', y: 18 })
      Circle().width(104).height(104).fill('#2E755F').position({ x: '78%', y: 48 })
      Column({ space: 8 }) {
        Text('环境概览').fontSize(13).fontColor(LIME).fontWeight(FontWeight.Medium)
        Text(DEVICES.filter((device: Device): boolean => readDevice(this.snapshot.devices, device)).length +
          ' / 3 台设备运行中').fontSize(26).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
        Text(this.snapshot.rules.filter((rule: Rule): boolean => rule.enabled).length +
          ' 条启用规则 · 本地模拟').fontSize(13).fontColor('#CCE1D8')
      }.width('100%').alignItems(HorizontalAlign.Start).padding(20)
    }.width('100%').clip(true).backgroundColor(FOREST).borderRadius(22)
  }

  private visibleDevices(): DeviceRowState[] {
    const devices = this.snapshot.devices;
    const revision = this.controlRevision;
    return DEVICES.map((id: Device): DeviceRowState => {
      return { id: id, isOn: readDevice(devices, id), revision: revision };
    });
  }

  @Builder deviceRow(id: Device, isOn: boolean) {
    Row({ space: 12 }) {
      Text(deviceName(id).slice(0, 1)).fontSize(16).fontWeight(FontWeight.Bold).fontColor(FOREST)
        .height(38).width(38).borderRadius(12).textAlign(TextAlign.Center).backgroundColor(MINT)
      Column({ space: 3 }) {
        Text(deviceName(id)).fontSize(16).fontWeight(FontWeight.Medium).fontColor(INK)
        Text(isOn ? '运行中' : '已关闭').fontSize(12).fontColor(isOn ? FOREST : MUTED)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: isOn }).selectedColor(FOREST)
        .accessibilityText(deviceName(id)).enabled(!this.busy)
        .onChange((on: boolean) => {
          if (on !== readDevice(this.snapshot.devices, id)) {
            this.commit(state => this.engine.manual(state, id, on), deviceName(id) + '状态已保存。');
          }
        })
    }.width('100%').padding(12).borderRadius(15).backgroundColor(PAPER)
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
      Column({ space: 12 }) {
        this.header('青屿温室', '环境监测与设备控制')
        this.banner()
        this.hero()
        Row({ space: 8 }) {
          SensorTile({ caption: '温度', value: this.snapshot.reading.temperature.toString(), unit: '°C', tint: WARM })
          SensorTile({ caption: '土壤湿度', value: this.snapshot.reading.humidity.toString(), unit: '%', tint: MINT })
          SensorTile({ caption: '光照', value: this.snapshot.reading.light.toString(), unit: 'lx', tint: BLUE })
        }.width('100%')
        Column({ space: 9 }) {
          Row() {
            Text('模拟采样').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
            this.smallButton(this.custom ? '收起' : '自定义', () => { this.openCustom(); })
          }.width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(PRESETS, (preset: Preset) => {
              Button(preset.name).fontSize(13).fontColor(FOREST).backgroundColor(MINT)
                .height(36).margin({ right: 7, bottom: 5 }).padding({ left: 12, right: 12 })
                .enabled(!this.busy).onClick(() => { this.runSample(preset.reading, preset.name); })
            }, (preset: Preset): string => preset.name)
          }.width('100%')
          if (this.custom) {
            this.sliderRow(Sensor.Temperature, this.simTemp, (value: number) => { this.simTemp = value; })
            this.sliderRow(Sensor.Humidity, this.simHumidity, (value: number) => { this.simHumidity = value; })
            this.sliderRow(Sensor.Light, this.simLight, (value: number) => { this.simLight = value; })
            this.smallButton('应用当前读数', () => {
              const reading: Reading = { temperature: this.simTemp, humidity: this.simHumidity, light: this.simLight };
              this.runSample(reading, '自定义采样');
            }, true)
          }
        }.width('100%').padding(14).borderRadius(18).backgroundColor(PAPER).alignItems(HorizontalAlign.Start)
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text('电脑仿真平台').fontSize(16).fontWeight(FontWeight.Bold).fontColor(INK)
            Text('读取平台读数并回传设备状态').fontSize(12).fontColor(MUTED)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          this.smallButton('采样并回传', () => { this.samplePlatform(); }, true)
        }.width('100%').padding(14).backgroundColor(PAPER).borderRadius(18)
        Text('设备控制').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK).margin({ top: 4 })
        ForEach(this.visibleDevices(), (device: DeviceRowState) => {
          this.deviceRow(device.id, device.isOn)
        }, (device: DeviceRowState): string => device.id + '-' + device.isOn + '-' + device.revision)
      }.padding({ left: 16, right: 16, bottom: 20 })
        .constraintSize({ maxWidth: 580 }).width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.Top)
  }

  @Builder choice(label: string, selected: boolean, choose: () => void) {
    Button(label).padding({ left: 12, right: 12 }).height(38).fontSize(13)
      .fontColor(selected ? '#FFFFFF' : FOREST).backgroundColor(selected ? FOREST : MINT)
      .enabled(!this.busy).onClick(choose)
  }

  @Builder editor() {
    Column({ space: 10 }) {
      Text(this.editingId === 0 ? '新建规则' : '编辑规则').fontSize(19).fontWeight(FontWeight.Bold).fontColor(INK)
      TextInput({ placeholder: '规则名称', text: this.ruleName }).height(46).backgroundColor(BG)
        .fontColor(INK).maxLength(24).onChange((value: string) => { this.ruleName = value; })
      Text('当传感器读数满足').fontSize(13).fontColor(MUTED)
      Row({ space: 7 }) {
        ForEach(SENSORS, (item: Sensor) => {
          this.choice(sensorName(item), this.sensor === item, () => {
            if (this.sensor !== item) {
              this.sensor = item;
              this.threshold = '';
            }
          })
        }, (item: Sensor): string => item)
      }
      Row({ space: 7 }) {
        this.choice('≥', this.comparison === Comparison.AtLeast, () => { this.comparison = Comparison.AtLeast; })
        this.choice('≤', this.comparison === Comparison.AtMost, () => { this.comparison = Comparison.AtMost; })
        TextInput({ placeholder: '0–' + sensorMax(this.sensor), text: this.threshold }).type(InputType.Number)
          .height(42).backgroundColor(BG).fontColor(INK).layoutWeight(1).maxLength(5)
          .onChange((value: string) => { this.threshold = value; })
        Text(sensorUnit(this.sensor)).fontSize(13).fontColor(MUTED)
      }.width('100%')
      Text('执行设备动作').fontSize(13).fontColor(MUTED)
      Row({ space: 7 }) {
        ForEach(DEVICES, (item: Device) => {
          this.choice(deviceName(item), this.device === item, () => { this.device = item; })
        }, (item: Device): string => item)
      }
      Row({ space: 7 }) {
        this.choice('开启', this.turnOn, () => { this.turnOn = true; })
        this.choice('关闭', !this.turnOn, () => { this.turnOn = false; })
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
        this.header('联动规则', '同一设备只执行最靠前的匹配规则')
        this.banner()
        if (this.editing) {
          this.editor()
        } else {
          Row({ space: 7 }) {
            this.smallButton('新建规则', () => { this.startEditor(); }, true, this.snapshot.rules.length < RULE_LIMIT)
            this.smallButton('评估当前读数', () => {
              this.commit(state => this.engine.evaluate(state), '已评估当前读数，结果见执行记录。');
            })
            Blank()
            Text(this.snapshot.rules.length + ' / ' + RULE_LIMIT).fontSize(12).fontColor(MUTED)
          }.width('100%')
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
      Text(index === 0 ? '⌂' : index === 1 ? '⇄' : '≡')
        .fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.tab === index ? FOREST : MUTED)
      Text(label).fontSize(12).fontWeight(this.tab === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.tab === index ? FOREST : MUTED)
    }.justifyContent(FlexAlign.Center).height(49).width('88%')
      .borderRadius(16).backgroundColor(this.tab === index ? MINT : PAPER)
  }

  build() {
    Column() {
      if (this.ready) {
        Tabs({ barPosition: BarPosition.End, index: this.tab }) {
          TabContent() { this.dashboard() }.tabBar(this.navLabel('控制台', 0))
          TabContent() { this.rulesPage() }.tabBar(this.navLabel('规则', 1))
          TabContent() { this.logsPage() }.tabBar(this.navLabel('记录', 2))
        }.width('100%').height('100%').barHeight(62).barBackgroundColor(PAPER)
          .divider({ strokeWidth: 1, color: LINE }).scrollable(false)
          .onChange((index: number) => { this.tab = index; })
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
