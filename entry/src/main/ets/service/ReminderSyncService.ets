import { common } from '@kit.AbilityKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { notificationManager } from '@kit.NotificationKit';
import { ReminderStatus } from '../constants/AppConstants';
import { ReminderEvent } from '../model/ReminderEvent';
import { DateParts, DateUtil } from '../utils/DateUtil';
import { FormatUtil } from '../utils/FormatUtil';
import { Logger } from '../utils/Logger';

/**
 * 基于 HarmonyOS BackgroundTasksKit (reminderAgentManager) 的人情日程代理提醒服务
 * 当应用退后台或进程被回收后，依然由系统按时弹窗提醒重要红白事与还礼日程
 */
export class ReminderSyncService {
  static async ensureNotificationEnabled(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const alreadyEnabled: boolean = await notificationManager.isNotificationEnabled();
      if (alreadyEnabled) {
        return true;
      }
      await notificationManager.requestEnableNotification(context);
      return await notificationManager.isNotificationEnabled();
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('ReminderSyncService', `Notification permission check failed: code=${err.code}`);
      return false;
    }
  }

  static async cancelSystemReminder(systemReminderId: number): Promise<void> {
    if (systemReminderId < 0) {
      return;
    }
    try {
      await reminderAgentManager.cancelReminder(systemReminderId);
      Logger.info('ReminderSyncService', `Cancelled system reminder id=${systemReminderId}`);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('ReminderSyncService', `cancelReminder(${systemReminderId}) ignored: code=${err.code}`);
    }
  }

  static async scheduleSystemReminder(
    event: ReminderEvent,
    context?: common.UIAbilityContext,
    privacyMasked: boolean = false
  ): Promise<number> {
    if (event.systemReminderId >= 0) {
      await ReminderSyncService.cancelSystemReminder(event.systemReminderId);
    }
    if (event.status !== ReminderStatus.UPCOMING) {
      return -1;
    }

    const triggerDateStr: string = DateUtil.addDays(event.eventDate, -Math.max(0, event.advanceDays));
    const daysUntilTrigger: number = DateUtil.daysFromToday(triggerDateStr);
    const effectiveDateStr: string = daysUntilTrigger < 0 ? event.eventDate : triggerDateStr;
    if (DateUtil.daysFromToday(effectiveDateStr) < 0) {
      return -1;
    }

    if (context !== undefined) {
      const granted: boolean = await ReminderSyncService.ensureNotificationEnabled(context);
      if (!granted) {
        Logger.warn('ReminderSyncService', 'Notification disabled; skipped publishing system reminder');
        return -1;
      }
    }

    const parts: DateParts = DateUtil.parseDateParts(effectiveDateStr);
    let targetHour: number = 9;
    let targetMinute: number = 0;
    if (effectiveDateStr === DateUtil.todayStr()) {
      const now: Date = new Date();
      if (now.getHours() > 9 || (now.getHours() === 9 && now.getMinutes() >= 0)) {
        const soon: Date = new Date(now.getTime() + 120000);
        if (soon.getDate() === now.getDate()) {
          targetHour = soon.getHours();
          targetMinute = soon.getMinutes();
        } else {
          Logger.info('ReminderSyncService', 'Less than 2 minutes left today; skipped scheduling past system reminder');
          return -1;
        }
      }
    }

    const budgetText: string = event.plannedAmount > 0
      ? `，预计随礼 ${FormatUtil.formatAmount(event.plannedAmount, privacyMasked)}`
      : '';
    const detailContent: string =
      `${DateUtil.toShortDisplayDate(event.eventDate)}（${event.lunarDate}）${event.contactName}${event.category}${budgetText}`;

    const calendarReq: reminderAgentManager.ReminderRequestCalendar = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: {
        year: parts.year,
        month: parts.month,
        day: parts.day,
        hour: targetHour,
        minute: targetMinute,
        second: 0
      },
      title: `礼记提醒 · ${event.title}`,
      content: detailContent,
      expiredContent: `日程已到期：${event.title}`,
      slotType: notificationManager.SlotType.SOCIAL_COMMUNICATION
    };

    try {
      const publishedId: number = await reminderAgentManager.publishReminder(calendarReq);
      Logger.info('ReminderSyncService', `Scheduled system reminder id=${publishedId}, advanceDays=${event.advanceDays}`);
      return publishedId;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('ReminderSyncService', `publishReminder fallback (local calendar still active): code=${err.code}, msg=${err.message}`);
      return -1;
    }
  }
}
