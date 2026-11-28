import { Rng } from '../dsp/Rng';
import { Svf } from '../dsp/Filters';
import { SmoothNoise, Poisson } from '../dsp/Env';
import { GrainPool, ToneGrain, BellGrain } from '../dsp/Grains';
import { PinkFilter } from '../dsp/Noise';
import { fastSine, WaveTables } from '../dsp/Tables';
import { Reverb } from '../dsp/Reverb';
import { StereoVoice } from './StereoVoice';

/** 夏夜虫鸣：三只不同音高、不同节奏的蟋蟀，各占一个声像位置，底下是极轻的夜风。 */
export class CricketsSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly crFreq: number[] = [4250, 4720, 5080];
  private readonly crPan: number[] = [-0.7, 0.1, 0.75];
  private readonly crRate: number[] = [38, 44, 41];
  private readonly crCount: number[] = [4, 3, 5];
  private readonly crPeriod: number[] = [1.1, 1.7, 2.3];
  private readonly crWait: number[] = [0, 0, 0];
  private readonly crPulse: number[] = [0, 0, 0];
  private readonly crPhase: number[] = [0, 0, 0];
  private readonly crCarrier: number[] = [0, 0, 0];
  private readonly crActive: boolean[] = [false, false, false];
  private readonly bed: Svf;
  private readonly pink: PinkFilter = new PinkFilter();
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.bed = new Svf(sampleRate);
    this.bed.set(350, 0.7);
    this.crWait[0] = sampleRate * 0.4;
    this.crWait[1] = sampleRate * 1.1;
    this.crWait[2] = sampleRate * 1.9;
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      for (let k = 0; k < 3; k++) {
        if (!this.crActive[k]) {
          this.crWait[k] -= 1;
          if (this.crWait[k] <= 0) {
            this.crActive[k] = true;
            this.crPulse[k] = this.crCount[k];
            this.crPhase[k] = 0;
          }
          continue;
        }
        this.crCarrier[k] += this.crFreq[k] / fs;
        if (this.crCarrier[k] >= 1) {
          this.crCarrier[k] -= 1;
        }
        const prevPhase: number = this.crPhase[k];
        this.crPhase[k] += this.crRate[k] / fs;
        if (this.crPhase[k] >= 1) {
          this.crPhase[k] -= 1;
          this.crPulse[k] -= 1;
        }
        // 门控用上一采样与本采样的中点相位，保证落在 [0, 1) 内再查表
        const gate: number = fastSine((prevPhase + this.crPhase[k]) * 0.5);
        const chirp: number = fastSine(this.crCarrier[k]) * gate * gate * 0.2 * g;
        l[i] += chirp * (1 - this.crPan[k]) * 0.7071;
        r[i] += chirp * (1 + this.crPan[k]) * 0.7071;
        if (this.crPulse[k] <= 0) {
          this.crActive[k] = false;
          this.crWait[k] = fs * this.crPeriod[k] * rng.range(0.7, 1.3);
        }
      }
      const bed: number = this.bed.lp(this.pink.process(rng.bipolar())) * 0.01 * g;
      l[i] += bed;
      r[i] += bed;
    }
  }

  reset(): void {
    this.pink.reset();
  }
}

