import { Stage, Phase, Weather, OrnamentState } from './SceneTypes';
import { K, Pal, rgba, hash } from './SceneKit';
import { IndoorScenes } from './ScenesIndoor';

/**
 * 三个户外场景的静态层：海边小屋、樱花阳台、雪夜木屋。
 */
export class OutdoorScenes {
  // ------------------------------------------------------------------ 海边小屋

  static seaside(ctx: CanvasRenderingContext2D, st: Stage, pal: Pal, phase: Phase, weather: Weather,
    orn: OrnamentState, animateCat: boolean = false): void {
    const horizon: number = 760;
    // 天空
    K.sky(ctx, st.left, st.top, st.width, horizon - st.top, pal, weather);
    if (phase === 'night' && weather === 'clear') {
      K.stars(ctx, st.left, st.top, st.width, horizon - st.top - 60, 46, 7);
      K.moon(ctx, 760, st.top + Math.min(260, (horizon - st.top) * 0.3), 40);
    } else if (phase === 'day') {
      K.sun(ctx, 720, st.top + Math.min(240, (horizon - st.top) * 0.26), 48, pal, weather === 'clear' ? 1 : 0.4);
    } else {
      K.sun(ctx, 640, horizon - 70, 54, pal, weather === 'clear' ? 1 : 0.5);
    }
    // 海
    const seaTop: string = K.mix('56,134,182', pal.skyMid, 0.32);
    const seaBottom: string = K.mix('116,196,204', pal.skyBottom, 0.28);
    K.vgrad(ctx, st.left, horizon, st.width, 340, K.css(seaTop), K.css(seaBottom));
    // 海面上的波光
    for (let i = 0; i < 7; i++) {
      K.rect(ctx, st.left, horizon + 34 + i * 36 + i * i * 1.4, st.width, 2 + i * 0.6, `rgba(255,255,255,${0.1 + i * 0.022})`);
    }
    // 远处的岛
    K.poly(ctx, [60, horizon, 190, horizon - 46, 330, horizon - 14, 400, horizon], rgba(K.mix(seaTop, '20,30,50', 0.4), 0.75));
    K.poly(ctx, [820, horizon, 920, horizon - 60, 1040, horizon - 10, 1100, horizon], rgba(K.mix(seaTop, '20,30,50', 0.4), 0.75));
    // 落日的粼光
    if (phase !== 'day' && weather === 'clear') {
      for (let i = 0; i < 9; i++) {
        const y: number = horizon + 26 + i * 26;
        K.ellipse(ctx, 660 + (hash(i) - 0.5) * 60, y, 60 - i * 3 + hash(i + 9) * 40, 4, 0, rgba(pal.glow, 0.2 - i * 0.012));
      }
    }
    // 沙滩
    const sandTop: string = K.mix('232,210,164', pal.skyBottom, 0.22);
    K.poly(ctx, [st.left, 1000, 220, 1032, 480, 1072, 720, 1090, st.right, 1096, st.right, 1400, st.left, 1400],
      K.css(sandTop));
    K.vgrad(ctx, st.left, 1180, st.width, 220, 'rgba(0,0,0,0)', 'rgba(0,0,0,0.14)');
    // 浪花线
    K.stroke(ctx, [st.left, 1002, 220, 1034, 480, 1074, 720, 1092, st.right, 1098], 'rgba(255,255,255,0.7)', 7);
    K.stroke(ctx, [st.left, 1050, 200, 1080, 470, 1120, 700, 1136, st.right, 1140], 'rgba(255,255,255,0.28)', 5);

    // 小屋
    const wall: string = K.mix('236,222,192', pal.skyBottom, 0.22);
    const roof: string = K.mix('182,92,78', pal.skyBottom, 0.12);
    K.rect(ctx, 540, 748, 360, 296, K.css(wall));
    for (let y = 768; y < 1040; y += 26) {
      K.rect(ctx, 540, y, 360, 2, 'rgba(0,0,0,0.07)');
    }
    // 屋顶（出檐）与檐下阴影
    K.poly(ctx, [498, 768, 720, 636, 942, 768, 900, 768, 720, 662, 540, 768], K.css(roof));
    K.rect(ctx, 540, 752, 360, 18, 'rgba(0,0,0,0.16)');
    // 门与窗
    K.rrect(ctx, 572, 872, 76, 172, 10, K.css(K.mix('110,72,52', '0,0,0', 0.1)));
    K.circle(ctx, 634, 964, 5, '#E8D9A0');
    K.rrect(ctx, 726, 846, 112, 96, 8, K.css(K.mix('110,72,52', '0,0,0', 0.1)));
    const glass: string = pal.lightOn ? rgba(pal.glow, 0.92) : rgba(K.mix('150,200,230', pal.skyBottom, 0.3), 0.9);
    K.rect(ctx, 738, 858, 88, 72, glass);
    K.rect(ctx, 779, 858, 6, 72, K.css(K.mix('110,72,52', '0,0,0', 0.1)));
    K.rect(ctx, 738, 891, 88, 6, K.css(K.mix('110,72,52', '0,0,0', 0.1)));
    if (pal.lightOn) {
      K.glow(ctx, 782, 900, 220, pal.glow, 0.34);
      K.glow(ctx, 610, 1000, 160, pal.glow, 0.2);
    }
    // 门前的小平台与廊灯
    K.rrect(ctx, 520, 1036, 400, 26, 8, K.css(K.mix('170,124,86', pal.skyBottom, 0.2)));
    for (let x = 540; x < 920; x += 40) {
      K.rect(ctx, x, 1036, 3, 26, 'rgba(0,0,0,0.12)');
    }
    K.rect(ctx, 528, 800, 10, 246, K.css(K.mix('110,72,52', '0,0,0', 0.1)));
    K.rect(ctx, 902, 800, 10, 246, K.css(K.mix('110,72,52', '0,0,0', 0.1)));
    K.poly(ctx, [510, 806, 930, 806, 900, 770, 540, 770], K.css(K.mix(roof, '0,0,0', 0.12)));
    K.ellipse(ctx, 700, 826, 16, 20, 0, pal.lightOn ? '#FFE9B0' : '#E4DCC8');
    if (pal.lightOn) {
      K.glow(ctx, 700, 836, 190, pal.glow, 0.3);
    }
    if (orn.lights) {
      K.stringLights(ctx, 530, 804, 910, 804, 36, 9, pal.glow);
    }

    // 左侧的栅栏
    const postColor: string = K.css(K.mix('226,214,186', pal.skyBottom, 0.2));
    for (let x = 70; x < 500; x += 130) {
      K.rrect(ctx, x, 1000, 22, 170, 6, postColor);
      K.poly(ctx, [x, 1004, x + 11, 984, x + 22, 1004], postColor);
    }
    K.rect(ctx, 60, 1040, 450, 14, postColor);
    K.rect(ctx, 60, 1100, 450, 14, K.css(K.mix('226,214,186', pal.skyBottom, 0.3)));
    // 小船
    K.poly(ctx, [150, 1120, 410, 1120, 372, 1210, 190, 1210], K.css(K.mix('82,126,160', pal.skyBottom, 0.15)));
    K.poly(ctx, [168, 1126, 392, 1126, 366, 1150, 196, 1150], K.css(K.mix('226,200,160', pal.skyBottom, 0.2)));
    K.rect(ctx, 190, 1160, 190, 10, K.css(K.mix('150,112,80', '0,0,0', 0.05)));
    K.stroke(ctx, [360, 1120, 420, 1020], K.css(K.mix('120,90,66', '0,0,0', 0.1)), 9);
    // 沙滩伞、浴巾与礁石
    K.rect(ctx, 118, 918, 6, 190, K.css(K.mix('120,90,66', pal.skyBottom, 0.2)));
    K.poly(ctx, [10, 940, 232, 940, 190, 884, 52, 884], K.css(K.mix('226,104,84', pal.skyBottom, 0.12)));
    K.poly(ctx, [52, 884, 190, 884, 122, 846], '#F6ECDA');
    K.poly(ctx, [40, 1200, 180, 1180, 250, 1250, 110, 1272], K.css(K.mix('120,170,200', pal.skyBottom, 0.2)));
    K.ellipse(ctx, 440, 1150, 34, 18, 0, K.css(K.mix('110,116,124', pal.skyBottom, 0.25)));
    K.ellipse(ctx, 476, 1158, 22, 13, 0, K.css(K.mix('134,140,146', pal.skyBottom, 0.25)));
    // 草丛与路灯
    for (let i = 0; i < 7; i++) {
      const gx: number = 30 + i * 150 + hash(i) * 40;
      K.stroke(ctx, [gx, 1250, gx - 12, 1200], K.css(K.mix('96,150,96', pal.skyBottom, 0.35)), 5);
      K.stroke(ctx, [gx, 1250, gx + 6, 1194], K.css(K.mix('120,170,104', pal.skyBottom, 0.35)), 5);
      K.stroke(ctx, [gx, 1250, gx + 16, 1206], K.css(K.mix('86,136,88', pal.skyBottom, 0.35)), 5);
    }
    K.rect(ctx, 496, 900, 8, 136, '#3A3A44');
    K.rrect(ctx, 480, 876, 40, 30, 8, '#3A3A44');
    if (pal.lightOn) {
      K.glow(ctx, 500, 900, 170, pal.glow, 0.3);
    }

    // 摆件
    if (orn.tea) {
      K.cup(ctx, 760, 1036, 0.9, '#F1E8DA');
    }
    if (orn.candle) {
      K.candle(ctx, 870, 1036, 0.9);
    }
    if (orn.plant) {
      K.plant(ctx, 676, 1036, 0.95, '#B9624C');
    }
    if (orn.radio) {
      K.radio(ctx, 250, 1150, 0.7);
    }
    if (orn.frame) {
      K.frame(ctx, 812, 1036, 0.6);
    }
    if (orn.cat) {
      K.cat(ctx, 200, 1040, 0.68, false, !animateCat);
    }
    IndoorScenes.grade(ctx, st, phase, 0.85);
  }

