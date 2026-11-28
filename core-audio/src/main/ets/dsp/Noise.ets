import { Rng } from './Rng';

/** Paul Kellet 的 7 阶粉红噪声近似：1/f，听感上最接近雨声、远处车流这类「自然噪声」。 */
export class PinkFilter {
  private b0: number = 0;
  private b1: number = 0;
  private b2: number = 0;
  private b3: number = 0;
  private b4: number = 0;
  private b5: number = 0;
  private b6: number = 0;

  process(white: number): number {
    this.b0 = 0.99886 * this.b0 + white * 0.0555179;
    this.b1 = 0.99332 * this.b1 + white * 0.0750759;
    this.b2 = 0.96900 * this.b2 + white * 0.1538520;
    this.b3 = 0.86650 * this.b3 + white * 0.3104856;
    this.b4 = 0.55000 * this.b4 + white * 0.5329522;
    this.b5 = -0.7616 * this.b5 - white * 0.0168980;
    const out: number = (this.b0 + this.b1 + this.b2 + this.b3 + this.b4 + this.b5 + this.b6 + white * 0.5362) * 0.11;
    this.b6 = white * 0.115926;
    return out;
  }

  reset(): void {
    this.b0 = 0;
    this.b1 = 0;
    this.b2 = 0;
    this.b3 = 0;
    this.b4 = 0;
    this.b5 = 0;
    this.b6 = 0;
  }
}

/** 布朗噪声（红噪声）：白噪声积分，1/f²，炉火底噪、远雷、海浪的低频轰鸣。 */
export class BrownFilter {
  private last: number = 0;

  process(white: number): number {
    this.last = (this.last + 0.02 * white) / 1.02;
    return this.last * 3.5;
  }

  reset(): void {
    this.last = 0;
  }
}
