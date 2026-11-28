import { fastSine } from './Tables';

/**
 * TPT 状态变量滤波（Zavalishin / Cytomic SVF）。
 * 一组状态同时给出 low / band / high / notch 四路输出；截止频率可以逐样本调制而不失稳，
 * 是全部环境音「流动感」的来源。
 */
export class Svf {
  low: number = 0;
  band: number = 0;
  high: number = 0;
  notch: number = 0;
  private ic1: number = 0;
  private ic2: number = 0;
  private a1: number = 1;
  private a2: number = 0;
  private a3: number = 0;
  private k: number = 1;
  private readonly sampleRate: number;

  constructor(sampleRate: number) {
    this.sampleRate = sampleRate;
    this.set(1000, 0.707);
  }

  /** freqHz 截止 / 中心频率，q 为品质因数（带通取 0.5~20）。 */
  set(freqHz: number, q: number): void {
    const f: number = Math.min(freqHz, this.sampleRate * 0.45);
    const g: number = Math.tan(Math.PI * Math.max(10, f) / this.sampleRate);
    this.applyGK(g, Math.max(0.05, q));
  }

  /** 直接用 g = tan(πf/fs) 设参：调用方可以自己对 g 做线性插值，得到平滑扫频。 */
  applyGK(g: number, q: number): void {
    const gg: number = Math.min(40, Math.max(0.0005, g));
    this.k = 1 / Math.max(0.05, q);
    this.a1 = 1 / (1 + gg * (gg + this.k));
    this.a2 = gg * this.a1;
    this.a3 = gg * this.a2;
  }

  /** 便捷：按倍频程偏移扫频，offset 为 0 时不变。 */
  setShifted(baseFreqHz: number, octaves: number, q: number): void {
    this.set(baseFreqHz * Math.pow(2, octaves), q);
  }

  process(x: number): void {
    const v3: number = x - this.ic2;
    const v1: number = this.a1 * this.ic1 + this.a2 * v3;
    const v2: number = this.ic2 + this.a2 * this.ic1 + this.a3 * v3;
    this.ic1 = 2 * v1 - this.ic1;
    this.ic2 = 2 * v2 - this.ic2;
    this.low = v2;
    this.band = v1;
    this.high = x - this.k * v1 - v2;
    this.notch = v2 + this.high;
  }

  reset(): void {
    this.ic1 = 0;
    this.ic2 = 0;
  }

  /** 下面四个便捷方法：处理一个样本并直接返回对应输出。 */
  lp(x: number): number {
    this.process(x);
    return this.low;
  }

  hp(x: number): number {
    this.process(x);
    return this.high;
  }

  bp(x: number): number {
    this.process(x);
    return this.band;
  }
}

/** RBJ 双二阶节：参数固定的音色整形（高通 / 低通 / 峰值 / 高架）。 */
export class Biquad {
  private b0: number = 1;
  private b1: number = 0;
  private b2: number = 0;
  private a1: number = 0;
  private a2: number = 0;
  private x1: number = 0;
  private x2: number = 0;
  private y1: number = 0;
  private y2: number = 0;
  private readonly sampleRate: number;

  constructor(sampleRate: number) {
    this.sampleRate = sampleRate;
  }

  lowpass(freqHz: number, q: number): void {
    const w0: number = 2 * Math.PI * Math.min(freqHz, this.sampleRate * 0.45) / this.sampleRate;
    const cw: number = Math.cos(w0);
    const sw: number = Math.sin(w0);
    const alpha: number = sw / (2 * q);
    const a0: number = 1 + alpha;
    this.b0 = ((1 - cw) / 2) / a0;
    this.b1 = (1 - cw) / a0;
    this.b2 = this.b0;
    this.a1 = (-2 * cw) / a0;
    this.a2 = (1 - alpha) / a0;
  }

  highpass(freqHz: number, q: number): void {
    const w0: number = 2 * Math.PI * Math.min(freqHz, this.sampleRate * 0.45) / this.sampleRate;
    const cw: number = Math.cos(w0);
    const sw: number = Math.sin(w0);
    const alpha: number = sw / (2 * q);
    const a0: number = 1 + alpha;
    this.b0 = ((1 + cw) / 2) / a0;
    this.b1 = -(1 + cw) / a0;
    this.b2 = this.b0;
    this.a1 = (-2 * cw) / a0;
    this.a2 = (1 - alpha) / a0;
  }

