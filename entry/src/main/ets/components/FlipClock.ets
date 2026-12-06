import { AppStore } from '../services/AppStore';
import { TimerStage } from '../services/FocusTimer';
import { TodoItem } from '../data/Types';
import { formatClock } from '../common/Format';
import { Glass } from '../common/CozyUi';

function padClock(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

/**
 * 极简大时钟 / 翻转屏保：全屏深色，超大 HH:MM，分钟切换时数字上滑替换。
 * 同时展示本次专注剩余、当前轮次与关联待办；任意点击退出。
 */
@ComponentV2
export struct FlipClock {
  @Param store: AppStore = AppStore.getInstance();
  @Local hourText: string = '';
  @Local minuteText: string = '';
  @Local minuteShift: number = 0;
  @Local minuteOpacity: number = 1;
  @Local remainingText: string = '';
  private clockTimer: number = -1;
  private swapTimer: number = -1;

  aboutToAppear(): void {
    this.refresh(true);
    this.clockTimer = setInterval((): void => {
      this.refresh(false);
    }, 1000);
  }

  aboutToDisappear(): void {
    if (this.clockTimer >= 0) {
      clearInterval(this.clockTimer);
      this.clockTimer = -1;
    }
    if (this.swapTimer >= 0) {
      clearTimeout(this.swapTimer);
      this.swapTimer = -1;
    }
  }

  private refresh(initial: boolean): void {
    this.remainingText = this.remainingLine();
    const now: Date = new Date();
    const hour: string = padClock(now.getHours());
    const minute: string = padClock(now.getMinutes());
    if (initial || this.minuteText.length === 0) {
      this.hourText = hour;
      this.minuteText = minute;
      return;
    }
    if (minute === this.minuteText) {
      this.hourText = hour;
      return;
    }
    this.hourText = hour;
    this.flipTo(minute);
  }

  private flipTo(minute: string): void {
    if (this.swapTimer >= 0) {
      clearTimeout(this.swapTimer);
      this.swapTimer = -1;
    }
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseIn }, (): void => {
      this.minuteShift = -22;
      this.minuteOpacity = 0;
    });
    this.swapTimer = setTimeout((): void => {
      this.minuteText = minute;
      this.minuteShift = 22;
      this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseOut }, (): void => {
        this.minuteShift = 0;
        this.minuteOpacity = 1;
      });
      this.swapTimer = -1;
    }, 185);
  }

  private remainingLine(): string {
    const stage: string = this.store.timer.stage;
    if (stage === TimerStage.IDLE || stage === TimerStage.DONE) {
      return '尚未开始专注';
    }
    if (stage === TimerStage.BREAK || stage === TimerStage.BREAK_PAUSED) {
      const label: string = this.store.timer.isLongBreak ? '长休息剩余' : '休息剩余';
      return `${label} ${formatClock(this.store.timer.breakRemaining)}`;
    }
    if (this.store.timer.mode === 'countup') {
      return `已专注 ${formatClock(this.store.timer.elapsed)}`;
    }
    const roundPrefix: string = `第 ${this.store.timer.currentRound}/${this.store.roundsPerCycle} 轮 · `;
    if (stage === TimerStage.PAUSED) {
      return `${roundPrefix}已暂停 · 剩余 ${formatClock(this.store.timer.remaining)}`;
    }
    return `${roundPrefix}本次剩余 ${formatClock(this.store.timer.remaining)}`;
  }

  private clockSize(): number {
    const width: number = this.store.windowWidthVp > 0 ? this.store.windowWidthVp : 390;
    return Math.max(64, Math.min(160, width * 0.28));
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 14 }) {
        if (this.store.activeTodo()) {
          Row({ space: 6 }) {
            Text(`当前待办 · ${(this.store.activeTodo() as TodoItem).title}`)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .constraintSize({ maxWidth: '80%' })
          .padding({ left: 14, right: 14, top: 6, bottom: 6 })
          .borderRadius(16)
          .backgroundColor('#99262042')
          .border({ width: 1, color: 'rgba(255,255,255,0.18)' })
        }

        Row() {
          Text(this.hourText)
            .fontSize(this.clockSize())
            .fontWeight(FontWeight.Bold)
            .fontColor(Glass.INK)
            .fontFeature('tnum')
          Text(':')
            .fontSize(this.clockSize())
            .fontWeight(FontWeight.Bold)
            .fontColor(Glass.ACCENT)
            .fontFeature('tnum')
            .margin({ left: 6, right: 6 })
          Column() {
            Text(this.minuteText)
              .fontSize(this.clockSize())
              .fontWeight(FontWeight.Bold)
              .fontColor(Glass.INK)
              .fontFeature('tnum')
          }
          .translate({ y: this.minuteShift })
          .opacity(this.minuteOpacity)
        }
        .alignItems(VerticalAlign.Center)
        .translate({ x: this.store.burnShift })

        Text(this.remainingText)
          .fontSize(16)
          .fontColor(Glass.INK_DIM)
          .fontFeature('tnum')
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Center)

      Column() {
        Text('轻点任意处退出')
          .fontSize(12)
          .fontColor(Glass.INK_DIM)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.End)
      .alignItems(HorizontalAlign.Center)
      .padding({ bottom: this.store.bottomInsetVp + 24 })
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.start_window_background'))
    .onClick((): void => this.store.closeClock())
  }
}
