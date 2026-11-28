import { StereoVoice } from './StereoVoice';
import { SoundCatalog } from '../SoundCatalog';
import { FireSound, HumSound, NoiseSound, RainSound, StreamSound, ThunderSound, WavesSound, WindSound } from './Ambience';
import { AquariumSound, CafeSound, ClockSound, FanSound, KeyboardSound, PageSound, TrainSound } from './LifeSounds';
import { BirdsSound, ChimesSound, CricketsSound, FrogsSound } from './Nature';
import { LofiStation } from '../lofi/LofiStation';

/**
 * 声部工厂：按目录 id 创建对应的生成器。
 * 新增声音只需在 SoundCatalog 登记、在这里接上构造，混音器与界面都不用改。
 */
export class VoiceFactory {
  /** raw = true 时跳过响度补偿，音频实验室重新校准响度时用。 */
  static create(id: string, sampleRate: number, raw: boolean = false): StereoVoice | null {
    const g: number = raw ? 1 : SoundCatalog.trimOf(id);
    switch (id) {
      case 'rain_window':
        return new RainSound(101, false, g, sampleRate);
      case 'rain_roof':
        return new RainSound(102, true, g, sampleRate);
      case 'fireplace':
        return new FireSound(103, g, sampleRate);
      case 'waves':
        return new WavesSound(104, g, sampleRate);
      case 'wind':
        return new WindSound(105, false, g, sampleRate);
      case 'snowstorm':
        return new WindSound(106, true, g, sampleRate);
      case 'white':
        return new NoiseSound(107, 0, g, sampleRate);
      case 'pink':
        return new NoiseSound(108, 1, g, sampleRate);
      case 'brown':
        return new NoiseSound(109, 2, g, sampleRate);
      case 'thunder':
        return new ThunderSound(110, g, sampleRate);
      case 'stream':
        return new StreamSound(111, g, sampleRate);
      case 'hum':
        return new HumSound(112, g, sampleRate);
      case 'cafe':
        return new CafeSound(113, g, sampleRate);
      case 'clock':
        return new ClockSound(114, g, sampleRate);
      case 'train':
        return new TrainSound(115, g, sampleRate);
      case 'keyboard':
        return new KeyboardSound(116, g, sampleRate);
      case 'pages':
        return new PageSound(117, g, sampleRate);
      case 'fan':
        return new FanSound(118, g, sampleRate);
      case 'aquarium':
        return new AquariumSound(119, g, sampleRate);
      case 'crickets':
        return new CricketsSound(120, g, sampleRate);
      case 'frogs':
        return new FrogsSound(121, g, sampleRate);
      case 'birds':
        return new BirdsSound(122, g, sampleRate);
      case 'chimes':
        return new ChimesSound(123, g, sampleRate);
      default:
        return SoundCatalog.isLofi(id) ? new LofiStation(id, g, sampleRate) : null;
    }
  }
}
