import { AppStore, Page, SheetKind } from '../services/AppStore';
import { FocusTimer, TimerStage } from '../services/FocusTimer';
import { TodoItem } from '../data/Types';
import { formatClock } from '../common/Format';
import { evaluateDailyGoal } from '../model/FocusStatsLogic';
import { Glass, Motion, closingLine } from '../common/CozyUi';
import { IconGlyph } from './CozyControls';
import { ModalOverlay, ToastQueue } from 'core-shell';

/**
 * 场景上的极简时钟胶囊：专注标签、多轮圆点、当前关联待办、大号等宽数字、呼吸进度与主按钮。
 * 控件自动隐藏后，专注仍在进行时只剩「时钟 + 呼吸进度 + 待办简标」，其它全部淡出。
 */
@ComponentV2
export struct TimerCapsule {
  @Param store: AppStore = AppStore.getInstance();
  @Param compact: boolean = false;
  @Local breath: boolean = false;
  private breathTimer: number = -1;

  aboutToAppear(): void {
    this.syncBreathTimer();
  }

  @Monitor('store.timer.stage')
  onStageChanged(): void {
    this.syncBreathTimer();
  }

  private syncBreathTimer(): void {
    if (this.timer.stage === TimerStage.FOCUSING) {
      if (this.breathTimer < 0) {
        this.breathTimer = setInterval((): void => {
          this.breath = !this.breath;
        }, Motion.BREATH / 2);
      }
    } else if (this.breathTimer >= 0) {
      clearInterval(this.breathTimer);
      this.breathTimer = -1;
      this.breath = false;
    }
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

  private roundIndices(): number[] {
    const out: number[] = [];
    for (let i = 1; i <= this.store.roundsPerCycle; i++) {
      out.push(i);
    }
    return out;
  }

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
      return t.isLongBreak ? '长休息时间，离开座位放松一下吧' : '休息一下，起来走两步或看看远处';
    }
    if (t.stage === TimerStage.BREAK_PAUSED) {
      return t.isLongBreak ? '长休息已暂停' : '休息已暂停';
    }
    if (t.stage === TimerStage.FOCUSING) {
      if (this.store.deepFocusMode) {
        return '深度沉浸中 · 留在自习室完成额外 +2 星光';
      }
      return this.store.engine.isPlaying ? '专注中 · 轻点画面可随时暂停' : '专注中';
    }
    if (t.stage === TimerStage.PAUSED) {
      return '已暂停 · 随时可以继续';
    }
    if (this.store.engine.isPlaying) {
      return this.store.ambient.length > 0 ? '氛围音正在播放' : 'Lofi 电台正在播放';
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
      return t.isLongBreak ? '跳过长休息' : '跳过休息';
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

  private dotColor(roundIdx: number): string {
    const cur: number = this.timer.currentRound;
    if (roundIdx < cur) {
      return '#A79CF0';
    }
    if (roundIdx === cur) {
      return '#FFFFFF';
    }
    return 'rgba(255,255,255,0.24)';
  }

  @Builder
  activeTodoPill(todo: TodoItem) {
    Row({ space: 6 }) {
      IconGlyph({ name: $r('sys.symbol.checkmark_circle'), glyphSize: 16, color: '#EDE9F7' })
      Text(`${todo.title} · ${todo.completedPomodoros}/${todo.targetPomodoros}`)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .onClick((): void => this.store.openPage(Page.TODO))
      Button({ type: ButtonType.Circle }) {
        Image($r('app.media.ic_shell_close'))
          .width(12)
          .height(12)
          .fillColor('#EDE9F7')
      }
      .width(36)
      .height(36)
      .backgroundColor(Color.Transparent)
      .accessibilityText('解除当前关联待办')
      .onClick((): void => {
        this.store.unbindActiveTodo();
        ToastQueue.show('已解除关联待办');
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 40 })
    .padding({ left: 10, right: 4 })
    .borderRadius(14)
    .backgroundColor('#99262042')
    .border({ width: 1, color: 'rgba(255,255,255,0.18)' })
  }

  build() {
    Column({ space: this.compact ? 8 : 10 }) {
      if (!this.compact) {
        // 第一行：专注标签胶囊（白字 + 深紫底 >= 7:1）+ 声音开关
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            Text(this.timer.tag)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .maxLines(1)
            Text(this.timer.mode === 'pomodoro' ? `· ${this.store.focusMinutes} 分` : '· 正计时')
              .fontSize(13)
              .fontColor('#FFFFFF')
              .maxLines(1)
            if (this.store.deepFocusMode) {
              Text('· 沉浸')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.glass_ink'))
                .maxLines(1)
            }
          }
          .constraintSize({ minHeight: 44 })
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .borderRadius(22)
          .backgroundColor('#99262042')
          .border({ width: 1, color: 'rgba(255,255,255,0.18)' })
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
          .width(44)
          .height(44)
          .backgroundColor('rgba(255,255,255,0.14)')
          .accessibilityText(this.store.engine.isPlaying ? '暂停氛围音' : '播放氛围音')
          .onClick((): void => this.store.togglePlayback())
        }
        .width('100%')

        if (this.store.activeTodo()) {
          this.activeTodoPill(this.store.activeTodo() as TodoItem)
        }
      }

      Text(this.clockText())
        .fontSize(this.compact ? 44 : 60)
        .fontWeight(FontWeight.Bold)
        .fontColor('#F8F6FC')
        .fontFeature('tnum')
        .letterSpacing(-1)
        .translate({ x: this.store.burnShift })
        .accessibilityText(this.clockText())

      if (this.timer.mode === 'pomodoro') {
        Row({ space: 6 }) {
          ForEach(this.roundIndices(), (idx: number) => {
            Row()
              .width(idx === this.timer.currentRound ? 14 : 6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(this.dotColor(idx))
          }, (idx: number): string => `rd_${idx}_${this.timer.currentRound}`)
          Text(this.timer.stage === TimerStage.BREAK || this.timer.stage === TimerStage.BREAK_PAUSED
            ? (this.timer.isLongBreak ? '长休息' : '短休息')
            : `第 ${this.timer.currentRound}/${this.timer.roundsPerCycle} 轮`)
            .fontSize(12)
            .fontColor('#EDE9F7')
            .margin({ left: 4 })
        }
        .accessibilityLevel('no')
      }

      // 呼吸进度条
      Stack({ alignContent: Alignment.Start }) {
        Row()
          .height(5)
          .width('100%')
          .borderRadius(3)
          .backgroundColor('rgba(255,255,255,0.16)')
        if (this.timer.mode === 'pomodoro' && this.timer.stage !== TimerStage.IDLE) {
          Row()
            .height(5)
            .width(`${Math.round(this.timer.progress * 100)}%`)
            .borderRadius(3)
            .backgroundColor('#A79CF0')
            .opacity(this.timer.stage === TimerStage.FOCUSING ? (this.breath ? 1 : 0.45) : 1)
            .animation({ duration: Motion.BREATH / 2, curve: Curve.EaseInOut })
        }
      }
      .width('100%')
      .height(5)
      .accessibilityLevel('no')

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
          .fontColor('#FFFFFF')
          .borderRadius(16)
          .backgroundColor(this.timer.stage === TimerStage.FOCUSING ? 'rgba(255,255,255,0.16)' : '#6F62C4')
          .border(this.timer.stage === TimerStage.FOCUSING
            ? { width: 1, color: 'rgba(255,255,255,0.28)' } : { width: 0, color: Color.Transparent })
          .onClick((): void => this.onMainTap())

        if (this.timer.stage === TimerStage.PAUSED) {
          Row({ space: 12 }) {
            Button('结束本轮')
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .fontColor('#EDE9F7')
              .backgroundColor('rgba(255,255,255,0.10)')
              .borderRadius(14)
              .accessibilityText('结束本轮')
              .onClick((): void => this.store.requestStopFocus())
            Button('重新开始')
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .fontColor('#EDE9F7')
              .backgroundColor('rgba(255,255,255,0.10)')
              .borderRadius(14)
              .onClick((): void => this.store.requestRestartFocus())
          }
          .width('100%')
        } else if (this.timer.stage === TimerStage.BREAK || this.timer.stage === TimerStage.BREAK_PAUSED) {
          Text(this.timer.isLongBreak ? '长休息时间 · 点上方按钮可提前结束' : '休息时间 · 点上方按钮跳过')
            .fontSize(12)
            .fontColor(Glass.INK_DIM)
        }
      } else {
        if (this.store.activeTodo()) {
          Text((this.store.activeTodo() as TodoItem).title)
            .fontSize(12)
            .fontColor('#EDE9F7')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Row({ space: 8 }) {
          IconGlyph({
            name: this.timer.stage === TimerStage.FOCUSING ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'),
            glyphSize: 16,
            color: '#EDE9F7'
          })
          Text(this.timer.stage === TimerStage.FOCUSING ? '专注中' : '已暂停')
            .fontSize(12)
            .fontColor('#EDE9F7')
        }
        .constraintSize({ minHeight: 44 })
        .padding({ left: 12, right: 12 })
        .accessibilityText(this.timer.stage === TimerStage.FOCUSING ? '专注中，点按暂停' : '已暂停，点按继续')
        .onClick((): void => this.store.toggleFocusPause())
      }
    }
    .width(this.compact ? 216 : 308)
    .padding(this.compact ? { left: 18, right: 18, top: 14, bottom: 12 } : { left: 20, right: 20, top: 16, bottom: 18 })
    .borderRadius(this.compact ? 26 : 28)
    .backgroundColor(Glass.BG)
    .border({ width: 1, color: Glass.BORDER })
    .backdropBlur(14)
    .alignItems(HorizontalAlign.Center)
  }
}

/**
 * 完成卡：一轮专注结束后弹出，展示轮次进度、关联待办快捷完成、收获笔记输入与休息引导。
 */
@ComponentV2
export struct CompletionCard {
  @Param store: AppStore = AppStore.getInstance();

