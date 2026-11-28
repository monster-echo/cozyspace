import { Rng } from './Rng';
import { Svf, OnePole } from './Filters';
import { fastSine, WaveTables } from './Tables';
import { decayCoeff, clamp } from './Env';

/** 只用于起相 / 微小随机差，不影响声音主体可复现性。 */
const SHARED_RNG: Rng = new Rng(20261128);

function panL(pan: number): number {
  return Math.cos((clamp(pan, -1, 1) + 1) * Math.PI * 0.25);
}

function panR(pan: number): number {
  return Math.sin((clamp(pan, -1, 1) + 1) * Math.PI * 0.25);
}

/**
 * 颗粒声部的基类：一个短命的一次性发声（水滴、爆裂、鸟鸣、翻页……）。
 * 子类在 step() 里推进自己的状态，播完后把 alive 置回 false。
 */
export class GrainVoice {
  alive: boolean = false;
  gl: number = 0;
  gr: number = 0;

  /** 等功率声像，pan ∈ [-1, 1]。 */
  setPan(pan: number, gain: number): void {
    this.gl = panL(pan) * gain;
    this.gr = panR(pan) * gain;
  }

  step(): number {
    return 0;
  }
}

/**
 * 共振颗粒：一小撮噪声打进高 Q 谐振器后自然衰减。
 * 水滴、火星、键盘轴体、杯子轻碰这类「叮 / 嗒」都靠它。
 */
export class ResGrain extends GrainVoice {
  private y1: number = 0;
  private y2: number = 0;
  private c1: number = 0;
  private c2: number = 0;
  private burst: number = 0;
  private burstLevel: number = 0;
  private rng: Rng;

  constructor(rng: Rng) {
    super();
    this.rng = rng;
  }


  /** t60Ms 为余响时间；burstMs 为激励噪声长度（0.3~2ms）。 */
  trigger(freqHz: number, t60Ms: number, burstMs: number, burstLevel: number, gain: number, pan: number,
    sampleRate: number): void {
    const theta: number = 2 * Math.PI * Math.min(freqHz, sampleRate * 0.4) / sampleRate;
    const r: number = decayCoeff(t60Ms, sampleRate);
    this.c1 = 2 * r * Math.cos(theta);
    this.c2 = r * r;
    this.burst = Math.max(1, burstMs * sampleRate / 1000);
    // 谐振器对脉冲的响应幅度 ∝ 1/sin(θ)，低频会被放大几十倍；按 sin(θ) 归一，让音高不影响响度
    this.burstLevel = burstLevel * Math.sin(theta);
    this.y1 = 0;
    this.y2 = 0;
    this.alive = true;
    this.setPan(pan, gain);
  }

  step(): number {
    let x: number = 0;
    if (this.burst > 0) {
      x = this.rng.bipolar() * this.burstLevel;
      this.burst -= 1;
    }
    const y: number = this.c1 * this.y1 - this.c2 * this.y2 + x;
    this.y2 = this.y1;
    this.y1 = y;
    if (this.burst <= 0 && Math.abs(y) + Math.abs(this.y2) < 1e-5) {
      this.alive = false;
    }
    return y;
  }
}

/**
 * 音高颗粒：带滑音、起音、衰减的单音，可选颤音 / 幅度调制 / 谐波染色 / 低通亮度。
 * 鸟鸣、蛙鸣、气泡、钟声、鼓的下击都由它变化而来。
 */
export class ToneGrain extends GrainVoice {
  private phase: number = 0;
  private freq: number = 0;
  private freqEnd: number = 0;
  private glideTerm: number = 0;
  private glideMul: number = 1;
  private atk: number = 0;
  private atkCoef: number = 0.5;
  private dec: number = 0;
  private decMul: number = 1;
  private age: number = 0;
  private dur: number = 0;
  private amInc: number = 0;
  private amPhase: number = 0;
  private amDepth: number = 0;
  private vibInc: number = 0;
  private vibPhase: number = 0;
  private vibDepth: number = 0;
  private harm: number = 0;
  private tone: Float32Array = WaveTables.sine;
  private readonly lp: OnePole = new OnePole();
  private sampleRate: number;

  constructor(sampleRate: number) {
    super();
    this.sampleRate = sampleRate;
  }

