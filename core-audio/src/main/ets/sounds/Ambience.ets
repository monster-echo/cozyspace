import { Rng } from '../dsp/Rng';
import { Svf, Biquad } from '../dsp/Filters';
import { SmoothNoise, Poisson } from '../dsp/Env';
import { GrainPool, ResGrain, ToneGrain } from '../dsp/Grains';
import { PinkFilter, BrownFilter } from '../dsp/Noise';
import { fastSine } from '../dsp/Tables';
import { StereoVoice } from './StereoVoice';

/** 纯色噪声：0 白噪音 / 1 粉红噪音 / 2 棕噪音。左右声道独立生成，声像宽阔。 */
export class NoiseSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly color: number;
  private readonly gain: number;
  private readonly pinkL: PinkFilter = new PinkFilter();
  private readonly pinkR: PinkFilter = new PinkFilter();
  private readonly brownL: BrownFilter = new BrownFilter();
  private readonly brownR: BrownFilter = new BrownFilter();
  private readonly lpL: Svf;
  private readonly lpR: Svf;
  private readonly hpL: Biquad;
  private readonly hpR: Biquad;

  constructor(seed: number, color: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.color = color;
    this.gain = gain;
    this.lpL = new Svf(sampleRate);
    this.lpR = new Svf(sampleRate);
    // 白噪音收掉 10 kHz 以上，长时间听不刺耳
    this.lpL.set(10000, 0.6);
    this.lpR.set(10000, 0.6);
    // 粉红 / 棕噪声天然低频重：切掉 45 Hz 以下，省下的动态范围留给听得见的部分
    this.hpL = new Biquad(sampleRate);
    this.hpR = new Biquad(sampleRate);
    this.hpL.highpass(45, 0.7);
    this.hpR.highpass(45, 0.7);
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const g: number = this.gain;
    if (this.color === 0) {
      for (let i = 0; i < n; i++) {
        l[i] += this.lpL.lp(this.rng.bipolar()) * g;
        r[i] += this.lpR.lp(this.rng.bipolar()) * g;
      }
    } else if (this.color === 1) {
      for (let i = 0; i < n; i++) {
        l[i] += this.hpL.process(this.pinkL.process(this.rng.bipolar())) * g;
        r[i] += this.hpR.process(this.pinkR.process(this.rng.bipolar())) * g;
      }
    } else {
      for (let i = 0; i < n; i++) {
        l[i] += this.hpL.process(this.brownL.process(this.rng.bipolar())) * g;
        r[i] += this.hpR.process(this.brownR.process(this.rng.bipolar())) * g;
      }
    }
  }

  reset(): void {
    this.pinkL.reset();
    this.pinkR.reset();
    this.brownL.reset();
    this.brownR.reset();
  }
}

/**
 * 雨声：高频「沙沙」+ 中频雨幕 + 密集的小水珠 + 偶尔的重点滴落 + 轻微的低频雨势。
 * window = 打在玻璃上（隔了一层，偏闷）；roof = 打在屋檐 / 雨棚上（清脆、低频重）。
 */
