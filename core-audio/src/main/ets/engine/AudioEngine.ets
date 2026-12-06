import { audio } from '@kit.AudioKit';
import { common, WantAgent, wantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AudioFormat, MixerGraph, TrackKind } from '../mixer/MixerGraph';
import { AmbientMix } from './Messages';
import { MediaSession, MediaCommands } from './MediaSession';
import { SoundCatalog } from '../SoundCatalog';

const TAG: string = 'CoreAudio';
const PUSH_FRAMES: number = AudioFormat.CHUNK_FRAMES;

/**
 * 音频引擎（主线程直接驱动 AudioRenderer.on('writeData') + 推流兜底）：
 *
 * 采用与治愈睡眠（MixEngine）完全一致、已在 HarmonyOS 7.0 (API 26 / Pura 80 Pro) 真机验证的
 * `renderer.on('writeData')` 官方回调模式（不再依赖跨 HAR 的 ThreadWorker 路径解析或已废弃的 write()）。
 * 内部通过块缓冲游标（stash）适配系统回调请求的任意帧长（如 48kHz 20ms = 960 帧）。
 */
@ObservedV2
export class AudioEngine {
  private static instance: AudioEngine | null = null;

  static getInstance(): AudioEngine {
    if (!AudioEngine.instance) {
      AudioEngine.instance = new AudioEngine();
    }
    return AudioEngine.instance;
  }

  private static readonly ABILITY_NAME: string = 'EntryAbility';
  private static readonly ARTIST: string = '治愈空间';

  private context: common.UIAbilityContext | null = null;
  private readonly graph: MixerGraph = new MixerGraph(AudioFormat.CHUNK_FRAMES);
  private readonly session: MediaSession = new MediaSession();
  private renderer: audio.AudioRenderer | null = null;
  private backgroundRunning: boolean = false;

  private ambient: AmbientMix[] = [];
  private lofiId: string = '';
  private lofiGain: number = 0;
  private rampMs: number = 350;
  private masterLevel: number = 1;
  private ducked: boolean = false;
  private resumeAfterInterrupt: boolean = false;
  private wantPlaying: boolean = false;
  private starting: boolean = false;

  // 适配任意 writeData 字节长度的环形/切片暂存区（交错立体声 Int16）
  private readonly stash: Int16Array = new Int16Array(AudioFormat.CHUNK_FRAMES * AudioFormat.CHANNELS);
  private stashPos: number = 0;
  private stashLen: number = 0;

  // 回调监控：若部分旧模拟器不触发 writeData，1.2s 后自动降级 pushLoop
  private callbackCount: number = 0;
  private pushMode: boolean = false;
  private pushing: boolean = false;
  private flowTimer: number = -1;
  private idleChunks: number = 0;

  /** 锁屏 / 控制中心点「上一台 / 下一台」时回调；由应用层决定切到哪个电台 */
  onSkip: ((forward: boolean) => void) | null = null;

  /** 用户意图：应当出声。界面上的播放 / 暂停按钮看它。 */
  @Trace isPlaying: boolean = false;
  /** 被来电 / 其他应用抢走了焦点 */
  @Trace interrupted: boolean = false;

  /** 在 Ability 启动时调用一次（保留 workerScript 形参以兼容既有调用方）。 */
  setHost(context: common.UIAbilityContext, _workerScript: string = ''): void {
    this.context = context;
  }

  /** 声明期望的混音：哪些环境音各开多大、哪一路 Lofi。rampMs 是这次变化的淡变时间。 */
  updateMix(ambient: AmbientMix[], lofiId: string, lofiGain: number, rampMs: number = 350): void {
    const nextAmb: AmbientMix[] = [];
    for (let i = 0; i < ambient.length; i++) {
      nextAmb.push({ id: ambient[i].id, gain: ambient[i].gain });
    }
    this.ambient = nextAmb;
    this.lofiId = lofiId;
    this.lofiGain = lofiGain;
    this.rampMs = rampMs;
    this.applyTracksToGraph(rampMs);
    if (this.isPlaying) {
      this.syncSession(true).catch((): void => {});
    }
  }

  /** 当前混音里有没有声音可播。 */
  hasSound(): boolean {
    if (this.lofiId.length > 0 && this.lofiGain > 0) {
      return true;
    }
    for (let i = 0; i < this.ambient.length; i++) {
      if (this.ambient[i].gain > 0) {
        return true;
      }
    }
    return false;
  }

