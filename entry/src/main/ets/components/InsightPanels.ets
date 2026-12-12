import {
  conditionText, DecisionStatus, Device, DEVICES, deviceName, HISTORY_LIMIT, readDevice, readSensor,
  Sensor, sensorName, sensorUnit, SENSORS, summarizeSamples
} from '../domain/Models';
import type { ConditionCheck, PreviewResult, RuleDecision, SamplePoint, SampleRecord, SampleSeries } from '../domain/Models';

import { PAPER, INK, MUTED, FOREST, MINT, LINE, SUN } from './Palette';

const AMBER = '#77512D';
const AMBER_BG = '#F8E4CC';

const METRICS: SelectOption[] = SENSORS.map((item: Sensor): SelectOption => {
  return { value: sensorName(item) };
});

function shortTime(at: number): string {
  const time = new Date(at);
  return (time.getMonth() + 1) + '/' + time.getDate() + ' ' +
    time.getHours().toString().padStart(2, '0') + ':' + time.getMinutes().toString().padStart(2, '0');
}

function decisionLabel(status: DecisionStatus): string {
  switch (status) {
    case DecisionStatus.Disabled: return '已停用';
    case DecisionStatus.NotMatched: return '未命中';
    case DecisionStatus.Shadowed: return '优先级覆盖';
    case DecisionStatus.Unchanged: return '保持现状';
    case DecisionStatus.Change: return '将切换';
  }
}

@Component
export struct RulePreview {
  @Prop report: PreviewResult = {
    devices: { fan: false, pump: false, lamp: false }, decisions: [], matched: 0, changed: 0, skipped: 0
  };

  build() {
    Column({ space: 10 }) {
      Column({ space: 9 }) {
        Text('预计设备状态').fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK)
        Row({ space: 6 }) {
          ForEach(DEVICES, (item: Device) => {
            Text(deviceName(item) + (readDevice(this.report.devices, item) ? ' · 开' : ' · 关'))
              .fontSize(12).fontColor(FOREST).textAlign(TextAlign.Center).layoutWeight(1)
              .padding({ top: 7, bottom: 7 }).borderRadius(6).backgroundColor(MINT)
          }, (item: Device): string => item + ':' + readDevice(this.report.devices, item))
        }.width('100%')
        Text('命中 ' + this.report.matched + ' 条 · 切换 ' + this.report.changed +
          ' 台 · 优先级覆盖 ' + this.report.skipped + ' 条').fontSize(13).fontColor(MUTED)
      }.width('100%').padding(14).borderRadius(6).backgroundColor(PAPER).alignItems(HorizontalAlign.Start)

      if (this.report.decisions.length === 0) {
        Text('还没有规则可预演').fontSize(14).fontColor(MUTED)
          .width('100%').padding(14).borderRadius(6).backgroundColor(PAPER)
      }
      ForEach(this.report.decisions, (decision: RuleDecision) => {
        Column({ space: 8 }) {
          Row({ space: 9 }) {
            Text(decision.name).fontSize(16).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
            Text(decisionLabel(decision.status))
              .fontSize(12).fontColor(decision.status === DecisionStatus.Shadowed ? AMBER : FOREST)
              .backgroundColor(decision.status === DecisionStatus.Shadowed ? AMBER_BG : MINT)
              .borderRadius(8).padding({ left: 8, right: 8, top: 4, bottom: 4 })
          }.width('100%')
          Text('目标动作 · ' + deviceName(decision.target) + (decision.turnOn ? '开启' : '关闭'))
            .fontSize(13).fontColor(MUTED)
          if (decision.blockedBy.length > 0) {
            Text('同一设备由「' + decision.blockedBy + '」优先处理').fontSize(13).fontColor(AMBER)
          }
          ForEach(decision.checks, (check: ConditionCheck) => {
            Text((check.matched ? '满足' : '未满足') + ' · ' + conditionText(check.condition) +
              ' · 输入 ' + check.value + ' ' + sensorUnit(check.condition.sensor))
              .fontSize(13).fontColor(check.matched ? FOREST : MUTED)
          }, (check: ConditionCheck, index: number): string => index.toString())
        }.width('100%').padding(14).borderRadius(6).backgroundColor(PAPER).alignItems(HorizontalAlign.Start)
      }, (decision: RuleDecision): string => JSON.stringify(decision))
    }.width('100%')
  }
}

@Component
struct TrendMetric {
  @Prop label: string = '';
  @Prop value: string = '';

