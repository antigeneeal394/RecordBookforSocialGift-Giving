import {
  AppConstants,
  CategoryOption,
  GiftDirection,
  ReminderStatus,
  RepayStatus
} from '../constants/AppConstants';
import { Contact, ContactLedgerSummary } from '../model/Contact';
import { GiftBook, GiftBookSummary } from '../model/GiftBook';
import { GiftRecord, RecordFilter } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import {
  CategoryStat,
  ContactRankItem,
  MonthlyStat,
  OverviewStats,
  WidgetSnapshot
} from '../model/StatisticsModel';
import { DateUtil } from './DateUtil';
import { FormatUtil } from './FormatUtil';

/**
 * 纯函数人情账本统计与筛选引擎（便于 Hypium 与 Node 自动化测试）
 */
export class AnalyticsEngine {
  static filterRecords(records: GiftRecord[], filter: RecordFilter): GiftRecord[] {
    const keywordLower: string = filter.keyword.trim().toLowerCase();
    const output: GiftRecord[] = [];
    for (let i: number = 0; i < records.length; i++) {
      const r: GiftRecord = records[i];
      if (filter.direction !== 'ALL' && r.direction !== filter.direction) {
        continue;
      }
      if (filter.category !== 'ALL' && filter.category.length > 0 && r.category !== filter.category) {
        continue;
      }
      if (filter.bookId.length > 0 && r.bookId !== filter.bookId) {
        continue;
      }
      if (filter.contactId.length > 0 && r.contactId !== filter.contactId) {
        continue;
      }
      if (filter.year > 0 && DateUtil.extractYear(r.eventDate) !== filter.year) {
        continue;
      }
      if (filter.onlyPendingRepay && r.repayStatus !== RepayStatus.PENDING) {
        continue;
      }
      if (keywordLower.length > 0) {
        const hitName: boolean = r.contactName.toLowerCase().includes(keywordLower);
        const hitCat: boolean = r.category.toLowerCase().includes(keywordLower);
        const hitRel: boolean = r.relationGroup.toLowerCase().includes(keywordLower);
        const hitNote: boolean = r.note.toLowerCase().includes(keywordLower);
        if (!hitName && !hitCat && !hitRel && !hitNote) {
          continue;
        }
      }
      output.push(r);
    }

    if (filter.sortMode === 'date_asc') {
      output.sort((a: GiftRecord, b: GiftRecord): number => {
        const cmp: number = a.eventDate.localeCompare(b.eventDate);
        if (cmp !== 0) {
          return cmp;
        }
        return a.createdAt - b.createdAt;
      });
    } else if (filter.sortMode === 'amount_desc') {
      output.sort((a: GiftRecord, b: GiftRecord): number => {
        if (b.amount !== a.amount) {
          return b.amount - a.amount;
        }
        return b.eventDate.localeCompare(a.eventDate);
      });
    } else if (filter.sortMode === 'amount_asc') {
      output.sort((a: GiftRecord, b: GiftRecord): number => {
        if (a.amount !== b.amount) {
          return a.amount - b.amount;
        }
        return b.eventDate.localeCompare(a.eventDate);
      });
    } else {
      output.sort((a: GiftRecord, b: GiftRecord): number => {
        const cmp: number = b.eventDate.localeCompare(a.eventDate);
        if (cmp !== 0) {
          return cmp;
        }
        return b.createdAt - a.createdAt;
      });
    }
    return output;
  }

