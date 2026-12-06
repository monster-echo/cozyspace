import { common } from '@kit.AbilityKit';
import { IapProductDisplay, IapService, ProBenefit, ProLicense, ProStoreView } from 'core-iap';
import { AppTopBar, PageShell, ToastHost, ToastQueue } from 'core-shell';
import { PRO_PRODUCT, AppStore } from '../services/AppStore';
import { SceneStage } from '../components/SceneStage';

/**
 * P8 Pro 购买页：插画 → 标题 → 权益 → 主按钮 → 恢复购买。
 * 进入页面时静默检查已购订单；查询失败时提供重试，账号已拥有时自动走恢复。
 */
@ComponentV2
export struct ProPage {
  @Param store: AppStore = AppStore.getInstance();
  @Param restoreOnOpen: boolean = false;
  @Local product: IapProductDisplay = {
    productId: PRO_PRODUCT.productId,
    title: PRO_PRODUCT.title,
    priceText: PRO_PRODUCT.priceText,
    originalPriceText: '',
    description: PRO_PRODUCT.description
  };
  @Local priceKnown: boolean = false;
  @Local queryError: string = '';
  @Local busy: boolean = false;
  @Local statusMsg: string = '';
  @Local iapSupported: boolean = IapService.isSupported();
  private silentChecked: boolean = false;

  aboutToAppear(): void {
    if (!this.iapSupported) {
      return;
    }
    this.loadCatalog();
    if (!this.store.isPro && !this.silentChecked) {
      this.silentChecked = true;
      this.restore(!this.restoreOnOpen).catch((): void => {
        this.busy = false;
      });
    }
  }

  @Monitor('restoreOnOpen')
  onRestoreParam(): void {
    if (this.restoreOnOpen && this.iapSupported && !this.store.isPro && !this.busy) {
      this.restore(false).catch((): void => {
        this.busy = false;
      });
    }
  }

  private loadCatalog(): void {
    if (!this.iapSupported) {
      return;
    }
    const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.queryError = '';
    IapService.queryProducts(ctx, [PRO_PRODUCT]).then((catalog) => {
      if (catalog.items.length > 0) {
        this.product = catalog.items[0];
      }
      this.priceKnown = catalog.fromStore;
      this.queryError = catalog.fromStore ? '' : (catalog.error ?? '商品信息暂不可用，请稍后重试');
      this.store.proPriceText = catalog.fromStore && catalog.items.length > 0 ? catalog.items[0].priceText : '';
    }).catch((): void => {
      this.priceKnown = false;
      this.queryError = '商品信息加载失败，请重试';
    });
  }

  private async buy(): Promise<void> {
    if (this.busy || this.store.isPro || !this.iapSupported) {
      return;
    }
    this.busy = true;
    const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const res = await IapService.purchase(ctx, this.product);
    this.busy = false;
    if (res.success) {
      this.statusMsg = res.message;
      ProLicense.grant(this.store.prefs, res.productId || PRO_PRODUCT.productId);
      this.store.refreshPro();
      ToastQueue.show('Pro 已解锁，全部场景与声音都打开了');
      return;
    }
    if (res.alreadyOwned) {
      await this.restore(false);
      return;
    }
    this.statusMsg = res.message;
  }

  private async restore(silent: boolean = false): Promise<void> {
    if (this.busy) {
      return;
    }
    if (!silent) {
      this.busy = true;
    }
    const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const res = await IapService.restorePurchases(ctx, [PRO_PRODUCT]);
    if (!silent) {
      this.busy = false;
    }
    if (res.success) {
      this.statusMsg = res.message;
      ProLicense.grant(this.store.prefs, res.productId || PRO_PRODUCT.productId);
      this.store.refreshPro();
      ToastQueue.show('已恢复 Pro 权益');
    } else if (!silent) {
      this.statusMsg = res.message;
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
        title: '不限量保存空间配方',
        desc: '同时记住混音与当前场景氛围，一键切换'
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
    Stack() {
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
              queryError: this.queryError,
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
                this.restore(false).catch((): void => {
                  this.busy = false;
                });
              },
              onRetry: (): void => {
                this.loadCatalog();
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
      .padding({ top: this.store.topInsetVp, bottom: this.store.bottomInsetVp })
      .backgroundColor($r('app.color.bg_primary'))

      ToastHost()
    }
    .width('100%')
    .height('100%')
  }
}
