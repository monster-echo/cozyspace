import { Rng } from '../dsp/Rng';
import { Svf } from '../dsp/Filters';
import { SmoothNoise, Poisson, decayCoeff } from '../dsp/Env';
import { GrainPool, ResGrain, ToneGrain, SwishGrain, BellGrain } from '../dsp/Grains';
import { PinkFilter, BrownFilter } from '../dsp/Noise';
import { fastSine } from '../dsp/Tables';
import { Reverb } from '../dsp/Reverb';
import { StereoVoice } from './StereoVoice';

/**
 * 咖啡馆：三段中频带通噪声各自带「音节感」的起伏，叠成远处的人声低语；
 * 偶尔一声杯碟轻碰（带混响）或椅子挪动。
 */
export class CafeSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly bands: Svf[] = [];
  private readonly amps: SmoothNoise[] = [];
  private readonly gates: SmoothNoise[] = [];
  private readonly pinkL: PinkFilter = new PinkFilter();
  private readonly pinkR: PinkFilter = new PinkFilter();
  private readonly hissL: Svf;
  private readonly hissR: Svf;
  private readonly clinks: GrainPool<BellGrain>;
  private readonly chairs: GrainPool<SwishGrain>;
  private readonly clinkPoisson: Poisson;
  private readonly chairPoisson: Poisson;
  private readonly reverb: Reverb = new Reverb();
  private readonly ratios: Float32Array = new Float32Array(3);
  private readonly partGains: Float32Array = new Float32Array(3);
  private readonly partT60: Float32Array = new Float32Array(3);
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    const freqs: number[] = [240, 480, 950, 265, 520, 1010];
    const qs: number[] = [2.5, 2.2, 2.0, 2.6, 2.3, 2.1];
    for (let k = 0; k < 6; k++) {
      const band: Svf = new Svf(sampleRate);
      band.set(freqs[k], qs[k]);
      this.bands.push(band);
      const amp: SmoothNoise = new SmoothNoise(this.rng, 0.6);
      amp.setRange(0.2, 1, 0.5);
      amp.setRates(160, 0.25, sampleRate);
      this.amps.push(amp);
      const gate: SmoothNoise = new SmoothNoise(this.rng, 0.5);
      gate.setRange(0, 1, 0.7);
      // 25 ms 时间常数 + 90 ms 换目标：近似说话的音节节奏
      gate.setRates(25, 0.09, sampleRate);
      this.gates.push(gate);
    }
    this.hissL = new Svf(sampleRate);
    this.hissR = new Svf(sampleRate);
    this.hissL.set(3500, 0.5);
    this.hissR.set(3500, 0.5);
    this.clinks = new GrainPool<BellGrain>(4, (): BellGrain => new BellGrain());
    this.chairs = new GrainPool<SwishGrain>(2, (): SwishGrain => new SwishGrain(this.rng, sampleRate));
    this.clinkPoisson = new Poisson(this.rng);
    this.chairPoisson = new Poisson(this.rng);
    this.clinkPoisson.setRate(0.08, sampleRate);
    this.chairPoisson.setRate(0.03, sampleRate);
    this.reverb.setDecay(0.9);
    this.ratios[0] = 1;
    this.ratios[1] = 2.76;
    this.ratios[2] = 5.4;
    this.partGains[0] = 1;
    this.partGains[1] = 0.5;
    this.partGains[2] = 0.2;
    this.partT60[0] = 0.5;
    this.partT60[1] = 0.3;
    this.partT60[2] = 0.15;
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      const pl: number = this.pinkL.process(rng.bipolar());
      const pr: number = this.pinkR.process(rng.bipolar());
      let ml: number = 0;
      let mr: number = 0;
      for (let k = 0; k < 3; k++) {
        ml += this.bands[k].bp(pl) * this.amps[k].step() * (0.35 + 0.65 * this.gates[k].step());
        mr += this.bands[k + 3].bp(pr) * this.amps[k + 3].step() * (0.35 + 0.65 * this.gates[k + 3].step());
      }
      ml *= 1.3 * g;
      mr *= 1.3 * g;
      this.reverb.process((ml + mr) * 0.25);
      l[i] += ml + this.hissL.bp(rng.bipolar()) * 0.04 * g + this.reverb.outL * 0.3;
      r[i] += mr + this.hissR.bp(rng.bipolar()) * 0.04 * g + this.reverb.outR * 0.3;
      if (this.clinkPoisson.fire()) {
        const c: BellGrain | null = this.clinks.spawn();
        if (c) {
          c.trigger(rng.range(1800, 3400), this.ratios, this.partGains, this.partT60,
            0.03 * g * rng.expLevel(), rng.bipolar() * 0.9, fs);
        }
      }
      if (this.chairPoisson.fire()) {
        const s: SwishGrain | null = this.chairs.spawn();
        if (s) {
          s.trigger(180, 500, 220, 1.2, 320, 0.035 * g * rng.expLevel(), rng.bipolar() * 0.7, 1.4, -0.6, fs);
        }
      }
    }
    this.clinks.render(l, r, n);
    this.chairs.render(l, r, n);
  }

  reset(): void {
    this.pinkL.reset();
    this.pinkR.reset();
    this.reverb.clear();
  }
}

