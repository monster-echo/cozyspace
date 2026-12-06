import { common } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'CozyFocusNotice';
const NOTICE_ID = 4201;
const DEEP_FOCUS_NOTICE_ID = 4202;

/** 专注结束与深度沉浸防分心系统本地通知；LiveView 负责进行中胶囊，通知负责提醒。 */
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

  /** 开启深度沉浸模式后切到后台时的温和提醒。 */
  static publishDeepFocusReminder(): void {
    try {
      const request: notificationManager.NotificationRequest = {
        id: DEEP_FOCUS_NOTICE_ID,
        notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: '自习室还在等你',
            text: '自习室还在等你 · 回到治愈空间继续本轮专注'
          }
        }
      };
      notificationManager.publish(request).catch((): void => {});
    } catch (_e) {
      hilog.warn(0x0001, TAG, 'publish deep focus reminder failed');
    }
  }

  static cancelDeepFocusReminder(): void {
    try {
      notificationManager.cancel(DEEP_FOCUS_NOTICE_ID).catch((): void => {});
    } catch (_e) {
      // ignore
    }
  }
}