export class RainSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly muffled: boolean;
  private readonly intensity: SmoothNoise;
  private readonly hissL: Svf;
  private readonly hissR: Svf;
  private readonly toneL: Svf;
  private readonly toneR: Svf;
  private readonly bodyL: Svf;
  private readonly bodyR: Svf;
  private readonly bodyHpL: Biquad;
  private readonly bodyHpR: Biquad;
  private readonly rumble: Svf;
  private readonly rumbleHp: Svf;
  private readonly pinkL: PinkFilter = new PinkFilter();
  private readonly pinkR: PinkFilter = new PinkFilter();
  private readonly brown: BrownFilter = new BrownFilter();
  private readonly drops: GrainPool<ResGrain>;
  private readonly pats: GrainPool<ResGrain>;
  private readonly dropPoisson: Poisson;
  private readonly patPoisson: Poisson;
  private readonly hissGain: number;
  private readonly bodyGain: number;
  private readonly rumbleGain: number;
  private readonly dropGain: number;
  private readonly patGain: number;

  constructor(seed: number, roof: boolean, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.muffled = !roof;
    this.intensity = new SmoothNoise(this.rng, 0.75);
    this.intensity.setRange(0.55, 1, 0.22);
    this.intensity.setRates(1600, 4.5, sampleRate);
    this.hissL = new Svf(sampleRate);
    this.hissR = new Svf(sampleRate);
    this.toneL = new Svf(sampleRate);
    this.toneR = new Svf(sampleRate);
    this.bodyL = new Svf(sampleRate);
    this.bodyR = new Svf(sampleRate);
    this.bodyHpL = new Biquad(sampleRate);
    this.bodyHpR = new Biquad(sampleRate);
    this.rumble = new Svf(sampleRate);
    this.rumbleHp = new Svf(sampleRate);
    this.hissL.set(roof ? 800 : 1150, 0.7);
    this.hissR.set(roof ? 800 : 1150, 0.7);
    this.toneL.set(6200, 0.6);
    this.toneR.set(6200, 0.6);
    this.bodyL.set(roof ? 420 : 520, 0.7);
    this.bodyR.set(roof ? 420 : 520, 0.7);
    // 雨幕体过 130 Hz 高通：听感集中在 patter 而不是一团轰鸣
    this.bodyHpL.highpass(130, 0.7);
    this.bodyHpR.highpass(130, 0.7);
    this.rumble.set(110, 0.7);
    this.rumbleHp.set(48, 0.7);
    this.drops = new GrainPool<ResGrain>(18, (): ResGrain => new ResGrain(this.rng));
    this.pats = new GrainPool<ResGrain>(8, (): ResGrain => new ResGrain(this.rng));
    this.dropPoisson = new Poisson(this.rng);
    this.patPoisson = new Poisson(this.rng);
    this.dropPoisson.setRate(roof ? 70 : 95, sampleRate);
    this.patPoisson.setRate(roof ? 15 : 6.5, sampleRate);
    this.hissGain = (roof ? 0.5 : 0.62) * gain;
    this.bodyGain = (roof ? 0.85 : 0.55) * gain;
    this.rumbleGain = (roof ? 0.25 : 0.08) * gain;
    this.dropGain = (roof ? 0.075 : 0.06) * gain;
    this.patGain = (roof ? 0.14 : 0.11) * gain;
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const muffled: boolean = this.muffled;
    for (let i = 0; i < n; i++) {
      const wet: number = this.intensity.step();
      let hl: number = this.hissL.hp(rng.bipolar());
      let hr: number = this.hissR.hp(rng.bipolar());
      if (muffled) {
        hl = this.toneL.lp(hl);
        hr = this.toneR.lp(hr);
      }
      this.bodyL.bp(this.pinkL.process(rng.bipolar()));
      this.bodyR.bp(this.pinkR.process(rng.bipolar()));
      const bl: number = this.bodyHpL.process(this.bodyL.band * 0.75 + this.bodyL.low * 0.25);
      const br: number = this.bodyHpR.process(this.bodyR.band * 0.75 + this.bodyR.low * 0.25);
      this.rumble.lp(this.brown.process(rng.bipolar()));
      const rum: number = this.rumbleHp.hp(this.rumble.low) * this.rumbleGain * (0.6 + 0.4 * wet);
      l[i] += hl * wet * this.hissGain + bl * this.bodyGain + rum;
      r[i] += hr * wet * this.hissGain + br * this.bodyGain + rum;
      if (this.dropPoisson.fire(wet)) {
        const g: ResGrain | null = this.drops.spawn();
        if (g) {
          g.trigger(rng.range(2200, 7600), rng.range(6, 28), 0.5, 0.6,
            this.dropGain * rng.expLevel(), rng.bipolar() * 0.8, fs);
        }
      }
      if (this.patPoisson.fire(wet)) {
        const g2: ResGrain | null = this.pats.spawn();
        if (g2) {
          g2.trigger(rng.range(280, 900), rng.range(25, 60), 0.8, 0.5,
            this.patGain * rng.expLevel(), rng.bipolar() * 0.6, fs);
        }
      }
    }
    this.drops.render(l, r, n);
    this.pats.render(l, r, n);
  }

  reset(): void {
    this.intensity.reset();
    this.pinkL.reset();
    this.pinkR.reset();
    this.brown.reset();
  }
}

