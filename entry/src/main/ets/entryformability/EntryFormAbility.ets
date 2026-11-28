import { Want } from '@kit.AbilityKit';
import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PrefsStore } from 'core-storage';
import { CozyCard, CardSnapshot } from '../services/CozyCard';

const TAG: string = 'CozyForm';

/**
 * 桌面「今日专注」卡片的数据提供方。
 * 只读 Preferences 里的快照，不碰音频、数据库与网络：卡片跑在独立进程，
 * onAddForm 卡住会直接让桌面留白。
 */
export default class EntryFormAbility extends FormExtensionAbility {
  private prefs(): PrefsStore {
    const prefs: PrefsStore = new PrefsStore(CozyCard.PREFS_NAME);
    prefs.openSync(this.context);
    return prefs;
  }

  private formIdOf(want: Want): string {
    const raw: Object | undefined = want.parameters
      ? want.parameters[formInfo.FormParam.IDENTITY_KEY] : undefined;
    return typeof raw === 'string' ? raw : '';
  }

  private binding(prefs: PrefsStore): formBindingData.FormBindingData {
    const snapshot: CardSnapshot = CozyCard.read(prefs);
    return formBindingData.createFormBindingData(CozyCard.toPayload(snapshot));
  }

  onAddForm(want: Want): formBindingData.FormBindingData {
    const prefs: PrefsStore = this.prefs();
    const formId: string = this.formIdOf(want);
    CozyCard.trackForm(this.context, formId);
    hilog.info(0x0001, TAG, 'onAddForm id=%{public}s', formId);
    return this.binding(prefs);
  }

  onUpdateForm(formId: string): void {
    try {
      const prefs: PrefsStore = this.prefs();
      formProvider.updateForm(formId, this.binding(prefs)).catch((e: Error): void => {
        hilog.warn(0x0001, TAG, 'updateForm failed: %{public}s', e.message);
      });
    } catch (e) {
      hilog.warn(0x0001, TAG, 'updateForm threw: %{public}s', (e as BusinessError).message ?? '');
    }
  }

  onRemoveForm(formId: string): void {
    CozyCard.forgetForm(this.context, formId);
  }
}
