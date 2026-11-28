import { AppStore, SheetKind } from '../services/AppStore';
import { FocusTimer, TimerStage } from '../services/FocusTimer';
import { formatClock, formatDuration } from '../common/Format';
import { Glass, Motion, closingLine } from '../common/CozyUi';
import { IconGlyph } from './CozyControls';
import { ModalOverlay } from 'core-shell';

/**
 * 场景上的极简时钟胶囊：专注标签、大号等宽数字、氛围音状态和唯一的主按钮。
 * 控件自动隐藏后，专注仍在进行时只剩「时钟 + 呼吸进度」，其它全部淡出。
 */
@ComponentV2
export struct TimerCapsule {
  @Param store: AppStore = AppStore.getInstance();
  /** 控件已隐藏：只保留时钟与进度的极简形态 */
  @Param compact: boolean = false;
  @Local breath: boolean = false;
  private breathTimer: number = -1;

  aboutToAppear(): void {
    this.breathTimer = setInterval((): void => {
      this.breath = !this.breath;
    }, Motion.BREATH / 2);
  }

  aboutToDisappear(): void {
    if (this.breathTimer >= 0) {
      clearInterval(this.breathTimer);
      this.breathTimer = -1;
    }
  }

  private get timer(): FocusTimer {
    return this.store.timer;
  }

  /** 主数字：番茄钟显示剩余，正计时显示已专注，休息显示休息剩余。 */
  private clockText(): string {
    const t: FocusTimer = this.timer;
    if (t.stage === TimerStage.BREAK || t.stage === TimerStage.BREAK_PAUSED) {
      return formatClock(t.breakRemaining);
    }
    if (t.mode === 'countup' && t.stage !== TimerStage.IDLE) {
      return formatClock(t.elapsed);
    }
    return formatClock(t.remaining);
  }

  private subText(): string {
    const t: FocusTimer = this.timer;
    if (t.stage === TimerStage.BREAK) {
      return '休息一下，起来走两步或看看远处';
    }
    if (t.stage === TimerStage.BREAK_PAUSED) {
      return '休息已暂停';
    }
    if (t.stage === TimerStage.FOCUSING) {
      return this.store.engine.isPlaying ? '专注中 · 轻点画面可随时暂停' : '专注中';
    }
    if (t.stage === TimerStage.PAUSED) {
      return '已暂停 · 随时可以继续';
    }
    if (this.store.engine.isPlaying) {
      const names: string[] = [];
      for (let i = 0; i < this.store.ambient.length && names.length < 2; i++) {
        names.push(this.store.ambient[i].id);
      }
      return names.length > 0 ? '氛围音正在播放' : 'Lofi 电台正在播放';
    }
    return this.store.hasSound ? '氛围音已就绪' : '在「混音」里挑一组氛围音';
  }

  private mainLabel(): string {
    const t: FocusTimer = this.timer;
    if (t.stage === TimerStage.FOCUSING) {
      return '暂停专注';
    }
    if (t.stage === TimerStage.PAUSED) {
      return '继续专注';
    }
    if (t.stage === TimerStage.BREAK || t.stage === TimerStage.BREAK_PAUSED) {
      return '跳过休息';
    }
    return t.mode === 'pomodoro' ? '开始专注' : '开始计时';
  }

  private onMainTap(): void {
    const t: FocusTimer = this.timer;
    if (t.stage === TimerStage.BREAK || t.stage === TimerStage.BREAK_PAUSED) {
      this.store.skipBreak();
      return;
    }
    this.store.toggleFocusPause();
  }

  private onBreakTap(): void {
    if (this.timer.stage === TimerStage.BREAK || this.timer.stage === TimerStage.BREAK_PAUSED) {
      this.store.skipBreak();
    } else {
      this.store.startBreak();
    }
  }