/** 壁炉：低沉的火势底噪 + 中频的火苗呼呼 + 密集的噼啪爆裂 + 偶尔一声「啵」的爆响。 */
export class FireSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly wander: SmoothNoise;
  private readonly bedL: Svf;
  private readonly bedR: Svf;
  private readonly roarL: Svf;
  private readonly roarR: Svf;
  private readonly pinkL: PinkFilter = new PinkFilter();
  private readonly pinkR: PinkFilter = new PinkFilter();
  private readonly brownL: BrownFilter = new BrownFilter();
  private readonly brownR: BrownFilter = new BrownFilter();
  private readonly crackles: GrainPool<ResGrain>;
  private readonly pops: GrainPool<ToneGrain>;
  private readonly cracklePoisson: Poisson;
  private readonly popPoisson: Poisson;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.wander = new SmoothNoise(this.rng, 0.7);
    this.wander.setRange(0.4, 1, 0.3);
    this.wander.setRates(600, 1.3, sampleRate);
    this.bedL = new Svf(sampleRate);
    this.bedR = new Svf(sampleRate);
    this.roarL = new Svf(sampleRate);
    this.roarR = new Svf(sampleRate);
    // 底噪取 150 Hz 附近的带通而不是低通：保留炉膛的「厚」，去掉次低频的空轰
    this.bedL.set(150, 0.8);
    this.bedR.set(150, 0.8);
    this.roarL.set(520, 1.0);
    this.roarR.set(520, 1.0);
    this.crackles = new GrainPool<ResGrain>(12, (): ResGrain => new ResGrain(this.rng));
    this.pops = new GrainPool<ToneGrain>(4, (): ToneGrain => new ToneGrain(sampleRate));
    this.cracklePoisson = new Poisson(this.rng);
    this.popPoisson = new Poisson(this.rng);
    this.cracklePoisson.setRate(15, sampleRate);
    this.popPoisson.setRate(0.8, sampleRate);
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      const w: number = this.wander.step();
      const amp: number = (0.6 + 0.4 * w) * g * 1.2;
      l[i] += (this.bedL.bp(this.brownL.process(rng.bipolar())) * 0.6
        + this.roarL.bp(this.pinkL.process(rng.bipolar())) * 0.6) * amp;
      r[i] += (this.bedR.bp(this.brownR.process(rng.bipolar())) * 0.6
        + this.roarR.bp(this.pinkR.process(rng.bipolar())) * 0.6) * amp;
      if (this.cracklePoisson.fire(0.5 + w * 0.5)) {
        const c: ResGrain | null = this.crackles.spawn();
        if (c) {
          c.trigger(rng.range(1500, 6000), rng.range(3, 14), 0.25, 0.9,
            0.16 * g * rng.expLevel(), rng.bipolar() * 0.7, fs);
        }
      }
      if (this.popPoisson.fire()) {
        const p: ToneGrain | null = this.pops.spawn();
        if (p) {
          p.trigger(rng.range(100, 150), rng.range(50, 70), 25, 1, 22, 90,
            0.15 * g * rng.expLevel(), rng.bipolar() * 0.5, null, 0.3, 0, 0, 0, 0, 0.3);
        }
      }
    }
    this.crackles.render(l, r, n);
    this.pops.render(l, r, n);
  }

  reset(): void {
    this.wander.reset();
    this.pinkL.reset();
    this.pinkR.reset();
    this.brownL.reset();
    this.brownR.reset();
  }
}

