import { common } from '@kit.AbilityKit';
import { display, window } from '@kit.ArkUI';
import { accessibility } from '@kit.AccessibilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';
import { AmbientDef, AmbientMix, AudioEngine, LofiDef, SoundCatalog } from 'core-audio';
import { ThemeManager, ThemeMode, ThemeModes, ToastQueue } from 'core-shell';
import { Dates, Ids, PrefsStore } from 'core-storage';
import { IapProduct, ProLicense } from 'core-iap';
import { CozyDatabase, TagMinutes } from '../data/CozyDatabase';
import { BackupBundle, BackupCodec, BackupSettings } from '../data/BackupCodec';
import { BUILTIN_TAGS, FocusSession, Limits, MixPreset, MotionMode, TodoItem } from '../data/Types';
import { TimerResult, TimerStage, FocusTimer } from './FocusTimer';
import { FocusLiveView, LiveFocusState } from './FocusLiveView';
import { FocusNotification } from './FocusNotification';
import { CardSnapshot, CozyCard } from './CozyCard';
import { formatClock } from '../common/Format';
import { SceneCatalog } from '../scenes/SceneCatalog';
import { OrnamentDef, Phase, SceneDef, Weather } from '../scenes/SceneTypes';

const TAG: string = 'CozyStore';

/** Preferences 里的键。 */
class Key {
  static readonly PRIVACY: string = 'privacy_ok';
  static readonly HINT_SHOWN: string = 'rain_hint_shown';
  static readonly SCENE: string = 'scene_id';
  static readonly PHASE: string = 'phase';
  static readonly WEATHER: string = 'weather';
  static readonly OWNED: string = 'orn_owned';
  static readonly PLACED: string = 'orn_placed';
  static readonly STARS_SPENT: string = 'stars_spent';
  static readonly AMBIENT: string = 'mix_ambient';
  static readonly LOFI_ID: string = 'lofi_id';
  static readonly LOFI_GAIN: string = 'lofi_gain';
  static readonly PRESETS: string = 'mix_presets';
  static readonly FOCUS_MIN: string = 'focus_minutes';
  static readonly BREAK_MIN: string = 'break_minutes';
  static readonly AUTO_BREAK: string = 'auto_break';
  static readonly KEEP_ON: string = 'keep_screen_on';
  static readonly CHIME: string = 'chime_on';
  static readonly MOTION: string = 'motion_mode';
  static readonly TAGS: string = 'custom_tags';
  static readonly THEME: string = 'theme_mode';
  static readonly TODOS: string = 'todos';
  static readonly AUTO_PHASE: string = 'auto_phase';
}

/** 二级页面的路由。 */
/** 二级页面的路由名：首页的 navDestination 按它分发（NavPathStack，不再用 router 页面栈）。 */
export class Page {
  static readonly STATS: string = 'stats';
  static readonly TODO: string = 'todo';
  static readonly SETTINGS: string = 'settings';
  static readonly PRO: string = 'pro';
  static readonly LEGAL: string = 'legal';
}

/** 半屏面板的种类。 */
export class SheetKind {
  static readonly NONE: string = '';
  static readonly TIMER: string = 'timer';
  static readonly MIXER: string = 'mixer';
  static readonly SCENES: string = 'scenes';
  static readonly TODO: string = 'todo';
  static readonly PRO: string = 'pro';
}

/** Pro 买断商品：商品 ID 要在 AGC 配好后对上。 */
/** 统计页「最近专注」最多展示多少条。 */
const RECENT_LIMIT: number = 12;

export const PRO_PRODUCT: IapProduct = {
  productId: 'cozyspace_pro_lifetime',
  title: '治愈空间 Pro',
  priceText: '¥28',
  description: '一次买断，永久使用'
};

/** 内置的三套混音预设。 */
function builtInPresets(): MixPreset[] {
  return [
    { id: 'builtin_rain_study', name: '雨夜书房', builtIn: true, lofiId: 'lofi_rain_alley', lofiGain: 0.5,
      ambient: [{ id: 'rain_window', gain: 0.7 }] },
    { id: 'builtin_cafe_study', name: '咖啡自习', builtIn: true, lofiId: '', lofiGain: 0,
      ambient: [{ id: 'cafe', gain: 0.65 }, { id: 'pages', gain: 0.35 }, { id: 'keyboard', gain: 0.3 }] },
    { id: 'builtin_fireplace', name: '深夜壁炉', builtIn: true, lofiId: 'lofi_warm_milk', lofiGain: 0.4,
      ambient: [{ id: 'fireplace', gain: 0.7 }] }
  ];
}

/**
 * 全局状态仓库：场景、混音、计时、待办、星光、偏好、Pro 都在这里，界面只读它、调它。
 *
 * 持久化分两处：专注记录在 SQLite（CozyDatabase），其余轻量状态在 Preferences。
 * 偏好字段各自落各自的键，改一个不会牵动别的。
 */
@ObservedV2
export class AppStore {
  private static instance: AppStore | null = null;

  static getInstance(): AppStore {
    if (!AppStore.instance) {
      AppStore.instance = new AppStore();
    }
    return AppStore.instance;
  }

  readonly prefs: PrefsStore = new PrefsStore('cozy_space_prefs');
  readonly engine: AudioEngine = AudioEngine.getInstance();
  readonly db: CozyDatabase = new CozyDatabase();
  readonly timer: FocusTimer = new FocusTimer();
  readonly liveView: FocusLiveView = new FocusLiveView();
  /** 二级页面的导航栈（统计 / 设置 / Pro / 法务） */
  readonly pathStack: NavPathStack = new NavPathStack();
  private context: common.Context | null = null;
  private mainWindow: window.Window | null = null;
  private previewTimer: number = -1;
  private previewAmbient: AmbientMix[] = [];
  private previewLofiId: string = '';
  private previewLofiGain: number = 0;
  private controlsTimer: number = -1;
  private systemReducedMotion: boolean = false;
  private scenePreviewTimer: number = -1;
  private sceneBackup: string[] = [];
  /** 桌面卡片点进来时要执行的动作（focusNow），等数据就绪后消费 */
  private pendingAction: string = '';

  @Trace ready: boolean = false;
  @Trace privacyAccepted: boolean = false;

  // ---- 场景
  @Trace sceneId: string = 'study';
  @Trace phase: Phase = 'night';
  @Trace weather: Weather = 'rain';
  /** 场景时段跟随本机时间（Pro） */
  @Trace autoPhase: boolean = false;
  @Trace owned: string[] = [];
  @Trace placed: string[] = [];
  @Trace starsSpent: number = 0;
  @Trace starsEarned: number = 0;

  // ---- 混音
  @Trace ambient: AmbientMix[] = [];
  @Trace lofiId: string = '';
  @Trace lofiGain: number = 0;
  @Trace customPresets: MixPreset[] = [];
  /** 正在 15 秒试听某个 Pro 声音 */
  @Trace previewing: string = '';

