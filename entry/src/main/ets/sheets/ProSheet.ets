import { AppStore, SheetKind } from '../services/AppStore';
import { SceneStage } from '../components/SceneStage';
import { IconGlyph } from '../components/CozyControls';

/** 一条 Pro 权益：图标 + 一句话。 */
@ComponentV2
export struct BenefitRow {
  @Param icon: Resource = $r('sys.symbol.picture');
  @Param title: string = '';
  @Param desc: string = '';

  build() {
    Row({ space: 12 }) {
      Column() {
        IconGlyph({ name: this.icon, glyphSize: 24, color: $r('app.color.accent_strong') })
      }
      .width(44)
      .height(44)
      .borderRadius(14)
      .backgroundColor($r('app.color.accent_soft'))
      .justifyContent(FlexAlign.Center)

      Column({ space: 3 }) {
        Text(this.title)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ink_primary'))
          .maxLines(1)
        Text(this.desc)
          .fontSize(12)
          .lineHeight(17)
          .fontColor($r('app.color.ink_secondary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }
}

/**
 * 半屏 Pro 预览：用户点到 Pro 功能时从底部弹出，只做预览与引导，真正的支付在 ProPage。
 * 绝不在启动或首页主动弹。
 */
@ComponentV2
export struct ProSheet {
  @Param store: AppStore = AppStore.getInstance();

  build() {
    Column({ space: 14 }) {
      Stack({ alignContent: Alignment.BottomStart }) {
        SceneStage({
          sceneId: 'sakura',
          phase: 'dusk',
          weather: 'clear',
          ornIds: ['tea', 'cat', 'lights'],
          motion: false,
          active: false,
          fit: 'cover'
        })
          .width('100%')
          .height('100%')
        Column() {
          Column()
            .width('100%')
            .height(90)
            .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#CC12141C', 1]] })
          Column({ space: 4 }) {
            Text('治愈空间 Pro')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor('#F8F6FC')
            Text('一次买断 · 永久陪伴 · 无订阅')
              .fontSize(13)
              .fontColor('#E6E1F2')
          }
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 16, right: 16, bottom: 14 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .height(200)
      .borderRadius(20)
      .clip(true)

      Column() {
        BenefitRow({
          icon: $r('sys.symbol.picture'),
          title: '全部治愈动态场景与昼夜 / 晴雨氛围',
          desc: '海边小屋、秋日列车、樱花阳台、雪夜木屋，未来新增场景免费获得'
        })
        BenefitRow({
          icon: $r('sys.symbol.speaker_wave_2'),
          title: '全套 Lofi 电台与 20+ 环境白噪音',
          desc: '4 轨混音、不限量保存混音预设'
        })
        BenefitRow({
          icon: $r('sys.symbol.heart'),
          title: '全部陪伴摆件',
          desc: '香薰蜡烛、旅行相框、复古收音机与暖色串灯'
        })
      }
      .width('100%')
      .borderRadius(20)
      .backgroundColor($r('app.color.bg_card'))

      Button('¥28 立即解锁')
        .width('100%')
        .height(48)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .borderRadius(16)
        .linearGradient({ angle: 135, colors: [['#B07E1E', 0], ['#9A6A12', 1]] })
        .onClick((): void => {
          this.store.sheet = SheetKind.NONE;
          this.store.openPage('pro');
        })
      Button('恢复购买')
        .width('100%')
        .height(44)
        .fontSize(15)
        .fontColor($r('app.color.ink_primary'))
        .backgroundColor(Color.Transparent)
        .borderRadius(14)
        .border({ width: 1, color: $r('app.color.line') })
        .onClick((): void => {
          const params: ProPageParams = new ProPageParams(true);
          this.store.sheet = SheetKind.NONE;
          this.store.openPage('pro', params);
        })
      Text('同一华为账号下手机 / 平板 / 电脑通用 · 退款按华为应用市场规则')
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('app.color.ink_secondary'))
        .textAlign(TextAlign.Center)
        .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 24 })
  }
}

/** 打开 Pro 页时可带的参数：restore = 直接拉起恢复购买。 */
export class ProPageParams {
  restore: boolean = false;

  constructor(restore: boolean) {
    this.restore = restore;
  }
}
