import { Phase, Weather } from './SceneTypes';

/**
 * 场景绘制的几何与配色工具。
 * 全部按「设计坐标」作画：中央 1000 宽、1400 高，原点在左上，y 向下。
 * 颜色约定：调色板里写 "r,g,b"，便于按需叠透明度；给画布的始终是完整的 CSS 颜色。
 */

/** 一套时段配色：天空三段、墙面上下、地面、木料明暗、暖光源。 */
export class Pal {
  skyTop: string;
  skyMid: string;
  skyBottom: string;
  wallTop: string;
  wallBottom: string;
  floor: string;
  wood: string;
  woodDark: string;
  /** 暖光源颜色，用在灯、窗、炉火的光晕上 */
  glow: string;
  /** 这个时段室内的灯是否亮着 */
  lightOn: boolean;
  stars: boolean;

  constructor(skyTop: string, skyMid: string, skyBottom: string, wallTop: string, wallBottom: string,
    floor: string, wood: string, woodDark: string, glow: string, lightOn: boolean, stars: boolean) {
    this.skyTop = skyTop;
    this.skyMid = skyMid;
    this.skyBottom = skyBottom;
    this.wallTop = wallTop;
    this.wallBottom = wallBottom;
    this.floor = floor;
    this.wood = wood;
    this.woodDark = woodDark;
    this.glow = glow;
    this.lightOn = lightOn;
    this.stars = stars;
  }

  /** 暖木色室内：书房、咖啡馆、列车。 */
  static indoor(phase: Phase): Pal {
    if (phase === 'day') {
      return new Pal('132,190,232', '186,220,240', '226,236,222', '236,224,200', '214,194,160', '150,104,72',
        '176,124,84', '116,76,52', '255,236,190', false, false);
    }
    if (phase === 'dusk') {
      return new Pal('78,74,150', '214,130,118', '246,186,124', '124,96,104', '92,66,78', '84,56,48',
        '120,78,58', '74,46,36', '255,190,120', true, false);
    }
    return new Pal('16,20,44', '34,44,84', '66,56,88', '40,46,80', '30,34,62', '46,36,46',
      '74,56,66', '44,32,40', '255,196,120', true, true);
  }

  /** 户外：海边、樱花阳台。 */
  static outdoor(phase: Phase): Pal {
    if (phase === 'day') {
      return new Pal('96,170,232', '160,210,240', '226,238,232', '226,204,168', '196,166,124', '150,124,96',
        '176,124,84', '116,76,52', '255,240,200', false, false);
    }
    if (phase === 'dusk') {
      return new Pal('70,70,150', '222,128,118', '250,190,120', '150,110,110', '104,72,80', '96,70,64',
        '128,82,60', '76,46,36', '255,180,110', true, false);
    }
    return new Pal('8,12,34', '22,34,72', '52,50,96', '52,58,96', '36,42,76', '52,58,92',
      '80,62,74', '46,36,46', '255,196,120', true, true);
  }

  /** 雪夜：冷色，木屋的暖窗是画面里唯一的暖色。 */
  static snow(phase: Phase): Pal {
    if (phase === 'day') {
      return new Pal('170,200,226', '214,228,238', '240,244,246', '224,230,238', '198,210,222', '222,230,238',
        '140,104,80', '92,68,52', '255,226,180', false, false);
    }
    if (phase === 'dusk') {
      return new Pal('92,86,160', '206,140,150', '244,196,150', '160,150,186', '120,116,152', '174,170,196',
        '122,88,70', '76,54,44', '255,184,120', true, false);
    }
    return new Pal('8,14,40', '24,40,84', '58,66,112', '62,72,112', '44,54,92', '140,152,184',
      '84,62,60', '48,36,38', '255,196,120', true, true);
  }
}

export function rgba(c: string, a: number): string {
  return `rgba(${c},${a})`;
}

/** 确定性伪随机（0~1）：同一颗星、同一栋楼每次都在同一位置。 */
export function hash(n: number): number {
  const x: number = Math.sin(n * 127.1 + 311.7) * 43758.5453;
  return x - Math.floor(x);
}

export class K {
  // ------------------------------------------------------------ 基础图形

  /** 竖向双色渐变矩形。 */
  static vgrad(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, top: string,
    bottom: string): void {
    const g: CanvasGradient = ctx.createLinearGradient(x, y, x, y + h);
    g.addColorStop(0, top);
    g.addColorStop(1, bottom);
    ctx.fillStyle = g;
    ctx.fillRect(x, y, w, h);
  }