  build() {
    Column({ space: this.compact ? 8 : 12 }) {
      if (!this.compact) {
        // 第一行：专注标签（点开计时面板）+ 声音开关
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            Text(this.timer.tag)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor('#E5E0FA')
              .maxLines(1)
            Text(this.timer.mode === 'pomodoro' ? `番茄钟 ${this.store.focusMinutes} 分` : '自由正计时')
              .fontSize(13)
              .fontColor('#E5E0FA')
              .maxLines(1)
          }
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .borderRadius(14)
          .backgroundColor('rgba(139,127,214,0.30)')
          .accessibilityText(`专注标签 ${this.timer.tag}，点按调整计时`)
          .onClick((): void => this.store.openSheet(SheetKind.TIMER))

          Blank()

          Button({ type: ButtonType.Circle }) {
            IconGlyph({
              name: this.store.engine.isPlaying ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'),
              glyphSize: 18,
              color: '#F5F2FB'
            })
          }
          .width(38)
          .height(38)
          .backgroundColor('rgba(255,255,255,0.12)')
          .accessibilityText(this.store.engine.isPlaying ? '暂停氛围音' : '播放氛围音')
          .onClick((): void => this.store.togglePlayback())
        }
        .width('100%')
      }

      Text(this.clockText())
        .fontSize(this.compact ? 44 : 62)
        .fontWeight(FontWeight.Bold)
        .fontColor('#F8F6FC')
        .fontFeature('tnum')
        .letterSpacing(-1)
        // 防 OLED 烧屏：每 15 分钟左右微移 1.5vp
        .translate({ x: this.store.burnShift })
        .accessibilityText(this.clockText())

      // 呼吸进度：番茄钟运行中才有；空闲时是一条安静的底线
      Row()
        .height(5)
        .width('100%')
        .borderRadius(3)
        .backgroundColor('rgba(255,255,255,0.14)')
        .accessibilityLevel('no')
      if (this.timer.mode === 'pomodoro' && this.timer.stage !== TimerStage.IDLE) {
        Row()
          .height(5)
          .width(`${Math.round(this.timer.progress * 100)}%`)
          .borderRadius(3)
          .backgroundColor('#A79CF0')
          .opacity(this.timer.stage === TimerStage.FOCUSING ? (this.breath ? 1 : 0.45) : 1)
          .animation({ duration: Motion.BREATH / 2, curve: Curve.EaseInOut })
          .accessibilityText(`专注进度 ${Math.round(this.timer.progress * 100)}%`)
          .margin({ top: this.compact ? -13 : -17 })
      }

      if (!this.compact) {
        Text(this.subText())
          .fontSize(13)
          .fontColor(Glass.INK_DIM)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Button(this.mainLabel())
          .width('100%')
          .height(46)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F5F2FB')
          .borderRadius(16)
          .backgroundColor(this.timer.stage === TimerStage.FOCUSING ? 'rgba(255,255,255,0.16)' : '#6F62C4')
          .border(this.timer.stage === TimerStage.FOCUSING
            ? { width: 1, color: 'rgba(255,255,255,0.25)' } : { width: 0, color: Color.Transparent })
          .onClick((): void => this.onMainTap())

        if (this.timer.stage === TimerStage.PAUSED) {
          Row({ space: 24 }) {
            Text('结束本轮')
              .fontSize(14)
              .fontColor(Glass.INK_DIM)
              .padding(8)
              .accessibilityText('结束本轮，不足一分钟不记录')
              .onClick((): void => this.store.stopFocus())
            Text('重新开始')
              .fontSize(14)
              .fontColor(Glass.INK_DIM)
              .padding(8)
              .onClick((): void => {
                this.store.stopFocus();
                this.store.startFocus();
              })
          }
          .margin({ top: -6 })
        } else if (this.timer.stage === TimerStage.BREAK || this.timer.stage === TimerStage.BREAK_PAUSED) {
          Text('这是休息时间 · 点上方按钮跳过')
            .fontSize(12)
            .fontColor(Glass.INK_DIM)
            .margin({ top: -6 })
        }
      } else {
        // 极简形态：一个小按钮直接暂停 / 继续
        Row({ space: 10 }) {
          IconGlyph({
            name: this.timer.stage === TimerStage.FOCUSING ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'),
            glyphSize: 16,
            color: '#C9C3D8'
          })
          Text(this.timer.stage === TimerStage.FOCUSING ? '专注中' : '已暂停')
            .fontSize(12)
            .fontColor('#C9C3D8')
        }
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .accessibilityText(this.timer.stage === TimerStage.FOCUSING ? '专注中，点按暂停' : '已暂停，点按继续')
        .onClick((): void => this.store.toggleFocusPause())
      }
    }
    .width(this.compact ? 200 : 300)
    .padding(this.compact ? { left: 18, right: 18, top: 16, bottom: 16 } : { left: 20, right: 20, top: 16, bottom: 18 })
    .borderRadius(this.compact ? 26 : 28)
    .backgroundColor(Glass.BG)
    .border({ width: 1, color: Glass.BORDER })
    .backdropBlur(14)
    .alignItems(HorizontalAlign.Center)
  }
}

