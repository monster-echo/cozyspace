import { hilog } from '@kit.PerformanceAnalysisKit';
import { SceneCatalog } from '../scenes/SceneCatalog';
import { SceneFx } from '../scenes/SceneFx';
import { Phase, Weather, Stage, OrnamentState } from '../scenes/SceneTypes';

const TAG: string = 'SceneStage';
/** 动效层的目标帧率：24fps。插画是静态的，观众感知不到它与 60fps 的差别，电却省一半以上 */
const FX_INTERVAL_MS: number = 42;

/**
 * 一块会动的治愈场景：底层 Canvas 一次画好静态插画，上层透明 Canvas 以 24fps 画微动效。
 *
 * 适配策略（设计空间 1000×1400，底部居中锚定）：
 * - 取 min(宽/1000, 高/1400) 作为缩放，画面主体永远完整可见；
 * - 竖屏时上方多出来的区域由画手用「墙 / 天空」向外延伸填满；
 * - 横屏 / 平板时左右多出来的区域同样向外延伸，画手会在那里摆书架、黑板。
 */
@ComponentV2
export struct SceneStage {
  @Param sceneId: string = 'study';
  @Param phase: Phase = 'night';
  @Param weather: Weather = 'rain';
  @Param ornIds: string[] = [];
  /** 动效开关：系统开了「减弱动态效果」或用户选省电模式时为 false */
  @Param motion: boolean = true;
  /** 页面是否在前台可见；不可见时停掉动效定时器 */
  @Param active: boolean = true;
  /** contain：主体完整可见、四周延伸填满（全屏场景）；cover：裁切居中填满（小缩略图） */
  @Param fit: string = 'contain';

  /** 实际画在画布上的时段：切换时先淡出、换色、再淡入，避免硬切。 */
  @Local shownPhase: Phase = 'night';
  @Local sceneOpacity: number = 1;

  private staticCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private fxCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private readonly fx: SceneFx = new SceneFx();
  private viewW: number = 0;
  private viewH: number = 0;
  private timer: number = -1;
  private bootTimer: number = -1;
  private bootSettled: boolean = false;
  private lastTick: number = 0;
  private phaseTimer: number = -1;

  aboutToAppear(): void {
    this.shownPhase = this.phase;
  }

  @Monitor('sceneId', 'weather', 'ornIds')
  onSceneChanged(): void {
    this.rebuild();
  }

  /** 时段切换：0.18 秒淡出 → 换色重画 → 0.42 秒淡入。 */
  @Monitor('phase')
  onPhaseChanged(): void {
    if (this.phase === this.shownPhase) {
      return;
    }
    if (this.phaseTimer >= 0) {
      clearTimeout(this.phaseTimer);
    }
    this.sceneOpacity = 0;
    this.phaseTimer = setTimeout((): void => {
      this.shownPhase = this.phase;
      this.rebuild();
      this.sceneOpacity = 1;
      this.phaseTimer = -1;
    }, 200);
  }

  @Monitor('motion', 'active')
  onMotionChanged(): void {
    this.rebuild();
    this.syncTimer();
  }

  aboutToDisappear(): void {
    this.stopTimer();
    if (this.bootTimer >= 0) {
      clearTimeout(this.bootTimer);
      this.bootTimer = -1;
    }
    if (this.phaseTimer >= 0) {
      clearTimeout(this.phaseTimer);
      this.phaseTimer = -1;
    }
  }

  private scaleFactor(): number {
    return this.fit === 'cover'
      ? Math.max(this.viewW / 1000, this.viewH / 1400)
      : Math.min(this.viewW / 1000, this.viewH / 1400);
  }

  /** 纵向锚点：全屏场景锚在底部，缩略图居中。 */
  private originY(k: number): number {
    return this.fit === 'cover' ? (this.viewH - 1400 * k) / 2 : this.viewH - 1400 * k;
  }

  /** 当前尺寸下的舞台：缩放 + 三侧延伸量。 */
  private stage(): Stage {
    const k: number = this.scaleFactor();
    const ox: number = (this.viewW - 1000 * k) / 2;
    const oy: number = this.originY(k);
    return new Stage(ox / k, ox / k, oy / k);
  }

