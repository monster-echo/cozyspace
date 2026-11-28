import { AmbientMix } from 'core-audio';

/** 专注模式：番茄钟 / 自由正计时。 */
export type FocusMode = 'pomodoro' | 'countup';

/** 一次专注的记录。专注满一分钟才入库；不满一分钟的直接丢弃，不污染统计。 */
export interface FocusSession {
  id: string;
  tag: string;
  mode: string;
  plannedMinutes: number;
  actualSeconds: number;
  sceneId: string;
  completed: boolean;
  startedAt: number;
  endedAt: number;
}

/** 一套混音预设：一路 Lofi + 若干环境音。 */
export interface MixPreset {
  id: string;
  name: string;
  builtIn: boolean;
  lofiId: string;
  lofiGain: number;
  ambient: AmbientMix[];
}

export interface TodoItem {
  id: string;
  title: string;
  done: boolean;
  createdAt: number;
}

/** 减弱动态效果：跟随系统 / 开 / 关。 */
export type MotionMode = 'system' | 'on' | 'off';

/** 内置的专注标签。 */
export const BUILTIN_TAGS: string[] = ['学习', '阅读', '工作', '写作', '放空'];

/** 免费 / Pro 的分界（features.md §4）。 */
export class Limits {
  static readonly FREE_AMBIENT_TRACKS: number = 3;
  static readonly PRO_AMBIENT_TRACKS: number = 4;
  static readonly FREE_PRESETS: number = 2;
  static readonly FREE_SCENES: number = 2;
  static readonly PREVIEW_SECONDS: number = 15;
  static readonly MIN_SESSION_SECONDS: number = 60;
}