  static computeOverview(records: GiftRecord[], year: number = 0): OverviewStats {
    const stats: OverviewStats = new OverviewStats();
    for (let i: number = 0; i < records.length; i++) {
      const r: GiftRecord = records[i];
      if (year > 0 && DateUtil.extractYear(r.eventDate) !== year) {
        continue;
      }
      if (r.direction === GiftDirection.RECEIVE) {
        stats.totalReceived += r.amount;
        stats.receiveCount++;
      } else {
        stats.totalGiven += r.amount;
        stats.giveCount++;
      }
      if (r.repayStatus === RepayStatus.PENDING) {
        stats.pendingRepayCount++;
        stats.pendingRepayAmount += r.amount;
      }
    }
    stats.totalReceived = Math.round(stats.totalReceived * 100) / 100;
    stats.totalGiven = Math.round(stats.totalGiven * 100) / 100;
    stats.netBalance = Math.round((stats.totalReceived - stats.totalGiven) * 100) / 100;
    stats.pendingRepayAmount = Math.round(stats.pendingRepayAmount * 100) / 100;
    return stats;
  }

  static computeBookSummaries(books: GiftBook[], records: GiftRecord[]): GiftBookSummary[] {
    const statsMap: Map<string, GiftBookSummary> = new Map<string, GiftBookSummary>();
    for (let i: number = 0; i < books.length; i++) {
      const summary: GiftBookSummary = new GiftBookSummary();
      summary.book = books[i];
      statsMap.set(books[i].id, summary);
    }

    for (let i: number = 0; i < records.length; i++) {
      const r: GiftRecord = records[i];
      if (r.bookId.length === 0) {
        continue;
      }
      const existing: GiftBookSummary | undefined = statsMap.get(r.bookId);
      if (existing !== undefined) {
        existing.totalAmount += r.amount;
        existing.recordCount++;
        if (r.amount > existing.maxAmount) {
          existing.maxAmount = r.amount;
        }
      }
    }

    const result: GiftBookSummary[] = [];
    for (let i: number = 0; i < books.length; i++) {
      const item: GiftBookSummary | undefined = statsMap.get(books[i].id);
      if (item !== undefined) {
        item.totalAmount = Math.round(item.totalAmount * 100) / 100;
        item.avgAmount = item.recordCount > 0 ? Math.round((item.totalAmount / item.recordCount) * 100) / 100 : 0;
        result.push(item);
      }
    }
    return result;
  }

  static computeCategoryBreakdown(
    records: GiftRecord[],
    directionFilter: string = 'ALL',
    year: number = 0
  ): CategoryStat[] {
    const catMap: Map<string, CategoryStat> = new Map<string, CategoryStat>();
    let grandTotal: number = 0;

    for (let i: number = 0; i < records.length; i++) {
      const r: GiftRecord = records[i];
      if (year > 0 && DateUtil.extractYear(r.eventDate) !== year) {
        continue;
      }
      if (directionFilter !== 'ALL' && r.direction !== directionFilter) {
        continue;
      }
      let entry: CategoryStat | undefined = catMap.get(r.category);
      if (entry === undefined) {
        const opt: CategoryOption = AppConstants.getCategoryOption(r.category);
        entry = new CategoryStat();
        entry.category = r.category;
        entry.sealChar = opt.sealChar;
        entry.color = opt.color;
        catMap.set(r.category, entry);
      }
      entry.amount += r.amount;
      entry.count++;
      grandTotal += r.amount;
    }

    const list: CategoryStat[] = [];
    catMap.forEach((value: CategoryStat) => {
      value.amount = Math.round(value.amount * 100) / 100;
      value.ratio = grandTotal > 0 ? value.amount / grandTotal : 0;
      list.push(value);
    });

    list.sort((a: CategoryStat, b: CategoryStat): number => b.amount - a.amount);
    return list;
  }

  static computeMonthlyTrend(records: GiftRecord[], year: number): MonthlyStat[] {
    const months: MonthlyStat[] = [];
    for (let m: number = 1; m <= 12; m++) {
      const stat: MonthlyStat = new MonthlyStat();
      stat.month = m;
      stat.label = `${m}月`;
      months.push(stat);
    }

    for (let i: number = 0; i < records.length; i++) {
      const r: GiftRecord = records[i];
      if (DateUtil.extractYear(r.eventDate) !== year) {
        continue;
      }
      const m: number = DateUtil.extractMonth(r.eventDate);
      if (m >= 1 && m <= 12) {
        const slot: MonthlyStat = months[m - 1];
        if (r.direction === GiftDirection.RECEIVE) {
          slot.received = Math.round((slot.received + r.amount) * 100) / 100;
        } else {
          slot.given = Math.round((slot.given + r.amount) * 100) / 100;
        }
      }
    }
    return months;
  }

