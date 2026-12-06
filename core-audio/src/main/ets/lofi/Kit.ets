import { Rng } from '../dsp/Rng';
import { Svf, OnePole, DelayLine } from '../dsp/Filters';
import { decayCoeff } from '../dsp/Env';
import { PinkFilter } from '../dsp/Noise';
import { fastSine, Oscillator, WaveTables } from '../dsp/Tables';

/** 一段鼓组的全部发声状态：底鼓 1 个、军鼓 1 个、镲 2 个同时在场。 */
export class DrumKit {
  outL: number = 0;
  outR: number = 0;
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly brush: boolean;
  private kickAmp: number = 0;
  private kickMul: number = 1;
  private kickPitch: number = 0;
  private kickPitchMul: number = 1;
  private kickPhase: number = 0;
  private kickLevel: number = 0;
  private clickEnv: number = 0;
  private snAmp: number = 0;
  private snMul: number = 1;
  private snLevel: number = 0;
  private snTonePhase: number = 0;
  private readonly snNoise: Svf;
  private readonly snTone: Svf;
  private readonly hatAmp: number[] = [0, 0];
  private readonly hatMul: number[] = [1, 1];
  private readonly hatLevel: number[] = [0, 0];
  private readonly hatFilter: Svf;
  private readonly drumLp: Svf;
  private readonly clickMul: number;

  constructor(sampleRate: number, rng: Rng, brush: boolean) {
    this.sampleRate = sampleRate;
    this.rng = rng;
    this.brush = brush;
    this.snNoise = new Svf(sampleRate);
    this.snTone = new Svf(sampleRate);
    this.hatFilter = new Svf(sampleRate);
    this.drumLp = new Svf(sampleRate);
    this.snNoise.set(brush ? 3400 : 1500, brush ? 0.9 : 0.8);
    this.snTone.set(190, 2.5);
    this.hatFilter.set(7200, 0.7);
    this.drumLp.set(8500, 0.7);
    this.clickMul = decayCoeff(9, sampleRate);
  }

  /** 底鼓：音高从 140 Hz 掉到 48 Hz，配一点点击打瞬态。 */
  kick(vel: number): void {
    const fs: number = this.sampleRate;
    this.kickAmp = 1;
    this.kickMul = Math.exp(-1 / (0.2 * fs * (0.8 + 0.4 * vel)));
    this.kickPitch = 1;
    this.kickPitchMul = Math.exp(-1 / (0.034 * fs));
    this.kickPhase = 0;
    this.kickLevel = 0.7 * vel;
    this.clickEnv = 0.2 * vel;
  }

  snare(vel: number): void {
    const fs: number = this.sampleRate;
    this.snAmp = 1;
    this.snMul = Math.exp(-1 / ((this.brush ? 0.17 : 0.12) * fs));
    this.snLevel = (this.brush ? 0.5 : 0.62) * vel;
    this.snTonePhase = 0;
  }

  /** closed = 闭镲；open = 开镲，尾音更长。 */
  hat(vel: number, open: boolean): void {
    const fs: number = this.sampleRate;
    const slot: number = this.hatAmp[0] <= this.hatAmp[1] ? 0 : 1;
    this.hatAmp[slot] = 1;
    this.hatMul[slot] = Math.exp(-1 / ((open ? 0.16 : 0.032) * fs));
    this.hatLevel[slot] = (open ? 0.09 : 0.11) * vel;
  }

