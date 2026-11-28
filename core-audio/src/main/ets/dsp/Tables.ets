/** 正弦查表：热循环里用一次乘加替代 Math.sin，2048 段线性插值在 48 kHz 下失真低于 -70 dB。 */
const TABLE_SIZE: number = 2048;

const SINE: Float32Array = buildSine();

function buildSine(): Float32Array {
  const table: Float32Array = new Float32Array(TABLE_SIZE + 1);
  for (let i = 0; i <= TABLE_SIZE; i++) {
    table[i] = Math.sin(2 * Math.PI * i / TABLE_SIZE);
  }
  return table;
}

/**
 * 快速正弦：phase 为每周期 1 的相位，调用方保证 phase 已归一到 [0, 1)。
 * 返回后 phase 仍是 [0, 1)。
 */
export function fastSine(phase: number): number {
  const idx: number = phase * TABLE_SIZE;
  const i0: number = idx | 0;
  const frac: number = idx - i0;
  return SINE[i0] + (SINE[i0 + 1] - SINE[i0]) * frac;
}

/** 把相位增量累加后归一到 [0, 1)；inc 必须小于 1。 */
export function wrapPhase(phase: number): number {
  return phase >= 1 ? phase - 1 : phase;
}

/** MIDI 音高 → 频率。 */
export function midiToFreq(note: number): number {
  return 440 * Math.pow(2, (note - 69) / 12);
}

/** 常用波表（单周期，TABLE_SIZE 段），给 Lofi 合成里的振荡器做带限 lookup。 */
export class WaveTables {
  static readonly SIZE: number = TABLE_SIZE;

  /** 纯正弦 */
  static readonly sine: Float32Array = SINE;

  /** 柔和锯齿：24 次谐波 1/n 衰减，暖而不刺 */
  static readonly sawSoft: Float32Array = WaveTables.buildHarmonics(24);

  /** 更暗的锯齿：12 次谐波 */
  static readonly sawDark: Float32Array = WaveTables.buildHarmonics(12);

  /** 三角波：奇次谐波 1/n²  */
  static readonly triangle: Float32Array = WaveTables.buildTriangle();

  /** 类人声 / 簧片的脉冲波（占空 35% 的带限脉冲） */
  static readonly pulse: Float32Array = WaveTables.buildPulse(0.35, 20);

  /** 读表：phase ∈ [0,1)。 */
  static read(table: Float32Array, phase: number): number {
    const idx: number = phase * TABLE_SIZE;
    const i0: number = idx | 0;
    const frac: number = idx - i0;
    return table[i0] + (table[i0 + 1] - table[i0]) * frac;
  }

  private static buildHarmonics(count: number): Float32Array {
    const table: Float32Array = new Float32Array(TABLE_SIZE + 1);
    let peak: number = 0;
    for (let i = 0; i <= TABLE_SIZE; i++) {
      const t: number = i / TABLE_SIZE;
      let v: number = 0;
      for (let n = 1; n <= count; n++) {
        v += Math.sin(2 * Math.PI * n * t) / n;
      }
      table[i] = v;
      peak = Math.max(peak, Math.abs(v));
    }
    for (let i = 0; i <= TABLE_SIZE; i++) {
      table[i] = table[i] / peak;
    }
    return table;
  }

  private static buildTriangle(): Float32Array {
    const table: Float32Array = new Float32Array(TABLE_SIZE + 1);
    for (let i = 0; i <= TABLE_SIZE; i++) {
      const t: number = i / TABLE_SIZE;
      table[i] = 4 * Math.abs(t + 0.25 - Math.floor(t + 0.75)) - 1;
    }
    return table;
  }

  private static buildPulse(duty: number, count: number): Float32Array {
    const table: Float32Array = new Float32Array(TABLE_SIZE + 1);
    let peak: number = 0;
    for (let i = 0; i <= TABLE_SIZE; i++) {
      const t: number = i / TABLE_SIZE;
      let v: number = 0;
      for (let n = 1; n <= count; n++) {
        v += Math.sin(Math.PI * n * duty) * Math.cos(2 * Math.PI * n * (t - duty * 0.5)) / n;
      }
      table[i] = v;
      peak = Math.max(peak, Math.abs(v));
    }
    for (let i = 0; i <= TABLE_SIZE; i++) {
      table[i] = table[i] / peak;
    }
    return table;
  }
}

/** 波表振荡器：相位累加 + 线性插值读表。 */
export class Oscillator {
  private table: Float32Array;
  private phase: number = 0;
  private inc: number = 0;

  constructor(table: Float32Array) {
    this.table = table;
  }

  /** frequencyHz 为音频速率，sampleRate 由外部传入一次即可。 */
  setFrequency(frequencyHz: number, sampleRate: number): void {
    this.inc = frequencyHz / sampleRate;
  }

  /** 直接设置「每周期占比」的相位增量。 */
  setIncrement(inc: number): void {
    this.inc = inc;
  }

  reset(): void {
    this.phase = 0;
  }

  /** 当前每采样的相位增量，用来判断两支振荡器是不是同一个音高。 */
  increment(): number {
    return this.inc;
  }

  next(): number {
    const v: number = WaveTables.read(this.table, this.phase);
    this.phase += this.inc;
    if (this.phase >= 1) {
      this.phase -= 1;
    }
    return v;
  }
}

/** 正弦振荡器（走 fastSine），适合 FM 里的调制 / 载波算子。 */
export class SineOsc {
  private phase: number = 0;
  private inc: number = 0;

  setFrequency(frequencyHz: number, sampleRate: number): void {
    this.inc = frequencyHz / sampleRate;
  }

  setIncrement(inc: number): void {
    this.inc = inc;
  }

  reset(): void {
    this.phase = 0;
  }

  next(): number {
    const v: number = fastSine(this.phase);
    this.phase += this.inc;
    if (this.phase >= 1) {
      this.phase -= 1;
    }
    return v;
  }
}
