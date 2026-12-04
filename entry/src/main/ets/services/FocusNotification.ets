import { common } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'CozyFocusNotice';
const NOTICE_ID = 4201;

/** 专注结束的系统通知；LiveView 负责进行中，通知负责结束后提醒。 */
export class FocusNotification {
  static async request(context: common.UIAbilityContext): Promise<void> {
    try {
      if (!await notificationManager.isNotificationEnabled()) {
        await notificationManager.requestEnableNotification(context);
      }
      await notificationManager.addSlot(notificationManager.SlotType.SERVICE_INFORMATION);
    } catch (e) {
      hilog.warn(0x0001, TAG, 'notification permission unavailable');
    }
  }

  static publish(minutes: number): void {
    try {
      const request: notificationManager.NotificationRequest = {
        id: NOTICE_ID,
        notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: '专注完成',
            text: minutes > 0 ? `完成 ${minutes} 分钟专注，休息一下` : '专注完成，休息一下'
          }
        }
      };
      notificationManager.publish(request).catch((): void => {});
    } catch (e) {
      hilog.warn(0x0001, TAG, 'publish focus notice failed');
    }
  }
}