  step(): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    let v: number = 0;
    // 底鼓
    if (this.kickAmp > 1e-4) {
      const f: number = 48 + 96 * this.kickPitch;
      this.kickPitch *= this.kickPitchMul;
      this.kickPhase += f / fs;
      if (this.kickPhase >= 1) {
        this.kickPhase -= 1;
      }
      this.kickAmp *= this.kickMul;
      let click: number = 0;
      if (this.clickEnv > 1e-4) {
        click = rng.bipolar() * this.clickEnv;
        this.clickEnv *= this.clickMul;
      }
      v += fastSine(this.kickPhase) * this.kickAmp * this.kickLevel + click;
    }
    // 军鼓 / 刷鼓
    let sn: number = 0;
    if (this.snAmp > 1e-4) {
      this.snAmp *= this.snMul;
      this.snTonePhase += 190 / fs;
      if (this.snTonePhase >= 1) {
        this.snTonePhase -= 1;
      }
      sn = this.snNoise.hp(rng.bipolar()) * 0.8 * this.snAmp * this.snLevel;
      if (!this.brush) {
        sn += this.snTone.bp(fastSine(this.snTonePhase)) * 0.5 * this.snAmp * this.snLevel;
      }
    }
    // 镲
    let hat: number = 0;
    const n: number = this.hatFilter.hp(rng.bipolar());
    for (let k = 0; k < 2; k++) {
      if (this.hatAmp[k] > 1e-4) {
        hat += n * this.hatAmp[k] * this.hatLevel[k];
        this.hatAmp[k] *= this.hatMul[k];
      }
    }
    const drums: number = this.drumLp.lp(v + sn);
    this.outL = drums + hat * 0.85;
    this.outR = drums + hat * 1.15;
  }
}

/** 黑胶底噪：稀疏的噼啪爆点 + 一层持续的高频底嘶。 */
export class Vinyl {
  outL: number = 0;
  outR: number = 0;
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly clickLp: OnePole = new OnePole();
  private readonly hissL: Svf;
  private readonly hissR: Svf;
  private readonly pinkL: PinkFilter = new PinkFilter();
  private readonly pinkR: PinkFilter = new PinkFilter();
  private clickEnv: number = 0;
  private clickMul: number = 1;
  private crackle: number = 0.5;
  private readonly clickRate: number;

  constructor(sampleRate: number, rng: Rng) {
    this.sampleRate = sampleRate;
    this.rng = rng;
    this.hissL = new Svf(sampleRate);
    this.hissR = new Svf(sampleRate);
    this.hissL.set(5200, 0.6);
    this.hissR.set(5200, 0.6);
    this.clickLp.setCoeff(1 - Math.exp(-2 * Math.PI * 5200 / sampleRate));
    this.clickRate = 1 / sampleRate;
  }

  /** 0~1：越大爆点越密、底嘶越响。 */
  setCrackle(amount: number): void {
    this.crackle = amount;
  }

  step(): void {
    const rng: Rng = this.rng;
    const density: number = (3 + 34 * this.crackle) * this.clickRate;
    if (rng.next() < density) {
      this.clickEnv = (0.03 + 0.5 * this.crackle) * rng.expLevel();
      this.clickMul = decayCoeff(rng.range(0.4, 3.0), this.sampleRate);
    }
    let click: number = 0;
    if (this.clickEnv > 1e-5) {
      click = this.clickLp.process(rng.bipolar() * this.clickEnv);
      this.clickEnv *= this.clickMul;
    }
    const hiss: number = 0.004 * (0.4 + this.crackle);
    this.outL = click + this.hissL.bp(this.pinkL.process(rng.bipolar())) * hiss;
    this.outR = click + this.hissR.bp(this.pinkR.process(rng.bipolar())) * hiss;
  }
}

/** 磁带抖动：读位置被 0.33 Hz 的「晃」和 5.6 Hz 的「颤」调制的一条短延迟线。 */
export class TapeWobble {
  private readonly delay: DelayLine = new DelayLine(512);
  private phWow: number = 0;
  private phFlutter: number = 0.3;
  private readonly iWow: number;
  private readonly iFlutter: number;

  constructor(sampleRate: number) {
    this.iWow = 0.33 / sampleRate;
    this.iFlutter = 5.6 / sampleRate;
  }

  process(x: number): number {
    this.delay.write(x);
    this.phWow += this.iWow;
    if (this.phWow >= 1) {
      this.phWow -= 1;
    }
    this.phFlutter += this.iFlutter;
    if (this.phFlutter >= 1) {
      this.phFlutter -= 1;
    }
    const depth: number = 34 * fastSine(this.phWow) + 6 * fastSine(this.phFlutter);
    return this.delay.read(96 + depth);
  }