  // ------------------------------------------------------------------ 樱花阳台

  static sakura(ctx: CanvasRenderingContext2D, st: Stage, pal: Pal, phase: Phase, weather: Weather,
    orn: OrnamentState, animateCat: boolean = false): void {
    const horizon: number = 830;
    K.sky(ctx, st.left, st.top, st.width, horizon - st.top, pal, weather);
    if (phase === 'night' && weather === 'clear') {
      K.stars(ctx, st.left, st.top, st.width, horizon - st.top - 60, 46, 19);
      K.moon(ctx, 700, st.top + Math.min(220, (horizon - st.top) * 0.24), 34);
    } else if (phase === 'day') {
      K.sun(ctx, 780, st.top + Math.min(220, (horizon - st.top) * 0.22), 46, pal, weather === 'clear' ? 1 : 0.4);
    }
    // 远山与远处的小镇
    K.poly(ctx, [st.left, horizon, 120, horizon - 150, 340, horizon - 40, 520, horizon - 170, 760, horizon - 60,
      920, horizon - 120, st.right, horizon], rgba(K.mix(pal.skyBottom, '70,90,120', 0.32), 0.7));
    const town: string = K.css(K.mix('112,96,110', pal.skyBottom, 0.28));
    let tx: number = st.left - 20;
    let i: number = 0;
    while (tx < st.right) {
      const bw: number = 70 + hash(i + 33) * 60;
      const bh: number = 60 + hash(i + 77) * 110;
      K.rect(ctx, tx, horizon - bh, bw, bh, town);
      K.poly(ctx, [tx - 6, horizon - bh, tx + bw / 2, horizon - bh - 30, tx + bw + 6, horizon - bh], K.shade(town, 0.85));
      if (pal.lightOn) {
        for (let k = 0; k < 3; k++) {
          if (hash(i * 7 + k) > 0.45) {
            K.rect(ctx, tx + 12 + k * 20, horizon - bh + 24, 10, 12, rgba(pal.glow, 0.7));
          }
        }
      }
      tx += bw + 4;
      i += 1;
    }
    // 栏杆后的一带绿树
    K.rect(ctx, st.left, horizon - 10, st.width, 60, K.css(K.mix('96,150,104', pal.skyBottom, 0.3)));

    // 樱花树：树干从左下探上来，花冠盖住左上
    const trunk: string = K.css(K.mix('92,62,50', pal.skyBottom, 0.1));
    K.poly(ctx, [40, 1400, 170, 1400, 250, 980, 300, 700, 250, 690, 190, 990], trunk);
    K.stroke(ctx, [236, 900, 330, 700, 420, 560], trunk, 34);
    K.stroke(ctx, [214, 1000, 90, 820, 30, 700], trunk, 26);
    // 花冠：几十个大小不一的圆团绕树顶铺开，盖住画面左上；竖屏时再往上是天空，留给界面
    const blossoms: string[] = ['#F6B8C8', '#F29DB4', '#FAD3DE', '#EE8FA9'];
    for (let b = 0; b < 48; b++) {
      const ang: number = hash(b + 1) * Math.PI * 2;
      const dist: number = Math.sqrt(hash(b + 51));
      const cx: number = 290 + Math.cos(ang) * dist * 410;
      const cy: number = 430 + Math.sin(ang) * dist * 240;
      const r: number = 44 + hash(b + 101) * 70;
      K.circle(ctx, cx, cy, r, blossoms[b % blossoms.length]);
    }
    // 朝光一侧的高光小圆，让花冠有体积
    for (let b = 0; b < 20; b++) {
      K.circle(ctx, 230 + hash(b + 7) * 420, 290 + hash(b + 17) * 250, 12 + hash(b + 27) * 20, 'rgba(255,255,255,0.32)');
    }
    // 栏杆上的花槽
    K.rect(ctx, 300, 900, 170, 70, K.css(K.mix('150,104,72', pal.skyBottom, 0.15)));
    K.rect(ctx, 730, 900, 170, 70, K.css(K.mix('150,104,72', pal.skyBottom, 0.15)));
    for (let f = 0; f < 9; f++) {
      K.circle(ctx, 316 + f * 18, 892 - (f % 3) * 8, 10, f % 2 === 0 ? '#F29DB4' : '#FFD166');
      K.circle(ctx, 746 + f * 18, 892 - ((f + 1) % 3) * 8, 10, f % 2 === 0 ? '#FFD166' : '#F29DB4');
    }
    // 栏杆
    const rail: string = K.css(K.mix('240,232,218', pal.skyBottom, 0.2));
    const railDark: string = K.css(K.mix('200,188,170', pal.skyBottom, 0.25));
    K.rect(ctx, st.left, 1090, st.width, 12, railDark);
    for (let x = Math.ceil(st.left / 150) * 150; x < st.right; x += 150) {
      K.rect(ctx, x, 990, 14, 110, rail);
    }
    K.rrect(ctx, st.left, 968, st.width, 26, 10, rail);
    // 阳台地板
    K.vgrad(ctx, st.left, 1100, st.width, 300, K.css(K.mix(pal.wood, '0,0,0', 0.05)), K.css(K.mix(pal.woodDark, '0,0,0', 0.15)));
    for (let y = 1150; y < 1400; y += 52) {
      K.rect(ctx, st.left, y, st.width, 3, 'rgba(0,0,0,0.13)');
    }
    for (let x = Math.ceil(st.left / 230) * 230; x < st.right; x += 230) {
      K.rect(ctx, x, 1100, 3, 300, 'rgba(0,0,0,0.08)');
    }
    // 小圆桌与坐垫
    K.ellipse(ctx, 520, 1210, 150, 30, 0, K.css(K.mix('244,238,226', pal.skyBottom, 0.15)));
    K.rect(ctx, 508, 1210, 24, 160, '#5A5A66');
    K.ellipse(ctx, 520, 1372, 90, 14, 0, '#5A5A66');
    K.rrect(ctx, 700, 1300, 230, 70, 30, K.css(K.mix('182,126,150', pal.skyBottom, 0.2)));
    if (orn.lights) {
      K.stringLights(ctx, st.left, 960, st.right, 960, 46, Math.round(st.width / 120), pal.glow);
    }

    if (orn.tea) {
      K.cup(ctx, 470, 1206, 0.9, '#F1E8DA');
    }
    if (orn.candle) {
      K.candle(ctx, 574, 1206, 0.86);
    }
    if (orn.frame) {
      K.frame(ctx, 622, 1206, 0.52);
    }
    if (orn.radio) {
      K.radio(ctx, 880, 1396, 0.86);
    }
    if (orn.plant) {
      K.plant(ctx, 250, 1396, 1.2, '#B9624C');
    }
    if (orn.cat) {
      K.cat(ctx, 812, 1296, 0.8, false, !animateCat);
    }
    IndoorScenes.grade(ctx, st, phase, 0.8);
  }

