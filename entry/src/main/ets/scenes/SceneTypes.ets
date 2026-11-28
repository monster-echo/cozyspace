/** 时段：白昼 / 黄昏 / 夜晚。 */
export type Phase = 'day' | 'dusk' | 'night';

/** 天气：晴 / 雨 / 雪。 */
export type Weather = 'clear' | 'rain' | 'snow';

/** 绘制时用的画布参数（设计坐标 1000×1400，底部居中锚定）。 */
export class Stage {
  /** 设计空间左 / 右两侧向外延伸的宽度 */
  leftExt: number = 0;
  rightExt: number = 0;
  /** 顶部向外延伸的高度（竖屏时画面上方多出来的墙 / 天空） */
  topExt: number = 0;

  constructor(leftExt: number, rightExt: number, topExt: number) {
    this.leftExt = leftExt;
    this.rightExt = rightExt;
    this.topExt = topExt;
  }

  get left(): number {
    return -this.leftExt;
  }

  get right(): number {
    return 1000 + this.rightExt;
  }

  get top(): number {
    return -this.topExt;
  }

  /** 画布整体宽度（设计单位）。 */
  get width(): number {
    return 1000 + this.leftExt + this.rightExt;
  }
}

/** 一个摆件（场景里的小物件）：用专注攒的星光兑换。 */
export interface OrnamentDef {
  id: string;
  name: string;
  /** 兑换所需的星光 */
  cost: number;
  /** 高阶摆件池：需要 Pro 才能摆放 */
  isPro: boolean;
  hint: string;
}

/** 场景的静态层画手与动效配置都在 SceneCatalog 里登记；这里只是对外的类型。 */
export interface SceneDef {
  id: string;
  name: string;
  hint: string;
  isPro: boolean;
  /** 0 室内 / 1 户外 */
  outdoor: boolean;
  /** 这个场景允许哪些天气 */
  weathers: Weather[];
  /** 默认混音预设里的环境音 */
  defaultAmbient: string;
}

/** 场景摆件的摆放状态：id → 是否已摆出。 */
export class OrnamentState {
  tea: boolean = false;
  plant: boolean = false;
  cat: boolean = false;
  candle: boolean = false;
  radio: boolean = false;
  frame: boolean = false;
  lights: boolean = false;

  static fromIds(ids: string[]): OrnamentState {
    const s: OrnamentState = new OrnamentState();
    for (let i = 0; i < ids.length; i++) {
      if (ids[i] === 'tea') {
        s.tea = true;
      } else if (ids[i] === 'plant') {
        s.plant = true;
      } else if (ids[i] === 'cat') {
        s.cat = true;
      } else if (ids[i] === 'candle') {
        s.candle = true;
      } else if (ids[i] === 'radio') {
        s.radio = true;
      } else if (ids[i] === 'frame') {
        s.frame = true;
      } else if (ids[i] === 'lights') {
        s.lights = true;
      }
    }
    return s;
  }

  toIds(): string[] {
    const ids: string[] = [];
    if (this.tea) {
      ids.push('tea');
    }
    if (this.plant) {
      ids.push('plant');
    }
    if (this.cat) {
      ids.push('cat');
    }
    if (this.candle) {
      ids.push('candle');
    }
    if (this.radio) {
      ids.push('radio');
    }
    if (this.frame) {
      ids.push('frame');
    }
    if (this.lights) {
      ids.push('lights');
    }
    return ids;
  }
}