  private linkedTodo(): TodoItem | null {
    return this.store.findTodo(this.store.lastSessionTodoId);
  }

  build() {
    ModalOverlay({
      show: this.store.completion !== null,
      onClose: (): void => this.store.dismissCompletion()
    }) {
      Column({ space: 12 }) {
        if (this.store.completion) {
          Text(this.store.completion.mode === 'pomodoro'
            ? (this.store.completion.longBreakSuggested
              ? `已完成完整 ${this.store.completion.totalRounds} 轮循环`
              : `第 ${this.store.completion.round}/${this.store.completion.totalRounds} 轮完成了`)
            : '这一段专注完成了')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.accent_text'))

          Text(`又专注了 ${Math.floor(this.store.completion.seconds / 60)} 分钟`)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ink_primary'))
            .textAlign(TextAlign.Center)

          Row({ space: 6 }) {
            IconGlyph({ name: $r('sys.symbol.star_fill'), glyphSize: 18, color: $r('app.color.accent_text') })
            Text(this.store.lastSessionBonusStars > 0
              ? `获得 +${Math.floor(this.store.completion.seconds / 60) + this.store.lastSessionBonusStars} 星光（含深度沉浸 +${this.store.lastSessionBonusStars}）`
              : `获得 +${Math.floor(this.store.completion.seconds / 60)} 星光`)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.accent_text'))
          }

          if (this.linkedTodo()) {
            Column({ space: 8 }) {
              Row({ space: 6 }) {
                Text((this.linkedTodo() as TodoItem).title)
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.ink_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                Text(`🍅 ${(this.linkedTodo() as TodoItem).completedPomodoros}/${(this.linkedTodo() as TodoItem).targetPomodoros}`)
                  .fontSize(12)
                  .fontColor($r('app.color.ink_secondary'))
                  .fontFeature('tnum')
              }
              .width('100%')

              if (!(this.linkedTodo() as TodoItem).done) {
                Row({ space: 8 }) {
                  Button('已完成此待办')
                    .layoutWeight(1)
                    .height(44)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Color.White)
                    .backgroundColor($r('app.color.success_solid'))
                    .borderRadius(12)
                    .onClick((): void => {
                      const t: TodoItem | null = this.linkedTodo();
                      if (t && !t.done) {
                        this.store.toggleTodo(t.id);
                        ToastQueue.show('已完成待办');
                      }
                    })
                  Button('解除关联')
                    .height(44)
                    .fontSize(13)
                    .fontColor($r('app.color.ink_primary'))
                    .backgroundColor($r('app.color.bg_card'))
                    .border({ width: 1, color: $r('app.color.field_border') })
                    .borderRadius(12)
                    .onClick((): void => {
                      this.store.unbindActiveTodo();
                      this.store.lastSessionTodoId = '';
                    })
                }
                .width('100%')
              } else {
                Text('✓ 已完成这件待办')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.success'))
                  .width('100%')
              }
            }
            .width('100%')
            .padding(12)
            .borderRadius(14)
            .backgroundColor($r('app.color.bg_primary'))
            .border({ width: 1, color: $r('app.color.line') })
          }

          if (this.store.lastSessionId.length > 0) {
            TextInput({
              text: this.store.completionNote,
              placeholder: '记录本轮专注收获（可选）…'
            })
              .width('100%')
              .height(44)
              .fontSize(14)
              .fontColor($r('app.color.ink_primary'))
              .placeholderColor($r('app.color.ink_secondary'))
              .caretColor($r('app.color.accent_text'))
              .backgroundColor($r('app.color.bg_primary'))
              .border({ width: 1, color: $r('app.color.field_border') })
              .borderRadius(12)
              .enterKeyType(EnterKeyType.Done)
              .onChange((v: string): void => {
                this.store.saveCompletionNote(v);
              })
          }

          Text(closingLine(this.store.completion.seconds))
            .fontSize(13)
            .lineHeight(20)
            .fontColor($r('app.color.ink_secondary'))
            .textAlign(TextAlign.Center)
            .width('100%')

          if (this.store.timer.stage === TimerStage.BREAK || this.store.timer.stage === TimerStage.BREAK_PAUSED) {
            Text(`${this.store.timer.isLongBreak ? '长休息中' : '休息中'} · 剩余 ${formatClock(this.store.timer.breakRemaining)}`)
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
            Button(this.store.timer.isLongBreak
              ? `开始长休息 ${this.store.longBreakMinutes} 分钟`
              : `休息 ${this.store.breakMinutes} 分钟`)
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
              .border({ width: 1, color: $r('app.color.field_border') })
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

/** 底部左侧的陪伴小徽章：今天专注了多久、每日目标进度与小猫陪伴状态。 */
@ComponentV2
export struct CompanionBadge {
  @Param store: AppStore = AppStore.getInstance();

  private hasCat(): boolean {
    return this.store.isPlaced('cat') || this.store.sceneId === 'study';
  }

  private goalLabel(): string {
    const goal = evaluateDailyGoal(this.store.todaySeconds, this.store.dailyGoalMinutes);
    const prefix: string = this.hasCat() ? '小橘陪伴 · ' : '';
    if (goal.reached) {
      return `${prefix}今日 ${goal.todayMinutes}/${goal.goalMinutes} 分 · 已达标`;
    }
    return `${prefix}今日 ${goal.todayMinutes}/${goal.goalMinutes} 分`;
  }

  private goalRatioPercent(): number {
    const goal = evaluateDailyGoal(this.store.todaySeconds, this.store.dailyGoalMinutes);
    return Math.round(goal.ratio * 100);
  }

  build() {
    Row({ space: 8 }) {
      Text(this.hasCat() ? '🐱' : '✦')
        .fontSize(14)
        .accessibilityLevel('no')
      Text(this.goalLabel())
        .fontSize(12)
        .fontColor($r('app.color.glass_ink'))
        .maxLines(1)
        .fontFeature('tnum')
      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width(28)
          .height(4)
          .borderRadius(2)
          .backgroundColor($r('app.color.glass_fill'))
        if (this.goalRatioPercent() > 0) {
          Row()
            .width(Math.max(4, Math.round(28 * this.goalRatioPercent() / 100)))
            .height(4)
            .borderRadius(2)
            .backgroundColor($r('app.color.accent'))
        }
      }
      .width(28)
      .height(4)
      .accessibilityLevel('no')
    }
    .constraintSize({ minHeight: 44 })
    .padding({ left: 14, right: 14, top: 8, bottom: 8 })
    .borderRadius(22)
    .backgroundColor(Glass.BG)
    .border({ width: 1, color: Glass.BORDER })
    .backdropBlur(10)
    .accessibilityText(this.goalLabel())
    .onClick((): void => this.store.openPage('stats'))
  }
}
