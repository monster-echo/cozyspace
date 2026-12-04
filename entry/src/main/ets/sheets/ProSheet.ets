import { AppStore, SheetKind } from '../services/AppStore';
import { SceneStage } from '../components/SceneStage';

/**
 * 半屏 Pro 预览：用户点到 Pro 功能时从底部弹出，只做预览与引导，真正的支付在 ProPage。
 * 绝不在启动或首页主动弹。
 */
@ComponentV2
export struct ProSheet {
  @Param store: AppStore = AppStore.getInstance();
  /** 调用方从商店同步到的价格；空串表示还没拿到，按钮只写动作不写价格 */
  @Param priceText: string = '';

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
            Text('一次买断 · 永久陪伴')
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

      Text('全部场景 · Lofi 电台 · 环境音 · 高阶摆件')
        .fontSize(13)
        .fontColor($r('app.color.ink_secondary'))
        .width('100%')
        .padding({ left: 16, right: 16 })

      Button('查看 Pro')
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
