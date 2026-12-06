import { Stage, Phase, Weather, OrnamentState } from './SceneTypes';
import { K, Pal, rgba, hash } from './SceneKit';

/**
 * 三个室内场景的静态层：雨夜书房、午后咖啡馆、秋日列车。
 * 每个画手只负责「不动的部分」；雨丝、水汽、猫的呼吸、窗外掠过的风景都在 SceneFx 里。
 */
export class IndoorScenes {
  /** 统一调色：夜里整体压一层冷蓝，黄昏压一层暖橙，让所有元素服从同一个时段。 */
  static grade(ctx: CanvasRenderingContext2D, st: Stage, phase: Phase, strength: number): void {
    if (phase === 'night') {
      K.rect(ctx, st.left, st.top, st.width, 1400 - st.top, `rgba(14,18,48,${0.2 * strength})`);
    } else if (phase === 'dusk') {
      K.rect(ctx, st.left, st.top, st.width, 1400 - st.top, `rgba(255,146,86,${0.08 * strength})`);
    }
  }

  // ------------------------------------------------------------------ 雨夜书房

  static study(ctx: CanvasRenderingContext2D, st: Stage, pal: Pal, phase: Phase, weather: Weather,
    orn: OrnamentState, animateCat: boolean = false): void {
    // 墙
    K.vgrad(ctx, st.left, st.top, st.width, 1004 - st.top, rgba(pal.wallTop, 1), rgba(pal.wallBottom, 1));
    // 木地板 + 拼缝
    K.vgrad(ctx, st.left, 1004, st.width, 396, K.css(pal.floor), K.css(K.mix(pal.floor, '0,0,0', 0.4)));
    for (let i = 0; i < 7; i++) {
      K.rect(ctx, st.left, 1058 + i * 48, st.width, 2, 'rgba(0,0,0,0.11)');
    }
    // 踢脚线
    K.rect(ctx, st.left, 984, st.width, 20, K.css(pal.woodDark));
    K.rect(ctx, st.left, 984, st.width, 3, K.css(pal.wood));
    // 地毯
    const rug: string = K.mix('139,127,214', pal.floor, 0.35);
    K.ellipse(ctx, 520, 1256, 460, 116, 0, rgba(rug, 0.9));
    K.ellipse(ctx, 520, 1256, 392, 90, 0, rgba(K.mix(rug, '255,255,255', 0.22), 0.75));
    K.ellipse(ctx, 520, 1256, 300, 62, 0, rgba(rug, 0.85));

    // 窗：外框 → 玻璃 → 窗格 → 窗台
    const wx: number = 170;
    const wy: number = 330;
    const ww: number = 660;
    const wh: number = 520;
    const fw: number = 20;
    const frame: string = K.css(pal.wood);
    const frameDark: string = K.css(pal.woodDark);
    K.windowFrameOuter(ctx, wx, wy, ww, wh, 8, frame, fw);
    ctx.save();
    K.clipRect(ctx, wx, wy, ww, wh);
    K.cityView(ctx, wx, wy, ww, wh, pal, phase, weather);
    // 玻璃上的斜向反光
    ctx.globalAlpha = 0.06;
    K.poly(ctx, [wx + 90, wy, wx + 270, wy, wx + 70, wy + wh, wx - 110, wy + wh], '#FFFFFF');
    K.poly(ctx, [wx + 430, wy, wx + 480, wy, wx + 280, wy + wh, wx + 230, wy + wh], '#FFFFFF');
    ctx.globalAlpha = 1;
    ctx.restore();
    K.windowBars(ctx, wx, wy, ww, wh, 2, 2, frame, frameDark, fw);
    K.rrect(ctx, wx - 64, wy + wh + fw, ww + 128, 26, 8, frame);
    K.rect(ctx, wx - 64, wy + wh + fw + 22, ww + 128, 5, frameDark);
    // 窗外透进来的光落在地面
    if (pal.lightOn) {
      K.glow(ctx, 500, 920, 440, pal.glow, 0.1);
    } else {
      K.glow(ctx, 500, 920, 440, '176,214,242', 0.12);
    }
    if (orn.lights) {
      K.stringLights(ctx, wx - fw, wy - fw - 10, wx + ww + fw, wy - fw - 10, 54, 9, pal.glow);
    }

    // 墙上的挂画
    K.rrect(ctx, 36, 420, 96, 128, 6, frameDark);
    K.rect(ctx, 46, 430, 76, 108, '#9CC4D8');
    K.poly(ctx, [46, 512, 72, 474, 96, 502, 110, 486, 122, 538, 46, 538], '#6E9A7A');
    K.rrect(ctx, 868, 470, 110, 84, 6, frameDark);
    K.rect(ctx, 877, 479, 92, 66, '#F2E6CC');
    for (let i = 0; i < 4; i++) {
      K.rect(ctx, 886, 490 + i * 12, 74 - (i % 2) * 18, 4, '#B9A98C');
    }
    // 角落里的吊灯
    K.rect(ctx, 898, st.top, 4, 196 - st.top, '#2A2430');
    K.poly(ctx, [838, 262, 962, 262, 932, 198, 868, 198], frameDark);
    K.ellipse(ctx, 900, 262, 62, 10, 0, K.shade(pal.woodDark, 0.8));
    if (pal.lightOn) {
      K.glow(ctx, 900, 272, 300, pal.glow, 0.24);
    }

    // 两侧的书架：只在横向有富余（横屏 / 平板）时出现
    if (st.leftExt > 110) {
      IndoorScenes.shelf(ctx, st.left + 30, 380, 230, 470, pal);
    }
    if (st.rightExt > 110) {
      IndoorScenes.shelf(ctx, st.right - 260, 380, 230, 470, pal);
    }

    // 书桌
    K.rect(ctx, st.left, 1020, st.width, 14, 'rgba(0,0,0,0.18)');
    K.rect(ctx, st.left, 976, st.width, 40, frame);
    K.rect(ctx, st.left, 976, st.width, 5, K.shade(pal.wood, 1.18));
    K.rect(ctx, st.left, 1012, st.width, 8, frameDark);
    K.rect(ctx, 96, 1016, 26, 292, frameDark);
    K.rect(ctx, 878, 1016, 26, 292, frameDark);
    K.rrect(ctx, 600, 1020, 290, 122, 6, K.shade(pal.wood, 0.92));
    K.rect(ctx, 600, 1080, 290, 3, frameDark);
    K.circle(ctx, 745, 1050, 7, frameDark);
    K.circle(ctx, 745, 1112, 7, frameDark);

    // 书桌上的一摞书与摊开的书
    K.rrect(ctx, 128, 950, 116, 26, 4, '#C76B5A');
    K.rrect(ctx, 140, 926, 96, 24, 4, '#5B86A8');
    K.rrect(ctx, 136, 902, 104, 24, 4, '#D9B45C');
    K.poly(ctx, [366, 976, 466, 952, 470, 976, 372, 998], '#F4EEE0');
    K.poly(ctx, [470, 976, 466, 952, 572, 968, 574, 992, 474, 998], '#E9E0CC');

    // 台灯
    K.ellipse(ctx, 852, 980, 48, 9, 0, frameDark);
    K.rect(ctx, 848, 850, 8, 130, frameDark);
    K.stroke(ctx, [852, 852, 798, 806], frameDark, 9);
    K.poly(ctx, [738, 826, 852, 826, 828, 762, 762, 762], pal.lightOn ? '#E9B456' : K.shade(pal.wood, 0.9));
    K.ellipse(ctx, 795, 826, 57, 9, 0, pal.lightOn ? '#FFE6A8' : K.shade(pal.woodDark, 0.8));
    if (pal.lightOn) {
      K.glow(ctx, 795, 850, 300, pal.glow, 0.3);
    }

    // 摆件
    if (orn.tea) {
      K.cup(ctx, 300, 976, 1, '#F1E8DA');
    }
    if (orn.candle) {
      K.candle(ctx, 604, 976, 1);
    }
    if (orn.radio) {
      K.radio(ctx, 700, 976, 0.88);
    }
    if (orn.frame) {
      K.frame(ctx, 972, 976, 0.72);
    }
    // 雨夜书房常驻陪伴小橘猫（其余场景通过兑换 cat 摆件随行）
    K.cat(ctx, 540, 1272, 0.86, false, !animateCat);
    if (orn.plant) {
      if (st.leftExt > 110) {
        K.plant(ctx, st.left + 96, 1312, 1.2, '#B9624C');
      } else {
        K.plant(ctx, 262, wy + wh + fw, 0.62, '#B9624C');
      }
    }
    IndoorScenes.grade(ctx, st, phase, 1);
  }

