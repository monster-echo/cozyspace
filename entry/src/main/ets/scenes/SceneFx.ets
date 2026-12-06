import { Phase, Weather, Stage, OrnamentState } from './SceneTypes';
import { K, Pal } from './SceneKit';

/**
 * 动效层：全部跑在设计坐标里，每帧只画「会动的东西」。
 * 静态插画由画手一次画好，这里叠一层透明画布，所以每个系统都很轻。
 * 所有系统都按 dt（秒）推进，24fps 下每帧 dt ≈ 0.042。
 */

function rand(min: number, max: number): number {
  return min + Math.random() * (max - min);
}

/** 区域内落下的雨丝：一条路径画完，裁剪由调用方负责。 */
class Rain {
  private xs: number[] = [];
  private ys: number[] = [];
  private lens: number[] = [];
  private speeds: number[] = [];
  private x: number;
  private y: number;
  private w: number;
  private h: number;
  private wind: number;
  private alpha: number;

  constructor(x: number, y: number, w: number, h: number, count: number, wind: number, alpha: number) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
    this.wind = wind;
    this.alpha = alpha;
    for (let i = 0; i < count; i++) {
      this.xs.push(rand(x, x + w));
      this.ys.push(rand(y, y + h));
      this.lens.push(rand(22, 58));
      this.speeds.push(rand(820, 1400));
    }
  }

  update(dt: number): void {
    for (let i = 0; i < this.xs.length; i++) {
      this.ys[i] += this.speeds[i] * dt;
      this.xs[i] += this.wind * dt;
      if (this.ys[i] > this.y + this.h) {
        this.ys[i] = this.y - 10;
        this.xs[i] = rand(this.x, this.x + this.w);
      }
      if (this.xs[i] > this.x + this.w) {
        this.xs[i] = this.x;
      }
    }
  }

  draw(ctx: CanvasRenderingContext2D): void {
    ctx.strokeStyle = `rgba(210,226,255,${this.alpha})`;
    ctx.lineWidth = 2.4;
    ctx.lineCap = 'round';
    ctx.beginPath();
    for (let i = 0; i < this.xs.length; i++) {
      ctx.moveTo(this.xs[i], this.ys[i]);
      ctx.lineTo(this.xs[i] - this.wind * this.lens[i] / 1100, this.ys[i] - this.lens[i]);
    }
    ctx.stroke();
  }
}

/** 飘落的雪花 / 花瓣：花瓣会旋转，雪花左右轻摆。 */
class Flakes {
  private xs: number[] = [];
  private ys: number[] = [];
  private sizes: number[] = [];
  private speeds: number[] = [];
  private phases: number[] = [];
  private spins: number[] = [];
  private x: number;
  private y: number;
  private w: number;
  private h: number;
  private petal: boolean;

  constructor(x: number, y: number, w: number, h: number, count: number, petal: boolean) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
    this.petal = petal;
    for (let i = 0; i < count; i++) {
      this.xs.push(rand(x, x + w));
      this.ys.push(rand(y, y + h));
      this.sizes.push(petal ? rand(7, 13) : rand(2.2, 5.2));
      this.speeds.push(petal ? rand(70, 150) : rand(34, 90));
      this.phases.push(rand(0, 6.28));
      this.spins.push(rand(-120, 120));
    }
  }

  update(dt: number, time: number): void {
    for (let i = 0; i < this.xs.length; i++) {
      this.ys[i] += this.speeds[i] * dt;
      this.xs[i] += Math.sin(time * 1.3 + this.phases[i]) * (this.petal ? 46 : 22) * dt
        + (this.petal ? 26 : 0) * dt;
      if (this.ys[i] > this.y + this.h) {
        this.ys[i] = this.y - 12;
        this.xs[i] = rand(this.x, this.x + this.w);
      }
      if (this.xs[i] > this.x + this.w) {
        this.xs[i] = this.x;
      }
    }
  }

  draw(ctx: CanvasRenderingContext2D, time: number): void {
    for (let i = 0; i < this.xs.length; i++) {
      if (this.petal) {
        K.ellipse(ctx, this.xs[i], this.ys[i], this.sizes[i], this.sizes[i] * 0.6,
          this.spins[i] * time + this.phases[i] * 60, i % 3 === 0 ? 'rgba(246,184,200,0.9)' : 'rgba(250,211,222,0.9)');
      } else {
        K.circle(ctx, this.xs[i], this.ys[i], this.sizes[i], `rgba(255,255,255,${0.5 + this.sizes[i] * 0.07})`);
      }
    }
  }
}

