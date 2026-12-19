import { ReminderStatus, RepayStatus } from '../constants/AppConstants';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import { DateParts, DateUtil, LunarInfo } from './DateUtil';

/**
 * 单个公历日期聚合的事件标记（日程提醒、已办提醒、礼金往来与收礼礼簿）
 */
export class CalendarDayMarker {
  upcomingReminderCount: number = 0;
  doneReminderCount: number = 0;
  recordCount: number = 0;
  bookCount: number = 0;
  hasPendingRepay: boolean = false;
}

/**
 * 月历视图单元格模型
 */
export class CalendarDayCell {
  dateStr: string = '';
  year: number = 2026;
  month: number = 1;
  day: number = 1;
  inCurrentMonth: boolean = true;
  isToday: boolean = false;
  lunarLabel: string = '';
  isFestival: boolean = false;
  hasReminder: boolean = false;
  hasDoneReminder: boolean = false;
  hasRecord: boolean = false;
  hasPendingRepay: boolean = false;
  eventCount: number = 0;
}

/**
 * 当月有事日期汇总统计
 */
export class MonthEventSummary {
  year: number = 2026;
  month: number = 1;
  eventDaysCount: number = 0;
  upcomingReminderCount: number = 0;
  recordCount: number = 0;
}

/**
 * 人情日程月历网格计算引擎（纯 ArkTS，支持翻月、农历节日显示与有事日期多维聚合标记）
 */
export class CalendarHelper {
  static buildMarkerMap(
    reminders: ReminderEvent[],
    records: GiftRecord[],
    books: GiftBook[]
  ): Map<string, CalendarDayMarker> {
    const map: Map<string, CalendarDayMarker> = new Map<string, CalendarDayMarker>();
    const ensureMarker = (dateStr: string): CalendarDayMarker => {
      const existing: CalendarDayMarker | undefined = map.get(dateStr);
      if (existing !== undefined) {
        return existing;
      }
      const created: CalendarDayMarker = new CalendarDayMarker();
      map.set(dateStr, created);
      return created;
    };

    for (let i: number = 0; i < reminders.length; i++) {
      const rem: ReminderEvent = reminders[i];
      if (!DateUtil.isValidDateString(rem.eventDate)) {
        continue;
      }
      const marker: CalendarDayMarker = ensureMarker(rem.eventDate);
      if (rem.status === ReminderStatus.UPCOMING) {
        marker.upcomingReminderCount += 1;
      } else if (rem.status === ReminderStatus.DONE) {
        marker.doneReminderCount += 1;
      }
    }

    for (let i: number = 0; i < records.length; i++) {
      const rec: GiftRecord = records[i];
      if (!DateUtil.isValidDateString(rec.eventDate)) {
        continue;
      }
      const marker: CalendarDayMarker = ensureMarker(rec.eventDate);
      marker.recordCount += 1;
      if (rec.repayStatus === RepayStatus.PENDING) {
        marker.hasPendingRepay = true;
      }
    }

    for (let i: number = 0; i < books.length; i++) {
      const book: GiftBook = books[i];
      if (!DateUtil.isValidDateString(book.eventDate)) {
        continue;
      }
      const marker: CalendarDayMarker = ensureMarker(book.eventDate);
      marker.bookCount += 1;
    }

    return map;
  }

  static buildMonthGrid(
    year: number,
    month: number,
    todayStr: string,
    reminders: ReminderEvent[],
    records: GiftRecord[],
    books: GiftBook[]
  ): CalendarDayCell[] {
    const markers: Map<string, CalendarDayMarker> = CalendarHelper.buildMarkerMap(reminders, records, books);
    const firstWeekday: number = DateUtil.getWeekday(year, month, 1);
    const daysInMonth: number = DateUtil.getDaysInMonth(year, month);
    const totalCells: number = Math.ceil((firstWeekday + daysInMonth) / 7) * 7;

    const prevMonthParts: DateParts = DateUtil.shiftMonth(year, month, -1);
    const prevMonthDays: number = DateUtil.getDaysInMonth(prevMonthParts.year, prevMonthParts.month);
    const nextMonthParts: DateParts = DateUtil.shiftMonth(year, month, 1);

    const cells: CalendarDayCell[] = [];
    for (let idx: number = 0; idx < totalCells; idx++) {
      let cellYear: number = year;
      let cellMonth: number = month;
      let cellDay: number = 1;
      let inCurrent: boolean = true;

      if (idx < firstWeekday) {
        cellYear = prevMonthParts.year;
        cellMonth = prevMonthParts.month;
        cellDay = prevMonthDays - firstWeekday + idx + 1;
        inCurrent = false;
      } else if (idx >= firstWeekday + daysInMonth) {
        cellYear = nextMonthParts.year;
        cellMonth = nextMonthParts.month;
        cellDay = idx - (firstWeekday + daysInMonth) + 1;
        inCurrent = false;
      } else {
        cellDay = idx - firstWeekday + 1;
      }

      const dateStr: string = DateUtil.formatDate(cellYear, cellMonth, cellDay);
      const lunar: LunarInfo = DateUtil.solarToLunar(dateStr);
      const cell: CalendarDayCell = new CalendarDayCell();
      cell.dateStr = dateStr;
      cell.year = cellYear;
      cell.month = cellMonth;
      cell.day = cellDay;
      cell.inCurrentMonth = inCurrent;
      cell.isToday = dateStr === todayStr;

      if (lunar.festival.length > 0) {
        cell.lunarLabel = CalendarHelper.compactFestivalLabel(lunar.festival);
        cell.isFestival = true;
      } else if (lunar.lunarDay === 1) {
        cell.lunarLabel = lunar.monthText;
        cell.isFestival = false;
      } else {
        cell.lunarLabel = lunar.dayText;
        cell.isFestival = false;
      }

      const marker: CalendarDayMarker | undefined = markers.get(dateStr);
      if (marker !== undefined) {
        cell.hasReminder = marker.upcomingReminderCount > 0;
        cell.hasDoneReminder = marker.doneReminderCount > 0;
        cell.hasRecord = marker.recordCount > 0 || marker.bookCount > 0;
        cell.hasPendingRepay = marker.hasPendingRepay;
        cell.eventCount = marker.upcomingReminderCount + marker.doneReminderCount + marker.recordCount + marker.bookCount;
      }
      cells.push(cell);
    }
    return cells;
  }

