import { Rng } from '../dsp/Rng';
import { Biquad, warmSat } from '../dsp/Filters';
import { clamp } from '../dsp/Env';
import { fastSine } from '../dsp/Tables';
import { Reverb } from '../dsp/Reverb';
import { StereoVoice } from '../sounds/StereoVoice';
import { EpNote, BassNote, BellNote, PluckNote, VoicePool } from './Instruments';
import { DrumKit, Vinyl, TapeWobble, PadChord } from './Kit';

/** 一个 Lofi 电台的全部「乐手设定」。所有电台共用同一套合成器，只换参数。 */
export interface LofiStyle {
  id: string;
  bpm: number;
  /** 0.5 = 直拍，0.62 = 明显摇摆（16 分音符奇数位延后） */
  swing: number;
  /** 调式根音 MIDI（低八区），48 = C3 */
  root: number;
  /** 0 大调 / 1 多利亚 / 2 自然小调 */
  mode: number;
  /** 每个进行是 4 个「级数」（1~7），每级 1 小节 */
  progressions: number[][];
  /** 电钢伴奏型：0 切分和弦 / 1 琶音 / 2 稀疏长和弦 */
  comp: number;
  /** 鼓组：0 无 / 1 软鼓 / 2 刷鼓 */
  drums: number;
  /** 旋律音色：0 电钢 / 1 钟琴 / 2 拨弦 */
  melody: number;
  pad: boolean;
  epLevel: number;
  bassLevel: number;
  drumLevel: number;
  melodyLevel: number;
  padLevel: number;
  /** 黑胶底噪 0~1 */
  crackle: number;
  /** 总线低通截止 Hz：越小越「闷」、越像磁带 */
  tone: number;
  /** 饱和量 0~1 */
  drive: number;
  /** 每个 8 分音符的旋律发音概率 */
  melodyDensity: number;
}

const SCALES: number[][] = [
  [0, 2, 4, 5, 7, 9, 11],
  [0, 2, 3, 5, 7, 9, 10],
  [0, 2, 3, 5, 7, 8, 10]
];

// 大调里几套 lofi 最常用的进行
const MAJOR_ROYAL: number[] = [4, 5, 3, 6];     // IV–V–iii–vi
const MAJOR_DOOWOP: number[] = [1, 6, 4, 5];    // I–vi–IV–V
const MAJOR_II_V: number[] = [2, 5, 1, 6];      // ii–V–I–vi
const MAJOR_FALLING: number[] = [1, 3, 6, 4];   // I–iii–vi–IV
const MAJOR_VI_START: number[] = [6, 4, 1, 5];  // vi–IV–I–V
const DORIAN_A: number[] = [1, 4, 1, 4];
const DORIAN_B: number[] = [1, 4, 5, 4];
const DORIAN_C: number[] = [1, 2, 4, 2];
const MINOR_A: number[] = [1, 6, 3, 7];         // i–VI–III–VII
const MINOR_B: number[] = [1, 4, 6, 5];         // i–iv–VI–V
const MINOR_C: number[] = [1, 7, 6, 7];         // i–VII–VI–VII