/** 老挂钟：一秒一格的滴答，交替高低；每次落格前有极轻的擒纵轮转动。 */
export class ClockSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly ticks: GrainPool<ResGrain>;
  private readonly pings: GrainPool<ToneGrain>;
  private readonly whirrs: GrainPool<SwishGrain>;
  private readonly room: Svf;
  private readonly pink: PinkFilter = new PinkFilter();
  private countdown: number;
  private high: boolean = true;
  private readonly whirrAt: number;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.ticks = new GrainPool<ResGrain>(2, (): ResGrain => new ResGrain(this.rng));
    this.pings = new GrainPool<ToneGrain>(2, (): ToneGrain => new ToneGrain(sampleRate));
    this.whirrs = new GrainPool<SwishGrain>(1, (): SwishGrain => new SwishGrain(this.rng, sampleRate));
    this.room = new Svf(sampleRate);
    this.room.set(600, 0.7);
    this.countdown = sampleRate;
    this.whirrAt = Math.round(sampleRate * 0.06);
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      this.countdown -= 1;
      if (this.countdown === this.whirrAt) {
        const w: SwishGrain | null = this.whirrs.spawn();
        if (w) {
          w.trigger(2200, 3000, 2400, 4, 50, 0.02 * g, 0.15, 1.2, 0, fs);
        }
      } else if (this.countdown <= 0) {
        this.countdown += fs;
        const pan: number = this.high ? -0.25 : 0.25;
        const t: ResGrain | null = this.ticks.spawn();
        if (t) {
          if (this.high) {
            t.trigger(4200, 7, 0.3, 1.0, 0.2 * g, pan, fs);
          } else {
            t.trigger(3100, 10, 0.35, 1.0, 0.18 * g, pan, fs);
          }
        }
        const p: ToneGrain | null = this.pings.spawn();
        if (p) {
          if (this.high) {
            p.trigger(1400, 900, 2, 0.5, 3, 12, 0.07 * g, pan, null, 0, 0, 0, 0, 0, 0.6);
          } else {
            p.trigger(1100, 700, 2, 0.5, 3, 12, 0.07 * g, pan, null, 0, 0, 0, 0, 0, 0.6);
          }
        }
        this.high = !this.high;
      }
      const room: number = this.room.lp(this.pink.process(rng.bipolar())) * 0.035 * g;
      l[i] += room;
      r[i] += room;
    }
    this.ticks.render(l, r, n);
    this.pings.render(l, r, n);
    this.whirrs.render(l, r, n);
  }

  reset(): void {
    this.countdown = this.sampleRate;
    this.pink.reset();
  }
}

/**
 * 绿皮火车：每 0.92 秒一组「哐当 — 哐当」（两节车轨接缝），配铁轨低频轰鸣与窗外的风；
 * 每隔半分钟到一分钟，远处一声柔和的长鸣。
 */
