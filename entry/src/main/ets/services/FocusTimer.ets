import { FocusMode } from '../data/Types';
import { evaluateCompletedRound } from '../model/FocusStatsLogic';

/** 计时器所处的阶段。 */
export class TimerStage {
  /** 没在计时：显示「开始专注」 */
  static readonly IDLE: string = 'idle';
  static readonly FOCUSING: string = 'focusing';
  static readonly PAUSED: string = 'paused';
  /** 一轮专注结束，等用户选「休息」或「继续」 */
  static readonly DONE: string = 'done';
  static readonly BREAK: string = 'break';
  static readonly BREAK_PAUSED: string = 'breakPaused';
}

/** 一次计时结束时的结果，交给 AppStore 去入库、发星光、放提示音。 */
export class TimerResult {
  /** focus = 一轮专注结束；break = 休息结束 */
  kind: string;
  completed: boolean;
  seconds: number;
  mode: string;
  tag: string;
  plannedMinutes: number;
  round: number;
  totalRounds: number;
  longBreakSuggested: boolean;

  constructor(kind: string, completed: boolean, seconds: number, mode: string, tag: string,
    plannedMinutes: number, round: number = 1, totalRounds: number = 4, longBreakSuggested: boolean = false) {
    this.kind = kind;
    this.completed = completed;
    this.seconds = seconds;
    this.mode = mode;
    this.tag = tag;
    this.plannedMinutes = plannedMinutes;
    this.round = round;
    this.totalRounds = totalRounds;
    this.longBreakSuggested = longBreakSuggested;
  }
}

const TICK_MS: number = 250;

/**
 * 专注计时器：支持多轮循环番茄钟（短休 + 满轮自动长休息）与自由正计时。
 *
 * 时间以「结束时刻的时间戳」为准而不是累加滴答：切后台、系统休眠、定时器被节流都不会让时间走慢；
 * 回到前台时只要刷新一次，剩余时间就是对的。界面每 250ms 刷新一次显示用的 remaining / elapsed。
 */
@ObservedV2
export class FocusTimer {
  @Trace mode: FocusMode = 'pomodoro';
  @Trace stage: string = TimerStage.IDLE;
  /** 专注：剩余秒数；正计时：已专注秒数 */
  @Trace remaining: number = 25 * 60;
  @Trace elapsed: number = 0;
  @Trace tag: string = '学习';
  /** 休息的剩余秒数 */
  @Trace breakRemaining: number = 0;
  /** 本轮休息的总秒数（用于实况窗与进度计算） */
  @Trace activeBreakTotalSeconds: number = 5 * 60;
  /** 本轮专注开始时的分钟数，完成卡用它写「又专注了 N 分钟」 */
  @Trace plannedMinutes: number = 25;
  /** 当前所处番茄轮次（1..roundsPerCycle） */
  @Trace currentRound: number = 1;
  /** 每几轮触发一次长休息 */
  @Trace roundsPerCycle: number = 4;
  /** 当前/即将进入的休息是否为长休息 */
  @Trace isLongBreak: boolean = false;

  focusMinutes: number = 25;
  breakMinutes: number = 5;
  longBreakMinutes: number = 15;
  /** 一轮计时结束时回调（专注结束 / 休息结束 / 提前结束） */
  onFinish: ((result: TimerResult) => void) | null = null;

  private endAt: number = 0;
  private startedAt: number = 0;
  /** 暂停前已经专注的秒数 */
  private accumulated: number = 0;
  private tickTimer: number = -1;
  private pendingNextRound: number = 1;

  get isRunning(): boolean {
    return this.stage === TimerStage.FOCUSING || this.stage === TimerStage.BREAK;
  }

  private pausedSeconds(): number {
    return this.accumulated;
  }

  configure(focusMinutes: number, breakMinutes: number, roundsPerCycle: number = 4,
    longBreakMinutes: number = 15): void {
    this.focusMinutes = focusMinutes;
    this.breakMinutes = breakMinutes;
    this.roundsPerCycle = Math.max(2, Math.min(8, roundsPerCycle));
    this.longBreakMinutes = Math.max(5, Math.min(60, longBreakMinutes));
    if (this.currentRound > this.roundsPerCycle) {
      this.currentRound = 1;
    }
    if (this.stage === TimerStage.IDLE) {
      this.applyIdleDisplay();
    }
  }

