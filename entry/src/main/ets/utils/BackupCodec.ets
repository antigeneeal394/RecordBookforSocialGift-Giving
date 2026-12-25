import { AppConstants, GiftDirection, ReminderStatus, RepayStatus } from '../constants/AppConstants';
import { Contact } from '../model/Contact';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import { BackupPayload } from '../model/SettingsModel';
import { DateUtil } from './DateUtil';

export class CsvParseResult {
  records: GiftRecord[] = [];
  bookTitles: Map<string, string> = new Map<string, string>();
  skippedRows: number = 0;
}

/**
 * JSON 全量备份与 RFC 4180 CSV（含 UTF-8 BOM 防 Excel 乱码）编解码器
 * 严格遵循 ArkTS 静态类型边界收口规范（零 any / unknown），兼容新旧 schemaVersion 前后向解析
 */
export class BackupCodec {
  private static readonly UTF8_BOM: string = '\uFEFF';
  private static readonly CSV_HEADER: string = '日期,农历,类型,姓名,关系,事由,金额,礼簿名称,还礼状态,备注';

  static encodeBackupJson(payload: BackupPayload): string {
    return JSON.stringify(payload, null, 2);
  }

  static decodeBackupJson(rawText: string): BackupPayload {
    const trimmed: string = rawText.replace(/^\uFEFF/, '').trim();
    if (trimmed.length === 0) {
      throw new Error('备份文件内容为空');
    }
    let parsed: Object | null = null;
    try {
      parsed = JSON.parse(trimmed) as Object | null;
    } catch (_parseErr) {
      throw new Error('备份文件 JSON 格式无效，无法解析');
    }
    if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
      throw new Error('备份文件不是有效的 JSON 对象');
    }

    const root: Record<string, Object | null> = parsed as Record<string, Object | null>;
    const result: BackupPayload = new BackupPayload();
    result.schemaVersion = BackupCodec.readNumber(root['schemaVersion'], AppConstants.BACKUP_SCHEMA_VERSION);
    result.appName = BackupCodec.readString(root['appName'], '礼记·人情簿');
    result.exportedAt = BackupCodec.readString(root['exportedAt'], '');

    const rawBooks: Object | null | undefined = root['books'];
    if (Array.isArray(rawBooks)) {
      const bookItems: (Object | null)[] = rawBooks as (Object | null)[];
      for (let i: number = 0; i < bookItems.length; i++) {
        const book: GiftBook | null = BackupCodec.parseBook(bookItems[i]);
        if (book !== null) {
          result.books.push(book);
        }
      }
    }

    const rawContacts: Object | null | undefined = root['contacts'];
    if (Array.isArray(rawContacts)) {
      const contactItems: (Object | null)[] = rawContacts as (Object | null)[];
      for (let i: number = 0; i < contactItems.length; i++) {
        const contact: Contact | null = BackupCodec.parseContact(contactItems[i]);
        if (contact !== null) {
          result.contacts.push(contact);
        }
      }
    }

    const rawRecords: Object | null | undefined = root['records'];
    if (Array.isArray(rawRecords)) {
      const recordItems: (Object | null)[] = rawRecords as (Object | null)[];
      for (let i: number = 0; i < recordItems.length; i++) {
        const record: GiftRecord | null = BackupCodec.parseRecord(recordItems[i]);
        if (record !== null) {
          result.records.push(record);
        }
      }
    }

    const rawReminders: Object | null | undefined = root['reminders'];
    if (Array.isArray(rawReminders)) {
      const reminderItems: (Object | null)[] = rawReminders as (Object | null)[];
      for (let i: number = 0; i < reminderItems.length; i++) {
        const reminder: ReminderEvent | null = BackupCodec.parseReminder(reminderItems[i]);
        if (reminder !== null) {
          result.reminders.push(reminder);
        }
      }
    }