  clear(): void {
    this.delay.clear();
  }
}

/** 铺底和弦：每个音两支微失谐的带限锯齿，逐音交替偏左右，整体过一个低通，缓慢地起与落。 */
class PadVoice {
  alive: boolean = false;
  readonly o1: Oscillator;
  readonly o2: Oscillator;
  env: number = 0;
  target: number = 0;
  pan: number = 0;
  private readonly sampleRate: number;

  constructor(sampleRate: number, pan: number) {
    this.sampleRate = sampleRate;
    this.pan = pan;
    this.o1 = new Oscillator(WaveTables.sawSoft);
    this.o2 = new Oscillator(WaveTables.sawSoft);
  }

  start(midi: number, vel: number): void {
    const f: number = 440 * Math.pow(2, (midi - 69) / 12);
    this.o1.setFrequency(f * 0.996, this.sampleRate);
    this.o2.setFrequency(f * 1.004, this.sampleRate);
    this.o1.reset();
    this.o2.reset();
    this.alive = true;
    this.target = vel;
  }

  stop(): void {
    this.target = 0;
  }

  step(attCoef: number, relCoef: number): number {
    const coef: number = this.target > this.env ? attCoef : relCoef;
    this.env += (this.target - this.env) * coef;
    if (this.target === 0 && this.env < 1e-4) {
      this.alive = false;
      this.env = 0;
    }
    return (this.o1.next() + this.o2.next()) * this.env * 0.25;
  }
}

export class PadChord {
  private readonly voices: PadVoice[] = [];
  private readonly lpL: Svf;
  private readonly lpR: Svf;
  private readonly attCoef: number;
  private readonly relCoef: number;
  private readonly sampleRate: number;
  private level: number = 0;
  outL: number = 0;
  outR: number = 0;

  constructor(sampleRate: number) {
    this.sampleRate = sampleRate;
    for (let i = 0; i < 4; i++) {
      this.voices.push(new PadVoice(sampleRate, i % 2 === 0 ? -0.35 : 0.35));
    }
    this.lpL = new Svf(sampleRate);
    this.lpR = new Svf(sampleRate);
    this.lpL.set(820, 0.6);
    this.lpR.set(820, 0.6);
    this.attCoef = 1 - Math.exp(-1 / (0.55 * sampleRate));
    this.relCoef = 1 - Math.exp(-1 / (0.7 * sampleRate));
  }

  setLevel(level: number): void {
    this.level = level;
  }

  /** 换和弦：旧音释放、新音起音，交叉淡化。 */
  trigger(midis: number[], vel: number): void {
    for (let i = 0; i < this.voices.length; i++) {
      if (i < midis.length) {
        // 同一个音就不重新起振，避免每个小节都「呼吸」一下
        const f: number = 440 * Math.pow(2, (midis[i] - 69) / 12) * 0.996 / this.sampleRate;
        const same: boolean = this.voices[i].alive && this.voices[i].target > 0
          && Math.abs(this.voices[i].o1.increment() - f) < 1e-7;
        if (!same) {
          this.voices[i].start(midis[i], vel);
        }
      } else {
        this.voices[i].stop();
      }
    }
  }

  allOff(): void {
    for (let i = 0; i < this.voices.length; i++) {
      this.voices[i].stop();
    }
  }

  step(): void {
    let l: number = 0;
    let r: number = 0;
    for (let i = 0; i < this.voices.length; i++) {
      const v: PadVoice = this.voices[i];
      if (!v.alive) {
        continue;
      }
      const s: number = v.step(this.attCoef, this.relCoef);
      l += s * (1 - v.pan) * 0.7071;
      r += s * (1 + v.pan) * 0.7071;
    }
    this.outL = this.lpL.lp(l) * this.level;
    this.outR = this.lpR.lp(r) * this.level;
  }
}
