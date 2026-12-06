import { AppStore, SheetKind } from '../services/AppStore';
import { SceneCatalog } from '../scenes/SceneCatalog';
import { OrnamentDef, Phase, SceneDef, Weather } from '../scenes/SceneTypes';
import { SceneStage } from '../components/SceneStage';
import { ToastQueue, SectionTitle, ChoiceChip } from 'core-shell';
import { SegmentBar, IconGlyph } from '../components/CozyControls';
import { LengthMetrics } from '@kit.ArkUI';

const PHASE_OPTIONS: string[] = ['白昼', '黄昏', '夜晚'];
const PHASES: Phase[] = ['day', 'dusk', 'night'];

/** 场景卡片：一小张静态插画 + 名字 + 免费 / PRO。 */
@ComponentV2
export struct SceneTile {
  @Param scene: SceneDef = SceneCatalog.scenes[0];
  @Param locked: boolean = false;
  @Param selected: boolean = false;
  @Param store: AppStore = AppStore.getInstance();

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      SceneStage({
        sceneId: this.scene.id,
        phase: SceneCatalog.defaultPhase(this.scene.id),
        weather: SceneCatalog.defaultWeather(this.scene.id),
        ornIds: [],
        motion: false,
        active: false,
        fit: 'cover'
      })
        .width('100%')
        .height('100%')
      Column()
        .width('100%')
        .height(76)
        .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#B3000000', 0.6], ['#E6000000', 1]] })
      Row({ space: 6 }) {
        Text(this.scene.name)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F5F2FB')
          .maxLines(1)
        Blank()
        if (this.scene.isPro) {
          Text('PRO')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .padding({ left: 6, right: 6, top: 1, bottom: 1 })
            .borderRadius(6)
            .backgroundColor($r('app.color.pro_gold'))
        } else {
          Text('免费')
            .fontSize(12)
            .fontColor('#E6E1F2')
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12, bottom: 10 })
      if (this.locked) {
        Column() {
          Row({ space: 6 }) {
            IconGlyph({ name: $r('sys.symbol.lock'), glyphSize: 18, color: '#F5F2FB' })
            Text('点按预览 15 秒')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#F5F2FB')
          }
          .padding({ left: 12, right: 12, top: 7, bottom: 7 })
          .borderRadius(16)
          .backgroundColor('#E010131F')
          .border({ width: 1, color: 'rgba(255,255,255,0.16)' })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('rgba(10,12,22,0.28)')
        .accessibilityLevel('no')
      }
    }
    .width('100%')
    .height(132)
    .borderRadius(18)
    .clip(true)
    .border({ width: this.selected ? 3 : 0, color: '#A79CF0' })
    .accessibilityText(`${this.scene.name}${this.scene.isPro ? '，Pro 场景' : '，免费'}`)
    .onClick((): void => {
      this.store.selectScene(this.scene.id);
    })
  }
}

/** 摆件卡片：图标 + 名字 + 当前状态（已摆放 / 摆放 / 兑换所需星光）。 */
@ComponentV2
export struct OrnamentTile {
  @Param ornament: OrnamentDef = SceneCatalog.ornaments[0];
  @Param store: AppStore = AppStore.getInstance();

  private icon(): Resource {
    const id: string = this.ornament.id;
    if (id === 'tea') {
      return $r('sys.symbol.cup');
    }
    if (id === 'plant') {
      return $r('sys.symbol.leaf');
    }
    if (id === 'cat') {
      return $r('sys.symbol.heart');
    }
    if (id === 'candle') {
      return $r('sys.symbol.flame');
    }
    if (id === 'frame') {
      return $r('sys.symbol.picture');
    }
    if (id === 'radio') {
      return $r('sys.symbol.music_note_list');
    }
    return $r('sys.symbol.lightbulb');
  }

  private statusText(): string {
    if (this.store.isPlaced(this.ornament.id)) {
      return '已摆放';
    }
    if (this.store.ornamentOwned(this.ornament.id)) {
      return '点按摆放';
    }
    return `✦ ${this.ornament.cost}`;
  }

  private statusColor(): ResourceColor {
    if (this.store.isPlaced(this.ornament.id) || this.store.ornamentOwned(this.ornament.id)) {
      return $r('app.color.accent_text');
    }
    return this.store.starBalance >= this.ornament.cost ? $r('app.color.accent_text') : $r('app.color.ink_secondary');
  }

  private onTap(): void {
    const id: string = this.ornament.id;
    if (this.store.ornamentOwned(id)) {
      this.store.togglePlaced(id);
      return;
    }
    const message: string | null = this.store.buyOrnament(id);
    ToastQueue.show(message ? message : `已用 ${this.ornament.cost} 星光兑换「${this.ornament.name}」`);
  }

