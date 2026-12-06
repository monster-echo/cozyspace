import { AppStore } from '../services/AppStore';
import { TimerStage } from '../services/FocusTimer';
import { Limits } from '../data/Types';
import { DAILY_GOAL_CHOICES, LONG_BREAK_CHOICES, ROUND_CHOICES } from '../model/FocusStatsLogic';
import { ToastQueue, SectionTitle, SettingsGroup, SettingsRow, ChoiceChip } from 'core-shell';
import { SegmentBar } from '../components/CozyControls';
import { LengthMetrics } from '@kit.ArkUI';

const FOCUS_CHOICES: number[] = [15, 25, 45, 60];
const BREAK_CHOICES: number[] = [3, 5, 10, 15];

/** P2 计时器面板：番茄钟 / 正计时、专注与短休时长、多轮循环长休息、标签与专注开关。 */
@ComponentV2
export struct TimerSheet {
  @Param store: AppStore = AppStore.getInstance();
  @Local newTag: string = '';

  private get editable(): boolean {
    return this.store.timer.stage === TimerStage.IDLE;
  }

  private pickFocus(minutes: number): void {
    if (this.editable) {
      this.store.setFocusMinutes(minutes);
    } else {
      ToastQueue.show('这一轮结束后再改时长');
    }
  }

  private pickBreak(minutes: number): void {
    if (this.editable) {
      this.store.setBreakMinutes(minutes);
    } else {
      ToastQueue.show('这一轮结束后再改时长');
    }
  }

  private pickRounds(rounds: number): void {
    this.store.setRoundsPerCycle(rounds);
  }

  private pickLongBreak(minutes: number): void {
    this.store.setLongBreakMinutes(minutes);
  }

  private addTag(): void {
    const trimmed: string = this.newTag.trim();
    if (trimmed.length === 0) {
      ToastQueue.show('请先输入标签名称');
      return;
    }
    if (this.store.allTags.indexOf(trimmed) >= 0) {
      this.store.setTag(trimmed);
      this.newTag = '';
      return;
    }
    if (this.store.allTags.length >= Limits.MAX_ALL_TAGS) {
      ToastQueue.show('自定义标签已达上限');
      return;
    }
    this.store.addCustomTag(trimmed);
    this.store.setTag(trimmed);
    this.newTag = '';
  }