/** 光柱里慢慢浮动的微尘。 */
class Motes {
  private xs: number[] = [];
  private ys: number[] = [];
  private phases: number[] = [];

  constructor(x: number, y: number, w: number, h: number, count: number) {
    for (let i = 0; i < count; i++) {
      this.xs.push(rand(x, x + w));
      this.ys.push(rand(y, y + h));
      this.phases.push(rand(0, 6.28));
    }
  }

  draw(ctx: CanvasRenderingContext2D, time: number): void {
    for (let i = 0; i < this.xs.length; i++) {
      const px: number = this.xs[i] + Math.sin(time * 0.3 + this.phases[i]) * 26;
      const py: number = this.ys[i] + Math.cos(time * 0.22 + this.phases[i] * 1.7) * 20 - (time * 5 % 60);
      const a: number = 0.25 + 0.35 * (0.5 + 0.5 * Math.sin(time * 0.9 + this.phases[i]));
      K.circle(ctx, px, py, 2.6, `rgba(255,244,214,${a})`);
    }
  }
}

/** 横着飘的云：出了右边界就从左边回来。 */
class Clouds {
  private cx: number[] = [];
  private cy: number[] = [];
  private cs: number[] = [];
  private speeds: number[] = [];
  private alphas: number[] = [];
  private x: number;
  private y: number;
  private w: number;
  private h: number;

  constructor(x: number, y: number, w: number, h: number, count: number, speed: number) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
    for (let i = 0; i < count; i++) {
      this.cx.push(rand(x, x + w));
      this.cy.push(rand(y, y + h));
      this.cs.push(rand(50, 120));
      this.speeds.push(speed * rand(0.6, 1.4));
      this.alphas.push(rand(0.35, 0.7));
    }
  }

  update(dt: number): void {
    for (let i = 0; i < this.cx.length; i++) {
      this.cx[i] += this.speeds[i] * dt;
      if (this.cx[i] - this.cs[i] * 2 > this.x + this.w) {
        this.cx[i] = this.x - this.cs[i] * 2;
        this.cy[i] = rand(this.y, this.y + this.h);
      }
    }
  }

  draw(ctx: CanvasRenderingContext2D, color: string): void {
    for (let i = 0; i < this.cx.length; i++) {
      K.cloud(ctx, this.cx[i], this.cy[i], this.cs[i], color, this.alphas[i]);
    }
  }
}

/** 远处掠过的鸟：两笔会扇动的翅膀。 */
class Birds {
  private bx: number[] = [];
  private by: number[] = [];
  private bs: number[] = [];
  private bp: number[] = [];
  private x: number;
  private y: number;
  private w: number;
  private h: number;

  constructor(x: number, y: number, w: number, h: number, count: number) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
    for (let i = 0; i < count; i++) {
      this.bx.push(rand(x, x + w));
      this.by.push(rand(y, y + h));
      this.bs.push(rand(9, 16));
      this.bp.push(rand(0, 6.28));
    }
  }

  update(dt: number): void {
    for (let i = 0; i < this.bx.length; i++) {
      this.bx[i] += (40 + this.bs[i] * 3) * dt;
      if (this.bx[i] > this.x + this.w + 30) {
        this.bx[i] = this.x - 30;
        this.by[i] = rand(this.y, this.y + this.h);
      }
    }
  }

  draw(ctx: CanvasRenderingContext2D, time: number, color: string): void {
    ctx.strokeStyle = color;
    ctx.lineWidth = 3;
    ctx.lineCap = 'round';
    for (let i = 0; i < this.bx.length; i++) {
      const flap: number = Math.sin(time * 6 + this.bp[i]) * this.bs[i] * 0.55;
      const bx: number = this.bx[i];
      const by: number = this.by[i] + Math.sin(time * 1.4 + this.bp[i]) * 8;
      const s: number = this.bs[i];
      ctx.beginPath();
      ctx.moveTo(bx - s, by - flap);
      ctx.quadraticCurveTo(bx - s * 0.4, by + s * 0.2, bx, by);
      ctx.quadraticCurveTo(bx + s * 0.4, by + s * 0.2, bx + s, by - flap);
      ctx.stroke();
    }
  }
}