  /**
   * freqStart → freqEnd 按指数滑音（glideMs 内完成大半）。
   * attackMs / decayMs：起音时间与衰减时间常数；durMs：总时长上限。
   * wave：null = 正弦，否则用指定波表；harm 为二次 / 三次谐波染色量（0~1）。
   * amHz / amDepth：幅度调制；vibHz / vibDepth：频率颤音深度（按频比）。
   * brightness：0~1，低通亮度。
   */
  trigger(freqStart: number, freqEnd: number, glideMs: number, attackMs: number, decayMs: number, durMs: number,
    gain: number, pan: number, wave: Float32Array | null, harm: number, amHz: number, amDepth: number,
    vibHz: number, vibDepth: number, brightness: number): void {
    const fs: number = this.sampleRate;
    this.freq = Math.max(20, freqStart);
    this.freqEnd = Math.max(20, freqEnd);
    this.glideTerm = 1;
    this.glideMul = decayCoeff(Math.max(0.05, glideMs * 3), fs);
    this.atk = attackMs > 0.05 ? 0 : 1;
    this.atkCoef = attackMs > 0.05 ? (1 - Math.exp(-1 / (attackMs * fs / 4000))) : 1;
    this.dec = 1;
    this.decMul = decayCoeff(Math.max(0.5, decayMs * 6), fs);
    this.age = 0;
    this.dur = durMs * fs / 1000;
    this.amInc = amHz / fs;
    this.amPhase = 0;
    this.amDepth = amDepth;
    this.vibInc = vibHz / fs;
    this.vibPhase = SHARED_RNG.next();
    this.vibDepth = vibDepth;
    this.harm = harm;
    this.tone = wave === null ? WaveTables.sine : wave;
    this.phase = 0;
    const cutoff: number = 700 + brightness * brightness * 15000;
    this.lp.setCoeff(1 - Math.exp(-2 * Math.PI * Math.min(cutoff, fs * 0.45) / fs));
    this.alive = true;
    this.setPan(pan, gain);
  }

  step(): number {
    this.freq = this.freqEnd + (this.freq - this.freqEnd) * this.glideTerm;
    this.glideTerm *= this.glideMul;
    this.vibPhase += this.vibInc;
    if (this.vibPhase >= 1) {
      this.vibPhase -= 1;
    }
    const f: number = this.freq * (1 + this.vibDepth * fastSine(this.vibPhase));
    this.phase += f / this.sampleRate;
    if (this.phase >= 1) {
      this.phase -= 1;
    }
    this.atk += (1 - this.atk) * this.atkCoef;
    this.dec *= this.decMul;
    this.age += 1;
    this.amPhase += this.amInc;
    if (this.amPhase >= 1) {
      this.amPhase -= 1;
    }
    let v: number = WaveTables.read(this.tone, this.phase);
    if (this.harm > 0) {
      v += this.harm * 0.5 * fastSine(this.phase * 2 % 1) + this.harm * 0.25 * fastSine(this.phase * 3 % 1);
    }
    const am: number = 1 - this.amDepth * 0.5 * (1 + fastSine(this.amPhase));
    v = this.lp.process(v) * this.atk * this.dec * am;
    if (this.age >= this.dur || this.dec < 1e-4) {
      this.alive = false;
    }
    return v;
  }
}

/** 滑音颗粒：带通噪声沿频率弧线扫过，拱形包络。翻页、衣料摩擦、远处呼啸。 */
export class SwishGrain extends GrainVoice {
  private readonly svf: Svf;
  private age: number = 0;
  private dur: number = 1;
  private fStart: number = 1000;
  private fPeak: number = 3000;
  private fEnd: number = 1000;
  private peakAt: number = 0.35;
  private q: number = 1;
  private shape: number = 1;
  private tilt: number = 0;
  private coeffTick: number = 0;
  private rng: Rng;

  constructor(rng: Rng, sampleRate: number) {
    super();
    this.rng = rng;
    this.svf = new Svf(sampleRate);
  }

  /** tilt：-1 只取低通，+1 只取高通，0 为带通。 */
  trigger(fStart: number, fPeak: number, fEnd: number, q: number, durMs: number, gain: number, pan: number,
    shape: number, tilt: number, sampleRate: number): void {
    this.fStart = fStart;
    this.fPeak = fPeak;
    this.fEnd = fEnd;
    this.q = q;
    this.dur = Math.max(4, durMs * sampleRate / 1000);
    this.age = 0;
    this.shape = shape;
    this.tilt = tilt;
    this.peakAt = 0.3 + this.rng.next() * 0.2;
    this.coeffTick = 0;
    this.svf.reset();
    this.alive = true;
    this.setPan(pan, gain);
  }

