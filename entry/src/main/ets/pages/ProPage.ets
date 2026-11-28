import { common } from '@kit.AbilityKit';
import { IapProductDisplay, IapService, ProBenefit, ProLicense, ProStoreView } from 'core-iap';
import { AppTopBar, PageShell, ToastQueue } from 'core-shell';
import { PRO_PRODUCT, AppStore } from '../services/AppStore';
import { SceneStage } from '../components/SceneStage';

/**
 * P8 Pro 购买页：全系列统一模板（插画 → 标题 → 权益 → 对比 → 主按钮 → 恢复购买）。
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

  private comparison(): string[] {
    return [
      '治愈场景：免费 2 套（雨夜书房、街角咖啡馆），Pro 全部 6 套并含未来新增',
      '昼夜与天气：免费使用场景默认氛围，Pro 可自由切换',
      '环境音：免费 6 种、同时 3 轨，Pro 全部 23 种、同时 4 轨',
      'Lofi 电台：免费 3 个，Pro 全部 15 个',
      '混音预设：免费保存 2 个，Pro 不限',
      '陪伴摆件：3 个基础摆件所有人都能用星光兑换，Pro 另解锁 4 个高阶摆件',
      '番茄钟、正计时、待办、统计、备份：免费与 Pro 完全相同，永远没有广告'
    ];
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
        Text(this.store.isPro ? '治愈空间 Pro 已激活' : '治愈空间 Pro')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F8F6FC')
        Text('一次买断 · 永久陪伴 · 无订阅 · 无广告')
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
      AppTopBar({ title: '解锁 Pro', onBack: (): void => {
    this.store.pathStack.pop();
  } })
      PageShell({ maxWidth: 640 }) {
        Scroll() {
          ProStoreView({
            title: this.store.isPro ? '感谢一路陪伴' : '把整个治愈空间带回家',
            subtitle: '一次买断 · 永久使用 · 无订阅',
            benefits: this.benefits(),
            comparison: this.comparison(),
            product: this.product,
            priceKnown: this.priceKnown,
            isPro: this.store.isPro,
            busy: this.busy,
            iapSupported: this.iapSupported,
            statusMsg: this.statusMsg,
            onBuy: (): void => {
              this.buy().catch((): void => {
              });
            },
            onRestore: (): void => {
              this.restore().catch((): void => {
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
    .padding({ top: this.store.topInsetVp })
    .backgroundColor($r('app.color.bg_primary'))
  }
}
