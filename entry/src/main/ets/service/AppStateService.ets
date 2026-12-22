import { common } from '@kit.AbilityKit';
import { AppConstants, GiftDirection, ReminderStatus, RepayStatus } from '../constants/AppConstants';
import { ContactDao } from '../database/ContactDao';
import { GiftBookDao } from '../database/GiftBookDao';
import { GiftRecordDao } from '../database/GiftRecordDao';
import { RdbHelper } from '../database/RdbHelper';
import { ReminderDao } from '../database/ReminderDao';
import { Contact } from '../model/Contact';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import { BackupImportSummary, BackupPayload, PrivacySettings } from '../model/SettingsModel';
import { BackupCodec, CsvParseResult } from '../utils/BackupCodec';
import { DateUtil } from '../utils/DateUtil';
import { Logger } from '../utils/Logger';
import { SafeFileUtil } from '../utils/SafeFileUtil';
import { PrivacyService } from './PrivacyService';
import { ReminderSyncService } from './ReminderSyncService';
import { WidgetSyncService } from './WidgetSyncService';

export const APP_STORAGE_DATA_VERSION: string = 'app_data_version';
export const APP_STORAGE_AMOUNT_MASKED: string = 'privacy_amount_masked';
export const APP_STORAGE_APP_LOCKED: string = 'privacy_app_locked';
export const APP_STORAGE_WIDGET_ROUTE: string = 'widget_pending_route';
export const APP_STORAGE_THEME_ID: string = 'app_theme_id';

/**
 * 全局人情账本状态与数据协调服务
 * 统一管理 SQLite 持久化、版本升级自动快照与自愈保护、事务化多表写入、亲友建档、隐私状态与卡片同步
 */
export class AppStateService {
  private static instance: AppStateService | null = null;
  private bookDao: GiftBookDao = new GiftBookDao();
  private contactDao: ContactDao = new ContactDao();
  private recordDao: GiftRecordDao = new GiftRecordDao();
  private reminderDao: ReminderDao = new ReminderDao();

  private books: GiftBook[] = [];
  private contacts: Contact[] = [];
  private records: GiftRecord[] = [];
  private reminders: ReminderEvent[] = [];
  private appFilesDir: string = '';
  private initialized: boolean = false;
  private dataVersion: number = 0;

  private constructor() {
  }

  static getInstance(): AppStateService {
    if (AppStateService.instance === null) {
      AppStateService.instance = new AppStateService();
    }
    return AppStateService.instance;
  }

  async init(context: common.Context): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.appFilesDir = this.resolveFilesDir(context);
    await RdbHelper.getInstance().init(context);
    await PrivacyService.getInstance().init(context);
    await this.reloadAllFromDb();

    const privacy: PrivacyService = PrivacyService.getInstance();
    const settings: PrivacySettings = privacy.getSettings();
    let totalEntities: number = this.countLoadedEntities();

    if (totalEntities > 0) {
      // 只要任意业务表已有真实数据，立即固化 sampleSeeded 标记，杜绝未来升级或清空后误注入示例数据
      if (!settings.sampleSeeded) {
        await privacy.setSampleSeeded(true);
      }
      if (settings.dataClearedByUser) {
        await privacy.setDataClearedByUser(false);
      }
    } else {
      // 仅在检测到真实版本更新且并非用户主动清空时，若主库意外为空才从升级安全快照自愈，避免误复活手动删除的数据
      const isAppVersionChanged: boolean =
        settings.lastAppVersionCode > 0 && settings.lastAppVersionCode !== AppConstants.APP_VERSION_CODE;
      if (isAppVersionChanged && settings.sampleSeeded && !settings.dataClearedByUser) {
        const healed: boolean = await this.trySelfHealFromLocalSafetyBackup();
        if (healed) {
          await this.reloadAllFromDb();
          totalEntities = this.countLoadedEntities();
          Logger.warn('AppStateService', `Self-healed ${totalEntities} entities after version upgrade`);
        }
      }
      // 仅限全新首次安装（从未写入且非主动清空）才注入体验示例数据
      if (!settings.sampleSeeded && !settings.dataClearedByUser && totalEntities === 0) {
        await this.seedSampleData();
        await privacy.setSampleSeeded(true);
        totalEntities = this.countLoadedEntities();
      }
    }

