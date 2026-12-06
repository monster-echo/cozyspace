import { SceneDef, OrnamentDef, Phase, Weather, Stage, OrnamentState } from './SceneTypes';
import { K, Pal } from './SceneKit';
import { IndoorScenes } from './ScenesIndoor';
import { OutdoorScenes } from './ScenesOutdoor';

/**
 * 场景目录：有哪些场景、哪些摆件，以及「把某个场景画出来」的统一入口。
 * 场景数与 Pro 分界都在这里改：免费 2 套 + Pro 4 套（features.md §5 待确认项取的方案）。
 */
export class SceneCatalog {
  static readonly phases: Phase[] = ['day', 'dusk', 'night'];

  static readonly scenes: SceneDef[] = [
    { id: 'study', name: '雨夜书房', hint: '窗外细雨，一盏暖灯', isPro: false, outdoor: false,
      weathers: ['rain', 'clear'], defaultAmbient: 'rain_window' },
    { id: 'cafe', name: '午后咖啡馆', hint: '阳光、杯碟与低语', isPro: false, outdoor: false,
      weathers: ['clear', 'rain'], defaultAmbient: 'cafe' },
    { id: 'seaside', name: '海边小屋', hint: '日落、浪声与海风', isPro: true, outdoor: true,
      weathers: ['clear', 'rain'], defaultAmbient: 'waves' },
    { id: 'train', name: '秋日列车', hint: '窗外掠过的金色田野', isPro: true, outdoor: false,
      weathers: ['clear', 'rain'], defaultAmbient: 'train' },
    { id: 'sakura', name: '樱花阳台', hint: '风过时落一阵花', isPro: true, outdoor: true,
      weathers: ['clear', 'rain'], defaultAmbient: 'chimes' },
    { id: 'snow', name: '雪夜木屋', hint: '炉火与漫天大雪', isPro: true, outdoor: true,
      weathers: ['snow', 'clear'], defaultAmbient: 'fireplace' }
  ];

  /** 摆件：前三个免费池，后四个是 Pro 的高阶摆件池；都只能用专注攒的星光兑换。 */
  static readonly ornaments: OrnamentDef[] = [
    { id: 'tea', name: '热焙茶', cost: 120, isPro: false, hint: '一杯永远温热的茶' },
    { id: 'plant', name: '龟背竹', cost: 200, isPro: false, hint: '角落里慢慢长大的绿' },
    { id: 'cat', name: '打盹小橘', cost: 400, isPro: false, hint: '蜷在一边陪你专注的小猫' },
    { id: 'candle', name: '香薰蜡烛', cost: 320, isPro: true, hint: '一点摇曳的烛光' },
    { id: 'frame', name: '旅行相框', cost: 460, isPro: true, hint: '桌上一张小小的风景' },
    { id: 'radio', name: '复古收音机', cost: 640, isPro: true, hint: '旋钮停在常听的那个台' },
    { id: 'lights', name: '暖色串灯', cost: 800, isPro: true, hint: '沿窗沿亮起一串小灯' }
  ];

  /** 各场景的默认时段 / 天气：打开时的第一眼。 */
  static defaultPhase(sceneId: string): Phase {
    if (sceneId === 'cafe') {
      return 'day';
    }
    if (sceneId === 'seaside' || sceneId === 'train') {
      return 'dusk';
    }
    return 'night';
  }

  static defaultWeather(sceneId: string): Weather {
    if (sceneId === 'snow') {
      return 'snow';
    }
    return sceneId === 'study' ? 'rain' : 'clear';
  }

  /**
   * 按本机时间挑一个时段：5–9 晨光、9–17 午后、17–20 日落、其余深夜。
   * 晨光与午后都用 day 的色调，日落用 dusk，深夜用 night。
   */
  static phaseForHour(hour: number): Phase {
    if (hour >= 5 && hour < 17) {
      return 'day';
    }
    if (hour >= 17 && hour < 20) {
      return 'dusk';
    }
    return 'night';
  }

  static phaseForDate(date: Date): Phase {
    return SceneCatalog.phaseForHour(date.getHours());
  }

  static find(id: string): SceneDef {
    for (let i = 0; i < SceneCatalog.scenes.length; i++) {
      if (SceneCatalog.scenes[i].id === id) {
        return SceneCatalog.scenes[i];
      }
    }
    return SceneCatalog.scenes[0];
  }

  static findOrnament(id: string): OrnamentDef | null {
    for (let i = 0; i < SceneCatalog.ornaments.length; i++) {
      if (SceneCatalog.ornaments[i].id === id) {
        return SceneCatalog.ornaments[i];
      }
    }
    return null;
  }

  static phaseName(phase: Phase): string {
    return phase === 'day' ? '白昼' : (phase === 'dusk' ? '黄昏' : '夜晚');
  }

  /** 场景主色（十六进制）：桌面卡片拿它当渐变起点，不额外维护一套色板。 */
  static tint(sceneId: string, phase: Phase): string {
    const parts: string[] = SceneCatalog.palette(sceneId, phase).skyBottom.split(',');
    let out: string = '#';
    for (let i = 0; i < 3; i++) {
      const n: number = Math.max(0, Math.min(255, Number(parts[i])));
      out += (n < 16 ? '0' : '') + n.toString(16);
    }
    return out;
  }

  static weatherName(weather: Weather): string {
    return weather === 'clear' ? '晴' : (weather === 'rain' ? '雨' : '雪');
  }

  static palette(sceneId: string, phase: Phase): Pal {
    if (sceneId === 'seaside' || sceneId === 'sakura') {
      return Pal.outdoor(phase);
    }
    if (sceneId === 'snow') {
      return Pal.snow(phase);
    }
    return Pal.indoor(phase);
  }

  /** 把场景的静态层完整画一遍。ctx 已处于设计坐标。 */
  static paint(ctx: CanvasRenderingContext2D, sceneId: string, st: Stage, phase: Phase, weather: Weather,
    ornIds: string[], animateCat: boolean = false): void {
    const orn: OrnamentState = OrnamentState.fromIds(ornIds);
    // 画布底色先铺一层墙 / 天空的暗色，防止延伸区域漏出透明
    const pal: Pal = SceneCatalog.palette(sceneId, phase);
    K.rect(ctx, st.left, st.top, st.width, 1400 - st.top, K.css(pal.skyBottom));
    if (sceneId === 'cafe') {
      IndoorScenes.cafe(ctx, st, pal, phase, weather, orn, animateCat);
    } else if (sceneId === 'train') {
      IndoorScenes.train(ctx, st, pal, phase, weather, orn, animateCat);
    } else if (sceneId === 'seaside') {
      OutdoorScenes.seaside(ctx, st, pal, phase, weather, orn, animateCat);
    } else if (sceneId === 'sakura') {
      OutdoorScenes.sakura(ctx, st, pal, phase, weather, orn, animateCat);
    } else if (sceneId === 'snow') {
      OutdoorScenes.snow(ctx, st, pal, phase, weather, orn, animateCat);
    } else {
      IndoorScenes.study(ctx, st, pal, phase, weather, orn, animateCat);
    }
  }
}