  /** 靠墙的书架：两层隔板，塞满高矮不一的书。 */
  private static shelf(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, pal: Pal): void {
    K.rrect(ctx, x, y, w, h, 8, K.css(pal.woodDark));
    const shelfYs: number[] = [y + h * 0.34, y + h * 0.68, y + h - 8];
    const palette: string[] = ['#C76B5A', '#5B86A8', '#D9B45C', '#7FA27A', '#B3836A', '#8E7CC3', '#E0D2B4'];
    for (let s = 0; s < shelfYs.length; s++) {
      const base: number = shelfYs[s];
      K.rect(ctx, x + 8, base, w - 16, 12, K.css(pal.wood));
      let bx: number = x + 16;
      let i: number = 0;
      while (bx < x + w - 34) {
        const bw: number = 14 + hash(s * 17 + i) * 16;
        const bh: number = 54 + hash(s * 29 + i * 3) * 46;
        const lean: boolean = hash(s * 41 + i * 7) > 0.86;
        if (lean) {
          ctx.save();
          ctx.translate(bx + bw, base);
          ctx.rotate(-0.22);
          K.rect(ctx, 0, -bh, bw, bh, palette[Math.floor(hash(i + s) * palette.length)]);
          ctx.restore();
        } else {
          K.rect(ctx, bx, base - bh, bw, bh, palette[Math.floor(hash(i + s) * palette.length)]);
        }
        bx += bw + 3;
        i += 1;
      }
    }
  }

