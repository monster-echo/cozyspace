import { audio } from '@kit.AudioKit';
import { worker, ThreadWorkerGlobalScope, MessageEvents } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { AudioFormat, MixerGraph, TrackKind } from '../mixer/MixerGraph';
import { AmbientMix, MixerTrackMessage, MixerGainMessage, MixerSfxMessage, MixerNotice } from './Messages';

const TAG: string = 'CoreAudioWorker';
/** 写入前预先渲染的块数：3 块 ≈ 64 ms 算法延迟，换来对渲染抖动的容忍 */
const PREBUFFER: number = 3;
const POOL_SIZE: number = PREBUFFER + 2;
/** 混音图连续空转这么多块后，停掉渲染器省电 */
const IDLE_LIMIT: number = 3;

/**
 * 混音 Worker 的主体：跑在独立线程里，独占 AudioRenderer 与 MixerGraph。
 *
 * 为什么渲染和写入都放在 Worker：主线程只发控制指令，不参与逐块搬运。
 * 页面切换、列表滚动把主线程卡住 100ms 也不会欠载出「噗」声。
 */
export class MixerWorkerMain {
  private readonly port: ThreadWorkerGlobalScope;
  private readonly graph: MixerGraph = new MixerGraph();
  private readonly pool: Int16Array[] = [];
  private readonly queue: Int16Array[] = [];
  private renderer: audio.AudioRenderer | null = null;
  /** 当前是否应该出声 */
  private wantPlay: boolean = false;
  private starting: boolean = false;
  /** 正在运行的渲染循环的令牌；暂停 / 打断时清零，旧循环自行退出 */
  private loopToken: number = 0;
  private idleChunks: number = 0;
  private readonly chunkMs: number = AudioFormat.CHUNK_FRAMES * 1000 / AudioFormat.SAMPLE_RATE;
  private lastSlowLog: number = 0;

  private constructor(port: ThreadWorkerGlobalScope) {
    this.port = port;
    for (let i = 0; i < POOL_SIZE; i++) {
      this.pool.push(new Int16Array(AudioFormat.CHUNK_FRAMES * AudioFormat.CHANNELS));
    }
  }

  /**
   * 在 Worker 脚本顶部调用一次：挂上消息入口。
   *
   * 注意不要在这里直接给主线程发「就绪」：模拟器实测，Worker 启动脚本顶层同步发出的消息
   * 会丢（之后在 onmessage 里发的都正常）。所以改成握手——主线程先发 ping，这里在
   * onmessage 里回 ready。
   */
  static install(): void {
    const main: MixerWorkerMain = new MixerWorkerMain(worker.workerPort);
    worker.workerPort.onmessage = (e: MessageEvents): void => {
      main.handle(e.data as MixerTrackMessage);
    };
  }

  private post(type: string, text: string): void {
    const notice: MixerNotice = { type: type, text: text };
    this.port.postMessage(notice);
  }

  private handle(raw: Object): void {
    const head: MixerTrackMessage = raw as MixerTrackMessage;
    switch (head.type) {
      case 'ping':
        hilog.info(0x0001, TAG, 'mixer worker ready');
        this.post('ready', '');
        break;
      case 'tracks':
        this.applyTracks(head);
        this.startIfNeeded();
        break;
      case 'resume':
        this.wantPlay = true;
        this.startIfNeeded();
        break;
      case 'pause':
        this.pause();
        break;
      case 'stop':
        this.graph.clearAll(head.rampMs);
        this.pause();
        break;
      case 'master': {
        const gain: MixerGainMessage = raw as MixerGainMessage;
        this.graph.setMaster(gain.gain, gain.rampMs);
        break;
      }
      case 'sfx': {
        const sfx: MixerSfxMessage = raw as MixerSfxMessage;
        this.graph.playSfx(sfx.id);
        // 提示音可以独立于混音播放：临时起一次渲染器，播完自然停
        this.wantPlay = true;
        this.startIfNeeded();
        break;
      }
      case 'reset':
        this.graph.reset();
        break;
      case 'release':
        this.release();
        break;
      default:
        break;
    }
  }