  static computeContactSummaries(contacts: Contact[], records: GiftRecord[]): ContactLedgerSummary[] {
    const summaryMap: Map<string, ContactLedgerSummary> = new Map<string, ContactLedgerSummary>();
    const nameFallbackMap: Map<string, string> = new Map<string, string>();

    for (let i: number = 0; i < contacts.length; i++) {
      const c: Contact = contacts[i];
      const item: ContactLedgerSummary = new ContactLedgerSummary();
      item.contact = c;
      summaryMap.set(c.id, item);
      nameFallbackMap.set(c.name, c.id);
    }

    for (let i: number = 0; i < records.length; i++) {
      const r: GiftRecord = records[i];
      let targetId: string = r.contactId;
      if (!summaryMap.has(targetId) && nameFallbackMap.has(r.contactName)) {
        targetId = nameFallbackMap.get(r.contactName) ?? '';
      }
      let summary: ContactLedgerSummary | undefined = summaryMap.get(targetId);
      if (summary === undefined) {
        const virtualContact: Contact = new Contact();
        virtualContact.id = targetId.length > 0 ? targetId : `virtual_${r.contactName}`;
        virtualContact.name = r.contactName;
        virtualContact.relationGroup = r.relationGroup;
        summary = new ContactLedgerSummary();
        summary.contact = virtualContact;
        summaryMap.set(virtualContact.id, summary);
        nameFallbackMap.set(r.contactName, virtualContact.id);
      }

      if (r.direction === GiftDirection.RECEIVE) {
        summary.totalReceived += r.amount;
      } else {
        summary.totalGiven += r.amount;
      }
      summary.recordCount++;
      if (r.repayStatus === RepayStatus.PENDING) {
        summary.pendingRepayCount++;
      }
      if (r.eventDate >= summary.lastEventDate) {
        summary.lastEventDate = r.eventDate;
        summary.lastCategory = r.category;
      }
    }

    const result: ContactLedgerSummary[] = [];
    summaryMap.forEach((value: ContactLedgerSummary) => {
      value.totalReceived = Math.round(value.totalReceived * 100) / 100;
      value.totalGiven = Math.round(value.totalGiven * 100) / 100;
      value.netBalance = Math.round((value.totalReceived - value.totalGiven) * 100) / 100;
      result.push(value);
    });

    result.sort((a: ContactLedgerSummary, b: ContactLedgerSummary): number => {
      if (b.pendingRepayCount !== a.pendingRepayCount) {
        return b.pendingRepayCount - a.pendingRepayCount;
      }
      const totalA: number = a.totalReceived + a.totalGiven;
      const totalB: number = b.totalReceived + b.totalGiven;
      if (totalB !== totalA) {
        return totalB - totalA;
      }
      return b.lastEventDate.localeCompare(a.lastEventDate);
    });
    return result;
  }

  static computeTopContacts(
    contacts: Contact[],
    records: GiftRecord[],
    year: number = 0,
    limit: number = 8
  ): ContactRankItem[] {
    const filtered: GiftRecord[] = [];
    for (let i: number = 0; i < records.length; i++) {
      if (year === 0 || DateUtil.extractYear(records[i].eventDate) === year) {
        filtered.push(records[i]);
      }
    }
    const summaries: ContactLedgerSummary[] = AnalyticsEngine.computeContactSummaries(contacts, filtered);
    const ranks: ContactRankItem[] = [];
    for (let i: number = 0; i < summaries.length; i++) {
      const s: ContactLedgerSummary = summaries[i];
      if (s.recordCount === 0) {
        continue;
      }
      const item: ContactRankItem = new ContactRankItem();
      item.contactId = s.contact.id;
      item.contactName = s.contact.name;
      item.relationGroup = s.contact.relationGroup;
      item.receivedAmount = s.totalReceived;
      item.givenAmount = s.totalGiven;
      item.totalAmount = Math.round((s.totalReceived + s.totalGiven) * 100) / 100;
      item.netBalance = s.netBalance;
      item.recordCount = s.recordCount;
      ranks.push(item);
    }
    ranks.sort((a: ContactRankItem, b: ContactRankItem): number => b.totalAmount - a.totalAmount);
    return ranks.slice(0, limit);
  }