  // ---------------------------------------------------------------- 午后咖啡馆

  static cafe(ctx: CanvasRenderingContext2D, st: Stage, pal: Pal, phase: Phase, weather: Weather,
    orn: OrnamentState, animateCat: boolean = false): void {
    // 墙
    K.vgrad(ctx, st.left, st.top, st.width, 960 - st.top, rgba(pal.wallTop, 1), rgba(pal.wallBottom, 1));
    K.rect(ctx, st.left, 944, st.width, 20, K.css(pal.woodDark));
    K.vgrad(ctx, st.left, 964, st.width, 436, K.css(pal.floor), K.css(K.mix(pal.floor, '0,0,0', 0.45)));
    // 菱形地砖
    for (let r = 0; r < 7; r++) {
      for (let c = -1; c < 6; c++) {
        const cx: number = st.left + (st.width / 5) * c + (r % 2) * (st.width / 10);
        const cy: number = 1010 + r * 62;
        K.poly(ctx, [cx, cy - 30, cx + 50, cy, cx, cy + 30, cx - 50, cy], r % 2 === 0 ? 'rgba(0,0,0,0.06)' : 'rgba(255,255,255,0.05)');
      }
    }

    // 整面的窗：三扇
    const wx: number = 44;
    const wy: number = 300;
    const ww: number = 912;
    const wh: number = 600;
    const fw: number = 14;
    const frame: string = '#4A3A32';
    K.windowFrameOuter(ctx, wx, wy, ww, wh, 18, frame, fw);
    ctx.save();
    K.clipWindow(ctx, wx, wy, ww, wh, 14);
    IndoorScenes.streetView(ctx, wx, wy, ww, wh, pal, phase, weather);
    ctx.globalAlpha = 0.07;
    K.poly(ctx, [wx + 140, wy, wx + 320, wy, wx + 120, wy + wh, wx - 60, wy + wh], '#FFFFFF');
    K.poly(ctx, [wx + 640, wy, wx + 700, wy, wx + 500, wy + wh, wx + 440, wy + wh], '#FFFFFF');
    ctx.globalAlpha = 1;
    ctx.restore();
    // 三扇之间的两根竖梃
    for (let c = 1; c < 3; c++) {
      K.rect(ctx, wx + ww * c / 3 - 7, wy, 14, wh, frame);
    }
    K.outline(ctx, [wx, wy, wx + ww, wy, wx + ww, wy + wh, wx, wy + wh], K.shade(frame, 0.75), 4);
    // 窗下的暖气片与窗台
    K.rrect(ctx, wx - 20, wy + wh + fw, ww + 40, 22, 6, K.css(pal.wood));
    for (let i = 0; i < 14; i++) {
      K.rrect(ctx, 90 + i * 60, 946, 34, 44, 8, 'rgba(0,0,0,0.12)');
    }
    // 白天：阳光从窗口斜铺到地上
    if (phase === 'day' && weather === 'clear') {
      ctx.globalAlpha = 0.1;
      K.poly(ctx, [120, wy + wh, 330, wy + wh, 110, 1400, st.left, 1400], '#FFE9A8');
      K.poly(ctx, [520, wy + wh, 720, wy + wh, 700, 1400, 430, 1400], '#FFE9A8');
      ctx.globalAlpha = 1;
    }
    if (orn.lights) {
      K.stringLights(ctx, wx - fw, wy - fw - 12, wx + ww + fw, wy - fw - 12, 70, 12, pal.glow);
    }

    // 三盏吊灯
    for (let i = 0; i < 3; i++) {
      const lx: number = 200 + i * 300;
      K.rect(ctx, lx - 2, st.top, 4, 210 - st.top, '#2A2430');
      K.poly(ctx, [lx - 66, 272, lx + 66, 272, lx + 30, 206, lx - 30, 206], K.shade(pal.woodDark, 0.9));
      K.ellipse(ctx, lx, 272, 66, 10, 0, pal.lightOn ? '#FFE6A8' : K.shade(pal.woodDark, 0.75));
      if (pal.lightOn) {
        K.glow(ctx, lx, 284, 260, pal.glow, 0.24);
      }
    }

    // 侧墙的小黑板（横向有富余时）
    if (st.leftExt > 110) {
      IndoorScenes.chalkboard(ctx, st.left + 40, 400, 220, 290, pal);
    }
    if (st.rightExt > 110) {
      IndoorScenes.chalkboard(ctx, st.right - 260, 400, 220, 290, pal);
    }

    // 吧台
    K.rect(ctx, st.left, 928, st.width, 36, K.css(pal.wood));
    K.rect(ctx, st.left, 928, st.width, 5, K.shade(pal.wood, 1.2));
    K.rect(ctx, st.left, 958, st.width, 6, K.css(pal.woodDark));
    const plank: number = 96;
    let px: number = st.left - 20;
    while (px < st.right) {
      K.rect(ctx, px, 964, plank - 4, 436, K.css(K.mix(pal.woodDark, pal.wood, 0.35 + 0.2 * hash(Math.round(px)))));
      K.rect(ctx, px + plank - 4, 964, 4, 436, 'rgba(0,0,0,0.22)');
      px += plank;
    }
    K.rect(ctx, st.left, 1250, st.width, 10, '#B08A4A');
    K.rect(ctx, st.left, 1258, st.width, 3, 'rgba(0,0,0,0.3)');

    // 咖啡机：圆角的钢制机身，顶部一排温杯，正面是品牌条、压力表和两个冲煮头
    const steel: string = K.css(K.mix('150,157,166', pal.wallBottom, 0.25));
    const steelLight: string = K.css(K.mix('206,211,216', pal.wallBottom, 0.2));
    const dark: string = K.css(K.mix('47,52,59', pal.wallBottom, 0.12));
    K.rrect(ctx, 560, 758, 300, 172, 22, steel);
    K.rrect(ctx, 580, 742, 260, 26, 8, steelLight);
    K.rrect(ctx, 600, 714, 46, 30, 8, '#F3EBDD');
    K.rrect(ctx, 656, 714, 46, 30, 8, '#F3EBDD');
    K.rrect(ctx, 712, 714, 46, 30, 8, '#F3EBDD');
    K.rrect(ctx, 580, 776, 260, 22, 8, K.css(K.mix('150,157,166', '0,0,0', 0.22)));
    K.circle(ctx, 710, 838, 24, '#F4F6F8');
    K.stroke(ctx, [710, 838, 722, 826], '#C7544C', 3);
    for (let h = 0; h < 2; h++) {
      const hx: number = 632 + h * 156;
      K.poly(ctx, [hx - 36, 874, hx + 36, 874, hx + 24, 902, hx - 24, 902], dark);
      K.rect(ctx, hx - 7, 900, 14, 14, dark);
      K.stroke(ctx, [hx, 910, hx - 22, 920], '#2A2430', 6);
    }
    K.stroke(ctx, [846, 852, 874, 882, 866, 920], steelLight, 7);
    K.rrect(ctx, 580, 912, 260, 12, 4, dark);
    // 玻璃罐里的曲奇
    K.rrect(ctx, 452, 850, 76, 78, 14, 'rgba(214,232,240,0.7)');
    K.rrect(ctx, 458, 842, 64, 12, 5, '#B08A4A');
    for (let c = 0; c < 6; c++) {
      K.circle(ctx, 472 + (c % 3) * 18, 914 - Math.floor(c / 3) * 20, 9, c % 2 === 0 ? '#B9784A' : '#8B5A34');
    }
    // 杯塔与蛋糕罩
    for (let i = 0; i < 3; i++) {
      K.rrect(ctx, 110 - i * 4, 908 - i * 14, 50 + i * 8, 14, 4, '#F3EBDD');
    }
    // 蛋糕罩：底座 + 一块蛋糕 + 半圆玻璃罩 + 顶上的小圆钮
    K.ellipse(ctx, 364, 928, 68, 10, 0, '#B08A4A');
    K.rrect(ctx, 338, 898, 52, 28, 6, '#C98A5C');
    K.rect(ctx, 338, 906, 52, 6, '#F2D9A6');
    ctx.fillStyle = 'rgba(220,235,242,0.5)';
    ctx.beginPath();
    ctx.arc(364, 922, 62, Math.PI, 0);
    ctx.closePath();
    ctx.fill();
    K.circle(ctx, 364, 856, 7, '#B08A4A');
    K.stroke(ctx, [318, 900, 334, 876], 'rgba(255,255,255,0.65)', 4);

    // 左前的小圆桌与凳子
    K.ellipse(ctx, 180, 1130, 150, 30, 0, K.css(pal.wood));
    K.rect(ctx, 168, 1130, 24, 240, K.css(pal.woodDark));
    K.ellipse(ctx, 180, 1372, 90, 14, 0, K.css(pal.woodDark));
    K.ellipse(ctx, 392, 1236, 70, 16, 0, K.shade(pal.wood, 0.9));
    K.rect(ctx, 384, 1236, 16, 150, K.css(pal.woodDark));

    // 摆件
    if (orn.tea) {
      K.cup(ctx, 180, 1128, 0.92, '#F1E8DA');
    }
    if (orn.candle) {
      K.candle(ctx, 250, 1128, 0.9);
    }
    if (orn.radio) {
      K.radio(ctx, 470, 928, 0.86);
    }
    if (orn.frame) {
      K.frame(ctx, 906, 928, 0.66);
    }
    if (orn.cat) {
      K.cat(ctx, 560, 1392, 0.86, false, !animateCat);
    }
    if (orn.plant) {
      if (st.leftExt > 110) {
        K.plant(ctx, st.left + 110, 1396, 1.3, '#B9624C');
      } else {
        K.plant(ctx, 80, 1396, 1.15, '#B9624C');
      }
    }
    IndoorScenes.grade(ctx, st, phase, 0.8);
  }

