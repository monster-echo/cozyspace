/** 场景之上悬浮控件的统一观感：深色半透明磨砂底，白字对比度始终 ≥ 7:1。 */
export class Glass {
  static readonly BG: string = 'rgba(18,20,28,0.72)';
  static readonly BG_SOFT: string = 'rgba(18,20,28,0.55)';
  static readonly BORDER: string = 'rgba(255,255,255,0.16)';
  static readonly FILL: string = 'rgba(255,255,255,0.10)';
  static readonly INK: string = '#F5F2FB';
  static readonly INK_DIM: string = '#C9C3D8';
  static readonly ACCENT: string = '#8B7FD6';
  static readonly RADIUS: number = 24;
}

/** 动效时长（设计规范 §1 治愈系列：慢、呼吸感 300~600ms）。 */
export class Motion {
  static readonly FADE: number = 320;
  static readonly BREATH: number = 4200;
}

/** 一句温馨的完成结语，按专注时长随手挑一句。 */
const CLOSING_LINES: string[] = [
  '这一段安静的时间，是你留给自己的。',
  '窗外的雨还在下，你已经往前走了一段。',
  '不必着急，节奏比速度更重要。',
  '给自己一点掌声，这一轮很认真。',
  '风穿过树梢，你专注的样子很好看。',
  '慢一点也没关系，你一直在路上。',
  '今天的你，比早上的你多走了一步。',
  '留一点空白，灵感会自己走进来。'
];

export function closingLine(seconds: number): string {
  const idx: number = Math.floor(seconds / 60) % CLOSING_LINES.length;
  return CLOSING_LINES[idx];
}