/** 15 个电台（免费 3 + Pro 12）的乐手设定；id 与 SoundCatalog.lofi 一一对应。 */
export const LOFI_STYLES: LofiStyle[] = [
  { id: 'lofi_rain_alley', bpm: 78, swing: 0.58, root: 48, mode: 0, progressions: [MAJOR_ROYAL, MAJOR_II_V, MAJOR_FALLING], comp: 0, drums: 1, melody: 0, pad: false, epLevel: 1, bassLevel: 0.9, drumLevel: 0.8, melodyLevel: 0.7, padLevel: 0, crackle: 0.5, tone: 3800, drive: 0.35, melodyDensity: 0.26 },
  { id: 'lofi_bookstore', bpm: 66, swing: 0.6, root: 50, mode: 1, progressions: [DORIAN_A, DORIAN_B], comp: 1, drums: 0, melody: 2, pad: true, epLevel: 0.8, bassLevel: 0.7, drumLevel: 0, melodyLevel: 0.8, padLevel: 0.5, crackle: 0.45, tone: 3200, drive: 0.25, melodyDensity: 0.3 },
  { id: 'lofi_night_mart', bpm: 84, swing: 0.56, root: 45, mode: 0, progressions: [MAJOR_DOOWOP, MAJOR_VI_START, MAJOR_ROYAL], comp: 0, drums: 2, melody: 1, pad: false, epLevel: 1, bassLevel: 0.9, drumLevel: 0.9, melodyLevel: 0.8, padLevel: 0, crackle: 0.35, tone: 5200, drive: 0.3, melodyDensity: 0.34 },
  { id: 'lofi_rooftop', bpm: 80, swing: 0.57, root: 53, mode: 0, progressions: [MAJOR_ROYAL, MAJOR_FALLING, MAJOR_II_V], comp: 0, drums: 1, melody: 0, pad: true, epLevel: 1, bassLevel: 0.85, drumLevel: 0.85, melodyLevel: 0.8, padLevel: 0.35, crackle: 0.3, tone: 4600, drive: 0.3, melodyDensity: 0.3 },
  { id: 'lofi_last_train', bpm: 68, swing: 0.6, root: 43, mode: 2, progressions: [MINOR_A, MINOR_B], comp: 2, drums: 1, melody: 1, pad: true, epLevel: 0.9, bassLevel: 0.9, drumLevel: 0.7, melodyLevel: 0.6, padLevel: 0.5, crackle: 0.5, tone: 3000, drive: 0.3, melodyDensity: 0.2 },
  { id: 'lofi_cafe', bpm: 88, swing: 0.55, root: 51, mode: 0, progressions: [MAJOR_DOOWOP, MAJOR_II_V, MAJOR_VI_START], comp: 0, drums: 1, melody: 1, pad: false, epLevel: 1, bassLevel: 0.95, drumLevel: 1, melodyLevel: 0.8, padLevel: 0, crackle: 0.25, tone: 5000, drive: 0.25, melodyDensity: 0.4 },
  { id: 'lofi_tape_a', bpm: 62, swing: 0.62, root: 46, mode: 0, progressions: [MAJOR_FALLING, MAJOR_ROYAL], comp: 2, drums: 0, melody: 0, pad: true, epLevel: 1, bassLevel: 0.7, drumLevel: 0, melodyLevel: 0.7, padLevel: 0.55, crackle: 0.8, tone: 2600, drive: 0.45, melodyDensity: 0.22 },
  { id: 'lofi_sunday', bpm: 74, swing: 0.58, root: 48, mode: 1, progressions: [DORIAN_A, DORIAN_B], comp: 1, drums: 1, melody: 1, pad: true, epLevel: 0.9, bassLevel: 0.8, drumLevel: 0.8, melodyLevel: 0.8, padLevel: 0.45, crackle: 0.3, tone: 4200, drive: 0.25, melodyDensity: 0.3 },
  { id: 'lofi_window_rain', bpm: 60, swing: 0.6, root: 50, mode: 2, progressions: [MINOR_A, MINOR_C], comp: 2, drums: 0, melody: 1, pad: true, epLevel: 0.9, bassLevel: 0.7, drumLevel: 0, melodyLevel: 0.7, padLevel: 0.6, crackle: 0.4, tone: 2800, drive: 0.2, melodyDensity: 0.18 },
  { id: 'lofi_record_shop', bpm: 76, swing: 0.64, root: 52, mode: 0, progressions: [MAJOR_II_V, MAJOR_ROYAL, MAJOR_VI_START], comp: 0, drums: 2, melody: 2, pad: false, epLevel: 1, bassLevel: 0.9, drumLevel: 0.9, melodyLevel: 0.8, padLevel: 0, crackle: 0.7, tone: 3400, drive: 0.4, melodyDensity: 0.3 },
  { id: 'lofi_afternoon', bpm: 72, swing: 0.6, root: 49, mode: 1, progressions: [DORIAN_A, DORIAN_C], comp: 1, drums: 1, melody: 0, pad: true, epLevel: 0.9, bassLevel: 0.8, drumLevel: 0.75, melodyLevel: 0.7, padLevel: 0.45, crackle: 0.35, tone: 3600, drive: 0.3, melodyDensity: 0.26 },
  { id: 'lofi_may_wind', bpm: 86, swing: 0.54, root: 55, mode: 0, progressions: [MAJOR_FALLING, MAJOR_VI_START, MAJOR_DOOWOP], comp: 1, drums: 1, melody: 1, pad: false, epLevel: 0.9, bassLevel: 0.85, drumLevel: 0.9, melodyLevel: 0.85, padLevel: 0, crackle: 0.2, tone: 5200, drive: 0.2, melodyDensity: 0.42 },
  { id: 'lofi_warm_milk', bpm: 56, swing: 0.6, root: 51, mode: 0, progressions: [MAJOR_ROYAL, MAJOR_FALLING], comp: 2, drums: 0, melody: 0, pad: true, epLevel: 0.9, bassLevel: 0.7, drumLevel: 0, melodyLevel: 0.7, padLevel: 0.6, crackle: 0.35, tone: 2500, drive: 0.2, melodyDensity: 0.16 },
  { id: 'lofi_slow_world', bpm: 64, swing: 0.58, root: 44, mode: 1, progressions: [DORIAN_C, DORIAN_B], comp: 2, drums: 0, melody: 1, pad: true, epLevel: 0.85, bassLevel: 0.75, drumLevel: 0, melodyLevel: 0.7, padLevel: 0.55, crackle: 0.4, tone: 3000, drive: 0.25, melodyDensity: 0.2 },
  { id: 'lofi_paper_stars', bpm: 70, swing: 0.6, root: 47, mode: 1, progressions: [DORIAN_A, DORIAN_C], comp: 2, drums: 0, melody: 1, pad: true, epLevel: 0.8, bassLevel: 0.7, drumLevel: 0, melodyLevel: 0.85, padLevel: 0.6, crackle: 0.3, tone: 3100, drive: 0.2, melodyDensity: 0.22 }
];