  /** 空闲时的显示：番茄钟显示设定时长，正计时显示 00:00。 */
  applyIdleDisplay(): void {
    this.remaining = this.focusMinutes * 60;
    this.elapsed = 0;
    this.plannedMinutes = this.focusMinutes;
  }

  setMode(mode: FocusMode): void {
    if (this.stage !== TimerStage.IDLE) {
      return;
    }
    this.mode = mode;
    this.applyIdleDisplay();
  }

  resetCycle(): void {
    this.currentRound = 1;
    this.pendingNextRound = 1;
    this.isLongBreak = false;
  }

  /** 开始一轮专注。 */
  start(): void {
    if (this.stage !== TimerStage.IDLE && this.stage !== TimerStage.DONE) {
      return;
    }
    if (this.stage === TimerStage.DONE) {
      this.currentRound = this.pendingNextRound;
    }
    this.isLongBreak = false;
    this.stage = TimerStage.FOCUSING;
    this.accumulated = 0;
    this.startedAt = Date.now();
    this.plannedMinutes = this.focusMinutes;
    this.endAt = this.mode === 'pomodoro' ? this.startedAt + this.focusMinutes * 60000 : 0;
    this.remaining = this.focusMinutes * 60;
    this.elapsed = 0;
    this.startTicking();
  }

  pause(): void {
    if (this.stage === TimerStage.FOCUSING) {
      this.accumulated = this.focusedSeconds();
      this.stage = TimerStage.PAUSED;
      this.stopTicking();
    } else if (this.stage === TimerStage.BREAK) {
      this.breakRemaining = Math.max(0, Math.ceil((this.endAt - Date.now()) / 1000));
      this.stage = TimerStage.BREAK_PAUSED;
      this.stopTicking();
    }
  }

  resume(): void {
    const now: number = Date.now();
    if (this.stage === TimerStage.PAUSED) {
      this.accumulated = this.pausedSeconds();
      this.startedAt = now - this.accumulated * 1000;
      this.endAt = this.mode === 'pomodoro' ? now + (this.focusMinutes * 60 - this.accumulated) * 1000 : 0;
      this.stage = TimerStage.FOCUSING;
      this.startTicking();
    } else if (this.stage === TimerStage.BREAK_PAUSED) {
      this.endAt = now + this.breakRemaining * 1000;
      this.stage = TimerStage.BREAK;
      this.startTicking();
    }
  }

  /** 用户主动结束这一轮（没走完）。 */
  stopEarly(): void {
    if (this.stage !== TimerStage.FOCUSING && this.stage !== TimerStage.PAUSED) {
      return;
    }
    const seconds: number = this.focusedSeconds();
    this.stopTicking();
    this.stage = TimerStage.IDLE;
    this.isLongBreak = false;
    this.applyIdleDisplay();
    if (this.onFinish) {
      this.onFinish(new TimerResult('focus', false, seconds, this.mode, this.tag,
        this.plannedMinutes, this.currentRound, this.roundsPerCycle, false));
    }
  }

  /** 专注结束后开始休息（满轮时自动走长休息时长）。 */
  startBreak(): void {
    if (this.stage !== TimerStage.DONE && this.stage !== TimerStage.FOCUSING) {
      return;
    }
    const mins: number = this.isLongBreak ? this.longBreakMinutes : this.breakMinutes;
    this.activeBreakTotalSeconds = mins * 60;
    this.breakRemaining = this.activeBreakTotalSeconds;
    this.endAt = Date.now() + this.breakRemaining * 1000;
    this.stage = TimerStage.BREAK;
    this.startTicking();
  }

  /** 跳过休息，推进到下一轮并回到空闲。 */
  skipBreak(): void {
    if (this.stage !== TimerStage.BREAK && this.stage !== TimerStage.BREAK_PAUSED) {
      return;
    }
    this.stopTicking();
    this.currentRound = this.pendingNextRound;
    this.isLongBreak = false;
    this.stage = TimerStage.IDLE;
    this.applyIdleDisplay();
  }

