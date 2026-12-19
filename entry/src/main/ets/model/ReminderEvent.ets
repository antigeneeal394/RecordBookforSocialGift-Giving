import { ReminderStatus } from '../constants/AppConstants';

/**
 * 人情提醒 / 红白事日程待办事项
 */
export class ReminderEvent {
  id: string = '';
  title: string = '';
  contactName: string = '';
  relationGroup: string = '朋友';
  category: string = '婚礼';
  eventDate: string = '';
  lunarDate: string = '';
  plannedAmount: number = 0;
  advanceDays: number = 3;
  systemReminderId: number = -1;
  status: ReminderStatus = ReminderStatus.UPCOMING;
  note: string = '';
  createdAt: number = 0;
  updatedAt: number = 0;

  clone(): ReminderEvent {
    const copy: ReminderEvent = new ReminderEvent();
    copy.id = this.id;
    copy.title = this.title;
    copy.contactName = this.contactName;
    copy.relationGroup = this.relationGroup;
    copy.category = this.category;
    copy.eventDate = this.eventDate;
    copy.lunarDate = this.lunarDate;
    copy.plannedAmount = this.plannedAmount;
    copy.advanceDays = this.advanceDays;
    copy.systemReminderId = this.systemReminderId;
    copy.status = this.status;
    copy.note = this.note;
    copy.createdAt = this.createdAt;
    copy.updatedAt = this.updatedAt;
    return copy;
  }
}
