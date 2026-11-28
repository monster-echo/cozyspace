import { Rng } from '../dsp/Rng';
import { Svf } from '../dsp/Filters';
import { decayCoeff, clamp } from '../dsp/Env';
import { fastSine } from '../dsp/Tables';

/** 乐器声部基类：一次发音一个实例，播完把 alive 置回 false。 */
export class NoteVoice {
  alive: boolean = false;

  noteOff(): void {
  }

  step(): number {
    return 0;
  }
}

/** 把相位归一到 [0, 1)：相位调制（FM）里调制量可能让相位越界，直接查表会读出界。 */
function wrapPhase(phase: number): number {
  return phase - Math.floor(phase);
}

/**
 * FM 电钢（Rhodes 风格）：正弦载波被 1:1 的调制器调频，调制指数快速衰减，
 * 起音带一点金属感随后变圆润；另有一路 14:1 的短促「音叉」泛音做亮点。
 */
export class EpNote extends NoteVoice {
  private carPhase: number = 0;
  private modPhase: number = 0;
  private tinePhase: number = 0;
  private carInc: number = 0;
  private modInc: number = 0;
  private tineInc: number = 0;
  private idx: number = 0;
  private idxMul: number = 1;
  private amp: number = 0;
  private ampMul: number = 1;
  private atk: number = 0;
  private atkCoef: number = 0.01;
  private rel: number = 1;
  private relMul: number = 1;
  private tine: number = 0;
  private tineMul: number = 1;
  private level: number = 0;
  private age: number = 0;
  private readonly sampleRate: number;

  constructor(sampleRate: number) {
    super();
    this.sampleRate = sampleRate;
  }

  noteOn(midi: number, vel: number): void {
    const f: number = 440 * Math.pow(2, (midi - 69) / 12);
    this.carInc = f / this.sampleRate;
    this.modInc = this.carInc;
    this.tineInc = this.carInc * 14;
    this.carPhase = 0;
    this.modPhase = 0;
    this.tinePhase = 0;
    // 低音可以更亮、更长；高音收着点
    const hi: number = clamp((midi - 52) / 28, 0, 1);
    this.idx = (1.6 + 2.6 * vel) * (1.3 - 0.5 * hi);
    this.idxMul = decayCoeff(520 + 400 * (1 - hi), this.sampleRate);
    this.amp = 1;
    this.ampMul = decayCoeff(7000 + 5000 * (1 - hi), this.sampleRate);
    this.tine = 1;
    this.tineMul = decayCoeff(60, this.sampleRate);
    this.atk = 0;
    this.atkCoef = 1 - Math.exp(-1 / (0.003 * this.sampleRate));
    this.rel = 1;
    this.relMul = 1;
    this.level = 0.2 * (0.5 + 0.6 * vel);
    this.age = 0;
    this.alive = true;
  }

  noteOff(): void {
    if (this.alive) {
      this.relMul = decayCoeff(180, this.sampleRate);
    }
  }

  step(): number {
    this.idx *= this.idxMul;
    this.amp *= this.ampMul;
    this.tine *= this.tineMul;
    this.atk += (1 - this.atk) * this.atkCoef;
    this.rel *= this.relMul;
    const mod: number = fastSine(this.modPhase) * this.idx;
    const body: number = fastSine(wrapPhase(this.carPhase + mod));
    const tine: number = fastSine(this.tinePhase) * this.tine * 0.5;
    this.carPhase = wrapPhase(this.carPhase + this.carInc);
    this.modPhase = wrapPhase(this.modPhase + this.modInc);
    this.tinePhase = wrapPhase(this.tinePhase + this.tineInc);
    this.age += 1;
    if (this.age > this.sampleRate * 9 || this.rel < 1e-4 || this.amp < 2e-4) {
      this.alive = false;
    }
    return (body + tine) * this.atk * this.amp * this.rel * this.level;
  }
}

/** 低音贝斯：正弦基音加一点二次谐波，过一阶低通，带拨弦式的起音与衰减。 */
export class BassNote extends NoteVoice {
  private p0: number = 0;
  private p1: number = 0;
  private i0: number = 0;
  private i1: number = 0;
  private amp: number = 0;
  private ampMul: number = 1;
  private atk: number = 0;
  private atkCoef: number = 0.01;
  private rel: number = 1;
  private relMul: number = 1;
  private level: number = 0;
  private readonly lp: Svf;
  private readonly sampleRate: number;

  constructor(sampleRate: number) {
    super();
    this.sampleRate = sampleRate;
    this.lp = new Svf(sampleRate);
    this.lp.set(420, 0.7);
  }

  noteOn(midi: number, vel: number, decayMs: number): void {
    const f: number = 440 * Math.pow(2, (midi - 69) / 12);
    this.i0 = f / this.sampleRate;
    this.i1 = this.i0 * 2;
    this.p0 = 0;
    this.p1 = 0;
    this.amp = 1;
    this.ampMul = decayCoeff(decayMs, this.sampleRate);
    this.atk = 0;
    this.atkCoef = 1 - Math.exp(-1 / (0.006 * this.sampleRate));
    this.rel = 1;
    this.relMul = 1;
    this.level = 0.34 * (0.5 + 0.6 * vel);
    this.alive = true;
  }

  noteOff(): void {
    if (this.alive) {
      this.relMul = decayCoeff(120, this.sampleRate);
    }
  }

  step(): number {
    this.amp *= this.ampMul;
    this.atk += (1 - this.atk) * this.atkCoef;
    this.rel *= this.relMul;
    this.p0 = wrapPhase(this.p0 + this.i0);
    this.p1 = wrapPhase(this.p1 + this.i1);
    const v: number = this.lp.lp(fastSine(this.p0) + 0.28 * fastSine(this.p1));
    if (this.amp < 2e-4 || this.rel < 1e-4) {
      this.alive = false;
    }
    return v * this.atk * this.amp * this.rel * this.level;
  }
}