  /** 开始出声：同步置位 isPlaying 保证按钮立即响应，随后起播 AudioRenderer 与后台会话。 */
  async play(): Promise<void> {
    if (!this.hasSound() || this.wantPlaying || this.starting) {
      return;
    }
    this.starting = true;
    this.wantPlaying = true;
    this.isPlaying = true;
    this.interrupted = false;
    this.idleChunks = 0;
    this.applyTracksToGraph(Math.max(80, this.rampMs));
    this.applyMasterToGraph(120);
    try {
      const renderer: audio.AudioRenderer = await this.ensureRenderer();
      if (!this.wantPlaying) {
        return;
      }
      await this.syncSession(true);
      await this.ensureBackground();
      if (renderer.state !== audio.AudioState.STATE_RUNNING) {
        await renderer.start();
      }
      this.watchFlow();
      hilog.info(0x0001, TAG, 'play started tracks=%{public}d', this.graph.trackCount());
    } catch (e) {
      hilog.error(0x0001, TAG, 'play failed: %{public}s', AudioEngine.errText(e));
      this.wantPlaying = false;
      this.isPlaying = false;
      await this.releaseBackground();
    } finally {
      this.starting = false;
    }
  }

  /** 暂停：停掉渲染器、后台长时任务并让出媒体中心，混音状态保留。 */
  async pause(): Promise<void> {
    this.wantPlaying = false;
    this.isPlaying = false;
    this.pushing = false;
    this.clearFlowWatch();
    await this.stopRendererSafe();
    await this.releaseBackground();
    await this.syncSession(false);
    await this.session.deactivate();
  }

  /** 清空混音并停声。 */
  async stopAll(fadeMs: number = 600): Promise<void> {
    this.ambient = [];
    this.lofiId = '';
    this.lofiGain = 0;
    this.graph.clearAll(fadeMs);
    await this.pause();
  }

  /** 总音量（0~1），带淡变。睡眠定时淡出、被别的应用压低时用。 */
  async setMaster(level: number, rampMs: number): Promise<void> {
    this.masterLevel = level;
    this.applyMasterToGraph(rampMs);
  }

  /** 播一次提示音（专注完成风铃 / 待办勾选），不需要先处于混音播放状态。 */
  playSfx(id: string): void {
    this.graph.playSfx(id);
    this.idleChunks = 0;
    if (this.wantPlaying) {
      return;
    }
    this.ensureRenderer().then(async (renderer: audio.AudioRenderer): Promise<void> => {
      if (renderer.state !== audio.AudioState.STATE_RUNNING) {
        await renderer.start();
        this.watchFlow();
      }
    }).catch((e: Error): void => {
      hilog.warn(0x0001, TAG, 'playSfx start failed: %{public}s', e.message);
    });
  }

  /** 锁屏 / 控制中心卡片上显示的文字。 */
  sessionTitle(): string {
    if (this.lofiId.length > 0 && this.lofiGain > 0) {
      const lofi = SoundCatalog.findLofi(this.lofiId);
      if (lofi) {
        return lofi.name;
      }
    }
    const names: string[] = [];
    for (let i = 0; i < this.ambient.length && names.length < 2; i++) {
      const def = SoundCatalog.findAmbient(this.ambient[i].id);
      if (def && this.ambient[i].gain > 0) {
        names.push(def.name);
      }
    }
    return names.length > 0 ? names.join(' · ') : '治愈空间';
  }

  /** 应用退出时调用。 */
  async dispose(): Promise<void> {
    this.clearFlowWatch();
    await this.stopAll(20);
    await this.session.release();
    const renderer: audio.AudioRenderer | null = this.renderer;
    this.renderer = null;
    if (renderer) {
      try {
        await renderer.release();
      } catch (_e) {
        // Ignore
      }
    }
  }

  // ---------------------------------------------------------------- Graph & Renderer