/** 从杯口升起的几缕水汽。 */
class Steam {
  private x: number;
  private y: number;
  private scale: number;

  constructor(x: number, y: number, scale: number) {
    this.x = x;
    this.y = y;
    this.scale = scale;
  }

  draw(ctx: CanvasRenderingContext2D, time: number): void {
    ctx.lineCap = 'round';
    for (let w = 0; w < 3; w++) {
      const phase: number = time * 0.55 + w * 2.1;
      const cycle: number = phase % 1;
      const rise: number = cycle * 70 * this.scale;
      const alpha: number = (1 - cycle) * 0.3;
      const bx: number = this.x + (w - 1) * 11 * this.scale;
      ctx.strokeStyle = `rgba(255,255,255,${alpha})`;
      ctx.lineWidth = 5 * this.scale;
      ctx.beginPath();
      ctx.moveTo(bx, this.y);
      ctx.quadraticCurveTo(bx + Math.sin(phase * 5) * 9 * this.scale, this.y - rise * 0.5,
        bx + Math.sin(phase * 5 + 1) * 14 * this.scale, this.y - rise);
      ctx.stroke();
    }
  }
}

/** 烟囱里一团团升起的烟。 */
class Smoke {
  private px: number[] = [];
  private py: number[] = [];
  private pr: number[] = [];
  private pa: number[] = [];
  private clock: number = 0;
  private x: number;
  private y: number;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }

  update(dt: number, wind: number): void {
    this.clock += dt;
    if (this.clock > 0.55) {
      this.clock = 0;
      this.px.push(this.x);
      this.py.push(this.y);
      this.pr.push(10);
      this.pa.push(0.26);
    }
    for (let i = this.px.length - 1; i >= 0; i--) {
      this.py[i] -= 40 * dt;
      this.px[i] += wind * dt + Math.sin(this.py[i] * 0.02) * 8 * dt;
      this.pr[i] += 17 * dt;
      this.pa[i] -= 0.055 * dt;
      if (this.pa[i] <= 0) {
        this.px.splice(i, 1);
        this.py.splice(i, 1);
        this.pr.splice(i, 1);
        this.pa.splice(i, 1);
      }
    }
  }

  draw(ctx: CanvasRenderingContext2D): void {
    for (let i = 0; i < this.px.length; i++) {
      K.circle(ctx, this.px[i], this.py[i], this.pr[i], `rgba(226,230,238,${this.pa[i]})`);
    }
  }
}

/** 极光：三条起伏的半透明光带。 */
class Aurora {
  private x: number;
  private y: number;
  private w: number;
  private h: number;

  constructor(x: number, y: number, w: number, h: number) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }

  draw(ctx: CanvasRenderingContext2D, time: number): void {
    ctx.lineCap = 'butt';
    const tints: string[] = ['110,240,180', '150,140,255', '110,220,240'];
    for (let k = 0; k < 3; k++) {
      ctx.strokeStyle = `rgba(${tints[k]},${0.075 + k * 0.01})`;
      ctx.lineWidth = 70 + k * 24;
      ctx.beginPath();
      for (let px = this.x; px <= this.x + this.w; px += 40) {
        const py: number = this.y + this.h * (0.3 + k * 0.16)
          + Math.sin(px * 0.006 + time * 0.25 + k) * 34 + Math.sin(px * 0.013 - time * 0.17 + k * 2) * 18;
        if (px === this.x) {
          ctx.moveTo(px, py);
        } else {
          ctx.lineTo(px, py);
        }
      }
      ctx.stroke();
    }
  }
}

/** 列车窗外流动的秋日风景：远山、树、电线杆三层视差。 */
class Landscape {
  private far: number = 0;
  private mid: number = 0;
  private near: number = 0;
  private x: number;
  private y: number;
  private w: number;
  private h: number;