  build() {
    Column({ space: 10 }) {
      SectionTitle({ text: '模式', inset: 16 })
      SegmentBar({
        options: ['番茄钟', '自由正计时'],
        index: this.store.timer.mode === 'pomodoro' ? 0 : 1,
        onSelect: (index: number): void => {
          if (!this.editable) {
            ToastQueue.show('专注进行中不能切换模式');
            return;
          }
          this.store.timer.setMode(index === 0 ? 'pomodoro' : 'countup');
        }
      })
        .width('100%')
        .padding({ left: 16, right: 16 })

      if (this.store.timer.mode === 'pomodoro') {
        SectionTitle({ text: '专注时长（分钟）', inset: 16 })
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
          ForEach(FOCUS_CHOICES, (minutes: number) => {
            ChoiceChip({
              label: `${minutes} 分`,
              selected: this.store.focusMinutes === minutes,
              onSelect: (): void => this.pickFocus(minutes)
            })
          }, (minutes: number): string => `f_${minutes}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        Row({ space: 12 }) {
          Slider({ value: this.store.focusMinutes, min: 10, max: 120, step: 5, style: SliderStyle.InSet })
            .layoutWeight(1)
            .selectedColor($r('app.color.accent_strong'))
            .trackColor($r('app.color.field_border'))
            .accessibilityText('自定义专注时长')
            .onChange((value: number): void => {
              if (this.editable && value !== this.store.focusMinutes) {
                this.store.setFocusMinutes(Math.round(value));
              }
            })
          Text(`${this.store.focusMinutes} 分`)
            .fontSize(14)
            .fontColor($r('app.color.ink_secondary'))
            .width(52)
            .fontFeature('tnum')
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        SectionTitle({ text: '短休息时长（分钟）', inset: 16 })
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
          ForEach(BREAK_CHOICES, (minutes: number) => {
            ChoiceChip({
              label: `${minutes} 分`,
              selected: this.store.breakMinutes === minutes,
              onSelect: (): void => this.pickBreak(minutes)
            })
          }, (minutes: number): string => `b_${minutes}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        Row() {
          Text(`番茄循环 · 当前第 ${this.store.timer.currentRound}/${this.store.roundsPerCycle} 轮`)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink_secondary'))
          Blank()
          if (this.store.timer.currentRound > 1 && this.editable) {
            Text('重置轮次')
              .fontSize(13)
              .fontColor($r('app.color.accent_text'))
              .height(44)
              .padding({ left: 8, right: 8 })
              .onClick((): void => {
                this.store.timer.resetCycle();
                ToastQueue.show('已重置为第 1 轮');
              })
          }
        }
        .width('100%')
        .constraintSize({ minHeight: 40 })
        .padding({ left: 16, right: 12, top: 8 })

        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
          ForEach(ROUND_CHOICES, (rounds: number) => {
            ChoiceChip({
              label: `${rounds} 轮一长休`,
              selected: this.store.roundsPerCycle === rounds,
              onSelect: (): void => this.pickRounds(rounds)
            })
          }, (rounds: number): string => `r_${rounds}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        SectionTitle({ text: '长休息时长（分钟）', inset: 16 })
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
          ForEach(LONG_BREAK_CHOICES, (minutes: number) => {
            ChoiceChip({
              label: `${minutes} 分`,
              selected: this.store.longBreakMinutes === minutes,
              onSelect: (): void => this.pickLongBreak(minutes)
            })
          }, (minutes: number): string => `lb_${minutes}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }

      // 标签
      SectionTitle({ text: '本次专注标签', inset: 16 })
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        ForEach(this.store.allTags, (tag: string) => {
          if (this.store.customTags.indexOf(tag) >= 0) {
            Row({ space: 2 }) {
              Text(tag)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.timer.tag === tag ? Color.White : $r('app.color.ink_primary'))
                .padding({ left: 14, right: 4 })
                .height(44)
                .onClick((): void => this.store.setTag(tag))
              Button({ type: ButtonType.Circle }) {
                Image($r('app.media.ic_shell_close'))
                  .width(14)
                  .height(14)
                  .fillColor(this.store.timer.tag === tag ? Color.White : $r('app.color.ink_secondary'))
              }
              .width(36)
              .height(36)
              .backgroundColor(Color.Transparent)
              .accessibilityText(`删除自定义标签 ${tag}`)
              .onClick((): void => this.store.requestDeleteCustomTag(tag))
            }
            .height(44)
            .padding({ right: 4 })
            .borderRadius(22)
            .backgroundColor(this.store.timer.tag === tag ? $r('app.color.accent_strong') : $r('app.color.bg_card'))
            .border({
              width: 1,
              color: this.store.timer.tag === tag ? $r('app.color.accent_strong') : $r('app.color.field_border')
            })
          } else {
            ChoiceChip({
              label: tag,
              selected: this.store.timer.tag === tag,
              onSelect: (): void => this.store.setTag(tag)
            })
          }
        }, (tag: string): string => tag)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      Row({ space: 8 }) {
        TextInput({ text: this.newTag, placeholder: '自定义标签，如 复盘、练琴' })
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontColor($r('app.color.ink_primary'))
          .placeholderColor($r('app.color.ink_secondary'))
          .caretColor($r('app.color.accent_text'))
          .borderRadius(14)
          .backgroundColor($r('app.color.bg_card'))
          .border({ width: 1, color: $r('app.color.field_border') })
          .enterKeyType(EnterKeyType.Done)
          .onChange((value: string): void => {
            this.newTag = value;
          })
          .onSubmit((): void => this.addTag())
        Button('添加')
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.accent_strong'))
          .borderRadius(14)
          .enabled(this.newTag.trim().length > 0 && this.store.allTags.length < Limits.MAX_ALL_TAGS)
          .onClick((): void => this.addTag())
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      // 每日专注目标
      SectionTitle({ text: '每日专注目标（分钟）', inset: 16 })
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        ForEach(DAILY_GOAL_CHOICES, (minutes: number) => {
          ChoiceChip({
            label: `${minutes} 分`,
            selected: this.store.dailyGoalMinutes === minutes,
            onSelect: (): void => this.store.setDailyGoalMinutes(minutes)
          })
        }, (minutes: number): string => `dg_${minutes}`)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      // 开关
      SectionTitle({ text: '专注与休息设置', inset: 16 })
      SettingsGroup() {
        SettingsRow({
          title: '深度沉浸防分心',
          subtitle: '专注切后台时温和提醒；零切出完成番茄钟额外 +2 星光',
          showToggle: true,
          toggleOn: this.store.deepFocusMode,
          isLast: false,
          onToggle: (on: boolean): void => this.store.setDeepFocusMode(on)
        })
        SettingsRow({
          title: '屏幕常亮',
          subtitle: '专注时不自动锁屏，适合架在支架上当桌面摆件',
          showToggle: true,
          toggleOn: this.store.keepScreenOn,
          isLast: false,
          onToggle: (on: boolean): void => this.store.setKeepScreenOn(on)
        })
        SettingsRow({
          title: '完成柔和提示音',
          subtitle: '一轮结束时轻轻响一声风铃',
          showToggle: true,
          toggleOn: this.store.chimeOn,
          isLast: false,
          onToggle: (on: boolean): void => this.store.setChimeOn(on)
        })
        SettingsRow({
          title: '自动进入休息',
          subtitle: `每轮结束后直接开始休息，满 ${this.store.roundsPerCycle} 轮自动进入 ${this.store.longBreakMinutes} 分钟长休息`,
          showToggle: true,
          toggleOn: this.store.autoBreak,
          isLast: false,
          onToggle: (on: boolean): void => this.store.setAutoBreak(on)
        })
        SettingsRow({
          title: '休息时暂停氛围音',
          subtitle: '进入短休息或长休息时静音，开始下一轮自动恢复',
          showToggle: true,
          toggleOn: this.store.pauseAudioOnBreak,
          isLast: false,
          onToggle: (on: boolean): void => this.store.setPauseAudioOnBreak(on)
        })
        SettingsRow({
          title: '大时钟',
          subtitle: '全屏看时间与剩余专注，轻点退出',
          showArrow: true,
          isLast: true,
          onRowClick: (): void => this.store.openClock()
        })
      }
      Blank().height(16)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
