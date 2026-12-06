import { common } from '@kit.AbilityKit';
import { AppStore } from '../services/AppStore';
import { FocusSession } from '../data/Types';
import { TagMinutes } from '../data/CozyDatabase';
import { SceneCatalog } from '../scenes/SceneCatalog';
import { OrnamentDef } from '../scenes/SceneTypes';
import {
  AchievementItem,
  DAILY_GOAL_CHOICES,
  DailyGoalProgress,
  HeatmapCell,
  MonthHeatmap,
  TimeOfDayBreakdown,
  TimePeriodBucket,
  YearMonth,
  buildMonthHeatmap,
  buildTimeOfDayStats,
  countUnlockedAchievements,
  evaluateAchievements,
  evaluateDailyGoal,
  filterSessions,
  formatDateTimeLocal,
  shiftYearMonth
} from '../model/FocusStatsLogic';
import { Dates } from 'core-storage';
import { AppTopBar, ChoiceChip, ConfirmDialog, ToastHost, ToastQueue } from 'core-shell';
import { SegmentBar, BarRow, IconGlyph } from '../components/CozyControls';
import { OrnamentTile } from '../sheets/SceneSheet';
import { formatDuration } from '../common/Format';

const WEEKDAYS: string[] = ['一', '二', '三', '四', '五', '六', '日'];
const HEAT_LEVELS: number[] = [0, 1, 2, 3, 4];
const BADGE_PAIR_STARTS: number[] = [0, 2, 4, 6, 8, 10];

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
            .backgroundColor(index === this.todayIndex ? $r('app.color.accent_strong') : $r('app.color.bar_fill'))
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

/** P6 专注统计、专注历史记录（检索/单条删除/导出）与陪伴图鉴。 */
@ComponentV2
export struct StatsPage {
  @Param store: AppStore = AppStore.getInstance();
  @Local tab: number = 0;
  @Local heatYear: number = new Date().getFullYear();
  @Local heatMonth: number = new Date().getMonth() + 1;
  @Local searchQuery: string = '';
  @Local tagFilter: string = '全部';
  @Local deletingSession: FocusSession | null = null;
  @Local exporting: boolean = false;