export class TrainSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly cycleLen: number;
  private readonly secondAt: number;
  private cyclePos: number = 0;
  private env: number = 0;
  private readonly envMul: number;
  private hornWait: number;
  private readonly thumps: GrainPool<ToneGrain>;
  private readonly clicks: GrainPool<ResGrain>;
  private readonly scrapes: GrainPool<SwishGrain>;
  private readonly horns: GrainPool<ToneGrain>;
  private readonly rumble: Svf;
  private readonly rumbleHp: Svf;
  private readonly mid: Svf;
  private readonly wind: Svf;
  private readonly brown: BrownFilter = new BrownFilter();
  private readonly pink: PinkFilter = new PinkFilter();
  private readonly windWander: SmoothNoise;
  private readonly reverb: Reverb = new Reverb();
  private tick: number = 0;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.cycleLen = Math.round(sampleRate * 0.92);
    this.secondAt = Math.round(sampleRate * 0.145);
    this.envMul = decayCoeff(300, sampleRate);
    this.hornWait = sampleRate * 18;
    this.thumps = new GrainPool<ToneGrain>(4, (): ToneGrain => new ToneGrain(sampleRate));
    this.clicks = new GrainPool<ResGrain>(4, (): ResGrain => new ResGrain(this.rng));
    this.scrapes = new GrainPool<SwishGrain>(4, (): SwishGrain => new SwishGrain(this.rng, sampleRate));
    this.horns = new GrainPool<ToneGrain>(2, (): ToneGrain => new ToneGrain(sampleRate));
    this.rumble = new Svf(sampleRate);
    this.rumbleHp = new Svf(sampleRate);
    this.mid = new Svf(sampleRate);
    this.wind = new Svf(sampleRate);
    this.rumble.set(160, 0.7);
    this.rumbleHp.set(40, 0.7);
    this.mid.set(320, 0.8);
    this.windWander = new SmoothNoise(this.rng, 0.5);
    this.windWander.setRange(0, 1, 0.5);
    this.windWander.setRates(900, 2, sampleRate);
    this.reverb.setDecay(1.6);
  }

  private clack(pan: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    const t: ToneGrain | null = this.thumps.spawn();
    if (t) {
      t.trigger(rng.range(140, 160), 55, 20, 0.5, 35, 140, 0.5 * g, pan, null, 0.5, 0, 0, 0, 0, 0.3);
    }
    const c: ResGrain | null = this.clicks.spawn();
    if (c) {
      c.trigger(2800, 10, 1.0, 0.6, 0.18 * g, pan, fs);
    }
    const s: SwishGrain | null = this.scrapes.spawn();
    if (s) {
      s.trigger(400, 1800, 300, 0.8, 90, 0.12 * g, pan, 1.2, -0.3, fs);
    }
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      this.cyclePos += 1;
      if (this.cyclePos >= this.cycleLen) {
        this.cyclePos = 0;
        this.clack(-0.4);
        this.env = 1;
      } else if (this.cyclePos === this.secondAt) {
        this.clack(0.4);
        this.env = Math.max(this.env, 0.85);
      }
      this.env *= this.envMul;
      this.hornWait -= 1;
      if (this.hornWait <= 0) {
        this.hornWait = fs * rng.range(25, 60);
        const h1: ToneGrain | null = this.horns.spawn();
        if (h1) {
          h1.trigger(311, 309, 200, 120, 900, 1300, 0.05 * g, -0.2, null, 0.25, 0, 0, 0, 0, 0.35);
        }
        const h2: ToneGrain | null = this.horns.spawn();
        if (h2) {
          h2.trigger(370, 368, 200, 120, 900, 1300, 0.05 * g, 0.2, null, 0.25, 0, 0, 0, 0, 0.35);
        }
      }
      if ((this.tick++ & 15) === 0) {
        this.wind.set(500 + 400 * this.windWander.step(), 3);
      }
      this.rumble.lp(this.brown.process(rng.bipolar()));
      const rum: number = this.rumbleHp.hp(this.rumble.low) * (0.55 + 0.45 * this.env) * g;
      const v: number = rum + this.mid.bp(this.pink.process(rng.bipolar())) * 0.2 * g
        + this.wind.bp(this.pink.process(rng.bipolar())) * 0.07 * g;
      l[i] += v;
      r[i] += v;
    }
    this.thumps.render(l, r, n);
    this.clicks.render(l, r, n);
    this.scrapes.render(l, r, n);
    this.horns.render(l, r, n);
  }

  reset(): void {
    this.brown.reset();
    this.pink.reset();
  }
}

