import { common } from '@kit.AbilityKit';
import { PrivacyConsentDialog, PrivacyConsentText, ToastHost } from 'core-shell';
import { AppStore, Page, SheetKind } from '../services/AppStore';
import { TimerStage } from '../services/FocusTimer';
import { Glass, Motion } from '../common/CozyUi';
import { SceneStage } from '../components/SceneStage';
import { Dock, TopBar } from '../components/Dock';
import { CompanionBadge, CompletionCard, TimerCapsule } from '../components/TimerCapsule';
import { TimerSheet } from '../sheets/TimerSheet';
import { MixerSheet } from '../sheets/MixerSheet';
import { SceneSheet } from '../sheets/SceneSheet';
import { TodoSheet } from '../sheets/TodoSheet';
import { ProPageParams, ProSheet } from '../sheets/ProSheet';
import { StatsPage } from './StatsPage';
import { LegalDocPage } from './LegalDocPage';
import { LegalParams, SettingsPage } from './SettingsPage';
import { ProPage } from './ProPage';

const HINT_MS: number = 9000;

/**
 * P1 主沉浸场景页，也是应用的根页面。
 *
 * 打开即全屏插画场景，没有底部页签：顶部一条悬浮栏、中上部一枚时钟胶囊、底部一座悬浮坞。
 * 5 秒无操作，控件淡出成纯粹的画像（专注中只留极简时钟）；轻点画面任意位置唤出。
 * 二级页面走 Navigation（NavPathStack），五个半屏面板共用一个 bindSheet。
 */
@Entry
@ComponentV2
struct Index {
  @Local store: AppStore = AppStore.getInstance();
  @Local showPrivacy: boolean = false;
  /** 首页是否可见（没被二级页盖住）；不可见时停掉场景动效 */
  @Local navBarVisible: boolean = true;
  /** 首次进入的轻提示文案；空串表示不显示 */
  @Local hint: string = '';
  @Local legalDoc: string = 'privacy';
  @Local proRestore: boolean = false;
  private hintTimer: number = -1;
  private burnTimer: number = -1;
  private phaseTimer: number = -1;

  aboutToAppear(): void {
    // 数据由 EntryAbility 在 loadContent 之前开始加载，这里只等它就绪
    if (this.store.ready) {
      this.onStoreReady();
    }
    // 防 OLED 烧屏：常亮当时钟用时，每 15 分钟把数字挪 1.5vp
    this.burnTimer = setInterval((): void => {
      this.store.tickBurnShift();
    }, 15 * 60 * 1000);
    // 跟随时间：跨过晨光 / 黄昏 / 深夜的边界时换一次光线
    this.phaseTimer = setInterval((): void => {
      if (this.store.refreshAutoPhase()) {
        this.store.applyBars(this.navBarVisible);
      }
    }, 60 * 1000);
  }

  @Monitor('store.ready')
  onStoreReadyChanged(): void {
    if (this.store.ready) {
      this.onStoreReady();
    }
  }

  /** 跟随时间换了光线时，系统栏图标深浅跟着换。 */
  @Monitor('store.phase')
  onPhaseChanged(): void {
    this.store.applyBars(this.navBarVisible);
  }

  aboutToDisappear(): void {
    if (this.burnTimer >= 0) {
      clearInterval(this.burnTimer);
      this.burnTimer = -1;
    }
    if (this.phaseTimer >= 0) {
      clearInterval(this.phaseTimer);
      this.phaseTimer = -1;
    }
    this.clearHintTimer();
  }

  private onStoreReady(): void {
    this.store.applyBars(this.navBarVisible);
    if (!this.store.privacyAccepted) {
      this.showPrivacy = true;
      return;
    }
    // 冷启动：控件先留在画面上，直到用户第一次触摸才开始 5 秒倒计时
    this.store.controlsVisible = true;
    this.maybeRainHint();
    this.store.consumePendingAction();
  }

  /** 首次进入预载了一层细雨但没出声：轻提示告诉用户怎么打开。只提示一次。 */
  private maybeRainHint(): void {
    if (this.store.consumeRainHint() && !this.store.engine.isPlaying) {
      this.clearHintTimer();
      this.hint = '轻点这里，开启雨声氛围';
      this.hintTimer = setTimeout((): void => {
        this.hint = '';
        this.hintTimer = -1;
      }, HINT_MS);
    }
  }

  private clearHintTimer(): void {
    if (this.hintTimer >= 0) {
      clearTimeout(this.hintTimer);
      this.hintTimer = -1;
    }
  }

  private onHintTap(): void {
    this.clearHintTimer();
    this.hint = '';
    this.store.wakeControls();
    this.store.togglePlayback();
  }

  /** 二级页盖上来时把系统栏交还给主题；回来时再压回场景上。 */
  private onNavBar(visible: boolean): void {
    this.navBarVisible = visible;
    this.store.applyBars(visible);
  }

