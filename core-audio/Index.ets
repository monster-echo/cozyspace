/**
 * core-audio：全系列共享的音频引擎。
 *
 * 分层（自下而上）：
 * - dsp/      纯算法：随机数、滤波器、延迟线、颗粒声部、混响、包络
 * - sounds/   环境音生成器与一次性提示音，VoiceFactory 按目录 id 创建
 * - lofi/     Lofi 生成式电台：乐器、鼓组、音序器
 * - mixer/    MixerGraph：多轨相加、平滑推子、软限幅，输出 16 位 PCM
 * - engine/   真机侧：Worker 主体、主线程门面 AudioEngine、AVSession
 *
 * dsp / sounds / lofi / mixer 不依赖任何系统接口，桌面音频实验室
 * （scripts/audio-lab）和真机跑的是同一份代码；接入新 App 时只需拷贝
 * 宿主 Worker 脚本并在 Ability 里 setHost。
 */
export { AudioFormat, TrackKind, MixTrack, MixerGraph } from './src/main/ets/mixer/MixerGraph';
export { AmbientMix, MixerTrackMessage, MixerGainMessage, MixerSfxMessage, MixerNotice } from './src/main/ets/engine/Messages';
export { MediaSession, MediaCommands } from './src/main/ets/engine/MediaSession';
export { MixerWorkerMain } from './src/main/ets/engine/MixerWorkerMain';
export { AudioEngine } from './src/main/ets/engine/AudioEngine';
export { SoundCatalog, AmbientDef, LofiDef, SoundTrim } from './src/main/ets/SoundCatalog';
export { VoiceFactory } from './src/main/ets/sounds/VoiceFactory';
export { StereoVoice } from './src/main/ets/sounds/StereoVoice';
export { SfxFactory } from './src/main/ets/sounds/Sfx';