/** 海浪：8~15 秒一个不规则的大涌，浪头碎成白沫「哗」，浪谷里留着细碎的沙沙。 */
export class WavesSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly swell: SmoothNoise;
  private readonly washL: Svf;
  private readonly washR: Svf;
  private readonly washHpL: Biquad;
  private readonly washHpR: Biquad;
  private readonly foamL: Svf;
  private readonly foamR: Svf;
  private readonly backL: Svf;
  private readonly backR: Svf;
  private readonly rumble: Svf;
  private readonly rumbleHp: Svf;
  private readonly pinkL: PinkFilter = new PinkFilter();
  private readonly pinkR: PinkFilter = new PinkFilter();
  private readonly brown: BrownFilter = new BrownFilter();
  private tick: number = 0;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.gain = gain;
    this.swell = new SmoothNoise(this.rng, 0.4);
    this.swell.setRange(0, 1, 0.5);
    this.swell.setRates(2600, 3.6, sampleRate);
    this.washL = new Svf(sampleRate);
    this.washR = new Svf(sampleRate);
    this.washHpL = new Biquad(sampleRate);
    this.washHpR = new Biquad(sampleRate);
    this.washHpL.highpass(90, 0.7);
    this.washHpR.highpass(90, 0.7);
    this.foamL = new Svf(sampleRate);
    this.foamR = new Svf(sampleRate);
    this.backL = new Svf(sampleRate);
    this.backR = new Svf(sampleRate);
    this.rumble = new Svf(sampleRate);
    this.rumbleHp = new Svf(sampleRate);
    this.foamL.set(1800, 0.7);
    this.foamR.set(1800, 0.7);
    this.backL.set(1800, 2.0);
    this.backR.set(1800, 2.0);
    this.rumble.set(140, 0.7);
    this.rumbleHp.set(45, 0.7);
    this.washL.set(400, 0.5);
    this.washR.set(400, 0.5);
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      const s: number = this.swell.step();
      // smoothstep：浪头更集中、浪谷更安静
      const env: number = 0.1 + 0.9 * s * s * (3 - 2 * s);
      const foamEnv: number = env * env * env;
      const back: number = (1 - env) * env;
      if ((this.tick++ & 7) === 0) {
        const cutoff: number = 380 + env * env * 4600;
        this.washL.set(cutoff, 0.5);
        this.washR.set(cutoff, 0.5);
      }
      this.rumble.lp(this.brown.process(rng.bipolar()));
      const rum: number = this.rumbleHp.hp(this.rumble.low) * (0.35 + 0.65 * env) * 0.45 * g;
      const washL: number = this.washHpL.process(this.washL.lp(this.pinkL.process(rng.bipolar())));
      const washR: number = this.washHpR.process(this.washR.lp(this.pinkR.process(rng.bipolar())));
      l[i] += washL * env * 1.7 * g + this.foamL.hp(rng.bipolar()) * foamEnv * 0.75 * g
        + this.backL.bp(rng.bipolar()) * back * 0.1 * g + rum;
      r[i] += washR * env * 1.7 * g + this.foamR.hp(rng.bipolar()) * foamEnv * 0.75 * g
        + this.backR.bp(rng.bipolar()) * back * 0.1 * g + rum;
    }
  }

  reset(): void {
    this.swell.reset();
    this.pinkL.reset();
    this.pinkR.reset();
    this.brown.reset();
  }
}

