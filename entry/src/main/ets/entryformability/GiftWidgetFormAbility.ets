import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { GiftRecordDao } from '../database/GiftRecordDao';
import { RdbHelper } from '../database/RdbHelper';
import { ReminderDao } from '../database/ReminderDao';
import { GiftRecord } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import { WidgetSnapshot } from '../model/StatisticsModel';
import { PrivacyService } from '../service/PrivacyService';
import { AnalyticsEngine } from '../utils/AnalyticsEngine';
import { DateUtil } from '../utils/DateUtil';
import { Logger } from '../utils/Logger';

class WidgetCardPayload {
  yearLabel: string = '';
  receivedText: string = '¥0';
  givenText: string = '¥0';
  netText: string = '¥0';
  pendingCount: number = 0;
  nextEventTitle: string = '近期暂无日程提醒';
  nextEventDate: string = '点击快速记一笔';
  nextEventDaysText: string = '礼记';
  privacyMasked: boolean = false;
  updatedAtText: string = '';
  isWide: boolean = true;
}

/**
 * 鸿蒙桌面服务卡片 FormExtensionAbility（支持 2×2 与 2×4 尺寸）
 */
export default class GiftWidgetFormAbility extends FormExtensionAbility {
  private recordDao: GiftRecordDao = new GiftRecordDao();
  private reminderDao: ReminderDao = new ReminderDao();

  onAddForm(want: Want): formBindingData.FormBindingData {
    let formId: string = '';
    let isWide: boolean = true;

    if (want.parameters !== undefined) {
      const params: Record<string, Object> = want.parameters as Record<string, Object>;
      const rawId: Object | undefined = params[formInfo.FormParam.IDENTITY_KEY];
      if (typeof rawId === 'string') {
        formId = rawId;
      }
      const rawDim: Object | undefined = params[formInfo.FormParam.DIMENSION_KEY];
      if (typeof rawDim === 'number') {
        // Dimension 2 = 2*2, Dimension 3 = 2*4
        isWide = rawDim !== 2;
      }
    }

    const initialPayload: WidgetCardPayload = new WidgetCardPayload();
    initialPayload.yearLabel = `${DateUtil.extractYear(DateUtil.todayStr())}年人情账`;
    initialPayload.isWide = isWide;

    if (formId.length > 0) {
      this.syncFormFromDatabase(formId, isWide);
    }
    return formBindingData.createFormBindingData(initialPayload);
  }

  onCastToNormalForm(formId: string): void {
    Logger.info('GiftWidgetFormAbility', `onCastToNormalForm formId=${formId}`);
    this.syncFormFromDatabase(formId, undefined);
  }

  onUpdateForm(formId: string): void {
    Logger.info('GiftWidgetFormAbility', `onUpdateForm formId=${formId}`);
    this.syncFormFromDatabase(formId, undefined);
  }

  onFormEvent(formId: string, message: string): void {
    Logger.info('GiftWidgetFormAbility', `onFormEvent formId=${formId}, msg=${message}`);
    this.syncFormFromDatabase(formId, undefined);
  }

  onRemoveForm(formId: string): void {
    Logger.info('GiftWidgetFormAbility', `onRemoveForm formId=${formId}`);
    PrivacyService.getInstance().init(this.context).then((): Promise<void> => {
      return PrivacyService.getInstance().removeFormId(formId);
    }).catch((err: Error) => {
      Logger.warn('GiftWidgetFormAbility', `removeFormId failed: ${err.message}`);
    });
  }

  onAcquireFormState(want: Want): formInfo.FormState {
    Logger.info('GiftWidgetFormAbility', `onAcquireFormState bundle=${want.bundleName ?? ''}`);
    return formInfo.FormState.READY;
  }

  private syncFormFromDatabase(formId: string, explicitWide: boolean | undefined): void {
    this.loadAndPush(formId, explicitWide).catch((err: Error) => {
      Logger.warn('GiftWidgetFormAbility', `syncFormFromDatabase error: ${err.message}`);
    });
  }

  private async loadAndPush(formId: string, explicitWide: boolean | undefined): Promise<void> {
    await RdbHelper.getInstance().init(this.context);
    await PrivacyService.getInstance().init(this.context);
    await PrivacyService.getInstance().reloadSettings();
    await PrivacyService.getInstance().addFormId(formId, explicitWide);

    const resolvedWide: boolean = explicitWide !== undefined
      ? explicitWide
      : await PrivacyService.getInstance().getFormDimension(formId);

    const records: GiftRecord[] = await this.recordDao.queryAll();
    const reminders: ReminderEvent[] = await this.reminderDao.queryAll();
    const masked: boolean = PrivacyService.getInstance().getSettings().amountMasked;

    const snap: WidgetSnapshot = AnalyticsEngine.buildWidgetSnapshot(records, reminders, masked);
    const payload: WidgetCardPayload = new WidgetCardPayload();
    payload.yearLabel = snap.yearLabel;
    payload.receivedText = snap.receivedText;
    payload.givenText = snap.givenText;
    payload.netText = snap.netText;
    payload.pendingCount = snap.pendingCount;
    payload.nextEventTitle = snap.nextEventTitle;
    payload.nextEventDate = snap.nextEventDate;
    payload.nextEventDaysText = snap.nextEventDaysText;
    payload.privacyMasked = snap.privacyMasked;
    payload.updatedAtText = snap.updatedAtText;
    payload.isWide = resolvedWide;

    try {
      const formData: formBindingData.FormBindingData = formBindingData.createFormBindingData(payload);
      await formProvider.updateForm(formId, formData);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('GiftWidgetFormAbility', `updateForm failed: code=${err.code}, msg=${err.message}`);
    }
  }
}