  /** 把混音图对齐到主线程声明的状态：多出来的淡出，缺的建出来，音量有变的改推子。 */
  private applyTracks(msg: MixerTrackMessage): void {
    const ramp: number = msg.rampMs;
    // 环境音
    const keep: string[] = [];
    for (let i = 0; i < msg.ambient.length; i++) {
      const item: AmbientMix = msg.ambient[i];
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
    // Lofi
    if (msg.lofiId.length > 0 && msg.lofiGain > 0) {
      this.graph.setTrack(TrackKind.LOFI, msg.lofiId, msg.lofiGain, ramp);
    } else {
      const lofi: string[] = this.graph.trackIds(TrackKind.LOFI);
      for (let i = 0; i < lofi.length; i++) {
        this.graph.removeTrack(TrackKind.LOFI, lofi[i], ramp);
      }
    }
    if (this.graph.isIdle()) {
      // 什么都没有了：不必再占着渲染器
      this.pause();
    } else {
      this.idleChunks = 0;
    }
  }

  private async startIfNeeded(): Promise<void> {
    if (!this.wantPlay || this.starting) {
      return;
    }
    // 已有循环在跑：什么都不用做，循环下一块自然会渲染出新的混音状态。
    // 这里若重启循环会丢掉预缓冲里的音频，拖推子时听感就是一顿一顿的。
    if (this.loopToken !== 0 && this.renderer && this.renderer.state === audio.AudioState.STATE_RUNNING) {
      this.idleChunks = 0;
      return;
    }
    this.starting = true;
    try {
      const renderer: audio.AudioRenderer = await this.ensureRenderer();
      if (!this.wantPlay) {
        return;
      }
      if (renderer.state !== audio.AudioState.STATE_RUNNING) {
        // 上一次停掉时缓冲区里可能还有旧数据，起播前先排空
        if (renderer.state === audio.AudioState.STATE_PAUSED) {
          await renderer.stop();
        }
        await renderer.start();
      }
      if (!this.wantPlay) {
        return;
      }
      this.queue.length = 0;
      this.idleChunks = 0;
      this.loopToken += 1;
      hilog.info(0x0001, TAG, 'start loop token=%{public}d tracks=%{public}d', this.loopToken,
        this.graph.trackCount());
      this.runLoop(this.loopToken).catch((e: Error): void => {
        hilog.error(0x0001, TAG, 'loop crashed: %{public}s', e.message);
        this.wantPlay = false;
        this.post('error', e.message);
      });
    } catch (e) {
      hilog.error(0x0001, TAG, 'start failed: %{public}s', this.errText(e));
      this.wantPlay = false;
      this.post('error', this.errText(e));
    } finally {
      this.starting = false;
    }
  }

  /** 渲染循环：把混音图按块渲染进预缓冲队列，再逐块阻塞写入渲染器。 */
  private async runLoop(token: number): Promise<void> {
    while (token === this.loopToken && this.wantPlay && this.renderer) {
      const t0: number = Date.now();
      while (this.queue.length < PREBUFFER) {
        const chunk: Int16Array | null = this.obtain();
        if (!chunk) {
          break;
        }
        chunk.set(this.graph.renderChunk());
        this.queue.push(chunk);
        if (this.graph.isIdle()) {
          this.idleChunks += 1;
          if (this.idleChunks > IDLE_LIMIT) {
            break;
          }
        } else {
          this.idleChunks = 0;
        }
      }
      if (this.idleChunks > IDLE_LIMIT) {
        break;
      }
      const next: Int16Array | undefined = this.queue.shift();
      if (!next) {
        break;
      }
      const cost: number = Date.now() - t0;
      try {
        await this.writeChunk(next);
      } catch (e) {
        this.pool.push(next);
        hilog.warn(0x0001, TAG, 'write failed: %{public}s', this.errText(e));
        await MixerWorkerMain.sleep(60);
      }
      // 渲染耗时超过音频时长两倍才有欠载风险；每 5 秒最多报一次，别刷屏
      if (cost > this.chunkMs * 2 && Date.now() - this.lastSlowLog > 5000) {
        this.lastSlowLog = Date.now();
        hilog.warn(0x0001, TAG, 'render block took %{public}dms (budget %{public}dms)', cost,
          Math.round(this.chunkMs));
      }
      // 写入期间发生了暂停 / 打断：丢弃余下数据，不再继续
      if (token !== this.loopToken) {
        return;
      }
    }
    if (token !== this.loopToken) {
      return;
    }
    this.loopToken = 0;
    this.wantPlay = false;
    this.queue.length = 0;
    await this.suspend();
    hilog.info(0x0001, TAG, 'loop ended, renderer idle');
    this.post('idle', '');
  }

  /** 写满一整块；渲染器只收了一部分时继续写剩下的。 */
  private async writeChunk(chunk: Int16Array): Promise<void> {
    const renderer: audio.AudioRenderer | null = this.renderer;
    if (!renderer) {
      return;
    }
    let written: number = 0;
    while (written < chunk.length) {
      const whole: ArrayBuffer = chunk.buffer as ArrayBuffer;
      const buffer: ArrayBuffer = written === 0 ? whole : whole.slice(written * 2);
      const bytes: number = await renderer.write(buffer);
      if (bytes <= 0) {
        break;
      }
      written += Math.floor(bytes / 2);
    }
    this.pool.push(chunk);
  }

  private obtain(): Int16Array | null {
    const item: Int16Array | undefined = this.pool.pop();
    return item === undefined ? null : item;
  }

  private pause(): void {
    this.wantPlay = false;
    this.loopToken = 0;
    this.queue.length = 0;
    this.idleChunks = 0;
    const renderer: audio.AudioRenderer | null = this.renderer;
    if (renderer && (renderer.state === audio.AudioState.STATE_RUNNING
      || renderer.state === audio.AudioState.STATE_PAUSED)) {
      renderer.stop().catch((e: Error): void => {
        hilog.warn(0x0001, TAG, 'stop failed: %{public}s', e.message);
      });
    }
  }

  private async suspend(): Promise<void> {
    const renderer: audio.AudioRenderer | null = this.renderer;
    if (renderer && (renderer.state === audio.AudioState.STATE_RUNNING
      || renderer.state === audio.AudioState.STATE_PAUSED)) {
      try {
        await renderer.stop();
      } catch (_e) {
        // Ignore
      }
    }
  }

  private async release(): Promise<void> {
    this.pause();
    const renderer: audio.AudioRenderer | null = this.renderer;
    this.renderer = null;
    if (renderer) {
      try {
        renderer.release();
      } catch (_e) {
        // Ignore
      }
    }
  }

  private async ensureRenderer(): Promise<audio.AudioRenderer> {
    if (this.renderer) {
      return this.renderer;
    }
    const streamInfo: audio.AudioStreamInfo = {
      samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_48000,
      channels: audio.AudioChannel.CHANNEL_2,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
    };
    const rendererInfo: audio.AudioRendererInfo = {
      usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
      rendererFlags: 0
    };
    const options: audio.AudioRendererOptions = {
      streamInfo: streamInfo,
      rendererInfo: rendererInfo
    };
    const renderer: audio.AudioRenderer = await audio.createAudioRenderer(options);
    renderer.on('audioInterrupt', (event: audio.InterruptEvent): void => {
      this.onInterrupt(event);
    });
    // 音量全部在混音图里做（带平滑），渲染器本身保持单位增益
    renderer.setVolume(1.0);
    this.renderer = renderer;
    hilog.info(0x0001, TAG, 'renderer created, buffer=%{public}d bytes', await renderer.getBufferSize());
    return renderer;
  }

  /**
   * 音频焦点变化。强制型（来电、其他应用起播）系统已经替我们停了渲染器，
   * 这里只需停止供数并通知主线程；共享型需要我们自己停。
   */
  private onInterrupt(event: audio.InterruptEvent): void {
    const hint: number = event.hintType;
    hilog.info(0x0001, TAG, 'interrupt hint=%{public}d force=%{public}d', hint, event.forceType);
    if (hint === audio.InterruptHint.INTERRUPT_HINT_PAUSE || hint === audio.InterruptHint.INTERRUPT_HINT_STOP) {
      this.wantPlay = false;
      this.loopToken = 0;
      this.queue.length = 0;
      if (event.forceType === audio.InterruptForceType.INTERRUPT_SHARE) {
        this.suspend().catch((): void => {
        });
      }
      this.post('interrupted', '');
    } else if (hint === audio.InterruptHint.INTERRUPT_HINT_RESUME) {
      this.post('resumeHint', '');
    } else if (hint === audio.InterruptHint.INTERRUPT_HINT_DUCK) {
      this.post('duck', '');
    } else if (hint === audio.InterruptHint.INTERRUPT_HINT_UNDUCK) {
      this.post('unduck', '');
    }
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout((): void => {
        resolve();
      }, ms);
    });
  }

  private errText(e: Object): string {
    const err: BusinessError = e as BusinessError;
    if (err && err.code !== undefined) {
      return `${err.code}: ${err.message ?? ''}`;
    }
    return JSON.stringify(e);
  }
}
