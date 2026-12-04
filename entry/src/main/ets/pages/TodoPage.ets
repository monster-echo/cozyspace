import { AppTopBar, PageShell } from 'core-shell';
import { AppStore } from '../services/AppStore';
import { TodoSheet } from '../sheets/TodoSheet';

/** 今日轻待办：独立二级页，不再占用沉浸场景首页。 */
@ComponentV2
export struct TodoPage {
  @Param store: AppStore = AppStore.getInstance();

  build() {
    Column() {
      AppTopBar({
        title: '今日轻待办',
        onBack: (): void => {
          this.store.pathStack.pop();
        }
      })
      PageShell({ maxWidth: 720 }) {
        Scroll() {
          TodoSheet({ store: this.store })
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
