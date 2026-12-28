import { GiftDirection } from '../constants/AppConstants';
import { GiftRecord } from '../model/GiftRecord';

/**
 * 金额格式化、隐私脱敏与传统礼簿中文大写金额转换工具
 */
export class FormatUtil {
  private static readonly CN_DIGITS: string[] = ['零', '壹', '贰', '叁', '肆', '伍', '陆', '柒', '捌', '玖'];
  private static readonly CN_INT_UNITS: string[] = ['', '拾', '佰', '仟'];
  private static readonly CN_SECTION_UNITS: string[] = ['', '万', '亿', '兆'];

  static formatAmount(amount: number, masked: boolean = false): string {
    if (masked) {
      return '¥ ****';
    }
    const safeVal: number = Number.isFinite(amount) ? amount : 0;
    const absVal: number = Math.abs(safeVal);
    const rounded: number = Math.round(absVal * 100) / 100;
    const isNeg: boolean = safeVal < 0 && rounded > 0;
    const hasDecimal: boolean = Math.abs(rounded - Math.round(rounded)) > 0.001;
    const fixed: string = hasDecimal ? rounded.toFixed(2) : Math.round(rounded).toString();
    const formatted: string = FormatUtil.addThousandsSeparator(fixed);
    return isNeg ? `-¥${formatted}` : `¥${formatted}`;
  }

  static formatSignedAmount(amount: number, direction: GiftDirection, masked: boolean = false): string {
    if (masked) {
      return direction === GiftDirection.RECEIVE ? '+¥ ****' : '-¥ ****';
    }
    const base: string = FormatUtil.formatAmount(Math.abs(amount), false);
    return direction === GiftDirection.RECEIVE ? `+${base}` : `-${base}`;
  }

  static formatNetBalance(net: number, masked: boolean = false): string {
    if (masked) {
      return '¥ ****';
    }
    if (net > 0) {
      return `+${FormatUtil.formatAmount(net, false)}`;
    }
    return FormatUtil.formatAmount(net, false);
  }

  static formatPercent(ratio: number): string {
    const clamped: number = Math.max(0, Math.min(1, Number.isFinite(ratio) ? ratio : 0));
    return `${(clamped * 100).toFixed(1)}%`;
  }