/**
 * 完成卡：一轮专注结束后弹出，写明这一轮的时长与星光，给一句结语。
 * 「休息」是主操作；开了自动休息时这里只剩「跳过休息」。
 */
@ComponentV2
export struct CompletionCard {
  @Param store: AppStore = AppStore.getInstance();

  build() {
    ModalOverlay({
      show: this.store.completion !== null,
      onClose: (): void => this.store.dismissCompletion()
    }) {
      Column({ space: 12 }) {
        if (this.store.completion) {
          Text('这一轮完成了')
            .fontSize(13)
            .fontColor($r('app.color.ink_secondary'))
          Text(`又专注了 ${Math.floor(this.store.completion.seconds / 60)} 分钟`)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
            .textAlign(TextAlign.Center)
          Row({ space: 6 }) {
            IconGlyph({ name: $r('sys.symbol.star_fill'), glyphSize: 18, color: $r('app.color.accent') })
            Text(`获得 +${Math.floor(this.store.completion.seconds / 60)} 星光`)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_text'))
          }
          Text(closingLine(this.store.completion.seconds))
            .fontSize(14)
            .lineHeight(22)
            .fontColor($r('app.color.ink_secondary'))
            .textAlign(TextAlign.Center)
            .width('100%')
          if (this.store.timer.stage === TimerStage.BREAK || this.store.timer.stage === TimerStage.BREAK_PAUSED) {
            Text(`休息中 · 剩余 ${formatClock(this.store.timer.breakRemaining)}`)
              .fontSize(14)
              .fontColor($r('app.color.ink_secondary'))
              .fontFeature('tnum')
            Button('跳过休息，回到场景')
              .width('100%')
              .height(44)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent_strong'))
              .borderRadius(14)
              .onClick((): void => this.store.skipBreak())
          } else {
            Button(`休息 ${this.store.breakMinutes} 分钟`)
              .width('100%')
              .height(44)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .backgroundColor($r('app.color.accent_strong'))
              .borderRadius(14)
              .onClick((): void => this.store.startBreak())
            Button('继续专注')
              .width('100%')
              .height(44)
              .fontSize(15)
              .fontColor($r('app.color.ink_primary'))
              .backgroundColor($r('app.color.bg_primary'))
              .borderRadius(14)
              .onClick((): void => this.store.continueFocus())
          }
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
    }
  }
}

/** 底部左侧的陪伴小徽章：今天专注了多久，小猫在不在。 */
@ComponentV2
export struct CompanionBadge {
  @Param store: AppStore = AppStore.getInstance();

  build() {
    Row({ space: 6 }) {
      Text(this.store.isPlaced('cat') ? '🐱' : '✦')
        .fontSize(14)
        .accessibilityLevel('no')
      Text(this.store.isPlaced('cat')
        ? `小橘正在陪伴 · 今日 ${formatDuration(this.store.todaySeconds)}` : `今日已专注 ${formatDuration(this.store.todaySeconds)}`)
        .fontSize(12)
        .fontColor('#EDE9F7')
        .maxLines(1)
    }
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .borderRadius(16)
    .backgroundColor(Glass.BG)
    .border({ width: 1, color: Glass.BORDER })
    .backdropBlur(10)
    .onClick((): void => this.store.openPage('stats'))
  }
}