  private applyTracksToGraph(ramp: number): void {
    const keep: string[] = [];
    for (let i = 0; i < this.ambient.length; i++) {
      const item: AmbientMix = this.ambient[i];
      if (item.gain > 0 && item.id.length > 0) {
        this.graph.setTrack(TrackKind.AMBIENT, item.id, item.gain, ramp);
        keep.push(item.id);
      }
    }
    const current: string[] = this.graph.trackIds(TrackKind.AMBIENT);
    for (let i = 0; i < current.length; i++) {
      if (keep.indexOf(current[i]) < 0) {
        this.graph.removeTrack(TrackKind.AMBIENT, current[i], ramp);
      }
    }
    if (this.lofiId.length > 0 && this.lofiGain > 0) {
      this.graph.setTrack(TrackKind.LOFI, this.lofiId, this.lofiGain, ramp);
    } else {
      const lofi: string[] = this.graph.trackIds(TrackKind.LOFI);
      for (let i = 0; i < lofi.length; i++) {
        this.graph.removeTrack(TrackKind.LOFI, lofi[i], ramp);
      }
    }
    if (this.wantPlaying && !this.hasSound() && this.graph.isIdle()) {
      this.pause().catch((): void => {});
    }
  }

  private applyMasterToGraph(rampMs: number): void {
    const level: number = this.ducked ? this.masterLevel * 0.35 : this.masterLevel;
    this.graph.setMaster(level, rampMs);
  }

  private async ensureRenderer(): Promise<audio.AudioRenderer> {
    if (this.renderer) {
      return this.renderer;
    }
    if (!canIUse('SystemCapability.Multimedia.Audio.Renderer')) {
      throw new Error('AudioRenderer capability unavailable');
    }
    const options: audio.AudioRendererOptions = {
      streamInfo: {
        samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_48000,
        channels: audio.AudioChannel.CHANNEL_2,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
      },
      rendererInfo: {
        usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
        rendererFlags: 0
      }
    };
    const renderer: audio.AudioRenderer = await audio.createAudioRenderer(options);
    renderer.on('writeData', (data: ArrayBuffer): void => {
      this.onWriteData(data);
    });
    renderer.on('audioInterrupt', (event: audio.InterruptEvent): void => {
      this.onInterrupt(event);
    });
    try {
      renderer.setVolume(1.0);
    } catch (_e) {
      // Ignore
    }
    this.renderer = renderer;
    this.callbackCount = 0;
    this.pushMode = false;
    this.stashPos = 0;
    this.stashLen = 0;
    return renderer;
  }

  private onWriteData(data: ArrayBuffer): void {
    const samplesNeeded: number = data.byteLength >> 1;
    if (samplesNeeded <= 0) {
      return;
    }
    this.callbackCount += 1;
    if (this.pushMode) {
      new Int16Array(data).fill(0);
      return;
    }
    const out: Int16Array = new Int16Array(data);
    this.fillSamples(out, samplesNeeded);
  }

  private fillSamples(out: Int16Array, totalSamples: number): void {
    let offset: number = 0;
    while (offset < totalSamples) {
      if (this.stashPos >= this.stashLen) {
        const rendered: Int16Array = this.graph.renderChunk();
        this.stash.set(rendered);
        this.stashPos = 0;
        this.stashLen = rendered.length;
        if (!this.wantPlaying && this.graph.isIdle()) {
          this.idleChunks += 1;
          if (this.idleChunks > 4) {
            this.scheduleIdleStop();
          }
        } else {
          this.idleChunks = 0;
        }
      }
      const avail: number = this.stashLen - this.stashPos;
      const take: number = Math.min(avail, totalSamples - offset);
      out.set(this.stash.subarray(this.stashPos, this.stashPos + take), offset);
      this.stashPos += take;
      offset += take;
    }
  }

  private scheduleIdleStop(): void {
    setTimeout((): void => {
      if (!this.wantPlaying && this.graph.isIdle()) {
        this.stopRendererSafe().catch((): void => {});
      }
    }, 60);
  }

  private watchFlow(): void {
    this.clearFlowWatch();
    const before: number = this.callbackCount;
    this.flowTimer = setTimeout((): void => {
      this.flowTimer = -1;
      if (this.renderer && this.renderer.state === audio.AudioState.STATE_RUNNING && this.callbackCount === before) {
        this.pushMode = true;
        this.pushLoop().catch((): void => {});
      }
    }, 1200);
  }

  private clearFlowWatch(): void {
    if (this.flowTimer >= 0) {
      clearTimeout(this.flowTimer);
      this.flowTimer = -1;
    }
  }