  // ---- 偏好
  @Trace focusMinutes: number = 25;
  @Trace breakMinutes: number = 5;
  @Trace autoBreak: boolean = false;
  @Trace keepScreenOn: boolean = true;
  @Trace chimeOn: boolean = true;
  @Trace motionMode: MotionMode = 'system';
  @Trace customTags: string[] = [];
  @Trace themeMode: ThemeMode = 'system';

  // ---- Pro
  @Trace isPro: boolean = false;
  /** 商店同步到的价格；空串表示还没拿到，UI 不显示本地兜底价 */
  @Trace proPriceText: string = '';

  // ---- 待办
  @Trace todos: TodoItem[] = [];

  // ---- 统计
  @Trace todaySeconds: number = 0;
  @Trace totalFocusSeconds: number = 0;
  @Trace streakDays: number = 0;
  /** 周一到周日的专注分钟数 */
  @Trace weekMinutes: number[] = [0, 0, 0, 0, 0, 0, 0];
  @Trace tagTotals: TagMinutes[] = [];
  /** 最近几条专注记录，时间倒序 */
  @Trace recentSessions: FocusSession[] = [];

  // ---- 界面状态
  @Trace controlsVisible: boolean = true;
  /** 窗口宽度（vp），attachWindow 之后才有值 */
  @Trace windowWidthVp: number = 0;
  /** 状态栏 / 手势条占位：全屏沉浸时控件自己避让 */
  @Trace topInsetVp: number = 0;
  @Trace bottomInsetVp: number = 0;
  @Trace sheet: string = SheetKind.NONE;
  @Trace completion: TimerResult | null = null;
  /** 极简大时钟 / 翻转屏保是否覆盖在首页之上 */
  @Trace clockOpen: boolean = false;
  /** 防烧屏：时钟的微移偏移（vp） */
  @Trace burnShift: number = 0;

  get starBalance(): number {
    return Math.max(0, this.starsEarned - this.starsSpent);
  }

  /** 所有标签：内置 + 自定义。 */
  get allTags(): string[] {
    const tags: string[] = [];
    for (let i = 0; i < BUILTIN_TAGS.length; i++) {
      tags.push(BUILTIN_TAGS[i]);
    }
    for (let i = 0; i < this.customTags.length; i++) {
      if (this.customTags[i].length > 0 && tags.indexOf(this.customTags[i]) < 0) {
        tags.push(this.customTags[i]);
      }
    }
    return tags;
  }

  get presets(): MixPreset[] {
    const all: MixPreset[] = [];
    const built: MixPreset[] = builtInPresets();
    for (let i = 0; i < built.length; i++) {
      all.push(built[i]);
    }
    for (let i = 0; i < this.customPresets.length; i++) {
      all.push(this.customPresets[i]);
    }
    return all;
  }

  // ================================================================ 初始化

  /** 只由 EntryAbility 调用一次（在 loadContent 之前）：读偏好、开数据库、算统计。 */
  async init(context: common.Context): Promise<void> {
    this.context = context;
    this.prefs.openSync(context);
    // 隐私声明由平台隐私托管在应用启动前完成，应用内不再二次拦截。
    this.privacyAccepted = true;
    this.prefs.put(Key.PRIVACY, true);
    this.engine.onSkip = (forward: boolean): void => {
      this.cycleLofi(forward);
    };
    this.timer.onFinish = (result: TimerResult): void => {
      this.onTimerFinish(result);
    };
    this.loadAll();
    try {
      this.systemReducedMotion = accessibility.isAnimationReduceEnabledSync();
    } catch (_e) {
      this.systemReducedMotion = false;
    }
    // 数据库打不开不该拖住整个界面：专注记录暂不可写，其余照常
    try {
      await this.db.open(context);
      await this.refreshStats();
    } catch (e) {
      hilog.error(0x0001, TAG, 'database unavailable: %{public}s', JSON.stringify(e));
    }
    this.ready = true;
    this.publishCard();
    hilog.info(0x0001, TAG, 'init done pro=%{public}s scene=%{public}s', `${this.isPro}`, this.sceneId);
  }

  attachWindow(win: window.Window): void {
    this.mainWindow = win;
    this.measureWindow(win);
    this.measureInsets(win);
    this.applyKeepScreenOn();
    try {
      win.on('windowSizeChange', (): void => {
        this.measureWindow(win);
        this.measureInsets(win);
      });
    } catch (e) {
      // 窗口尺寸只是用来给半屏面板定宽度，取不到就按手机处理
    }
  }

  /** 全屏沉浸下状态栏 / 手势条仍然压在画面上，量一次给控件让位。 */
  private measureInsets(win: window.Window): void {
    const density: number = this.density();
    try {
      const system: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      this.topInsetVp = Math.round(system.topRect.height / density);
    } catch (e) {
      this.topInsetVp = 0;
    }
    try {
      const indicator: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.bottomInsetVp = Math.round(indicator.bottomRect.height / density);
    } catch (e) {
      this.bottomInsetVp = 0;
    }
  }

  /** 记录窗口宽度（vp）：宽屏（平板 / 2in1）上面板与顶栏要限宽居中。 */
  private measureWindow(win: window.Window): void {
    try {
      const density: number = this.density();
      this.windowWidthVp = Math.round(win.getWindowProperties().windowRect.width / density);
    } catch (e) {
      // 保持上一次的值
    }
  }

  private density(): number {
    try {
      const d: display.Display = display.getDefaultDisplaySync();
      return d.densityPixels > 0 ? d.densityPixels : 3;
    } catch (e) {
      return 3;
    }
  }

  /** 当前窗口是否按宽屏（平板横屏 / 2in1）布局。 */
  get isWide(): boolean {
    return this.windowWidthVp >= 600;
  }

  private loadAll(): void {
    const p: PrefsStore = this.prefs;
    this.sceneId = p.getString(Key.SCENE, 'study');
    this.phase = p.getString(Key.PHASE, 'night') as Phase;
    this.weather = p.getString(Key.WEATHER, 'rain') as Weather;
    this.owned = p.getStringSet(Key.OWNED);
    this.placed = p.getStringSet(Key.PLACED);
    this.starsSpent = p.getNumber(Key.STARS_SPENT, 0);
    this.ambient = this.fromJsonList(p.getString(Key.AMBIENT, '[]') as Object) as AmbientMix[];
    this.lofiId = p.getString(Key.LOFI_ID, '');
    this.lofiGain = p.getNumber(Key.LOFI_GAIN, 0);
    this.customPresets = this.fromJsonList(p.getString(Key.PRESETS, '[]') as Object) as MixPreset[];
    this.focusMinutes = p.getNumber(Key.FOCUS_MIN, 25);
    this.breakMinutes = p.getNumber(Key.BREAK_MIN, 5);
    this.autoBreak = p.getBool(Key.AUTO_BREAK, false);
    this.keepScreenOn = p.getBool(Key.KEEP_ON, true);
    this.chimeOn = p.getBool(Key.CHIME, true);
    this.motionMode = p.getString(Key.MOTION, 'system') as MotionMode;
    this.customTags = p.getStringSet(Key.TAGS);
    this.themeMode = p.getString(Key.THEME, 'system') as ThemeMode;
    this.todos = this.fromJsonList(p.getString(Key.TODOS, '[]') as Object) as TodoItem[];
    this.isPro = ProLicense.isPro(p);
    this.autoPhase = p.getBool(Key.AUTO_PHASE, false) && this.isPro;
    // 首次打开：雨夜书房 + 预载一层细雨（默认不出声，等用户点播放）
    if (this.ambient.length === 0 && this.lofiId.length === 0 && !p.getBool(Key.HINT_SHOWN, false)) {
      this.ambient = [{ id: 'rain_window', gain: 0.55 }];
    }
    this.timer.configure(this.focusMinutes, this.breakMinutes);
    // 场景与时段对不上（比如旧数据）时回到默认
    const def: SceneDef = SceneCatalog.find(this.sceneId);
    if (def.weathers.indexOf(this.weather) < 0) {
      this.weather = SceneCatalog.defaultWeather(def.id);
    }
    // 把混音声明给音频引擎；此时不出声，等用户点播放
    this.applyMix(0);
    // 自动时段打开时，首帧就是此刻该有的光线
    if (this.autoPhase) {
      this.phase = SceneCatalog.phaseForDate(new Date());
    }
  }