  /** 窗外的街景：天空、浅色的楼、行道树、人行道。 */
  private static streetView(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, pal: Pal,
    phase: Phase, weather: Weather): void {
    K.sky(ctx, x, y, w, h, pal, weather);
    if (phase === 'day') {
      K.sun(ctx, x + w * 0.2, y + h * 0.2, 54, pal, weather === 'clear' ? 1 : 0.4);
    } else if (phase === 'dusk') {
      K.sun(ctx, x + w * 0.78, y + h * 0.56, 60, pal, weather === 'clear' ? 1 : 0.5);
    }
    const ground: number = y + h * 0.84;
    const far: string = K.css(K.mix('214,196,164', pal.skyBottom, 0.35));
    const near: string = K.css(K.mix('176,140,110', pal.skyBottom, 0.3));
    // 远处一排楼
    let bx: number = x - 20;
    let i: number = 0;
    while (bx < x + w + 20) {
      const bw: number = 90 + hash(i + 9) * 70;
      const bh: number = h * (0.3 + hash(i + 21) * 0.26);
      K.rect(ctx, bx, ground - bh, bw, bh, far);
      const rows: number = Math.max(1, Math.floor(bh / 60));
      for (let r = 0; r < rows; r++) {
        for (let c = 0; c < Math.floor(bw / 46); c++) {
          K.rect(ctx, bx + 16 + c * 46, ground - bh + 22 + r * 60, 20, 26, rgba(pal.lightOn ? pal.glow : '70,82,104', 0.5));
        }
      }
      bx += bw + 8;
      i += 1;
    }
    // 近处的店铺：条纹雨棚
    K.rect(ctx, x + w * 0.56, ground - 190, 250, 190, near);
    for (let s = 0; s < 6; s++) {
      K.poly(ctx, [x + w * 0.56 + s * 42, ground - 190, x + w * 0.56 + s * 42 + 42, ground - 190,
        x + w * 0.56 + s * 42 + 56, ground - 140, x + w * 0.56 + s * 42 - 14, ground - 140], s % 2 === 0 ? '#D9685A' : '#F4EAD8');
    }
    K.rect(ctx, x + w * 0.56 + 34, ground - 120, 90, 120, rgba(pal.lightOn ? pal.glow : '150,180,206', 0.55));
    // 行道树
    K.rect(ctx, x + w * 0.22 - 9, ground - 150, 18, 150, '#6B4A34');
    const leaf: string = phase === 'night' ? '#2E4A3A' : '#5F9E6C';
    K.circle(ctx, x + w * 0.2, ground - 210, 78, leaf);
    K.circle(ctx, x + w * 0.29, ground - 180, 62, K.shade(leaf, 0.9));
    K.circle(ctx, x + w * 0.15, ground - 160, 56, K.shade(leaf, 1.08));
    // 人行道
    K.vgrad(ctx, x, ground, w, y + h - ground, '#B8AE9E', '#8E8578');
    for (let l = 0; l < 5; l++) {
      K.rect(ctx, x, ground + 18 + l * 24, w, 2, 'rgba(0,0,0,0.12)');
    }
  }