/** 夏夜蛙鸣：四只青蛙此起彼伏地叫，有的连叫两声；底下是水边的底噪与偶尔的水滴。 */
export class FrogsSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly frPan: number[] = [-0.8, -0.2, 0.45, 0.9];
  private readonly frBase: number[] = [210, 180, 260, 310];
  private readonly frPeriod: number[] = [2.4, 3.6, 3.0, 5.0];
  private readonly frWait: number[] = [0, 0, 0, 0];
  private readonly frEcho: number[] = [0, 0, 0, 0];
  private readonly frFreq: number[] = [0, 0, 0, 0];
  private readonly croaks: GrainPool<ToneGrain>;
  private readonly drips: GrainPool<ToneGrain>;
  private readonly dripPoisson: Poisson;
  private readonly bed: Svf;
  private readonly pink: PinkFilter = new PinkFilter();
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.croaks = new GrainPool<ToneGrain>(10, (): ToneGrain => new ToneGrain(sampleRate));
    this.drips = new GrainPool<ToneGrain>(3, (): ToneGrain => new ToneGrain(sampleRate));
    this.dripPoisson = new Poisson(this.rng);
    this.dripPoisson.setRate(0.2, sampleRate);
    this.bed = new Svf(sampleRate);
    this.bed.set(300, 0.7);
    this.frWait[0] = sampleRate * 0.6;
    this.frWait[1] = sampleRate * 2.0;
    this.frWait[2] = sampleRate * 1.3;
    this.frWait[3] = sampleRate * 3.2;
  }

  private croak(k: number, f0: number): void {
    const rng: Rng = this.rng;
    const g: ToneGrain | null = this.croaks.spawn();
    if (g) {
      g.trigger(f0, f0 * rng.range(0.85, 1.15), 60, 25, 140, rng.range(220, 320),
        0.5 * this.gain * rng.expLevel(), this.frPan[k], WaveTables.sawDark, 0,
        rng.range(70, 95), 0.7, 9, 0.02, 0.25);
    }
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      for (let k = 0; k < 4; k++) {
        if (this.frEcho[k] > 0) {
          this.frEcho[k] -= 1;
          if (this.frEcho[k] <= 0) {
            this.croak(k, this.frFreq[k]);
          }
        } else {
          this.frWait[k] -= 1;
          if (this.frWait[k] <= 0) {
            const f0: number = this.frBase[k] * rng.range(0.9, 1.1);
            this.croak(k, f0);
            this.frFreq[k] = f0 * rng.range(0.97, 1.03);
            if (rng.chance(0.35)) {
              this.frEcho[k] = fs * rng.range(0.22, 0.32);
            }
            this.frWait[k] = fs * this.frPeriod[k] * rng.range(0.6, 1.4);
          }
        }
      }
      if (this.dripPoisson.fire()) {
        const d: ToneGrain | null = this.drips.spawn();
        if (d) {
          d.trigger(rng.range(900, 1500), rng.range(1800, 2600), 14, 1, 12, 50,
            0.02 * g, rng.bipolar() * 0.6, null, 0, 0, 0, 0, 0, 0.7);
        }
      }
      const bed: number = this.bed.lp(this.pink.process(rng.bipolar())) * 0.015 * g;
      l[i] += bed;
      r[i] += bed;
    }
    this.croaks.render(l, r, n);
    this.drips.render(l, r, n);
  }

  reset(): void {
    this.pink.reset();
  }
}

/**
 * 林间鸟鸣：随机出现三种鸟的短句——麻雀式的啾啾、哨音式的三连音、低低的咕咕，
 * 每句的远近与方位都不同，远的更闷更轻；底下是微风与树叶。
 */
