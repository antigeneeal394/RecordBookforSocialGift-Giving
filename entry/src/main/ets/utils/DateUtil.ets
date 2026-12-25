/**
 * 公历 / 农历日期转换与倒计时工具（内置 1900-2100 年完整农历表，零三方依赖）
 */
export class LunarInfo {
  lunarYear: number = 2026;
  lunarMonth: number = 1;
  lunarDay: number = 1;
  isLeap: boolean = false;
  ganZhiYear: string = '';
  zodiac: string = '';
  monthText: string = '';
  dayText: string = '';
  festival: string = '';
  shortText: string = '';
  fullText: string = '';
}

export class DateParts {
  year: number = 2026;
  month: number = 1;
  day: number = 1;

  constructor(year: number, month: number, day: number) {
    this.year = year;
    this.month = month;
    this.day = day;
  }
}

export class DateUtil {
  // 1900-2100 年农历压缩数据表（每项 20 bit：高 4 位闰月大小，中 12 位各月大小，低 4 位闰月月份）
  private static readonly LUNAR_INFO: number[] = [
    0x04bd8, 0x04ae0, 0x0a570, 0x054d5, 0x0d260, 0x0d950, 0x16554, 0x056a0, 0x09ad0, 0x055d2,
    0x04ae0, 0x0a5b6, 0x0a4d0, 0x0d250, 0x1d255, 0x0b540, 0x0d6a0, 0x0ada2, 0x095b0, 0x14977,
    0x04970, 0x0a4b0, 0x0b4b5, 0x06a50, 0x06d40, 0x1ab54, 0x02b60, 0x09570, 0x052f2, 0x04970,
    0x06566, 0x0d4a0, 0x0ea50, 0x06e95, 0x05ad0, 0x02b60, 0x186e3, 0x092e0, 0x1c8d7, 0x0c950,
    0x0d4a0, 0x1d8a6, 0x0b550, 0x056a0, 0x1a5b4, 0x025d0, 0x092d0, 0x0d2b2, 0x0a950, 0x0b557,
    0x06ca0, 0x0b550, 0x15355, 0x04da0, 0x0a5d0, 0x14573, 0x052d0, 0x0a9a8, 0x0e950, 0x06aa0,
    0x0aea6, 0x0ab50, 0x04b60, 0x0aae4, 0x0a570, 0x05260, 0x0f263, 0x0d950, 0x05b57, 0x056a0,
    0x096d0, 0x04dd5, 0x04ad0, 0x0a4d0, 0x0d4d4, 0x0d250, 0x0d558, 0x0b540, 0x0b5a0, 0x195a6,
    0x095b0, 0x049b0, 0x0a974, 0x0a4b0, 0x0b27a, 0x06a50, 0x06d40, 0x0af46, 0x0ab60, 0x09570,
    0x04af5, 0x04970, 0x064b0, 0x074a3, 0x0ea50, 0x06b58, 0x055c0, 0x0ab60, 0x096d5, 0x092e0,
    0x0c960, 0x0d954, 0x0d4a0, 0x0da50, 0x07552, 0x056a0, 0x0abb7, 0x025d0, 0x092d0, 0x0cab5,
    0x0a950, 0x0b4a0, 0x0baa4, 0x0ad50, 0x055d9, 0x04ba0, 0x0a5b0, 0x15176, 0x052b0, 0x0a930,
    0x07954, 0x06aa0, 0x0ad50, 0x05b52, 0x04b60, 0x0a6e6, 0x0a4e0, 0x0d260, 0x0ea65, 0x0d530,
    0x05aa0, 0x076a3, 0x096d0, 0x04afb, 0x04ad0, 0x0a4d0, 0x1d0b6, 0x0d250, 0x0d520, 0x0dd45,
    0x0b5a0, 0x056d0, 0x055b2, 0x049b0, 0x0a577, 0x0a4b0, 0x0aa50, 0x1b255, 0x06d20, 0x0ada0,
    0x14b63, 0x09370, 0x049f8, 0x04970, 0x064b0, 0x168a6, 0x0ea50, 0x06b20, 0x1a6c4, 0x0aae0,
    0x0a2e0, 0x0d2e3, 0x0c960, 0x0d557, 0x0d4a0, 0x0da50, 0x05d55, 0x056a0, 0x0a6d0, 0x055d4,
    0x052d0, 0x0a9b8, 0x0a950, 0x0b4a0, 0x0b6a6, 0x0ad50, 0x055a0, 0x0aba4, 0x0a5b0, 0x052b0,
    0x0b273, 0x06930, 0x07337, 0x06aa0, 0x0ad50, 0x14b55, 0x04b60, 0x0a570, 0x054e4, 0x0d160,
    0x0e968, 0x0d520, 0x0daa0, 0x16aa6, 0x056d0, 0x04ae0, 0x0a9d4, 0x0a2d0, 0x0d150, 0x0f252,
    0x0d520
  ];