    return result;
  }

  static encodeRecordsToCsv(records: GiftRecord[], books: GiftBook[]): string {
    const bookTitleMap: Map<string, string> = new Map<string, string>();
    for (let i: number = 0; i < books.length; i++) {
      bookTitleMap.set(books[i].id, books[i].title);
    }

    const lines: string[] = [BackupCodec.CSV_HEADER];
    for (let i: number = 0; i < records.length; i++) {
      const r: GiftRecord = records[i];
      const directionLabel: string = r.direction === GiftDirection.RECEIVE ? '收礼' : '随礼';
      const bookTitle: string = r.bookId.length > 0 ? (bookTitleMap.get(r.bookId) ?? '') : '';
      const repayLabel: string = BackupCodec.repayStatusToLabel(r.repayStatus);
      const cols: string[] = [
        BackupCodec.csvEscape(r.eventDate),
        BackupCodec.csvEscape(r.lunarDate),
        BackupCodec.csvEscape(directionLabel),
        BackupCodec.csvEscape(r.contactName),
        BackupCodec.csvEscape(r.relationGroup),
        BackupCodec.csvEscape(r.category),
        BackupCodec.csvEscape(r.amount.toString()),
        BackupCodec.csvEscape(bookTitle),
        BackupCodec.csvEscape(repayLabel),
        BackupCodec.csvEscape(r.note)
      ];
      lines.push(cols.join(','));
    }
    return BackupCodec.UTF8_BOM + lines.join('\r\n');
  }

  static parseRecordsFromCsv(csvText: string): CsvParseResult {
    const res: CsvParseResult = new CsvParseResult();
    const cleanText: string = csvText.replace(/^\uFEFF/, '');
    const rows: string[][] = BackupCodec.parseCsvRows(cleanText);
    if (rows.length <= 1) {
      return res;
    }
    const now: number = Date.now();
    for (let i: number = 1; i < rows.length; i++) {
      const cols: string[] = rows[i];
      if (cols.length < 7) {
        res.skippedRows++;
        continue;
      }
      const dateStr: string = cols[0].trim();
      const lunarStr: string = cols[1].trim();
      const typeStr: string = cols[2].trim();
      const contactName: string = cols[3].trim();
      const relation: string = cols[4].trim();
      const category: string = cols[5].trim();
      const amountVal: number = BackupCodec.parseAmountStrict(cols[6]);
      const bookTitle: string = cols.length > 7 ? cols[7].trim() : '';
      const repayStr: string = cols.length > 8 ? cols[8].trim() : '';
      const noteStr: string = cols.length > 9 ? cols[9].trim() : '';

      if (contactName.length === 0 || amountVal <= 0) {
        res.skippedRows++;
        continue;
      }

      const hasValidDate: boolean = DateUtil.isValidDateString(dateStr);
      const validDate: string = hasValidDate ? dateStr.trim() : DateUtil.todayStr();
      const rec: GiftRecord = new GiftRecord();
      rec.id = DateUtil.generateId('rec');
      rec.eventDate = validDate;
      rec.lunarDate = (hasValidDate && lunarStr.length > 0) ? lunarStr : DateUtil.toLunarText(validDate);
      rec.direction = (typeStr === '收礼' || typeStr === 'RECEIVE' || typeStr === '收入')
        ? GiftDirection.RECEIVE
        : GiftDirection.GIVE;
      rec.contactName = contactName;
      rec.relationGroup = relation.length > 0 ? relation : '朋友';
      rec.category = category.length > 0 ? category : '其他';
      rec.amount = amountVal;
      rec.repayStatus = BackupCodec.labelToRepayStatus(repayStr);
      rec.note = noteStr;
      rec.createdAt = now + i;
      rec.updatedAt = now + i;
      res.records.push(rec);
      if (bookTitle.length > 0) {
        res.bookTitles.set(rec.id, bookTitle);
      }
    }
    return res;
  }

  private static parseAmountStrict(raw: string): number {
    const cleaned: string = raw.trim().replace(/,/g, '');
    const numericRegex: RegExp = /^\d+(?:\.\d+)?$/;
    if (!numericRegex.test(cleaned)) {
      return 0;
    }
    const parsed: number = Number.parseFloat(cleaned);
    if (!Number.isFinite(parsed) || parsed <= 0) {
      return 0;
    }
    const rounded: number = Math.round(parsed * 100) / 100;
    if (rounded < 0.01 || rounded >= 1000000000000) {
      return 0;
    }
    return rounded;
  }

  private static csvEscape(field: string): string {
    if (field.includes(',') || field.includes('"') || field.includes('\n') || field.includes('\r')) {
      const escaped: string = field.split('"').join('""');
      return `"${escaped}"`;
    }
    return field;
  }

  private static parseCsvRows(text: string): string[][] {
    const rows: string[][] = [];
    let currentRow: string[] = [];
    let currentField: string = '';
    let inQuotes: boolean = false;

    for (let i: number = 0; i < text.length; i++) {
      const ch: string = text.charAt(i);
      if (inQuotes) {
        if (ch === '"') {
          if (i + 1 < text.length && text.charAt(i + 1) === '"') {
            currentField += '"';
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentField += ch;
        }
      } else {
        if (ch === '"') {
          inQuotes = true;
        } else if (ch === ',') {
          currentRow.push(currentField);
          currentField = '';
        } else if (ch === '\r' || ch === '\n') {
          if (ch === '\r' && i + 1 < text.length && text.charAt(i + 1) === '\n') {
            i++;
          }
          currentRow.push(currentField);
          if (currentRow.length > 1 || currentField.trim().length > 0) {
            rows.push(currentRow);
          }
          currentRow = [];
          currentField = '';
        } else {
          currentField += ch;
        }
      }
    }

    if (currentField.trim().length > 0 || currentRow.length > 0) {
      currentRow.push(currentField);
      rows.push(currentRow);
    }
    return rows;
  }

  private static repayStatusToLabel(status: RepayStatus): string {
    if (status === RepayStatus.PENDING) {
      return '待还礼';
    }
    if (status === RepayStatus.REPAID) {
      return '已还礼';
    }
    return '无';
  }

  private static labelToRepayStatus(label: string): RepayStatus {
    if (label === '待还礼' || label === 'PENDING') {
      return RepayStatus.PENDING;
    }
    if (label === '已还礼' || label === 'REPAID') {
      return RepayStatus.REPAID;
    }
    return RepayStatus.NONE;
  }

  private static readString(val: Object | null | undefined, fallback: string): string {
    if (typeof val === 'string') {
      return val;
    }
    return fallback;
  }

  private static readNumber(val: Object | null | undefined, fallback: number): number {
    if (typeof val === 'number' && Number.isFinite(val)) {
      return val;
    }
    if (typeof val === 'string') {
      const parsed: number = Number.parseFloat(val);
      if (Number.isFinite(parsed)) {
        return parsed;
      }
    }
    return fallback;
  }

  private static readBoolean(val: Object | null | undefined, fallback: boolean): boolean {
    if (typeof val === 'boolean') {
      return val;
    }
    if (typeof val === 'number') {
      return val !== 0;
    }
    return fallback;
  }

  private static parseBook(raw: Object | null): GiftBook | null {
    if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
      return null;
    }
    const obj: Record<string, Object | null> = raw as Record<string, Object | null>;
    const title: string = BackupCodec.readString(obj['title'], '').trim();
    if (title.length === 0) {
      return null;
    }
    const book: GiftBook = new GiftBook();
    const rawId: string = BackupCodec.readString(obj['id'], '').trim();
    book.id = rawId.length > 0 ? rawId : DateUtil.generateId('book');
    book.title = title;
    book.category = BackupCodec.readString(obj['category'], '婚礼');
    const eventDate: string = BackupCodec.readString(obj['eventDate'], DateUtil.todayStr()).trim();
    book.eventDate = DateUtil.isValidDateString(eventDate) ? eventDate : DateUtil.todayStr();
    const lunar: string = BackupCodec.readString(obj['lunarDate'], '');
    book.lunarDate = (DateUtil.isValidDateString(eventDate) && lunar.length > 0)
      ? lunar
      : DateUtil.toLunarText(book.eventDate);
    const rawColor: string = BackupCodec.readString(obj['coverColor'], '#B82925').trim();
    book.coverColor = rawColor.length > 0 ? rawColor : '#B82925';
    book.note = BackupCodec.readString(obj['note'], '');
    book.isArchived = BackupCodec.readBoolean(obj['isArchived'], false);
    const now: number = Date.now();
    book.createdAt = BackupCodec.readNumber(obj['createdAt'], now);
    book.updatedAt = BackupCodec.readNumber(obj['updatedAt'], now);
    return book;
  }

  private static parseContact(raw: Object | null): Contact | null {
    if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
      return null;
    }
    const obj: Record<string, Object | null> = raw as Record<string, Object | null>;
    const name: string = BackupCodec.readString(obj['name'], '').trim();
    if (name.length === 0) {
      return null;
    }
    const contact: Contact = new Contact();
    const rawId: string = BackupCodec.readString(obj['id'], '').trim();
    contact.id = rawId.length > 0 ? rawId : DateUtil.generateId('ct');
    contact.name = name;
    contact.relationGroup = BackupCodec.readString(obj['relationGroup'], '朋友');
    contact.phone = BackupCodec.readString(obj['phone'], '');
    contact.note = BackupCodec.readString(obj['note'], '');
    const now: number = Date.now();
    contact.createdAt = BackupCodec.readNumber(obj['createdAt'], now);
    contact.updatedAt = BackupCodec.readNumber(obj['updatedAt'], now);
    return contact;
  }

  private static parseRecord(raw: Object | null): GiftRecord | null {
    if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
      return null;
    }
    const obj: Record<string, Object | null> = raw as Record<string, Object | null>;
    const contactName: string = BackupCodec.readString(obj['contactName'], '').trim();
    const rawAmount: number = BackupCodec.readNumber(obj['amount'], 0);
    const amount: number = Number.isFinite(rawAmount) ? Math.round(rawAmount * 100) / 100 : 0;
    if (contactName.length === 0 || amount < 0.01 || amount >= 1000000000000) {
      return null;
    }
    const record: GiftRecord = new GiftRecord();
    const rawId: string = BackupCodec.readString(obj['id'], '').trim();
    record.id = rawId.length > 0 ? rawId : DateUtil.generateId('rec');
    const dirRaw: string = BackupCodec.readString(obj['direction'], 'GIVE');
    record.direction = dirRaw === 'RECEIVE' ? GiftDirection.RECEIVE : GiftDirection.GIVE;
    record.bookId = BackupCodec.readString(obj['bookId'], '');
    record.contactId = BackupCodec.readString(obj['contactId'], '');
    record.contactName = contactName;
    record.relationGroup = BackupCodec.readString(obj['relationGroup'], '朋友');
    record.category = BackupCodec.readString(obj['category'], '其他');
    record.amount = amount;
    const eventDate: string = BackupCodec.readString(obj['eventDate'], DateUtil.todayStr()).trim();
    record.eventDate = DateUtil.isValidDateString(eventDate) ? eventDate : DateUtil.todayStr();
    const lunar: string = BackupCodec.readString(obj['lunarDate'], '');
    record.lunarDate = (DateUtil.isValidDateString(eventDate) && lunar.length > 0)
      ? lunar
      : DateUtil.toLunarText(record.eventDate);
    const repayRaw: string = BackupCodec.readString(obj['repayStatus'], 'NONE');
    record.repayStatus = BackupCodec.labelToRepayStatus(repayRaw);
    record.note = BackupCodec.readString(obj['note'], '');
    const now: number = Date.now();
    record.createdAt = BackupCodec.readNumber(obj['createdAt'], now);
    record.updatedAt = BackupCodec.readNumber(obj['updatedAt'], now);
    return record;
  }

  private static parseReminder(raw: Object | null): ReminderEvent | null {
    if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
      return null;
    }
    const obj: Record<string, Object | null> = raw as Record<string, Object | null>;
    const title: string = BackupCodec.readString(obj['title'], '').trim();
    if (title.length === 0) {
      return null;
    }
    const item: ReminderEvent = new ReminderEvent();
    const rawId: string = BackupCodec.readString(obj['id'], '').trim();
    item.id = rawId.length > 0 ? rawId : DateUtil.generateId('rem');
    item.title = title;
    item.contactName = BackupCodec.readString(obj['contactName'], '').trim();
    item.relationGroup = BackupCodec.readString(obj['relationGroup'], '朋友');
    item.category = BackupCodec.readString(obj['category'], '婚礼');
    const eventDate: string = BackupCodec.readString(obj['eventDate'], DateUtil.todayStr()).trim();
    item.eventDate = DateUtil.isValidDateString(eventDate) ? eventDate : DateUtil.todayStr();
    const lunar: string = BackupCodec.readString(obj['lunarDate'], '');
    item.lunarDate = (DateUtil.isValidDateString(eventDate) && lunar.length > 0)
      ? lunar
      : DateUtil.toLunarText(item.eventDate);
    const rawPlanned: number = BackupCodec.readNumber(obj['plannedAmount'], 0);
    const roundedPlanned: number = Number.isFinite(rawPlanned) ? Math.round(rawPlanned * 100) / 100 : 0;
    item.plannedAmount = (roundedPlanned >= 0.01 && roundedPlanned < 1000000000000) ? roundedPlanned : 0;
    item.advanceDays = Math.min(365, Math.max(0, Math.floor(BackupCodec.readNumber(obj['advanceDays'], 3))));
    item.systemReminderId = -1;
    const statusRaw: string = BackupCodec.readString(obj['status'], 'UPCOMING');
    if (statusRaw === 'DONE') {
      item.status = ReminderStatus.DONE;
    } else if (statusRaw === 'CANCELLED') {
      item.status = ReminderStatus.CANCELLED;
    } else {
      item.status = ReminderStatus.UPCOMING;
    }
    item.note = BackupCodec.readString(obj['note'], '');
    const now: number = Date.now();
    item.createdAt = BackupCodec.readNumber(obj['createdAt'], now);
    item.updatedAt = BackupCodec.readNumber(obj['updatedAt'], now);
    return item;
  }
}