export class BirdsSound extends StereoVoice {
  private static readonly MAX_BLOCK: number = 4096;
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly birds: GrainPool<ToneGrain>;
  private readonly reverb: Reverb = new Reverb();
  private readonly tmpL: Float32Array = new Float32Array(BirdsSound.MAX_BLOCK);
  private readonly tmpR: Float32Array = new Float32Array(BirdsSound.MAX_BLOCK);
  private readonly breeze: Svf;
  private readonly leaves: Svf;
  private readonly breezeWander: SmoothNoise;
  private readonly leafEnv: SmoothNoise;
  private readonly pink: PinkFilter = new PinkFilter();
  private wait: number;
  private motifLeft: number = 0;
  private chirpGap: number = 0;
  private species: number = 0;
  private motifPan: number = 0;
  private dist: number = 1;
  private whistleBase: number = 2400;
  private whistleStep: number = 0;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.birds = new GrainPool<ToneGrain>(8, (): ToneGrain => new ToneGrain(sampleRate));
    this.reverb.setDecay(1.4);
    this.breeze = new Svf(sampleRate);
    this.leaves = new Svf(sampleRate);
    this.breeze.set(900, 0.6);
    this.leaves.set(3800, 1.2);
    this.breezeWander = new SmoothNoise(this.rng, 0.5);
    this.breezeWander.setRange(0, 1, 0.5);
    this.breezeWander.setRates(1500, 3, sampleRate);
    this.leafEnv = new SmoothNoise(this.rng, 0.5);
    this.leafEnv.setRange(0, 1, 0.7);
    this.leafEnv.setRates(120, 0.2, sampleRate);
    this.wait = sampleRate * 1.5;
  }

  private startMotif(): void {
    const rng: Rng = this.rng;
    this.species = Math.floor(rng.range(0, 3));
    this.motifPan = rng.bipolar() * 0.9;
    this.dist = rng.range(0.35, 1);
    if (this.species === 1) {
      this.motifLeft = 3;
      this.whistleBase = rng.range(2000, 3000);
      this.whistleStep = rng.range(1.2, 1.5);
      this.chirpGap = this.sampleRate * rng.range(0.12, 0.18);
    } else {
      this.motifLeft = Math.floor(rng.range(2, 8));
      this.chirpGap = this.sampleRate * rng.range(0.07, 0.16);
    }
  }

  private chirp(index: number): void {
    const rng: Rng = this.rng;
    const g: ToneGrain | null = this.birds.spawn();
    if (!g) {
      return;
    }
    const loud: number = (0.35 + 0.65 * this.dist) * this.gain;
    const bright: number = this.dist;
    if (this.species === 0) {
      const up: boolean = rng.chance(0.5);
      const f0: number = rng.range(3200, 4800);
      g.trigger(f0, up ? f0 * rng.range(1.25, 1.6) : f0 * rng.range(0.62, 0.8), rng.range(25, 45), 3,
        rng.range(18, 30), rng.range(60, 110), rng.range(0.06, 0.11) * loud, this.motifPan, null, 0,
        rng.chance(0.4) ? rng.range(35, 60) : 0, 0.6, 0, 0, bright * 0.9);
    } else if (this.species === 1) {
      const f: number = this.whistleBase * (1 + (this.whistleStep - 1) * index);
      g.trigger(f, f * 1.03, 40, 6, 45, 160, 0.08 * loud, this.motifPan, null, 0, 0, 0, 0, 0, bright * 0.7);
    } else {
      const f0: number = rng.range(900, 1300);
      g.trigger(f0, f0 * 0.82, 80, 12, 90, 220, 0.07 * loud, this.motifPan, null, 0.1, 25, 0.5, 0, 0, bright * 0.6);
    }
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const g: number = this.gain;
    const frames: number = Math.min(n, BirdsSound.MAX_BLOCK);
    for (let i = 0; i < frames; i++) {
      this.wait -= 1;
      if (this.wait <= 0) {
        if (this.motifLeft > 0) {
          this.chirp(this.motifLeft);
          this.motifLeft -= 1;
          this.wait = this.chirpGap;
        } else {
          this.startMotif();
        }
      }
      const leaf: number = this.leafEnv.step();
      l[i] += this.breeze.lp(this.pink.process(rng.bipolar())) * (0.6 + 0.4 * this.breezeWander.step()) * 0.04 * g
        + this.leaves.bp(rng.bipolar()) * leaf * 0.02 * g;
      r[i] += this.breeze.lp(this.pink.process(rng.bipolar())) * 0.04 * g + this.leaves.bp(rng.bipolar()) * leaf * 0.02 * g;
    }
    this.tmpL.fill(0, 0, frames);
    this.tmpR.fill(0, 0, frames);
    this.birds.render(this.tmpL, this.tmpR, frames);
    for (let i = 0; i < frames; i++) {
      this.reverb.process((this.tmpL[i] + this.tmpR[i]) * 0.5);
      l[i] += this.tmpL[i] + this.reverb.outL * 0.35;
      r[i] += this.tmpR[i] + this.reverb.outR * 0.35;
    }
  }

  reset(): void {
    this.pink.reset();
    this.reverb.clear();
  }
}