/** 风：中心频率漫游的带通噪声。breeze = 微风；blizzard = 风雪呼啸（更尖、更密、带口哨）。 */
export class WindSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly gust: SmoothNoise;
  private readonly wander: SmoothNoise;
  private readonly whooshL: Svf;
  private readonly whooshR: Svf;
  private readonly whistleL: Svf;
  private readonly whistleR: Svf;
  private readonly hissL: Svf;
  private readonly hissR: Svf;
  private readonly brownL: BrownFilter = new BrownFilter();
  private readonly brownR: BrownFilter = new BrownFilter();
  private tick: number = 0;
  private readonly baseFreq: number;
  private readonly whistleAmount: number;
  private readonly hissAmount: number;
  private readonly gain: number;

  constructor(seed: number, blizzard: boolean, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.gain = gain;
    this.baseFreq = blizzard ? 420 : 230;
    this.whistleAmount = blizzard ? 0.13 : 0.07;
    this.hissAmount = blizzard ? 0.2 : 0;
    this.gust = new SmoothNoise(this.rng, 0.5);
    this.gust.setRange(0, 1, 0.5);
    this.gust.setRates(1200, blizzard ? 1.6 : 4.2, sampleRate);
    this.wander = new SmoothNoise(this.rng, 0.5);
    this.wander.setRange(0, 1, 0.4);
    this.wander.setRates(400, 0.5, sampleRate);
    this.whooshL = new Svf(sampleRate);
    this.whooshR = new Svf(sampleRate);
    this.whistleL = new Svf(sampleRate);
    this.whistleR = new Svf(sampleRate);
    this.hissL = new Svf(sampleRate);
    this.hissR = new Svf(sampleRate);
    this.hissL.set(3200, 0.7);
    this.hissR.set(3200, 0.7);
    this.whistleL.set(1200, 18);
    this.whistleR.set(1200, 18);
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      const gust: number = this.gust.step();
      const w: number = this.wander.step();
      const f: number = this.baseFreq * Math.pow(2, (w - 0.5) * 2.2);
      const fw: number = 900 * Math.pow(2, (w - 0.5) * 1.5);
      if ((this.tick++ & 7) === 0) {
        this.whooshL.set(f, 1.2);
        this.whooshR.set(f * 1.08, 1.3);
        this.whistleL.set(fw, 18);
        this.whistleR.set(fw * 1.04, 18);
      }
      const amp: number = (0.35 + 0.65 * gust) * g;
      const whistle: number = gust * gust * this.whistleAmount * g;
      const whL: number = this.whooshL.bp(this.brownL.process(rng.bipolar()));
      const whR: number = this.whooshR.bp(this.brownR.process(rng.bipolar()));
      l[i] += (whL * 0.8 + this.whooshL.low * 0.2) * amp + this.whistleL.bp(rng.bipolar()) * whistle
        + this.hissL.hp(rng.bipolar()) * gust * this.hissAmount * g;
      r[i] += (whR * 0.8 + this.whooshR.low * 0.2) * amp + this.whistleR.bp(rng.bipolar()) * whistle
        + this.hissR.hp(rng.bipolar()) * gust * this.hissAmount * g;
    }
  }

  reset(): void {
    this.gust.reset();
    this.wander.reset();
    this.brownL.reset();
    this.brownR.reset();
  }
}

/**
 * 远雷：安静 6~25 秒后一声 3~8 秒的低频滚雷。
 * 雷声内部用快速随机游走同时调制低通与幅度，得到「一阵一阵翻滚」的质感；近处的那种开头带一点脆裂。
 */
export class ThunderSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly fluct: SmoothNoise;
  private readonly rumble: Svf;
  private readonly rumbleHp: Biquad;
  private readonly crackle: Svf;
  private readonly bed: Svf;
  private readonly brownL: BrownFilter = new BrownFilter();
  private readonly brownR: BrownFilter = new BrownFilter();
  private readonly pink: PinkFilter = new PinkFilter();
  private wait: number;
  private strikeAge: number = 0;
  private strikeLen: number = 1;
  private attack: number = 1;
  private strikeGain: number = 1;
  private close: number = 0;
  private tick: number = 0;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.fluct = new SmoothNoise(this.rng, 0.5);
    this.fluct.setRange(0, 1, 0.6);
    this.fluct.setRates(90, 0.12, sampleRate);
    this.rumble = new Svf(sampleRate);
    this.rumbleHp = new Biquad(sampleRate);
    this.crackle = new Svf(sampleRate);
    this.bed = new Svf(sampleRate);
    this.rumble.set(120, 0.8);
    this.rumbleHp.highpass(38, 0.7);
    this.crackle.set(900, 1.0);
    this.bed.set(300, 0.7);
    this.wait = sampleRate * 3.5;
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      let rum: number = 0;
      let crack: number = 0;
      if (this.wait > 0) {
        this.wait -= 1;
        if (this.wait <= 0) {
          this.strikeAge = 0;
          this.strikeLen = fs * rng.range(3, 8);
          this.attack = fs * rng.range(0.08, 0.5);
          this.strikeGain = rng.range(0.55, 1);
          this.close = rng.range(0, 1);
        }
      } else {
        this.strikeAge += 1;
        if (this.strikeAge >= this.strikeLen) {
          this.wait = fs * rng.range(6, 25);
        } else {
          const p: number = this.strikeAge / this.strikeLen;
          const atk: number = this.strikeAge < this.attack ? this.strikeAge / this.attack : 1;
          const ev: number = atk * Math.pow(1 - p, 1.3) * this.strikeGain;
          const fl: number = this.fluct.step();
          if ((this.tick++ & 15) === 0) {
            this.rumble.set(45 + 330 * fl * ev, 0.8);
          }
          this.rumble.lp((this.brownL.process(rng.bipolar()) + this.brownR.process(rng.bipolar())) * 0.5);
          rum = this.rumbleHp.process(this.rumble.low) * ev * (0.45 + 0.55 * fl);
          if (this.close > 0.45 && this.strikeAge < fs * 0.7) {
            crack = this.crackle.bp(rng.bipolar()) * ev * (this.close - 0.45) * 0.5;
          }
        }
      }
      // 底噪：极轻的风，让雷与雷之间不是死寂
      const v: number = (rum * 1.6 + crack + this.bed.lp(this.pink.process(rng.bipolar())) * 0.06) * g;
      l[i] += v;
      r[i] += v;
    }
  }

  reset(): void {
    this.wait = this.sampleRate * 3.5;
    this.fluct.reset();
  }
}