  constructor(x: number, y: number, w: number, h: number) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
  }

  update(dt: number): void {
    this.far += 26 * dt;
    this.mid += 90 * dt;
    this.near += 190 * dt;
  }

  draw(ctx: CanvasRenderingContext2D, pal: Pal, weather: Weather): void {
    K.sky(ctx, this.x, this.y, this.w, this.h, pal, weather);
    const base: number = this.y + this.h;
    // 远山
    ctx.fillStyle = K.css(K.mix('108,128,92', pal.skyBottom, 0.5));
    ctx.beginPath();
    ctx.moveTo(this.x, this.y + this.h * 0.56);
    for (let px = 0; px <= this.w + 40; px += 40) {
      ctx.lineTo(this.x + px, this.y + this.h * 0.5 + Math.sin((px + this.far) * 0.008) * 46
        + Math.sin((px + this.far) * 0.021) * 16);
    }
    ctx.lineTo(this.x + this.w, base);
    ctx.lineTo(this.x, base);
    ctx.closePath();
    ctx.fill();
    // 田野
    K.rect(ctx, this.x, this.y + this.h * 0.68, this.w, this.h * 0.32, K.css(K.mix('206,158,84', pal.skyBottom, 0.28)));
    // 树：按固定间隔循环；夜里随天色一起变暗
    const dark: number = pal.lightOn ? 0.5 : 0.1;
    const leafA: string = K.css(K.mix('224,146,66', pal.skyBottom, dark));
    const leafB: string = K.css(K.mix('190,96,58', pal.skyBottom, dark));
    const spacing: number = 230;
    const start: number = -(this.mid % spacing) - spacing;
    for (let tx = start; tx < this.w + spacing; tx += spacing) {
      const ax: number = this.x + tx;
      K.rect(ctx, ax - 6, this.y + this.h * 0.56, 12, this.h * 0.18, K.css(K.mix('107,74,52', pal.skyBottom, dark * 0.6)));
      K.circle(ctx, ax - 6, this.y + this.h * 0.5, 50, leafA);
      K.circle(ctx, ax + 26, this.y + this.h * 0.55, 36, leafB);
      K.circle(ctx, ax - 26, this.y + this.h * 0.57, 30, leafB);
    }
    // 电线杆：最近最快
    const poleGap: number = 520;
    const poleStart: number = -(this.near % poleGap) - poleGap;
    for (let px = poleStart; px < this.w + poleGap; px += poleGap) {
      const ax: number = this.x + px;
      K.rect(ctx, ax - 7, this.y + this.h * 0.2, 14, this.h * 0.62, '#3E3430');
      K.rect(ctx, ax - 44, this.y + this.h * 0.26, 88, 8, '#3E3430');
    }
  }
}

/** 咖啡馆窗外走过的行人：两个圆角胶囊叠出剪影。 */
class Walkers {
  private wx: number[] = [];
  private wdir: number[] = [];
  private wspd: number[] = [];
  private clock: number = 2;
  private x: number;
  private y: number;
  private w: number;

  constructor(x: number, y: number, w: number) {
    this.x = x;
    this.y = y;
    this.w = w;
  }

  update(dt: number): void {
    this.clock -= dt;
    if (this.clock <= 0 && this.wx.length < 2) {
      this.clock = 3 + Math.random() * 5;
      const dir: number = Math.random() > 0.5 ? 1 : -1;
      this.wdir.push(dir);
      this.wspd.push(60 + Math.random() * 50);
      this.wx.push(dir > 0 ? this.x - 40 : this.x + this.w + 40);
    }
    for (let i = this.wx.length - 1; i >= 0; i--) {
      this.wx[i] += this.wdir[i] * this.wspd[i] * dt;
      if (this.wx[i] < this.x - 60 || this.wx[i] > this.x + this.w + 60) {
        this.wx.splice(i, 1);
        this.wdir.splice(i, 1);
        this.wspd.splice(i, 1);
      }
    }
  }

  draw(ctx: CanvasRenderingContext2D, time: number, night: boolean): void {
    for (let i = 0; i < this.wx.length; i++) {
      const bob: number = Math.sin(time * 8 + i) * 2;
      const color: string = night ? 'rgba(18,20,30,0.55)' : 'rgba(70,58,54,0.42)';
      K.rrect(ctx, this.wx[i] - 17, this.y - 128 + bob, 34, 96, 15, color);
      K.circle(ctx, this.wx[i], this.y - 140 + bob, 17, color);
    }
  }
}

/** 一点摇曳的暖光：蜡烛与油灯。 */
class Flicker {
  private x: number;
  private y: number;
  private r: number;
  private base: number;

