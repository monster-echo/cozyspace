import { Smooth, clamp } from '../dsp/Env';
import { warmSat } from '../dsp/Filters';
import { StereoVoice } from '../sounds/StereoVoice';
import { VoiceFactory } from '../sounds/VoiceFactory';
import { SfxFactory } from '../sounds/Sfx';

/** 渲染格式与块大小：全引擎共用，也决定了控制指令到出声的延迟。 */
export class AudioFormat {
  static readonly SAMPLE_RATE: number = 48000;
  static readonly CHANNELS: number = 2;
  /** 每块 1024 帧 ≈ 21 ms：再小则调度开销变大，再大则推子的响应发钝 */
  static readonly CHUNK_FRAMES: number = 1024;
}

/** 声部类型：环境音（可多轨）或 Lofi 电台（同时只有一路）。 */
export class TrackKind {
  static readonly AMBIENT: string = 'amb';
  static readonly LOFI: string = 'lofi';
}

/** 混音器里的一轨：声部 + 平滑的增益推子。 */
export class MixTrack {
  kind: string;
  id: string;
  voice: StereoVoice;
  readonly gain: Smooth;
  /** 目标为 0，静音后即回收 */
  dying: boolean = false;

  constructor(kind: string, id: string, voice: StereoVoice) {
    this.kind = kind;
    this.id = id;
    this.voice = voice;
    this.gain = new Smooth(0);
  }
}

/**
 * 软件混音图：把若干环境音 + 一路 Lofi + 一次性提示音加起来，输出 16 位交错的 PCM。
 * 纯计算、不依赖任何系统接口——桌面音频实验室和真机跑的是同一份代码。
 */
export class MixerGraph {
  private readonly frames: number;
  private readonly tracks: MixTrack[] = [];
  private readonly sfx: StereoVoice[] = [];
  private readonly master: Smooth = new Smooth(1);
  private readonly mixL: Float32Array;
  private readonly mixR: Float32Array;
  private readonly scratchL: Float32Array;
  private readonly scratchR: Float32Array;
  private readonly out: Int16Array;
  private dcXL: number = 0;
  private dcYL: number = 0;
  private dcXR: number = 0;
  private dcYR: number = 0;
  /** 最近一块的峰值：供调试日志确认混音器确实在出声 */
  lastPeak: number = 0;

  constructor(frames: number = AudioFormat.CHUNK_FRAMES) {
    this.frames = frames;
    this.mixL = new Float32Array(frames);
    this.mixR = new Float32Array(frames);
    this.scratchL = new Float32Array(frames);
    this.scratchR = new Float32Array(frames);
    this.out = new Int16Array(frames * AudioFormat.CHANNELS);
  }

  /**
   * 把某轨的音量设到 gain（0~1.5）。轨不存在时创建（gain > 0），gain 为 0 时淡出后移除。
   * rampMs 为淡变时间；新建的轨一律从 0 淡入，避免硬切出「咔」。
   */
  setTrack(kind: string, id: string, gain: number, rampMs: number): void {
    if (kind === TrackKind.LOFI) {
      // Lofi 同时只有一路：换台时旧的淡出
      for (let i = 0; i < this.tracks.length; i++) {
        const t: MixTrack = this.tracks[i];
        if (t.kind === kind && t.id !== id && !t.dying) {
          this.fadeOut(t, rampMs);
        }
      }
    }
    const track: MixTrack | null = this.find(kind, id);
    if (gain <= 0) {
      if (track) {
        this.fadeOut(track, rampMs);
      }
      return;
    }
    if (track) {
      track.dying = false;
      track.gain.target = clamp(gain, 0, 1.5);
      track.gain.setTau(Math.max(6, rampMs / 5), AudioFormat.SAMPLE_RATE);
      return;
    }
    const voice: StereoVoice | null = VoiceFactory.create(id, AudioFormat.SAMPLE_RATE);
    if (!voice) {
      return;
    }
    const created: MixTrack = new MixTrack(kind, id, voice);
    created.gain.target = clamp(gain, 0, 1.5);
    created.gain.setTau(Math.max(6, rampMs / 5), AudioFormat.SAMPLE_RATE);
    this.tracks.push(created);
  }

  removeTrack(kind: string, id: string, rampMs: number): void {
    const track: MixTrack | null = this.find(kind, id);
    if (track) {
      this.fadeOut(track, rampMs);
    }
  }

  /** 全部淡出；提示音直接清掉。 */
  clearAll(rampMs: number): void {
    for (let i = 0; i < this.tracks.length; i++) {
      this.fadeOut(this.tracks[i], rampMs);
    }
    this.sfx.length = 0;
  }