  private static addThousandsSeparator(numStr: string): string {
    const parts: string[] = numStr.split('.');
    const intPart: string = parts[0];
    let result: string = '';
    let count: number = 0;
    for (let i: number = intPart.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 === 0) {
        result = ',' + result;
      }
      result = intPart.charAt(i) + result;
      count++;
    }
    if (parts.length > 1) {
      return `${result}.${parts[1]}`;
    }
    return result;
  }

  /**
   * 传统礼簿大写金额（如：600 -> 陆佰元整，1288.5 -> 壹仟贰佰捌拾捌元伍角）
   */
  static toChineseCapitalAmount(amount: number): string {
    if (!Number.isFinite(amount) || amount <= 0) {
      return '零元整';
    }
    if (amount >= 1000000000000) {
      return '金额过大';
    }
    const totalCents: number = Math.round(amount * 100);
    const yuan: number = Math.floor(totalCents / 100);
    const jiao: number = Math.floor((totalCents % 100) / 10);
    const fen: number = totalCents % 10;

    let intStr: string = '';
    if (yuan === 0) {
      intStr = '零';
    } else {
      let remaining: number = yuan;
      let sectionIndex: number = 0;
      let lowHasGap: boolean = false;
      while (remaining > 0) {
        const section: number = remaining % 10000;
        if (section === 0) {
          if (intStr.length > 0) {
            lowHasGap = true;
          }
        } else {
          const secStr: string = FormatUtil.convertSection(section);
          if (intStr.length > 0 && (lowHasGap || section % 10 === 0) && !intStr.startsWith('零')) {
            intStr = '零' + intStr;
          }
          intStr = secStr + FormatUtil.CN_SECTION_UNITS[sectionIndex] + intStr;
          lowHasGap = section < 1000;
        }
        remaining = Math.floor(remaining / 10000);
        sectionIndex++;
      }
    }

    let result: string = yuan > 0 ? `${intStr}元` : '';
    if (jiao === 0 && fen === 0) {
      return `${intStr}元整`;
    }
    if (jiao > 0) {
      result += `${FormatUtil.CN_DIGITS[jiao]}角`;
    } else if (yuan > 0) {
      result += '零';
    }
    if (fen > 0) {
      result += `${FormatUtil.CN_DIGITS[fen]}分`;
    }
    return result;
  }

  private static convertSection(section: number): string {
    let result: string = '';
    let zeroFlag: boolean = false;
    let temp: number = section;
    for (let i: number = 0; i < 4 && temp > 0; i++) {
      const digit: number = temp % 10;
      if (digit === 0) {
        if (result.length > 0 && !zeroFlag) {
          zeroFlag = true;
          result = '零' + result;
        }
      } else {
        zeroFlag = false;
        result = FormatUtil.CN_DIGITS[digit] + FormatUtil.CN_INT_UNITS[i] + result;
      }
      temp = Math.floor(temp / 10);
    }
    return result;
  }

  static getAvatarChar(name: string): string {
    const trimmed: string = name.trim();
    if (trimmed.length === 0) {
      return '友';
    }
    const first: number = trimmed.charCodeAt(0);
    if (first >= 0xd800 && first <= 0xdbff && trimmed.length >= 2) {
      const second: number = trimmed.charCodeAt(1);
      if (second >= 0xdc00 && second <= 0xdfff) {
        return trimmed.slice(0, 2);
      }
    }
    return trimmed.charAt(0);
  }

  /**
   * 生成礼簿对账汇总纯文本（供系统剪贴板仅写入复制到微信核对，严格遵守金额脱敏开关）
   */
  static buildBookShareSummary(
    title: string,
    category: string,
    eventDate: string,
    lunarDate: string,
    records: GiftRecord[],
    masked: boolean
  ): string {
    const safeTitle: string = title.trim().length > 0 ? title.trim() : '收礼礼簿';
    let total: number = 0;
    let maxVal: number = 0;
    for (let i: number = 0; i < records.length; i++) {
      const amt: number = Number.isFinite(records[i].amount) ? records[i].amount : 0;
      total += amt;
      if (amt > maxVal) {
        maxVal = amt;
      }
    }
    const roundedTotal: number = Math.round(total * 100) / 100;
    const avgVal: number = records.length > 0 ? Math.round((total / records.length) * 100) / 100 : 0;

    const lines: string[] = [
      `《${safeTitle}》汇总（${category}）`,
      eventDate.length > 0 ? `日期：${eventDate}${lunarDate.length > 0 ? `（农历${lunarDate}）` : ''}` : '日期：未设置',
      `笔数：共 ${records.length} 笔`,
      masked
        ? `合计：¥ ****（金额已脱敏）`
        : `合计：${FormatUtil.formatAmount(roundedTotal, false)}（${FormatUtil.toChineseCapitalAmount(roundedTotal)}）`,
      `最高：${FormatUtil.formatAmount(maxVal, masked)} · 人均：${FormatUtil.formatAmount(avgVal, masked)}`
    ];

    if (records.length > 0) {
      lines.push('---');
      const maxRows: number = 100;
      const limit: number = records.length < maxRows ? records.length : maxRows;
      for (let i: number = 0; i < limit; i++) {
        const rec: GiftRecord = records[i];
        const noteSuffix: string = rec.note.trim().length > 0 ? ` · ${rec.note.trim()}` : '';
        lines.push(`${i + 1}. ${rec.contactName}  ${FormatUtil.formatAmount(rec.amount, masked)}（${rec.relationGroup}）${noteSuffix}`);
      }
      if (records.length > maxRows) {
        lines.push(`…其余 ${records.length - maxRows} 笔请在应用内导出 CSV 查看`);
      }
    }
    return lines.join('\n');
  }
}
