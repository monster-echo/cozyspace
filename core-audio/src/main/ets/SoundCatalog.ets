/**
 * 声音目录：所有环境音与 Lofi 电台的元数据（名称、分类、免费 / Pro、响度补偿）。
 * 纯数据、不依赖任何系统接口，桌面音频实验室也会加载它。
 */

export interface AmbientDef {
  id: string;
  name: string;
  /** nature 自然 / indoor 室内 / noise 纯噪音 / life 生活 */
  category: string;
  isPro: boolean;
  /** 一句话听感描述，混音台列表的副标题 */
  hint: string;
}

export interface LofiDef {
  id: string;
  name: string;
  isPro: boolean;
  /** 电台的节奏与色调描述 */
  hint: string;
}

export interface SoundTrim {
  id: string;
  trim: number;
}

export class SoundCatalog {
  /** 免费 6 种（最多 3 轨混音）+ Pro 17 种（最多 4 轨）。 */
  static readonly ambient: AmbientDef[] = [
    { id: 'rain_window', name: '雨打窗户', category: 'nature', isPro: false, hint: '细雨轻敲玻璃，适合长时间专注' },
    { id: 'fireplace', name: '壁炉炉火', category: 'indoor', isPro: false, hint: '低沉的炉火与噼啪火星' },
    { id: 'cafe', name: '咖啡馆', category: 'indoor', isPro: false, hint: '远处的人声低语与偶尔的杯碟轻响' },
    { id: 'waves', name: '海浪', category: 'nature', isPro: false, hint: '一阵一阵涌上来的浪' },
    { id: 'keyboard', name: '键盘声', category: 'indoor', isPro: false, hint: '有人在旁边安静地敲字' },
    { id: 'pages', name: '翻书声', category: 'indoor', isPro: false, hint: '每隔一会儿翻过一页' },
    { id: 'thunder', name: '远雷', category: 'nature', isPro: true, hint: '天边滚过的闷雷' },
    { id: 'rain_roof', name: '雨打屋檐', category: 'nature', isPro: true, hint: '落在雨棚上的大雨' },
    { id: 'stream', name: '林间溪流', category: 'nature', isPro: true, hint: '潺潺流水与冒泡' },
    { id: 'birds', name: '林间鸟鸣', category: 'nature', isPro: true, hint: '晨光里的几只鸟' },
    { id: 'crickets', name: '夏夜虫鸣', category: 'nature', isPro: true, hint: '窗外的蟋蟀' },
    { id: 'frogs', name: '夏夜蛙鸣', category: 'nature', isPro: true, hint: '池塘边的青蛙' },
    { id: 'wind', name: '微风', category: 'nature', isPro: true, hint: '掠过窗边的风' },
    { id: 'snowstorm', name: '风雪呼啸', category: 'nature', isPro: true, hint: '屋外呼呼的风雪' },
    { id: 'fan', name: '电风扇', category: 'indoor', isPro: true, hint: '老风扇的嗡嗡与转动' },
    { id: 'clock', name: '老挂钟', category: 'indoor', isPro: true, hint: '一秒一格的滴答' },
    { id: 'train', name: '绿皮火车', category: 'life', isPro: true, hint: '车轮与铁轨的节奏' },
    { id: 'chimes', name: '风铃', category: 'life', isPro: true, hint: '起风时才响的风铃' },
    { id: 'aquarium', name: '水族箱', category: 'indoor', isPro: true, hint: '气泡与水泵的嗡鸣' },
    { id: 'hum', name: '空调低鸣', category: 'indoor', isPro: true, hint: '平稳的底噪，遮住环境杂音' },
    { id: 'white', name: '白噪音', category: 'noise', isPro: true, hint: '全频段均匀的沙沙声' },
    { id: 'pink', name: '粉红噪音', category: 'noise', isPro: true, hint: '比白噪音更柔和' },
    { id: 'brown', name: '棕噪音', category: 'noise', isPro: true, hint: '低沉厚重，像远处的瀑布' }
  ];

