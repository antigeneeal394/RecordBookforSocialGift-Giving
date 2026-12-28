import { AppConstants, GiftDirection, RepayStatus } from '../constants/AppConstants';
import { GiftRecord } from '../model/GiftRecord';
import { DateUtil } from './DateUtil';

export class BatchParseSkipped {
  lineNumber: number = 0;
  rawLine: string = '';
  reason: string = '';

  constructor(lineNumber: number, rawLine: string, reason: string) {
    this.lineNumber = lineNumber;
    this.rawLine = rawLine;
    this.reason = reason;
  }
}

export class BatchParseResult {
  items: GiftRecord[] = [];
  skipped: BatchParseSkipped[] = [];
}

/**
 * 批量文本粘贴录礼解析器（纯本地离线解析，支持空格/逗号/顿号/制表符/冒号分隔及“张三600”紧凑写法）
 */
export class GiftTextParser {
  static readonly MAX_BATCH_LINES: number = 500;

  static parseBatchText(
    rawText: string,
    defaultDirection: GiftDirection,
    defaultRelation: string,
    defaultCategory: string,
    defaultDate: string,
    defaultBookId: string = ''
  ): BatchParseResult {
    const result: BatchParseResult = new BatchParseResult();
    if (rawText.trim().length === 0) {
      return result;
    }
    const safeDate: string = DateUtil.isValidDateString(defaultDate) ? defaultDate : DateUtil.todayStr();
    const safeLunar: string = DateUtil.toLunarText(safeDate);
    const safeRelation: string = AppConstants.RELATION_GROUPS.includes(defaultRelation) ? defaultRelation : '朋友';
    const safeCategory: string = defaultCategory.trim().length > 0 ? defaultCategory.trim() : '婚礼';
    const safeBookId: string = defaultDirection === GiftDirection.RECEIVE ? defaultBookId : '';

    const lines: string[] = rawText.split(/\r?\n/);
    let nonEmptyCount: number = 0;

    for (let i: number = 0; i < lines.length; i++) {
      const rawLine: string = lines[i];
      const cleaned: string = rawLine.trim().replace(/^\s*(?:\d+[.、)）]|[-•·*])\s*/, '').trim();
      if (cleaned.length === 0) {
        continue;
      }
      nonEmptyCount += 1;
      if (nonEmptyCount > GiftTextParser.MAX_BATCH_LINES) {
        result.skipped.push(new BatchParseSkipped(i + 1, rawLine.trim(), `单次最多导入 ${GiftTextParser.MAX_BATCH_LINES} 笔`));
        continue;
      }

      const tokens: string[] = GiftTextParser.splitLine(cleaned);
      if (tokens.length < 2) {
        result.skipped.push(new BatchParseSkipped(i + 1, rawLine.trim(), '需包含“姓名 金额”'));
        continue;
      }

      const rawName: string = tokens[0].trim();
      const amountVal: number = GiftTextParser.parseAmountToken(tokens[1]);
      if (rawName.length === 0 || GiftTextParser.isPureNumeric(rawName)) {
        result.skipped.push(new BatchParseSkipped(i + 1, rawLine.trim(), '姓名无效'));
        continue;
      }
      if (amountVal <= 0) {
        result.skipped.push(new BatchParseSkipped(i + 1, rawLine.trim(), '金额无效（须为 0.01 以上数字）'));
        continue;
      }

      let relation: string = safeRelation;
      let category: string = safeCategory;
      const noteParts: string[] = [];
      let matchedRelation: boolean = false;
      let matchedCategory: boolean = false;

      for (let t: number = 2; t < tokens.length; t++) {
        const tok: string = tokens[t].trim();
        if (tok.length === 0) {
          continue;
        }
        if (!matchedRelation && AppConstants.RELATION_GROUPS.includes(tok)) {
          relation = tok;
          matchedRelation = true;
          continue;
        }
        if (!matchedCategory && GiftTextParser.isCategoryLabel(tok)) {
          category = tok;
          matchedCategory = true;
          continue;
        }
        noteParts.push(tok);
      }

      const rec: GiftRecord = new GiftRecord();
      rec.direction = defaultDirection;
      rec.bookId = safeBookId;
      rec.contactName = GiftTextParser.truncateSafe(rawName, 50);
      rec.relationGroup = relation;
      rec.category = category;
      rec.amount = amountVal;
      rec.eventDate = safeDate;
      rec.lunarDate = safeLunar;
      rec.repayStatus = RepayStatus.NONE;
      rec.note = GiftTextParser.truncateSafe(noteParts.join(' '), 300);
      result.items.push(rec);
    }

    return result;
  }

  private static splitLine(cleaned: string): string[] {
    const hasDelim: boolean = /[,，、\t;；:：=\s]/.test(cleaned);
    if (!hasDelim) {
      // 支持“张三600”或“李四¥1000元”紧凑写法
      const compactMatch: RegExpExecArray | null =
        /^([^\d¥￥]+?)[¥￥]?(\d+(?:\.\d{1,2})?)[元块]?$/.exec(cleaned);
      if (compactMatch !== null) {
        return [compactMatch[1].trim(), compactMatch[2]];
      }
      return [cleaned];
    }
    // 逗号在千分位数字中（如 1,200）时保留数字完整性：先用制表符/中文逗号/顿号/分号/冒号/空白拆分
    const normalized: string = cleaned.replace(/(\d),(\d{3})(?!\d)/g, '$1$2');
    const rawTokens: string[] = normalized.split(/[,，、\t;；:：=\s]+/);
    const output: string[] = [];
    for (let i: number = 0; i < rawTokens.length; i++) {
      const item: string = rawTokens[i].trim();
      if (item.length > 0) {
        output.push(item);
      }
    }
    return output;
  }

  private static parseAmountToken(raw: string): number {
    const cleaned: string = raw.trim().replace(/[¥￥,，元块]/g, '').trim();
    const numericRegex: RegExp = /^\d+(?:\.\d+)?$/;
    if (!numericRegex.test(cleaned)) {
      return 0;
    }
    const num: number = Number.parseFloat(cleaned);
    if (!Number.isFinite(num) || num <= 0) {
      return 0;
    }
    const rounded: number = Math.round(num * 100) / 100;
    return rounded >= 0.01 && rounded < 1000000000000 ? rounded : 0;
  }

  private static isPureNumeric(text: string): boolean {
    return /^[¥￥]?\d+(?:[.,]\d+)*元?$/.test(text.trim());
  }

  private static isCategoryLabel(token: string): boolean {
    for (let i: number = 0; i < AppConstants.CATEGORIES.length; i++) {
      if (AppConstants.CATEGORIES[i].label === token) {
        return true;
      }
    }
    return false;
  }

  private static truncateSafe(text: string, maxLen: number): string {
    if (text.length <= maxLen) {
      return text;
    }
    const lastCode: number = text.charCodeAt(maxLen - 1);
    const cut: number = (lastCode >= 0xd800 && lastCode <= 0xdbff) ? maxLen - 1 : maxLen;
    return text.slice(0, cut).trim();
  }
}