  static extractAvailableYears(records: GiftRecord[]): number[] {
    const currentYear: number = new Date().getFullYear();
    const yearSet: Set<number> = new Set<number>();
    yearSet.add(currentYear);
    for (let i: number = 0; i < records.length; i++) {
      yearSet.add(DateUtil.extractYear(records[i].eventDate));
    }
    const years: number[] = [];
    yearSet.forEach((y: number) => {
      years.push(y);
    });
    years.sort((a: number, b: number): number => b - a);
    return years;
  }

  static buildWidgetSnapshot(
    records: GiftRecord[],
    reminders: ReminderEvent[],
    privacyMasked: boolean,
    referenceToday: string = DateUtil.todayStr()
  ): WidgetSnapshot {
    const currentYear: number = DateUtil.extractYear(referenceToday);
    const stats: OverviewStats = AnalyticsEngine.computeOverview(records, currentYear);
    const snapshot: WidgetSnapshot = new WidgetSnapshot();
    snapshot.yearLabel = `${currentYear}年人情账`;
    snapshot.receivedText = FormatUtil.formatAmount(stats.totalReceived, privacyMasked);
    snapshot.givenText = FormatUtil.formatAmount(stats.totalGiven, privacyMasked);
    snapshot.netText = FormatUtil.formatNetBalance(stats.netBalance, privacyMasked);
    snapshot.pendingCount = stats.pendingRepayCount;
    snapshot.privacyMasked = privacyMasked;
    snapshot.updatedAtText = DateUtil.formatTimestampNow();

    let nearest: ReminderEvent | null = null;
    let nearestDays: number = 999999;
    for (let i: number = 0; i < reminders.length; i++) {
      const rem: ReminderEvent = reminders[i];
      if (rem.status !== ReminderStatus.UPCOMING) {
        continue;
      }
      const delta: number = DateUtil.daysBetween(referenceToday, rem.eventDate);
      if (delta >= 0 && delta < nearestDays) {
        nearestDays = delta;
        nearest = rem;
      }
    }

    if (nearest !== null) {
      snapshot.nextEventTitle = nearest.title;
      snapshot.nextEventDate = `${DateUtil.toShortDisplayDate(nearest.eventDate)} · ${nearest.lunarDate}`;
      snapshot.nextEventDaysText = DateUtil.formatCountdownLabel(nearestDays);
    } else {
      snapshot.nextEventTitle = '近期暂无日程提醒';
      snapshot.nextEventDate = '点击卡片快速记一笔';
      snapshot.nextEventDaysText = '轻松自在';
    }
    return snapshot;
  }

  static computePendingRepaySummary(pendingRecords: GiftRecord[]): PendingRepaySummary {
    const summary: PendingRepaySummary = new PendingRepaySummary();
    let total: number = 0;
    for (let i: number = 0; i < pendingRecords.length; i++) {
      const r: GiftRecord = pendingRecords[i];
      if (r.repayStatus === RepayStatus.PENDING) {
        summary.count += 1;
        total += r.amount;
      }
    }
    summary.totalAmount = Math.round(total * 100) / 100;
    return summary;
  }