/** 音阶的第 degree 级（0 起，可跨八度）相对根音的半音数。 */
function scaleSemi(mode: number, degree: number): number {
  const scale: number[] = SCALES[mode];
  const oct: number = Math.floor(degree / 7);
  const idx: number = degree - oct * 7;
  return scale[idx] + 12 * oct;
}

/** 第 degree 级（1 起）上的七和弦：4 个相对根音的半音数。 */
function chordSemis(mode: number, degree: number): number[] {
  const d: number = degree - 1;
  return [scaleSemi(mode, d), scaleSemi(mode, d + 2), scaleSemi(mode, d + 4), scaleSemi(mode, d + 6)];
}

/**
 * Lofi 生成式电台：在给定的调式与和弦进行上即兴的电钢、贝斯、鼓、旋律与铺底，
 * 外加黑胶底噪、磁带抖动和混响。没有循环点，永远不会重复。
 */
export class LofiStation extends StereoVoice {
  private readonly rng: Rng;
  private readonly fs: number;
  private readonly style: LofiStyle;
  private readonly gain: number;
  private readonly epsL: VoicePool<EpNote>;
  private readonly epsR: VoicePool<EpNote>;
  private readonly bass: VoicePool<BassNote>;
  private readonly melEps: VoicePool<EpNote>;
  private readonly bells: VoicePool<BellNote>;
  private readonly plucks: VoicePool<PluckNote>;
  private readonly drums: DrumKit;
  private readonly vinyl: Vinyl;
  private readonly wobbleL: TapeWobble;
  private readonly wobbleR: TapeWobble;
  private readonly pad: PadChord;
  private readonly reverb: Reverb = new Reverb();
  private readonly busLpL: Biquad;
  private readonly busLpR: Biquad;
  private readonly busHpL: Biquad;
  private readonly busHpR: Biquad;
  // 待发音队列：电钢的和弦按弦序错开几十毫秒
  private pendDelay: number[] = [];
  private pendMidi: number[] = [];
  private pendVel: number[] = [];
  private pendSide: number[] = [];
  // 音序器
  private samplesToNext: number = 0;
  private step: number = 0;
  private bar: number = 0;
  private prog: number[] = LOFI_STYLES[0].progressions[0];
  private chord: number[] = [60, 64, 67, 71];
  private prevTop: number = 76;
  private melIdx: number = 4;
  private melHold: number = 0;
  private arpDir: number = 1;
  private tremPhase: number = 0;
  private readonly tremInc: number;
  private readonly stepSamples: number;
  private bassMidi: number = 36;
  private arpIdx: number = 0;

