import { MixerWorkerMain } from 'core-audio';

/**
 * 音频混音 Worker：真正的渲染与写入都在 core-audio 的 MixerWorkerMain 里，
 * 这里只是入口。合成与混音跑在独立线程，主线程被页面卡住也不会让声音欠载。
 */
MixerWorkerMain.install();
