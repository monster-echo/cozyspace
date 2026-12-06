import { AmbientMix } from 'core-audio';
import { FocusSession, MixPreset, TodoItem, MotionMode } from './Types';
import { normalizeTodoArray } from '../model/TodoLogic';
import {
  normalizeDailyGoalMinutes,
  normalizeLongBreakMinutes,
  normalizeRoundsPerCycle
} from '../model/FocusStatsLogic';

/** 需要随备份带走的偏好。 */
export interface BackupSettings {
  focusMinutes: number;
  breakMinutes: number;
  autoBreak: boolean;
  roundsPerCycle?: number;
  longBreakMinutes?: number;
  pauseAudioOnBreak?: boolean;
  dailyGoalMinutes?: number;
  deepFocusMode?: boolean;
  keepScreenOn: boolean;
  chimeOn: boolean;
  motionMode: string;
  customTags: string[];
  sceneId: string;
  phase: string;
  weather: string;
  /** 场景时段是否跟随本机时间（旧备份缺字段按关闭处理） */
  autoPhase?: boolean;
  ambient: AmbientMix[];
  lofiId: string;
  lofiGain: number;
}

/** 一份完整备份：纯 JSON，不带任何账号或设备标识。 */
export interface BackupBundle {
  app: string;
  version: number;
  exportedAt: number;
  sessions: FocusSession[];
  todos: TodoItem[];
  presets: MixPreset[];
  ownedOrnaments: string[];
  placedOrnaments: string[];
  starsSpent: number;
  settings: BackupSettings;
}

/** 备份文件的编解码。只在本地生成与解析，格式保持向前兼容：缺字段一律取默认值。 */
export class BackupCodec {
  static readonly APP: string = 'cozy-space';
  static readonly VERSION: number = 2;

  static encode(bundle: BackupBundle): string {
    return JSON.stringify(bundle);
  }

  /** 解析失败或不是本应用的备份时返回 null。 */
  static decode(text: string): BackupBundle | null {
    try {
      const raw: BackupBundle = JSON.parse(text) as BackupBundle;
      if (!raw || raw.app !== BackupCodec.APP) {
        return null;
      }
      const settings: BackupSettings = raw.settings ? raw.settings : BackupCodec.defaultSettings();
      const rawTodos: Partial<TodoItem>[] = Array.isArray(raw.todos) ? (raw.todos as Partial<TodoItem>[]) : [];
      const rawSessions: FocusSession[] = Array.isArray(raw.sessions) ? raw.sessions : [];
      const cleanSessions: FocusSession[] = [];
      for (let i = 0; i < rawSessions.length; i++) {
        const s: FocusSession = rawSessions[i];
        if (s && typeof s.id === 'string' && s.id.length > 0 && typeof s.actualSeconds === 'number') {
          cleanSessions.push({
            id: s.id,
            tag: typeof s.tag === 'string' && s.tag.length > 0 ? s.tag : '学习',
            mode: typeof s.mode === 'string' ? s.mode : 'pomodoro',
            plannedMinutes: typeof s.plannedMinutes === 'number' ? s.plannedMinutes : 25,
            actualSeconds: Math.max(0, Math.floor(s.actualSeconds)),
            sceneId: typeof s.sceneId === 'string' && s.sceneId.length > 0 ? s.sceneId : 'study',
            completed: s.completed === true,
            startedAt: typeof s.startedAt === 'number' ? s.startedAt : 0,
            endedAt: typeof s.endedAt === 'number' ? s.endedAt : 0,
            note: typeof s.note === 'string' ? s.note : '',
            todoId: typeof s.todoId === 'string' ? s.todoId : '',
            undistracted: s.undistracted === true
          });
        }
      }
      const rawPresets: MixPreset[] = Array.isArray(raw.presets) ? raw.presets : [];
      const cleanPresets: MixPreset[] = [];
      for (let i = 0; i < rawPresets.length; i++) {
        const p: MixPreset = rawPresets[i];
        if (p && !p.builtIn && typeof p.id === 'string' && p.id.length > 0) {
          cleanPresets.push({
            id: p.id,
            name: typeof p.name === 'string' && p.name.length > 0 ? p.name : '我的配方',
            builtIn: false,
            lofiId: typeof p.lofiId === 'string' ? p.lofiId : '',
            lofiGain: typeof p.lofiGain === 'number' ? p.lofiGain : 0,
            ambient: Array.isArray(p.ambient) ? p.ambient : [],
            sceneId: typeof p.sceneId === 'string' ? p.sceneId : '',
            phase: typeof p.phase === 'string' ? p.phase : '',
            weather: typeof p.weather === 'string' ? p.weather : ''
          });
        }
      }
      const bundle: BackupBundle = {
        app: BackupCodec.APP,
        version: raw.version > 0 ? raw.version : 1,
        exportedAt: raw.exportedAt > 0 ? raw.exportedAt : 0,
        sessions: cleanSessions,
        todos: normalizeTodoArray(rawTodos),
        presets: cleanPresets,
        ownedOrnaments: Array.isArray(raw.ownedOrnaments) ? raw.ownedOrnaments : [],
        placedOrnaments: Array.isArray(raw.placedOrnaments) ? raw.placedOrnaments : [],
        starsSpent: raw.starsSpent > 0 ? raw.starsSpent : 0,
        settings: {
          focusMinutes: settings.focusMinutes > 0 ? settings.focusMinutes : 25,
          breakMinutes: settings.breakMinutes > 0 ? settings.breakMinutes : 5,
          autoBreak: settings.autoBreak === true,
          roundsPerCycle: normalizeRoundsPerCycle(settings.roundsPerCycle),
          longBreakMinutes: normalizeLongBreakMinutes(settings.longBreakMinutes),
          pauseAudioOnBreak: settings.pauseAudioOnBreak === true,
          dailyGoalMinutes: normalizeDailyGoalMinutes(settings.dailyGoalMinutes),
          deepFocusMode: settings.deepFocusMode === true,
          keepScreenOn: settings.keepScreenOn !== false,
          chimeOn: settings.chimeOn !== false,
          motionMode: BackupCodec.motionOf(settings.motionMode),
          customTags: Array.isArray(settings.customTags) ? settings.customTags : [],
          sceneId: settings.sceneId ? settings.sceneId : 'study',
          phase: settings.phase ? settings.phase : 'night',
          weather: settings.weather ? settings.weather : 'rain',
          autoPhase: settings.autoPhase === true,
          ambient: Array.isArray(settings.ambient) ? settings.ambient : [],
          lofiId: settings.lofiId ? settings.lofiId : '',
          lofiGain: settings.lofiGain > 0 ? settings.lofiGain : 0
        }
      };
      return bundle;
    } catch (_e) {
      return null;
    }
  }

  static defaultSettings(): BackupSettings {
    return {
      focusMinutes: 25,
      breakMinutes: 5,
      autoBreak: false,
      roundsPerCycle: 4,
      longBreakMinutes: 15,
      pauseAudioOnBreak: false,
      dailyGoalMinutes: 60,
      deepFocusMode: false,
      keepScreenOn: true,
      chimeOn: true,
      motionMode: 'system',
      customTags: [],
      sceneId: 'study',
      phase: 'night',
      weather: 'rain',
      autoPhase: false,
      ambient: [],
      lofiId: '',
      lofiGain: 0
    };
  }

  private static motionOf(raw: string): MotionMode {
    return raw === 'on' || raw === 'off' ? raw : 'system';
  }
}