  /** 首帧前定主题：同步读偏好，避免先浅后深闪一下。在 loadContent 之前调用。 */
  applyBootTheme(context: common.Context): void {
    this.prefs.openSync(context);
    const mode: ThemeMode = ThemeModes.parse(this.prefs.getString(Key.THEME, 'system'));
    this.themeMode = mode;
    ThemeManager.applyMode(mode);
  }

  /**
   * 首次进入的轻提示「点此开启雨声氛围」。
   * 返回 true 表示这是第一次、需要提示；同时落盘，以后不再提示也不再自动预载雨声。
   */
  consumeRainHint(): boolean {
    if (this.prefs.getBool(Key.HINT_SHOWN, false)) {
      return false;
    }
    this.prefs.put(Key.HINT_SHOWN, true);
    this.persistSoon();
    return true;
  }

  private fromJsonList(text: Object): Object[] {
    try {
      return JSON.parse(text as string) as Object[];
    } catch (_e) {
      return [];
    }
  }

  // ================================================================ 场景

  sceneDef(): SceneDef {
    return SceneCatalog.find(this.sceneId);
  }

  /** 选中场景；需要 Pro 而未解锁时返回 false（界面据此开始 15 秒预览）。 */
  selectScene(id: string): boolean {
    const def: SceneDef = SceneCatalog.find(id);
    if (def.isPro && !this.isPro) {
      this.previewScene(def.id);
      return false;
    }
    this.endScenePreview(false);
    this.sceneId = def.id;
    this.phase = this.autoPhase ? SceneCatalog.phaseForDate(new Date()) : SceneCatalog.defaultPhase(def.id);
    this.weather = SceneCatalog.defaultWeather(def.id);
    this.prefs.put(Key.SCENE, def.id);
    this.prefs.put(Key.PHASE, this.phase);
    this.prefs.put(Key.WEATHER, this.weather);
    this.persistSoon();
    this.publishCard();
    return true;
  }

  /** 切换时段；非 Pro 返回 false。手动选时段会关掉「跟随时间」。 */
  setPhase(phase: Phase): boolean {
    if (!this.isPro) {
      return false;
    }
    this.phase = phase;
    this.autoPhase = false;
    this.prefs.put(Key.AUTO_PHASE, false);
    this.prefs.put(Key.PHASE, phase);
    this.persistSoon();
    this.publishCard();
    return true;
  }

  /** 开启 / 关闭「场景跟随本机时间」；非 Pro 返回 false。 */
  setAutoPhase(on: boolean): boolean {
    if (on && !this.isPro) {
      return false;
    }
    this.autoPhase = on;
    this.prefs.put(Key.AUTO_PHASE, on);
    if (on) {
      this.applyAutoPhase();
    }
    this.persistSoon();
    this.publishCard();
    return true;
  }

  /** 到点换光线；返回是否真的换了。 */
  refreshAutoPhase(): boolean {
    if (!this.autoPhase || this.sceneBackup.length > 0) {
      return false;
    }
    return this.applyAutoPhase();
  }

  private applyAutoPhase(): boolean {
    const next: Phase = SceneCatalog.phaseForDate(new Date());
    if (next === this.phase) {
      return false;
    }
    this.phase = next;
    this.prefs.put(Key.PHASE, next);
    this.persistSoon();
    this.publishCard();
    return true;
  }

  /** 切换天气；非 Pro 或该场景不支持时返回 false。 */
  setWeather(weather: Weather): boolean {
    if (!this.isPro || this.sceneDef().weathers.indexOf(weather) < 0) {
      return false;
    }
    this.weather = weather;
    this.prefs.put(Key.WEATHER, weather);
    this.persistSoon();
    this.publishCard();
    return true;
  }

  isPhaseLocked(): boolean {
    return !this.isPro;
  }

  get previewingScene(): string {
    return this.sceneBackup.length > 0 ? this.sceneId : '';
  }

  /** 非 Pro 点了 Pro 场景：临时切过去看 15 秒，之后换回原来的场景。 */
  previewScene(id: string): void {
    if (this.isPro) {
      return;
    }
    this.endScenePreview(true);
    const def: SceneDef = SceneCatalog.find(id);
    this.sceneBackup = [this.sceneId, this.phase, this.weather];
    this.sceneId = def.id;
    this.phase = SceneCatalog.defaultPhase(def.id);
    this.weather = SceneCatalog.defaultWeather(def.id);
    this.scenePreviewTimer = setTimeout((): void => {
      this.endScenePreview(true);
    }, Limits.PREVIEW_SECONDS * 1000);
    ToastQueue.show(`正在预览「${def.name}」· 解锁 Pro 后可一直使用`);
  }

  /** 结束场景预览；restore 为真时换回预览前的场景。 */
  endScenePreview(restore: boolean = true): void {
    if (this.scenePreviewTimer >= 0) {
      clearTimeout(this.scenePreviewTimer);
      this.scenePreviewTimer = -1;
    }
    if (this.sceneBackup.length === 0) {
      return;
    }
    if (restore) {
      this.sceneId = this.sceneBackup[0];
      this.phase = this.sceneBackup[1] as Phase;
      this.weather = this.sceneBackup[2] as Weather;
    }
    this.sceneBackup = [];
    if (restore && this.autoPhase) {
      this.phase = SceneCatalog.phaseForDate(new Date());
    }
    if (restore) {
      this.publishCard();
    }
  }

  ornamentOwned(id: string): boolean {
    return this.owned.indexOf(id) >= 0;
  }

  isPlaced(id: string): boolean {
    return this.placed.indexOf(id) >= 0;
  }

  /** 摆上 / 收起一个已拥有的摆件。 */
  togglePlaced(id: string): void {
    const list: string[] = this.placed.slice();
    const idx: number = list.indexOf(id);
    if (idx >= 0) {
      list.splice(idx, 1);
    } else {
      list.push(id);
    }
    this.placed = list;
    this.prefs.putStringSet(Key.PLACED, list);
    this.persistSoon();
  }