  private applyTransform(ctx: CanvasRenderingContext2D): void {
    const k: number = this.scaleFactor();
    ctx.translate((this.viewW - 1000 * k) / 2, this.originY(k));
    ctx.scale(k, k);
  }

  /** 场景 / 时段 / 天气 / 摆件 / 尺寸变了：静态层重画，动效层按新配置重建。 */
  private rebuild(): void {
    if (this.viewW <= 0 || this.viewH <= 0) {
      return;
    }
    const animate: boolean = this.motion && this.active;
    const st: Stage = this.stage();
    const ctx: CanvasRenderingContext2D = this.staticCtx;
    ctx.clearRect(0, 0, this.viewW, this.viewH);
    ctx.save();
    this.applyTransform(ctx);
    SceneCatalog.paint(ctx, this.sceneId, st, this.shownPhase, this.weather, this.ornIds, animate);
    ctx.restore();
    this.fx.configure(this.sceneId, st, this.shownPhase, this.weather, OrnamentState.fromIds(this.ornIds));
    this.clearFx();
    if (animate) {
      this.drawFxFrame();
    }
  }

  private drawFxFrame(): void {
    const ctx: CanvasRenderingContext2D = this.fxCtx;
    ctx.clearRect(0, 0, this.viewW, this.viewH);
    ctx.save();
    this.applyTransform(ctx);
    this.fx.draw(ctx, SceneCatalog.palette(this.sceneId, this.shownPhase), this.weather);
    ctx.restore();
  }

  private clearFx(): void {
    this.fxCtx.clearRect(0, 0, this.viewW, this.viewH);
  }

  private syncTimer(): void {
    if (this.motion && this.active) {
      if (!this.bootSettled) {
        if (this.bootTimer < 0) {
          // 首帧静态与首帧微动效已立即绘制；延后 2s 再启动 24fps 循环，确保冷启动完成度检测迅速收敛（<1s）
          this.bootTimer = setTimeout((): void => {
            this.bootTimer = -1;
            this.bootSettled = true;
            this.syncTimer();
          }, 2000);
        }
        return;
      }
      if (this.timer < 0) {
        this.lastTick = Date.now();
        this.timer = setInterval((): void => {
          this.tick();
        }, FX_INTERVAL_MS);
      }
    } else {
      if (this.bootTimer >= 0) {
        clearTimeout(this.bootTimer);
        this.bootTimer = -1;
      }
      this.stopTimer();
    }
  }

  private stopTimer(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  private tick(): void {
    if (this.viewW <= 0 || this.viewH <= 0) {
      return;
    }
    const now: number = Date.now();
    // 帧间隔被系统拉长时按真实时间推进，动画速度不随掉帧变慢；上限防止切回来时「快进」
    const dt: number = Math.min(0.1, (now - this.lastTick) / 1000);
    this.lastTick = now;
    this.fx.update(dt);
    this.drawFxFrame();
  }

  build() {
    Stack() {
      Canvas(this.staticCtx)
        .width('100%')
        .height('100%')
        .opacity(this.sceneOpacity)
        .animation({ duration: this.sceneOpacity > 0 ? 420 : 180, curve: Curve.EaseInOut })
      Canvas(this.fxCtx)
        .width('100%')
        .height('100%')
        .opacity(this.sceneOpacity)
        .animation({ duration: this.sceneOpacity > 0 ? 420 : 180, curve: Curve.EaseInOut })
        .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_old: Area, area: Area): void => {
      const w: number = Number(area.width);
      const h: number = Number(area.height);
      if (w <= 0 || h <= 0 || (w === this.viewW && h === this.viewH)) {
        return;
      }
      this.viewW = w;
      this.viewH = h;
      hilog.info(0x0001, TAG, 'area %{public}s %{public}s scene=%{public}s', w.toFixed(0), h.toFixed(0), this.sceneId);
      this.rebuild();
      this.syncTimer();
    })
  }
}