  private consentText(): PrivacyConsentText {
    const text: PrivacyConsentText = {
      appName: '治愈空间',
      tagline: '日系治愈场景 · 番茄专注 · 环境音混音，纯单机运行',
      points: [
        '专注记录、待办、混音与摆件只保存在本机，我们不设云端副本，也没有账号体系。',
        '场景画面与环境音都由本机实时生成，不读取相册、位置或任何个人敏感信息。',
        '网络只在购买 Pro 时由华为应用内支付使用，其余功能飞行模式下照常可用。',
        '备份导出与恢复都由系统文件选择器在你确认后完成。'
      ]
    };
    return text;
  }

  /** 专注中（含暂停与休息）：控件隐藏后仍保留极简时钟。 */
  private focusing(): boolean {
    return this.store.timer.stage !== TimerStage.IDLE;
  }

  @Builder
  appLogo() {
    Image($r('app.media.startIcon'))
      .width(48)
      .height(48)
      .borderRadius(14)
  }

  @Builder
  sceneLayer() {
    SceneStage({
      sceneId: this.store.sceneId,
      phase: this.store.phase,
      weather: this.store.weather,
      ornIds: this.store.placed,
      motion: this.store.motionEnabled(),
      active: this.navBarVisible
    })
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  controlsLayer() {
    Column() {
      TopBar({ store: this.store, maxWidth: 860, insetTop: this.store.topInsetVp })
        .opacity(this.store.controlsVisible ? 1 : 0)
        .animation({ duration: Motion.FADE, curve: Curve.EaseOut })
        .hitTestBehavior(this.store.controlsVisible ? HitTestMode.Default : HitTestMode.None)
        .accessibilityLevel(this.store.controlsVisible ? 'auto' : 'no-hide-descendants')

      Blank()
        .layoutWeight(1)

      if (this.focusing()) {
        TimerCapsule({ store: this.store, compact: !this.store.controlsVisible })
          .transition(TransitionEffect.OPACITY.animation({ duration: Motion.FADE }))
      } else {
        TimerCapsule({ store: this.store, compact: false })
          .opacity(this.store.controlsVisible ? 1 : 0)
          .animation({ duration: Motion.FADE, curve: Curve.EaseOut })
          .hitTestBehavior(this.store.controlsVisible ? HitTestMode.Default : HitTestMode.None)
          .accessibilityLevel(this.store.controlsVisible ? 'auto' : 'no-hide-descendants')
      }

      if (this.hint.length > 0) {
        Row({ space: 6 }) {
          Text(this.hint)
            .fontSize(13)
            .fontColor(Glass.INK)
          Image($r('app.media.ic_shell_play'))
            .width(16)
            .height(16)
            .fillColor(Glass.INK)
            .accessibilityLevel('no')
        }
        .padding({ left: 14, right: 14, top: 8, bottom: 8 })
        .borderRadius(18)
        .backgroundColor(Glass.BG)
        .border({ width: 1, color: Glass.BORDER })
        .backdropBlur(12)
        .margin({ top: 14 })
        .accessibilityText('开启雨声氛围')
        .onClick((): void => this.onHintTap())
        .transition(TransitionEffect.OPACITY.animation({ duration: Motion.FADE }))
      }

      // 下方留得比上方多，时钟胶囊落在画面中上部
      Blank()
        .layoutWeight(1.7)

      Row() {
        CompanionBadge({ store: this.store })
        Blank()
      }
      .width('100%')
      .constraintSize({ maxWidth: 560 })
      .padding({ left: 16, right: 16 })
      .margin({ bottom: 10 })
      .opacity(this.store.controlsVisible ? 1 : 0)
      .animation({ duration: Motion.FADE, curve: Curve.EaseOut })
      .hitTestBehavior(this.store.controlsVisible ? HitTestMode.Default : HitTestMode.None)

      Dock({ store: this.store, maxWidth: 560, insetBottom: this.store.bottomInsetVp })
        .opacity(this.store.controlsVisible ? 1 : 0)
        .animation({ duration: Motion.FADE, curve: Curve.EaseOut })
        .hitTestBehavior(this.store.controlsVisible ? HitTestMode.Default : HitTestMode.None)
        .accessibilityLevel(this.store.controlsVisible ? 'auto' : 'no-hide-descendants')
    }
    .width('100%')
    .height('100%')
    // 空白处轻点也唤出控件；子控件自己的点击照常处理
    .onClick((): void => this.store.wakeControls())
  }

  /** 五个半屏面板的内容；外面包一层滚动，再叠一个轻提示（面板里的操作也要能提示）。 */
  @Builder
  sheetContent() {
    Stack({ alignContent: Alignment.Top }) {
      Scroll() {
        Column() {
          if (this.store.sheet === SheetKind.TIMER) {
            TimerSheet({ store: this.store })
          } else if (this.store.sheet === SheetKind.MIXER) {
            MixerSheet({ store: this.store })
          } else if (this.store.sheet === SheetKind.SCENES) {
            SceneSheet({ store: this.store })
          } else if (this.store.sheet === SheetKind.TODO) {
            TodoSheet({ store: this.store })
          } else if (this.store.sheet === SheetKind.PRO) {
            ProSheet({ store: this.store })
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 720 })
        .padding({ bottom: 28 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      ToastHost()
    }
    .width('100%')
    .height('100%')
  }

  /** 面板参数随内容变化：场景面板默认铺到大半屏，其余先贴合内容、可上拉。 */
  private sheetOptions(): SheetOptions {
    const sheet: string = this.store.sheet;
    const options: SheetOptions = {
      preferType: SheetType.BOTTOM,
      showClose: true,
      backgroundColor: $r('app.color.bg_primary'),
      onWillDismiss: (action: DismissSheetAction): void => {
        this.store.closeSheet();
        action.dismiss();
      }
    };
    if (this.store.isWide) {
      options.width = 720;
    }
    if (sheet === SheetKind.SCENES) {
      options.detents = [SheetSize.LARGE, SheetSize.MEDIUM];
      options.title = { title: '场景与氛围' };
    } else if (sheet === SheetKind.MIXER) {
      options.detents = [SheetSize.MEDIUM, SheetSize.LARGE];
      options.title = { title: '声音混音台' };
    } else if (sheet === SheetKind.PRO) {
      options.detents = [SheetSize.MEDIUM, SheetSize.LARGE];
      options.title = { title: '治愈空间 Pro' };
    } else if (sheet === SheetKind.TODO) {
      options.detents = [SheetSize.FIT_CONTENT, SheetSize.LARGE];
      options.title = { title: '今日轻待办' };
    } else {
      options.detents = [SheetSize.FIT_CONTENT, SheetSize.LARGE];
      options.title = { title: '专注计时' };
    }
    return options;
  }

  /** 二级页面：统计 / 设置 / Pro / 法务，都不显示系统标题栏（各页自带顶栏）。 */
  @Builder
  pageMap(name: string) {
    if (name === Page.STATS) {
      NavDestination() {
        StatsPage({ store: this.store })
      }
      .hideTitleBar(true)
      .backgroundColor($r('app.color.bg_primary'))
    } else if (name === Page.SETTINGS) {
      NavDestination() {
        SettingsPage({ store: this.store })
      }
      .hideTitleBar(true)
      .backgroundColor($r('app.color.bg_primary'))
    } else if (name === Page.PRO) {
      NavDestination() {
        ProPage({ store: this.store, restoreOnOpen: this.proRestore })
      }
      .hideTitleBar(true)
      .backgroundColor($r('app.color.bg_primary'))
      .onReady((ctx: NavDestinationContext): void => {
        const raw: Object | undefined = ctx.pathInfo.param as Object | undefined;
        this.proRestore = raw ? (raw as ProPageParams).restore : false;
      })
    } else if (name === Page.LEGAL) {
      NavDestination() {
        LegalDocPage({ store: this.store, doc: this.legalDoc })
      }
      .hideTitleBar(true)
      .backgroundColor($r('app.color.bg_primary'))
      .onReady((ctx: NavDestinationContext): void => {
        const raw: Object | undefined = ctx.pathInfo.param as Object | undefined;
        this.legalDoc = raw ? (raw as LegalParams).doc : 'privacy';
      })
    }
  }

  build() {
    Navigation(this.store.pathStack) {
      Stack({ alignContent: Alignment.Top }) {
        this.sceneLayer()

        // 空白处轻点：唤出控件并重置 5 秒倒计时
        Column()
          .width('100%')
          .height('100%')
          .onClick((): void => this.store.wakeControls())
          .accessibilityLevel('no')

        this.controlsLayer()

        CompletionCard({ store: this.store })
        if (this.store.sheet === SheetKind.NONE) {
          ToastHost()
        }
        PrivacyConsentDialog({
          show: this.showPrivacy,
          text: this.consentText(),
          onAccept: (): void => {
            this.showPrivacy = false;
            this.store.acceptPrivacy().then((): void => {
              this.store.consumePendingAction();
            }).catch((): void => {
            });
            this.store.controlsVisible = true;
            this.maybeRainHint();
          },
          onDecline: (): void => {
            this.showPrivacy = false;
            this.store.declinePrivacy();
            (this.getUIContext().getHostContext() as common.UIAbilityContext).terminateSelf();
          },
          onOpenDoc: (docType: string): void => {
            this.store.openPage(Page.LEGAL, new LegalParams(docType));
          }
        }) {
          this.appLogo()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#161B2C')
      .bindSheet(this.store.sheet !== SheetKind.NONE, this.sheetContent(), this.sheetOptions())
    }
    .mode(NavigationMode.Stack)
    .navDestination(this.pageMap)
    .hideTitleBar(true)
    .hideToolBar(true)
    .onNavBarStateChange((isVisible: boolean): void => this.onNavBar(isVisible))
    .backgroundColor('#161B2C')
  }
}