  /**
   * 用星光兑换一个摆件并摆上。
   * 返回 null 表示成功；否则返回不能兑换的原因。
   */
  buyOrnament(id: string): string | null {
    const def: OrnamentDef | null = SceneCatalog.findOrnament(id);
    if (!def) {
      return '没有这个摆件';
    }
    if (this.ornamentOwned(id)) {
      return '已经拥有';
    }
    if (def.isPro && !this.isPro) {
      return '这是 Pro 的高阶摆件';
    }
    if (this.starBalance < def.cost) {
      return `还差 ${def.cost - this.starBalance} 星光`;
    }
    this.starsSpent += def.cost;
    this.owned = this.owned.concat([id]);
    this.placed = this.placed.concat([id]);
    this.prefs.put(Key.STARS_SPENT, this.starsSpent);
    this.prefs.putStringSet(Key.OWNED, this.owned);
    this.prefs.putStringSet(Key.PLACED, this.placed);
    this.persistSoon();
    return null;
  }

  // ================================================================ 混音

  get maxAmbientTracks(): number {
    return this.isPro ? Limits.PRO_AMBIENT_TRACKS : Limits.FREE_AMBIENT_TRACKS;
  }

  ambientGain(id: string): number {
    for (let i = 0; i < this.ambient.length; i++) {
      if (this.ambient[i].id === id) {
        return this.ambient[i].gain;
      }
    }
    return 0;
  }

  isAmbientPro(id: string): boolean {
    const def: AmbientDef | null = SoundCatalog.findAmbient(id);
    return def ? def.isPro : false;
  }

  /**
   * 设置某条环境音的音量（0 = 移除）。
   * 返回 null 表示成功；否则是给用户看的原因（Pro 内容 / 轨数已满）。
   */
  setAmbient(id: string, gain: number): string | null {
    const def: AmbientDef | null = SoundCatalog.findAmbient(id);
    if (!def) {
      return '没有这个声音';
    }
    if (def.isPro && !this.isPro) {
      return 'Pro 声音';
    }
    const list: AmbientMix[] = [];
    let found: boolean = false;
    for (let i = 0; i < this.ambient.length; i++) {
      if (this.ambient[i].id === id) {
        found = true;
        if (gain > 0) {
          list.push({ id: id, gain: gain });
        }
      } else if (this.ambient[i].gain > 0) {
        list.push(this.ambient[i]);
      }
    }
    if (!found && gain > 0) {
      if (list.length >= this.maxAmbientTracks) {
        return this.isPro ? `最多同时叠加 ${Limits.PRO_AMBIENT_TRACKS} 轨` : `免费版最多 ${Limits.FREE_AMBIENT_TRACKS} 轨，Pro 可叠加 4 轨`;
      }
      list.push({ id: id, gain: gain });
    }
    this.ambient = list;
    this.applyMix();
    this.persistSoon();
    return null;
  }

  /** 点一下开关一条环境音：开着就关，关着就按默认音量打开。 */
  toggleAmbient(id: string): void {
    const current: number = this.ambientGain(id);
    if (current > 0) {
      this.setAmbient(id, 0);
      return;
    }
    const message: string | null = this.setAmbient(id, 0.6);
    if (message) {
      if (this.isAmbientPro(id) && !this.isPro) {
        this.startPreview('amb', id);
      } else {
        ToastQueue.show(message);
      }
    } else if (!this.engine.isPlaying) {
      this.engine.play().catch((): void => {
      });
    }
  }

  setLofi(id: string, gain: number): void {
    this.lofiId = gain > 0 ? id : '';
    this.lofiGain = gain > 0 ? gain : 0;
    this.applyMix();
    this.persistSoon();
  }

  /** 点一下选台：再点同一个台就关掉。 */
  toggleLofi(id: string): void {
    const def: LofiDef | null = SoundCatalog.findLofi(id);
    if (!def) {
      return;
    }
    if (def.isPro && !this.isPro) {
      if (this.lofiId === id && this.previewing.length > 0) {
        this.endPreview();
      } else {
        this.startPreview('lofi', id);
      }
      return;
    }
    if (this.lofiId === id) {
      this.setLofi(id, 0);
      return;
    }
    this.endPreview(false);
    this.setLofi(id, 0.6);
    if (!this.engine.isPlaying) {
      this.engine.play().catch((): void => {
      });
    }
  }

  /** 锁屏 / 控制中心的「上一台 / 下一台」。 */
  cycleLofi(forward: boolean): void {
    const all: LofiDef[] = SoundCatalog.lofi;
    const usable: LofiDef[] = [];
    for (let i = 0; i < all.length; i++) {
      if (this.isPro || !all[i].isPro) {
        usable.push(all[i]);
      }
    }
    if (usable.length === 0) {
      return;
    }
    let idx: number = -1;
    for (let i = 0; i < usable.length; i++) {
      if (usable[i].id === this.lofiId) {
        idx = i;
      }
    }
    idx = forward ? (idx + 1) % usable.length : (idx - 1 + usable.length) % usable.length;
    this.setLofi(usable[idx].id, this.lofiGain > 0 ? this.lofiGain : 0.6);
    ToastQueue.show(usable[idx].name);
  }

  /** 把当前混音声明给音频引擎。 */
  applyMix(rampMs: number = 350): void {
    this.engine.updateMix(this.ambient, this.lofiId, this.lofiGain, rampMs);
  }

  get hasSound(): boolean {
    return this.engine.hasSound();
  }

  togglePlayback(): void {
    if (this.engine.isPlaying) {
      this.engine.pause().catch((): void => {
      });
    } else if (this.hasSound) {
      this.engine.play().catch((): void => {
      });
    } else {
      this.openSheet(SheetKind.MIXER);
    }
  }

  /** 开始 15 秒试听一个 Pro 声音；试听期间临时替换当前混音。 */
  startPreview(kind: string, id: string): void {
    this.endPreview(false);
    this.previewAmbient = this.ambient;
    this.previewLofiId = this.lofiId;
    this.previewLofiGain = this.lofiGain;
    this.previewing = id;
    if (kind === 'amb') {
      this.engine.updateMix([{ id: id, gain: 0.85 }], '', 0, 250);
    } else {
      this.engine.updateMix([], id, 0.85, 250);
    }
    this.engine.play().catch((): void => {
    });
    this.previewTimer = setTimeout((): void => {
      this.endPreview(true);
    }, Limits.PREVIEW_SECONDS * 1000);
  }

  /** 结束试听；restore 为真时把原来的混音还回去。 */
  endPreview(restore: boolean = true): void {
    if (this.previewTimer >= 0) {
      clearTimeout(this.previewTimer);
      this.previewTimer = -1;
    }
    if (this.previewing.length === 0) {
      return;
    }
    this.previewing = '';
    if (!restore) {
      return;
    }
    this.ambient = this.previewAmbient;
    this.lofiId = this.previewLofiId;
    this.lofiGain = this.previewLofiGain;
    this.applyMix(500);
    if (!this.hasSound) {
      this.engine.pause().catch((): void => {
      });
    }
  }

  // ---- 预设

