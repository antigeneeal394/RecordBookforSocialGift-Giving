import { BusinessError } from '@kit.BasicServicesKit';
import { formBindingData, formProvider } from '@kit.FormKit';
import { GiftRecord } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import { WidgetSnapshot } from '../model/StatisticsModel';
import { AnalyticsEngine } from '../utils/AnalyticsEngine';
import { Logger } from '../utils/Logger';
import { PrivacyService } from './PrivacyService';

/**
 * 鸿蒙桌面服务卡片数据推送服务（通过 FormKit formProvider.updateForm 实时更新所有已添加卡片）
 */
export class WidgetSyncService {
  static async refreshAllWidgets(
    records: GiftRecord[],
    reminders: ReminderEvent[],
    privacyMasked: boolean
  ): Promise<void> {
    const formIds: string[] = await PrivacyService.getInstance().getFormIds();
    if (formIds.length === 0) {
      return;
    }
    const baseSnapshot: WidgetSnapshot = AnalyticsEngine.buildWidgetSnapshot(records, reminders, privacyMasked);

    for (let i: number = 0; i < formIds.length; i++) {
      const formId: string = formIds[i];
      const isWide: boolean = await PrivacyService.getInstance().getFormDimension(formId);
      const snapshot: WidgetSnapshot = new WidgetSnapshot();
      snapshot.yearLabel = baseSnapshot.yearLabel;
      snapshot.receivedText = baseSnapshot.receivedText;
      snapshot.givenText = baseSnapshot.givenText;
      snapshot.netText = baseSnapshot.netText;
      snapshot.pendingCount = baseSnapshot.pendingCount;
      snapshot.nextEventTitle = baseSnapshot.nextEventTitle;
      snapshot.nextEventDate = baseSnapshot.nextEventDate;
      snapshot.nextEventDaysText = baseSnapshot.nextEventDaysText;
      snapshot.privacyMasked = baseSnapshot.privacyMasked;
      snapshot.updatedAtText = baseSnapshot.updatedAtText;
      snapshot.isWide = isWide;

      try {
        const bindingData: formBindingData.FormBindingData = formBindingData.createFormBindingData(snapshot);
        await formProvider.updateForm(formId, bindingData);
        Logger.info('WidgetSyncService', `Updated desktop widget formId=${formId}, isWide=${isWide}`);
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.warn('WidgetSyncService', `updateForm(${formId}) failed: code=${err.code}, msg=${err.message}`);
        if (err.code === 16501001 || err.code === 16501002) {
          await PrivacyService.getInstance().removeFormId(formId);
        }
      }
    }
  }
}
