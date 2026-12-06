import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { AppTopBar, LegalBlock, LegalDocView, parseLegalMarkdown } from 'core-shell';
import { AppStore } from '../services/AppStore';

/**
 * 法务页：协议正文随包内置（resources/rawfile/legal/*.md），不依赖网络。
 * 源文件在仓库 docs/legal/ 下，发布前同步过去。
 */
@ComponentV2
export struct LegalDocPage {
  @Param store: AppStore = AppStore.getInstance();
  /** 'privacy' = 隐私政策；其它值一律按用户协议处理 */
  @Param doc: string = 'privacy';
  @Local blocks: LegalBlock[] = [];

  aboutToAppear(): void {
    this.blocks = this.loadBlocks(this.doc);
  }

  @Monitor('doc')
  onDocChanged(): void {
    this.blocks = this.loadBlocks(this.doc);
  }

  private loadBlocks(doc: string): LegalBlock[] {
    const name: string = doc === 'privacy' ? 'legal/privacy-policy.md' : 'legal/terms-of-service.md';
    try {
      const ctx: common.Context | undefined = this.getUIContext().getHostContext();
      if (!ctx) {
        throw new Error('no host context');
      }
      const raw: Uint8Array = ctx.resourceManager.getRawFileContentSync(name);
      const text: string = util.TextDecoder.create('utf-8').decodeToString(raw);
      return parseLegalMarkdown(text);
    } catch (e) {
      const fallback: LegalBlock[] = [{ kind: 'p', text: '协议文本缺失，请更新到最新版本。' }];
      return fallback;
    }
  }

  build() {
    Column() {
      AppTopBar({
        title: this.doc === 'privacy' ? '隐私政策' : '用户协议',
        subtitle: '治愈空间 Cozy Space',
        onBack: (): void => {
    this.store.pathStack.pop();
  }
      })
      Scroll() {
        Column() {
          LegalDocView({ blocks: this.blocks })
          Blank().height(40)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 20, right: 20, top: 12 })
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.store.topInsetVp, bottom: this.store.bottomInsetVp })
    .backgroundColor($r('app.color.bg_primary'))
  }
}