  /** 全部立即移除并清空状态。 */
  reset(): void {
    this.tracks.length = 0;
    this.sfx.length = 0;
    this.master.jump(1);
    this.dcXL = 0;
    this.dcYL = 0;
    this.dcXR = 0;
    this.dcYR = 0;
  }

  /** 总音量：睡眠定时淡出、被别的应用压低时都走这里。 */
  setMaster(gain: number, rampMs: number): void {
    this.master.target = clamp(gain, 0, 1);
    this.master.setTau(Math.max(6, rampMs / 5), AudioFormat.SAMPLE_RATE);
  }

  /** 播一次提示音（完成风铃 / 勾选轻响）。 */
  playSfx(id: string): void {
    const voice: StereoVoice | null = SfxFactory.create(id, AudioFormat.SAMPLE_RATE);
    if (voice) {
      this.sfx.push(voice);
    }
  }

  /** 当前在场的轨数（含淡出中的）。 */
  trackCount(): number {
    return this.tracks.length;
  }

  /** 什么都不剩：渲染器可以停下来省电。 */
  isIdle(): boolean {
    return this.tracks.length === 0 && this.sfx.length === 0;
  }

  hasTrack(kind: string, id: string): boolean {
    return this.find(kind, id) !== null;
  }

  /** 某类声部里所有仍在场（未进入淡出）的 id。 */
  trackIds(kind: string): string[] {
    const ids: string[] = [];
    for (let i = 0; i < this.tracks.length; i++) {
      const t: MixTrack = this.tracks[i];
      if (t.kind === kind && !t.dying) {
        ids.push(t.id);
      }
    }
    return ids;
  }

  private find(kind: string, id: string): MixTrack | null {
    for (let i = 0; i < this.tracks.length; i++) {
      const t: MixTrack = this.tracks[i];
      if (t.kind === kind && t.id === id && !t.dying) {
        return t;
      }
    }
    return null;
  }

  private fadeOut(track: MixTrack, rampMs: number): void {
    track.dying = true;
    track.gain.target = 0;
    track.gain.setTau(Math.max(6, rampMs / 5), AudioFormat.SAMPLE_RATE);
  }

  /** 渲染一块：返回交错立体声 16 位 PCM（内部缓冲区，下一次渲染会覆盖）。 */
  renderChunk(): Int16Array {
    const n: number = this.frames;
    const mixL: Float32Array = this.mixL;
    const mixR: Float32Array = this.mixR;
    const scratchL: Float32Array = this.scratchL;
    const scratchR: Float32Array = this.scratchR;
    mixL.fill(0);
    mixR.fill(0);
    for (let t = this.tracks.length - 1; t >= 0; t--) {
      const track: MixTrack = this.tracks[t];
      scratchL.fill(0);
      scratchR.fill(0);
      track.voice.render(scratchL, scratchR, n);
      const g: Smooth = track.gain;
      for (let i = 0; i < n; i++) {
        const v: number = g.step();
        mixL[i] += scratchL[i] * v;
        mixR[i] += scratchR[i] * v;
      }
      if (track.dying && g.isSettled(1e-4)) {
        this.tracks.splice(t, 1);
      }
    }
    for (let s = this.sfx.length - 1; s >= 0; s--) {
      const voice: StereoVoice = this.sfx[s];
      scratchL.fill(0);
      scratchR.fill(0);
      voice.render(scratchL, scratchR, n);
      for (let i = 0; i < n; i++) {
        mixL[i] += scratchL[i];
        mixR[i] += scratchR[i];
      }
      if (voice.isSilent()) {
        this.sfx.splice(s, 1);
      }
    }
    const m: Smooth = this.master;
    const out: Int16Array = this.out;
    let peak: number = 0;
    for (let i = 0; i < n; i++) {
      const mg: number = m.step();
      // 直流阻断（约 20 Hz 的一阶高通），防止累积的直流偏移吃掉动态范围
      const xl: number = mixL[i] * mg;
      this.dcYL = xl - this.dcXL + 0.9974 * this.dcYL;
      this.dcXL = xl;
      const xr: number = mixR[i] * mg;
      this.dcYR = xr - this.dcXR + 0.9974 * this.dcYR;
      this.dcXR = xr;
      // 软限幅：小信号线性，峰值被温和地压在 1 以内
      const sl: number = warmSat(this.dcYL);
      const sr: number = warmSat(this.dcYR);
      const ap: number = Math.abs(sl) > Math.abs(sr) ? Math.abs(sl) : Math.abs(sr);
      if (ap > peak) {
        peak = ap;
      }
      out[i * 2] = Math.round(clamp(sl, -1, 0.9999) * 32767);
      out[i * 2 + 1] = Math.round(clamp(sr, -1, 0.9999) * 32767);
    }
    this.lastPeak = peak;
    return this.out;
  }
}