  step(): number {
    const p: number = this.age / this.dur;
    if ((this.coeffTick++ & 15) === 0) {
      let f: number;
      if (p < this.peakAt) {
        f = this.fStart * Math.pow(this.fPeak / this.fStart, p / this.peakAt);
      } else {
        f = this.fPeak * Math.pow(this.fEnd / this.fPeak, (p - this.peakAt) / (1 - this.peakAt));
      }
      this.svf.set(f, this.q);
    }
    this.svf.process(this.rng.bipolar());
    // 半正弦拱形：sin²(πp) = (1 - cos(2πp)) / 2
    const arch: number = 0.5 - 0.5 * fastSine((p + 0.25) % 1);
    const env: number = Math.pow(arch, this.shape);
    let v: number;
    if (this.tilt >= 0) {
      v = this.svf.band * (1 - this.tilt) + this.svf.high * this.tilt;
    } else {
      v = this.svf.band * (1 + this.tilt) + this.svf.low * (-this.tilt);
    }
    this.age += 1;
    if (this.age >= this.dur) {
      this.alive = false;
    }
    return v * env;
  }
}

/** 钟鸣颗粒：3 个非谐分音各自衰减。风铃管、远处钟声、玻璃杯。 */
export class BellGrain extends GrainVoice {
  private p0: number = 0;
  private p1: number = 0;
  private p2: number = 0;
  private i0: number = 0;
  private i1: number = 0;
  private i2: number = 0;
  private d0: number = 0;
  private d1: number = 0;
  private d2: number = 0;
  private m0: number = 0;
  private m1: number = 0;
  private m2: number = 0;
  private g1: number = 0;
  private g2: number = 0;
  private life: number = 0;

  /** ratios / gains / t60Secs 各 3 项：分音频率比、幅度比、各自余响秒数。 */
  trigger(freqHz: number, ratios: Float32Array, gains: Float32Array, t60Secs: Float32Array, gain: number,
    pan: number, sampleRate: number): void {
    this.i0 = freqHz / sampleRate;
    this.i1 = this.i0 * ratios[1];
    this.i2 = this.i0 * ratios[2];
    this.p0 = 0;
    this.p1 = 0;
    this.p2 = 0;
    this.d0 = 1;
    this.d1 = 1;
    this.d2 = 1;
    this.m0 = decayCoeff(t60Secs[0] * 1000, sampleRate);
    this.m1 = decayCoeff(t60Secs[1] * 1000, sampleRate);
    this.m2 = decayCoeff(t60Secs[2] * 1000, sampleRate);
    this.g1 = gains[1] / gains[0];
    this.g2 = gains[2] / gains[0];
    this.life = t60Secs[0] * sampleRate * 1.3;
    this.alive = true;
    this.setPan(pan, gain);
  }

  step(): number {
    this.p0 += this.i0;
    this.p1 += this.i1;
    this.p2 += this.i2;
    if (this.p0 >= 1) {
      this.p0 -= 1;
    }
    if (this.p1 >= 1) {
      this.p1 -= 1;
    }
    if (this.p2 >= 1) {
      this.p2 -= 1;
    }
    this.d0 *= this.m0;
    this.d1 *= this.m1;
    this.d2 *= this.m2;
    this.life -= 1;
    const v: number = fastSine(this.p0) * this.d0 + fastSine(this.p1) * this.d1 * this.g1
      + fastSine(this.p2) * this.d2 * this.g2;
    if (this.life <= 0 || this.d0 < 1e-4) {
      this.alive = false;
    }
    return v;
  }
}

/** 固定容量的颗粒池：spawn 取一个空闲颗粒，全忙时顶替最旧的那个。 */
export class GrainPool<T extends GrainVoice> {
  private items: T[] = [];
  private ages: number[] = [];
  private clock: number = 0;

  constructor(size: number, factory: () => T) {
    for (let i = 0; i < size; i++) {
      this.items.push(factory());
      this.ages.push(0);
    }
  }

  spawn(): T | null {
    let best: number = -1;
    for (let i = 0; i < this.items.length; i++) {
      if (!this.items[i].alive) {
        best = i;
        break;
      }
    }
    if (best < 0) {
      // 全忙：顶替剩余寿命最短（触发最早）的颗粒
      best = 0;
      for (let i = 1; i < this.items.length; i++) {
        if (this.ages[i] < this.ages[best]) {
          best = i;
        }
      }
    }
    this.clock += 1;
    this.ages[best] = this.clock;
    return this.items[best];
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const items: T[] = this.items;
    for (let k = 0; k < items.length; k++) {
      const g: T = items[k];
      if (!g.alive) {
        continue;
      }
      const gl: number = g.gl;
      const gr: number = g.gr;
      for (let i = 0; i < n; i++) {
        const v: number = g.step();
        l[i] += v * gl;
        r[i] += v * gr;
        if (!g.alive) {
          break;
        }
      }
    }
  }

  activeCount(): number {
    let c: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].alive) {
        c += 1;
      }
    }
    return c;
  }

  clear(): void {
    for (let i = 0; i < this.items.length; i++) {
      this.items[i].alive = false;
    }
  }
}