  constructor(x: number, y: number, r: number, base: number) {
    this.x = x;
    this.y = y;
    this.r = r;
    this.base = base;
  }

  draw(ctx: CanvasRenderingContext2D, time: number, glow: string): void {
    const a: number = this.base * (0.86 + 0.09 * Math.sin(time * 9.3) + 0.05 * Math.sin(time * 23.7 + 1));
    K.glow(ctx, this.x, this.y, this.r, glow, a);
  }
}

/** 小橘猫陪伴微动效：每 4~6 秒自然眨眼一次、胸腹柔和呼吸起伏、尾尖轻摆（省电/减弱动态时由 SceneStage 停表）。 */
class CatCompanion {
  private x: number;
  private y: number;
  private scale: number;
  private awake: boolean;
  private nextBlink: number = 4.5;
  private blinkTimer: number = 0;
  private static readonly BLINK_SEC: number = 0.22;

  constructor(x: number, y: number, scale: number, awake: boolean) {
    this.x = x;
    this.y = y;
    this.scale = scale;
    this.awake = awake;
    this.nextBlink = rand(4.0, 5.8);
  }

  update(dt: number): void {
    if (this.blinkTimer > 0) {
      this.blinkTimer = Math.max(0, this.blinkTimer - dt);
      return;
    }
    this.nextBlink -= dt;
    if (this.nextBlink <= 0) {
      this.blinkTimer = CatCompanion.BLINK_SEC;
      this.nextBlink = rand(4.0, 6.0);
    }
  }

  draw(ctx: CanvasRenderingContext2D, time: number): void {
    ctx.save();
    ctx.translate(this.x, this.y);
    ctx.scale(this.scale, this.scale);

    const fur: string = '#F2A85E';
    const dark: string = '#D9823A';
    const cream: string = '#FFE2BF';
    const breath: number = 0.5 + 0.5 * Math.sin(time * 1.48);
    const swayX: number = Math.sin(time * 1.32) * 10.5;
    const swayY: number = Math.cos(time * 2.64) * 3.2;
    const blinking: boolean = this.blinkTimer > 0.04 && this.blinkTimer < CatCompanion.BLINK_SEC - 0.03;

    if (this.awake) {
      // 坐姿：尾尖轻摆 + 胸脯呼吸 + 眨眼
      ctx.strokeStyle = dark;
      ctx.lineWidth = 15;
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.moveTo(44, -6);
      ctx.quadraticCurveTo(73 + swayX * 0.35, -14, 80 + swayX, -45 + swayY);
      ctx.stroke();

      K.ellipse(ctx, 0, -48 - breath * 1.8, 52 + breath * 1.2, 50 + breath * 1.6, 0, fur);
      K.ellipse(ctx, 0, -36 - breath * 1.4, 30 + breath * 1.1, 34 + breath * 1.3, 0, cream);
      // 覆盖头部下半与眼周，保证眨眼切换干净无残影
      K.circle(ctx, 0, -108 - breath * 0.8, 40, fur);
      if (blinking) {
        K.stroke(ctx, [-20, -112 - breath * 0.8, -10, -112 - breath * 0.8], '#3A2A22', 3.2);
        K.stroke(ctx, [10, -112 - breath * 0.8, 20, -112 - breath * 0.8], '#3A2A22', 3.2);
      } else {
        K.circle(ctx, -15, -112 - breath * 0.8, 4.5, '#3A2A22');
        K.circle(ctx, 15, -112 - breath * 0.8, 4.5, '#3A2A22');
        K.circle(ctx, -13.6, -113.4 - breath * 0.8, 1.3, '#FFFDF8');
        K.circle(ctx, 16.4, -113.4 - breath * 0.8, 1.3, '#FFFDF8');
      }
      K.poly(ctx, [-5, -98 - breath * 0.8, 5, -98 - breath * 0.8, 0, -92 - breath * 0.8], '#E8898C');
      K.stroke(ctx, [-8, -92 - breath * 0.8, -16, -88 - breath * 0.8], '#3A2A22', 2);
      K.stroke(ctx, [8, -92 - breath * 0.8, 16, -88 - breath * 0.8], '#3A2A22', 2);
    } else {
      // 蜷卧姿：尾尖轻摆 + 背腹呼吸起伏 + 自然眨眼
      ctx.strokeStyle = dark;
      ctx.lineWidth = 17;
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.moveTo(-58, -8);
      ctx.quadraticCurveTo(-95 + swayX * 0.35, -14, -104 + swayX, -46 + swayY);
      ctx.stroke();

      const lift: number = breath * 2.4;
      K.ellipse(ctx, 0, -46 - lift * 0.5, 88 + breath * 1.2, 46 + lift * 0.6, 0, fur);
      K.ellipse(ctx, 8, -24 - lift * 0.3, 60 + breath * 1.0, 22 + lift * 0.5, 0, cream);
      K.stroke(ctx, [-40, -82 - lift * 0.8, -28, -62 - lift * 0.5], dark, 8);
      K.stroke(ctx, [-8, -90 - lift * 0.8, 2, -66 - lift * 0.5], dark, 8);
      K.stroke(ctx, [26, -84 - lift * 0.8, 34, -64 - lift * 0.5], dark, 8);

      const headY: number = -62 - lift * 0.35;
      K.circle(ctx, 62, headY, 37, fur);
      K.ellipse(ctx, 76, headY + 12, 20, 13, 0, cream);
      if (blinking) {
        K.stroke(ctx, [46, headY - 6, 56, headY - 6], '#3A2A22', 3.4);
        K.stroke(ctx, [72, headY - 6, 82, headY - 6], '#3A2A22', 3.4);
      } else {
        K.circle(ctx, 51, headY - 6, 4.2, '#3A2A22');
        K.circle(ctx, 77, headY - 6, 4.2, '#3A2A22');
        K.circle(ctx, 52.4, headY - 7.4, 1.3, '#FFFDF8');
        K.circle(ctx, 78.4, headY - 7.4, 1.3, '#FFFDF8');
      }
      K.poly(ctx, [62, headY + 4, 70, headY + 4, 66, headY + 9], '#E8898C');
    }
    ctx.restore();
  }
}