  static buildPendingCategoryChips(pendingRecords: GiftRecord[]): PendingCategoryChip[] {
    const countMap: Map<string, number> = new Map<string, number>();
    let totalPending: number = 0;
    for (let i: number = 0; i < pendingRecords.length; i++) {
      const r: GiftRecord = pendingRecords[i];
      if (r.repayStatus !== RepayStatus.PENDING) {
        continue;
      }
      totalPending += 1;
      const cat: string = r.category.length > 0 ? r.category : '其他';
      countMap.set(cat, (countMap.get(cat) ?? 0) + 1);
    }
    const chips: PendingCategoryChip[] = [];
    chips.push(new PendingCategoryChip('ALL', '全部', totalPending));

    const categoryItems: PendingCategoryChip[] = [];
    countMap.forEach((cnt: number, catName: string) => {
      categoryItems.push(new PendingCategoryChip(catName, catName, cnt));
    });
    categoryItems.sort((a: PendingCategoryChip, b: PendingCategoryChip): number => {
      if (b.count !== a.count) {
        return b.count - a.count;
      }
      return a.label.localeCompare(b.label);
    });
    for (let i: number = 0; i < categoryItems.length; i++) {
      chips.push(categoryItems[i]);
    }
    return chips;
  }

  static filterAndSortPendingRepay(
    records: GiftRecord[],
    keyword: string,
    category: string,
    sortMode: string
  ): GiftRecord[] {
    const kw: string = keyword.trim().toLowerCase();
    const list: GiftRecord[] = [];
    for (let i: number = 0; i < records.length; i++) {
      const r: GiftRecord = records[i];
      if (r.repayStatus !== RepayStatus.PENDING) {
        continue;
      }
      const recCat: string = r.category.length > 0 ? r.category : '其他';
      if (category !== 'ALL' && category.length > 0 && recCat !== category) {
        continue;
      }
      if (kw.length > 0) {
        const hay: string = `${r.contactName} ${r.relationGroup} ${r.category} ${r.note} ${r.eventDate}`.toLowerCase();
        if (!hay.includes(kw)) {
          continue;
        }
      }
      list.push(r);
    }

    list.sort((a: GiftRecord, b: GiftRecord): number => {
      if (sortMode === 'amount_desc') {
        if (b.amount !== a.amount) {
          return b.amount - a.amount;
        }
        return b.eventDate.localeCompare(a.eventDate);
      }
      if (sortMode === 'date_asc') {
        const cmpAsc: number = a.eventDate.localeCompare(b.eventDate);
        if (cmpAsc !== 0) {
          return cmpAsc;
        }
        return b.amount - a.amount;
      }
      const cmpDesc: number = b.eventDate.localeCompare(a.eventDate);
      if (cmpDesc !== 0) {
        return cmpDesc;
      }
      return b.createdAt - a.createdAt;
    });
    return list;
  }

  static sortContactSummaries(summaries: ContactLedgerSummary[], sortMode: string): ContactLedgerSummary[] {
    const copy: ContactLedgerSummary[] = summaries.slice();
    copy.sort((a: ContactLedgerSummary, b: ContactLedgerSummary): number => {
      if (sortMode === 'total_desc') {
        const totalDiff: number = (b.totalReceived + b.totalGiven) - (a.totalReceived + a.totalGiven);
        if (totalDiff !== 0) {
          return totalDiff;
        }
      } else if (sortMode === 'net_desc') {
        if (b.netBalance !== a.netBalance) {
          return b.netBalance - a.netBalance;
        }
      } else if (sortMode === 'net_asc') {
        if (a.netBalance !== b.netBalance) {
          return a.netBalance - b.netBalance;
        }
      } else if (sortMode === 'recent_desc') {
        const recCmp: number = b.lastEventDate.localeCompare(a.lastEventDate);
        if (recCmp !== 0) {
          return recCmp;
        }
      } else {
        if (b.pendingRepayCount !== a.pendingRepayCount) {
          return b.pendingRepayCount - a.pendingRepayCount;
        }
        const totalDiff: number = (b.totalReceived + b.totalGiven) - (a.totalReceived + a.totalGiven);
        if (totalDiff !== 0) {
          return totalDiff;
        }
      }
      return b.lastEventDate.localeCompare(a.lastEventDate);
    });
    return copy;
  }