  /** 天空：调色板的三段渐变；雨雪天整体去饱和压暗。 */
  static sky(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, pal: Pal, weather: Weather)
    : void {
    const overcast: number = weather === 'rain' ? 0.55 : (weather === 'snow' ? 0.38 : 0);
    const g: CanvasGradient = ctx.createLinearGradient(x, y, x, y + h);
    g.addColorStop(0, K.css(K.mix(pal.skyTop, '92,104,126', overcast)));
    g.addColorStop(0.62, K.css(K.mix(pal.skyMid, '126,136,150', overcast)));
    g.addColorStop(1, K.css(K.mix(pal.skyBottom, '168,174,184', overcast)));
    ctx.fillStyle = g;
    ctx.fillRect(x, y, w, h);
  }

  /** "r,g,b" 之间按 t 混合，返回 "r,g,b"。 */
  static mix(a: string, b: string, t: number): string {
    const pa: number[] = K.rgb(a);
    const pb: number[] = K.rgb(b);
    return `${Math.round(pa[0] + (pb[0] - pa[0]) * t)},${Math.round(pa[1] + (pb[1] - pa[1]) * t)},` +
      `${Math.round(pa[2] + (pb[2] - pa[2]) * t)}`;
  }

  /** "r,g,b" → "rgb(r,g,b)"。 */
  static css(c: string): string {
    return c.startsWith('#') ? c : `rgb(${c})`;
  }

  /** 颜色乘以系数（<0 变暗，>0 变亮）。支持 "#rrggbb" 与 "r,g,b"，返回 "rgb(...)"。 */
  static shade(c: string, factor: number): string {
    if (c.startsWith('#')) {
      const r: number = parseInt(c.substring(1, 3), 16);
      const g: number = parseInt(c.substring(3, 5), 16);
      const b: number = parseInt(c.substring(5, 7), 16);
      return K.css(K.clampRgb(`${r * factor},${g * factor},${b * factor}`));
    }
    return K.css(K.clampRgb(c.split(',').map((v: string): string => (Number(v) * factor).toFixed(0)).join(',')));
  }

  private static clampRgb(c: string): string {
    const p: number[] = K.rgb(c);
    return `${Math.max(0, Math.min(255, p[0]))},${Math.max(0, Math.min(255, p[1]))},${Math.max(0, Math.min(255, p[2]))}`;
  }

  private static rgb(c: string): number[] {
    const parts: string[] = c.split(',');
    return [Number(parts[0]), Number(parts[1]), Number(parts[2])];
  }

  static rect(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, fill: string): void {
    ctx.fillStyle = fill;
    ctx.fillRect(x, y, w, h);
  }

  static rrect(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number, fill: string)
    : void {
    ctx.fillStyle = fill;
    ctx.beginPath();
    ctx.roundRect(x, y, w, h, r);
    ctx.fill();
  }

  static circle(ctx: CanvasRenderingContext2D, cx: number, cy: number, r: number, fill: string): void {
    ctx.fillStyle = fill;
    ctx.beginPath();
    ctx.arc(cx, cy, r, 0, Math.PI * 2);
    ctx.fill();
  }

  /** 椭圆，rot 为旋转角度（度）。 */
  static ellipse(ctx: CanvasRenderingContext2D, cx: number, cy: number, rx: number, ry: number, rot: number,
    fill: string): void {
    ctx.fillStyle = fill;
    ctx.beginPath();
    ctx.ellipse(cx, cy, rx, ry, rot * Math.PI / 180, 0, Math.PI * 2);
    ctx.fill();
  }

  /** pts 为 [x0,y0,x1,y1,…]，自动闭合填充。 */
  static poly(ctx: CanvasRenderingContext2D, pts: number[], fill: string): void {
    ctx.fillStyle = fill;
    ctx.beginPath();
    ctx.moveTo(pts[0], pts[1]);
    for (let i = 2; i < pts.length; i += 2) {
      ctx.lineTo(pts[i], pts[i + 1]);
    }
    ctx.closePath();
    ctx.fill();
  }