/** 键盘声：一阵一阵的敲字（每阵 6~22 下），空格与回车的闷响更重。 */
export class KeyboardSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly clicks: GrainPool<ResGrain>;
  private readonly thocks: GrainPool<ToneGrain>;
  private hold: number;
  private remaining: number = 0;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.clicks = new GrainPool<ResGrain>(6, (): ResGrain => new ResGrain(this.rng));
    this.thocks = new GrainPool<ToneGrain>(6, (): ToneGrain => new ToneGrain(sampleRate));
    this.hold = sampleRate * 1.5;
  }

  private press(): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    const pan: number = rng.bipolar() * 0.35;
    const level: number = rng.expLevel();
    const c: ResGrain | null = this.clicks.spawn();
    if (c) {
      c.trigger(rng.range(2400, 4600), rng.range(6, 16), 0.3, 0.9, 0.17 * g * level, pan, fs);
    }
    const t: ToneGrain | null = this.thocks.spawn();
    if (t) {
      if (rng.chance(0.12)) {
        t.trigger(160, 95, 8, 1, 22, 90, 0.24 * g * level, pan, null, 0.4, 0, 0, 0, 0, 0.25);
      } else {
        t.trigger(rng.range(180, 210), rng.range(110, 130), 4, 0.3, 9, 40, 0.13 * g * level, pan, null, 0.4, 0, 0, 0, 0, 0.25);
      }
    }
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const fs: number = this.sampleRate;
    for (let i = 0; i < n; i++) {
      this.hold -= 1;
      if (this.hold <= 0) {
        if (this.remaining > 0) {
          this.press();
          this.remaining -= 1;
          this.hold = fs / this.rng.range(5, 9);
        } else {
          this.remaining = Math.floor(this.rng.range(6, 22));
          this.hold = fs * this.rng.range(1.2, 4.5);
        }
      }
    }
    this.clicks.render(l, r, n);
    this.thocks.render(l, r, n);
  }

  reset(): void {
    this.hold = this.sampleRate * 1.5;
    this.remaining = 0;
  }
}

/** 翻书声：每 3~9 秒翻一页，先一个轻轻的起页，再是一段由低到高再落下的纸声，末尾带几粒细碎的纸响。 */
export class PageSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly flicks: GrainPool<ResGrain>;
  private readonly swishes: GrainPool<SwishGrain>;
  private readonly rustles: GrainPool<ResGrain>;
  private readonly rustlePoisson: Poisson;
  private readonly bed: Svf;
  private readonly pink: PinkFilter = new PinkFilter();
  private hold: number;
  private settle: number = 0;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.flicks = new GrainPool<ResGrain>(2, (): ResGrain => new ResGrain(this.rng));
    this.swishes = new GrainPool<SwishGrain>(2, (): SwishGrain => new SwishGrain(this.rng, sampleRate));
    this.rustles = new GrainPool<ResGrain>(8, (): ResGrain => new ResGrain(this.rng));
    this.rustlePoisson = new Poisson(this.rng);
    this.rustlePoisson.setRate(30, sampleRate);
    this.bed = new Svf(sampleRate);
    this.bed.set(1200, 1.2);
    this.hold = sampleRate * 2;
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      this.hold -= 1;
      if (this.hold <= 0) {
        this.hold = fs * rng.range(3, 9);
        this.settle = fs * 0.5;
        const f: ResGrain | null = this.flicks.spawn();
        if (f) {
          f.trigger(3200, 12, 0.4, 0.7, 0.16 * g, rng.bipolar() * 0.3, fs);
        }
        const s: SwishGrain | null = this.swishes.spawn();
        if (s) {
          s.trigger(900, 4200 * rng.range(0.8, 1.2), 700, 1.1, rng.range(260, 460),
            0.8 * g, rng.bipolar() * 0.3, 1.6, 0, fs);
        }
      }
      if (this.settle > 0) {
        this.settle -= 1;
        if (this.rustlePoisson.fire()) {
          const c: ResGrain | null = this.rustles.spawn();
          if (c) {
            c.trigger(rng.range(2500, 6000), rng.range(4, 10), 0.2, 0.6, 0.04 * g, rng.bipolar() * 0.3, fs);
          }
        }
      }
      l[i] += this.bed.bp(this.pink.process(rng.bipolar())) * 0.01 * g;
    }
    this.flicks.render(l, r, n);
    this.swishes.render(l, r, n);
    this.rustles.render(l, r, n);
  }

  reset(): void {
    this.hold = this.sampleRate * 2;
    this.settle = 0;
    this.pink.reset();
  }
}