  constructor(id: string, gain: number, sampleRate: number) {
    super();
    let style: LofiStyle = LOFI_STYLES[0];
    for (let i = 0; i < LOFI_STYLES.length; i++) {
      if (LOFI_STYLES[i].id === id) {
        style = LOFI_STYLES[i];
      }
    }
    this.style = style;
    this.gain = gain;
    this.fs = sampleRate;
    this.rng = new Rng(7000 + style.root * 13 + style.bpm);
    this.epsL = new VoicePool<EpNote>(4, (): EpNote => new EpNote(sampleRate));
    this.epsR = new VoicePool<EpNote>(4, (): EpNote => new EpNote(sampleRate));
    this.bass = new VoicePool<BassNote>(2, (): BassNote => new BassNote(sampleRate));
    this.melEps = new VoicePool<EpNote>(4, (): EpNote => new EpNote(sampleRate));
    this.bells = new VoicePool<BellNote>(6, (): BellNote => new BellNote(sampleRate));
    this.plucks = new VoicePool<PluckNote>(6, (): PluckNote => new PluckNote(sampleRate, this.rng));
    this.drums = new DrumKit(sampleRate, this.rng, style.drums === 2);
    this.vinyl = new Vinyl(sampleRate, this.rng);
    this.vinyl.setCrackle(style.crackle);
    this.wobbleL = new TapeWobble(sampleRate);
    this.wobbleR = new TapeWobble(sampleRate);
    this.pad = new PadChord(sampleRate);
    this.pad.setLevel(style.pad ? style.padLevel : 0);
    this.reverb.setDecay(1.7);
    this.busLpL = new Biquad(sampleRate);
    this.busLpR = new Biquad(sampleRate);
    this.busHpL = new Biquad(sampleRate);
    this.busHpR = new Biquad(sampleRate);
    this.busLpL.lowpass(style.tone, 0.7);
    this.busLpR.lowpass(style.tone, 0.7);
    this.busHpL.highpass(35, 0.7);
    this.busHpR.highpass(35, 0.7);
    this.tremInc = 4.2 / sampleRate;
    this.stepSamples = 60 / style.bpm / 4 * sampleRate;
    this.prog = style.progressions[0];
  }

