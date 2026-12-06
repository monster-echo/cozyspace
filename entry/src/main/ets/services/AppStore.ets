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
import {
  BUILTIN_TAGS,
  FocusSession,
  Limits,
  MAX_ACTIVE_TODOS,
  MixPreset,
  MotionMode,
  TodoItem,
  TodoPriority
} from '../data/Types';
import {
  clampTargetPomodoros,
  countUndoneTodos,
  creditTodoFocus,
  filterTodos,
  mergeTodoLists,
  normalizePriority,
  parseTodoList
} from '../model/TodoLogic';
import {
  SpaceRecipePayload,
  calcSessionBonusStars,
  calcTotalStarsEarned,
  decodeSpaceRecipe,
  encodeSpaceRecipe,
  isMixMatchingPreset,
  normalizeDailyGoalMinutes,
  normalizeLongBreakMinutes,
  normalizeRoundsPerCycle,
  sessionsToCsv,
  sessionsToMarkdown
} from '../model/FocusStatsLogic';
import { TimerResult, TimerStage, FocusTimer } from './FocusTimer';
import { FocusLiveView, LiveFocusState } from './FocusLiveView';
import { FocusNotification } from './FocusNotification';
import { CardSnapshot, CozyCard } from './CozyCard';
import { SyncStoreHost, WebDavSync } from './WebDavSync';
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
  static readonly ROUNDS_PER_CYCLE: string = 'rounds_per_cycle';
  static readonly LONG_BREAK_MIN: string = 'long_break_minutes';
  static readonly PAUSE_AUDIO_BREAK: string = 'pause_audio_on_break';
  static readonly DAILY_GOAL_MIN: string = 'daily_goal_minutes';
  static readonly DEEP_FOCUS: string = 'deep_focus_mode';
  static readonly KEEP_ON: string = 'keep_screen_on';
  static readonly CHIME: string = 'chime_on';
  static readonly MOTION: string = 'motion_mode';
  static readonly TAGS: string = 'custom_tags';
  static readonly THEME: string = 'theme_mode';
  static readonly TODOS: string = 'todos';
  static readonly ACTIVE_TODO: string = 'active_todo_id';
  static readonly AUTO_PHASE: string = 'auto_phase';
}

/** 二级页面的路由名：首页的 navDestination 按它分发（NavPathStack）。 */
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

/** 首页与半屏面板共用的确认框动作类型。 */
export class ConfirmActionKind {
  static readonly NONE: string = '';
  static readonly STOP_FOCUS: string = 'stopFocus';
  static readonly RESTART_FOCUS: string = 'restartFocus';
  static readonly DELETE_PRESET: string = 'deletePreset';
  static readonly DELETE_TAG: string = 'deleteTag';
}

export class RecipeImportOutcome {
  ok: boolean;
  message: string;

  constructor(ok: boolean, message: string) {
    this.ok = ok;
    this.message = message;
  }
}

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
    { id: 'builtin_fireplace', name: '深夜壁炉', builtIn: true, lofiId: 'lofi_bookstore', lofiGain: 0.45,
      ambient: [{ id: 'fireplace', gain: 0.7 }] }
  ];
}

/**
 * 全局状态仓库：场景、混音、计时、待办、星光、偏好、Pro 与同步都在这里。
 *
 * 持久化分两处：专注记录在 SQLite（CozyDatabase），其余轻量状态在 Preferences。
 */
@ObservedV2
export class AppStore implements SyncStoreHost {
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
  private pendingAction: string = '';
  private audioPausedForBreak: boolean = false;
  private sessionDeepFocusActive: boolean = false;
  private sessionWasDistracted: boolean = false;

  @Trace ready: boolean = false;
  @Trace privacyAccepted: boolean = false;

  // ---- 场景
  @Trace sceneId: string = 'study';
  @Trace phase: Phase = 'night';
  @Trace weather: Weather = 'rain';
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
  @Trace previewing: string = '';

  // ---- 偏好与循环设置
  @Trace focusMinutes: number = 25;
  @Trace breakMinutes: number = 5;
  @Trace autoBreak: boolean = false;
  @Trace roundsPerCycle: number = 4;
  @Trace longBreakMinutes: number = 15;
  @Trace pauseAudioOnBreak: boolean = false;
  @Trace dailyGoalMinutes: number = 60;
  @Trace deepFocusMode: boolean = false;
  @Trace keepScreenOn: boolean = true;
  @Trace chimeOn: boolean = true;
  @Trace motionMode: MotionMode = 'system';
  @Trace customTags: string[] = [];
  @Trace themeMode: ThemeMode = 'system';

  // ---- Pro
  @Trace isPro: boolean = false;
  @Trace proPriceText: string = '';

  // ---- 待办与专注关联
  @Trace todos: TodoItem[] = [];
  @Trace activeTodoId: string = '';
  @Trace lastSessionId: string = '';
  @Trace lastSessionTodoId: string = '';
  @Trace lastSessionBonusStars: number = 0;
  @Trace completionNote: string = '';

  // ---- 统计与历史记录
  @Trace todaySeconds: number = 0;
  @Trace totalFocusSeconds: number = 0;
  @Trace streakDays: number = 0;
  @Trace weekMinutes: number[] = [0, 0, 0, 0, 0, 0, 0];
  @Trace tagTotals: TagMinutes[] = [];
  @Trace recentSessions: FocusSession[] = [];
  @Trace allSessions: FocusSession[] = [];

  // ---- 界面状态
  @Trace controlsVisible: boolean = true;
  @Trace windowWidthVp: number = 0;
  @Trace topInsetVp: number = 0;
  @Trace bottomInsetVp: number = 0;
  @Trace sheet: string = SheetKind.NONE;
  @Trace completion: TimerResult | null = null;
  @Trace clockOpen: boolean = false;
  @Trace burnShift: number = 0;
  /** 设置页当前所处的二级分区（'' / 'appearance' / 'data' / 'about'），供返回手势拦截 */
  @Trace settingsSection: string = '';
  /** 首页或半屏触发的确认弹窗状态 */
  @Trace confirmKind: string = ConfirmActionKind.NONE;
  @Trace confirmPayload: string = '';
  @Trace confirmTitleText: string = '';
  @Trace confirmMessageText: string = '';
  @Trace confirmButtonText: string = '确定';
  @Trace confirmDanger: boolean = false;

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

  async init(context: common.Context): Promise<void> {
    this.context = context;
    this.prefs.openSync(context);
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
    // 先置 ready 让首帧立即稳定上屏，避免冷启动检测超时；RDB / 卡片 IPC / WebDAV 延后异步加载
    this.ready = true;
    setTimeout((): void => {
      this.finishDeferredInit(context).catch((): void => {
      });
    }, 180);
    hilog.info(0x0001, TAG, 'init fast-ready pro=%{public}s scene=%{public}s', `${this.isPro}`, this.sceneId);
  }