  /** 折线描边。 */
  static stroke(ctx: CanvasRenderingContext2D, pts: number[], color: string, width: number): void {
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.beginPath();
    ctx.moveTo(pts[0], pts[1]);
    for (let i = 2; i < pts.length; i += 2) {
      ctx.lineTo(pts[i], pts[i + 1]);
    }
    ctx.stroke();
  }

  /** 只描轮廓不填充的多边形。 */
  static outline(ctx: CanvasRenderingContext2D, pts: number[], color: string, width: number): void {
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.lineJoin = 'round';
    ctx.beginPath();
    ctx.moveTo(pts[0], pts[1]);
    for (let i = 2; i < pts.length; i += 2) {
      ctx.lineTo(pts[i], pts[i + 1]);
    }
    ctx.closePath();
    ctx.stroke();
  }

  /** 柔和的径向光晕，c 为 "r,g,b"。 */
  static glow(ctx: CanvasRenderingContext2D, cx: number, cy: number, r: number, c: string, alpha: number): void {
    const g: CanvasGradient = ctx.createRadialGradient(cx, cy, 0, cx, cy, r);
    g.addColorStop(0, rgba(c, alpha));
    g.addColorStop(0.5, rgba(c, alpha * 0.32));
    g.addColorStop(1, rgba(c, 0));
    ctx.fillStyle = g;
    ctx.fillRect(cx - r, cy - r, r * 2, r * 2);
  }

  /** 把后续绘制裁剪到矩形里。调用方负责 restore。 */
  static clipRect(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number): void {
    ctx.beginPath();
    ctx.rect(x, y, w, h);
    ctx.clip();
  }

  // ------------------------------------------------------------ 天空元素

  static moon(ctx: CanvasRenderingContext2D, cx: number, cy: number, r: number): void {
    K.glow(ctx, cx, cy, r * 3.6, '255,240,200', 0.2);
    K.circle(ctx, cx, cy, r, '#F6EBBE');
    K.circle(ctx, cx - r * 0.28, cy + r * 0.16, r * 0.22, '#E6D9A6');
    K.circle(ctx, cx + r * 0.3, cy - r * 0.34, r * 0.14, '#EDE1B2');
  }

  static sun(ctx: CanvasRenderingContext2D, cx: number, cy: number, r: number, pal: Pal, dim: number = 1): void {
    K.glow(ctx, cx, cy, r * 4.4, pal.glow, 0.36 * dim);
    K.circle(ctx, cx, cy, r, rgba(pal.glow, 0.92 * dim));
  }

  /** 一朵云：几个相叠的椭圆。s 为半径量级。 */
  static cloud(ctx: CanvasRenderingContext2D, cx: number, cy: number, s: number, color: string, alpha: number)
    : void {
    ctx.globalAlpha = alpha;
    K.ellipse(ctx, cx, cy, s * 1.3, s * 0.4, 0, color);
    K.ellipse(ctx, cx - s * 0.62, cy + s * 0.06, s * 0.58, s * 0.3, 0, color);
    K.ellipse(ctx, cx + s * 0.6, cy + s * 0.08, s * 0.66, s * 0.3, 0, color);
    K.ellipse(ctx, cx + s * 0.08, cy - s * 0.26, s * 0.56, s * 0.4, 0, color);
    ctx.globalAlpha = 1;
  }

  /** 四角星（用作星芒与闪点）。 */
  static star(ctx: CanvasRenderingContext2D, cx: number, cy: number, r: number, alpha: number): void {
    ctx.globalAlpha = alpha;
    K.poly(ctx, [cx, cy - r, cx + r * 0.28, cy - r * 0.28, cx + r, cy, cx + r * 0.28, cy + r * 0.28, cx, cy + r,
      cx - r * 0.28, cy + r * 0.28, cx - r, cy, cx - r * 0.28, cy - r * 0.28], '#FFF6DC');
    ctx.globalAlpha = 1;
  }

  /** 夜空的星：只在晴天的夜晚出现，数量与范围由矩形决定。 */
  static stars(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, count: number,
    seed: number): void {
    for (let i = 0; i < count; i++) {
      const sx: number = x + hash(i * 3.1 + seed) * w;
      const sy: number = y + hash(i * 7.7 + seed + 50) * h;
      const r: number = 1.6 + hash(i * 1.9 + seed + 90) * 2.4;
      if (hash(i + seed + 130) > 0.86) {
        K.star(ctx, sx, sy, r * 2.4, 0.8);
      } else {
        K.circle(ctx, sx, sy, r, `rgba(255,250,232,${0.3 + hash(i + seed + 170) * 0.6})`);
      }
    }
  }

