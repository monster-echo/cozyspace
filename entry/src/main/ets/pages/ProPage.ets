import { common } from '@kit.AbilityKit';
import { IapProductDisplay, IapService, ProBenefit, ProLicense, ProStoreView } from 'core-iap';
import { AppTopBar, PageShell, ToastQueue } from 'core-shell';
import { PRO_PRODUCT, AppStore } from '../services/AppStore';
import { SceneStage } from '../components/SceneStage';

/**
 * P8 Pro 购买页：插画 → 标题 → 权益 → 主按钮 → 恢复购买。
 * 只换顶部插画与文案；支付走 core-iap，成功后把「是否解锁 + 商品 ID」落到本机。
 */
@ComponentV2
export struct ProPage {
  @Param store: AppStore = AppStore.getInstance();
  /** 从导航栈带入的参数，由首页在 onReady 时同步过来。 */
  @Param restoreOnOpen: boolean = false;
  @Local product: IapProductDisplay = {
    productId: PRO_PRODUCT.productId,
    title: PRO_PRODUCT.title,
    priceText: PRO_PRODUCT.priceText,
    originalPriceText: '',
    description: PRO_PRODUCT.description
  };
  @Local priceKnown: boolean = false;
  @Local busy: boolean = false;
  @Local statusMsg: string = '';
  @Local iapSupported: boolean = IapService.isSupported();
  private restoreStarted: boolean = false;

  aboutToAppear(): void {
    if (!this.iapSupported) {
      return;
    }
    const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    IapService.queryProducts(ctx, [PRO_PRODUCT]).then((catalog) => {
      if (catalog.items.length > 0) {
        this.product = catalog.items[0];
      }
      this.priceKnown = catalog.fromStore;
      this.store.proPriceText = catalog.fromStore && catalog.items.length > 0 ? catalog.items[0].priceText : '';
    }).catch((): void => {
    });
    this.maybeRestore();
  }

  /** 首页 onReady 可能晚于 aboutToAppear，所以两处都尝试，只执行一次。 */
  @Monitor('restoreOnOpen')
  onRestoreParam(): void {
    this.maybeRestore();
  }

  private maybeRestore(): void {
    if (!this.restoreOnOpen || this.restoreStarted) {
      return;
    }
    this.restoreStarted = true;
    this.restore().catch((): void => {
    });
  }

  private async buy(): Promise<void> {
    if (this.busy || this.store.isPro) {
      return;
    }
    this.busy = true;
    const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const res = await IapService.purchase(ctx, this.product);
    this.busy = false;
    this.statusMsg = res.message;
    if (res.success) {
      ProLicense.grant(this.store.prefs, res.productId || PRO_PRODUCT.productId);
      this.store.refreshPro();
      ToastQueue.show('Pro 已解锁，全部场景与声音都打开了');
    }
  }

  private async restore(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const res = await IapService.restorePurchases(ctx, [PRO_PRODUCT]);
    this.busy = false;
    this.statusMsg = res.message;
    if (res.success) {
      ProLicense.grant(this.store.prefs, res.productId || PRO_PRODUCT.productId);
      this.store.refreshPro();
      ToastQueue.show('已恢复 Pro 权益');
    }
  }

  private benefits(): ProBenefit[] {
    const list: ProBenefit[] = [
      {
        icon: $r('app.media.ic_shell_photo'),
        title: '全部治愈动态场景',
        desc: '海边小屋、秋日列车、樱花阳台、雪夜木屋，未来新增场景免费获得'
      },
      {
        icon: $r('app.media.ic_shell_sparkle'),
        title: '昼夜与晴雨氛围',
        desc: '每个场景都能切换白昼 / 黄昏 / 夜晚与晴 / 雨 / 雪'
      },
      {
        icon: $r('app.media.ic_shell_volume_on'),
        title: '全套 Lofi 电台与环境音',
        desc: '15 个 Lofi 电台、23 种环境音，最多同时叠 4 轨'
      },
      {
        icon: $r('app.media.ic_shell_star'),
        title: '高阶陪伴摆件',
        desc: '香薰蜡烛、旅行相框、复古收音机与暖色串灯，用专注攒的星光兑换'
      },
      {
        icon: $r('app.media.ic_shell_music'),
        title: '不限量保存混音预设',
        desc: '为看书、写作、睡前各留一组，一键切换'
      }
    ];
    return list;
  }



  @Builder
  hero() {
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
      Column()
        .width('100%')
        .height(110)
        .linearGradient({ angle: 180, colors: [['#00000000', 0], ['#D912141C', 1]] })
      Column({ space: 4 }) {
        Text(this.store.isPro ? 'Pro 已解锁' : '治愈空间 Pro')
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
    .height(200)
    .borderRadius(22)
    .clip(true)
  }

  build() {
    Column() {
      AppTopBar({
        title: '解锁 Pro',
        onBack: (): void => {
          this.store.pathStack.pop();
        }
      })
      PageShell({ maxWidth: 640 }) {
        Scroll() {
          ProStoreView({
            title: this.store.isPro ? 'Pro 已解锁' : '解锁治愈空间 Pro',
            subtitle: '一次买断 · 永久使用',
            benefits: this.benefits(),
            product: this.product,
            priceKnown: this.priceKnown,
            isPro: this.store.isPro,
            busy: this.busy,
            iapSupported: this.iapSupported,
            statusMsg: this.statusMsg,
            onBuy: (): void => {
              this.buy().catch((): void => {
                this.busy = false;
              });
            },
            onRestore: (): void => {
              this.restore().catch((): void => {
                this.busy = false;
              });
            }
          }) {
            this.hero()
          }
        }
        .width('100%')
        .height('100%')
        .align(Alignment.TopStart)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_primary'))
  }
}