  /** 把和弦的 4 个音排成离上一个和弦最近的排列（就近连接），返回升序 MIDI。 */
  private voiceChord(semis: number[]): number[] {
    const pcs: number[] = [];
    for (let i = 0; i < semis.length; i++) {
      pcs.push(((semis[i] % 12) + 12) % 12);
    }
    pcs.sort((a: number, b: number): number => a - b);
    let best: number[] = [];
    let bestDist: number = 1e9;
    // 4 种转位：每次把最低音抬一个八度
    let notes: number[] = [];
    for (let i = 0; i < pcs.length; i++) {
      notes.push(this.style.root + 12 + pcs[i]);
    }
    for (let inv = 0; inv < pcs.length; inv++) {
      const top: number = notes[notes.length - 1];
      const dist: number = Math.abs(top - this.prevTop);
      // 转位后最低音若掉出中音区就不再考虑
      if (dist < bestDist && notes[0] >= 55) {
        bestDist = dist;
        best = notes.slice();
      }
      // 下一种转位：把最低音抬一个八度，序列仍然升序
      const lowest: number = notes[0];
      notes = notes.slice(1);
      notes.push(lowest + 12);
    }
    if (best.length === 0) {
      best = [60, 64, 67, 71];
    }
    this.prevTop = best[best.length - 1];
    return best;
  }

  private schedule(delaySamples: number, midi: number, vel: number, side: number): void {
    this.pendDelay.push(delaySamples);
    this.pendMidi.push(midi);
    this.pendVel.push(vel);
    this.pendSide.push(side);
  }

  /** 旋律音池：调式内的一串音，音区比电钢高。 */
  private melodyNote(): number {
    const style: LofiStyle = this.style;
    const span: number = style.melody === 2 ? 10 : 9;
    const base: number = style.melody === 2 ? 12 : 24;
    const move: number = Math.floor(this.rng.range(0, 5)) - 2;
    this.melIdx = clamp(this.melIdx + move, 0, span);
    let degree: number = this.melIdx;
    // 落在强拍上时，多半贴到和弦音上，听感更稳
    if ((this.step === 0 || this.step === 8) && this.rng.chance(0.55)) {
      for (let k = 0; k <= 3; k++) {
        const up: number = clamp(this.melIdx + k, 0, span);
        const down: number = clamp(this.melIdx - k, 0, span);
        if (this.isChordTone(style.root + base + scaleSemi(style.mode, up))) {
          degree = up;
          break;
        }
        if (this.isChordTone(style.root + base + scaleSemi(style.mode, down))) {
          degree = down;
          break;
        }
      }
      this.melIdx = degree;
    }
    return style.root + base + scaleSemi(style.mode, degree);
  }

  private isChordTone(midi: number): boolean {
    const pc: number = ((midi - this.style.root) % 12 + 12) % 12;
    for (let i = 0; i < this.chord.length; i++) {
      if (((this.chord[i] - this.style.root) % 12 + 12) % 12 === pc) {
        return true;
      }
    }
    return false;
  }