  build() {
    Column({ space: 5 }) {
      Text(this.label).fontSize(12).fontColor(MUTED)
      Text(this.value).fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK).maxLines(1).minFontSize(13)
    }.alignItems(HorizontalAlign.Start).padding(10).backgroundColor(MINT).borderRadius(6).layoutWeight(1)
  }
}

@Component
export struct TrendPanel {
  @Prop @Watch('updateSeries') samples: SampleRecord[] = [];
  @State sensor: Sensor = Sensor.Temperature;
  @State windowSize: number = 12;
  @State series: SampleSeries = { points: [], minimum: 0, maximum: 0, average: 0 };

  aboutToAppear(): void {
    this.updateSeries();
  }

  private updateSeries(): void {
    this.series = summarizeSamples(this.samples, this.sensor, this.windowSize);
  }

  private barHeight(value: number): number {
    const range = this.series.maximum - this.series.minimum;
    return range === 0 ? 42 : 8 + 66 * (value - this.series.minimum) / range;
  }

  build() {
    Column({ space: 12 }) {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Select(METRICS).value(sensorName(this.sensor)).selected(SENSORS.indexOf(this.sensor))
            .accessibilityText('趋势指标')
            .onSelect((index: number) => {
              this.sensor = SENSORS[index];
              this.updateSeries();
            })
          Blank()
          Select([{ value: '最近 12 次' }, { value: '最近 48 次' }])
            .value('最近 ' + this.windowSize + ' 次').selected(this.windowSize === 12 ? 0 : 1)
            .accessibilityText('趋势范围')
            .onSelect((index: number) => {
              this.windowSize = index === 0 ? 12 : HISTORY_LIMIT;
              this.updateSeries();
            })
        }.width('100%')
        if (this.series.points.length === 0) {
          Text('完成一次模拟或平台采样后，这里会显示趋势。')
            .width('100%').fontSize(14).fontColor(MUTED).padding({ top: 8, bottom: 8 })
        } else {
          Row({ space: 6 }) {
            TrendMetric({ label: '最低', value: this.series.minimum + ' ' + sensorUnit(this.sensor) })
            TrendMetric({ label: '平均', value: this.series.average.toFixed(1) + ' ' + sensorUnit(this.sensor) })
            TrendMetric({ label: '最高', value: this.series.maximum + ' ' + sensorUnit(this.sensor) })
          }.width('100%')
          Row({ space: 2 }) {
            ForEach(this.series.points, (point: SamplePoint) => {
              Column() {
                Rect().height(this.barHeight(point.value)).width('100%').fill(point.id === this.samples[0]?.id ? SUN : FOREST).radius(1)
              }.height(76).justifyContent(FlexAlign.End).layoutWeight(1)
            }, (point: SamplePoint): string => point.id + ':' + point.value + ':' +
              this.series.minimum + ':' + this.series.maximum + ':' + this.samples[0]?.id)
          }.width('100%').padding({ bottom: 1 }).border({ width: { bottom: 1 }, color: LINE })
            .accessibilityText(sensorName(this.sensor) + '采样趋势，' + this.series.points.length + ' 个数据点')
          Row() {
            Text('较早').fontSize(11).fontColor(MUTED)
            Blank()
            Text('较新 · ' + this.series.points.length + ' 个样本').fontSize(11).fontColor(MUTED)
          }.width('100%')
          Text('橙色为最新一次，柱高按本段最低和最高值缩放').fontSize(11).fontColor(MUTED)
        }
      }.width('100%').padding(14).backgroundColor(PAPER).borderRadius(6).alignItems(HorizontalAlign.Start)

      if (this.samples.length > 0) {
        Text('最近采样').fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK).width('100%')
        ForEach(this.samples.slice(0, 6), (sample: SampleRecord) => {
          Row({ space: 8 }) {
            Column({ space: 4 }) {
              Text(sample.label).fontSize(14).fontWeight(FontWeight.Medium).fontColor(INK)
              Text(shortTime(sample.at)).fontSize(12).fontColor(MUTED)
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            Text(readSensor(sample.reading, this.sensor) + ' ' + sensorUnit(this.sensor))
              .fontSize(15).fontWeight(FontWeight.Medium).fontColor(FOREST)
          }.width('100%').padding({ top: 3, bottom: 12 }).border({ width: { bottom: 1 }, color: LINE })
        }, (sample: SampleRecord): string => sample.id + ':' + this.sensor)
      }
    }.width('100%')
  }
}
