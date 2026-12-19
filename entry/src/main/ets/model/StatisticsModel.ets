export class OverviewStats {
  totalReceived: number = 0;
  totalGiven: number = 0;
  netBalance: number = 0;
  receiveCount: number = 0;
  giveCount: number = 0;
  pendingRepayCount: number = 0;
  pendingRepayAmount: number = 0;
}

export class CategoryStat {
  category: string = '';
  sealChar: string = '礼';
  color: string = '#B82925';
  amount: number = 0;
  count: number = 0;
  ratio: number = 0; // 0..1
}

export class MonthlyStat {
  month: number = 1;
  label: string = '1月';
  received: number = 0;
  given: number = 0;
}

export class ContactRankItem {
  contactId: string = '';
  contactName: string = '';
  relationGroup: string = '';
  totalAmount: number = 0;
  receivedAmount: number = 0;
  givenAmount: number = 0;
  netBalance: number = 0;
  recordCount: number = 0;
}

/**
 * 推送给鸿蒙桌面服务卡片（2x2 / 2x4）的数据快照
 */
export class WidgetSnapshot {
  yearLabel: string = '';
  receivedText: string = '¥0';
  givenText: string = '¥0';
  netText: string = '¥0';
  pendingCount: number = 0;
  nextEventTitle: string = '近期暂无日程提醒';
  nextEventDate: string = '';
  nextEventDaysText: string = '';
  privacyMasked: boolean = false;
  updatedAtText: string = '';
  isWide: boolean = true;
}
