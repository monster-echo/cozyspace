/** 一条环境音轨：声音 id 与推子位置（0~1）。 */
export interface AmbientMix {
  id: string;
  gain: number;
}

/** 主线程 → Worker：期望的完整混音状态（声明式，Worker 自己对齐差异）。 */
export interface MixerTrackMessage {
  type: string;
  ambient: AmbientMix[];
  lofiId: string;
  lofiGain: number;
  rampMs: number;
}

/** 主线程 → Worker：总音量与淡变时间。 */
export interface MixerGainMessage {
  type: string;
  gain: number;
  rampMs: number;
}

/** 主线程 → Worker：播一次提示音。 */
export interface MixerSfxMessage {
  type: string;
  id: string;
}

/** Worker → 主线程的通知。 */
export interface MixerNotice {
  type: string;
  text: string;
}