/** 钟琴 / 音乐盒：3:1 的 FM，调制指数中等且衰减较慢，尾音长，靠自然衰减结束。 */
export class BellNote extends NoteVoice {
  private carPhase: number = 0;
  private modPhase: number = 0;
  private carInc: number = 0;
  private modInc: number = 0;
  private idx: number = 0;
  private idxMul: number = 1;
  private amp: number = 0;
  private ampMul: number = 1;
  private atk: number = 0;
  private atkCoef: number = 0.01;
  private level: number = 0;
  private readonly sampleRate: number;

  constructor(sampleRate: number) {
    super();
    this.sampleRate = sampleRate;
  }

  noteOn(midi: number, vel: number): void {
    const f: number = 440 * Math.pow(2, (midi - 69) / 12);
    this.carInc = f / this.sampleRate;
    this.modInc = this.carInc * 3.0;
    this.carPhase = 0;
    this.modPhase = 0;
    this.idx = 1.4 + 1.2 * vel;
    this.idxMul = decayCoeff(260, this.sampleRate);
    this.amp = 1;
    this.ampMul = decayCoeff(2200, this.sampleRate);
    this.atk = 0;
    this.atkCoef = 1 - Math.exp(-1 / (0.004 * this.sampleRate));
    this.level = 0.11 * (0.5 + 0.6 * vel);
    this.alive = true;
  }

  step(): number {
    this.idx *= this.idxMul;
    this.amp *= this.ampMul;
    this.atk += (1 - this.atk) * this.atkCoef;
    const v: number = fastSine(wrapPhase(this.carPhase + fastSine(this.modPhase) * this.idx));
    this.carPhase = wrapPhase(this.carPhase + this.carInc);
    this.modPhase = wrapPhase(this.modPhase + this.modInc);
    if (this.amp < 2e-4) {
      this.alive = false;
    }
    return v * this.atk * this.amp * this.level;
  }
}

/**
 * Karplus-Strong 拨弦：一段长度为一个基波周期的延迟线，先灌入噪声作为激发，
 * 之后每圈取相邻两点的平均并略微衰减，像拨了一下尼龙弦。
 */
export class PluckNote extends NoteVoice {
  private buf: Float32Array = new Float32Array(16);
  private len: number = 16;
  private w: number = 0;
  private amp: number = 0;
  private ampMul: number = 1;
  private level: number = 0;
  private excite: number = 0;
  private readonly rng: Rng;
  private readonly lp: Svf;
  private readonly sampleRate: number;

  constructor(sampleRate: number, rng: Rng) {
    super();
    this.rng = rng;
    this.sampleRate = sampleRate;
    this.lp = new Svf(sampleRate);
    this.lp.set(2600, 0.7);
  }

  noteOn(midi: number, vel: number): void {
    const f: number = 440 * Math.pow(2, (midi - 69) / 12);
    const period: number = Math.max(8, Math.round(this.sampleRate / f));
    // 多留两拍余量，取平均时要用到下一格
    this.len = period + 2;
    if (this.buf.length < this.len) {
      this.buf = new Float32Array(this.len);
    } else {
      for (let i = 0; i < this.len; i++) {
        this.buf[i] = 0;
      }
    }
    this.w = 0;
    this.excite = period;
    this.amp = 1;
    this.ampMul = decayCoeff(2400, this.sampleRate);
    this.level = 0.5 * (0.5 + 0.6 * vel);
    this.alive = true;
  }

  step(): number {
    this.amp *= this.ampMul;
    const next: number = this.w + 1 >= this.len ? 0 : this.w + 1;
    let out: number = 0;
    if (this.excite > 0) {
      // 激发：先给一点噪声，再加一个轻微的拨弦「触弦」
      out = this.rng.bipolar() * 0.8;
      this.excite -= 1;
    } else {
      out = (this.buf[this.w] + this.buf[next]) * 0.5 * 0.9955;
    }
    this.buf[this.w] = out;
    this.w = next;
    if (this.amp < 2e-4) {
      this.alive = false;
    }
    return this.lp.lp(out) * this.amp * this.level;
  }
}

/** 乐器声部池：固定容量，满员时顶替触发最早的那个。 */
export class VoicePool<T extends NoteVoice> {
  private readonly items: T[] = [];
  private readonly stamps: number[] = [];
  private clock: number = 0;
  private readonly size: number;

  constructor(size: number, factory: () => T) {
    this.size = size;
    for (let i = 0; i < size; i++) {
      this.items.push(factory());
      this.stamps.push(0);
    }
  }

  spawn(): T {
    let best: number = -1;
    for (let i = 0; i < this.size; i++) {
      if (!this.items[i].alive) {
        best = i;
        break;
      }
    }
    if (best < 0) {
      best = 0;
      for (let i = 1; i < this.size; i++) {
        if (this.stamps[i] < this.stamps[best]) {
          best = i;
        }
      }
    }
    this.clock += 1;
    this.stamps[best] = this.clock;
    return this.items[best];
  }

  /** 结束全部仍在延音的音符（换和弦 / 停止时）。 */
  allOff(): void {
    for (let i = 0; i < this.size; i++) {
      this.items[i].noteOff();
    }
  }

  /** 把所有存活声部推进一个采样并求和。 */
  sum(): number {
    let v: number = 0;
    for (let i = 0; i < this.size; i++) {
      const it: T = this.items[i];
      if (it.alive) {
        v += it.step();
      }
    }
    return v;
  }

  clear(): void {
    for (let i = 0; i < this.size; i++) {
      this.items[i].alive = false;
    }
  }
}