  get canSavePreset(): boolean {
    return this.isPro || this.customPresets.length < Limits.FREE_PRESETS;
  }

  /** 把当前混音存成预设。返回 null 表示成功。 */
  savePreset(name: string): string | null {
    if (!this.hasSound) {
      return '先调出想要的声音再保存';
    }
    if (!this.canSavePreset) {
      return `免费版最多保存 ${Limits.FREE_PRESETS} 个混音预设，Pro 不限`;
    }
    const preset: MixPreset = {
      id: Ids.newId(),
      name: name.length > 0 ? name : `我的配方 ${this.customPresets.length + 1}`,
      builtIn: false,
      lofiId: this.lofiId,
      lofiGain: this.lofiGain,
      ambient: this.ambient
    };
    this.customPresets = this.customPresets.concat([preset]);
    this.persistSoon();
    return null;
  }

  applyPreset(preset: MixPreset): string | null {
    // 预设里有 Pro 内容而当前不是 Pro：只提示，不套用
    if (!this.isPro) {
      for (let i = 0; i < preset.ambient.length; i++) {
        if (this.isAmbientPro(preset.ambient[i].id)) {
          return '这套预设包含 Pro 声音';
        }
      }
      if (preset.lofiId.length > 0) {
        const lofi: LofiDef | null = SoundCatalog.findLofi(preset.lofiId);
        if (lofi && lofi.isPro) {
          return '这套预设包含 Pro 电台';
        }
      }
    }
    this.endPreview(false);
    this.ambient = preset.ambient.slice();
    this.lofiId = preset.lofiId;
    this.lofiGain = preset.lofiGain;
    this.applyMix();
    this.persistSoon();
    if (!this.engine.isPlaying) {
      this.engine.play().catch((): void => {
      });
    }
    return null;
  }

  deletePreset(id: string): void {
    const list: MixPreset[] = [];
    for (let i = 0; i < this.customPresets.length; i++) {
      if (this.customPresets[i].id !== id) {
        list.push(this.customPresets[i]);
      }
    }
    this.customPresets = list;
    this.persistSoon();
  }

  // ================================================================ 计时

  startFocus(): void {
    this.timer.start();
    this.syncLiveView();
    if (this.context) {
      FocusNotification.request(this.context as common.UIAbilityContext).catch((): void => {});
    }
    // 北极星流程：一次点击开始专注，同时把当前氛围音带起来
    if (this.hasSound && !this.engine.isPlaying) {
      this.engine.play().catch((): void => {
      });
    }
    this.applyKeepScreenOn();
    this.publishCard();
    // 开始专注后重新计时：5 秒无操作，坞与顶栏淡出，只留极简时钟
    this.wakeControls();
    ToastQueue.show('专注中 · 轻点画面可随时暂停');
  }

  toggleFocusPause(): void {
    if (this.timer.stage === TimerStage.FOCUSING) {
      this.timer.pause();
    } else if (this.timer.stage === TimerStage.PAUSED) {
      this.timer.resume();
    } else if (this.timer.stage === TimerStage.BREAK) {
      this.timer.pause();
    } else if (this.timer.stage === TimerStage.BREAK_PAUSED) {
      this.timer.resume();
    } else {
      this.startFocus();
      return;
    }
    this.syncLiveView();
    this.applyKeepScreenOn();
    this.publishCard();
  }

  stopFocus(): void {
    this.timer.stopEarly();
    this.liveView.stop();
    this.applyKeepScreenOn();
    this.publishCard();
  }

  startBreak(): void {
    this.completion = null;
    this.timer.startBreak();
    this.syncLiveView();
    this.applyKeepScreenOn();
    this.publishCard();
  }

  skipBreak(): void {
    this.completion = null;
    this.timer.skipBreak();
    this.liveView.stop();
    this.applyKeepScreenOn();
    this.publishCard();
  }

  /** 只收起完成卡，计时状态不变（开着自动休息时休息继续走）。 */
  dismissCompletion(): void {
    this.completion = null;
    this.wakeControls();
  }

  /** 完成卡上的「继续专注」：不休息，直接回到空闲等着开始下一轮。 */
  continueFocus(): void {
    this.completion = null;
    this.timer.stage = TimerStage.IDLE;
    this.timer.applyIdleDisplay();
    this.liveView.stop();
    this.applyKeepScreenOn();
    this.publishCard();
    this.wakeControls();
  }

  setTag(tag: string): void {
    this.timer.tag = tag;
    if (this.timer.stage !== TimerStage.IDLE) {
      this.syncLiveView();
    }
  }

  /** 把计时阶段推给实况窗：开始 / 暂停 / 休息 / 结束各一次，秒数交给系统走。 */
  private syncLiveView(): void {
    const t: FocusTimer = this.timer;
    if (t.stage === TimerStage.FOCUSING || t.stage === TimerStage.PAUSED) {
      const paused: boolean = t.stage === TimerStage.PAUSED;
      const countdown: boolean = t.mode === 'pomodoro';
      if (countdown) {
        const totalMs: number = this.focusMinutes * 60 * 1000;
        const remainMs: number = Math.max(0, t.remaining) * 1000;
        this.liveView.show(new LiveFocusState(
          paused ? `专注已暂停 · ${t.tag}` : `专注中 · ${t.tag}`,
          formatClock(t.remaining), t.tag, remainMs, totalMs - remainMs, t.progress * 100, true, paused));
      } else {
        this.liveView.show(new LiveFocusState(
          paused ? `专注已暂停 · ${t.tag}` : `专注中 · ${t.tag}`,
          formatClock(t.elapsed), t.tag, 0, t.elapsed * 1000, 0, false, paused));
      }
      return;
    }
    if (t.stage === TimerStage.BREAK || t.stage === TimerStage.BREAK_PAUSED) {
      const paused: boolean = t.stage === TimerStage.BREAK_PAUSED;
      const total: number = Math.max(1, this.breakMinutes * 60);
      this.liveView.show(new LiveFocusState(
        paused ? '休息已暂停' : '休息一下',
        formatClock(t.breakRemaining), '休息', Math.max(0, t.breakRemaining) * 1000, 0,
        (1 - t.breakRemaining / total) * 100, true, paused));
      return;
    }
    this.liveView.stop();
  }

  setFocusMinutes(minutes: number): void {
    this.focusMinutes = minutes;
    this.prefs.put(Key.FOCUS_MIN, minutes);
    this.persistSoon();
    this.timer.configure(minutes, this.breakMinutes);
  }

  setBreakMinutes(minutes: number): void {
    this.breakMinutes = minutes;
    this.prefs.put(Key.BREAK_MIN, minutes);
    this.persistSoon();
    this.timer.configure(this.focusMinutes, minutes);
  }