  /**
   * 室内窗外的一片「城市夜景」：天空 + 星月 / 太阳 + 两层楼群剪影，夜里亮着零星的窗。
   * 画在矩形 x,y,w,h 内。
   */
  static cityView(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, pal: Pal,
    phase: Phase, weather: Weather): void {
    K.sky(ctx, x, y, w, h, pal, weather);
    if (phase === 'night' && weather === 'clear') {
      K.stars(ctx, x, y, w, h * 0.6, 22, 3);
      K.moon(ctx, x + w * 0.74, y + h * 0.2, Math.min(w, h) * 0.07);
    } else if (phase === 'day') {
      K.sun(ctx, x + w * 0.72, y + h * 0.22, Math.min(w, h) * 0.09, pal, weather === 'clear' ? 1 : 0.45);
    } else if (phase === 'dusk') {
      K.sun(ctx, x + w * 0.6, y + h * 0.5, Math.min(w, h) * 0.085, pal, weather === 'clear' ? 1 : 0.5);
    }
    const baseY: number = y + h;
    const night: number = phase === 'night' ? 0.62 : (phase === 'dusk' ? 0.46 : 0.3);
    const far: string = K.css(K.mix(pal.skyBottom, '24,28,54', night));
    const near: string = K.css(K.mix(pal.skyBottom, '12,14,32', night + 0.18));
    // 远层
    let fx: number = x - 30;
    let i: number = 0;
    while (fx < x + w + 30) {
      const bw: number = 44 + hash(i + 5) * 60;
      const bh: number = h * (0.12 + hash(i + 9) * 0.16);
      K.rect(ctx, fx, baseY - bh, bw, bh + 2, far);
      fx += bw + 5;
      i += 1;
    }
    // 近层
    let nx: number = x - 40;
    i = 0;
    while (nx < x + w + 40) {
      const bw: number = 60 + hash(i + 101) * 84;
      const bh: number = h * (0.2 + hash(i + 57) * 0.26);
      K.rect(ctx, nx, baseY - bh, bw, bh + 2, near);
      if (pal.lightOn) {
        const cols: number = Math.max(1, Math.floor((bw - 16) / 26));
        const rows: number = Math.max(1, Math.floor((bh - 18) / 34));
        for (let c = 0; c < cols; c++) {
          for (let r = 0; r < rows; r++) {
            if (hash(i * 31 + c * 7 + r * 13 + 201) > 0.5) {
              K.rect(ctx, nx + 12 + c * 26, baseY - bh + 14 + r * 32, 10, 12, rgba(pal.glow, 0.72));
            }
          }
        }
      }
      nx += bw + 3;
      i += 1;
    }
  }

  /**
   * 窗的外框。Canvas 没有「挖洞」，所以外框必须先于玻璃内容画：
   * 先 windowFrameOuter，再把天空等玻璃内容裁剪到 (x, y, w, h) 里画，最后 windowBars 叠窗格。
   */
  static windowFrameOuter(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, radius: number,
    frame: string, width: number): void {
    K.rrect(ctx, x - width, y - width, w + width * 2, h + width * 2, radius + width * 0.6, frame);
    K.outline(ctx, [x - width, y - width, x + w + width, y - width, x + w + width, y + h + width,
      x - width, y + h + width], K.shade(frame, 1.1), 3);
  }

  /** 玻璃裁剪区（圆角矩形）。调用方负责 save / restore。 */
  static clipWindow(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, radius: number)
    : void {
    ctx.beginPath();
    ctx.roundRect(x, y, w, h, radius);
    ctx.clip();
  }

  /** 窗格：竖梃、横梃与玻璃内沿的暗线，画在玻璃内容之上。 */
  static windowBars(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, cols: number,
    rows: number, frame: string, frameDark: string, width: number): void {
    const bar: number = Math.max(8, width * 0.66);
    for (let c = 1; c < cols; c++) {
      K.rect(ctx, x + w * c / cols - bar / 2, y, bar, h, frame);
    }
    for (let r = 1; r < rows; r++) {
      K.rect(ctx, x, y + h * r / rows - bar / 2, w, bar, frame);
    }
    K.outline(ctx, [x, y, x + w, y, x + w, y + h, x, y + h], frameDark, 4);
  }