/** 林间溪流：带通白噪声做「哗哗」的水声，快速起伏像翻涌的水花，间或冒出一串气泡。 */
export class StreamSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly burbleL: SmoothNoise;
  private readonly burbleR: SmoothNoise;
  private readonly cutWander: SmoothNoise;
  private readonly sparkleEnv: SmoothNoise;
  private readonly waterL: Svf;
  private readonly waterR: Svf;
  private readonly sparkleL: Svf;
  private readonly sparkleR: Svf;
  private readonly lowL: Svf;
  private readonly lowR: Svf;
  private readonly pinkL: PinkFilter = new PinkFilter();
  private readonly pinkR: PinkFilter = new PinkFilter();
  private readonly bubbles: GrainPool<ToneGrain>;
  private readonly bubblePoisson: Poisson;
  private tick: number = 0;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.burbleL = new SmoothNoise(this.rng, 0.65);
    this.burbleL.setRange(0.3, 1, 0.5);
    this.burbleL.setRates(30, 0.05, sampleRate);
    this.burbleR = new SmoothNoise(this.rng, 0.65);
    this.burbleR.setRange(0.3, 1, 0.5);
    this.burbleR.setRates(30, 0.05, sampleRate);
    this.cutWander = new SmoothNoise(this.rng, 0.5);
    this.cutWander.setRange(0, 1, 0.4);
    this.cutWander.setRates(60, 0.08, sampleRate);
    this.sparkleEnv = new SmoothNoise(this.rng, 0.5);
    this.sparkleEnv.setRange(0, 1, 0.6);
    this.sparkleEnv.setRates(12, 0.02, sampleRate);
    this.waterL = new Svf(sampleRate);
    this.waterR = new Svf(sampleRate);
    this.sparkleL = new Svf(sampleRate);
    this.sparkleR = new Svf(sampleRate);
    this.lowL = new Svf(sampleRate);
    this.lowR = new Svf(sampleRate);
    this.waterL.set(1100, 0.8);
    this.waterR.set(1100, 0.8);
    this.sparkleL.set(4800, 0.7);
    this.sparkleR.set(4800, 0.7);
    this.lowL.set(480, 0.7);
    this.lowR.set(480, 0.7);
    this.bubbles = new GrainPool<ToneGrain>(8, (): ToneGrain => new ToneGrain(sampleRate));
    this.bubblePoisson = new Poisson(this.rng);
    this.bubblePoisson.setRate(16, sampleRate);
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      const cut: number = 1000 * Math.pow(2, (this.cutWander.step() - 0.5) * 1.2);
      const spark: number = this.sparkleEnv.step();
      if ((this.tick++ & 7) === 0) {
        this.waterL.set(cut, 0.8);
        this.waterR.set(cut * 1.1, 0.8);
      }
      const wl: number = this.waterL.bp(rng.bipolar());
      const wr: number = this.waterR.bp(rng.bipolar());
      l[i] += ((wl * 0.8 + this.waterL.low * 0.2) * this.burbleL.step() * 0.9
        + this.sparkleL.hp(rng.bipolar()) * (0.4 + 0.6 * spark) * 0.1
        + this.lowL.lp(this.pinkL.process(rng.bipolar())) * 0.22) * g;
      r[i] += ((wr * 0.8 + this.waterR.low * 0.2) * this.burbleR.step() * 0.9
        + this.sparkleR.hp(rng.bipolar()) * (0.4 + 0.6 * spark) * 0.1
        + this.lowR.lp(this.pinkR.process(rng.bipolar())) * 0.22) * g;
      if (this.bubblePoisson.fire()) {
        const b: ToneGrain | null = this.bubbles.spawn();
        if (b) {
          const f0: number = rng.range(240, 460);
          b.trigger(f0, f0 * rng.range(2.4, 3.4), rng.range(20, 45), 2, 16, 70,
            0.05 * g * rng.expLevel(), rng.bipolar() * 0.8, null, 0, 0, 0, 0, 0, 0.8);
        }
      }
    }
    this.bubbles.render(l, r, n);
  }

  reset(): void {
    this.pinkL.reset();
    this.pinkR.reset();
  }
}