  static buildMonthWeeks(cells: CalendarDayCell[]): CalendarDayCell[][] {
    const weeks: CalendarDayCell[][] = [];
    for (let i: number = 0; i < cells.length; i += 7) {
      weeks.push(cells.slice(i, i + 7));
    }
    return weeks;
  }

  static computeMonthSummary(
    year: number,
    month: number,
    reminders: ReminderEvent[],
    records: GiftRecord[],
    books: GiftBook[]
  ): MonthEventSummary {
    const prefix: string = `${year}-${DateUtil.pad2(month)}-`;
    const summary: MonthEventSummary = new MonthEventSummary();
    summary.year = year;
    summary.month = month;

    const markers: Map<string, CalendarDayMarker> = CalendarHelper.buildMarkerMap(reminders, records, books);
    markers.forEach((marker: CalendarDayMarker, dateKey: string) => {
      if (dateKey.startsWith(prefix)) {
        const count: number = marker.upcomingReminderCount + marker.doneReminderCount + marker.recordCount + marker.bookCount;
        if (count > 0) {
          summary.eventDaysCount += 1;
          summary.upcomingReminderCount += marker.upcomingReminderCount;
          summary.recordCount += marker.recordCount;
        }
      }
    });
    return summary;
  }

  static getEventMonthsInYear(
    year: number,
    reminders: ReminderEvent[],
    records: GiftRecord[],
    books: GiftBook[]
  ): number[] {
    const prefix: string = `${year}-`;
    const monthFlags: boolean[] = [
      false, false, false, false, false, false, false, false, false, false, false, false, false
    ];
    const markers: Map<string, CalendarDayMarker> = CalendarHelper.buildMarkerMap(reminders, records, books);
    markers.forEach((marker: CalendarDayMarker, dateKey: string) => {
      if (dateKey.startsWith(prefix)) {
        const count: number = marker.upcomingReminderCount + marker.doneReminderCount + marker.recordCount + marker.bookCount;
        if (count > 0) {
          const p: DateParts = DateUtil.parseDateParts(dateKey);
          if (p.month >= 1 && p.month <= 12) {
            monthFlags[p.month] = true;
          }
        }
      }
    });
    const months: number[] = [];
    for (let m: number = 1; m <= 12; m++) {
      if (monthFlags[m]) {
        months.push(m);
      }
    }
    return months;
  }

  static filterRemindersByDate(reminders: ReminderEvent[], dateStr: string): ReminderEvent[] {
    const result: ReminderEvent[] = [];
    for (let i: number = 0; i < reminders.length; i++) {
      if (reminders[i].eventDate === dateStr) {
        result.push(reminders[i]);
      }
    }
    return result;
  }

  static filterRecordsByDate(records: GiftRecord[], dateStr: string): GiftRecord[] {
    const result: GiftRecord[] = [];
    for (let i: number = 0; i < records.length; i++) {
      if (records[i].eventDate === dateStr) {
        result.push(records[i]);
      }
    }
    return result;
  }

  static filterBooksByDate(books: GiftBook[], dateStr: string): GiftBook[] {
    const result: GiftBook[] = [];
    for (let i: number = 0; i < books.length; i++) {
      if (books[i].eventDate === dateStr) {
        result.push(books[i]);
      }
    }
    return result;
  }

  private static compactFestivalLabel(festival: string): string {
    if (festival.length <= 2) {
      return festival;
    }
    if (festival.endsWith('节') && festival.length === 3) {
      return festival.slice(0, 2);
    }
    return festival.slice(0, 3);
  }
}