  // ------------------------------------------------------------ 摆件

  /** 小橘猫：awake 时睁眼坐着，否则蜷着打盹。drawTail=false 时把尾巴交给动效层轻轻摆动。 */
  static cat(ctx: CanvasRenderingContext2D, x: number, y: number, scale: number, awake: boolean,
    drawTail: boolean = true): void {
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(scale, scale);
    const fur: string = '#F2A85E';
    const dark: string = '#D9823A';
    const cream: string = '#FFE2BF';
    if (awake) {
      // 坐姿：竖起的身体 + 正面的脸
      if (drawTail) {
        K.stroke(ctx, [44, -6, 74, -14, 80, -44], dark, 15);
      }
      K.ellipse(ctx, 0, -48, 52, 50, 0, fur);
      K.ellipse(ctx, 0, -36, 30, 34, 0, cream);
      K.circle(ctx, 0, -108, 40, fur);
      K.poly(ctx, [-34, -124, -30, -158, -8, -136], fur);
      K.poly(ctx, [34, -124, 30, -158, 8, -136], fur);
      K.poly(ctx, [-28, -128, -26, -148, -14, -134], '#F1B6A0');
      K.poly(ctx, [28, -128, 26, -148, 14, -134], '#F1B6A0');
      K.circle(ctx, -15, -112, 4.5, '#3A2A22');
      K.circle(ctx, 15, -112, 4.5, '#3A2A22');
      K.poly(ctx, [-5, -98, 5, -98, 0, -92], '#E8898C');
      K.stroke(ctx, [-8, -92, -16, -88], '#3A2A22', 2);
      K.stroke(ctx, [8, -92, 16, -88], '#3A2A22', 2);
    } else {
      // 尾巴绕到身前
      if (drawTail) {
        K.stroke(ctx, [-58, -8, -96, -14, -104, -46], dark, 17);
      }
      K.ellipse(ctx, 0, -46, 88, 46, 0, fur);
      K.ellipse(ctx, 8, -24, 60, 22, 0, cream);
      K.stroke(ctx, [-40, -82, -28, -62], dark, 8);
      K.stroke(ctx, [-8, -90, 2, -66], dark, 8);
      K.stroke(ctx, [26, -84, 34, -64], dark, 8);
      K.circle(ctx, 62, -62, 37, fur);
      K.poly(ctx, [34, -86, 38, -116, 58, -94], fur);
      K.poly(ctx, [66, -96, 86, -118, 90, -84], fur);
      K.poly(ctx, [40, -90, 43, -106, 53, -94], '#F1B6A0');
      K.poly(ctx, [71, -98, 82, -110, 85, -90], '#F1B6A0');
      K.ellipse(ctx, 76, -50, 20, 13, 0, cream);
      K.circle(ctx, 51, -68, 4.2, '#3A2A22');
      K.circle(ctx, 77, -68, 4.2, '#3A2A22');
      K.circle(ctx, 52.4, -69.4, 1.3, '#FFFDF8');
      K.circle(ctx, 78.4, -69.4, 1.3, '#FFFDF8');
      K.poly(ctx, [62, -58, 70, -58, 66, -53], '#E8898C');
    }
    ctx.restore();
  }

  /** 盆栽。原点在盆底，scale=1 时高约 160。 */
  static plant(ctx: CanvasRenderingContext2D, x: number, y: number, scale: number, pot: string): void {
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(scale, scale);
    K.poly(ctx, [-40, -62, 40, -62, 31, 0, -31, 0], pot);
    K.rect(ctx, -44, -70, 88, 12, K.shade(pot, 0.82));
    const leaf: string = '#5C9E6A';
    const leafDark: string = '#3F7A4F';
    K.ellipse(ctx, -30, -106, 15, 36, -30, leafDark);
    K.ellipse(ctx, 26, -108, 15, 38, 26, leaf);
    K.ellipse(ctx, -2, -128, 14, 42, 3, leaf);
    K.ellipse(ctx, 40, -90, 12, 27, 54, leafDark);
    K.ellipse(ctx, -46, -86, 11, 25, -54, leaf);
    ctx.restore();
  }

