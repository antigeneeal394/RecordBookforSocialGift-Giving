/**
 * 亲友档案模型
 */
export class Contact {
  id: string = '';
  name: string = '';
  relationGroup: string = '朋友';
  phone: string = '';
  note: string = '';
  createdAt: number = 0;
  updatedAt: number = 0;

  clone(): Contact {
    const copy: Contact = new Contact();
    copy.id = this.id;
    copy.name = this.name;
    copy.relationGroup = this.relationGroup;
    copy.phone = this.phone;
    copy.note = this.note;
    copy.createdAt = this.createdAt;
    copy.updatedAt = this.updatedAt;
    return copy;
  }
}

/**
 * 亲友往来聚合汇总
 */
export class ContactLedgerSummary {
  contact: Contact = new Contact();
  totalReceived: number = 0;
  totalGiven: number = 0;
  netBalance: number = 0; // totalReceived - totalGiven
  recordCount: number = 0;
  pendingRepayCount: number = 0;
  lastEventDate: string = '';
  lastCategory: string = '';
}
