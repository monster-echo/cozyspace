import { DelayLine, OnePole } from './Filters';

/** 单声道 Schroeder 混响：4 路并联梳状 + 2 级全通。 */
class ReverbMono {
  private combs: DelayLine[] = [];
  private dampers: OnePole[] = [];
  private combLen: number[] = [];
  private allpass: DelayLine[] = [];
  private apLen: number[] = [];
  feedback: number = 0.82;

  /** spread 用于给左右声道错开梳状长度，得到不相关的立体声尾巴。 */
  constructor(baseComb: number[], baseAllpass: number[], spread: number) {
    for (let i = 0; i < baseComb.length; i++) {
      const len: number = Math.round((baseComb[i] + spread * (13 + i * 7)) );
      this.combLen.push(len);
      this.combs.push(new DelayLine(len + 4));
      this.dampers.push(new OnePole());
    }
    for (let i = 0; i < baseAllpass.length; i++) {
      const len: number = Math.round(baseAllpass[i] + spread * (5 + i * 3));
      this.apLen.push(len);
      this.allpass.push(new DelayLine(len + 4));
    }
    this.setDamping(0.5);
  }

  setDecay(seconds: number): void {
    // 反馈系数与衰减时间的关系：fb^t = 1e-3
    const meanLen: number = this.combLen[0];
    const t: number = Math.max(0.1, seconds) * 48000 / meanLen;
    this.feedback = Math.pow(0.001, 1 / t);
  }

  /** damp 0~1：越大高频吸收越多。 */
  setDamping(damp: number): void {
    const damp1: number = 0.05 + damp * 0.55;
    for (let i = 0; i < this.dampers.length; i++) {
      this.dampers[i].setCoeff(1 - damp1);
    }
  }

  process(x: number): number {
    let sum: number = 0;
    for (let i = 0; i < this.combs.length; i++) {
      const d: DelayLine = this.combs[i];
      const out: number = d.read(this.combLen[i]);
      const filtered: number = this.dampers[i].process(out);
      d.write(x + filtered * this.feedback);
      sum += out;
    }
    for (let i = 0; i < this.allpass.length; i++) {
      const d: DelayLine = this.allpass[i];
      const bufout: number = d.read(this.apLen[i]);
      d.write(sum + bufout * 0.5);
      sum = bufout - sum;
    }
    return sum;
  }

  clear(): void {
    for (let i = 0; i < this.combs.length; i++) {
      this.combs[i].clear();
      this.dampers[i].reset();
    }
    for (let i = 0; i < this.allpass.length; i++) {
      this.allpass[i].clear();
    }
  }
}

/** 48 kHz 下的 Freeverb 梳状 / 全通长度（右声道由 spread 错开）。 */
const COMB: number[] = [1214, 1293, 1390, 1476];
const ALLPASS: number[] = [605, 480];

/**
 * 立体声混响：单声道输入，左右两套不相关的尾巴。
 * 给风铃、钟声、完成提示音和 Lofi 的人声 / 军鼓加空间感。
 */
export class Reverb {
  outL: number = 0;
  outR: number = 0;
  /** 干湿比之外的补偿增益：按梳状滤波器的直流增益归一，decay 改变时不用重调。 */
  private gain: number = 0.2;
  private readonly left: ReverbMono = new ReverbMono(COMB, ALLPASS, 0);
  private readonly right: ReverbMono = new ReverbMono(COMB, ALLPASS, 1);
  private readonly preDelay: DelayLine = new DelayLine(256);

  constructor() {
    this.setDecay(1.8);
  }

  /** seconds：尾音衰减到 -60 dB 的大致时间。 */
  setDecay(seconds: number): void {
    this.left.setDecay(seconds);
    this.right.setDecay(seconds);
    const fb: number = this.left.feedback;
    this.gain = (1 - fb) / COMB.length * 3.2;
  }

  setDamping(damp: number): void {
    this.left.setDamping(damp);
    this.right.setDamping(damp);
  }

  /** 送入一个单声道样本，结果放在 outL / outR。 */
  process(x: number): void {
    this.preDelay.write(x);
    const pre: number = this.preDelay.read(97);
    this.outL = this.left.process(pre) * this.gain;
    this.outR = this.right.process(pre) * this.gain;
  }

  clear(): void {
    this.left.clear();
    this.right.clear();
    this.preDelay.clear();
  }
}