  /**
   * 记账页历史往来参考提示（仅按当前输入姓名精确匹配，排除正在编辑的记录本身）
   */
  static getContactHistoryHint(
    records: GiftRecord[],
    contactName: string,
    excludeRecordId: string = ''
  ): ContactHistoryHint | null {
    const target: string = contactName.trim().toLowerCase();
    if (target.length === 0) {
      return null;
    }
    let recSum: number = 0;
    let givSum: number = 0;
    let count: number = 0;
    let latest: GiftRecord | null = null;
    let matchedName: string = '';

    for (let i: number = 0; i < records.length; i++) {
      const r: GiftRecord = records[i];
      if (excludeRecordId.length > 0 && r.id === excludeRecordId) {
        continue;
      }
      if (r.contactName.trim().toLowerCase() !== target) {
        continue;
      }
      if (matchedName.length === 0) {
        matchedName = r.contactName.trim();
      }
      count += 1;
      if (r.direction === GiftDirection.RECEIVE) {
        recSum += r.amount;
      } else {
        givSum += r.amount;
      }
      if (
        latest === null ||
        r.eventDate > latest.eventDate ||
        (r.eventDate === latest.eventDate && r.createdAt > latest.createdAt)
      ) {
        latest = r;
      }
    }

    if (count === 0 || latest === null) {
      return null;
    }
    const hint: ContactHistoryHint = new ContactHistoryHint();
    hint.contactName = matchedName;
    hint.totalReceived = Math.round(recSum * 100) / 100;
    hint.totalGiven = Math.round(givSum * 100) / 100;
    hint.netBalance = Math.round((recSum - givSum) * 100) / 100;
    hint.recordCount = count;
    hint.lastEventDate = latest.eventDate;
    hint.lastCategory = latest.category;
    hint.lastDirection = latest.direction;
    hint.lastAmount = latest.amount;
    hint.lastRelationGroup = latest.relationGroup;
    return hint;
  }

  /**
   * 输入联想候选姓名（仅在用户输入关键字且尚未精确匹配时返回最多 limit 个，避免重复建档）
   */
  static suggestContactNames(
    contacts: Contact[],
    records: GiftRecord[],
    query: string,
    limit: number = 3
  ): string[] {
    const q: string = query.trim().toLowerCase();
    if (q.length === 0 || limit <= 0) {
      return [];
    }
    const seen: Set<string> = new Set<string>();
    const prefixHits: string[] = [];
    const containsHits: string[] = [];

    const checkName = (raw: string): void => {
      const clean: string = raw.trim();
      if (clean.length === 0) {
        return;
      }
      const lower: string = clean.toLowerCase();
      if (lower === q || seen.has(lower)) {
        return;
      }
      if (lower.startsWith(q)) {
        seen.add(lower);
        prefixHits.push(clean);
      } else if (lower.includes(q)) {
        seen.add(lower);
        containsHits.push(clean);
      }
    };

    for (let i: number = 0; i < contacts.length; i++) {
      checkName(contacts[i].name);
    }
    for (let i: number = 0; i < records.length; i++) {
      checkName(records[i].contactName);
    }

    const merged: string[] = prefixHits.concat(containsHits);
    return merged.slice(0, limit);
  }
}

export class ContactHistoryHint {
  contactName: string = '';
  totalReceived: number = 0;
  totalGiven: number = 0;
  netBalance: number = 0;
  recordCount: number = 0;
  lastEventDate: string = '';
  lastCategory: string = '';
  lastDirection: GiftDirection = GiftDirection.GIVE;
  lastAmount: number = 0;
  lastRelationGroup: string = '朋友';
}

export class PendingRepaySummary {
  count: number = 0;
  totalAmount: number = 0;
}

export class PendingCategoryChip {
  key: string = 'ALL';
  label: string = '全部';
  count: number = 0;

  constructor(key: string, label: string, count: number) {
    this.key = key;
    this.label = label;
    this.count = count;
  }
}