  private static readonly HEAVENLY_STEMS: string[] = ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'];
  private static readonly EARTHLY_BRANCHES: string[] = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];
  private static readonly ZODIACS: string[] = ['鼠', '牛', '虎', '兔', '龙', '蛇', '马', '羊', '猴', '鸡', '狗', '猪'];
  private static readonly LUNAR_MONTHS: string[] = [
    '', '正月', '二月', '三月', '四月', '五月', '六月', '七月', '八月', '九月', '十月', '冬月', '腊月'
  ];
  private static readonly LUNAR_DAYS: string[] = [
    '', '初一', '初二', '初三', '初四', '初五', '初六', '初七', '初八', '初九', '初十',
    '十一', '十二', '十三', '十四', '十五', '十六', '十七', '十八', '十九', '二十',
    '廿一', '廿二', '廿三', '廿四', '廿五', '廿六', '廿七', '廿八', '廿九', '三十'
  ];

  static pad2(n: number): string {
    return n < 10 ? `0${n}` : `${n}`;
  }

  static todayStr(): string {
    const now: Date = new Date();
    return DateUtil.formatDate(now.getFullYear(), now.getMonth() + 1, now.getDate());
  }

  static formatDate(year: number, month: number, day: number): string {
    return `${year}-${DateUtil.pad2(month)}-${DateUtil.pad2(day)}`;
  }

  static parseDateParts(dateStr: string): DateParts {
    const trimmed: string = dateStr.trim();
    const parts: string[] = trimmed.split('-');
    if (parts.length === 3) {
      const y: number = Number.parseInt(parts[0], 10);
      const m: number = Number.parseInt(parts[1], 10);
      const d: number = Number.parseInt(parts[2], 10);
      if (!Number.isNaN(y) && !Number.isNaN(m) && !Number.isNaN(d) && y >= 1900 && y <= 2100 && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        return new DateParts(y, m, d);
      }
    }
    const now: Date = new Date();
    return new DateParts(now.getFullYear(), now.getMonth() + 1, now.getDate());
  }

  static isValidDateString(dateStr: string): boolean {
    const trimmed: string = dateStr.trim();
    const isoRegex: RegExp = /^\d{4}-\d{2}-\d{2}$/;
    if (!isoRegex.test(trimmed)) {
      return false;
    }
    const parts: string[] = trimmed.split('-');
    const y: number = Number.parseInt(parts[0], 10);
    const m: number = Number.parseInt(parts[1], 10);
    const d: number = Number.parseInt(parts[2], 10);
    if (y < 1900 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) {
      return false;
    }
    const check: Date = new Date(Date.UTC(y, m - 1, d));
    return check.getUTCFullYear() === y && check.getUTCMonth() === m - 1 && check.getUTCDate() === d;
  }

  static extractYear(dateStr: string): number {
    return DateUtil.parseDateParts(dateStr).year;
  }

  static extractMonth(dateStr: string): number {
    return DateUtil.parseDateParts(dateStr).month;
  }

  static toDisplayDate(dateStr: string): string {
    const p: DateParts = DateUtil.parseDateParts(dateStr);
    return `${p.year}年${p.month}月${p.day}日`;
  }

  static toShortDisplayDate(dateStr: string): string {
    const p: DateParts = DateUtil.parseDateParts(dateStr);
    return `${p.month}月${p.day}日`;
  }

  static daysBetween(fromDateStr: string, toDateStr: string): number {
    const fromParts: DateParts = DateUtil.parseDateParts(fromDateStr);
    const toParts: DateParts = DateUtil.parseDateParts(toDateStr);
    const fromUtc: number = Date.UTC(fromParts.year, fromParts.month - 1, fromParts.day);
    const toUtc: number = Date.UTC(toParts.year, toParts.month - 1, toParts.day);
    return Math.round((toUtc - fromUtc) / 86400000);
  }

  static daysFromToday(targetDateStr: string): number {
    return DateUtil.daysBetween(DateUtil.todayStr(), targetDateStr);
  }

  static addDays(dateStr: string, deltaDays: number): string {
    const p: DateParts = DateUtil.parseDateParts(dateStr);
    const utc: number = Date.UTC(p.year, p.month - 1, p.day) + deltaDays * 86400000;
    const d: Date = new Date(utc);
    return DateUtil.formatDate(d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate());
  }

  static getDaysInMonth(year: number, month: number): number {
    return new Date(Date.UTC(year, month, 0)).getUTCDate();
  }

  static getWeekday(year: number, month: number, day: number): number {
    return new Date(Date.UTC(year, month - 1, day)).getUTCDay();
  }

  static getWeekdayLabel(dateStr: string): string {
    const labels: string[] = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
    const p: DateParts = DateUtil.parseDateParts(dateStr);
    return labels[DateUtil.getWeekday(p.year, p.month, p.day)];
  }

  static shiftMonth(year: number, month: number, deltaMonths: number): DateParts {
    const totalMonths: number = year * 12 + (month - 1) + deltaMonths;
    const minTotal: number = 1901 * 12;
    const maxTotal: number = 2099 * 12 + 11;
    const clamped: number = Math.max(minTotal, Math.min(maxTotal, totalMonths));
    const nextYear: number = Math.floor(clamped / 12);
    const nextMonth: number = (clamped % 12) + 1;
    return new DateParts(nextYear, nextMonth, 1);
  }

  static clampDayOfMonth(year: number, month: number, desiredDay: number): string {
    const maxDay: number = DateUtil.getDaysInMonth(year, month);
    const safeDay: number = Math.max(1, Math.min(maxDay, desiredDay));
    return DateUtil.formatDate(year, month, safeDay);
  }

  static formatCountdownLabel(days: number): string {
    if (days === 0) {
      return '就是今天';
    }
    if (days === 1) {
      return '明天';
    }
    if (days === 2) {
      return '后天';
    }
    if (days > 0) {
      return `还有 ${days} 天`;
    }
    return `已过 ${Math.abs(days)} 天`;
  }

  static formatTimestampNow(): string {
    return DateUtil.formatTimestamp(Date.now());
  }

  static formatTimestamp(ts: number): string {
    if (!Number.isFinite(ts) || ts <= 0) {
      return '';
    }
    const d: Date = new Date(ts);
    if (Number.isNaN(d.getTime())) {
      return '';
    }
    const datePart: string = DateUtil.formatDate(d.getFullYear(), d.getMonth() + 1, d.getDate());
    return `${datePart} ${DateUtil.pad2(d.getHours())}:${DateUtil.pad2(d.getMinutes())}`;
  }

  private static idSeq: number = 0;

  static generateId(prefix: string): string {
    const ts: string = Date.now().toString(36);
    DateUtil.idSeq = (DateUtil.idSeq + 1) % 1679616;
    const seq: string = DateUtil.idSeq.toString(36).padStart(4, '0');
    const rand: string = Math.floor(Math.random() * 1679616).toString(36).padStart(4, '0');
    return `${prefix}_${ts}_${seq}_${rand}`;
  }

  private static lunarYearDays(year: number): number {
    let sum: number = 348;
    const info: number = DateUtil.LUNAR_INFO[year - 1900];
    for (let mask: number = 0x8000; mask > 0x8; mask >>= 1) {
      sum += (info & mask) !== 0 ? 1 : 0;
    }
    return sum + DateUtil.leapDays(year);
  }

  private static leapMonth(year: number): number {
    return DateUtil.LUNAR_INFO[year - 1900] & 0xf;
  }

  private static leapDays(year: number): number {
    if (DateUtil.leapMonth(year) !== 0) {
      return (DateUtil.LUNAR_INFO[year - 1900] & 0x10000) !== 0 ? 30 : 29;
    }
    return 0;
  }

  private static monthDays(year: number, month: number): number {
    return (DateUtil.LUNAR_INFO[year - 1900] & (0x10000 >> month)) !== 0 ? 30 : 29;
  }

  private static lunarFestival(month: number, day: number, isLeap: boolean): string {
    if (isLeap) {
      return '';
    }
    if (month === 1 && day === 1) {
      return '春节';
    }
    if (month === 1 && day === 15) {
      return '元宵节';
    }
    if (month === 5 && day === 5) {
      return '端午节';
    }
    if (month === 7 && day === 7) {
      return '七夕节';
    }
    if (month === 8 && day === 15) {
      return '中秋节';
    }
    if (month === 9 && day === 9) {
      return '重阳节';
    }
    if (month === 12 && day === 8) {
      return '腊八节';
    }
    if (month === 12 && day === 23) {
      return '小年';
    }
    return '';
  }

  /**
   * 公历日期字符串（YYYY-MM-DD）转为农历详细信息
   */
  static solarToLunar(dateStr: string): LunarInfo {
    const p: DateParts = DateUtil.parseDateParts(dateStr);
    const result: LunarInfo = new LunarInfo();
    const baseUtc: number = Date.UTC(1900, 0, 31);
    const targetUtc: number = Date.UTC(p.year, p.month - 1, p.day);
    let offset: number = Math.floor((targetUtc - baseUtc) / 86400000);

    if (offset < 0) {
      result.shortText = '农历';
      result.fullText = '农历';
      return result;
    }

    let lunarYear: number = 1900;
    let tempDays: number = 0;
    while (lunarYear < 2101 && offset > 0) {
      tempDays = DateUtil.lunarYearDays(lunarYear);
      if (offset < tempDays) {
        break;
      }
      offset -= tempDays;
      lunarYear++;
    }

    const leap: number = DateUtil.leapMonth(lunarYear);
    let isLeap: boolean = false;
    let leapDone: boolean = false;
    let lunarMonth: number = 1;
    for (let m: number = 1; m <= 12; m++) {
      if (leap > 0 && m === leap + 1 && !isLeap && !leapDone) {
        m--;
        isLeap = true;
        tempDays = DateUtil.leapDays(lunarYear);
      } else {
        tempDays = DateUtil.monthDays(lunarYear, m);
      }

      if (offset < tempDays) {
        lunarMonth = m;
        break;
      }
      offset -= tempDays;

      if (isLeap && m === leap) {
        isLeap = false;
        leapDone = true;
      }
    }

    const lunarDay: number = offset + 1;
    const stemIdx: number = (lunarYear - 4) % 10;
    const branchIdx: number = (lunarYear - 4) % 12;
    const safeStem: number = stemIdx < 0 ? stemIdx + 10 : stemIdx;
    const safeBranch: number = branchIdx < 0 ? branchIdx + 12 : branchIdx;

    result.lunarYear = lunarYear;
    result.lunarMonth = lunarMonth;
    result.lunarDay = lunarDay;
    result.isLeap = isLeap;
    result.ganZhiYear = `${DateUtil.HEAVENLY_STEMS[safeStem]}${DateUtil.EARTHLY_BRANCHES[safeBranch]}年`;
    result.zodiac = DateUtil.ZODIACS[safeBranch];
    result.monthText = `${isLeap ? '闰' : ''}${DateUtil.LUNAR_MONTHS[lunarMonth]}`;
    result.dayText = DateUtil.LUNAR_DAYS[lunarDay] ?? '';
    result.festival = DateUtil.lunarFestival(lunarMonth, lunarDay, isLeap);
    result.shortText = `${result.monthText}${result.dayText}`;
    result.fullText = result.festival.length > 0
      ? `${result.ganZhiYear} ${result.shortText}·${result.festival}`
      : `${result.ganZhiYear} ${result.shortText}`;
    return result;
  }

  static toLunarText(dateStr: string): string {
    return DateUtil.solarToLunar(dateStr).shortText;
  }
}