  /** 每到一个 16 分音符的位置调用一次：在这里决定所有乐器此刻要不要出声。 */
  private fireStep(): void {
    const style: LofiStyle = this.style;
    const rng: Rng = this.rng;
    const fs: number = this.fs;
    const s: number = this.step;
    const bar: number = this.bar;
    if (s === 0) {
      // 小节线：换和弦；每 8 小节可能换一条进行
      if (bar % 8 === 0 && rng.chance(0.5)) {
        const list: number[][] = style.progressions;
        this.prog = list[Math.floor(rng.range(0, list.length))];
      }
      const degree: number = this.prog[bar % 4];
      this.chord = this.voiceChord(chordSemis(style.mode, degree));
      const rootPc: number = ((style.root + scaleSemi(style.mode, degree - 1)) % 12 + 12) % 12;
      this.bassMidi = 36 + rootPc;
      if (style.pad) {
        this.pad.trigger(this.chord, 0.6);
      }
    }
    // ---- 鼓 ----
    if (style.drums > 0) {
      const fill: boolean = bar % 8 === 7;
      if (s === 0) {
        this.drums.kick(0.95);
      } else if (s === 10) {
        if (rng.chance(0.7)) {
          this.drums.kick(0.8);
        }
      } else if (s === 7) {
        if (rng.chance(0.25)) {
          this.drums.kick(0.6);
        }
      } else if (s === 14) {
        if (rng.chance(0.15)) {
          this.drums.kick(0.65);
        }
      }
      if (fill && s >= 13) {
        this.drums.snare(0.3 + 0.1 * (s - 13));
      } else if (s === 4 || s === 12) {
        this.drums.snare(0.72 + rng.range(-0.08, 0.08));
      }
      if (s % 2 === 0) {
        if (rng.chance(0.9)) {
          this.drums.hat(0.5 + rng.range(-0.12, 0.12), false);
        }
      } else if (rng.chance(0.18)) {
        this.drums.hat(0.28, false);
      } else if (s === 14 && rng.chance(0.3)) {
        this.drums.hat(0.45, true);
      }
    }
    // ---- 贝斯 ----
    if (s === 0) {
      this.bass.spawn().noteOn(this.bassMidi, 0.9, 1600);
    } else if (s === 10 && rng.chance(0.6)) {
      const fifth: boolean = rng.chance(0.4);
      this.bass.spawn().noteOn(this.bassMidi + (fifth ? 7 : 0), 0.7, 500);
    } else if (s === 7 && rng.chance(0.3)) {
      this.bass.spawn().noteOn(this.bassMidi + 7, 0.6, 400);
    } else if (s === 14 && rng.chance(0.25)) {
      this.bass.spawn().noteOn(this.bassMidi + 12, 0.5, 350);
    }
    // ---- 电钢伴奏 ----
    const strum: number = fs * rng.range(0.012, 0.026);
    if (style.comp === 0) {
      let hit: boolean = false;
      let vel: number = 0;
      if (s === 0) {
        hit = true;
        vel = 0.8;
      } else if (s === 6 || s === 7) {
        hit = rng.chance(0.6);
        vel = 0.6;
      } else if (s === 10) {
        hit = rng.chance(0.5);
        vel = 0.55;
      } else if (s === 13) {
        hit = rng.chance(0.2);
        vel = 0.4;
      }
      if (hit) {
        this.epsL.allOff();
        this.epsR.allOff();
        const down: boolean = rng.chance(0.5);
        for (let k = 0; k < this.chord.length; k++) {
          const idx: number = down ? this.chord.length - 1 - k : k;
          this.schedule(k * strum, this.chord[idx], vel, k % 2);
        }
      }
    } else if (style.comp === 1) {
      if (s % 2 === 0 && (s % 4 !== 0 || rng.chance(0.85))) {
        this.arpIdx = (this.arpIdx + this.arpDir + this.chord.length) % this.chord.length;
        if (this.arpIdx === 0 || this.arpIdx === this.chord.length - 1) {
          this.arpDir = -this.arpDir;
        }
        this.schedule(0, this.chord[this.arpIdx], 0.5 + rng.range(0, 0.12), this.arpIdx % 2);
      }
    } else if (s === 0 && rng.chance(0.9)) {
      for (let k = 0; k < this.chord.length; k++) {
        this.schedule(k * fs * 0.008, this.chord[k], 0.7, k % 2);
      }
    } else if (s === 12 && rng.chance(0.35)) {
      this.schedule(0, this.chord[1], 0.5, 0);
      this.schedule(0, this.chord[2], 0.5, 1);
    } else if (s === 8 && rng.chance(0.2)) {
      this.schedule(0, this.chord[3], 0.45, 1);
    }
    // ---- 旋律：每 4 小节一组乐句，最后一小节多半留白 ----
    if (this.melHold > 0) {
      this.melHold -= 1;
    } else if (bar % 4 !== 3 || rng.chance(0.3)) {
      if (s % 2 === 0 && rng.chance(style.melodyDensity)) {
        const note: number = this.melodyNote();
        const vel: number = rng.range(0.45, 0.7);
        if (style.melody === 0) {
          this.melEps.spawn().noteOn(note, vel);
        } else if (style.melody === 1) {
          this.bells.spawn().noteOn(note, vel);
        } else {
          this.plucks.spawn().noteOn(note, vel);
        }
        this.melHold = Math.floor(rng.range(1, 4));
      }
    }
    this.step = (this.step + 1) % 16;
    if (this.step === 0) {
      this.bar += 1;
    }
  }