function catAnchorFor(sceneId: string): CatCompanion {
  if (sceneId === 'cafe') {
    return new CatCompanion(560, 1392, 0.86, false);
  }
  if (sceneId === 'seaside') {
    return new CatCompanion(200, 1040, 0.68, false);
  }
  if (sceneId === 'train') {
    return new CatCompanion(200, 1010, 0.84, false);
  }
  if (sceneId === 'sakura') {
    return new CatCompanion(812, 1296, 0.8, false);
  }
  if (sceneId === 'snow') {
    return new CatCompanion(546, 1014, 0.72, true);
  }
  return new CatCompanion(540, 1272, 0.86, false);
}

/** 串灯的闪烁：沿下垂的线等距取点。 */
class Twinkle {
  private x1: number;
  private y1: number;
  private x2: number;
  private y2: number;
  private sag: number;
  private count: number;

  constructor(x1: number, y1: number, x2: number, y2: number, sag: number, count: number) {
    this.x1 = x1;
    this.y1 = y1;
    this.x2 = x2;
    this.y2 = y2;
    this.sag = sag;
    this.count = count;
  }

  draw(ctx: CanvasRenderingContext2D, time: number, glow: string): void {
    for (let i = 1; i <= this.count; i++) {
      const t: number = i / (this.count + 1);
      const bx: number = this.x1 + (this.x2 - this.x1) * t;
      const by: number = this.y1 + (this.y2 - this.y1) * t + Math.sin(Math.PI * t) * this.sag + 8;
      const a: number = 0.2 + 0.16 * (0.5 + 0.5 * Math.sin(time * 2.4 + i * 1.9));
      K.glow(ctx, bx, by, 46, glow, a);
    }
  }
}

/** 各画手里摆件的坐标：水汽 / 烛光 / 串灯 / 窗户的位置，改了画手要同步改这里。 */
class Anchors {
  teaX: number;
  teaY: number;
  teaS: number;
  candleX: number;
  candleY: number;
  winX: number;
  winY: number;
  winW: number;
  winH: number;

  constructor(tx: number, ty: number, ts: number, cx: number, cy: number, wx: number, wy: number, ww: number,
    wh: number) {
    this.teaX = tx;
    this.teaY = ty;
    this.teaS = ts;
    this.candleX = cx;
    this.candleY = cy;
    this.winX = wx;
    this.winY = wy;
    this.winW = ww;
    this.winH = wh;
  }
}

