import { GiftDirection, RepayStatus } from '../constants/AppConstants';

/**
 * 单笔人情礼金记录（支持收礼与随礼）
 */
export class GiftRecord {
  id: string = '';
  direction: GiftDirection = GiftDirection.GIVE;
  bookId: string = '';
  contactId: string = '';
  contactName: string = '';
  relationGroup: string = '朋友';
  category: string = '婚礼';
  amount: number = 0;
  eventDate: string = '';
  lunarDate: string = '';
  repayStatus: RepayStatus = RepayStatus.NONE;
  note: string = '';
  createdAt: number = 0;
  updatedAt: number = 0;

  clone(): GiftRecord {
    const copy: GiftRecord = new GiftRecord();
    copy.id = this.id;
    copy.direction = this.direction;
    copy.bookId = this.bookId;
    copy.contactId = this.contactId;
    copy.contactName = this.contactName;
    copy.relationGroup = this.relationGroup;
    copy.category = this.category;
    copy.amount = this.amount;
    copy.eventDate = this.eventDate;
    copy.lunarDate = this.lunarDate;
    copy.repayStatus = this.repayStatus;
    copy.note = this.note;
    copy.createdAt = this.createdAt;
    copy.updatedAt = this.updatedAt;
    return copy;
  }
}

export class RecordFilter {
  direction: string = 'ALL'; // 'ALL' | 'RECEIVE' | 'GIVE'
  category: string = 'ALL';
  bookId: string = '';
  contactId: string = '';
  year: number = 0; // 0 means all years
  keyword: string = '';
  onlyPendingRepay: boolean = false;
  sortMode: string = 'date_desc'; // 'date_desc' | 'date_asc' | 'amount_desc' | 'amount_asc'
}
