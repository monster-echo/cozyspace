/**
 * 确定性伪随机数（Marsaglia xorshift128）。
 * 同一 seed 的声音每次渲染完全一致：离线校准得到的响度参数在真机上同样成立。
 */
export class Rng {
  private s0: number;
  private s1: number;
  private s2: number;
  private s3: number;

  constructor(seed: number) {
    // 先用 SplitMix32 把 seed 扩散进 4 个状态字，避免相近 seed 的前几拍相关
    let h: number = seed >>> 0;
    const words: number[] = [];
    for (let i = 0; i < 4; i++) {
      h = (h + 0x9E3779B9) >>> 0;
      let z: number = h;
      z = Math.imul(z ^ (z >>> 16), 0x21F0AAAD) >>> 0;
      z = Math.imul(z ^ (z >>> 15), 0x735A2D97) >>> 0;
      z = (z ^ (z >>> 8)) >>> 0;
      words.push(z);
    }
    this.s0 = words[0] | 1;
    this.s1 = words[1] | 1;
    this.s2 = words[2] | 1;
    this.s3 = words[3] | 1;
  }

  /** 32 位无符号整数。 */
  nextU32(): number {
    const x: number = this.s0;
    const t: number = (x ^ ((x << 11) >>> 0)) >>> 0;
    this.s0 = this.s1;
    this.s1 = this.s2;
    this.s2 = this.s3;
    const w: number = this.s3;
    const r: number = ((w ^ (w >>> 19)) ^ (t ^ (t >>> 8))) >>> 0;
    this.s3 = r;
    return r;
  }

  /** [0, 1) 均匀分布，24 位精度。 */
  next(): number {
    return (this.nextU32() >>> 8) * 5.960464477539063e-8;
  }

  /** [-1, 1) 均匀分布。 */
  bipolar(): number {
    return this.next() * 2 - 1;
  }

  range(min: number, max: number): number {
    return min + (max - min) * this.next();
  }

  chance(p: number): boolean {
    return this.next() < p;
  }

  /** 近似正态分布，均值 0、标准差约 0.5（三均匀相加）。 */
  gauss(): number {
    return (this.next() + this.next() + this.next()) * 0.6666667 - 1;
  }

  /** 指数分布的生存比例：多数事件很轻，少数较响。p 越小越偏向轻。 */
  expLevel(): number {
    const u: number = this.next();
    return 0.25 + 0.75 * u * u * u;
  }

  pick(values: number[]): number {
    const idx: number = Math.min(values.length - 1, Math.floor(this.next() * values.length));
    return values[idx];
  }
}
