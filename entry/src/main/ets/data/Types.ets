import { AmbientMix } from 'core-audio';
export {
  TodoItem,
  TodoPriority,
  TodoFilter,
  TODO_TAGS,
  MAX_ACTIVE_TODOS
} from '../model/TodoLogic';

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
  note?: string;
  todoId?: string;
  undistracted?: boolean;
}

/** 一套混音预设：一路 Lofi + 若干环境音，可选绑定当前场景与时段。 */
export interface MixPreset {
  id: string;
  name: string;
  builtIn: boolean;
  lofiId: string;
  lofiGain: number;
  ambient: AmbientMix[];
  sceneId?: string;
  phase?: string;
  weather?: string;
}

/** 减弱动态效果：跟随系统 / 开 / 关。 */
export type MotionMode = 'system' | 'on' | 'off';

/** 内置的专注标签（与待办标签打通）。 */
export const BUILTIN_TAGS: string[] = ['工作', '学习', '阅读', '创作', '生活', '放空'];

/** 免费 / Pro 的分界（features.md §4）。 */
export class Limits {
  static readonly FREE_AMBIENT_TRACKS: number = 3;
  static readonly PRO_AMBIENT_TRACKS: number = 4;
  static readonly FREE_PRESETS: number = 2;
  static readonly FREE_SCENES: number = 2;
  static readonly PREVIEW_SECONDS: number = 15;
  static readonly MIN_SESSION_SECONDS: number = 60;
  static readonly MAX_ALL_TAGS: number = 16;
}
