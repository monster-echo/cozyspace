import { AppStore } from '../services/AppStore';
import { TimerStage } from '../services/FocusTimer';
import { ToastQueue, SectionTitle, SettingsGroup, SettingsRow } from 'core-shell';
import { ChoiceChip } from 'core-shell';
import { SegmentBar } from '../components/CozyControls';
import { LengthMetrics } from '@kit.ArkUI';

const FOCUS_CHOICES: number[] = [15, 25, 45, 60];
const BREAK_CHOICES: number[] = [3, 5, 10, 15];

/** P2 计时器面板：番茄钟 / 正计时、时长、标签、三个开关。专注进行中只能看，不能改模式。 */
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

  private removeCustom(tag: string): void {
    if (this.store.timer.tag === tag) {
      this.store.setTag('学习');
    }
    this.store.removeCustomTag(tag);
  }

  build() {
    Column({ space: 10 }) {
      // 模式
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
          }, (minutes: number): string => `${minutes}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })

        Row({ space: 12 }) {
          Slider({ value: this.store.focusMinutes, min: 10, max: 120, step: 5, style: SliderStyle.InSet })
            .layoutWeight(1)
            .selectedColor($r('app.color.accent_strong'))
            .trackColor($r('app.color.line'))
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

        SectionTitle({ text: '休息时长（分钟）', inset: 16 })
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
          ForEach(BREAK_CHOICES, (minutes: number) => {
            ChoiceChip({
              label: `${minutes} 分`,
              selected: this.store.breakMinutes === minutes,
              onSelect: (): void => this.pickBreak(minutes)
            })
          }, (minutes: number): string => `${minutes}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }

      // 标签
      SectionTitle({ text: '本次专注标签', inset: 16 })
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        ForEach(this.store.allTags, (tag: string) => {
          if (this.store.customTags.indexOf(tag) >= 0) {
            // 自定义标签：胶囊右侧带一个关闭图标，点图标删除
            Row({ space: 4 }) {
              Text(tag)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.store.timer.tag === tag ? Color.White : $r('app.color.ink_primary'))
              Image($r('app.media.ic_shell_close'))
                .width(16)
                .height(16)
                .fillColor(this.store.timer.tag === tag ? Color.White : $r('app.color.ink_secondary'))
                .accessibilityText(`删除自定义标签 ${tag}`)
                .onClick((): void => this.removeCustom(tag))
            }
            .height(36)
            .padding({ left: 14, right: 10 })
            .borderRadius(18)
            .backgroundColor(this.store.timer.tag === tag ? $r('app.color.accent_strong') : $r('app.color.bg_card'))
            .border({ width: 1, color: this.store.timer.tag === tag ? $r('app.color.accent_strong') : $r('app.color.line') })
            .onClick((): void => this.store.setTag(tag))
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
          .borderRadius(14)
          .backgroundColor($r('app.color.bg_card'))
          .border({ width: 1, color: $r('app.color.line') })
          .onChange((value: string): void => {
            this.newTag = value;
          })
        Button('添加')
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor($r('app.color.accent_strong'))
          .borderRadius(14)
          .enabled(this.newTag.trim().length > 0 && this.store.allTags.length < 8)
          .onClick((): void => {
            this.store.addCustomTag(this.newTag);
            this.newTag = '';
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      // 开关
      SectionTitle({ text: '专注时', inset: 16 })
      SettingsGroup() {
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
          subtitle: `番茄钟结束后直接开始 ${this.store.breakMinutes} 分钟休息`,
          showToggle: true,
          toggleOn: this.store.autoBreak,
          isLast: false,
          onToggle: (on: boolean): void => this.store.setAutoBreak(on)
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