/** 电风扇：电机嗡鸣 + 叶片的呼呼转动 + 一层气流噪声，整体带缓慢的转速起伏。 */
export class FanSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly airL: Svf;
  private readonly airR: Svf;
  private readonly bodyL: Svf;
  private readonly bodyR: Svf;
  private readonly pinkL: PinkFilter = new PinkFilter();
  private readonly pinkR: PinkFilter = new PinkFilter();
  private readonly brownL: BrownFilter = new BrownFilter();
  private readonly brownR: BrownFilter = new BrownFilter();
  private p52: number = 0;
  private p104: number = 0;
  private p156: number = 0;
  private p208: number = 0;
  private pWhirrL: number = 0;
  private pWhirrR: number = 0;
  private pTrem: number = 0;
  private pBlade: number = 0;
  private pPass: number = 0;
  private readonly i52: number;
  private readonly i104: number;
  private readonly i156: number;
  private readonly i208: number;
  private readonly iWhirrL: number;
  private readonly iWhirrR: number;
  private readonly iTrem: number;
  private readonly iBlade: number;
  private readonly iPass: number;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.gain = gain;
    this.i52 = 52 / sampleRate;
    this.i104 = 104 / sampleRate;
    this.i156 = 156 / sampleRate;
    this.i208 = 208 / sampleRate;
    this.iWhirrL = 1180 / sampleRate;
    this.iWhirrR = 1186 / sampleRate;
    this.iTrem = 4.3 / sampleRate;
    this.iBlade = 1.3 / sampleRate;
    this.iPass = 7.5 / sampleRate;
    this.airL = new Svf(sampleRate);
    this.airR = new Svf(sampleRate);
    this.bodyL = new Svf(sampleRate);
    this.bodyR = new Svf(sampleRate);
    this.airL.set(700, 0.6);
    this.airR.set(700, 0.6);
    this.bodyL.set(180, 0.8);
    this.bodyR.set(180, 0.8);
  }

  private wrap(phase: number): number {
    return phase >= 1 ? phase - 1 : phase;
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      this.p52 = this.wrap(this.p52 + this.i52);
      this.p104 = this.wrap(this.p104 + this.i104);
      this.p156 = this.wrap(this.p156 + this.i156);
      this.p208 = this.wrap(this.p208 + this.i208);
      this.pWhirrL = this.wrap(this.pWhirrL + this.iWhirrL);
      this.pWhirrR = this.wrap(this.pWhirrR + this.iWhirrR);
      this.pTrem = this.wrap(this.pTrem + this.iTrem);
      this.pBlade = this.wrap(this.pBlade + this.iBlade);
      this.pPass = this.wrap(this.pPass + this.iPass);
      const hum: number = (fastSine(this.p52) * 0.35 + fastSine(this.p104) * 0.18
        + fastSine(this.p156) * 0.07 + fastSine(this.p208) * 0.03) * (1 - 0.08 * (0.5 + 0.5 * fastSine(this.pTrem)));
      const blade: number = 0.75 + 0.25 * fastSine(this.pBlade);
      const whirr: number = 0.02 * (1 + 0.5 * (0.5 + 0.5 * fastSine(this.pPass)));
      l[i] += (hum + fastSine(this.pWhirrL) * whirr
        + (this.airL.lp(this.pinkL.process(rng.bipolar())) * 0.5 + this.bodyL.bp(this.brownL.process(rng.bipolar())) * 0.3) * blade) * g;
      r[i] += (hum + fastSine(this.pWhirrR) * whirr
        + (this.airR.lp(this.pinkR.process(rng.bipolar())) * 0.5 + this.bodyR.bp(this.brownR.process(rng.bipolar())) * 0.3) * blade) * g;
    }
  }

  reset(): void {
    this.pinkL.reset();
    this.pinkR.reset();
    this.brownL.reset();
    this.brownR.reset();
  }
}