function anchorsFor(sceneId: string): Anchors {
  if (sceneId === 'cafe') {
    return new Anchors(180, 1128, 0.92, 250, 1088, 44, 300, 912, 600);
  }
  if (sceneId === 'seaside') {
    return new Anchors(760, 1036, 0.9, 870, 994, 0, 0, 1000, 760);
  }
  if (sceneId === 'train') {
    return new Anchors(452, 942, 0.9, 560, 905, 150, 300, 700, 530);
  }
  if (sceneId === 'sakura') {
    return new Anchors(470, 1206, 0.9, 574, 1169, 0, 0, 1000, 830);
  }
  if (sceneId === 'snow') {
    return new Anchors(590, 950, 0.78, 334, 920, 0, 0, 1000, 950);
  }
  return new Anchors(300, 976, 1, 604, 930, 170, 330, 660, 520);
}

/** 串灯的走向：和各画手里 K.stringLights 的参数一致。 */
function lightRun(sceneId: string, st: Stage): number[] {
  if (sceneId === 'cafe') {
    return [30, 274, 970, 274, 70, 12];
  }
  if (sceneId === 'seaside') {
    return [530, 812, 910, 812, 36, 9];
  }
  if (sceneId === 'train') {
    return [120, 266, 880, 266, 30, 10];
  }
  if (sceneId === 'sakura') {
    return [st.left, 968, st.right, 968, 0, Math.round(st.width / 120)];
  }
  if (sceneId === 'snow') {
    return [210, 792, 714, 792, 26, 11];
  }
  return [150, 300, 850, 300, 54, 9];
}

/**
 * 每个场景的动效组合。configure 按场景 / 时段 / 天气 / 摆件重建各系统；
 * 之后每帧 update 一次、draw 一次。
 */
export class SceneFx {
  private time: number = 0;
  private rain: Rain | null = null;
  private glassRain: Rain | null = null;
  private flakes: Flakes | null = null;
  private motes: Motes | null = null;
  private clouds: Clouds | null = null;
  private birds: Birds | null = null;
  private landscape: Landscape | null = null;
  private smoke: Smoke | null = null;
  private aurora: Aurora | null = null;
  private walkers: Walkers | null = null;
  private steam: Steam | null = null;
  private flicker: Flicker | null = null;
  private twinkle: Twinkle | null = null;
  private cat: CatCompanion | null = null;
  private winX: number = 0;
  private winY: number = 0;
  private winW: number = 0;
  private winH: number = 0;

  configure(sceneId: string, st: Stage, phase: Phase, weather: Weather, orn: OrnamentState): void {
    this.rain = null;
    this.glassRain = null;
    this.flakes = null;
    this.motes = null;
    this.clouds = null;
    this.birds = null;
    this.landscape = null;
    this.smoke = null;
    this.aurora = null;
    this.walkers = null;
    this.steam = null;
    this.flicker = null;
    this.twinkle = null;
    this.cat = null;
    const a: Anchors = anchorsFor(sceneId);
    this.winX = a.winX;
    this.winY = a.winY;
    this.winW = a.winW;
    this.winH = a.winH;
    const fullH: number = 1400 - st.top;
    const rainy: boolean = weather === 'rain';
    const snowy: boolean = weather === 'snow';
    const night: boolean = phase === 'night';
    if (sceneId === 'study') {
      if (rainy) {
        this.glassRain = new Rain(a.winX, a.winY, a.winW, a.winH, 64, 90, 0.34);
      }
      if (phase === 'day') {
        this.motes = new Motes(180, 360, 640, 560, 26);
      }
    } else if (sceneId === 'cafe') {
      this.walkers = new Walkers(a.winX + 20, a.winY + a.winH * 0.84, a.winW - 40);
      if (phase === 'day' && !rainy) {
        this.motes = new Motes(60, 320, 880, 620, 30);
      }
      if (rainy) {
        this.glassRain = new Rain(a.winX, a.winY, a.winW, a.winH, 54, 70, 0.26);
      }
    } else if (sceneId === 'seaside') {
      this.clouds = new Clouds(st.left, st.top, st.width, 300, 5, 9);
      if (!rainy && !night) {
        this.birds = new Birds(st.left, st.top + 120, st.width, 260, 4);
      }
      if (rainy) {
        this.rain = new Rain(st.left, st.top, st.width, fullH - 500, 110, 120, 0.24);
      }
    } else if (sceneId === 'train') {
      this.landscape = new Landscape(a.winX, a.winY, a.winW, a.winH);
    } else if (sceneId === 'sakura') {
      this.flakes = new Flakes(st.left, st.top, st.width, fullH - 100, 40, true);
      this.clouds = new Clouds(st.left, st.top, st.width, 260, 4, 7);
      if (!rainy && !night) {
        this.birds = new Birds(st.left, st.top + 100, st.width, 220, 3);
      }
      if (rainy) {
        this.rain = new Rain(st.left, st.top, st.width, fullH - 500, 80, 110, 0.2);
      }
    } else if (sceneId === 'snow') {
      this.flakes = new Flakes(st.left, st.top, st.width, fullH, 90, false);
      this.smoke = new Smoke(574, 622);
      if (night && !snowy) {
        this.aurora = new Aurora(st.left, st.top, st.width, 520);
      }
    }
    if (orn.tea) {
      this.steam = new Steam(a.teaX, a.teaY - 46 * a.teaS, a.teaS);
    }
    if (orn.candle) {
      this.flicker = new Flicker(a.candleX, a.candleY - 58, 150, 0.34);
    }
    if (orn.lights) {
      const run: number[] = lightRun(sceneId, st);
      this.twinkle = new Twinkle(run[0], run[1], run[2], run[3], run[4], run[5]);
    }
    if (orn.cat || sceneId === 'study') {
      this.cat = catAnchorFor(sceneId);
    }
  }