    // 检测到首次记录版本号或应用版本更新时，自动落盘一份本地原子安全快照 + RDB 备份
    if (settings.lastAppVersionCode !== AppConstants.APP_VERSION_CODE) {
      if (totalEntities > 0) {
        await this.writeLocalSafetySnapshot();
      }
      await privacy.recordAppVersion(AppConstants.APP_VERSION_CODE, AppConstants.APP_VERSION_NAME);
    }

    AppStorage.setOrCreate(APP_STORAGE_AMOUNT_MASKED, settings.amountMasked);
    AppStorage.setOrCreate(APP_STORAGE_APP_LOCKED, settings.appLockEnabled && settings.pinHash.length > 0);
    AppStorage.setOrCreate(APP_STORAGE_WIDGET_ROUTE, '');
    AppStorage.setOrCreate(APP_STORAGE_THEME_ID, settings.themeId.length > 0 ? settings.themeId : 'vermilion');
    this.bumpVersion();
    this.initialized = true;
    await this.syncWidgetsSilently();
    Logger.info('AppStateService', `Initialized with ${this.books.length} books, ${this.records.length} records`);
  }

  hasLocalSafetySnapshot(): boolean {
    const path: string = this.getAutoSnapshotPath();
    return path.length > 0 && SafeFileUtil.fileExists(path);
  }

  async reloadAllFromDb(): Promise<void> {
    this.books = await this.bookDao.queryAll();
    this.contacts = await this.contactDao.queryAll();
    this.records = await this.recordDao.queryAll();
    this.reminders = await this.reminderDao.queryAll();
  }

  getBooks(): GiftBook[] {
    return this.books.slice();
  }

  getBookById(id: string): GiftBook | null {
    for (let i: number = 0; i < this.books.length; i++) {
      if (this.books[i].id === id) {
        return this.books[i];
      }
    }
    return null;
  }

  getContacts(): Contact[] {
    return this.contacts.slice();
  }

  getContactById(id: string): Contact | null {
    for (let i: number = 0; i < this.contacts.length; i++) {
      if (this.contacts[i].id === id) {
        return this.contacts[i];
      }
    }
    return null;
  }

  getRecords(): GiftRecord[] {
    return this.records.slice();
  }

  getRecordById(id: string): GiftRecord | null {
    for (let i: number = 0; i < this.records.length; i++) {
      if (this.records[i].id === id) {
        return this.records[i];
      }
    }
    return null;
  }

  getReminders(): ReminderEvent[] {
    return this.reminders.slice();
  }

  getReminderById(id: string): ReminderEvent | null {
    for (let i: number = 0; i < this.reminders.length; i++) {
      if (this.reminders[i].id === id) {
        return this.reminders[i];
      }
    }
    return null;
  }

  async saveBook(book: GiftBook): Promise<GiftBook> {
    const now: number = Date.now();
    const entity: GiftBook = book.clone();
    if (entity.id.length === 0) {
      entity.id = DateUtil.generateId('book');
      entity.createdAt = now;
    } else if (entity.createdAt === 0) {
      entity.createdAt = now;
    }
    entity.updatedAt = now;
    if (entity.eventDate.length === 0) {
      entity.eventDate = DateUtil.todayStr();
    }
    entity.lunarDate = DateUtil.toLunarText(entity.eventDate);
    await this.bookDao.upsert(entity);
    await this.markUserHasData();
    await this.reloadAllFromDb();
    this.bumpVersion();
    return entity;
  }

  async deleteBook(bookId: string): Promise<void> {
    await RdbHelper.getInstance().runInTransaction(async (): Promise<void> => {
      await this.recordDao.detachBook(bookId);
      await this.bookDao.deleteById(bookId);
    });
    await this.reloadAllFromDb();
    this.bumpVersion();
    await this.syncWidgetsSilently();
  }

  async saveContact(contact: Contact): Promise<Contact> {
    const now: number = Date.now();
    const entity: Contact = contact.clone();
    entity.name = entity.name.trim();
    if (entity.id.length === 0) {
      entity.id = DateUtil.generateId('ct');
      entity.createdAt = now;
    } else if (entity.createdAt === 0) {
      entity.createdAt = now;
    }
    entity.updatedAt = now;
    await RdbHelper.getInstance().runInTransaction(async (): Promise<void> => {
      await this.contactDao.upsert(entity);
      await this.recordDao.syncContactMeta(entity.id, entity.name, entity.relationGroup);
    });
    await this.markUserHasData();
    await this.reloadAllFromDb();
    this.bumpVersion();
    return entity;
  }

  async deleteContact(contactId: string): Promise<void> {
    await RdbHelper.getInstance().runInTransaction(async (): Promise<void> => {
      await this.recordDao.detachContact(contactId);
      await this.contactDao.deleteById(contactId);
    });
    await this.reloadAllFromDb();
    this.bumpVersion();
  }

  async ensureContact(name: string, relationGroup: string): Promise<Contact> {
    const cleanName: string = name.trim();
    const existing: Contact | null = await this.contactDao.findByName(cleanName);
    if (existing !== null) {
      if (relationGroup.length > 0 && existing.relationGroup !== relationGroup) {
        existing.relationGroup = relationGroup;
        existing.updatedAt = Date.now();
        await this.contactDao.upsert(existing);
      }
      return existing;
    }
    const now: number = Date.now();
    const created: Contact = new Contact();
    created.id = DateUtil.generateId('ct');
    created.name = cleanName;
    created.relationGroup = relationGroup.length > 0 ? relationGroup : '朋友';
    created.createdAt = now;
    created.updatedAt = now;
    await this.contactDao.upsert(created);
    return created;
  }

  async saveRecord(record: GiftRecord): Promise<GiftRecord> {
    const now: number = Date.now();
    const entity: GiftRecord = record.clone();
    entity.contactName = entity.contactName.trim();
    if (entity.id.length === 0) {
      entity.id = DateUtil.generateId('rec');
      entity.createdAt = now;
    } else if (entity.createdAt === 0) {
      entity.createdAt = now;
    }
    entity.updatedAt = now;
    if (entity.eventDate.length === 0) {
      entity.eventDate = DateUtil.todayStr();
    }
    entity.lunarDate = DateUtil.toLunarText(entity.eventDate);
    entity.amount = Math.round(entity.amount * 100) / 100;

    await RdbHelper.getInstance().runInTransaction(async (): Promise<void> => {
      // 自动匹配或创建亲友档案（编辑记录更改亲友姓名时同步重绑正确亲友，防张冠李戴与悬空 contactId）
      const existingContact: Contact | null = entity.contactId.length > 0 ? this.getContactById(entity.contactId) : null;
      const contactMatches: boolean = existingContact !== null && existingContact.name === entity.contactName;
      if (!contactMatches && entity.contactName.length > 0) {
        const linked: Contact = await this.ensureContact(entity.contactName, entity.relationGroup);
        entity.contactId = linked.id;
      }
      await this.recordDao.upsert(entity);
    });
    await this.markUserHasData();
    await this.reloadAllFromDb();
    this.bumpVersion();
    await this.syncWidgetsSilently();
    return entity;
  }

  async toggleRepayStatus(recordId: string): Promise<RepayStatus> {
    const current: GiftRecord | null = this.getRecordById(recordId);
    if (current === null) {
      return RepayStatus.NONE;
    }
    let nextStatus: RepayStatus = RepayStatus.PENDING;
    if (current.repayStatus === RepayStatus.PENDING) {
      nextStatus = RepayStatus.REPAID;
    } else if (current.repayStatus === RepayStatus.REPAID) {
      nextStatus = RepayStatus.NONE;
    } else {
      nextStatus = RepayStatus.PENDING;
    }
    await this.recordDao.updateRepayStatus(recordId, nextStatus);
    await this.reloadAllFromDb();
    this.bumpVersion();
    await this.syncWidgetsSilently();
    return nextStatus;
  }

  async deleteRecord(recordId: string): Promise<void> {
    await this.recordDao.deleteById(recordId);
    await this.reloadAllFromDb();
    this.bumpVersion();
    await this.syncWidgetsSilently();
  }

  async saveReminder(
    event: ReminderEvent,
    abilityContext?: common.UIAbilityContext
  ): Promise<ReminderEvent> {
    const now: number = Date.now();
    const entity: ReminderEvent = event.clone();
    entity.title = entity.title.trim();
    entity.contactName = entity.contactName.trim();
    if (entity.id.length === 0) {
      entity.id = DateUtil.generateId('rem');
      entity.createdAt = now;
    } else if (entity.createdAt === 0) {
      entity.createdAt = now;
    }
    entity.updatedAt = now;
    if (entity.eventDate.length === 0) {
      entity.eventDate = DateUtil.todayStr();
    }
    entity.lunarDate = DateUtil.toLunarText(entity.eventDate);

    const sysId: number = await ReminderSyncService.scheduleSystemReminder(entity, abilityContext);
    entity.systemReminderId = sysId;

    await this.reminderDao.upsert(entity);
    await this.markUserHasData();
    await this.reloadAllFromDb();
    this.bumpVersion();
    await this.syncWidgetsSilently();
    return entity;
  }

  async markReminderDone(reminderId: string): Promise<void> {
    const item: ReminderEvent | null = this.getReminderById(reminderId);
    if (item !== null && item.systemReminderId >= 0) {
      await ReminderSyncService.cancelSystemReminder(item.systemReminderId);
      await this.reminderDao.updateSystemReminderId(reminderId, -1);
    }
    await this.reminderDao.updateStatus(reminderId, ReminderStatus.DONE);
    await this.reloadAllFromDb();
    this.bumpVersion();
    await this.syncWidgetsSilently();
  }

  async convertReminderToRecord(reminderId: string, actualAmount?: number): Promise<GiftRecord | null> {
    const item: ReminderEvent | null = this.getReminderById(reminderId);
    if (item === null) {
      return null;
    }
    const rec: GiftRecord = new GiftRecord();
    rec.direction = GiftDirection.GIVE;
    rec.contactName = item.contactName.length > 0 ? item.contactName : item.title;
    rec.relationGroup = item.relationGroup;
    rec.category = item.category;
    rec.amount = actualAmount !== undefined && actualAmount > 0
      ? actualAmount
      : (item.plannedAmount > 0 ? item.plannedAmount : 500);
    rec.eventDate = item.eventDate;
    rec.repayStatus = RepayStatus.NONE;
    rec.note = item.note.length > 0 ? `${item.title} · ${item.note}` : item.title;
    const saved: GiftRecord = await this.saveRecord(rec);
    await this.markReminderDone(reminderId);
    return saved;
  }

  async deleteReminder(reminderId: string): Promise<void> {
    const item: ReminderEvent | null = this.getReminderById(reminderId);
    if (item !== null && item.systemReminderId >= 0) {
      await ReminderSyncService.cancelSystemReminder(item.systemReminderId);
    }
    await this.reminderDao.deleteById(reminderId);
    await this.reloadAllFromDb();
    this.bumpVersion();
    await this.syncWidgetsSilently();
  }

  async setAmountMasked(masked: boolean): Promise<void> {
    await PrivacyService.getInstance().setAmountMasked(masked);
    AppStorage.setOrCreate(APP_STORAGE_AMOUNT_MASKED, masked);
    this.bumpVersion();
    await this.syncWidgetsSilently();
  }

  async setThemeId(themeId: string): Promise<void> {
    await PrivacyService.getInstance().setThemeId(themeId);
    AppStorage.setOrCreate(APP_STORAGE_THEME_ID, themeId);
  }

  buildBackupPayload(): BackupPayload {
    const payload: BackupPayload = new BackupPayload();
    payload.schemaVersion = AppConstants.BACKUP_SCHEMA_VERSION;
    payload.appName = '礼记·人情簿';
    payload.exportedAt = DateUtil.formatTimestampNow();
    payload.books = this.getBooks();
    payload.contacts = this.getContacts();
    payload.records = this.getRecords();
    payload.reminders = this.getReminders();
    return payload;
  }

  async importJsonBackup(rawJson: string, replaceExisting: boolean): Promise<BackupImportSummary> {
    const payload: BackupPayload = BackupCodec.decodeBackupJson(rawJson);
    const summary: BackupImportSummary = new BackupImportSummary();
    const oldReminderIds: number[] = [];
    if (replaceExisting) {
      for (let i: number = 0; i < this.reminders.length; i++) {
        if (this.reminders[i].systemReminderId >= 0) {
          oldReminderIds.push(this.reminders[i].systemReminderId);
        }
      }
      // 覆盖恢复前自动留存一份数据库备份，防止意外覆盖或中途断电丢数
      await RdbHelper.getInstance().backupDatabase(AppConstants.PRE_UPGRADE_RDB_BACKUP_NAME);
    }

    await RdbHelper.getInstance().runInTransaction(async (): Promise<void> => {
      if (replaceExisting) {
        await this.recordDao.clearAll();
        await this.bookDao.clearAll();
        await this.contactDao.clearAll();
        await this.reminderDao.clearAll();
      }
      for (let i: number = 0; i < payload.books.length; i++) {
        await this.bookDao.upsert(payload.books[i]);
        summary.booksCount++;
      }
      for (let i: number = 0; i < payload.contacts.length; i++) {
        await this.contactDao.upsert(payload.contacts[i]);
        summary.contactsCount++;
      }
      for (let i: number = 0; i < payload.records.length; i++) {
        const rec: GiftRecord = payload.records[i];
        if (rec.contactId.length === 0 && rec.contactName.length > 0) {
          const linked: Contact = await this.ensureContact(rec.contactName, rec.relationGroup);
          rec.contactId = linked.id;
        }
        await this.recordDao.upsert(rec);
        summary.recordsCount++;
      }
      for (let i: number = 0; i < payload.reminders.length; i++) {
        await this.reminderDao.upsert(payload.reminders[i]);
        summary.remindersCount++;
      }
    });

    for (let i: number = 0; i < oldReminderIds.length; i++) {
      await ReminderSyncService.cancelSystemReminder(oldReminderIds[i]);
    }
    await this.markUserHasData();
    await this.reloadAllFromDb();
    await this.writeLocalSafetySnapshot();
    this.bumpVersion();
    await this.syncWidgetsSilently();
    return summary;
  }

  async importCsvRecords(csvText: string): Promise<BackupImportSummary> {
    const parsed: CsvParseResult = BackupCodec.parseRecordsFromCsv(csvText);
    const summary: BackupImportSummary = new BackupImportSummary();
    summary.skippedCount = parsed.skippedRows;

    const bookTitleToId: Map<string, string> = new Map<string, string>();
    for (let i: number = 0; i < this.books.length; i++) {
      bookTitleToId.set(this.books[i].title, this.books[i].id);
    }

    const now: number = Date.now();
    await RdbHelper.getInstance().runInTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < parsed.records.length; i++) {
        const rec: GiftRecord = parsed.records[i];
        const linked: Contact = await this.ensureContact(rec.contactName, rec.relationGroup);
        rec.contactId = linked.id;

        const bookTitle: string = parsed.bookTitles.get(rec.id) ?? '';
        if (bookTitle.length > 0 && rec.direction === GiftDirection.RECEIVE) {
          let matchedBookId: string | undefined = bookTitleToId.get(bookTitle);
          if (matchedBookId === undefined) {
            const newBook: GiftBook = new GiftBook();
            newBook.id = DateUtil.generateId('book');
            newBook.title = bookTitle;
            newBook.category = rec.category;
            newBook.eventDate = rec.eventDate;
            newBook.lunarDate = rec.lunarDate;
            newBook.coverColor = '#B82925';
            newBook.createdAt = now + i;
            newBook.updatedAt = now + i;
            await this.bookDao.upsert(newBook);
            bookTitleToId.set(bookTitle, newBook.id);
            matchedBookId = newBook.id;
            summary.booksCount++;
          }
          rec.bookId = matchedBookId;
        }

        await this.recordDao.upsert(rec);
        summary.recordsCount++;
      }
    });
    if (summary.recordsCount > 0 || summary.booksCount > 0) {
      await this.markUserHasData();
    }
    await this.reloadAllFromDb();
    this.bumpVersion();
    await this.syncWidgetsSilently();
    return summary;
  }

  async clearAllDataWithoutSeed(): Promise<void> {
    const reminderIds: number[] = [];
    for (let i: number = 0; i < this.reminders.length; i++) {
      if (this.reminders[i].systemReminderId >= 0) {
        reminderIds.push(this.reminders[i].systemReminderId);
      }
    }
    await RdbHelper.getInstance().runInTransaction(async (): Promise<void> => {
      await this.recordDao.clearAll();
      await this.bookDao.clearAll();
      await this.contactDao.clearAll();
      await this.reminderDao.clearAll();
    });
    for (let i: number = 0; i < reminderIds.length; i++) {
      await ReminderSyncService.cancelSystemReminder(reminderIds[i]);
    }
    const privacy: PrivacyService = PrivacyService.getInstance();
    await privacy.setSampleSeeded(true);
    await privacy.setDataClearedByUser(true);
    SafeFileUtil.deleteIfExists(this.getAutoSnapshotPath());
    await RdbHelper.getInstance().backupDatabase(AppConstants.PRE_UPGRADE_RDB_BACKUP_NAME);
    await this.reloadAllFromDb();
    this.bumpVersion();
    await this.syncWidgetsSilently();
  }

  /**
   * 首次安装体验数据（含收礼礼簿、亲友往来、待还人情及近期人情提醒，可在设置页一键清空）
   */
  async seedSampleData(): Promise<void> {
    const now: number = Date.now();
    const today: string = DateUtil.todayStr();
    const curYear: number = DateUtil.extractYear(today);

    const weddingBook: GiftBook = new GiftBook();
    weddingBook.id = 'book_demo_wedding';
    weddingBook.title = '新婚答谢喜宴礼簿';
    weddingBook.category = '婚礼';
    weddingBook.eventDate = `${curYear}-05-18`;
    weddingBook.lunarDate = DateUtil.toLunarText(weddingBook.eventDate);
    weddingBook.coverColor = '#B82925';
    weddingBook.note = '云锦轩大酒店 · 三楼牡丹厅';
    weddingBook.createdAt = now - 8000000;
    weddingBook.updatedAt = now - 8000000;

    const fullMoonBook: GiftBook = new GiftBook();
    fullMoonBook.id = 'book_demo_fullmoon';
    fullMoonBook.title = '乔迁新居暖居宴';
    fullMoonBook.category = '乔迁';
    fullMoonBook.eventDate = `${curYear}-10-03`;
    fullMoonBook.lunarDate = DateUtil.toLunarText(fullMoonBook.eventDate);
    fullMoonBook.coverColor = '#276B59';
    fullMoonBook.note = '亲友暖房聚餐留念';
    fullMoonBook.createdAt = now - 4000000;
    fullMoonBook.updatedAt = now - 4000000;

    await RdbHelper.getInstance().runInTransaction(async (): Promise<void> => {
      await this.bookDao.upsert(weddingBook);
      await this.bookDao.upsert(fullMoonBook);

      const c1: Contact = await this.createSeedContact('ct_demo_1', '林致远', '同事', '13800138001', '研发部搭档');
      const c2: Contact = await this.createSeedContact('ct_demo_2', '苏晚晴', '同学', '13900139002', '大学室友');
      const c3: Contact = await this.createSeedContact('ct_demo_3', '陈明德', '亲戚', '13700137003', '大舅一家');
      const c4: Contact = await this.createSeedContact('ct_demo_4', '周景行', '朋友', '13600136004', '羽毛球球友');
      const c5: Contact = await this.createSeedContact('ct_demo_5', '顾清欢', '朋友', '13500135005', '多年挚友');
      const c6: Contact = await this.createSeedContact('ct_demo_6', '沈砚白', '同事', '', '产品经理');

      await this.createSeedRecord('rec_demo_1', GiftDirection.RECEIVE, weddingBook.id, c1, '婚礼', 1000, `${curYear}-05-18`, RepayStatus.PENDING, '致远亲自到场帮忙迎宾');
      await this.createSeedRecord('rec_demo_2', GiftDirection.RECEIVE, weddingBook.id, c2, '婚礼', 1200, `${curYear}-05-18`, RepayStatus.REPAID, '大学室友礼金');
      await this.createSeedRecord('rec_demo_3', GiftDirection.RECEIVE, weddingBook.id, c3, '婚礼', 2000, `${curYear}-05-18`, RepayStatus.NONE, '大舅贺礼');
      await this.createSeedRecord('rec_demo_4', GiftDirection.RECEIVE, weddingBook.id, c4, '婚礼', 800, `${curYear}-05-18`, RepayStatus.PENDING, '景行夫妇同来');
      await this.createSeedRecord('rec_demo_5', GiftDirection.GIVE, '', c2, '满月', 1200, `${curYear}-08-12`, RepayStatus.NONE, '苏晚晴宝宝满月酒回礼');
      await this.createSeedRecord('rec_demo_6', GiftDirection.GIVE, '', c5, '乔迁', 600, `${curYear}-03-22`, RepayStatus.NONE, '清欢新房暖房礼');
      await this.createSeedRecord('rec_demo_7', GiftDirection.RECEIVE, fullMoonBook.id, c5, '乔迁', 800, `${curYear}-10-03`, RepayStatus.PENDING, '清欢带了两盆发财树和红包');
      await this.createSeedRecord('rec_demo_8', GiftDirection.RECEIVE, fullMoonBook.id, c6, '乔迁', 600, `${curYear}-10-03`, RepayStatus.NONE, '部门同事合贺');
      await this.createSeedRecord('rec_demo_9', GiftDirection.GIVE, '', c3, '贺寿', 1000, `${curYear}-02-14`, RepayStatus.NONE, '大舅六十寿宴');
      await this.createSeedRecord('rec_demo_10', GiftDirection.GIVE, '', c6, '升学', 500, `${curYear}-07-26`, RepayStatus.NONE, '沈砚白女儿考上重点大学');

      const rem1: ReminderEvent = new ReminderEvent();
      rem1.id = 'rem_demo_1';
      rem1.title = '林致远婚礼答谢宴';
      rem1.contactName = '林致远';
      rem1.relationGroup = '同事';
      rem1.category = '婚礼';
      rem1.eventDate = DateUtil.addDays(today, 9);
      rem1.lunarDate = DateUtil.toLunarText(rem1.eventDate);
      rem1.plannedAmount = 1000;
      rem1.advanceDays = 3;
      rem1.status = ReminderStatus.UPCOMING;
      rem1.note = '记得回礼，之前婚礼致远随了 1000 元';
      rem1.createdAt = now;
      rem1.updatedAt = now;

      const rem2: ReminderEvent = new ReminderEvent();
      rem2.id = 'rem_demo_2';
      rem2.title = '周景行宝宝周岁宴';
      rem2.contactName = '周景行';
      rem2.relationGroup = '朋友';
      rem2.category = '周岁';
      rem2.eventDate = DateUtil.addDays(today, 24);
      rem2.lunarDate = DateUtil.toLunarText(rem2.eventDate);
      rem2.plannedAmount = 800;
      rem2.advanceDays = 5;
      rem2.status = ReminderStatus.UPCOMING;
      rem2.note = '可顺便准备一份长命锁或绘本礼盒';
      rem2.createdAt = now;
      rem2.updatedAt = now;

      await this.reminderDao.upsert(rem1);
      await this.reminderDao.upsert(rem2);
    });

    await this.markUserHasData();
    await this.reloadAllFromDb();
    this.bumpVersion();
    await this.syncWidgetsSilently();
  }

  private async createSeedContact(
    id: string,
    name: string,
    relationGroup: string,
    phone: string,
    note: string
  ): Promise<Contact> {
    const now: number = Date.now();
    const contact: Contact = new Contact();
    contact.id = id;
    contact.name = name;
    contact.relationGroup = relationGroup;
    contact.phone = phone;
    contact.note = note;
    contact.createdAt = now;
    contact.updatedAt = now;
    await this.contactDao.upsert(contact);
    return contact;
  }

  private async createSeedRecord(
    id: string,
    direction: GiftDirection,
    bookId: string,
    contact: Contact,
    category: string,
    amount: number,
    eventDate: string,
    repayStatus: RepayStatus,
    note: string
  ): Promise<void> {
    const now: number = Date.now();
    const rec: GiftRecord = new GiftRecord();
    rec.id = id;
    rec.direction = direction;
    rec.bookId = bookId;
    rec.contactId = contact.id;
    rec.contactName = contact.name;
    rec.relationGroup = contact.relationGroup;
    rec.category = category;
    rec.amount = amount;
    rec.eventDate = eventDate;
    rec.lunarDate = DateUtil.toLunarText(eventDate);
    rec.repayStatus = repayStatus;
    rec.note = note;
    rec.createdAt = now;
    rec.updatedAt = now;
    await this.recordDao.upsert(rec);
  }

  private resolveFilesDir(context: common.Context): string {
    try {
      const dir: string = context.filesDir;
      return typeof dir === 'string' ? dir : '';
    } catch (_e) {
      return '';
    }
  }

  private getAutoSnapshotPath(): string {
    if (this.appFilesDir.length === 0) {
      return '';
    }
    return `${this.appFilesDir}/${AppConstants.AUTO_UPGRADE_SNAPSHOT_FILE}`;
  }

  private countLoadedEntities(): number {
    return this.books.length + this.contacts.length + this.records.length + this.reminders.length;
  }

  private async markUserHasData(): Promise<void> {
    const privacy: PrivacyService = PrivacyService.getInstance();
    const settings: PrivacySettings = privacy.getSettings();
    if (!settings.sampleSeeded) {
      await privacy.setSampleSeeded(true);
    }
    if (settings.dataClearedByUser) {
      await privacy.setDataClearedByUser(false);
    }
  }

  private async writeLocalSafetySnapshot(): Promise<void> {
    try {
      await RdbHelper.getInstance().backupDatabase(AppConstants.PRE_UPGRADE_RDB_BACKUP_NAME);
      const snapshotPath: string = this.getAutoSnapshotPath();
      if (snapshotPath.length > 0 && this.countLoadedEntities() > 0) {
        const jsonText: string = BackupCodec.encodeBackupJson(this.buildBackupPayload());
        SafeFileUtil.writeTextAtomic(snapshotPath, jsonText);
      }
    } catch (_e) {
      Logger.warn('AppStateService', 'Local upgrade safety snapshot skipped');
    }
  }

  private async trySelfHealFromLocalSafetyBackup(): Promise<boolean> {
    const rdbRestored: boolean = await RdbHelper.getInstance().restoreDatabase(AppConstants.PRE_UPGRADE_RDB_BACKUP_NAME);
    if (rdbRestored) {
      await this.reloadAllFromDb();
      if (this.countLoadedEntities() > 0) {
        return true;
      }
    }

    const snapshotPath: string = this.getAutoSnapshotPath();
    const raw: string | null = SafeFileUtil.readTextSafe(snapshotPath);
    if (raw === null || raw.trim().length === 0) {
      return false;
    }
    try {
      const payload: BackupPayload = BackupCodec.decodeBackupJson(raw);
      const total: number =
        payload.books.length + payload.contacts.length + payload.records.length + payload.reminders.length;
      if (total === 0) {
        return false;
      }
      await RdbHelper.getInstance().runInTransaction(async (): Promise<void> => {
        for (let i: number = 0; i < payload.books.length; i++) {
          await this.bookDao.upsert(payload.books[i]);
        }
        for (let i: number = 0; i < payload.contacts.length; i++) {
          await this.contactDao.upsert(payload.contacts[i]);
        }
        for (let i: number = 0; i < payload.records.length; i++) {
          await this.recordDao.upsert(payload.records[i]);
        }
        for (let i: number = 0; i < payload.reminders.length; i++) {
          payload.reminders[i].systemReminderId = -1;
          await this.reminderDao.upsert(payload.reminders[i]);
        }
      });
      return true;
    } catch (_err) {
      Logger.warn('AppStateService', 'Auto upgrade snapshot parse failed during self-heal');
      return false;
    }
  }

  private bumpVersion(): void {
    this.dataVersion++;
    AppStorage.setOrCreate(APP_STORAGE_DATA_VERSION, this.dataVersion);
  }

  private async syncWidgetsSilently(): Promise<void> {
    try {
      const masked: boolean = PrivacyService.getInstance().getSettings().amountMasked;
      await WidgetSyncService.refreshAllWidgets(this.records, this.reminders, masked);
    } catch (e) {
      Logger.warn('AppStateService', 'Widget sync skipped');
    }
  }
}