/** 水族箱：柔和的水底底噪 + 水泵嗡鸣，每隔一会儿升起一串气泡。 */
export class AquariumSound extends StereoVoice {
  private readonly rng: Rng;
  private readonly sampleRate: number;
  private readonly bedL: Svf;
  private readonly bedR: Svf;
  private readonly slow: SmoothNoise;
  private readonly pinkL: PinkFilter = new PinkFilter();
  private readonly pinkR: PinkFilter = new PinkFilter();
  private readonly bubbles: GrainPool<ToneGrain>;
  private readonly bubblePoisson: Poisson;
  private p96: number = 0;
  private p192: number = 0;
  private pAm: number = 0;
  private trainLeft: number = 0;
  private trainGap: number = 0;
  private baseFreq: number = 300;
  private readonly gain: number;

  constructor(seed: number, gain: number, sampleRate: number) {
    super();
    this.rng = new Rng(seed);
    this.sampleRate = sampleRate;
    this.gain = gain;
    this.bedL = new Svf(sampleRate);
    this.bedR = new Svf(sampleRate);
    this.bedL.set(520, 0.7);
    this.bedR.set(520, 0.7);
    this.slow = new SmoothNoise(this.rng, 0.5);
    this.slow.setRange(0, 1, 0.4);
    this.slow.setRates(2500, 6, sampleRate);
    this.bubbles = new GrainPool<ToneGrain>(6, (): ToneGrain => new ToneGrain(sampleRate));
    this.bubblePoisson = new Poisson(this.rng);
    this.bubblePoisson.setRate(1.2, sampleRate);
  }

  private wrap(phase: number, inc: number): number {
    phase += inc;
    return phase >= 1 ? phase - 1 : phase;
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const rng: Rng = this.rng;
    const fs: number = this.sampleRate;
    const g: number = this.gain;
    for (let i = 0; i < n; i++) {
      this.p96 = this.wrap(this.p96, 96 / fs);
      this.p192 = this.wrap(this.p192, 192 / fs);
      this.pAm = this.wrap(this.pAm, 0.3 / fs);
      const pump: number = (fastSine(this.p96) * 0.05 + fastSine(this.p192) * 0.02) * (1 - 0.3 * (0.5 + 0.5 * fastSine(this.pAm)));
      const bed: number = (0.8 + 0.2 * this.slow.step()) * 0.5 * g;
      l[i] += this.bedL.lp(this.pinkL.process(rng.bipolar())) * bed + pump * g;
      r[i] += this.bedR.lp(this.pinkR.process(rng.bipolar())) * bed + pump * g;
      if (this.trainLeft > 0) {
        this.trainGap -= 1;
        if (this.trainGap <= 0) {
          this.trainGap = fs * rng.range(0.045, 0.08);
          this.trainLeft -= 1;
          const b: ToneGrain | null = this.bubbles.spawn();
          if (b) {
            b.trigger(this.baseFreq, this.baseFreq * 2.6, 25, 2, 18, 70,
              0.06 * g * rng.expLevel(), rng.bipolar() * 0.7, null, 0, 0, 0, 0, 0, 0.7);
          }
        }
      } else if (this.bubblePoisson.fire()) {
        this.trainLeft = Math.floor(rng.range(2, 6));
        this.trainGap = 0;
        this.baseFreq = rng.range(220, 380);
      }
    }
    this.bubbles.render(l, r, n);
  }

  reset(): void {
    this.pinkL.reset();
    this.pinkR.reset();
  }
}
