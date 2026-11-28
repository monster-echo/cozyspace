import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'CoreWidget';

/**
 * 卡片实例 ID 的跨进程簿记。
 *
 * Preferences 在卡片进程里写入后主进程的内存缓存看不到（flush 还会被主进程覆盖），
 * 所以卡片 ID 单独落到应用沙箱文件：FormExtensionAbility 与主进程都读同一份。
 */
export class FormIdStore {
  private static readonly FILE_NAME: string = 'widget_form_ids.json';

  private static pathOf(context: common.Context): string {
    return `${context.filesDir}/${FormIdStore.FILE_NAME}`;
  }

  static ids(context: common.Context): string[] {
    const path: string = FormIdStore.pathOf(context);
    try {
      if (!fs.accessSync(path)) {
        return [];
      }
      const parsed: string[] = JSON.parse(fs.readTextSync(path)) as string[];
      return Array.isArray(parsed) ? parsed : [];
    } catch (e) {
      hilog.warn(0x0001, TAG, 'read form ids failed %{public}s', JSON.stringify(e));
      return [];
    }
  }

  static add(context: common.Context, formId: string): void {
    if (formId.length === 0) {
      return;
    }
    const ids: string[] = FormIdStore.ids(context);
    if (ids.indexOf(formId) >= 0) {
      return;
    }
    ids.push(formId);
    FormIdStore.write(context, ids);
  }

  static remove(context: common.Context, formId: string): void {
    const ids: string[] = FormIdStore.ids(context).filter((id: string): boolean => id !== formId);
    FormIdStore.write(context, ids);
  }

  private static write(context: common.Context, ids: string[]): void {
    const path: string = FormIdStore.pathOf(context);
    try {
      const file: fs.File = fs.openSync(path,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, JSON.stringify(ids));
      fs.closeSync(file);
    } catch (e) {
      hilog.warn(0x0001, TAG, 'write form ids failed %{public}s', JSON.stringify(e));
    }
  }
}
