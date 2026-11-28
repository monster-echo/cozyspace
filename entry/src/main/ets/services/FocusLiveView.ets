import { common, WantAgent, wantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { liveViewManager } from '@kit.LiveViewKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PrefsStore } from 'core-storage';

const TAG: string = 'CozyLiveView';
const KEY_LIVE_ID: string = 'live_view_id';

/** 实况窗要显示的一帧状态。 */
export class LiveFocusState {
  /** 固定区标题，如「专注中 · 学习」 */
  title: string;
  /** 固定区内容：番茄钟是剩余时间，正计时是已专注时间 */
  content: string;
  /** 胶囊副文案：标签或「休息」 */
  tag: string;
  /** 番茄钟剩余毫秒；正计时不用 */
  remainingMs: number;
  /** 正计时已专注毫秒 */
  elapsedMs: number;
  /** 进度 0~100；正计时无进度 */
  progress: number;
  /** 番茄钟倒计时；正计时为 false */
  countdown: boolean;
  paused: boolean;

  constructor(title: string, content: string, tag: string, remainingMs: number, elapsedMs: number,
    progress: number, countdown: boolean, paused: boolean) {
    this.title = title;
    this.content = content;
    this.tag = tag;
    this.remainingMs = remainingMs;
    this.elapsedMs = elapsedMs;
    this.progress = progress;
    this.countdown = countdown;
    this.paused = paused;
  }
}

/**
 * 专注实况窗：番茄钟运行中把剩余时间交给系统，切到别的应用后
 * 通知栏胶囊 / 锁屏实况窗由系统按秒更新，应用进程不需要每秒推一次。
 *
 * 生命周期只在计时阶段变化时调用（开始 / 暂停 / 休息 / 结束），
 * 系统不支持、没开开关或没有场景权限时全部静默降级，不打扰用户。
 */
export class FocusLiveView {
  private context: common.UIAbilityContext | null = null;
  private prefs: PrefsStore | null = null;
  private clickAgent: WantAgent | null = null;
  private id: number = 0;
  private sequence: number = 0;
  private active: boolean = false;
  /** 场景权限没开通时本进程不再重试，避免每次开始都打一次失败日志 */
  private denied: boolean = false;
  private last: LiveFocusState | null = null;
  /** 串行化：开始还没返回就点了暂停时，等开始落地再更新 */
  private chain: Promise<void> = Promise.resolve();

  attach(context: common.UIAbilityContext, prefs: PrefsStore): void {
    this.context = context;
    this.prefs = prefs;
    this.cleanupStale();
  }

  /**
   * 进程被强杀时系统可能留着实况窗（不同机型表现不一致）。
   * 这次启动如果发现上一次留下的 ID，就把它收掉，再进入新的计时。
   */
  private cleanupStale(): void {
    const prefs: PrefsStore | null = this.prefs;
    if (prefs === null) {
      return;
    }
    const stale: number = prefs.getNumber(KEY_LIVE_ID, 0);
    if (stale <= 0) {
      return;
    }
    prefs.remove(KEY_LIVE_ID);
    prefs.flush().catch((): void => {
    });
    this.enqueue((): Promise<void> => this.stopById(stale));
  }

  private async stopById(id: number): Promise<void> {
    try {
      const view: liveViewManager.LiveView = await liveViewManager.getActiveLiveView(id);
      await liveViewManager.stopLiveView(view);
      hilog.info(0x0001, TAG, 'stale live view stopped id=%{public}d', id);
    } catch (e) {
      // 已经结束时 getActiveLiveView 会报 1003500009，忽略即可
      hilog.info(0x0001, TAG, 'stale live view cleanup skipped');
    }
  }

  private remember(id: number): void {
    const prefs: PrefsStore | null = this.prefs;
    if (prefs !== null) {
      prefs.put(KEY_LIVE_ID, id);
      prefs.flush().catch((): void => {
      });
    }
  }

  private forget(): void {
    const prefs: PrefsStore | null = this.prefs;
    if (prefs !== null) {
      prefs.remove(KEY_LIVE_ID);
      prefs.flush().catch((): void => {
      });
    }
  }

  /** 让实况窗显示这一帧；还没创建就创建。 */
  show(state: LiveFocusState): void {
    this.last = state;
    this.enqueue((): Promise<void> => this.apply(state));
  }

  /** 结束实况窗（专注 / 休息结束时调用）。 */
  stop(): void {
    this.enqueue((): Promise<void> => this.end());
  }

  private enqueue(task: () => Promise<void>): void {
    this.chain = this.chain.then(task).catch((e: Error): void => {
      hilog.warn(0x0001, TAG, 'live view task failed %{public}s', e.message);
    });
  }

  private async apply(state: LiveFocusState): Promise<void> {
    if (this.context === null || this.denied) {
      return;
    }
    if (this.active) {
      await this.update(state);
    } else {
      await this.start(state);
    }
  }

  private async start(state: LiveFocusState): Promise<void> {
    try {
      const enabled: boolean = await liveViewManager.isLiveViewEnabled();
      if (!enabled) {
        hilog.info(0x0001, TAG, 'live view disabled on this device');
        return;
      }
      this.id = this.newId();
      this.sequence = 1;
      await this.ensureClickAgent();
      const view: liveViewManager.LiveView = this.build(state, this.sequence);
      const result: liveViewManager.LiveViewResult = await liveViewManager.startLiveView(view);
      if (result.resultCode === 0) {
        this.active = true;
        this.remember(this.id);
        hilog.info(0x0001, TAG, 'live view started id=%{public}d', this.id);
      } else {
        hilog.warn(0x0001, TAG, 'start result=%{public}d %{public}s', result.resultCode, result.message);
      }
    } catch (e) {
      this.onError(e, 'start');
    }
  }

  private async update(state: LiveFocusState): Promise<void> {
    try {
      this.sequence += 1;
      const view: liveViewManager.LiveView = this.build(state, this.sequence);
      const result: liveViewManager.LiveViewResult = await liveViewManager.updateLiveView(view);
      if (result.resultCode !== 0) {
        hilog.warn(0x0001, TAG, 'update result=%{public}d %{public}s', result.resultCode, result.message);
      }
    } catch (e) {
      this.onError(e, 'update');
    }
  }

  private async end(): Promise<void> {
    if (!this.active) {
      this.last = null;
      return;
    }
    const state: LiveFocusState | null = this.last;
    if (!state) {
      this.active = false;
      return;
    }
    try {
      this.sequence += 1;
      const view: liveViewManager.LiveView = this.build(state, this.sequence);
      await liveViewManager.stopLiveView(view);
      this.active = false;
      this.last = null;
      this.forget();
      hilog.info(0x0001, TAG, 'live view stopped');
    } catch (e) {
      this.onError(e, 'stop');
    }
  }

  private onError(e: Object, action: string): void {
    const err = e as BusinessError;
    // 1003500004 未开启 / 1003500005 无场景权限：本进程内不再尝试
    if (err && (err.code === 1003500004 || err.code === 1003500005)) {
      this.denied = true;
    }
    hilog.warn(0x0001, TAG, '%{public}s failed code=%{public}d %{public}s', action,
      err ? err.code : -1, err ? err.message : '');
  }

  private newId(): number {
    const id: number = Math.floor(Date.now() / 1000) % 2000000000;
    return id > 0 ? id : 1;
  }

  private async ensureClickAgent(): Promise<void> {
    if (this.clickAgent !== null || this.context === null) {
      return;
    }
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: this.context.abilityInfo.name
        }],
        operationType: wantAgent.OperationType.START_ABILITY,
        requestCode: 101,
        wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      this.clickAgent = await wantAgent.getWantAgent(info);
    } catch (e) {
      // 点实况窗不跳转不影响计时展示
      hilog.warn(0x0001, TAG, 'wantAgent failed %{public}s', JSON.stringify(e));
    }
  }

  /** 组一帧系统模板：固定区 + 倒计时胶囊。 */
  private build(state: LiveFocusState, sequence: number): liveViewManager.LiveView {
    const primary: liveViewManager.PrimaryData = {
      title: state.title,
      content: [{ text: state.countdown ? `剩余 ${'${placeholder.timer}'}` : state.content }],
      keepTime: 30
    };
    if (state.countdown) {
      const layout: liveViewManager.ProgressLayout = {
        layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_PROGRESS,
        progress: Math.max(0, Math.min(100, Math.round(state.progress))),
        color: '#FF6F62C4',
        backgroundColor: '#33FFFFFF',
        nodeIcons: ['live_node_start.png', 'live_node_end.png']
      };
      primary.layoutData = layout;
    } else {
      // 正计时没有固定总时长，用基础模板，只让固定区与胶囊计数
      const layout: liveViewManager.LayoutData = {
        layoutType: liveViewManager.LayoutType.LAYOUT_TYPE_DEFAULT
      };
      primary.layoutData = layout;
    }
    if (this.clickAgent !== null) {
      primary.clickAction = this.clickAgent;
    }
    const data: liveViewManager.LiveViewData = {
      primary: primary
    };
    if (state.countdown) {
      const capsule: liveViewManager.TimerCapsule = {
        type: liveViewManager.CapsuleType.CAPSULE_TYPE_TIMER,
        status: 1,
        icon: 'live_capsule.png',
        content: state.tag,
        time: state.remainingMs,
        isCountdown: true,
        isPaused: state.paused,
        backgroundColor: '#FF6F62C4'
      };
      data.capsule = capsule;
    } else {
      const capsule: liveViewManager.TextCapsule = {
        type: liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT,
        status: 1,
        icon: 'live_capsule.png',
        title: '专注中',
        content: state.tag,
        backgroundColor: '#FF6F62C4'
      };
      data.capsule = capsule;
    }
    const view: liveViewManager.LiveView = {
      id: this.id,
      event: 'TIMER',
      sequence: sequence,
      isMute: true,
      // 应用进程被系统回收时一并结束，避免留下无人接管的倒计时胶囊
      lifeCycleMode: liveViewManager.LifeCycleMode.AUTO_STOP_WHEN_APP_TERMINATE,
      timer: {
        time: state.countdown ? state.remainingMs : state.elapsedMs,
        isCountdown: state.countdown,
        isPaused: state.paused
      },
      liveViewData: data
    };
    return view;
  }
}
