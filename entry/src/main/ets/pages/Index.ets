import { ConfirmDialog, SheetHeader, ToastHost } from 'core-shell';
import { AppStore, ConfirmActionKind, Page, SheetKind } from '../services/AppStore';
import { TimerStage } from '../services/FocusTimer';
import { Glass, Motion } from '../common/CozyUi';
import { SceneStage } from '../components/SceneStage';
import { Dock, TopBar } from '../components/Dock';
import { CompanionBadge, CompletionCard, TimerCapsule } from '../components/TimerCapsule';
import { FlipClock } from '../components/FlipClock';
import { TimerSheet } from '../sheets/TimerSheet';
import { MixerSheet } from '../sheets/MixerSheet';
import { SceneSheet } from '../sheets/SceneSheet';
import { ProPageParams, ProSheet } from '../sheets/ProSheet';
import { StatsPage } from './StatsPage';
import { TodoPage } from './TodoPage';
import { LegalDocPage } from './LegalDocPage';
import { LegalParams, SettingsPage } from './SettingsPage';
import { ProPage } from './ProPage';

const HINT_MS: number = 9000;

/**
 * P1 主沉浸场景页，也是应用的根页面。
 *
 * 打开即全屏插画场景，没有底部页签：顶部一条悬浮栏、中上部一枚时钟胶囊、底部一座悬浮坞。
 * 5 秒无操作，控件淡出成纯粹的画像（专注中只留极简时钟）；轻点画面任意位置唤出。
 * 二级页面走 Navigation（NavPathStack），半屏面板共用一个 bindSheet。
 */
@Entry
@ComponentV2
struct Index {
  @Local store: AppStore = AppStore.getInstance();
  @Local navBarVisible: boolean = true;
  @Local hint: string = '';
  @Local legalDoc: string = 'privacy';
  @Local proRestore: boolean = false;
  private hintTimer: number = -1;
  private burnTimer: number = -1;
  private phaseTimer: number = -1;

  aboutToAppear(): void {
    if (this.store.ready) {
      this.onStoreReady();
    }
    this.burnTimer = setInterval((): void => {
      this.store.tickBurnShift();
    }, 15 * 60 * 1000);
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

  /** 场景、光线、全屏时钟或主题变化时，同步系统状态栏图标深浅。 */
  @Monitor('store.phase', 'store.sceneId', 'store.clockOpen', 'store.themeMode')
  onChromeChanged(): void {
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
    this.store.controlsVisible = true;
    this.maybeRainHint();
    this.store.consumePendingAction();
  }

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

  private onNavBar(visible: boolean): void {
    this.navBarVisible = visible;
    this.store.applyBars(visible);
  }

  private focusing(): boolean {
    return this.store.timer.stage !== TimerStage.IDLE;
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
        .constraintSize({ minHeight: 44 })
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        .borderRadius(22)
        .backgroundColor(Glass.BG)
        .border({ width: 1, color: Glass.BORDER })
        .backdropBlur(12)
        .margin({ top: 14 })
        .accessibilityText('开启雨声氛围')
        .onClick((): void => this.onHintTap())
        .transition(TransitionEffect.OPACITY.animation({ duration: Motion.FADE }))
      }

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
    .onClick((): void => this.store.wakeControls())
  }

  @Builder
  sharedConfirmOverlay() {
    ConfirmDialog({
      show: this.store.confirmKind !== ConfirmActionKind.NONE,
      title: this.store.confirmTitleText,
      message: this.store.confirmMessageText,
      confirmLabel: this.store.confirmButtonText,
      danger: this.store.confirmDanger,
      onCancel: (): void => this.store.cancelConfirm(),
      onConfirm: (): void => this.store.executeConfirm()
    })
  }

  @Builder
  sheetContent() {
    Stack({ alignContent: Alignment.Top }) {
      Scroll() {
        Column() {
          SheetHeader({ title: this.sheetTitle() })
            .padding({ left: 16, right: 16 })
          if (this.store.sheet === SheetKind.TIMER) {
            TimerSheet({ store: this.store })
          } else if (this.store.sheet === SheetKind.MIXER) {
            MixerSheet({ store: this.store })
          } else if (this.store.sheet === SheetKind.SCENES) {
            SceneSheet({ store: this.store })
          } else if (this.store.sheet === SheetKind.PRO) {
            ProSheet({ store: this.store, priceText: this.store.proPriceText })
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

      this.sharedConfirmOverlay()
      ToastHost()
    }
    .width('100%')
    .height('100%')
  }

  private sheetTitle(): string {
    const sheet: string = this.store.sheet;
    if (sheet === SheetKind.SCENES) {
      return '场景与氛围';
    }
    if (sheet === SheetKind.MIXER) {
      return '声音混音台';
    }
    if (sheet === SheetKind.PRO) {
      return '治愈空间 Pro';
    }
    return '专注计时';
  }

  private sheetOptions(): SheetOptions {
    const sheet: string = this.store.sheet;
    const options: SheetOptions = {
      preferType: SheetType.BOTTOM,
      dragBar: true,
      showClose: false,
      backgroundColor: $r('app.color.bg_primary'),
      onWillDismiss: (action: DismissSheetAction): void => {
        this.store.cancelConfirm();
        this.store.closeSheet();
        action.dismiss();
      }
    };
    if (this.store.isWide) {
      options.width = 720;
    }
    if (sheet === SheetKind.SCENES) {
      options.detents = [SheetSize.LARGE, SheetSize.MEDIUM];
    } else if (sheet === SheetKind.MIXER) {
      options.detents = [SheetSize.MEDIUM, SheetSize.LARGE];
    } else if (sheet === SheetKind.PRO) {
      options.detents = [SheetSize.MEDIUM, SheetSize.LARGE];
    } else {
      options.detents = [SheetSize.FIT_CONTENT, SheetSize.LARGE];
    }
    return options;
  }

  @Builder
  pageMap(name: string) {
    if (name === Page.STATS) {
      NavDestination() {
        StatsPage({ store: this.store })
      }
      .hideTitleBar(true)
      .backgroundColor($r('app.color.bg_primary'))
    } else if (name === Page.TODO) {
      NavDestination() {
        TodoPage({ store: this.store })
      }
      .hideTitleBar(true)
      .backgroundColor($r('app.color.bg_primary'))
    } else if (name === Page.SETTINGS) {
      NavDestination() {
        SettingsPage({ store: this.store })
      }
      .hideTitleBar(true)
      .backgroundColor($r('app.color.bg_primary'))
      .onBackPressed((): boolean => {
        if (this.store.settingsSection !== '') {
          this.store.settingsSection = '';
          return true;
        }
        return false;
      })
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

        Column()
          .width('100%')
          .height('100%')
          .onClick((): void => this.store.wakeControls())
          .accessibilityLevel('no')

        this.controlsLayer()

        CompletionCard({ store: this.store })
        if (this.store.sheet === SheetKind.NONE) {
          this.sharedConfirmOverlay()
          ToastHost()
        }
        if (this.store.clockOpen) {
          FlipClock({ store: this.store })
            .transition(TransitionEffect.OPACITY.animation({ duration: Motion.FADE }))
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
