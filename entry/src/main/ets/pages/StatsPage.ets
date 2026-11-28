import { AppStore } from '../services/AppStore';
import { TagMinutes } from '../data/CozyDatabase';
import { SceneCatalog } from '../scenes/SceneCatalog';
import { OrnamentDef } from '../scenes/SceneTypes';
import { AppTopBar, SectionTitle } from 'core-shell';
import { SegmentBar, BarRow } from '../components/CozyControls';
import { OrnamentTile } from '../sheets/SceneSheet';
import { formatDuration } from '../common/Format';

const WEEKDAYS: string[] = ['一', '二', '三', '四', '五', '六', '日'];

/** 一格统计数字。 */
@ComponentV2
export struct StatBox {
  @Param label: string = '';
  @Param value: string = '';
  @Param hint: string = '';

  build() {
    Column({ space: 4 }) {
      Text(this.label)
        .fontSize(13)
        .fontColor($r('app.color.ink_secondary'))
        .width('100%')
      Text(this.value)
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.accent_text'))
        .width('100%')
        .fontFeature('tnum')
      if (this.hint.length > 0) {
        Text(this.hint)
          .fontSize(12)
          .fontColor($r('app.color.ink_secondary'))
          .width('100%')
      }
    }
    .layoutWeight(1)
    .padding(14)
    .alignItems(HorizontalAlign.Start)
    .borderRadius(18)
    .backgroundColor($r('app.color.bg_card'))
  }
}

/** 本周专注柱状图：七根柱子，今天是强调色。 */
@ComponentV2
export struct WeekChart {
  @Param minutes: number[] = [0, 0, 0, 0, 0, 0, 0];
  @Param todayIndex: number = 0;

  private max(): number {
    let m: number = 0;
    for (let i = 0; i < this.minutes.length; i++) {
      m = Math.max(m, this.minutes[i]);
    }
    return m > 0 ? m : 1;
  }

  build() {
    Row({ space: 10 }) {
      ForEach(this.minutes, (value: number, index: number) => {
        Column({ space: 6 }) {
          Text(value > 0 ? `${value}` : '')
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
            .fontFeature('tnum')
          Row()
            .width('100%')
            .height(Math.max(4, Math.round(value / this.max() * 96)))
            .borderRadius(8)
            .backgroundColor(index === this.todayIndex ? $r('app.color.accent_strong') : $r('app.color.accent'))
          Text(WEEKDAYS[index])
            .fontSize(12)
            .fontColor(index === this.todayIndex ? $r('app.color.ink_primary') : $r('app.color.ink_secondary'))
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
        .accessibilityText(`周${WEEKDAYS[index]}专注 ${value} 分钟`)
      }, (value: number, index: number): string => `${index}_${value}`)
    }
    .width('100%')
    .alignItems(VerticalAlign.Bottom)
  }
}

/** P6 专注统计与陪伴图鉴。 */
@ComponentV2
export struct StatsPage {
  @Param store: AppStore = AppStore.getInstance();
  @Local tab: number = 0;

  private maxTag(): number {
    return this.store.tagTotals.length > 0 ? this.store.tagTotals[0].seconds : 1;
  }

  @Builder
  statsTab() {
    Column({ space: 14 }) {
      Row({ space: 12 }) {
        StatBox({ label: '今日专注', value: formatDuration(this.store.todaySeconds) })
        StatBox({ label: '累计专注', value: formatDuration(this.store.totalFocusSeconds) })
      }
      .width('100%')
      Row({ space: 12 }) {
        StatBox({ label: '连续陪伴', value: `${this.store.streakDays} 天`, hint: '今天专注过才算连续' })
        StatBox({ label: '星光余额', value: `✦ ${this.store.starBalance}`, hint: '专注 1 分钟 = 1 星光' })
      }
      .width('100%')

      Column({ space: 12 }) {
        Text('本周专注趋势（分钟）')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ink_primary'))
          .width('100%')
        WeekChart({ minutes: this.store.weekMinutes, todayIndex: this.todayIndex() })
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
      .borderRadius(20)
      .backgroundColor($r('app.color.bg_card'))

      if (this.store.tagTotals.length > 0) {
        Column({ space: 4 }) {
          Text('专注都在哪里')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
            .width('100%')
            .padding({ bottom: 8 })
          ForEach(this.store.tagTotals, (item: TagMinutes, index: number) => {
            if (index < 6) {
              BarRow({
                label: item.tag,
                value: formatDuration(item.seconds),
                ratio: item.seconds / this.maxTag()
              })
            }
          }, (item: TagMinutes): string => item.tag)
        }
        .width('100%')
        .padding(16)
        .alignItems(HorizontalAlign.Start)
        .borderRadius(20)
        .backgroundColor($r('app.color.bg_card'))
      }
    }
    .width('100%')
  }

  private todayIndex(): number {
    const day: Date = new Date();
    return (day.getDay() + 6) % 7;
  }

  build() {
    Column({ space: 12 }) {
      AppTopBar({ title: '专注记录与图鉴', onBack: (): void => {
    this.store.pathStack.pop();
  } })
      SegmentBar({ options: ['统计', '陪伴图鉴'], index: this.tab, onSelect: (index: number): void => {
        this.tab = index;
      } })
        .width('auto')
        .margin({ top: -4 })
      Scroll() {
        Column() {
          if (this.tab === 0) {
            this.statsTab()
          } else {
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                Text(`✦ ${this.store.starBalance}`)
                  .fontSize(28)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.accent_text'))
                  .fontFeature('tnum')
                Blank()
                Text('专注 1 分钟得 1 星光\n免费兑换摆件，永远不用花钱')
                  .fontSize(12)
                  .lineHeight(17)
                  .fontColor($r('app.color.ink_secondary'))
                  .textAlign(TextAlign.End)
              }
              .width('100%')
              .padding(16)
              .borderRadius(20)
              .backgroundColor($r('app.color.bg_card'))
              Grid() {
                ForEach(SceneCatalog.ornaments, (ornament: OrnamentDef) => {
                  GridItem() {
                    OrnamentTile({ ornament: ornament, store: this.store })
                  }
                }, (ornament: OrnamentDef): string => ornament.id)
              }
              .columnsTemplate('1fr 1fr 1fr')
              .columnsGap(10)
              .rowsGap(10)
              .width('100%')
              .margin({ top: 4 })
            }
            .width('100%')
          }
          Blank().height(24)
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 16 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.store.topInsetVp })
    .backgroundColor($r('app.color.bg_primary'))
  }
}