  private onTimerFinish(result: TimerResult): void {
    if (result.kind === 'break') {
      this.liveView.stop();
      if (this.chimeOn) {
        this.engine.playSfx('chime_break_done');
      }
      ToastQueue.show('休息结束，随时可以开始下一轮');
      this.applyKeepScreenOn();
      this.publishCard();
      return;
    }
    // 专注：满一分钟才入库
    const record: boolean = result.seconds >= Limits.MIN_SESSION_SECONDS;
    if (record) {
      const session: FocusSession = {
        id: Ids.newId(),
        tag: result.tag,
        mode: result.mode,
        plannedMinutes: result.plannedMinutes,
        actualSeconds: result.seconds,
        sceneId: this.sceneId,
        // 正计时没有终点，只要专注过就算完成；番茄钟以走满为准
        completed: result.mode === 'countup' ? true : result.completed,
        startedAt: Date.now() - result.seconds * 1000,
        endedAt: Date.now()
      };
      this.db.insertSession(session).then((): void => {
        this.refreshStats().catch((): void => {
        });
      }).catch((e: Error): void => {
        hilog.error(0x0001, TAG, 'insert session failed %{public}s', e.message);
      });
      this.starsEarned += Math.floor(result.seconds / 60);
    }
    if (result.completed) {
      if (this.chimeOn) {
        this.engine.playSfx('chime_focus_done');
      }
      if (this.context) {
        FocusNotification.publish(Math.floor(result.seconds / 60));
      }
      this.completion = result;
      if (this.autoBreak) {
        this.timer.startBreak();
        this.syncLiveView();
      } else {
        this.liveView.stop();
      }
    } else {
      this.liveView.stop();
      ToastQueue.show(record ? `已记录 ${Math.floor(result.seconds / 60)} 分钟专注` : '不足 1 分钟，这次没有记录');
    }
    this.applyKeepScreenOn();
    this.publishCard();
  }

  // ================================================================ 待办

  addTodo(title: string): void {
    const text: string = title.trim();
    if (text.length === 0) {
      return;
    }
    const item: TodoItem = { id: Ids.newId(), title: text, done: false, createdAt: Date.now() };
    this.todos = this.todos.concat([item]);
    this.persistSoon();
  }

  toggleTodo(id: string): void {
    const list: TodoItem[] = [];
    let becameDone: boolean = false;
    for (let i = 0; i < this.todos.length; i++) {
      const t: TodoItem = this.todos[i];
      if (t.id === id) {
        const updated: TodoItem = { id: t.id, title: t.title, done: !t.done, createdAt: t.createdAt };
        list.push(updated);
        becameDone = updated.done;
      } else {
        list.push(t);
      }
    }
    this.todos = list;
    if (becameDone && this.chimeOn) {
      this.engine.playSfx('tick_todo');
    }
    this.persistSoon();
  }

  removeTodo(id: string): void {
    const list: TodoItem[] = [];
    for (let i = 0; i < this.todos.length; i++) {
      if (this.todos[i].id !== id) {
        list.push(this.todos[i]);
      }
    }
    this.todos = list;
    this.persistSoon();
  }

  clearDoneTodos(): void {
    const list: TodoItem[] = [];
    for (let i = 0; i < this.todos.length; i++) {
      if (!this.todos[i].done) {
        list.push(this.todos[i]);
      }
    }
    this.todos = list;
    this.persistSoon();
  }

  /** 跨天了：前一天及更早的「已完成」自动清掉；没完成的留着。 */
  rolloverTodos(): void {
    const today: string = Dates.todayKey();
    const list: TodoItem[] = [];
    let cleaned: number = 0;
    for (let i = 0; i < this.todos.length; i++) {
      const t: TodoItem = this.todos[i];
      const stale: boolean = Dates.keyOf(new Date(t.createdAt)) !== today;
      if (stale && t.done) {
        cleaned += 1;
      } else {
        list.push(t);
      }
    }
    if (cleaned > 0) {
      this.todos = list;
      this.persistSoon();
      ToastQueue.show(`已清理昨天完成的 ${cleaned} 件事`);
    }
  }

  // ================================================================ 偏好

  setAutoBreak(on: boolean): void {
    this.autoBreak = on;
    this.prefs.put(Key.AUTO_BREAK, on);
    this.persistSoon();
  }

  setKeepScreenOn(on: boolean): void {
    this.keepScreenOn = on;
    this.prefs.put(Key.KEEP_ON, on);
    this.persistSoon();
    this.applyKeepScreenOn();
  }

  setChimeOn(on: boolean): void {
    this.chimeOn = on;
    this.prefs.put(Key.CHIME, on);
    this.persistSoon();
  }

  setMotionMode(mode: MotionMode): void {
    this.motionMode = mode;
    this.prefs.put(Key.MOTION, mode);
    this.persistSoon();
  }

  /** 场景的微动效要不要跑。 */
  motionEnabled(): boolean {
    if (this.motionMode === 'on') {
      return true;
    }
    if (this.motionMode === 'off') {
      return false;
    }
    return !this.systemReducedMotion;
  }

  /** 「减弱动态效果」跟随系统：回到前台时重新读一次系统开关。 */
  refreshSystemMotion(): void {
    try {
      this.systemReducedMotion = accessibility.isAnimationReduceEnabledSync();
    } catch (_e) {
      this.systemReducedMotion = false;
    }
  }

  setThemeMode(mode: ThemeMode): void {
    this.themeMode = mode;
    this.prefs.put(Key.THEME, mode);
    this.persistSoon();
  }

  addCustomTag(tag: string): void {
    const text: string = tag.trim();
    if (text.length === 0 || this.customTags.indexOf(text) >= 0 || this.allTags.length >= 8) {
      return;
    }
    this.customTags = this.customTags.concat([text]);
    this.prefs.putStringSet(Key.TAGS, this.customTags);
    this.persistSoon();
  }

  removeCustomTag(tag: string): void {
    const list: string[] = [];
    for (let i = 0; i < this.customTags.length; i++) {
      if (this.customTags[i] !== tag) {
        list.push(this.customTags[i]);
      }
    }
    this.customTags = list;
    this.prefs.putStringSet(Key.TAGS, list);
    this.persistSoon();
  }

  /** 专注进行中且用户开着常亮时，屏幕不熄；大时钟打开时始终常亮。 */
  applyKeepScreenOn(): void {
    const win: window.Window | null = this.mainWindow;
    if (!win) {
      return;
    }
    const keep: boolean = this.clockOpen || (this.keepScreenOn && this.timer.stage !== TimerStage.IDLE);
    win.setWindowKeepScreenOn(keep).catch((e: Error): void => {
      hilog.warn(0x0001, TAG, 'keepScreenOn failed %{public}s', e.message);
    });
  }

  // ================================================================ Pro

  /** 从持久化里重读 Pro 状态（购买 / 恢复后调用）。 */
  refreshPro(): void {
    this.isPro = ProLicense.isPro(this.prefs);
    if (this.isPro) {
      this.endPreview(false);
      // 刚解锁：正在预览的 Pro 场景直接留下来
      this.sceneBackup = [];
      if (this.scenePreviewTimer >= 0) {
        clearTimeout(this.scenePreviewTimer);
        this.scenePreviewTimer = -1;
      }
      this.persistAll();
    }
  }

  /** 需要解锁才能继续的操作：已解锁就立刻执行，否则先开预览。 */
  requirePro(action: () => void): void {
    if (this.isPro) {
      action();
      return;
    }
    this.openSheet(SheetKind.PRO);
  }