  /** 一杯热茶。原点在杯底，scale=1 时高约 50。 */
  static cup(ctx: CanvasRenderingContext2D, x: number, y: number, scale: number, color: string): void {
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(scale, scale);
    K.ellipse(ctx, 0, 0, 46, 10, 0, K.shade(color, 0.78));
    ctx.strokeStyle = color;
    ctx.lineWidth = 7;
    ctx.beginPath();
    ctx.arc(32, -24, 14, -Math.PI * 0.55, Math.PI * 0.55);
    ctx.stroke();
    K.rrect(ctx, -30, -48, 60, 46, 12, color);
    K.ellipse(ctx, 0, -46, 27, 7, 0, K.shade(color, 0.74));
    K.ellipse(ctx, 0, -46, 22, 5, 0, '#B9773F');
    K.rect(ctx, -23, -38, 4, 22, 'rgba(255,255,255,0.28)');
    ctx.restore();
  }

  /** 香薰蜡烛：矮罐里一小簇火苗。原点在罐底。 */
  static candle(ctx: CanvasRenderingContext2D, x: number, y: number, scale: number): void {
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(scale, scale);
    K.ellipse(ctx, 0, 0, 26, 6, 0, 'rgba(0,0,0,0.12)');
    K.rrect(ctx, -23, -42, 46, 42, 10, '#E9DCC8');
    K.rect(ctx, -23, -42, 46, 9, '#D8C6AE');
    K.ellipse(ctx, 0, -40, 16, 4, 0, '#F4E9D4');
    K.rect(ctx, -1.5, -48, 3, 9, '#3A2A22');
    K.ellipse(ctx, 0, -58, 5.5, 11, 0, '#FFB347');
    K.ellipse(ctx, 0, -55, 2.5, 6, 0, '#FFF3C4');
    ctx.restore();
  }

  /** 复古收音机。原点在底部中点，scale=1 时宽 140。 */
  static radio(ctx: CanvasRenderingContext2D, x: number, y: number, scale: number): void {
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(scale, scale);
    K.ellipse(ctx, 0, 0, 76, 8, 0, 'rgba(0,0,0,0.14)');
    K.rrect(ctx, -70, -86, 140, 84, 14, '#B07A4C');
    K.rrect(ctx, -60, -76, 120, 54, 8, '#E8D9B8');
    for (let i = 0; i < 5; i++) {
      K.rect(ctx, -50, -68 + i * 8, 68, 3, '#B9A582');
    }
    K.circle(ctx, 42, -50, 16, '#5A4632');
    K.circle(ctx, 42, -50, 12, '#F4E9D0');
    K.stroke(ctx, [42, -50, 49, -57], '#B04A3C', 3);
    K.circle(ctx, -30, -11, 6, '#5A4632');
    K.circle(ctx, 0, -11, 6, '#5A4632');
    ctx.restore();
  }

  /** 桌面相框，里头是一小幅风景。原点在右下角。 */
  static frame(ctx: CanvasRenderingContext2D, x: number, y: number, scale: number): void {
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(scale, scale);
    K.poly(ctx, [-4, 0, 50, -92, 60, -86, 8, 0], '#7A5638');
    K.rrect(ctx, -52, -104, 78, 104, 6, '#C79A66');
    K.rect(ctx, -44, -96, 62, 88, '#9CCBE6');
    K.poly(ctx, [-44, -24, -16, -58, 6, -38, 18, -52, 18, -8, -44, -8], '#6FA87C');
    K.circle(ctx, 4, -78, 8, '#FFE08A');
    ctx.restore();
  }

  /** 串灯：两点之间垂下一根线，等距挂着小灯泡。原样画在静态层，闪烁交给动效层。 */
  static stringLights(ctx: CanvasRenderingContext2D, x1: number, y1: number, x2: number, y2: number, sag: number,
    count: number, glow: string): void {
    const pts: number[] = [];
    for (let i = 0; i <= 16; i++) {
      const t: number = i / 16;
      pts.push(x1 + (x2 - x1) * t, y1 + (y2 - y1) * t + Math.sin(Math.PI * t) * sag);
    }
    K.stroke(ctx, pts, 'rgba(30,26,36,0.8)', 3);
    for (let i = 1; i <= count; i++) {
      const t: number = i / (count + 1);
      const bx: number = x1 + (x2 - x1) * t;
      const by: number = y1 + (y2 - y1) * t + Math.sin(Math.PI * t) * sag;
      K.glow(ctx, bx, by + 8, 34, glow, 0.3);
      K.circle(ctx, bx, by + 8, 5.5, rgba(glow, 0.95));
    }
  }
}