  private async pushLoop(): Promise<void> {
    if (this.pushing) {
      return;
    }
    this.pushing = true;
    const chunk: Int16Array = new Int16Array(PUSH_FRAMES * AudioFormat.CHANNELS);
    const buffer: ArrayBuffer = chunk.buffer as ArrayBuffer;
    while (this.pushing && this.renderer && this.renderer.state === audio.AudioState.STATE_RUNNING) {
      this.fillSamples(chunk, chunk.length);
      try {
        await this.renderer.write(buffer);
      } catch (_e) {
        break;
      }
      if (!this.wantPlaying && this.graph.isIdle() && this.idleChunks > 4) {
        break;
      }
    }
    this.pushing = false;
  }

  private async stopRendererSafe(): Promise<void> {
    const renderer: audio.AudioRenderer | null = this.renderer;
    if (!renderer) {
      return;
    }
    if (renderer.state === audio.AudioState.STATE_RUNNING || renderer.state === audio.AudioState.STATE_PAUSED) {
      try {
        await renderer.stop();
      } catch (_e) {
        // Ignore
      }
    }
  }

  private onInterrupt(event: audio.InterruptEvent): void {
    const hint: number = event.hintType;
    if (hint === audio.InterruptHint.INTERRUPT_HINT_PAUSE || hint === audio.InterruptHint.INTERRUPT_HINT_STOP) {
      if (this.isPlaying) {
        this.resumeAfterInterrupt = true;
        this.wantPlaying = false;
        this.isPlaying = false;
        this.interrupted = true;
        if (event.forceType === audio.InterruptForceType.INTERRUPT_SHARE) {
          this.stopRendererSafe().catch((): void => {});
        }
        this.releaseBackground().catch((): void => {});
        this.syncSession(false).catch((): void => {});
      }
    } else if (hint === audio.InterruptHint.INTERRUPT_HINT_RESUME) {
      this.interrupted = false;
      if (this.resumeAfterInterrupt) {
        this.resumeAfterInterrupt = false;
        this.play().catch((): void => {});
      }
    } else if (hint === audio.InterruptHint.INTERRUPT_HINT_DUCK) {
      this.ducked = true;
      this.applyMasterToGraph(150);
    } else if (hint === audio.InterruptHint.INTERRUPT_HINT_UNDUCK) {
      this.ducked = false;
      this.applyMasterToGraph(400);
    }
  }

  // ------------------------------------------------------------ 会话与后台

  private async syncSession(force: boolean): Promise<void> {
    if (!this.context) {
      return;
    }
    if (force) {
      const commands: MediaCommands = {
        onPlay: (): void => {
          this.play().catch((): void => {});
        },
        onPause: (): void => {
          this.pause().catch((): void => {});
        },
        onStop: (): void => {
          this.stopAll().catch((): void => {});
        },
        onNext: (): void => {
          if (this.onSkip) {
            this.onSkip(true);
          }
        },
        onPrevious: (): void => {
          if (this.onSkip) {
            this.onSkip(false);
          }
        }
      };
      const title: string = this.sessionTitle();
      const assetId: string = this.lofiId.length > 0 && this.lofiGain > 0 ? this.lofiId : 'ambient_mix';
      await this.session.start(this.context, assetId, title, AudioEngine.ARTIST, AudioEngine.ARTIST, commands);
    } else if (this.session.isActive) {
      await this.session.setPlaying(this.isPlaying);
    }
  }

  private async ensureBackground(): Promise<void> {
    if (this.backgroundRunning || !this.context) {
      return;
    }
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: AudioEngine.ABILITY_NAME
        }],
        operationType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent: WantAgent = await wantAgent.getWantAgent(info);
      await backgroundTaskManager.startBackgroundRunning(
        this.context,
        backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK,
        agent
      );
      this.backgroundRunning = true;
      hilog.info(0x0001, TAG, 'background audio task started');
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      hilog.warn(0x0001, TAG, 'background task start failed code=%{public}d msg=%{public}s',
        err && err.code ? err.code : 0, err && err.message ? err.message : String(e));
    }
  }

  private async releaseBackground(): Promise<void> {
    if (!this.backgroundRunning || !this.context) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
    } catch (_e) {
      // Ignore
    }
    this.backgroundRunning = false;
  }

  private static errText(e: Object): string {
    const err: BusinessError = e as BusinessError;
    if (err && err.code !== undefined) {
      return `${err.code}: ${err.message ?? ''}`;
    }
    if (e instanceof Error) {
      return e.message;
    }
    return JSON.stringify(e);
  }
}