  /** 墙上的小黑板：手写体菜单用几道浅色短横线示意。 */
  private static chalkboard(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, pal: Pal)
    : void {
    K.rrect(ctx, x, y, w, h, 6, K.css(pal.woodDark));
    K.rrect(ctx, x + 12, y + 12, w - 24, h - 24, 4, '#26302C');
    K.rect(ctx, x + 40, y + 44, w - 80, 6, 'rgba(245,238,220,0.8)');
    for (let i = 0; i < 4; i++) {
      K.rect(ctx, x + 34, y + 92 + i * 40, w - 110 - (i % 2) * 24, 4, 'rgba(245,238,220,0.55)');
      K.rect(ctx, x + w - 58, y + 92 + i * 40, 22, 4, 'rgba(245,238,220,0.55)');
    }
  }

  // ------------------------------------------------------------------ 秋日列车

  static train(ctx: CanvasRenderingContext2D, st: Stage, pal: Pal, phase: Phase, weather: Weather,
    orn: OrnamentState, animateCat: boolean = false): void {
    // 车厢：上半米色墙板，下半木饰面
    // 车厢墙板以调色板为主、只掺一点米色，夜里才会跟着暗下来
    const wallTop: string = K.css(K.mix(pal.wallTop, '226,206,170', 0.3));
    const wallBottom: string = K.css(K.mix(pal.wallBottom, '206,182,142', 0.3));
    K.vgrad(ctx, st.left, st.top, st.width, 900 - st.top, wallTop, wallBottom);
    K.rect(ctx, st.left, 152, st.width, 10, K.css(pal.woodDark));
    K.vgrad(ctx, st.left, 900, st.width, 500, K.css(K.mix(pal.wood, '120,90,66', 0.5)),
      K.css(K.mix(pal.woodDark, '60,44,34', 0.4)));
    // 墙板分缝
    for (let x = Math.ceil(st.left / 250) * 250; x < st.right; x += 250) {
      K.rect(ctx, x, 162, 4, 738, 'rgba(0,0,0,0.08)');
    }
    // 踢脚
    K.rect(ctx, st.left, 884, st.width, 18, K.css(pal.woodDark));
    K.vgrad(ctx, st.left, 902, st.width, 498, K.css(pal.woodDark), K.css(K.mix(pal.woodDark, '0,0,0', 0.4)));
    // 车顶灯带
    K.rect(ctx, st.left, 0, st.width, 22, K.css(pal.woodDark));
    for (let x = 120; x < 1000; x += 190) {
      K.glow(ctx, x, 150, 130, pal.glow, pal.lightOn ? 0.3 : 0);
      K.ellipse(ctx, x, 150, 34, 14, 0, pal.lightOn ? '#FFE9B0' : '#D8CEB8');
    }

    // 车窗
    const wx: number = 150;
    const wy: number = 300;
    const ww: number = 700;
    const wh: number = 530;
    const radius: number = 54;
    const frame: string = K.css(pal.woodDark);
    K.windowFrameOuter(ctx, wx, wy, ww, wh, radius, frame, 22);
    ctx.save();
    K.clipWindow(ctx, wx, wy, ww, wh, radius);
    // 玻璃里的底图：静止的秋日山景；开着动效时由 SceneFx 逐帧重画成流动的风景
    K.sky(ctx, wx, wy, ww, wh, pal, weather);
    K.poly(ctx, [wx, wy + wh * 0.58, wx + 120, wy + wh * 0.36, wx + 300, wy + wh * 0.56, wx + 500, wy + wh * 0.3,
      wx + 700, wy + wh * 0.54, wx + ww, wy + wh * 0.42, wx + ww, wy + wh, wx, wy + wh], K.css(K.mix('112,132,96', pal.skyBottom, 0.45)));
    K.rect(ctx, wx, wy + wh * 0.7, ww, wh * 0.3, K.css(K.mix('196,140,74', pal.skyBottom, 0.3)));
    for (let i = 0; i < 6; i++) {
      const tx: number = wx + 40 + i * 122;
      K.rect(ctx, tx - 5, wy + wh * 0.56, 10, wh * 0.2, '#6B4A34');
      K.circle(ctx, tx, wy + wh * 0.5, 46, i % 2 === 0 ? '#D9823A' : '#C4623A');
    }
    ctx.globalAlpha = 0.08;
    K.poly(ctx, [wx + 200, wy, wx + 330, wy, wx + 120, wy + wh, wx - 10, wy + wh], '#FFFFFF');
    ctx.globalAlpha = 1;
    ctx.restore();
    K.outline(ctx, [wx, wy, wx + ww, wy, wx + ww, wy + wh, wx, wy + wh], K.shade(pal.woodDark, 0.7), 5);

    // 窗两侧的窗帘
    IndoorScenes.curtain(ctx, wx - 44, wy - 30, 110, wh + 60, '#B9604E');
    IndoorScenes.curtain(ctx, wx + ww - 66, wy - 30, 110, wh + 60, '#B9604E');
    // 窗下的小搁板
    K.rrect(ctx, wx + 20, wy + wh + 30, ww - 40, 16, 6, K.css(pal.wood));
    // 阅读灯
    K.ellipse(ctx, 500, wy - 30, 46, 16, 0, pal.lightOn ? '#FFE9B0' : '#D8CEB8');
    K.rrect(ctx, 454, wy - 50, 92, 22, 10, frame);
    if (pal.lightOn) {
      K.glow(ctx, 500, wy - 10, 240, pal.glow, 0.26);
    }

    // 行李架与行李
    K.rect(ctx, st.left, 222, st.width, 8, '#3A3A44');
    for (let x = Math.ceil(st.left / 200) * 200; x < st.right; x += 200) {
      K.rect(ctx, x, 162, 6, 62, '#3A3A44');
    }
    K.rrect(ctx, 250, 136, 150, 88, 10, '#8B6A4E');
    K.rect(ctx, 250, 168, 150, 6, '#5E4634');
    K.rect(ctx, 314, 136, 22, 22, '#5E4634');
    K.rrect(ctx, 560, 150, 190, 74, 36, '#4E6E5E');
    K.rect(ctx, 640, 136, 30, 16, '#355246');
    K.rrect(ctx, 820, 146, 110, 78, 10, '#A8553F');
    K.rect(ctx, 826, 140, 98, 14, '#7E3E2E');

    // 座椅：左右各一，中间是窗下的小桌板
    IndoorScenes.seat(ctx, st.left - 10, 940, 392, 460, pal);
    IndoorScenes.seat(ctx, 618, 940, st.right - 618 + 10, 460, pal);
    K.rrect(ctx, 392, 942, 226, 34, 12, K.css(pal.wood));
    K.rect(ctx, 392, 970, 226, 5, K.css(pal.woodDark));

    // 摆件
    if (orn.tea) {
      K.cup(ctx, 452, 942, 0.9, '#F1E8DA');
    }
    if (orn.candle) {
      K.candle(ctx, 560, 942, 0.86);
    }
    if (orn.frame) {
      K.frame(ctx, 600, 942, 0.6);
    }
    if (orn.radio) {
      K.radio(ctx, 720, 214, 0.8);
    }
    if (orn.plant) {
      K.plant(ctx, 772, wy + wh + 30, 0.62, '#B9624C');
    }
    if (orn.cat) {
      K.cat(ctx, 200, 1010, 0.84, false, !animateCat);
    }
    if (orn.lights) {
      K.stringLights(ctx, wx - 30, wy - 34, wx + ww + 30, wy - 34, 30, 10, pal.glow);
    }
    IndoorScenes.grade(ctx, st, phase, 0.8);
  }