  /** Lofi 生成式电台：免费 3 个 + Pro 12 个，每个都是在固定和声上永不重复的即兴。 */
  static readonly lofi: LofiDef[] = [
    { id: 'lofi_rain_alley', name: '雨后巷口', isPro: false, hint: '中速 · 电钢与轻鼓 · 78 BPM' },
    { id: 'lofi_bookstore', name: '旧书店', isPro: false, hint: '慢速 · 铺底与拨弦 · 66 BPM' },
    { id: 'lofi_night_mart', name: '深夜便利店', isPro: false, hint: '中速 · 亮钢琴与刷鼓 · 84 BPM' },
    { id: 'lofi_rooftop', name: '天台黄昏', isPro: true, hint: '中速 · 明亮 · 80 BPM' },
    { id: 'lofi_last_train', name: '末班电车', isPro: true, hint: '慢速 · 低沉 · 68 BPM' },
    { id: 'lofi_cafe', name: '咖啡与奶泡', isPro: true, hint: '轻快 · 弹跳 · 88 BPM' },
    { id: 'lofi_tape_a', name: '磁带 A 面', isPro: true, hint: '慢速 · 磁带抖动 · 62 BPM' },
    { id: 'lofi_sunday', name: '星期天早晨', isPro: true, hint: '中速 · 温暖 · 74 BPM' },
    { id: 'lofi_window_rain', name: '窗边雨滴', isPro: true, hint: '慢速 · 稀疏 · 60 BPM' },
    { id: 'lofi_record_shop', name: '唱片店', isPro: true, hint: '中速 · 摇摆 · 76 BPM' },
    { id: 'lofi_afternoon', name: '周末午后', isPro: true, hint: '中速 · 慵懒 · 72 BPM' },
    { id: 'lofi_may_wind', name: '五月的风', isPro: true, hint: '轻快 · 清新 · 86 BPM' },
    { id: 'lofi_warm_milk', name: '温热的牛奶', isPro: true, hint: '极慢 · 柔和 · 56 BPM' },
    { id: 'lofi_slow_world', name: '慢速世界', isPro: true, hint: '慢速 · 空灵 · 64 BPM' },
    { id: 'lofi_paper_stars', name: '纸飞机与星球', isPro: true, hint: '慢速 · 钟琴 · 70 BPM' }
  ];

  /**
   * 响度补偿表：由 `node scripts/audio-lab/lab.mjs calib` 测得（LAB_SECONDS=30）。
   * 目标是推子 100% 时连续型声音 RMS ≈ -20 dBFS；稀疏型（挂钟、键盘、翻页、鸟鸣等）
   * 按峰值约束为主，所以平均响度更低，听感上以单声的清晰度为准。改了任何声音的合成参数后要重新校准。
   */
  static readonly trims: SoundTrim[] = [
    // 环境音
    { id: 'rain_window', trim: 1.287 },
    { id: 'fireplace', trim: 1.264 },
    { id: 'cafe', trim: 0.528 },
    { id: 'waves', trim: 2.808 },
    { id: 'keyboard', trim: 1.997 },
    { id: 'pages', trim: 1.233 },
    { id: 'thunder', trim: 1.503 },
    { id: 'rain_roof', trim: 0.529 },
    { id: 'stream', trim: 1.104 },
    { id: 'birds', trim: 4.843 },
    { id: 'crickets', trim: 1.605 },
    { id: 'frogs', trim: 1.773 },
    { id: 'wind', trim: 1.171 },
    { id: 'snowstorm', trim: 0.846 },
    { id: 'fan', trim: 0.362 },
    { id: 'clock', trim: 0.744 },
    { id: 'train', trim: 0.594 },
    { id: 'chimes', trim: 5.282 },
    { id: 'aquarium', trim: 1.689 },
    { id: 'hum', trim: 0.276 },
    { id: 'white', trim: 0.405 },
    { id: 'pink', trim: 0.825 },
    { id: 'brown', trim: 0.715 },
    // Lofi 电台
    { id: 'lofi_rain_alley', trim: 0.641 },
    { id: 'lofi_bookstore', trim: 1.101 },
    { id: 'lofi_night_mart', trim: 0.7 },
    { id: 'lofi_rooftop', trim: 0.625 },
    { id: 'lofi_last_train', trim: 0.729 },
    { id: 'lofi_cafe', trim: 0.608 },
    { id: 'lofi_tape_a', trim: 0.835 },
    { id: 'lofi_sunday', trim: 0.711 },
    { id: 'lofi_window_rain', trim: 1.083 },
    { id: 'lofi_record_shop', trim: 0.654 },
    { id: 'lofi_afternoon', trim: 0.701 },
    { id: 'lofi_may_wind', trim: 0.709 },
    { id: 'lofi_warm_milk', trim: 1.069 },
    { id: 'lofi_slow_world', trim: 1.073 },
    { id: 'lofi_paper_stars', trim: 1.058 },
  ];

  static trimOf(id: string): number {
    for (let i = 0; i < SoundCatalog.trims.length; i++) {
      if (SoundCatalog.trims[i].id === id) {
        return SoundCatalog.trims[i].trim;
      }
    }
    return 1;
  }

  static findAmbient(id: string): AmbientDef | null {
    for (let i = 0; i < SoundCatalog.ambient.length; i++) {
      if (SoundCatalog.ambient[i].id === id) {
        return SoundCatalog.ambient[i];
      }
    }
    return null;
  }

  static findLofi(id: string): LofiDef | null {
    for (let i = 0; i < SoundCatalog.lofi.length; i++) {
      if (SoundCatalog.lofi[i].id === id) {
        return SoundCatalog.lofi[i];
      }
    }
    return null;
  }

  static isLofi(id: string): boolean {
    return id.indexOf('lofi_') === 0;
  }
}