  update(dt: number): void {
    this.time += dt;
    if (this.rain) {
      this.rain.update(dt);
    }
    if (this.glassRain) {
      this.glassRain.update(dt);
    }
    if (this.flakes) {
      this.flakes.update(dt, this.time);
    }
    if (this.clouds) {
      this.clouds.update(dt);
    }
    if (this.birds) {
      this.birds.update(dt);
    }
    if (this.landscape) {
      this.landscape.update(dt);
    }
    if (this.smoke) {
      this.smoke.update(dt, 22);
    }
    if (this.walkers) {
      this.walkers.update(dt);
    }
    if (this.cat) {
      this.cat.update(dt);
    }
  }

  /** 画一帧。ctx 已处于设计坐标（调用方做了平移缩放）。 */
  draw(ctx: CanvasRenderingContext2D, pal: Pal, weather: Weather): void {
    const t: number = this.time;
    // 先画要裁进窗户里的
    if (this.landscape) {
      ctx.save();
      K.clipWindow(ctx, this.winX, this.winY, this.winW, this.winH, 54);
      this.landscape.draw(ctx, pal, weather);
      ctx.restore();
    }
    if (this.glassRain) {
      ctx.save();
      K.clipRect(ctx, this.winX, this.winY, this.winW, this.winH);
      this.glassRain.draw(ctx);
      ctx.restore();
    }
    if (this.walkers) {
      ctx.save();
      K.clipRect(ctx, this.winX, this.winY, this.winW, this.winH);
      this.walkers.draw(ctx, t, pal.lightOn);
      ctx.restore();
    }
    // 全画幅的
    if (this.aurora) {
      this.aurora.draw(ctx, t);
    }
    if (this.clouds) {
      this.clouds.draw(ctx, weather === 'clear' ? 'rgb(255,255,255)' : 'rgb(214,218,224)');
    }
    if (this.birds) {
      this.birds.draw(ctx, t, 'rgba(50,46,60,0.55)');
    }
    if (this.rain) {
      this.rain.draw(ctx);
    }
    if (this.flakes) {
      this.flakes.draw(ctx, t);
    }
    if (this.motes) {
      this.motes.draw(ctx, t);
    }
    if (this.smoke) {
      this.smoke.draw(ctx);
    }
    // 摆件与猫咪陪伴动效
    if (this.cat) {
      this.cat.draw(ctx, t);
    }
    if (this.steam) {
      this.steam.draw(ctx, t);
    }
    if (this.flicker) {
      this.flicker.draw(ctx, t, pal.glow);
    }
    if (this.twinkle) {
      this.twinkle.draw(ctx, t, pal.glow);
    }
  }
}
