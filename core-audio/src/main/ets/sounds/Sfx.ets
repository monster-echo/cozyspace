import { Rng } from '../dsp/Rng';
import { GrainPool, BellGrain, ToneGrain } from '../dsp/Grains';
import { Reverb } from '../dsp/Reverb';
import { StereoVoice } from './StereoVoice';

/**
 * 一次性提示音：按时间表依次敲响几口「小钟」，带混响。
 * 专注完成的风铃、待办勾选的轻响、休息结束的提示都是它换参数。
 */
export class ChimeSfx extends StereoVoice {
  private static readonly MAX_BLOCK: number = 4096;
  private readonly sampleRate: number;
  private readonly bells: GrainPool<BellGrain>;
  private readonly tones: GrainPool<ToneGrain>;
  private readonly reverb: Reverb = new Reverb();
  private readonly tmpL: Float32Array = new Float32Array(ChimeSfx.MAX_BLOCK);
  private readonly tmpR: Float32Array = new Float32Array(ChimeSfx.MAX_BLOCK);
  private readonly fireAt: number[] = [];
  private readonly notes: number[] = [];
  private readonly pans: number[] = [];
  private readonly velocities: number[] = [];
  private age: number = 0;
  private readonly ratios: Float32Array = new Float32Array(3);
  private readonly partGains: Float32Array = new Float32Array(3);
  private readonly partT60: Float32Array = new Float32Array(3);
  private tail: number = 0;
  private done: boolean = false;
  private level: number = 0.5;

  /**
   * notes：依次响的音高（MIDI）；gapsMs：每个音相对上一个的间隔；
   * t60Sec：余响；level：整体音量；brightness：第二 / 第三分音相对基音的比例。
   */
  constructor(sampleRate: number, notes: number[], gapsMs: number[], t60Sec: number, level: number,
    brightness: number) {
    super();
    this.sampleRate = sampleRate;
    const rng: Rng = new Rng(99);
    this.bells = new GrainPool<BellGrain>(8, (): BellGrain => new BellGrain());
    this.tones = new GrainPool<ToneGrain>(2, (): ToneGrain => new ToneGrain(sampleRate));
    this.reverb.setDecay(Math.max(1.2, t60Sec * 0.9));
    let t: number = 0;
    for (let i = 0; i < notes.length; i++) {
      this.fireAt.push(Math.round(t * sampleRate / 1000));
      this.notes.push(notes[i]);
      this.pans.push(i % 2 === 0 ? -0.25 : 0.25);
      this.velocities.push(0.7 + 0.3 * (i / Math.max(1, notes.length - 1)));
      t += gapsMs[i];
    }
    this.ratios[0] = 1;
    this.ratios[1] = 2.0;
    this.ratios[2] = 3.01;
    this.partGains[0] = 1;
    this.partGains[1] = 0.3 * brightness;
    this.partGains[2] = 0.12 * brightness;
    this.partT60[0] = t60Sec;
    this.partT60[1] = t60Sec * 0.5;
    this.partT60[2] = t60Sec * 0.3;
    this.level = level;
    this.tail = Math.round(t60Sec * sampleRate * 1.4);
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const frames: number = Math.min(n, ChimeSfx.MAX_BLOCK);
    for (let i = 0; i < frames; i++) {
      this.age += 1;
      while (this.fireAt.length > 0 && this.fireAt[0] <= this.age) {
        const idx: number = this.notes.length - this.fireAt.length;
        const f: number = 440 * Math.pow(2, (this.notes[idx] - 69) / 12);
        const b: BellGrain | null = this.bells.spawn();
        if (b) {
          b.trigger(f, this.ratios, this.partGains, this.partT60,
            this.level * this.velocities[idx], this.pans[idx], this.sampleRate);
        }
        // 极轻的敲击瞬态，让每一声有「被碰到」的感觉
        const t: ToneGrain | null = this.tones.spawn();
        if (t) {
          t.trigger(f * 6.2, f * 5.4, 6, 0.5, 9, 30, this.level * 0.25, this.pans[idx], null, 0, 0, 0, 0, 0, 0.9);
        }
        this.fireAt.shift();
      }
      if (this.fireAt.length === 0) {
        this.tail -= 1;
        if (this.tail <= 0) {
          this.done = true;
        }
      }
    }
    this.tmpL.fill(0, 0, frames);
    this.tmpR.fill(0, 0, frames);
    this.bells.render(this.tmpL, this.tmpR, frames);
    this.tones.render(this.tmpL, this.tmpR, frames);
    for (let i = 0; i < frames; i++) {
      this.reverb.process((this.tmpL[i] + this.tmpR[i]) * 0.5);
      l[i] += this.tmpL[i] + this.reverb.outL * 0.45;
      r[i] += this.tmpR[i] + this.reverb.outR * 0.45;
    }
  }

  /** 所有钟声敲完且余音放尽，混音器就可以回收它。 */
  isSilent(): boolean {
    return this.done;
  }
}

/** 提示音目录：专注完成 / 待办勾选 / 休息结束。 */
export class SfxFactory {
  static create(id: string, sampleRate: number): StereoVoice | null {
    // C6 E6 G6 A6 C7：五声音阶上行，明亮但不刺
    if (id === 'chime_focus_done') {
      return new ChimeSfx(sampleRate, [84, 88, 91, 93, 96], [0, 110, 120, 150, 220], 2.6, 0.5, 0.7);
    }
    // A5 E6：轻轻的两声，像小铃铛
    if (id === 'chime_break_done') {
      return new ChimeSfx(sampleRate, [81, 88], [0, 240], 2.2, 0.45, 0.6);
    }
    // E6 单声，短促柔和
    if (id === 'tick_todo') {
      return new ChimeSfx(sampleRate, [88], [0], 0.5, 0.4, 0.5);
    }
    if (id === 'tick_soft') {
      return new ChimeSfx(sampleRate, [93], [0], 0.35, 0.22, 0.4);
    }
    return null;
  }
}