/** 风铃：起风时才一阵阵地响，六根音管按五声音阶排布，余音很长。 */
export class ChimesSound extends StereoVoice {
  private static readonly MAX_BLOCK: number = 4096;
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly tubes: number[] = [1046.5, 1174.66, 1318.51, 1567.98, 1760, 2093];
  private readonly bells: GrainPool<BellGrain>;
  private readonly reverb: Reverb = new Reverb();
  private readonly tmpL: Float32Array = new Float32Array(ChimesSound.MAX_BLOCK);
  private readonly tmpR: Float32Array = new Float32Array(ChimesSound.MAX_BLOCK);
  private readonly windEnv: SmoothNoise;
  private readonly windWander: SmoothNoise;
  private readonly windBed: Svf;
  private readonly pink: PinkFilter = new PinkFilter();
  private burstLeft: number = 0;
  private burstGap: number = 0;
  private readonly ratios: Float32Array = new Float32Array(3);
  private readonly partGains: Float32Array = new Float32Array(3);
  private readonly partT60: Float32Array = new Float32Array(3);
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.bells = new GrainPool<BellGrain>(8, (): BellGrain => new BellGrain());
    this.reverb.setDecay(2.4);
    this.windEnv = new SmoothNoise(this.rng, 0.4);
    this.windEnv.setRange(0, 1, 0.5);
    this.windEnv.setRates(1500, 3.5, sampleRate);
    this.windWander = new SmoothNoise(this.rng, 0.5);
    this.windWander.setRange(0, 1, 0.5);
    this.windWander.setRates(700, 1.2, sampleRate);
    this.windBed = new Svf(sampleRate);
    this.windBed.set(500, 1.5);
    this.ratios[0] = 1;
    this.ratios[1] = 2.76;
    this.ratios[2] = 5.4;
    this.partGains[0] = 1;
    this.partGains[1] = 0.45;
    this.partGains[2] = 0.18;
    this.partT60[0] = 3.2;
    this.partT60[1] = 1.6;
    this.partT60[2] = 0.8;
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    const frames: number = Math.min(n, ChimesSound.MAX_BLOCK);
    for (let i = 0; i < frames; i++) {
      const wind: number = this.windEnv.step();
      if (this.burstLeft > 0) {
        this.burstGap -= 1;
        if (this.burstGap <= 0) {
          this.burstGap = fs * rng.range(0.06, 0.14);
          this.burstLeft -= 1;
          const b: BellGrain | null = this.bells.spawn();
          if (b) {
            b.trigger(this.tubes[Math.floor(rng.range(0, this.tubes.length))], this.ratios, this.partGains,
              this.partT60, 0.07 * g * rng.expLevel(), rng.bipolar() * 0.6, fs);
          }
        }
      } else {
        // 风大时才响：击发概率随风力的三次方上升
        const rate: number = 0.05 + 3.5 * wind * wind * wind;
        if (rng.next() < rate / fs) {
          this.burstLeft = Math.floor(rng.range(2, 7));
          this.burstGap = 0;
        }
      }
      const bed: number = this.windBed.bp(this.pink.process(rng.bipolar())) * (0.2 + 0.8 * wind) * 0.06 * g;
      l[i] += bed;
      r[i] += bed;
      if ((i & 255) === 0) {
        this.windBed.set(300 + 400 * this.windWander.step(), 1.5);
      }
    }
    this.tmpL.fill(0, 0, frames);
    this.tmpR.fill(0, 0, frames);
    this.bells.render(this.tmpL, this.tmpR, frames);
    for (let i = 0; i < frames; i++) {
      this.reverb.process((this.tmpL[i] + this.tmpR[i]) * 0.5);
      l[i] += this.tmpL[i] + this.reverb.outL * 0.4;
      r[i] += this.tmpR[i] + this.reverb.outR * 0.4;
    }
  }

  reset(): void {
    this.pink.reset();
    this.reverb.clear();
  }
}