  // ================================================================ 统计

  async refreshStats(): Promise<void> {
    const sessions: FocusSession[] = await this.db.allSessions();
    const todayKey: string = Dates.todayKey();
    const parsedToday: Date | null = Dates.parseKey(todayKey);
    const todayStart: Date = parsedToday ? parsedToday : new Date();
    const weekStart: Date = new Date(todayStart.getTime() - Dates.weekdayIndex(todayStart) * 86400000);
    const week: number[] = [0, 0, 0, 0, 0, 0, 0];
    const byTag: Map<string, number> = new Map<string, number>();
    const daySet: Set<string> = new Set<string>();
    let total: number = 0;
    let today: number = 0;
    for (let i = 0; i < sessions.length; i++) {
      const s: FocusSession = sessions[i];
      total += s.actualSeconds;
      const day: Date = new Date(s.startedAt);
      const key: string = Dates.keyOf(day);
      daySet.add(key);
      if (key === todayKey) {
        today += s.actualSeconds;
      }
      if (day.getTime() >= weekStart.getTime()) {
        week[Dates.weekdayIndex(day)] += Math.round(s.actualSeconds / 60);
      }
      const prev: number | undefined = byTag.get(s.tag);
      byTag.set(s.tag, (prev === undefined ? 0 : prev) + s.actualSeconds);
    }
    // 连续陪伴天数：今天没专注也不算断，从昨天往前数
    let streak: number = 0;
    let cursor: Date = daySet.has(todayKey) ? todayStart : new Date(todayStart.getTime() - 86400000);
    while (daySet.has(Dates.keyOf(cursor)) && streak < 3650) {
      streak += 1;
      cursor = new Date(cursor.getTime() - 86400000);
    }
    this.todaySeconds = today;
    this.totalFocusSeconds = total;
    this.starsEarned = Math.floor(total / 60);
    this.streakDays = streak;
    this.weekMinutes = week;
    const tags: TagMinutes[] = [];
    byTag.forEach((seconds: number, tag: string): void => {
      tags.push(new TagMinutes(tag, seconds));
    });
    tags.sort((a: TagMinutes, b: TagMinutes): number => b.seconds - a.seconds);
    this.tagTotals = tags;
    // 最近几条按时间倒序，给统计页的「最近专注」列表用
    const recent: FocusSession[] = sessions.slice();
    recent.sort((a: FocusSession, b: FocusSession): number => b.startedAt - a.startedAt);
    this.recentSessions = recent.slice(0, RECENT_LIMIT);
    this.publishCard();
  }

  /** 把今日专注与上次场景写进桌面卡片快照。 */
  private publishCard(): void {
    const ctx: common.Context | null = this.context;
    if (!this.privacyAccepted || ctx === null) {
      return;
    }
    const stage: string = this.timer.stage;
    const focusing: boolean = stage === TimerStage.FOCUSING || stage === TimerStage.PAUSED ||
      stage === TimerStage.BREAK || stage === TimerStage.BREAK_PAUSED;
    let hint: string = '点按开始专注';
    if (stage === TimerStage.PAUSED || stage === TimerStage.BREAK_PAUSED) {
      hint = '已暂停 · 点按继续';
    } else if (stage === TimerStage.BREAK) {
      hint = '休息中 · 点按回到计时';
    } else if (focusing) {
      hint = '专注中 · 点按回到计时';
    } else if (this.todaySeconds > 0) {
      hint = '点按再专注一轮';
    }
    const snapshot: CardSnapshot = {
      hasToday: this.todaySeconds > 0,
      todayMinutes: Math.floor(this.todaySeconds / 60),
      streakDays: this.streakDays,
      sceneName: this.sceneDef().name,
      sceneTint: SceneCatalog.tint(this.sceneId, this.phase),
      phaseName: SceneCatalog.phaseName(this.phase),
      focusing: focusing,
      hint: hint
    };
    CozyCard.publish(ctx, this.prefs, snapshot);
  }

  /** 桌面卡片 / 外部入口带进来的动作用这个入口排队。 */
  setPendingAction(action: string): void {
    if (action.length === 0) {
      return;
    }
    this.pendingAction = action;
    if (this.ready && this.privacyAccepted) {
      this.consumePendingAction();
    }
  }

  /** 数据与隐私都就绪后执行卡片动作；只消费一次。 */
  consumePendingAction(): void {
    const action: string = this.pendingAction;
    this.pendingAction = '';
    if (action !== 'focusNow') {
      return;
    }
    if (this.timer.stage === TimerStage.IDLE || this.timer.stage === TimerStage.DONE) {
      this.startFocus();
    } else if (this.timer.stage === TimerStage.PAUSED) {
      this.toggleFocusPause();
    }
  }

  /** 删除一条专注记录（统计页「最近专注」里逐条删），然后重算统计。 */
  async deleteSession(id: string): Promise<void> {
    await this.db.deleteSession(id);
    await this.refreshStats();
  }

  // ================================================================ 界面状态

  /** 轻点画面：显示悬浮控件，并重置 5 秒自动隐藏的倒计时。 */
  wakeControls(): void {
    this.controlsVisible = true;
    this.scheduleControlsHide();
  }

  private scheduleControlsHide(): void {
    if (this.controlsTimer >= 0) {
      clearTimeout(this.controlsTimer);
    }
    this.controlsTimer = setTimeout((): void => {
      // 面板开着时不隐藏，免得面板背后先空掉
      if (this.sheet === SheetKind.NONE) {
        this.controlsVisible = false;
      }
      this.controlsTimer = -1;
    }, 5000);
  }

  openSheet(sheet: string): void {
    this.controlsVisible = true;
    if (this.controlsTimer >= 0) {
      clearTimeout(this.controlsTimer);
      this.controlsTimer = -1;
    }
    this.sheet = sheet;
  }

  closeSheet(): void {
    this.endPreview();
    this.sheet = SheetKind.NONE;
    this.wakeControls();
  }

  /** 打开极简大时钟：收起面板、保持常亮；计时照常走。 */
  openClock(): void {
    this.sheet = SheetKind.NONE;
    this.clockOpen = true;
    this.applyKeepScreenOn();
  }

  /** 轻点任意处退出大时钟，回到原来的场景。 */
  closeClock(): void {
    this.clockOpen = false;
    this.applyKeepScreenOn();
    this.wakeControls();
  }

  /** 打开二级页面：name 取 'stats' / 'settings' / 'pro' / 'legal'。 */
  openPage(name: string, param: Object | null = null): void {
    this.controlsVisible = true;
    if (this.controlsTimer >= 0) {
      clearTimeout(this.controlsTimer);
      this.controlsTimer = -1;
    }
    if (param) {
      this.pathStack.pushPath({ name: name, param: param });
    } else {
      this.pathStack.pushPath({ name: name });
    }
  }

  /** 每 15 分钟挪 1~2vp，防 OLED 烧屏。 */
  tickBurnShift(): void {
    this.burnShift = this.burnShift === 0 ? 1.5 : (this.burnShift > 0 ? -1 : 0);
  }