  /** 峰值滤波：dbGain > 0 提升，< 0 衰减。 */
  peaking(freqHz: number, q: number, dbGain: number): void {
    const w0: number = 2 * Math.PI * Math.min(freqHz, this.sampleRate * 0.45) / this.sampleRate;
    const cw: number = Math.cos(w0);
    const sw: number = Math.sin(w0);
    const alpha: number = sw / (2 * q);
    const amp: number = Math.pow(10, dbGain / 40);
    const a0: number = 1 + alpha / amp;
    this.b0 = (1 + alpha * amp) / a0;
    this.b1 = (-2 * cw) / a0;
    this.b2 = (1 - alpha * amp) / a0;
    this.a1 = (-2 * cw) / a0;
    this.a2 = (1 - alpha / amp) / a0;
  }

  /** 高架滤波：提升 / 衰减高频。 */
  highShelf(freqHz: number, q: number, dbGain: number): void {
    const w0: number = 2 * Math.PI * Math.min(freqHz, this.sampleRate * 0.45) / this.sampleRate;
    const cw: number = Math.cos(w0);
    const sw: number = Math.sin(w0);
    const alpha: number = sw * Math.sqrt(2) / 2 * (1 / q);
    const amp: number = Math.pow(10, dbGain / 40);
    const beta: number = 2 * Math.sqrt(amp) * alpha;
    const a0: number = amp + 1 + (amp - 1) * cw + beta;
    this.b0 = (amp * (amp + 1 + (amp - 1) * cw + beta)) / a0;
    this.b1 = (-2 * amp * (amp - 1 + (amp + 1) * cw)) / a0;
    this.b2 = (amp * (amp + 1 + (amp - 1) * cw - beta)) / a0;
    this.a1 = (-2 * (amp - 1 + (amp + 1) * cw)) / a0;
    this.a2 = (amp + 1 + (amp - 1) * cw - beta) / a0;
  }

  process(x: number): number {
    const y: number = this.b0 * x + this.b1 * this.x1 + this.b2 * this.x2
      - this.a1 * this.y1 - this.a2 * this.y2;
    this.x2 = this.x1;
    this.x1 = x;
    this.y2 = this.y1;
    this.y1 = y;
    return y;
  }

  reset(): void {
    this.x1 = 0;
    this.x2 = 0;
    this.y1 = 0;
    this.y2 = 0;
  }
}

/** 一阶低通：包络、控制信号平滑、混响阻尼。 */
export class OnePole {
  y: number = 0;
  private a: number = 0.01;

  /** tauMs 为时间常数（到 63% 的时间）。 */
  setTau(tauMs: number, sampleRate: number): void {
    const tauSamples: number = Math.max(0.02, tauMs * sampleRate / 1000);
    this.a = 1 - Math.exp(-1 / tauSamples);
  }

  /** 直接给系数（0~1）。 */
  setCoeff(a: number): void {
    this.a = a;
  }

  process(x: number): number {
    this.y += this.a * (x - this.y);
    return this.y;
  }

  reset(): void {
    this.y = 0;
  }
}

/** 分数延迟线：混响、合唱、磁带抖动都从这里取。长度向上取 2 的幂。 */
export class DelayLine {
  private buf: Float32Array;
  private mask: number;
  private w: number = 0;

  constructor(maxSamples: number) {
    let size: number = 16;
    while (size < maxSamples + 2) {
      size *= 2;
    }
    this.buf = new Float32Array(size);
    this.mask = size - 1;
  }

  /** 读取 delaySamples 之前的样本（线性插值，支持小数）。必须先 read 后 write。 */
  read(delaySamples: number): number {
    const pos: number = this.w - delaySamples;
    const i0: number = Math.floor(pos) & this.mask;
    const i1: number = (i0 + 1) & this.mask;
    const frac: number = pos - Math.floor(pos);
    return this.buf[i0] + (this.buf[i1] - this.buf[i0]) * frac;
  }

  write(x: number): void {
    this.buf[this.w] = x;
    this.w = (this.w + 1) & this.mask;
  }

  clear(): void {
    this.buf.fill(0);
    this.w = 0;
  }
}

/** 缓慢的近似 tanh 饱和：暖化音色，|x| 很小时接近线性。 */
export function warmSat(x: number): number {
  const x2: number = x * x;
  return x * (27 + x2) / (27 + 9 * x2);
}

/** 正弦低频振荡器，输出 [-1, 1]。 */
export class Lfo {
  private phase: number = 0;
  private inc: number = 0;

  set(frequencyHz: number, sampleRate: number): void {
    this.inc = frequencyHz / sampleRate;
  }

  next(): number {
    const v: number = fastSine(this.phase);
    this.phase += this.inc;
    if (this.phase >= 1) {
      this.phase -= 1;
    }
    return v;
  }

  reset(): void {
    this.phase = 0;
  }
}