  /** 不休息直接准备下一轮（完成卡「继续专注」调用）。 */
  advanceAfterDone(): void {
    this.currentRound = this.pendingNextRound;
    this.isLongBreak = false;
    this.stage = TimerStage.IDLE;
    this.applyIdleDisplay();
  }

  /** 回到前台时调用：按时间戳重算一遍，该结束的立刻结束。 */
  refresh(): void {
    if (this.stage === TimerStage.FOCUSING || this.stage === TimerStage.BREAK) {
      this.tick();
    }
  }

  /** 已专注的秒数（番茄钟与正计时通用）。 */
  focusedSeconds(): number {
    if (this.stage === TimerStage.FOCUSING) {
      return Math.floor((Date.now() - this.startedAt) / 1000);
    }
    if (this.stage === TimerStage.PAUSED || this.stage === TimerStage.DONE) {
      return this.accumulated;
    }
    return 0;
  }

  /** 番茄钟的进度 0~1；正计时没有固定进度。 */
  get progress(): number {
    if (this.mode !== 'pomodoro') {
      return 0;
    }
    const total: number = this.focusMinutes * 60;
    return total > 0 ? Math.max(0, Math.min(1, 1 - this.remaining / total)) : 0;
  }

  /** 下一次休息的分钟数（供完成卡按钮文案展示）。 */
  get nextBreakMinutes(): number {
    return this.isLongBreak ? this.longBreakMinutes : this.breakMinutes;
  }

  private startTicking(): void {
    if (this.tickTimer < 0) {
      this.tickTimer = setInterval((): void => {
        this.tick();
      }, TICK_MS);
    }
    this.tick();
  }

  private stopTicking(): void {
    if (this.tickTimer >= 0) {
      clearInterval(this.tickTimer);
      this.tickTimer = -1;
    }
  }

  private tick(): void {
    if (this.stage === TimerStage.FOCUSING) {
      const seconds: number = this.focusedSeconds();
      this.elapsed = seconds;
      if (this.mode === 'pomodoro') {
        this.remaining = Math.max(0, Math.ceil((this.endAt - Date.now()) / 1000));
        if (Date.now() >= this.endAt) {
          this.accumulated = this.focusMinutes * 60;
          this.remaining = 0;
          this.finishFocus(true);
          return;
        }
      }
    } else if (this.stage === TimerStage.BREAK) {
      this.breakRemaining = Math.max(0, Math.ceil((this.endAt - Date.now()) / 1000));
      if (Date.now() >= this.endAt) {
        const finishedLong: boolean = this.isLongBreak;
        const breakSec: number = this.activeBreakTotalSeconds;
        this.breakRemaining = 0;
        this.stopTicking();
        this.currentRound = this.pendingNextRound;
        this.isLongBreak = false;
        this.stage = TimerStage.IDLE;
        this.applyIdleDisplay();
        if (this.onFinish) {
          this.onFinish(new TimerResult('break', true, breakSec, this.mode, this.tag,
            this.plannedMinutes, this.currentRound, this.roundsPerCycle, finishedLong));
        }
      }
    }
  }

  private finishFocus(completed: boolean): void {
    this.stopTicking();
    this.stage = TimerStage.DONE;
    const finishedRound: number = this.currentRound;
    if (completed && this.mode === 'pomodoro') {
      const adv = evaluateCompletedRound(this.currentRound, this.roundsPerCycle,
        this.breakMinutes, this.longBreakMinutes);
      this.isLongBreak = adv.isLongBreak;
      this.pendingNextRound = adv.nextRound;
    } else {
      this.isLongBreak = false;
      this.pendingNextRound = this.currentRound;
    }
    if (this.onFinish) {
      this.onFinish(new TimerResult('focus', completed, this.accumulated, this.mode, this.tag,
        this.plannedMinutes, finishedRound, this.roundsPerCycle, this.isLongBreak));
    }
  }
}