  onForeground(): void {
    this.timer.refresh();
    this.rolloverTodos();
    this.refreshSystemMotion();
    this.refreshAutoPhase();
    this.refreshStats().catch((): void => {
    });
    this.wakeControls();
  }

  /**
   * 系统栏配色。首页铺满全屏、系统栏压在场景上：白昼场景墙色偏亮用深色图标，
   * 黄昏 / 夜晚用白色；二级页盖上来后交还给主题（restoreChrome）。
   */
  applyBars(navBarVisible: boolean): void {
    if (navBarVisible) {
      // 场景铺满全屏：系统栏压一层深色底，白字白图标，昼夜场景都看得清
      ThemeManager.setImmersive(true, '#161B2C', '#FFFFFF');
    } else {
      ThemeManager.restoreChrome();
    }
  }

  /** 退到后台：把节流中的落盘立刻写完，防止被系统回收时丢最近 400ms 的改动。 */
  onBackground(): void {
    if (this.flushTimer >= 0) {
      clearTimeout(this.flushTimer);
      this.flushTimer = -1;
    }
    if (this.controlsTimer >= 0) {
      clearTimeout(this.controlsTimer);
      this.controlsTimer = -1;
    }
    this.publishCard();
    this.persistAll();
  }

  // ================================================================ 备份

  private buildBundle(): BackupBundle {
    return {
      app: BackupCodec.APP,
      version: BackupCodec.VERSION,
      exportedAt: Date.now(),
      sessions: [],
      todos: this.todos,
      presets: this.customPresets,
      ownedOrnaments: this.owned,
      placedOrnaments: this.placed,
      starsSpent: this.starsSpent,
      settings: {
        focusMinutes: this.focusMinutes,
        breakMinutes: this.breakMinutes,
        autoBreak: this.autoBreak,
        keepScreenOn: this.keepScreenOn,
        chimeOn: this.chimeOn,
        motionMode: this.motionMode,
        customTags: this.customTags,
        sceneId: this.sceneId,
        phase: this.phase,
        weather: this.weather,
        autoPhase: this.autoPhase,
        ambient: this.ambient,
        lofiId: this.lofiId,
        lofiGain: this.lofiGain
      }
    };
  }

  /** 备份导出：系统保存面板 → 写 JSON。返回提示文字。 */
  async exportBackup(ctx: common.Context): Promise<string> {
    const bundle: BackupBundle = this.buildBundle();
    bundle.sessions = await this.db.allSessions();
    const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const name: string = `CozySpace_备份_${Dates.todayKey().replace(/-/g, '')}.json`;
    const options: picker.DocumentSaveOptions = { newFileNames: [name] };
    const uris: string[] = await docPicker.save(options);
    if (!uris || uris.length === 0) {
      return '已取消导出';
    }
    const file: fs.File = fs.openSync(uris[0], fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    const bytes: Uint8Array = util.TextEncoder.create('utf-8').encodeInto(BackupCodec.encode(bundle));
    fs.writeSync(file.fd, bytes.buffer);
    fs.closeSync(file);
    return `已导出 ${bundle.sessions.length} 条专注记录`;
  }

  /** 选一个备份文件并解析，返回 null 表示用户取消或文件无效。 */
  async pickBackup(ctx: common.Context): Promise<BackupBundle | null> {
    const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const options: picker.DocumentSelectOptions = { maxSelectNumber: 1 };
    const uris: string[] = await docPicker.select(options);
    if (!uris || uris.length === 0) {
      return null;
    }
    const file: fs.File = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
    try {
      const size: number = fs.statSync(file.fd).size;
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      fs.readSync(file.fd, buffer);
      const text: string = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buffer));
      return BackupCodec.decode(text);
    } finally {
      fs.closeSync(file);
    }
  }

  /**
   * 从备份恢复。merge = true 时把记录并进来；false 时先清空再写（覆盖）。
   * 返回提示文字。
   */
  async restoreBackup(bundle: BackupBundle, merge: boolean): Promise<string> {
    if (!merge) {
      await this.db.clearAll();
    }
    await this.db.replaceAll(bundle.sessions);
    if (!merge) {
      this.todos = bundle.todos;
      this.customPresets = bundle.presets;
      this.owned = bundle.ownedOrnaments;
      this.placed = bundle.placedOrnaments;
      this.starsSpent = bundle.starsSpent;
    } else {
      this.todos = this.todos.concat(bundle.todos);
      this.customPresets = this.customPresets.concat(bundle.presets);
      this.owned = this.mergeUnique(this.owned, bundle.ownedOrnaments);
      this.placed = this.mergeUnique(this.placed, bundle.placedOrnaments);
    }
    const s: BackupSettings = bundle.settings;
    if (!merge) {
      this.focusMinutes = s.focusMinutes;
      this.breakMinutes = s.breakMinutes;
      this.autoBreak = s.autoBreak;
      this.keepScreenOn = s.keepScreenOn;
      this.chimeOn = s.chimeOn;
      this.motionMode = s.motionMode as MotionMode;
      this.customTags = s.customTags;
      this.sceneId = s.sceneId;
      this.phase = s.phase as Phase;
      this.weather = s.weather as Weather;
      this.autoPhase = s.autoPhase === true && this.isPro;
      this.prefs.put(Key.AUTO_PHASE, this.autoPhase);
      this.ambient = s.ambient;
      this.lofiId = s.lofiId;
      this.lofiGain = s.lofiGain;
    }
    this.persistAll();
    this.timer.configure(this.focusMinutes, this.breakMinutes);
    this.applyMix();
    this.applyKeepScreenOn();
    await this.refreshStats();
    return merge
      ? `已合并 ${bundle.sessions.length} 条专注记录`
      : `已恢复 ${bundle.sessions.length} 条专注记录、${bundle.todos.length} 条待办`;
  }

  private mergeUnique(base: string[], extra: string[]): string[] {
    const out: string[] = base.slice();
    for (let i = 0; i < extra.length; i++) {
      if (out.indexOf(extra[i]) < 0) {
        out.push(extra[i]);
      }
    }
    return out;
  }

  // ================================================================ 持久化

  private flushTimer: number = -1;

  /** 混音 / 预设 / 待办的落盘节流：拖推子时每秒可能改几十次，没必要每次都写文件。 */
  private persistSoon(): void {
    if (this.flushTimer >= 0) {
      return;
    }
    this.flushTimer = setTimeout((): void => {
      this.flushTimer = -1;
      this.persistAll();
    }, 400);
  }

  private persistAll(): void {
    const p: PrefsStore = this.prefs;
    p.put(Key.AMBIENT, JSON.stringify(this.ambient));
    p.put(Key.LOFI_ID, this.lofiId);
    p.put(Key.LOFI_GAIN, this.lofiGain);
    p.put(Key.PRESETS, JSON.stringify(this.customPresets));
    p.put(Key.TODOS, JSON.stringify(this.todos));
    p.putStringSet(Key.OWNED, this.owned);
    p.putStringSet(Key.PLACED, this.placed);
    p.put(Key.STARS_SPENT, this.starsSpent);
    p.flush().catch((): void => {
    });
  }
}