  private hostContext(): common.UIAbilityContext | null {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private maxTag(): number {
    return this.store.tagTotals.length > 0 ? Math.max(1, this.store.tagTotals[0].seconds) : 1;
  }

  private todayIndex(): number {
    const day: Date = new Date();
    return (day.getDay() + 6) % 7;
  }

  private shiftMonth(delta: number): void {
    const next: YearMonth = shiftYearMonth(this.heatYear, this.heatMonth, delta);
    this.heatYear = next.year;
    this.heatMonth = next.month;
  }

  private heatmapData(): MonthHeatmap {
    return buildMonthHeatmap(this.store.allSessions, this.heatYear, this.heatMonth, Dates.todayKey());
  }

  private dailyGoalData(): DailyGoalProgress {
    return evaluateDailyGoal(this.store.todaySeconds, this.store.dailyGoalMinutes);
  }

  private timeOfDayData(): TimeOfDayBreakdown {
    return buildTimeOfDayStats(this.store.allSessions);
  }

  private achievementsList(): AchievementItem[] {
    return evaluateAchievements(this.store.allSessions, this.store.dailyGoalMinutes);
  }

  private heatBg(level: number): ResourceColor {
    if (level >= 4) {
      return $r('app.color.heat_4');
    }
    if (level === 3) {
      return $r('app.color.heat_3');
    }
    if (level === 2) {
      return $r('app.color.heat_2');
    }
    if (level === 1) {
      return $r('app.color.heat_1');
    }
    return $r('app.color.heat_0');
  }

  private heatFg(level: number): ResourceColor {
    return level >= 3 ? Color.White : $r('app.color.ink_primary');
  }

  private filterTagOptions(): string[] {
    const out: string[] = ['全部'];
    const all: string[] = this.store.allTags;
    for (let i = 0; i < all.length; i++) {
      if (out.indexOf(all[i]) < 0) {
        out.push(all[i]);
      }
    }
    for (let i = 0; i < this.store.allSessions.length; i++) {
      const tag: string = this.store.allSessions[i].tag;
      if (tag.length > 0 && out.indexOf(tag) < 0) {
        out.push(tag);
      }
    }
    return out;
  }

  private filteredRecords(): FocusSession[] {
    return filterSessions(
      this.store.allSessions,
      this.tagFilter,
      this.searchQuery,
      this.store.todoTitleMap()
    );
  }

  private todoTitleOf(todoId: string | undefined): string {
    if (!todoId || todoId.length === 0) {
      return '';
    }
    const found = this.store.findTodo(todoId);
    return found ? found.title : '';
  }

  private async exportReport(format: 'md' | 'csv'): Promise<void> {
    if (this.exporting) {
      return;
    }
    const ctx: common.UIAbilityContext | null = this.hostContext();
    if (!ctx) {
      return;
    }
    const records: FocusSession[] = this.filteredRecords();
    if (records.length === 0) {
      ToastQueue.show('当前筛选下没有可导出的记录');
      return;
    }
    this.exporting = true;
    try {
      const msg: string = await this.store.exportFocusReport(ctx, records, format);
      ToastQueue.show(msg);
    } catch (_e) {
      ToastQueue.show('导出未完成，请重试');
    }
    this.exporting = false;
  }

  @Builder
  monthHeatmapCard() {
    Column({ space: 10 }) {
      Row() {
        Button({ type: ButtonType.Circle }) {
          IconGlyph({ name: $r('sys.symbol.chevron_left'), glyphSize: 18, color: $r('app.color.ink_primary') })
        }
        .width(44)
        .height(44)
        .backgroundColor($r('app.color.bg_primary'))
        .accessibilityText('上个月')
        .onClick((): void => this.shiftMonth(-1))

        Column({ space: 2 }) {
          Text(`${this.heatYear}年${this.heatMonth}月`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
          Text(`累计 ${formatDuration(this.heatmapData().totalSeconds)} · 完成 ${this.heatmapData().completedCount} 轮`)
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        Button({ type: ButtonType.Circle }) {
          IconGlyph({ name: $r('sys.symbol.chevron_right'), glyphSize: 18, color: $r('app.color.ink_primary') })
        }
        .width(44)
        .height(44)
        .backgroundColor($r('app.color.bg_primary'))
        .accessibilityText('下个月')
        .onClick((): void => this.shiftMonth(1))
      }
      .width('100%')

      Row() {
        ForEach(WEEKDAYS, (w: string) => {
          Text(w)
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
        }, (w: string): string => `wh_${w}`)
      }
      .width('100%')

      Grid() {
        ForEach(this.heatmapData().cells, (cell: HeatmapCell) => {
          GridItem() {
            if (cell.day > 0) {
              Column() {
                Text(`${cell.day}`)
                  .fontSize(12)
                  .fontWeight(cell.level > 0 ? FontWeight.Bold : FontWeight.Regular)
                  .fontColor(this.heatFg(cell.level))
                  .fontFeature('tnum')
              }
              .width('100%')
              .height(34)
              .justifyContent(FlexAlign.Center)
              .borderRadius(8)
              .backgroundColor(this.heatBg(cell.level))
              .border(cell.isToday
                ? { width: 1.5, color: $r('app.color.accent_strong') }
                : { width: 0, color: Color.Transparent })
              .accessibilityText(`${cell.day}日专注 ${cell.minutes} 分钟`)
            } else {
              Column()
                .width('100%')
                .height(34)
            }
          }
        }, (cell: HeatmapCell): string => `${cell.key}_${cell.seconds}`)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
      .columnsGap(6)
      .rowsGap(6)
      .height(Math.ceil(this.heatmapData().cells.length / 7) * 40)
      .width('100%')

      Row({ space: 6 }) {
        Blank()
        Text('少')
          .fontSize(11)
          .fontColor($r('app.color.ink_secondary'))
        ForEach(HEAT_LEVELS, (lv: number) => {
          Row()
            .width(12)
            .height(12)
            .borderRadius(3)
            .backgroundColor(this.heatBg(lv))
        }, (lv: number): string => `lg_${lv}`)
        Text('多')
          .fontSize(11)
          .fontColor($r('app.color.ink_secondary'))
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  dailyGoalCard() {
    Column({ space: 12 }) {
      Row({ space: 14 }) {
        Stack({ alignContent: Alignment.Center }) {
          Progress({
            value: Math.round(this.dailyGoalData().ratio * 100),
            total: 100,
            type: ProgressType.Ring
          })
            .width(68)
            .height(68)
            .color(this.dailyGoalData().reached ? $r('app.color.success') : $r('app.color.bar_fill'))
            .backgroundColor($r('app.color.line'))
            .style({ strokeWidth: 7 })
            .accessibilityLevel('no')
          Text(`${this.dailyGoalData().percent}%`)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
            .fontFeature('tnum')
        }
        .width(68)
        .height(68)

        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text('每日专注目标')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ink_primary'))
            Text(this.dailyGoalData().reached
              ? '今日已达标 ✓'
              : `还差 ${this.dailyGoalData().remainingMinutes} 分钟`)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.dailyGoalData().reached ? $r('app.color.success') : $r('app.color.accent_text'))
          }
          Text(`今日已专注 ${this.dailyGoalData().todayMinutes} / ${this.dailyGoalData().goalMinutes} 分钟`)
            .fontSize(13)
            .fontColor($r('app.color.ink_secondary'))
            .fontFeature('tnum')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      Scroll() {
        Row({ space: 8 }) {
          ForEach(DAILY_GOAL_CHOICES, (mins: number) => {
            ChoiceChip({
              label: `${mins} 分`,
              selected: this.store.dailyGoalMinutes === mins,
              onSelect: (): void => this.store.setDailyGoalMinutes(mins)
            })
          }, (mins: number): string => `sg_${mins}`)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  timeOfDayCard() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('专注时段分布')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ink_primary'))
        Blank()
        if (this.timeOfDayData().totalSeconds > 0) {
          Text(`最佳专注时段 · ${this.timeOfDayData().bestPeriodLabel}`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink_primary'))
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .borderRadius(12)
            .backgroundColor($r('app.color.accent_soft'))
        } else {
          Text('积累记录后自动识别')
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
        }
      }
      .width('100%')
      .padding({ bottom: 4 })

      ForEach(this.timeOfDayData().buckets, (bucket: TimePeriodBucket) => {
        BarRow({
          label: bucket.label,
          value: bucket.seconds > 0 ? formatDuration(bucket.seconds) : '0分钟',
          ratio: bucket.ratioToPeak
        })
      }, (bucket: TimePeriodBucket): string => `${bucket.id}_${bucket.seconds}`)
    }
    .width('100%')
    .padding(16)
    .alignItems(HorizontalAlign.Start)
    .borderRadius(20)
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  achievementCard(item: AchievementItem) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text(item.icon)
          .fontSize(18)
          .accessibilityLevel('no')
        Text(item.title)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ink_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')

      Text(item.desc)
        .fontSize(12)
        .lineHeight(17)
        .fontColor($r('app.color.ink_secondary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(6)
          .borderRadius(3)
          .backgroundColor($r('app.color.line'))
          .border({ width: 1, color: $r('app.color.field_border') })
        if (item.ratio > 0) {
          Row()
            .width(`${Math.max(6, Math.round(item.ratio * 100))}%`)
            .height(6)
            .borderRadius(3)
            .backgroundColor($r('app.color.bar_fill'))
        }
      }
      .width('100%')
      .height(6)
      .accessibilityLevel('no')

      Text(item.progressText)
        .fontSize(11)
        .fontWeight(item.unlocked ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(item.unlocked ? $r('app.color.accent_text') : $r('app.color.ink_secondary'))
        .fontFeature('tnum')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .layoutWeight(1)
    .padding(12)
    .alignItems(HorizontalAlign.Start)
    .borderRadius(16)
    .backgroundColor($r('app.color.bg_card'))
    .border({
      width: item.unlocked ? 1.5 : 1,
      color: item.unlocked ? $r('app.color.bar_fill') : $r('app.color.line')
    })
  }

  @Builder
  statsTab() {
    Column({ space: 14 }) {
      this.dailyGoalCard()

      Row({ space: 12 }) {
        StatBox({ label: '今日专注', value: formatDuration(this.store.todaySeconds) })
        StatBox({ label: '累计专注', value: formatDuration(this.store.totalFocusSeconds) })
      }
      .width('100%')
      Row({ space: 12 }) {
        StatBox({ label: '连续陪伴', value: `${this.store.streakDays} 天`, hint: '每天专注 1 分钟即可延续' })
        StatBox({ label: '星光余额', value: `✦ ${this.store.starBalance}`, hint: '专注 1 分钟 = 1 星光' })
      }
      .width('100%')

      this.monthHeatmapCard()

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

      this.timeOfDayCard()

      if (this.store.tagTotals.length > 0) {
        Column({ space: 4 }) {
          Text('专注都在哪里')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
            .width('100%')
            .padding({ bottom: 8 })
          ForEach(this.store.tagTotals, (item: TagMinutes, index: number) => {
            if (index < 8) {
              BarRow({
                label: item.tag,
                value: formatDuration(item.seconds),
                ratio: item.seconds / this.maxTag()
              })
            }
          }, (item: TagMinutes): string => `${item.tag}_${item.seconds}`)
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

  @Builder
  sessionRow(session: FocusSession) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Text(formatDuration(session.actualSeconds))
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ink_primary'))
            Text(`#${session.tag}`)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_text'))
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(10)
              .backgroundColor($r('app.color.accent_soft'))
            Text(session.mode === 'countup' ? '正计时' : (session.completed ? '番茄完成' : '提前结束'))
              .fontSize(11)
              .fontColor($r('app.color.ink_secondary'))
            if (session.undistracted === true) {
              Text('深度沉浸')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.success'))
            }
          }
          Text(formatDateTimeLocal(session.startedAt))
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
            .fontFeature('tnum')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.ic_shell_trash'))
            .width(16)
            .height(16)
            .fillColor($r('app.color.danger'))
        }
        .width(44)
        .height(44)
        .backgroundColor(Color.Transparent)
        .accessibilityText('删除此条专注记录')
        .onClick((): void => {
          this.deletingSession = session;
        })
      }
      .width('100%')

      if (this.todoTitleOf(session.todoId).length > 0) {
        Text(`关联待办：${this.todoTitleOf(session.todoId)}`)
          .fontSize(12)
          .fontColor($r('app.color.ink_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }

      if (session.note && session.note.length > 0) {
        Text(session.note)
          .fontSize(13)
          .lineHeight(19)
          .fontColor($r('app.color.ink_primary'))
          .width('100%')
          .padding(10)
          .borderRadius(10)
          .backgroundColor($r('app.color.bg_primary'))
      }
    }
    .width('100%')
    .padding({ left: 14, right: 8, top: 12, bottom: 12 })
    .borderRadius(16)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.line') })
  }

  @Builder
  recordsTab() {
    Column({ space: 12 }) {
      TextInput({
        text: this.searchQuery,
        placeholder: '搜索标签、关联待办、收获笔记或日期…'
      })
        .width('100%')
        .height(44)
        .fontSize(14)
        .fontColor($r('app.color.ink_primary'))
        .placeholderColor($r('app.color.ink_secondary'))
        .caretColor($r('app.color.accent_text'))
        .backgroundColor($r('app.color.bg_card'))
        .border({ width: 1, color: $r('app.color.field_border') })
        .borderRadius(14)
        .onChange((v: string): void => {
          this.searchQuery = v;
        })

      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.filterTagOptions(), (tag: string) => {
            ChoiceChip({
              label: tag,
              selected: this.tagFilter === tag,
              onSelect: (): void => {
                this.tagFilter = tag;
              }
            })
          }, (tag: string): string => `ft_${tag}`)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      Row({ space: 10 }) {
        Button(this.exporting ? '导出中…' : '导出 Markdown (.md)')
          .layoutWeight(1)
          .height(44)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink_primary'))
          .backgroundColor($r('app.color.bg_card'))
          .border({ width: 1, color: $r('app.color.field_border') })
          .borderRadius(14)
          .enabled(!this.exporting && this.filteredRecords().length > 0)
          .onClick((): void => {
            this.exportReport('md').catch((): void => {});
          })
        Button(this.exporting ? '导出中…' : '导出 CSV (.csv)')
          .layoutWeight(1)
          .height(44)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink_primary'))
          .backgroundColor($r('app.color.bg_card'))
          .border({ width: 1, color: $r('app.color.field_border') })
          .borderRadius(14)
          .enabled(!this.exporting && this.filteredRecords().length > 0)
          .onClick((): void => {
            this.exportReport('csv').catch((): void => {});
          })
      }
      .width('100%')

      if (this.filteredRecords().length === 0) {
        Column({ space: 6 }) {
          Text(this.store.allSessions.length === 0 ? '还没有专注记录' : '没有符合筛选条件的记录')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink_primary'))
          Text(this.store.allSessions.length === 0
            ? '专注满 1 分钟后会自动记录在这里'
            : '换个关键词或切回「全部」标签试试')
            .fontSize(13)
            .fontColor($r('app.color.ink_secondary'))
        }
        .width('100%')
        .padding({ top: 32, bottom: 32 })
      } else {
        Text(`共 ${this.filteredRecords().length} 条专注记录`)
          .fontSize(12)
          .fontColor($r('app.color.ink_secondary'))
          .width('100%')

        Column({ space: 8 }) {
          ForEach(this.filteredRecords(), (s: FocusSession) => {
            this.sessionRow(s)
          }, (s: FocusSession): string => `${s.id}_${s.note ?? ''}`)
        }
        .width('100%')
      }
    }
    .width('100%')
  }

  build() {
    Stack() {
      Column({ space: 12 }) {
        AppTopBar({
          title: '专注记录与图鉴',
          onBack: (): void => {
            this.store.pathStack.pop();
          }
        })
        SegmentBar({
          options: ['统计', '记录', '陪伴图鉴'],
          index: this.tab,
          onSelect: (index: number): void => {
            this.tab = index;
          }
        })
          .width('auto')
          .margin({ top: -4 })
        Scroll() {
          Column() {
            if (this.tab === 0) {
              this.statsTab()
            } else if (this.tab === 1) {
              this.recordsTab()
            } else {
              Column({ space: 14 }) {
                Row({ space: 8 }) {
                  Text(`✦ ${this.store.starBalance}`)
                    .fontSize(28)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.accent_text'))
                    .fontFeature('tnum')
                  Blank()
                  Text('专注 1 分钟得 1 星光 · 深度沉浸番茄额外 +2\n免费兑换场景摆件，永远不用花钱')
                    .fontSize(12)
                    .lineHeight(17)
                    .fontColor($r('app.color.ink_secondary'))
                    .textAlign(TextAlign.End)
                }
                .width('100%')
                .padding(16)
                .borderRadius(20)
                .backgroundColor($r('app.color.bg_card'))

                Row() {
                  Text('陪伴成就勋章')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.ink_primary'))
                  Blank()
                  Text(`已点亮 ${countUnlockedAchievements(this.achievementsList())} / ${this.achievementsList().length}`)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.accent_text'))
                    .fontFeature('tnum')
                }
                .width('100%')

                Column({ space: 10 }) {
                  ForEach(BADGE_PAIR_STARTS, (startIdx: number) => {
                    Row({ space: 10 }) {
                      this.achievementCard(this.achievementsList()[startIdx])
                      this.achievementCard(this.achievementsList()[startIdx + 1])
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Top)
                  }, (startIdx: number): string => {
                    const list: AchievementItem[] = this.achievementsList();
                    return `bp_${startIdx}_${list[startIdx].progressText}_${list[startIdx + 1].progressText}`;
                  })
                }
                .width('100%')

                Text('场景陪伴摆件')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.ink_primary'))
                  .width('100%')
                  .margin({ top: 4 })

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
              }
              .width('100%')
            }
            Blank().height(24)
          }
          .width('100%')
          .constraintSize({ maxWidth: 720 })
          .padding({ left: 16, right: 16, bottom: 16 })
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.store.topInsetVp, bottom: this.store.bottomInsetVp })
      .backgroundColor($r('app.color.bg_primary'))

      ConfirmDialog({
        show: this.deletingSession !== null,
        title: '删除这条专注记录？',
        message: this.deletingSession
          ? `删除后将从统计与星光累计中减去这 ${Math.floor(this.deletingSession.actualSeconds / 60)} 分钟，且无法恢复。`
          : '',
        confirmLabel: '删除',
        danger: true,
        onCancel: (): void => {
          this.deletingSession = null;
        },
        onConfirm: (): void => {
          if (this.deletingSession) {
            const id: string = this.deletingSession.id;
            this.deletingSession = null;
            this.store.deleteSession(id).then((): void => {
              ToastQueue.show('已删除专注记录');
            }).catch((): void => {});
          }
        }
      })

      ToastHost()
    }
    .width('100%')
    .height('100%')
  }
}