/** 空调 / 冰箱低鸣：58 Hz 系的电源嗡鸣 + 轻轻的气流声。 */
export class HumSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly wob: SmoothNoise;
  private readonly airNoise: SmoothNoise;
  private readonly airL: Svf;
  private readonly airR: Svf;
  private readonly pinkL: PinkFilter = new PinkFilter();
  private readonly pinkR: PinkFilter = new PinkFilter();
  private p1: number = 0.1;
  private p2: number = 0.2;
  private p3: number = 0.3;
  private p4: number = 0.4;
  private readonly i1: number;
  private readonly i2: number;
  private readonly i3: number;
  private readonly i4: number;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.gain = gain;
    this.i1 = 58 / sampleRate;
    this.i2 = 116 / sampleRate;
    this.i3 = 174 / sampleRate;
    this.i4 = 232 / sampleRate;
    this.wob = new SmoothNoise(this.rng, 0.5);
    this.wob.setRange(0, 1, 0.4);
    this.wob.setRates(800, 2.5, sampleRate);
    this.airNoise = new SmoothNoise(this.rng, 0.5);
    this.airNoise.setRange(0, 1, 0.5);
    this.airNoise.setRates(2000, 5, sampleRate);
    this.airL = new Svf(sampleRate);
    this.airR = new Svf(sampleRate);
    this.airL.set(380, 0.6);
    this.airR.set(380, 0.6);
  }

  private wrap(phase: number): number {
    return phase >= 1 ? phase - 1 : phase;
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      this.p1 = this.wrap(this.p1 + this.i1);
      this.p2 = this.wrap(this.p2 + this.i2);
      this.p3 = this.wrap(this.p3 + this.i3);
      this.p4 = this.wrap(this.p4 + this.i4);
      const w: number = (0.8 + 0.2 * this.wob.step()) * g;
      const hum: number = fastSine(this.p1) * 0.5 + fastSine(this.p2) * 0.25
        + fastSine(this.p3) * 0.12 + fastSine(this.p4) * 0.05;
      // 右声道的基音略微错相，得到一点宽度
      const humR: number = fastSine(this.wrap(this.p1 + 0.13)) * 0.5 + fastSine(this.wrap(this.p2 + 0.06)) * 0.25
        + fastSine(this.p3) * 0.12 + fastSine(this.p4) * 0.05;
      const air: number = 0.35 + 0.65 * this.airNoise.step();
      l[i] += hum * w + this.airL.lp(this.pinkL.process(rng.bipolar())) * air * 0.5 * g;
      r[i] += humR * w + this.airR.lp(this.pinkR.process(rng.bipolar())) * air * 0.5 * g;
    }
  }

  reset(): void {
    this.pinkL.reset();
    this.pinkR.reset();
  }
}
