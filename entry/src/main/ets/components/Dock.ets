import { AppStore, SheetKind } from '../services/AppStore';
import { SceneCatalog } from '../scenes/SceneCatalog';
import { Glass } from '../common/CozyUi';
import { GlassIconButton, IconGlyph } from './CozyControls';

/** 一个悬浮坞入口：图标 + 一行小字。 */
@ComponentV2
export struct DockItem {
  @Param icon: Resource = $r('sys.symbol.timer');
  @Param label: string = '';
  @Event onTap: () => void = () => {};

  build() {
    Column({ space: 4 }) {
      IconGlyph({ name: this.icon, glyphSize: 24, color: '#E6E1F2' })
      Text(this.label)
        .fontSize(12)
        .fontColor('#E6E1F2')
        .maxLines(1)
    }
    .width(58)
    .height(56)
    .borderRadius(16)
    .justifyContent(FlexAlign.Center)
    .accessibilityText(this.label)
    .onClick((): void => this.onTap())
  }
}

/** 顶部悬浮条：左边是「场景名 · 时段」，右边是记录与设置。 */
@ComponentV2
export struct TopBar {
  @Param store: AppStore = AppStore.getInstance();
  @Param maxWidth: number = 760;
  @Param insetTop: number = 0;

  private weatherIcon(): Resource {
    if (this.store.weather === 'snow') {
      return $r('sys.symbol.snowflake');
    }
    if (this.store.weather === 'rain') {
      return $r('sys.symbol.cloud');
    }
    return this.store.phase === 'night' ? $r('sys.symbol.moon') : $r('sys.symbol.sun_max');
  }

  build() {
    Row({ space: 8 }) {
      Button({ type: ButtonType.Capsule }) {
        Row({ space: 8 }) {
          IconGlyph({ name: this.weatherIcon(), glyphSize: 18, color: '#F4F1FA' })
          Text(`${this.store.sceneDef().name} · ${SceneCatalog.phaseName(this.store.phase)}`)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#F4F1FA')
            .maxLines(1)
        }
        .padding({ left: 6, right: 8 })
      }
      .height(44)
      .constraintSize({ maxWidth: '62%' })
      .padding({ left: 12, right: 12 })
      .backgroundColor(Glass.BG)
      .border({ width: 1, color: Glass.BORDER })
      .backdropBlur(12)
      .accessibilityText(`当前场景 ${this.store.sceneDef().name}，点按切换场景与氛围`)
      .onClick((): void => this.store.openSheet(SheetKind.SCENES))

      Blank()

      GlassIconButton({ icon: $r('sys.symbol.square_grid_2x2'), a11y: '专注记录与图鉴', onTap: (): void => {
        this.store.openPage('stats');
      } })
      GlassIconButton({ icon: $r('sys.symbol.gearshape'), a11y: '设置', onTap: (): void => {
        this.store.openPage('settings');
      } })
    }
    .width('100%')
    .constraintSize({ maxWidth: this.maxWidth })
    .padding({ left: 16, right: 16, top: this.insetTop + 8, bottom: 4 })
  }
}

/** 底部悬浮坞：计时 / 混音 / 场景 / 待办 / 图鉴，五个入口。 */
@ComponentV2
export struct Dock {
  @Param store: AppStore = AppStore.getInstance();
  @Param maxWidth: number = 560;
  @Param insetBottom: number = 0;

  build() {
    Row() {
      DockItem({ icon: $r('sys.symbol.timer'), label: '计时', onTap: (): void => this.store.openSheet(SheetKind.TIMER) })
      DockItem({ icon: $r('sys.symbol.speaker_wave_2'), label: '混音', onTap: (): void => {
        this.store.openSheet(SheetKind.MIXER);
      } })
      DockItem({ icon: $r('sys.symbol.picture'), label: '场景', onTap: (): void => this.store.openSheet(SheetKind.SCENES) })
      DockItem({ icon: $r('sys.symbol.checkmark_square'), label: '待办', onTap: (): void => {
        this.store.openSheet(SheetKind.TODO);
      } })
      DockItem({ icon: $r('sys.symbol.star'), label: '图鉴', onTap: (): void => this.store.openPage('stats') })
    }
    .width('100%')
    .constraintSize({ maxWidth: this.maxWidth })
    .height(64)
    .justifyContent(FlexAlign.SpaceAround)
    .padding({ left: 6, right: 6 })
    .borderRadius(24)
    .backgroundColor(Glass.BG)
    .border({ width: 1, color: Glass.BORDER })
    .backdropBlur(16)
    .margin({ bottom: this.insetBottom + 12 })
  }
}
