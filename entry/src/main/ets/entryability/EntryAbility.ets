import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ThemeChrome, ThemeManager } from 'core-shell';
import { AppStore } from '../services/AppStore';

const DOMAIN: number = 0x0001;

/**
 * 应用入口。负责：首帧前定主题、全屏沉浸布局、初始化数据、接好音频 Worker 与前后台。
 */
export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'CozyAbility', 'onCreate');
    const appContext = this.context.getApplicationContext();
    ThemeManager.init(appContext, new ThemeChrome('#F6F1EA', '#3A3340', '#0D1117', '#E8E4F0'));
    // 越早定色，窗口创建时资源限定词越可能已经切好，避免先浅后深闪一下
    const store: AppStore = AppStore.getInstance();
    store.applyBootTheme(this.context);
    store.engine.setHost(this.context, 'entry/ets/workers/AudioMixerWorker.ets');
    store.setPendingAction(this.menuOf(want));
  }

  /** 桌面卡片带过来的动作：focusNow = 回来就开始一轮专注。 */
  private menuOf(want: Want): string {
    const params: Record<string, Object> | undefined = want.parameters as Record<string, Object> | undefined;
    const raw: Object | undefined = params ? params['menuCode'] : undefined;
    return typeof raw === 'string' ? raw : '';
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppStore.getInstance().setPendingAction(this.menuOf(want));
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.getMainWindow((err, win) => {
      // 回调的 err 在成功时也是一个 code=0 的对象，不能写成 if (!err && win)
      const errCode: number = err ? err.code : 0;
      if (errCode === 0 && win) {
        ThemeManager.attachWindow(win);
        // 窗口创建会把 colorMode 打回系统色，这里按用户偏好重新定一次
        ThemeManager.applyMode(AppStore.getInstance().themeMode);
        AppStore.getInstance().attachWindow(win);
        // 全屏沉浸：场景画到状态栏与导航条下面，控件自己避让安全区
        win.setWindowLayoutFullScreen(true).catch((e: Error): void => {
          hilog.warn(DOMAIN, 'CozyAbility', 'layoutFullScreen failed %{public}s', e.message);
        });
        AppStore.getInstance().applyBars(true);
      }
    });

    AppStore.getInstance().init(this.context).catch((e: Error): void => {
      hilog.error(DOMAIN, 'CozyAbility', 'store init failed: %{public}s', e.message);
    });
    // init 的同步前缀已经用 UIAbilityContext 重新打开了偏好；此时再接实况窗，能读到上次留下的 ID
    AppStore.getInstance().liveView.attach(this.context, AppStore.getInstance().prefs);

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'CozyAbility', 'Failed to load Index: %{public}s', JSON.stringify(err));
      }
    });
  }

  onForeground(): void {
    AppStore.getInstance().onForeground();
  }

  onBackground(): void {
    AppStore.getInstance().onBackground();
  }

  onDestroy(): void {
    AppStore.getInstance().liveView.stop();
    AppStore.getInstance().engine.dispose().catch((): void => {
    });
  }
}
