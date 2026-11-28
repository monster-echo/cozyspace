import { AmbientMix } from 'core-audio';
import { FocusSession, MixPreset, TodoItem, MotionMode } from './Types';

/** 需要随备份带走的偏好。 */
export interface BackupSettings {
  focusMinutes: number;
  breakMinutes: number;
  autoBreak: boolean;
  keepScreenOn: boolean;
  chimeOn: boolean;
  motionMode: string;
  customTags: string[];
  sceneId: string;
  phase: string;
  weather: string;
  /** 场景时段是否跟随本机时间（v1.1 新增，旧备份缺字段按关闭处理） */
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
  static readonly VERSION: number = 1;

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
      const bundle: BackupBundle = {
        app: BackupCodec.APP,
        version: raw.version > 0 ? raw.version : 1,
        exportedAt: raw.exportedAt > 0 ? raw.exportedAt : 0,
        sessions: raw.sessions ? raw.sessions : [],
        todos: raw.todos ? raw.todos : [],
        presets: raw.presets ? raw.presets.filter((p: MixPreset): boolean => !p.builtIn) : [],
        ownedOrnaments: raw.ownedOrnaments ? raw.ownedOrnaments : [],
        placedOrnaments: raw.placedOrnaments ? raw.placedOrnaments : [],
        starsSpent: raw.starsSpent > 0 ? raw.starsSpent : 0,
        settings: {
          focusMinutes: settings.focusMinutes > 0 ? settings.focusMinutes : 25,
          breakMinutes: settings.breakMinutes > 0 ? settings.breakMinutes : 5,
          autoBreak: settings.autoBreak === true,
          keepScreenOn: settings.keepScreenOn !== false,
          chimeOn: settings.chimeOn !== false,
          motionMode: BackupCodec.motionOf(settings.motionMode),
          customTags: settings.customTags ? settings.customTags : [],
          sceneId: settings.sceneId ? settings.sceneId : 'study',
          phase: settings.phase ? settings.phase : 'night',
          weather: settings.weather ? settings.weather : 'rain',
          autoPhase: settings.autoPhase === true,
          ambient: settings.ambient ? settings.ambient : [],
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