  // ------------------------------------------------------------------ 雪夜木屋

  static snow(ctx: CanvasRenderingContext2D, st: Stage, pal: Pal, phase: Phase, weather: Weather,
    orn: OrnamentState, animateCat: boolean = false): void {
    K.sky(ctx, st.left, st.top, st.width, 980 - st.top, pal, weather);
    if (phase === 'night' && weather === 'clear') {
      K.stars(ctx, st.left, st.top, st.width, 700 - st.top, 56, 31);
      K.moon(ctx, 820, st.top + Math.min(220, (760 - st.top) * 0.2), 34);
    } else if (phase === 'day') {
      K.sun(ctx, 800, st.top + Math.min(200, (760 - st.top) * 0.18), 40, pal, weather === 'clear' ? 1 : 0.4);
    }
    // 远山
    const mountFar: string = K.mix('92,112,150', pal.skyBottom, 0.35);
    const mountNear: string = K.mix('70,90,128', pal.skyBottom, 0.3);
    K.poly(ctx, [st.left, 880, 140, 560, 330, 760, 520, 500, 760, 800, 940, 600, st.right, 800, st.right, 980, st.left, 980],
      K.css(mountFar));
    K.poly(ctx, [st.left, 960, 220, 700, 420, 900, 640, 680, 900, 940, 1100, 760, st.right, 960], K.css(mountNear));
    K.poly(ctx, [140, 560, 200, 640, 90, 660], 'rgba(255,255,255,0.75)');
    K.poly(ctx, [520, 500, 600, 640, 450, 620], 'rgba(255,255,255,0.72)');
    K.poly(ctx, [940, 600, 1000, 720, 870, 720], 'rgba(255,255,255,0.7)');
    // 远处的松林
    const pine: string = K.css(K.mix('40,66,62', pal.skyBottom, 0.22));
    for (let x = st.left - 20; x < st.right; x += 58) {
      const h: number = 120 + hash(Math.round(x) + 5) * 90;
      K.poly(ctx, [x, 980, x + 30, 980 - h, x + 60, 980], pine);
    }
    // 雪地
    const snowLit: string = K.mix('244,248,252', pal.floor, phase === 'night' ? 0.42 : 0.16);
    K.vgrad(ctx, st.left, 950, st.width, 450, K.css(K.mix(snowLit, '255,255,255', 0.3)), K.css(snowLit));
    // 雪地上起伏的阴影
    K.ellipse(ctx, 250, 1300, 420, 70, 0, 'rgba(120,140,180,0.12)');
    K.ellipse(ctx, 760, 1200, 300, 50, 0, 'rgba(120,140,180,0.10)');
    // 从门口踩出来的小路
    K.ellipse(ctx, 470, 1180, 120, 160, 0, 'rgba(150,166,196,0.22)');

    // 近处两棵大雪松
    OutdoorScenes.pine(ctx, 90, 1120, 1.25, pal);
    OutdoorScenes.pine(ctx, 940, 1150, 1.1, pal);

    // 木屋
    const log: string = K.mix('124,86,60', pal.skyBottom, 0.12);
    const logDark: string = K.mix('86,58,42', pal.skyBottom, 0.1);
    K.rect(ctx, 232, 760, 460, 256, K.css(log));
    for (let y = 780; y < 1012; y += 24) {
      K.rect(ctx, 232, y, 460, 3, 'rgba(0,0,0,0.16)');
    }
    // 屋顶：木板 + 厚雪
    K.poly(ctx, [186, 786, 462, 606, 738, 786, 700, 786, 462, 632, 224, 786], K.css(logDark));
    K.poly(ctx, [176, 790, 462, 590, 748, 790, 720, 770, 462, 618, 204, 770], '#F4F8FC');
    K.ellipse(ctx, 462, 600, 44, 18, 0, '#FFFFFF');
    // 烟囱
    K.rect(ctx, 548, 640, 52, 96, K.css(K.mix('150,86,74', '0,0,0', 0.1)));
    K.rrect(ctx, 540, 628, 68, 18, 6, '#F4F8FC');
    // 门窗：暖黄的窗是整幅画里唯一的暖色
    const frame: string = K.css(logDark);
    const glass: string = pal.lightOn ? rgba(pal.glow, 0.95) : '#CFE0EC';
    for (let w = 0; w < 2; w++) {
      const wx: number = 286 + w * 250;
      K.rrect(ctx, wx - 10, 852, 100, 100, 8, frame);
      K.rect(ctx, wx, 862, 80, 80, glass);
      K.rect(ctx, wx + 37, 862, 6, 80, frame);
      K.rect(ctx, wx, 898, 80, 6, frame);
      K.rrect(ctx, wx - 22, 950, 124, 14, 6, '#F4F8FC');
      if (pal.lightOn) {
        K.glow(ctx, wx + 40, 900, 200, pal.glow, 0.3);
      }
    }
    K.rrect(ctx, 426, 856, 72, 160, 10, K.css(K.mix('70,96,84', '0,0,0', 0.1)));
    K.circle(ctx, 484, 944, 5, '#E8D9A0');
    K.circle(ctx, 462, 892, 22, K.css(K.mix('70,110,84', '0,0,0', 0.1)));
    K.circle(ctx, 462, 892, 13, K.css(logDark));
    K.circle(ctx, 462, 874, 5, '#D95555');
    K.circle(ctx, 448, 892, 5, '#D95555');
    K.circle(ctx, 476, 892, 5, '#D95555');
    K.rect(ctx, 414, 1012, 96, 14, '#F4F8FC');
    if (orn.lights) {
      K.stringLights(ctx, 210, 784, 714, 784, 26, 11, pal.glow);
    }

    // 雪人
    K.circle(ctx, 826, 990, 74, '#F6FAFE');
    K.circle(ctx, 826, 890, 50, '#FBFDFF');
    K.circle(ctx, 826, 920, 60, '#F6FAFE');
    K.circle(ctx, 810, 880, 5, '#2A2430');
    K.circle(ctx, 842, 880, 5, '#2A2430');
    K.poly(ctx, [826, 890, 860, 896, 826, 900], '#E8893A');
    K.stroke(ctx, [788, 886, 812, 892, 840, 890, 866, 884], '#2A2430', 3);
    K.rect(ctx, 782, 922, 90, 16, '#C7544C');
    K.rect(ctx, 846, 934, 16, 44, '#C7544C');
    K.stroke(ctx, [756, 920, 700, 870], '#5A4632', 6);
    K.stroke(ctx, [898, 916, 950, 866], '#5A4632', 6);
    K.rrect(ctx, 786, 826, 82, 22, 6, '#3A3A44');
    K.rect(ctx, 798, 790, 56, 40, '#3A3A44');
    // 门口的长椅与路灯
    K.rrect(ctx, 120, 1058, 150, 16, 6, K.css(logDark));
    K.rect(ctx, 134, 1074, 12, 50, frame);
    K.rect(ctx, 244, 1074, 12, 50, frame);
    K.rect(ctx, 150, 1054, 90, 6, '#F4F8FC');
    K.rect(ctx, 704, 900, 8, 112, '#3A3A44');
    K.rrect(ctx, 688, 874, 40, 30, 8, '#3A3A44');
    if (pal.lightOn) {
      K.glow(ctx, 708, 898, 170, pal.glow, 0.3);
    }

    if (orn.tea) {
      K.cup(ctx, 590, 950, 0.78, '#F1E8DA');
    }
    if (orn.candle) {
      K.candle(ctx, 334, 950, 0.8);
    }
    if (orn.frame) {
      K.frame(ctx, 640, 950, 0.5);
    }
    if (orn.plant) {
      K.plant(ctx, 676, 1012, 0.92, '#8A5A44');
    }
    if (orn.radio) {
      K.radio(ctx, 196, 1058, 0.7);
    }
    if (orn.cat) {
      K.cat(ctx, 546, 1014, 0.72, true, !animateCat);
    }
    IndoorScenes.grade(ctx, st, phase, 0.7);
  }

  /** 一棵挂着雪的松树。原点在树干底部。 */
  private static pine(ctx: CanvasRenderingContext2D, x: number, y: number, scale: number, pal: Pal): void {
    ctx.save();
    ctx.translate(x, y);
    ctx.scale(scale, scale);
    K.rect(ctx, -14, -90, 28, 90, K.css(K.mix('86,58,42', pal.skyBottom, 0.1)));
    const green: string = K.css(K.mix('44,78,70', pal.skyBottom, 0.18));
    const tiers: number[] = [0, 1, 2, 3];
    for (let i = 0; i < tiers.length; i++) {
      const by: number = -70 - i * 84;
      const half: number = 150 - i * 32;
      K.poly(ctx, [-half, by, half, by, 0, by - 190], green);
      // 积雪只盖每层的上半截
      K.poly(ctx, [-half * 0.46, by - 104, half * 0.46, by - 104, 0, by - 192], '#F4F8FC');
    }
    ctx.restore();
  }
}
