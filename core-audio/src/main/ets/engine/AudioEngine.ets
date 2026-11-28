import { common, WantAgent, wantAgent } from '@kit.AbilityKit';
import { worker, WorkerOptions, MessageEvents, ErrorEvent } from '@kit.ArkTS';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AmbientMix, MixerTrackMessage, MixerGainMessage, MixerSfxMessage, MixerNotice } from './Messages';
import { MediaSession, MediaCommands } from './MediaSession';
import { SoundCatalog } from '../SoundCatalog';

const TAG: string = 'CoreAudio';

/**
 * 音频引擎的主线程门面：应用层只跟它打交道。
 *
 * 职责边界：
 * - 声音怎么合成、怎么混，全在 Worker 里（MixerWorkerMain），这里不碰 PCM；
 * - 这里负责 Worker 的创建与消息、AVSession 锁屏播控、后台长时任务，以及给界面观察的状态。
 *
 * 用法：setHost 一次 → updateMix 声明「想要什么声音」→ play / pause 控制出不出声。
 * 混音状态是声明式的：每次把完整状态发过去，Worker 自己对齐差异，不怕指令乱序或丢失。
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
  private workerScript: string = '';
  private workerRef: worker.ThreadWorker | null = null;
  private workerReady: boolean = false;
  private readonly pending: Object[] = [];
  private readonly session: MediaSession = new MediaSession();
  private backgroundRunning: boolean = false;
  private ambient: AmbientMix[] = [];
  private lofiId: string = '';
  private lofiGain: number = 0;
  private rampMs: number = 350;
  private masterLevel: number = 1;
  private ducked: boolean = false;
  private resumeAfterInterrupt: boolean = false;
  /** 锁屏 / 控制中心点「上一台 / 下一台」时回调；由应用层决定切到哪个电台 */
  onSkip: ((forward: boolean) => void) | null = null;

  /** 用户意图：应当出声。界面上的播放 / 暂停按钮看它。 */
  @Trace isPlaying: boolean = false;
  /** 被来电 / 其他应用抢走了焦点 */
  @Trace interrupted: boolean = false;

  /** 在 Ability 启动时调用一次。workerScript 是宿主 entry 里的 Worker 脚本路径。 */
  setHost(context: common.UIAbilityContext, workerScript: string): void {
    this.context = context;
    this.workerScript = workerScript;
  }

  /** 声明期望的混音：哪些环境音各开多大、哪一路 Lofi。rampMs 是这次变化的淡变时间。 */
  updateMix(ambient: AmbientMix[], lofiId: string, lofiGain: number, rampMs: number = 350): void {
    this.ambient = ambient;
    this.lofiId = lofiId;
    this.lofiGain = lofiGain;
    this.rampMs = rampMs;
    if (this.isPlaying || this.workerRef) {
      this.postTracks();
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

  /** 开始出声：先挂媒体会话与后台长时任务，再让 Worker 起播。 */
  async play(): Promise<void> {
    if (!this.hasSound() || this.isPlaying) {
      return;
    }
    this.ensureWorker();
    this.isPlaying = true;
    this.interrupted = false;
    await this.syncSession(true);
    await this.ensureBackground();
    // Worker 尚未握手完成时不在这里发 resume：它回 ready 时会按 isPlaying 补发
    if (this.workerReady) {
      this.post({ type: 'resume', id: '' } as MixerSfxMessage);
    }
  }

  /** 暂停：停掉后台长时任务并让出媒体中心，混音状态保留。 */
  async pause(): Promise<void> {
    if (this.workerRef) {
      this.post({ type: 'pause', id: '' } as MixerSfxMessage);
    }
    this.isPlaying = false;
    await this.releaseBackground();
    await this.syncSession(false);
    await this.session.deactivate();
  }

  /** 清空混音并停声。 */
  async stopAll(fadeMs: number = 600): Promise<void> {
    this.ambient = [];
    this.lofiId = '';
    this.lofiGain = 0;
    if (this.workerRef) {
      const msg: MixerTrackMessage = {
        type: 'stop', ambient: [], lofiId: '', lofiGain: 0, rampMs: fadeMs
      };
      this.post(msg);
    }
    this.isPlaying = false;
    await this.releaseBackground();
    await this.syncSession(false);
    await this.session.deactivate();
  }

  /** 总音量（0~1），带淡变。睡眠定时淡出、被别的应用压低时用。 */
  async setMaster(level: number, rampMs: number): Promise<void> {
    this.masterLevel = level;
    this.applyMaster(rampMs);
  }

  /** 播一次提示音（专注完成风铃 / 待办勾选），不需要先处于播放状态。 */
  playSfx(id: string): void {
    this.ensureWorker();
    const msg: MixerSfxMessage = { type: 'sfx', id: id };
    this.post(msg);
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
    await this.stopAll(50);
    await this.session.release();
    const w: worker.ThreadWorker | null = this.workerRef;
    this.workerRef = null;
    this.workerReady = false;
    if (w) {
      try {
        w.terminate();
      } catch (_e) {
        // Ignore
      }
    }
  }

  // ---------------------------------------------------------------- Worker

  private ensureWorker(): void {
    if (this.workerRef || !this.context || this.workerScript.length === 0) {
      return;
    }
    const options: WorkerOptions = { name: 'AudioMixer' };
    const w: worker.ThreadWorker = new worker.ThreadWorker(this.workerScript, options);
    w.onmessage = (e: MessageEvents): void => {
      this.onWorkerMessage(e.data as MixerNotice);
    };
    w.onerror = (err: ErrorEvent): void => {
      hilog.error(0x0001, TAG, 'worker error: %{public}s', err.message);
      this.onWorkerGone();
    };
    w.onexit = (code: number): void => {
      hilog.info(0x0001, TAG, 'worker exited code=%{public}d', code);
      if (this.workerRef === w) {
        this.onWorkerGone();
      }
    };
    this.workerRef = w;
    hilog.info(0x0001, TAG, 'mixer worker created');
    // 握手：Worker 在启动脚本顶层发的消息会丢，必须由主线程先 ping、对方在 onmessage 里回 ready
    w.postMessage({ type: 'ping', id: '' } as MixerSfxMessage);
  }

  private onWorkerGone(): void {
    this.workerRef = null;
    this.workerReady = false;
    this.pending.length = 0;
    this.isPlaying = false;
    this.releaseBackground().catch((): void => {
    });
  }

  private post(msg: Object): void {
    if (!this.workerRef) {
      return;
    }
    if (!this.workerReady) {
      this.pending.push(msg);
      return;
    }
    try {
      this.workerRef.postMessage(msg);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      hilog.error(0x0001, TAG, 'post failed: %{public}s', err.message);
    }
  }

  private postTracks(): void {
    const msg: MixerTrackMessage = {
      type: 'tracks',
      ambient: this.ambient,
      lofiId: this.lofiId,
      lofiGain: this.lofiGain,
      rampMs: this.rampMs
    };
    this.post(msg);
  }

  private applyMaster(rampMs: number): void {
    const level: number = this.ducked ? this.masterLevel * 0.35 : this.masterLevel;
    const msg: MixerGainMessage = { type: 'master', gain: level, rampMs: rampMs };
    this.post(msg);
  }

  private onWorkerMessage(notice: MixerNotice): void {
    switch (notice.type) {
      case 'ready':
        this.workerReady = true;
        for (let i = 0; i < this.pending.length; i++) {
          this.post(this.pending[i]);
        }
        this.pending.length = 0;
        this.applyMaster(10);
        if (this.isPlaying) {
          this.postTracks();
          this.post({ type: 'resume', id: '' } as MixerSfxMessage);
        } else if (this.hasSound()) {
          this.postTracks();
        }
        break;
      case 'idle':
        // 混音空了（或提示音放完）：不再占着后台任务与媒体中心
        if (this.isPlaying) {
          this.isPlaying = false;
          this.releaseBackground().catch((): void => {
          });
          this.syncSession(false).catch((): void => {
          });
          this.session.deactivate().catch((): void => {
          });
        }
        break;
      case 'interrupted':
        if (this.isPlaying) {
          this.resumeAfterInterrupt = true;
          this.isPlaying = false;
          this.interrupted = true;
          this.releaseBackground().catch((): void => {
          });
          this.syncSession(false).catch((): void => {
          });
        }
        break;
      case 'resumeHint':
        // 抢焦点的声音结束了：如果之前是被打断的，接着放
        this.interrupted = false;
        if (this.resumeAfterInterrupt) {
          this.resumeAfterInterrupt = false;
          this.play().catch((): void => {
          });
        }
        break;
      case 'duck':
        this.ducked = true;
        this.applyMaster(150);
        break;
      case 'unduck':
        this.ducked = false;
        this.applyMaster(400);
        break;
      case 'error':
        hilog.error(0x0001, TAG, 'worker reported error: %{public}s', notice.text);
        this.isPlaying = false;
        this.releaseBackground().catch((): void => {
        });
        break;
      default:
        break;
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
          this.play().catch((): void => {
          });
        },
        onPause: (): void => {
          this.pause().catch((): void => {
          });
        },
        onStop: (): void => {
          this.stopAll().catch((): void => {
          });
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

  /** AUDIO_PLAYBACK 长时任务：切后台、锁屏后继续出声的资格。 */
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
}