  private async finishDeferredInit(context: common.Context): Promise<void> {
    try {
      await this.db.open(context);
      await this.refreshStats();
    } catch (e) {
      hilog.error(0x0001, TAG, 'database unavailable: %{public}s', JSON.stringify(e));
    }
    this.publishCard();
    const dav: WebDavSync = WebDavSync.getInstance();
    dav.ensureLoaded(this.prefs);
    if (dav.config.enabled && dav.config.autoSync && dav.config.url.length > 0) {
      dav.syncNow(this, true).catch((): void => {
      });
    }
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
    } catch (_e) {
      // ignore
    }
  }

  private measureInsets(win: window.Window): void {
    const density: number = this.density();
    try {
      const system: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      this.topInsetVp = Math.round(system.topRect.height / density);
    } catch (_e) {
      this.topInsetVp = 0;
    }
    try {
      const indicator: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.bottomInsetVp = Math.round(indicator.bottomRect.height / density);
    } catch (_e) {
      this.bottomInsetVp = 0;
    }
  }

  private measureWindow(win: window.Window): void {
    try {
      const density: number = this.density();
      this.windowWidthVp = Math.round(win.getWindowProperties().windowRect.width / density);
    } catch (_e) {
      // keep previous
    }
  }

  private density(): number {
    try {
      const d: display.Display = display.getDefaultDisplaySync();
      return d.densityPixels > 0 ? d.densityPixels : 3;
    } catch (_e) {
      return 3;
    }
  }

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
    this.roundsPerCycle = normalizeRoundsPerCycle(p.getNumber(Key.ROUNDS_PER_CYCLE, 4));
    this.longBreakMinutes = normalizeLongBreakMinutes(p.getNumber(Key.LONG_BREAK_MIN, 15));
    this.pauseAudioOnBreak = p.getBool(Key.PAUSE_AUDIO_BREAK, false);
    this.dailyGoalMinutes = normalizeDailyGoalMinutes(p.getNumber(Key.DAILY_GOAL_MIN, 60));
    this.deepFocusMode = p.getBool(Key.DEEP_FOCUS, false);
    this.keepScreenOn = p.getBool(Key.KEEP_ON, true);
    this.chimeOn = p.getBool(Key.CHIME, true);
    this.motionMode = p.getString(Key.MOTION, 'system') as MotionMode;
    this.customTags = p.getStringSet(Key.TAGS);
    this.themeMode = p.getString(Key.THEME, 'system') as ThemeMode;
    this.todos = parseTodoList(p.getString(Key.TODOS, '[]'));
    this.activeTodoId = p.getString(Key.ACTIVE_TODO, '');
    if (this.activeTodoId.length > 0 && !this.activeTodo()) {
      this.activeTodoId = '';
    }
    this.isPro = ProLicense.isPro(p);
    this.autoPhase = p.getBool(Key.AUTO_PHASE, false) && this.isPro;
    if (this.ambient.length === 0 && this.lofiId.length === 0 && !p.getBool(Key.HINT_SHOWN, false)) {
      this.ambient = [{ id: 'rain_window', gain: 0.55 }];
      p.put(Key.AMBIENT, JSON.stringify(this.ambient));
    }
    this.timer.configure(this.focusMinutes, this.breakMinutes, this.roundsPerCycle, this.longBreakMinutes);
    const def: SceneDef = SceneCatalog.find(this.sceneId);
    if (def.weathers.indexOf(this.weather) < 0) {
      this.weather = SceneCatalog.defaultWeather(def.id);
    }
    this.applyMix(0);
    if (this.autoPhase) {
      this.phase = SceneCatalog.phaseForDate(new Date());
    }
  }

  applyBootTheme(context: common.Context): void {
    this.prefs.openSync(context);
    const mode: ThemeMode = ThemeModes.parse(this.prefs.getString(Key.THEME, 'system'));
    this.themeMode = mode;
    ThemeManager.applyMode(mode);
  }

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
      const parsed = JSON.parse(text as string) as Object[];
      return Array.isArray(parsed) ? parsed : [];
    } catch (_e) {
      return [];
    }
  }

  // ================================================================ 场景

  sceneDef(): SceneDef {
    return SceneCatalog.find(this.sceneId);
  }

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

  // ================================================================ 混音与预设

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

  applyMix(rampMs: number = 350): void {
    this.engine.updateMix(this.ambient, this.lofiId, this.lofiGain, rampMs);
  }

  get hasSound(): boolean {
    return this.engine.hasSound();
  }

  togglePlayback(): void {
    this.audioPausedForBreak = false;
    if (this.engine.isPlaying) {
      this.engine.pause().catch((): void => {
      });
    } else if (this.hasSound) {
      this.engine.play().catch((): void => {
      });
    } else {
      const defaults: MixPreset[] = builtInPresets();
      this.applyPreset(defaults[0]);
    }
  }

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

  get canSavePreset(): boolean {
    return this.isPro || this.customPresets.length < Limits.FREE_PRESETS;
  }

  /** 把当前混音（及可选的场景与时段）存成预设。返回 null 表示成功。 */
  savePreset(name: string, bindScene: boolean = false): string | null {
    if (!this.hasSound) {
      return '先调出想要的声音再保存';
    }
    if (!this.canSavePreset) {
      return `免费版最多保存 ${Limits.FREE_PRESETS} 个混音预设，Pro 不限`;
    }
    const trimmed: string = name.trim();
    const ambientCopy: AmbientMix[] = [];
    for (let i = 0; i < this.ambient.length; i++) {
      ambientCopy.push({ id: this.ambient[i].id, gain: this.ambient[i].gain });
    }
    const preset: MixPreset = {
      id: Ids.newId(),
      name: trimmed.length > 0 ? trimmed : `我的配方 ${this.customPresets.length + 1}`,
      builtIn: false,
      lofiId: this.lofiId,
      lofiGain: this.lofiGain,
      ambient: ambientCopy,
      sceneId: bindScene ? this.sceneId : '',
      phase: bindScene ? this.phase : '',
      weather: bindScene ? this.weather : ''
    };
    this.customPresets = this.customPresets.concat([preset]);
    this.persistSoon();
    return null;
  }

  renamePreset(id: string, nextName: string): string | null {
    const trimmed: string = nextName.trim();
    if (trimmed.length === 0) {
      return '请输入预设名称';
    }
    const list: MixPreset[] = [];
    for (let i = 0; i < this.customPresets.length; i++) {
      const p: MixPreset = this.customPresets[i];
      if (p.id === id) {
        list.push({
          id: p.id,
          name: trimmed,
          builtIn: false,
          lofiId: p.lofiId,
          lofiGain: p.lofiGain,
          ambient: p.ambient,
          sceneId: p.sceneId ?? '',
          phase: p.phase ?? '',
          weather: p.weather ?? ''
        });
      } else {
        list.push(p);
      }
    }
    this.customPresets = list;
    this.persistSoon();
    return null;
  }

  applyPreset(preset: MixPreset): string | null {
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
      if (preset.sceneId && preset.sceneId.length > 0) {
        const boundDef: SceneDef = SceneCatalog.find(preset.sceneId);
        if (boundDef.isPro) {
          return '这套预设绑定了 Pro 场景';
        }
      }
    }
    this.endPreview(false);
    const copiedAmbient: AmbientMix[] = [];
    for (let i = 0; i < preset.ambient.length; i++) {
      copiedAmbient.push({ id: preset.ambient[i].id, gain: preset.ambient[i].gain });
    }
    this.ambient = copiedAmbient;
    this.lofiId = preset.lofiId;
    this.lofiGain = preset.lofiGain;
    if (preset.sceneId && preset.sceneId.length > 0) {
      const def: SceneDef = SceneCatalog.find(preset.sceneId);
      this.endScenePreview(false);
      this.sceneId = def.id;
      if (this.isPro) {
        const nextPhase: Phase = preset.phase === 'day' || preset.phase === 'dusk' || preset.phase === 'night'
          ? preset.phase : SceneCatalog.defaultPhase(def.id);
        const rawWeather: Weather = preset.weather === 'clear' || preset.weather === 'rain' || preset.weather === 'snow'
          ? preset.weather : SceneCatalog.defaultWeather(def.id);
        this.phase = nextPhase;
        this.weather = def.weathers.indexOf(rawWeather) >= 0 ? rawWeather : SceneCatalog.defaultWeather(def.id);
        this.autoPhase = false;
        this.prefs.put(Key.AUTO_PHASE, false);
      } else {
        this.phase = SceneCatalog.defaultPhase(def.id);
        this.weather = SceneCatalog.defaultWeather(def.id);
      }
      this.prefs.put(Key.SCENE, this.sceneId);
      this.prefs.put(Key.PHASE, this.phase);
      this.prefs.put(Key.WEATHER, this.weather);
    }
    this.applyMix();
    this.persistSoon();
    this.publishCard();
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

  /** 将当前混音与场景氛围编码为 CSPC1:... 分享口令。 */
  encodeCurrentRecipe(customName: string = ''): string | null {
    if (!this.hasSound && this.ambient.length === 0 && this.lofiId.length === 0) {
      return null;
    }
    let name: string = customName.trim();
    if (name.length === 0) {
      const all: MixPreset[] = this.presets;
      for (let i = 0; i < all.length; i++) {
        if (isMixMatchingPreset(
          {
            lofiId: this.lofiId,
            lofiGain: this.lofiGain,
            ambient: this.ambient,
            sceneId: this.sceneId,
            phase: this.phase,
            weather: this.weather
          },
          {
            lofiId: all[i].lofiId,
            lofiGain: all[i].lofiGain,
            ambient: all[i].ambient,
            sceneId: all[i].sceneId ?? '',
            phase: all[i].phase ?? '',
            weather: all[i].weather ?? ''
          },
          this.isPro
        )) {
          name = all[i].name;
          break;
        }
      }
    }
    if (name.length === 0) {
      name = `${this.sceneDef().name}配方`;
    }
    return encodeSpaceRecipe({
      name: name,
      lofiId: this.lofiId,
      lofiGain: this.lofiGain,
      ambient: this.ambient,
      sceneId: this.sceneId,
      phase: this.phase,
      weather: this.weather
    });
  }

  /** 解析并应用 CSPC1:... 空间配方口令；若有预设余量且尚未保存过，自动存入我的配方。 */
  importSpaceRecipe(rawText: string): RecipeImportOutcome {
    const decoded: SpaceRecipePayload | null = decodeSpaceRecipe(rawText);
    if (!decoded) {
      return new RecipeImportOutcome(false, '未识别到有效的 CSPC1: 空间配方口令');
    }
    let lofiDef: LofiDef | null = null;
    if (decoded.lofiId.length > 0 && decoded.lofiGain > 0) {
      lofiDef = SoundCatalog.findLofi(decoded.lofiId);
    }
    const validAmbient: AmbientMix[] = [];
    for (let i = 0; i < decoded.ambient.length; i++) {
      const def: AmbientDef | null = SoundCatalog.findAmbient(decoded.ambient[i].id);
      if (def && decoded.ambient[i].gain > 0) {
        validAmbient.push({ id: def.id, gain: decoded.ambient[i].gain });
      }
    }
    let matchedScene: SceneDef | null = null;
    if (decoded.sceneId && decoded.sceneId.length > 0) {
      for (let i = 0; i < SceneCatalog.scenes.length; i++) {
        if (SceneCatalog.scenes[i].id === decoded.sceneId) {
          matchedScene = SceneCatalog.scenes[i];
          break;
        }
      }
    }
    if (!lofiDef && validAmbient.length === 0 && !matchedScene) {
      return new RecipeImportOutcome(false, '口令中的声音或场景在当前版本不可用');
    }
    if (!this.isPro) {
      if (lofiDef && lofiDef.isPro) {
        return new RecipeImportOutcome(false, '该配方包含 Pro 专属电台，解锁 Pro 后可导入');
      }
      for (let i = 0; i < validAmbient.length; i++) {
        if (this.isAmbientPro(validAmbient[i].id)) {
          return new RecipeImportOutcome(false, '该配方包含 Pro 专属环境音，解锁 Pro 后可导入');
        }
      }
    }
    const trimmedAmbient: AmbientMix[] = validAmbient.slice(0, this.maxAmbientTracks);
    const applySceneId: string = matchedScene && (this.isPro || !matchedScene.isPro) ? matchedScene.id : '';
    const tempPreset: MixPreset = {
      id: Ids.newId(),
      name: decoded.name,
      builtIn: false,
      lofiId: lofiDef ? lofiDef.id : '',
      lofiGain: lofiDef ? decoded.lofiGain : 0,
      ambient: trimmedAmbient,
      sceneId: applySceneId,
      phase: applySceneId.length > 0 ? (decoded.phase ?? '') : '',
      weather: applySceneId.length > 0 ? (decoded.weather ?? '') : ''
    };
    const applyErr: string | null = this.applyPreset(tempPreset);
    if (applyErr) {
      return new RecipeImportOutcome(false, applyErr);
    }
    let savedNote: string = '';
    if ((tempPreset.lofiId.length > 0 || tempPreset.ambient.length > 0) && this.canSavePreset) {
      let alreadyExists: boolean = false;
      const existing: MixPreset[] = this.presets;
      for (let i = 0; i < existing.length; i++) {
        if (isMixMatchingPreset(
          {
            lofiId: tempPreset.lofiId,
            lofiGain: tempPreset.lofiGain,
            ambient: tempPreset.ambient,
            sceneId: tempPreset.sceneId,
            phase: tempPreset.phase,
            weather: tempPreset.weather
          },
          {
            lofiId: existing[i].lofiId,
            lofiGain: existing[i].lofiGain,
            ambient: existing[i].ambient,
            sceneId: existing[i].sceneId ?? '',
            phase: existing[i].phase ?? '',
            weather: existing[i].weather ?? ''
          },
          this.isPro
        )) {
          alreadyExists = true;
          break;
        }
      }
      if (!alreadyExists) {
        this.customPresets = this.customPresets.concat([tempPreset]);
        this.persistSoon();
        savedNote = '并存入我的配方';
      }
    }
    if (matchedScene && matchedScene.isPro && !this.isPro) {
      return new RecipeImportOutcome(true, `已导入「${decoded.name}」声音（Pro 场景未切换）`);
    }
    return new RecipeImportOutcome(true, `已导入「${decoded.name}」${savedNote}`);
  }

  // ================================================================ 计时与多轮循环

  private enterBreakAudioIfNeeded(): void {
    if (this.pauseAudioOnBreak && this.engine.isPlaying) {
      this.audioPausedForBreak = true;
      this.engine.pause().catch((): void => {
      });
    }
  }

  private exitBreakAudioIfNeeded(): void {
    if (this.audioPausedForBreak) {
      this.audioPausedForBreak = false;
      if (this.hasSound && !this.engine.isPlaying) {
        this.engine.play().catch((): void => {
        });
      }
    }
  }

  startFocus(): void {
    this.exitBreakAudioIfNeeded();
    this.sessionDeepFocusActive = this.deepFocusMode;
    this.sessionWasDistracted = false;
    this.lastSessionBonusStars = 0;
    FocusNotification.cancelDeepFocusReminder();
    this.timer.start();
    this.syncLiveView();
    if (this.context) {
      FocusNotification.request(this.context as common.UIAbilityContext).catch((): void => {});
    }
    if (this.hasSound && !this.engine.isPlaying) {
      this.engine.play().catch((): void => {
      });
    }
    this.applyKeepScreenOn();
    this.publishCard();
    this.wakeControls();
    ToastQueue.show(this.deepFocusMode ? '深度沉浸开启 · 留在自习室完成额外 +2 星光' : '专注中 · 轻点画面可随时暂停');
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
    this.exitBreakAudioIfNeeded();
    this.sessionDeepFocusActive = false;
    this.sessionWasDistracted = false;
    FocusNotification.cancelDeepFocusReminder();
    this.timer.stopEarly();
    this.liveView.stop();
    this.applyKeepScreenOn();
    this.publishCard();
  }

  restartFocus(): void {
    this.stopFocus();
    this.startFocus();
  }

  /** 运行已满 30 秒时弹防误触确认框；否则直接结束本轮。 */
  requestStopFocus(): void {
    if (this.timer.focusedSeconds() >= 30) {
      this.openConfirm(
        ConfirmActionKind.STOP_FOCUS,
        '',
        '结束本轮专注？',
        this.timer.focusedSeconds() >= Limits.MIN_SESSION_SECONDS
          ? `当前已专注 ${Math.floor(this.timer.focusedSeconds() / 60)} 分钟，提前结束会按实际时长入库。`
          : '当前专注尚不足 1 分钟，提前结束不会记录时长。',
        '结束本轮',
        true
      );
      return;
    }
    this.stopFocus();
  }

  /** 运行已满 30 秒时弹防误触确认框；否则直接重新开始。 */
  requestRestartFocus(): void {
    if (this.timer.focusedSeconds() >= 30) {
      this.openConfirm(
        ConfirmActionKind.RESTART_FOCUS,
        '',
        '重新开始本轮？',
        '当前这一轮的倒计时将重新回到起点。',
        '重新开始',
        true
      );
      return;
    }
    this.restartFocus();
  }

  requestDeletePreset(preset: MixPreset): void {
    this.openConfirm(
      ConfirmActionKind.DELETE_PRESET,
      preset.id,
      `删除预设「${preset.name}」？`,
      '删除后无法恢复，但不会影响正在播放的混音。',
      '删除',
      true
    );
  }

  requestDeleteCustomTag(tag: string): void {
    this.openConfirm(
      ConfirmActionKind.DELETE_TAG,
      tag,
      `删除标签「${tag}」？`,
      '历史专注记录中的原标签仍会保留。',
      '删除',
      true
    );
  }

  private openConfirm(kind: string, payload: string, title: string, message: string,
    confirmText: string, danger: boolean): void {
    this.confirmKind = kind;
    this.confirmPayload = payload;
    this.confirmTitleText = title;
    this.confirmMessageText = message;
    this.confirmButtonText = confirmText;
    this.confirmDanger = danger;
  }

  cancelConfirm(): void {
    this.confirmKind = ConfirmActionKind.NONE;
    this.confirmPayload = '';
  }

  executeConfirm(): void {
    const kind: string = this.confirmKind;
    const payload: string = this.confirmPayload;
    this.cancelConfirm();
    if (kind === ConfirmActionKind.STOP_FOCUS) {
      this.stopFocus();
    } else if (kind === ConfirmActionKind.RESTART_FOCUS) {
      this.restartFocus();
    } else if (kind === ConfirmActionKind.DELETE_PRESET && payload.length > 0) {
      this.deletePreset(payload);
      ToastQueue.show('已删除混音预设');
    } else if (kind === ConfirmActionKind.DELETE_TAG && payload.length > 0) {
      if (this.timer.tag === payload) {
        this.setTag('学习');
      }
      this.removeCustomTag(payload);
      ToastQueue.show('已删除自定义标签');
    }
  }

  startBreak(): void {
    this.completion = null;
    this.timer.startBreak();
    this.enterBreakAudioIfNeeded();
    this.syncLiveView();
    this.applyKeepScreenOn();
    this.publishCard();
  }

  skipBreak(): void {
    this.completion = null;
    this.timer.skipBreak();
    this.exitBreakAudioIfNeeded();
    this.liveView.stop();
    this.applyKeepScreenOn();
    this.publishCard();
  }

  dismissCompletion(): void {
    this.completion = null;
    this.wakeControls();
  }

  continueFocus(): void {
    this.completion = null;
    this.timer.advanceAfterDone();
    this.exitBreakAudioIfNeeded();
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

  private syncLiveView(): void {
    const t: FocusTimer = this.timer;
    const activeTodo: TodoItem | null = this.activeTodo();
    const labelSuffix: string = activeTodo ? `${t.tag} · ${activeTodo.title}` : t.tag;
    if (t.stage === TimerStage.FOCUSING || t.stage === TimerStage.PAUSED) {
      const paused: boolean = t.stage === TimerStage.PAUSED;
      const countdown: boolean = t.mode === 'pomodoro';
      if (countdown) {
        const totalMs: number = this.focusMinutes * 60 * 1000;
        const remainMs: number = Math.max(0, t.remaining) * 1000;
        this.liveView.show(new LiveFocusState(
          paused ? `专注已暂停 · ${labelSuffix}` : `专注中 · ${labelSuffix}`,
          formatClock(t.remaining), t.tag, remainMs, totalMs - remainMs, t.progress * 100, true, paused));
      } else {
        this.liveView.show(new LiveFocusState(
          paused ? `专注已暂停 · ${labelSuffix}` : `专注中 · ${labelSuffix}`,
          formatClock(t.elapsed), t.tag, 0, t.elapsed * 1000, 0, false, paused));
      }
      return;
    }
    if (t.stage === TimerStage.BREAK || t.stage === TimerStage.BREAK_PAUSED) {
      const paused: boolean = t.stage === TimerStage.BREAK_PAUSED;
      const total: number = Math.max(1, t.activeBreakTotalSeconds);
      const breakLabel: string = t.isLongBreak ? '长休息' : '休息';
      this.liveView.show(new LiveFocusState(
        paused ? `${breakLabel}已暂停` : `${breakLabel}一下`,
        formatClock(t.breakRemaining), breakLabel, Math.max(0, t.breakRemaining) * 1000, 0,
        (1 - t.breakRemaining / total) * 100, true, paused));
      return;
    }
    this.liveView.stop();
  }

  setFocusMinutes(minutes: number): void {
    this.focusMinutes = minutes;
    this.prefs.put(Key.FOCUS_MIN, minutes);
    this.persistSoon();
    this.timer.configure(minutes, this.breakMinutes, this.roundsPerCycle, this.longBreakMinutes);
  }

  setBreakMinutes(minutes: number): void {
    this.breakMinutes = minutes;
    this.prefs.put(Key.BREAK_MIN, minutes);
    this.persistSoon();
    this.timer.configure(this.focusMinutes, minutes, this.roundsPerCycle, this.longBreakMinutes);
  }

  setRoundsPerCycle(rounds: number): void {
    const next: number = normalizeRoundsPerCycle(rounds);
    this.roundsPerCycle = next;
    this.prefs.put(Key.ROUNDS_PER_CYCLE, next);
    this.persistSoon();
    this.timer.configure(this.focusMinutes, this.breakMinutes, next, this.longBreakMinutes);
  }

  setLongBreakMinutes(minutes: number): void {
    const next: number = normalizeLongBreakMinutes(minutes);
    this.longBreakMinutes = next;
    this.prefs.put(Key.LONG_BREAK_MIN, next);
    this.persistSoon();
    this.timer.configure(this.focusMinutes, this.breakMinutes, this.roundsPerCycle, next);
  }

  setPauseAudioOnBreak(on: boolean): void {
    this.pauseAudioOnBreak = on;
    this.prefs.put(Key.PAUSE_AUDIO_BREAK, on);
    this.persistSoon();
  }

  setDailyGoalMinutes(minutes: number): void {
    const next: number = normalizeDailyGoalMinutes(minutes);
    this.dailyGoalMinutes = next;
    this.prefs.put(Key.DAILY_GOAL_MIN, next);
    this.persistSoon();
  }

  setDeepFocusMode(on: boolean): void {
    this.deepFocusMode = on;
    this.prefs.put(Key.DEEP_FOCUS, on);
    if (on && this.timer.stage === TimerStage.FOCUSING && !this.sessionDeepFocusActive) {
      this.sessionDeepFocusActive = true;
    }
    if (on && this.context) {
      FocusNotification.request(this.context as common.UIAbilityContext).catch((): void => {});
    }
    this.persistSoon();
  }

  private onTimerFinish(result: TimerResult): void {
    if (result.kind === 'break') {
      this.liveView.stop();
      this.exitBreakAudioIfNeeded();
      if (this.chimeOn) {
        this.engine.playSfx('chime_break_done');
      }
      ToastQueue.show('休息结束，随时可以开始下一轮');
      this.applyKeepScreenOn();
      this.publishCard();
      return;
    }
    const boundTodo: TodoItem | null = this.activeTodo();
    const boundTodoId: string = boundTodo ? boundTodo.id : '';
    const record: boolean = result.seconds >= Limits.MIN_SESSION_SECONDS;
    const isSessionCompleted: boolean = result.mode === 'countup' ? true : result.completed;
    const undistracted: boolean = this.sessionDeepFocusActive && !this.sessionWasDistracted && isSessionCompleted;
    this.sessionDeepFocusActive = false;
    this.sessionWasDistracted = false;
    FocusNotification.cancelDeepFocusReminder();
    this.completionNote = '';
    this.lastSessionTodoId = boundTodoId;

    if (record) {
      const sessionId: string = Ids.newId();
      this.lastSessionId = sessionId;
      const session: FocusSession = {
        id: sessionId,
        tag: result.tag,
        mode: result.mode,
        plannedMinutes: result.plannedMinutes,
        actualSeconds: result.seconds,
        sceneId: this.sceneId,
        completed: isSessionCompleted,
        startedAt: Date.now() - result.seconds * 1000,
        endedAt: Date.now(),
        note: '',
        todoId: boundTodoId,
        undistracted: undistracted
      };
      const bonusStars: number = calcSessionBonusStars(session);
      this.lastSessionBonusStars = bonusStars;
      if (boundTodoId.length > 0) {
        this.todos = creditTodoFocus(this.todos, boundTodoId, result.seconds, isSessionCompleted, Date.now());
        this.persistSoon();
      }
      this.db.insertSession(session).then((): void => {
        this.refreshStats().catch((): void => {
        });
      }).catch((e: Error): void => {
        hilog.error(0x0001, TAG, 'insert session failed %{public}s', e.message);
      });
      this.starsEarned += Math.floor(result.seconds / 60) + bonusStars;
    } else {
      this.lastSessionId = '';
      this.lastSessionBonusStars = 0;
    }

    if (result.completed) {
      if (this.chimeOn) {
        this.engine.playSfx('chime_focus_done');
      }
      if (this.context) {
        FocusNotification.publish(Math.floor(result.seconds / 60));
      }
      this.completion = result;
      if (this.autoBreak || result.longBreakSuggested) {
        this.timer.startBreak();
        this.enterBreakAudioIfNeeded();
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

  /** 完成卡上实时保存本轮专注收获笔记。 */
  saveCompletionNote(note: string): void {
    this.completionNote = note;
    const sessionId: string = this.lastSessionId;
    if (sessionId.length === 0) {
      return;
    }
    const trimmed: string = note.trim();
    for (let i = 0; i < this.allSessions.length; i++) {
      if (this.allSessions[i].id === sessionId) {
        this.allSessions[i].note = trimmed;
      }
    }
    for (let i = 0; i < this.recentSessions.length; i++) {
      if (this.recentSessions[i].id === sessionId) {
        this.recentSessions[i].note = trimmed;
      }
    }
    this.db.updateSessionNote(sessionId, trimmed).catch((): void => {
    });
  }

  // ================================================================ 待办

  activeTodo(): TodoItem | null {
    if (this.activeTodoId.length === 0) {
      return null;
    }
    for (let i = 0; i < this.todos.length; i++) {
      if (this.todos[i].id === this.activeTodoId && !this.todos[i].done) {
        return this.todos[i];
      }
    }
    return null;
  }

  findTodo(id: string): TodoItem | null {
    if (!id) {
      return null;
    }
    for (let i = 0; i < this.todos.length; i++) {
      if (this.todos[i].id === id) {
        return this.todos[i];
      }
    }
    return null;
  }

  todoTitleMap(): Map<string, string> {
    const map: Map<string, string> = new Map<string, string>();
    for (let i = 0; i < this.todos.length; i++) {
      map.set(this.todos[i].id, this.todos[i].title);
    }
    return map;
  }

  addTodo(title: string): void {
    const err: string | null = this.addTodoItem(title, 'medium', '', 1, '');
    if (err) {
      ToastQueue.show(err);
    }
  }

  addTodoItem(title: string, priority: TodoPriority, tag: string,
    targetPomodoros: number, note: string): string | null {
    const text: string = title.trim();
    if (text.length === 0) {
      return '请先输入待办内容';
    }
    if (countUndoneTodos(this.todos) >= MAX_ACTIVE_TODOS) {
      return `进行中的待办已达 ${MAX_ACTIVE_TODOS} 条上限，先清理一些吧`;
    }
    const now: number = Date.now();
    const item: TodoItem = {
      id: Ids.newId(),
      title: text,
      done: false,
      createdAt: now,
      priority: normalizePriority(priority),
      tag: tag.trim(),
      targetPomodoros: clampTargetPomodoros(targetPomodoros),
      completedPomodoros: 0,
      focusedSeconds: 0,
      note: note.trim(),
      updatedAt: now
    };
    this.todos = this.todos.concat([item]);
    this.persistSoon();
    this.publishCard();
    return null;
  }

  updateTodo(id: string, title: string, priority: TodoPriority, tag: string,
    targetPomodoros: number, note: string): string | null {
    const text: string = title.trim();
    if (text.length === 0) {
      return '待办标题不能为空';
    }
    const now: number = Date.now();
    const list: TodoItem[] = [];
    for (let i = 0; i < this.todos.length; i++) {
      const t: TodoItem = this.todos[i];
      if (t.id === id) {
        list.push({
          id: t.id,
          title: text,
          done: t.done,
          createdAt: t.createdAt,
          priority: normalizePriority(priority),
          tag: tag.trim(),
          targetPomodoros: clampTargetPomodoros(targetPomodoros),
          completedPomodoros: t.completedPomodoros,
          focusedSeconds: t.focusedSeconds,
          note: note.trim(),
          updatedAt: now
        });
      } else {
        list.push(t);
      }
    }
    this.todos = list;
    this.persistSoon();
    this.publishCard();
    if (this.activeTodoId === id && tag.trim().length > 0) {
      this.setTag(tag.trim());
    }
    return null;
  }

  toggleTodo(id: string): void {
    const list: TodoItem[] = [];
    let becameDone: boolean = false;
    const now: number = Date.now();
    for (let i = 0; i < this.todos.length; i++) {
      const t: TodoItem = this.todos[i];
      if (t.id === id) {
        const updated: TodoItem = {
          id: t.id,
          title: t.title,
          done: !t.done,
          createdAt: t.createdAt,
          priority: t.priority,
          tag: t.tag,
          targetPomodoros: t.targetPomodoros,
          completedPomodoros: t.completedPomodoros,
          focusedSeconds: t.focusedSeconds,
          note: t.note ?? '',
          updatedAt: now
        };
        list.push(updated);
        becameDone = updated.done;
      } else {
        list.push(t);
      }
    }
    this.todos = list;
    if (becameDone && this.activeTodoId === id) {
      this.activeTodoId = '';
      this.prefs.put(Key.ACTIVE_TODO, '');
    }
    if (becameDone && this.chimeOn) {
      this.engine.playSfx('tick_todo');
    }
    this.persistSoon();
    this.publishCard();
  }

  removeTodo(id: string): void {
    const list: TodoItem[] = [];
    for (let i = 0; i < this.todos.length; i++) {
      if (this.todos[i].id !== id) {
        list.push(this.todos[i]);
      }
    }
    this.todos = list;
    if (this.activeTodoId === id) {
      this.activeTodoId = '';
      this.prefs.put(Key.ACTIVE_TODO, '');
    }
    this.persistSoon();
    this.publishCard();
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
    this.publishCard();
  }

  /** 从待办行点「专注」：绑定任务、同步标签、开启/回到专注并返回主场景。 */
  focusOnTodo(id: string): void {
    const item: TodoItem | null = this.findTodo(id);
    if (!item || item.done) {
      return;
    }
    this.activeTodoId = item.id;
    this.prefs.put(Key.ACTIVE_TODO, item.id);
    if (item.tag.length > 0) {
      if (this.allTags.indexOf(item.tag) < 0) {
        this.addCustomTag(item.tag);
      }
      this.setTag(item.tag);
    }
    this.sheet = SheetKind.NONE;
    this.pathStack.clear();
    if (this.timer.stage === TimerStage.BREAK || this.timer.stage === TimerStage.BREAK_PAUSED) {
      this.skipBreak();
      this.startFocus();
    } else if (this.timer.stage === TimerStage.IDLE || this.timer.stage === TimerStage.DONE) {
      this.startFocus();
    } else if (this.timer.stage === TimerStage.PAUSED) {
      this.toggleFocusPause();
      ToastQueue.show(`继续专注 · ${item.title}`);
    } else {
      this.syncLiveView();
      this.publishCard();
      this.wakeControls();
      ToastQueue.show(`已关联待办 · ${item.title}`);
    }
    this.persistSoon();
  }

  unbindActiveTodo(): void {
    this.activeTodoId = '';
    this.prefs.put(Key.ACTIVE_TODO, '');
    this.persistSoon();
    if (this.timer.stage !== TimerStage.IDLE) {
      this.syncLiveView();
    }
    this.publishCard();
  }

  /** 跨天自动清理前一天及更早的「已完成」待办。 */
  rolloverTodos(): void {
    const today: string = Dates.todayKey();
    const list: TodoItem[] = [];
    let cleaned: number = 0;
    for (let i = 0; i < this.todos.length; i++) {
      const t: TodoItem = this.todos[i];
      const stamp: number = t.updatedAt ?? t.createdAt;
      const stale: boolean = Dates.keyOf(new Date(stamp)) !== today;
      if (stale && t.done) {
        cleaned += 1;
      } else {
        list.push(t);
      }
    }
    if (cleaned > 0) {
      this.todos = list;
      this.persistSoon();
      this.publishCard();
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

  motionEnabled(): boolean {
    if (this.motionMode === 'on') {
      return true;
    }
    if (this.motionMode === 'off') {
      return false;
    }
    return !this.systemReducedMotion;
  }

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
    if (text.length === 0 || this.allTags.indexOf(text) >= 0 || this.allTags.length >= Limits.MAX_ALL_TAGS) {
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

  refreshPro(): void {
    this.isPro = ProLicense.isPro(this.prefs);
    if (this.isPro) {
      this.endPreview(false);
      this.sceneBackup = [];
      if (this.scenePreviewTimer >= 0) {
        clearTimeout(this.scenePreviewTimer);
        this.scenePreviewTimer = -1;
      }
      this.persistAll();
    }
  }

  requirePro(action: () => void): void {
    if (this.isPro) {
      action();
      return;
    }
    this.openSheet(SheetKind.PRO);
  }

  // ================================================================ 统计与报告导出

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
    let streak: number = 0;
    let cursor: Date = daySet.has(todayKey) ? todayStart : new Date(todayStart.getTime() - 86400000);
    while (daySet.has(Dates.keyOf(cursor)) && streak < 3650) {
      streak += 1;
      cursor = new Date(cursor.getTime() - 86400000);
    }
    this.todaySeconds = today;
    this.totalFocusSeconds = total;
    this.starsEarned = calcTotalStarsEarned(sessions);
    this.streakDays = streak;
    this.weekMinutes = week;
    const tags: TagMinutes[] = [];
    byTag.forEach((seconds: number, tag: string): void => {
      tags.push(new TagMinutes(tag, seconds));
    });
    tags.sort((a: TagMinutes, b: TagMinutes): number => b.seconds - a.seconds);
    this.tagTotals = tags;
    const desc: FocusSession[] = sessions.slice();
    desc.sort((a: FocusSession, b: FocusSession): number => b.startedAt - a.startedAt);
    this.allSessions = desc;
    this.recentSessions = desc.slice(0, RECENT_LIMIT);
    this.publishCard();
  }

  /** 导出专注记录报告（Markdown 或 CSV）到用户通过系统选择器指定的路径。 */
  async exportFocusReport(ctx: common.Context, sessions: FocusSession[], format: 'md' | 'csv'): Promise<string> {
    if (sessions.length === 0) {
      return '暂无可导出的专注记录';
    }
    const titles: Map<string, string> = this.todoTitleMap();
    const content: string = format === 'md'
      ? sessionsToMarkdown(sessions, titles, Date.now())
      : sessionsToCsv(sessions, titles);
    const ext: string = format === 'md' ? '.md' : '.csv';
    const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const name: string = `CozySpace_专注报告_${Dates.todayKey().replace(/-/g, '')}${ext}`;
    const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    options.newFileNames = [name];
    options.fileSuffixChoices = [ext];
    const uris: string[] = await docPicker.save(options);
    if (!uris || uris.length === 0) {
      return '已取消导出';
    }
    const file: fs.File = fs.openSync(uris[0], fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      const bytes: Uint8Array = util.TextEncoder.create('utf-8').encodeInto(content);
      fs.writeSync(file.fd, bytes.buffer);
    } finally {
      fs.closeSync(file);
    }
    return `已导出 ${sessions.length} 条记录（${ext}）`;
  }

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
    const undoneList: TodoItem[] = filterTodos(this.todos, 'undone', this.activeTodoId);
    const active: TodoItem | null = this.activeTodo();
    const snapshot: CardSnapshot = {
      hasToday: this.todaySeconds > 0,
      todayMinutes: Math.floor(this.todaySeconds / 60),
      streakDays: this.streakDays,
      sceneName: this.sceneDef().name,
      sceneTint: SceneCatalog.tint(this.sceneId, this.phase),
      phaseName: SceneCatalog.phaseName(this.phase),
      focusing: focusing,
      hint: hint,
      activeTodoTitle: active ? active.title : '',
      todo1: undoneList.length > 0 ? undoneList[0].title : '',
      todo2: undoneList.length > 1 ? undoneList[1].title : '',
      undoneCount: undoneList.length
    };
    CozyCard.publish(ctx, this.prefs, snapshot);
  }

  setPendingAction(action: string): void {
    if (action.length === 0) {
      return;
    }
    this.pendingAction = action;
    if (this.ready && this.privacyAccepted) {
      this.consumePendingAction();
    }
  }

  consumePendingAction(): void {
    const action: string = this.pendingAction;
    this.pendingAction = '';
    if (action === 'focusNow') {
      this.sheet = SheetKind.NONE;
      this.clockOpen = false;
      this.pathStack.clear();
      if (this.timer.stage === TimerStage.IDLE || this.timer.stage === TimerStage.DONE) {
        this.startFocus();
      } else if (this.timer.stage === TimerStage.PAUSED) {
        this.toggleFocusPause();
      }
      return;
    }
    if (action === 'openTodo') {
      this.sheet = SheetKind.NONE;
      this.clockOpen = false;
      const names: string[] = this.pathStack.getAllPathName();
      if (names.length === 0 || names[names.length - 1] !== Page.TODO) {
        this.pathStack.clear();
        this.openPage(Page.TODO);
      }
      return;
    }
    if (action === 'openStats') {
      this.sheet = SheetKind.NONE;
      this.clockOpen = false;
      const names: string[] = this.pathStack.getAllPathName();
      if (names.length === 0 || names[names.length - 1] !== Page.STATS) {
        this.pathStack.clear();
        this.openPage(Page.STATS);
      }
    }
  }

  async deleteSession(id: string): Promise<void> {
    await this.db.deleteSession(id);
    await this.refreshStats();
  }

  // ================================================================ 界面状态

  wakeControls(): void {
    this.controlsVisible = true;
    this.scheduleControlsHide();
  }

  private scheduleControlsHide(): void {
    if (this.controlsTimer >= 0) {
      clearTimeout(this.controlsTimer);
    }
    this.controlsTimer = setTimeout((): void => {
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

  openClock(): void {
    this.sheet = SheetKind.NONE;
    this.clockOpen = true;
    this.applyKeepScreenOn();
  }

  closeClock(): void {
    this.clockOpen = false;
    this.applyKeepScreenOn();
    this.wakeControls();
  }

  openPage(name: string, param: Object | null = null): void {
    this.controlsVisible = true;
    if (this.controlsTimer >= 0) {
      clearTimeout(this.controlsTimer);
      this.controlsTimer = -1;
    }
    if (name === Page.SETTINGS) {
      this.settingsSection = '';
    }
    if (param) {
      this.pathStack.pushPath({ name: name, param: param });
    } else {
      this.pathStack.pushPath({ name: name });
    }
  }

  tickBurnShift(): void {
    this.burnShift = this.burnShift === 0 ? 1.5 : (this.burnShift > 0 ? -1 : 0);
  }

  onForeground(): void {
    FocusNotification.cancelDeepFocusReminder();
    this.timer.refresh();
    this.rolloverTodos();
    this.refreshSystemMotion();
    this.refreshAutoPhase();
    this.refreshStats().catch((): void => {
    });
    this.wakeControls();
  }

  /**
   * 系统栏配色：
   * - 二级页面：交还给 ThemeManager，随浅色 / 深色主题自动切换图标深浅；
   * - 首页主场景：当白昼时段（尤其雪夜木屋白昼、午后咖啡馆、樱花阳台等浅亮顶部）时采用深色状态栏图标（#1E1B26），
   *   黄昏 / 夜晚或大时钟全屏深色底时采用白色图标（#FFFFFF），始终保证清晰可读。
   */
  applyBars(navBarVisible: boolean): void {
    if (navBarVisible) {
      if (this.clockOpen) {
        ThemeManager.setImmersive(true, '#161B2C', '#FFFFFF');
      } else if (this.phase === 'day') {
        ThemeManager.setImmersive(true, SceneCatalog.tint(this.sceneId, this.phase), '#1E1B26');
      } else {
        ThemeManager.setImmersive(true, '#161B2C', '#FFFFFF');
      }
    } else {
      ThemeManager.restoreChrome();
    }
  }

  onBackground(): void {
    if (this.timer.stage === TimerStage.FOCUSING && this.deepFocusMode) {
      this.sessionWasDistracted = true;
      FocusNotification.publishDeepFocusReminder();
    }
    this.flushNow();
    if (this.controlsTimer >= 0) {
      clearTimeout(this.controlsTimer);
      this.controlsTimer = -1;
    }
    this.publishCard();
  }

  // ================================================================ 备份与同步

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
        roundsPerCycle: this.roundsPerCycle,
        longBreakMinutes: this.longBreakMinutes,
        pauseAudioOnBreak: this.pauseAudioOnBreak,
        dailyGoalMinutes: this.dailyGoalMinutes,
        deepFocusMode: this.deepFocusMode,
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

  async buildExportBundle(): Promise<BackupBundle> {
    const bundle: BackupBundle = this.buildBundle();
    bundle.sessions = await this.db.allSessions();
    return bundle;
  }

  async exportBackup(ctx: common.Context): Promise<string> {
    const bundle: BackupBundle = await this.buildExportBundle();
    const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const name: string = `CozySpace_备份_${Dates.todayKey().replace(/-/g, '')}.json`;
    const options: picker.DocumentSaveOptions = { newFileNames: [name] };
    const uris: string[] = await docPicker.save(options);
    if (!uris || uris.length === 0) {
      return '已取消导出';
    }
    const file: fs.File = fs.openSync(uris[0], fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      const bytes: Uint8Array = util.TextEncoder.create('utf-8').encodeInto(BackupCodec.encode(bundle));
      fs.writeSync(file.fd, bytes.buffer);
    } finally {
      fs.closeSync(file);
    }
    return `已导出 ${bundle.sessions.length} 条专注记录`;
  }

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
   * 从备份恢复。merge = true 时按主键去重合并记录、待办与预设；false 时先清空再按备份覆盖。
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
      this.todos = mergeTodoLists(this.todos, bundle.todos);
      this.customPresets = this.mergePresets(this.customPresets, bundle.presets);
      this.owned = this.mergeUnique(this.owned, bundle.ownedOrnaments);
      this.placed = this.mergeUnique(this.placed, bundle.placedOrnaments);
      this.starsSpent = Math.max(this.starsSpent, bundle.starsSpent);
    }
    const s: BackupSettings = bundle.settings;
    if (!merge) {
      this.focusMinutes = s.focusMinutes;
      this.breakMinutes = s.breakMinutes;
      this.autoBreak = s.autoBreak;
      this.roundsPerCycle = normalizeRoundsPerCycle(s.roundsPerCycle);
      this.longBreakMinutes = normalizeLongBreakMinutes(s.longBreakMinutes);
      this.pauseAudioOnBreak = s.pauseAudioOnBreak === true;
      this.dailyGoalMinutes = normalizeDailyGoalMinutes(s.dailyGoalMinutes);
      this.deepFocusMode = s.deepFocusMode === true;
      this.keepScreenOn = s.keepScreenOn;
      this.chimeOn = s.chimeOn;
      this.motionMode = s.motionMode as MotionMode;
      this.customTags = s.customTags;
      this.sceneId = s.sceneId;
      this.phase = s.phase as Phase;
      this.weather = s.weather as Weather;
      this.autoPhase = s.autoPhase === true && this.isPro;
      this.prefs.put(Key.FOCUS_MIN, this.focusMinutes);
      this.prefs.put(Key.BREAK_MIN, this.breakMinutes);
      this.prefs.put(Key.AUTO_BREAK, this.autoBreak);
      this.prefs.put(Key.ROUNDS_PER_CYCLE, this.roundsPerCycle);
      this.prefs.put(Key.LONG_BREAK_MIN, this.longBreakMinutes);
      this.prefs.put(Key.PAUSE_AUDIO_BREAK, this.pauseAudioOnBreak);
      this.prefs.put(Key.DAILY_GOAL_MIN, this.dailyGoalMinutes);
      this.prefs.put(Key.DEEP_FOCUS, this.deepFocusMode);
      this.prefs.put(Key.KEEP_ON, this.keepScreenOn);
      this.prefs.put(Key.CHIME, this.chimeOn);
      this.prefs.put(Key.MOTION, this.motionMode);
      this.prefs.putStringSet(Key.TAGS, this.customTags);
      this.prefs.put(Key.SCENE, this.sceneId);
      this.prefs.put(Key.PHASE, this.phase);
      this.prefs.put(Key.WEATHER, this.weather);
      this.prefs.put(Key.AUTO_PHASE, this.autoPhase);
      this.ambient = s.ambient;
      this.lofiId = s.lofiId;
      this.lofiGain = s.lofiGain;
    } else {
      this.customTags = this.mergeUnique(this.customTags, s.customTags);
      this.prefs.putStringSet(Key.TAGS, this.customTags);
    }
    this.persistAll();
    this.timer.configure(this.focusMinutes, this.breakMinutes, this.roundsPerCycle, this.longBreakMinutes);
    this.applyMix();
    this.applyKeepScreenOn();
    await this.refreshStats();
    return merge
      ? `已合并 ${bundle.sessions.length} 条记录、${bundle.todos.length} 条待办`
      : `已恢复 ${bundle.sessions.length} 条专注记录、${bundle.todos.length} 条待办`;
  }

  private mergePresets(base: MixPreset[], extra: MixPreset[]): MixPreset[] {
    const byId: Map<string, MixPreset> = new Map<string, MixPreset>();
    for (let i = 0; i < base.length; i++) {
      byId.set(base[i].id, base[i]);
    }
    for (let i = 0; i < extra.length; i++) {
      if (!extra[i].builtIn) {
        byId.set(extra[i].id, extra[i]);
      }
    }
    const out: MixPreset[] = [];
    byId.forEach((p: MixPreset): void => {
      out.push(p);
    });
    return out;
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

  private persistSoon(): void {
    if (this.flushTimer >= 0) {
      return;
    }
    this.flushTimer = setTimeout((): void => {
      this.flushTimer = -1;
      this.persistAll();
    }, 400);
  }

  flushNow(): void {
    if (this.flushTimer >= 0) {
      clearTimeout(this.flushTimer);
      this.flushTimer = -1;
    }
    this.persistAll();
  }

  private persistAll(): void {
    const p: PrefsStore = this.prefs;
    p.put(Key.AMBIENT, JSON.stringify(this.ambient));
    p.put(Key.LOFI_ID, this.lofiId);
    p.put(Key.LOFI_GAIN, this.lofiGain);
    p.put(Key.PRESETS, JSON.stringify(this.customPresets));
    p.put(Key.TODOS, JSON.stringify(this.todos));
    p.put(Key.ACTIVE_TODO, this.activeTodoId);
    p.putStringSet(Key.OWNED, this.owned);
    p.putStringSet(Key.PLACED, this.placed);
    p.put(Key.STARS_SPENT, this.starsSpent);
    p.flush().catch((): void => {
    });
  }
}