  build() {
    Column({ space: 6 }) {
      Column() {
        IconGlyph({ name: this.icon(), glyphSize: 26, color: $r('app.color.accent_text') })
      }
      .width(48)
      .height(48)
      .borderRadius(24)
      .backgroundColor($r('app.color.accent_soft'))
      .justifyContent(FlexAlign.Center)
      Text(this.ornament.name)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ink_primary'))
        .maxLines(1)
      Row({ space: 4 }) {
        Text(this.statusText())
          .fontSize(12)
          .fontColor(this.statusColor())
          .maxLines(1)
        if (this.ornament.isPro && !this.store.isPro) {
          Text('PRO')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .padding({ left: 5, right: 5, top: 0, bottom: 0 })
            .borderRadius(5)
            .backgroundColor($r('app.color.pro_gold'))
        }
      }
      .height(18)
    }
    .width('100%')
    .height(112)
    .padding({ top: 10, bottom: 8 })
    .borderRadius(16)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.bg_card'))
    .border({
      width: this.store.isPlaced(this.ornament.id) ? 2 : 1,
      color: this.store.isPlaced(this.ornament.id) ? $r('app.color.accent_strong') : $r('app.color.line')
    })
    .accessibilityText(`${this.ornament.name}，${this.statusText()}`)
    .onClick((): void => this.onTap())
  }
}

/** P4 场景与氛围：场景网格、昼夜 / 天气、摆件开关。 */
@ComponentV2
export struct SceneSheet {
  @Param store: AppStore = AppStore.getInstance();

  private phaseIndex(): number {
    for (let i = 0; i < PHASES.length; i++) {
      if (PHASES[i] === this.store.phase) {
        return i;
      }
    }
    return 2;
  }

  private pickPhase(index: number): void {
    if (!this.store.setPhase(PHASES[index])) {
      this.store.openSheet(SheetKind.PRO);
    }
  }

  private pickWeather(weather: Weather): void {
    if (!this.store.setWeather(weather)) {
      this.store.openSheet(SheetKind.PRO);
    }
  }

  build() {
    Column({ space: 10 }) {
      SectionTitle({ text: '选择治愈场景', inset: 16 })
      Grid() {
        ForEach(SceneCatalog.scenes, (scene: SceneDef) => {
          GridItem() {
            SceneTile({
              scene: scene,
              locked: scene.isPro && !this.store.isPro,
              selected: scene.id === this.store.sceneId,
              store: this.store
            })
          }
        }, (scene: SceneDef): string => scene.id)
      }
      .columnsTemplate('1fr 1fr')
      .columnsGap(12)
      .rowsGap(12)
      .height(3 * 132 + 24)
      .width('100%')
      .padding({ left: 16, right: 16 })

      if (this.store.previewingScene.length > 0) {
        Row({ space: 10 }) {
          Text(`正在预览「${this.store.sceneDef().name}」· 15 秒后换回`)
            .fontSize(13)
            .fontColor($r('app.color.ink_secondary'))
            .layoutWeight(1)
          Button('解锁 Pro')
            .height(44)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.pro_gold'))
            .borderRadius(22)
            .onClick((): void => this.store.openSheet(SheetKind.PRO))
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }

      SectionTitle({
        text: this.store.isPro ? '当前场景氛围' : '当前场景氛围 · Pro 可切换昼夜与天气',
        inset: 16
      })
      SegmentBar({ options: PHASE_OPTIONS, index: this.phaseIndex(), onSelect: (i: number): void => this.pickPhase(i) })
        .width('100%')
        .padding({ left: 16, right: 16 })

      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text('跟随时间')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ink_primary'))
          Text('按此刻自动切换晨光 / 黄昏 / 夜晚')
            .fontSize(12)
            .fontColor($r('app.color.ink_secondary'))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.store.isPro) {
          Toggle({ type: ToggleType.Switch, isOn: this.store.autoPhase })
            .selectedColor($r('app.color.accent_strong'))
            .onChange((on: boolean): void => {
              this.store.setAutoPhase(on);
            })
        } else {
          Text('PRO')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .padding({ left: 6, right: 6, top: 1, bottom: 1 })
            .borderRadius(6)
            .backgroundColor($r('app.color.pro_gold'))
        }
      }
      .width('100%')
      .constraintSize({ minHeight: 48 })
      .padding({ left: 16, right: 16, top: 4 })
      .onClick((): void => {
        if (!this.store.isPro) {
          this.store.openSheet(SheetKind.PRO);
        }
      })

      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        ForEach(this.store.sceneDef().weathers, (weather: Weather) => {
          ChoiceChip({
            label: SceneCatalog.weatherName(weather),
            selected: this.store.weather === weather,
            onSelect: (): void => this.pickWeather(weather)
          })
        }, (weather: Weather): string => weather)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      SectionTitle({ text: `陪伴摆件 · 星光余额 ✦ ${this.store.starBalance}`, inset: 16 })
      Text('专注攒星光，免费兑换，永远不用花钱')
        .fontSize(12)
        .fontColor($r('app.color.ink_secondary'))
        .padding({ left: 16, right: 16 })
        .width('100%')
      Grid() {
        ForEach(SceneCatalog.ornaments, (ornament: OrnamentDef) => {
          GridItem() {
            OrnamentTile({ ornament: ornament, store: this.store })
          }
        }, (ornament: OrnamentDef): string => ornament.id)
      }
      .columnsTemplate('1fr 1fr 1fr')
      .columnsGap(10)
      .rowsGap(10)
      .height(3 * 112 + 20)
      .width('100%')
      .padding({ left: 16, right: 16 })
      Blank().height(16)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