  /** 窗边垂下的布帘：几道竖向褶皱。 */
  private static curtain(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, color: string)
    : void {
    K.rrect(ctx, x, y, w, h, 14, color);
    for (let i = 0; i < 4; i++) {
      K.rect(ctx, x + 12 + i * 24, y + 10, 7, h - 20, 'rgba(0,0,0,0.13)');
    }
    K.rrect(ctx, x - 6, y + h * 0.3, w + 12, 18, 6, K.shade(color, 1.18));
    K.rect(ctx, x - 6, y + h * 0.3 + 16, w + 12, 3, 'rgba(0,0,0,0.18)');
  }

  /** 列车座椅的侧后方：绒面靠背 + 头枕 + 木扶手。 */
  private static seat(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, pal: Pal): void {
    const velvet: string = K.css(K.mix('62,116,96', pal.wallBottom, 0.22));
    const velvetDark: string = K.css(K.mix('40,84,68', pal.wallBottom, 0.2));
    K.rrect(ctx, x, y, w, h, 44, velvet);
    K.rrect(ctx, x + 20, y + 16, w - 40, 96, 36, velvetDark);
    K.rect(ctx, x + 10, y + 146, w - 20, 6, 'rgba(0,0,0,0.16)');
    for (let i = 1; i < 4; i++) {
      K.rect(ctx, x + 10 + (w - 20) * i / 4, y + 170, 3, h - 190, 'rgba(0,0,0,0.1)');
    }
    K.rrect(ctx, x + w * 0.5 - 60, y + h - 70, 120, 26, 12, K.css(pal.woodDark));
  }
}
