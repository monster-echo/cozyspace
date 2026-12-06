import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupExtensionAbility, BundleVersion } from '@kit.CoreFileKit';

/** 系统「云备份 / 换机克隆」入口：专注记录数据库与偏好均位于应用沙箱内，随沙箱整体备份恢复。 */
export default class EntryBackupAbility extends BackupExtensionAbility {
  async onBackup(): Promise<void> {
    hilog.info(0x0001, 'CozyBackup', 'onBackup');
  }

  async onRestore(bundleVersion: BundleVersion): Promise<void> {
    hilog.info(0x0001, 'CozyBackup', 'onRestore %{public}s', JSON.stringify(bundleVersion));
  }
}
