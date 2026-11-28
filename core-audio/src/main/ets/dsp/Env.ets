import { Rng } from './Rng';

export function clamp(v: number, min: number, max: number): number {
  return v < min ? min : (v > max ? max : v);
}

export function lerp(a: number, b: number, t: number): number {
  return a + (b - a) * t;
}

export function dbToGain(db: number): number {
  return Math.pow(10, db / 20);
}

/** 等响度换算用：分贝 → 平方增益（能量比）。 */
export function dbToPower(db: number): number {
  return Math.pow(10, db / 10);
}

/** 指数衰减的每样本系数：t60Ms 为衰减 60 dB 所需时间。 */
export function decayCoeff(t60Ms: number, sampleRate: number): number {
  return Math.exp(-6.907755 / (Math.max(0.05, t60Ms) * sampleRate / 1000));
}

/** 时间常数（ms）→ 一阶平滑系数。 */
export function tauCoeff(tauMs: number, sampleRate: number): number {
  return 1 - Math.exp(-1000 / (Math.max(0.02, tauMs) * sampleRate));
}

/**
 * 控制信号的平滑跟踪：逐样本向 target 靠拢，避免参数跳变带来的「咔哒」。
 * 音量推子、总线淡入淡出、截止频率缓动都用它。
 */
export class Smooth {
  value: number;
  target: number;
  private a: number;

  constructor(initial: number = 0) {
    this.value = initial;
    this.target = initial;
    this.a = 0.001;
  }

  setTau(tauMs: number, sampleRate: number): void {
    this.a = tauCoeff(tauMs, sampleRate);
  }

  jump(v: number): void {
    this.value = v;
    this.target = v;
  }

  step(): number {
    this.value += (this.target - this.value) * this.a;
    return this.value;
  }

  isSettled(eps: number = 1e-4): boolean {
    return Math.abs(this.target - this.value) < eps;
  }
}

/**
 * 缓慢随机游走：在 [min, max] 之间漫无目的地漂移的控制信号。
 * 海浪的涌、风的阵、雨势的大小、咖啡馆人声的起伏，都是它。
 */
export class SmoothNoise {
  value: number;
  private target: number;
  private a: number;
  private hold: number = 0;
  private intervalSamples: number = 4800;
  private min: number = 0;
  private max: number = 1;
  private jump: number = 0.3;
  private rng: Rng;

  constructor(rng: Rng, initial: number = 0.5) {
    this.rng = rng;
    this.value = initial;
    this.target = initial;
    this.a = 0.0005;
  }

  setRange(min: number, max: number, maxStep: number): void {
    this.min = min;
    this.max = max;
    this.jump = maxStep;
  }

  /** tauMs 为追逐目标的时间常数；intervalSec 为大约多久换一次目标。 */
  setRates(tauMs: number, intervalSec: number, sampleRate: number): void {
    this.a = tauCoeff(tauMs, sampleRate);
    this.intervalSamples = Math.max(8, intervalSec * sampleRate);
    this.hold = 0;
  }

  step(): number {
    this.value += (this.target - this.value) * this.a;
    this.hold -= 1;
    if (this.hold <= 0) {
      this.target = clamp(this.value + this.rng.bipolar() * this.jump, this.min, this.max);
      this.hold = this.intervalSamples * (0.5 + this.rng.next());
    }
    return this.value;
  }

  reset(): void {
    this.hold = 0;
  }
}

/**
 * 泊松事件源：每个样本以 p = rate / fs 的概率触发一次事件。
 * 返回 true 的那一刻调用方应触发一个颗粒。事件足够稀疏时无需真正采样泊松分布。
 */
export class Poisson {
  private p: number = 0;
  private rng: Rng;

  constructor(rng: Rng) {
    this.rng = rng;
  }

  /** 每秒平均事件数。 */
  setRate(ratePerSecond: number, sampleRate: number): void {
    this.p = Math.min(0.5, ratePerSecond / sampleRate);
  }

  /** scale 临时按倍率缩放事件密度（例如雨势大小），不必重设系数。 */
  fire(scale: number = 1): boolean {
    return this.rng.next() < this.p * scale;
  }
}