  render(l: Float32Array, r: Float32Array, n: number): void {
    const style: LofiStyle = this.style;
    const g: number = this.gain;
    const swingEven: number = this.stepSamples * 2 * style.swing;
    const swingOdd: number = this.stepSamples * 2 * (1 - style.swing);
    const drive: number = 1 + style.drive * 1.6;
    for (let i = 0; i < n; i++) {
      this.samplesToNext -= 1;
      if (this.samplesToNext <= 0) {
        this.fireStep();
        this.samplesToNext += this.step % 2 === 0 ? swingOdd : swingEven;
      }
      // 待发音队列
      for (let k = this.pendDelay.length - 1; k >= 0; k--) {
        this.pendDelay[k] -= 1;
        if (this.pendDelay[k] <= 0) {
          if (this.pendSide[k] === 0) {
            this.epsL.spawn().noteOn(this.pendMidi[k], this.pendVel[k]);
          } else {
            this.epsR.spawn().noteOn(this.pendMidi[k], this.pendVel[k]);
          }
          this.pendDelay.splice(k, 1);
          this.pendMidi.splice(k, 1);
          this.pendVel.splice(k, 1);
          this.pendSide.splice(k, 1);
        }
      }
      // 乐器
      this.tremPhase += this.tremInc;
      if (this.tremPhase >= 1) {
        this.tremPhase -= 1;
      }
      const trem: number = 1 - 0.1 * (0.5 + 0.5 * fastSine(this.tremPhase));
      const epL: number = this.epsL.sum() * style.epLevel * trem;
      const epR: number = this.epsR.sum() * style.epLevel * trem;
      const bass: number = this.bass.sum() * style.bassLevel;
      let mel: number = 0;
      if (style.melody === 0) {
        mel = this.melEps.sum();
      } else if (style.melody === 1) {
        mel = this.bells.sum();
      } else {
        mel = this.plucks.sum();
      }
      mel *= style.melodyLevel;
      const melPan: number = style.melody === 1 ? 0.2 : (style.melody === 2 ? -0.2 : 0);
      this.pad.step();
      this.drums.step();
      this.vinyl.step();
      // 声像：旋律略偏一侧，铺底自带宽度
      const tonalL: number = epL + this.pad.outL + bass * 0.5 + mel * (0.5 - melPan * 0.5);
      const tonalR: number = epR + this.pad.outR + bass * 0.5 + mel * (0.5 + melPan * 0.5);
      const wobL: number = this.wobbleL.process(tonalL);
      const wobR: number = this.wobbleR.process(tonalR);
      this.reverb.process((epL + epR) * 0.2 + mel * 0.5 + (this.drums.outL + this.drums.outR) * 0.06);
      const mixL: number = wobL + this.drums.outL * style.drumLevel + this.vinyl.outL + this.reverb.outL * 0.5;
      const mixR: number = wobR + this.drums.outR * style.drumLevel + this.vinyl.outR + this.reverb.outR * 0.5;
      const busL: number = this.busHpL.process(this.busLpL.process(mixL));
      const busR: number = this.busHpR.process(this.busLpR.process(mixR));
      l[i] += warmSat(busL * drive) * 0.8 * g;
      r[i] += warmSat(busR * drive) * 0.8 * g;
    }
  }

  reset(): void {
    this.epsL.clear();
    this.epsR.clear();
    this.bass.clear();
    this.melEps.clear();
    this.bells.clear();
    this.plucks.clear();
    this.pad.allOff();
    this.pendDelay = [];
    this.pendMidi = [];
    this.pendVel = [];
    this.pendSide = [];
    this.samplesToNext = 0;
    this.step = 0;
    this.bar = 0;
    this.prog = this.style.progressions[0];
    this.reverb.clear();
    this.wobbleL.clear();
    this.wobbleR.clear();
  }
}
