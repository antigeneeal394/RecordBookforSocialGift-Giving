import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppConstants } from '../constants/AppConstants';
import { Logger } from '../utils/Logger';

const SQL_CREATE_BOOKS: string = `
CREATE TABLE IF NOT EXISTS ${AppConstants.TABLE_BOOKS} (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  category TEXT NOT NULL,
  event_date TEXT NOT NULL,
  lunar_date TEXT NOT NULL,
  cover_color TEXT NOT NULL,
  note TEXT DEFAULT '',
  is_archived INTEGER DEFAULT 0,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)`;

const SQL_CREATE_CONTACTS: string = `
CREATE TABLE IF NOT EXISTS ${AppConstants.TABLE_CONTACTS} (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  relation_group TEXT NOT NULL,
  phone TEXT DEFAULT '',
  note TEXT DEFAULT '',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)`;

const SQL_CREATE_RECORDS: string = `
CREATE TABLE IF NOT EXISTS ${AppConstants.TABLE_RECORDS} (
  id TEXT PRIMARY KEY,
  direction TEXT NOT NULL,
  book_id TEXT DEFAULT '',
  contact_id TEXT DEFAULT '',
  contact_name TEXT NOT NULL,
  relation_group TEXT NOT NULL,
  category TEXT NOT NULL,
  amount REAL NOT NULL,
  event_date TEXT NOT NULL,
  lunar_date TEXT NOT NULL,
  repay_status TEXT NOT NULL,
  note TEXT DEFAULT '',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)`;

const SQL_CREATE_REMINDERS: string = `
CREATE TABLE IF NOT EXISTS ${AppConstants.TABLE_REMINDERS} (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  contact_name TEXT DEFAULT '',
  relation_group TEXT NOT NULL,
  category TEXT NOT NULL,
  event_date TEXT NOT NULL,
  lunar_date TEXT NOT NULL,
  planned_amount REAL DEFAULT 0,
  advance_days INTEGER DEFAULT 3,
  system_reminder_id INTEGER DEFAULT -1,
  status TEXT NOT NULL,
  note TEXT DEFAULT '',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)`;

const SQL_INDEXES: string[] = [
  `CREATE INDEX IF NOT EXISTS idx_records_event_date ON ${AppConstants.TABLE_RECORDS} (event_date DESC)`,
  `CREATE INDEX IF NOT EXISTS idx_records_book_id ON ${AppConstants.TABLE_RECORDS} (book_id)`,
  `CREATE INDEX IF NOT EXISTS idx_records_contact_id ON ${AppConstants.TABLE_RECORDS} (contact_id)`,
  `CREATE INDEX IF NOT EXISTS idx_records_repay_status ON ${AppConstants.TABLE_RECORDS} (repay_status)`,
  `CREATE INDEX IF NOT EXISTS idx_contacts_name ON ${AppConstants.TABLE_CONTACTS} (name)`,
  `CREATE INDEX IF NOT EXISTS idx_reminders_event_date ON ${AppConstants.TABLE_REMINDERS} (event_date ASC)`
];

/**
 * RelationalStore 本地 SQLite 关系型数据库管理单例
 */
export class RdbHelper {
  private static instance: RdbHelper | null = null;
  private store: relationalStore.RdbStore | null = null;

  private constructor() {
  }

  static getInstance(): RdbHelper {
    if (RdbHelper.instance === null) {
      RdbHelper.instance = new RdbHelper();
    }
    return RdbHelper.instance;
  }

  async init(context: common.Context): Promise<void> {
    if (this.store !== null) {
      return;
    }
    const config: relationalStore.StoreConfig = {
      name: AppConstants.DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S2
    };
    try {
      this.store = await relationalStore.getRdbStore(context, config);
      await this.createSchema(this.store);
      Logger.info('RdbHelper', 'RelationalStore initialized successfully');
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('RdbHelper', `Failed to init RdbStore: code=${err.code}, msg=${err.message}`);
      throw new Error(`数据库初始化失败: ${err.message}`);
    }
  }

  getStore(): relationalStore.RdbStore {
    if (this.store === null) {
      throw new Error('RdbStore 尚未初始化，请先调用 RdbHelper.getInstance().init(context)');
    }
    return this.store;
  }

  isInitialized(): boolean {
    return this.store !== null;
  }

  async backupDatabase(backupFileName: string): Promise<boolean> {
    if (this.store === null) {
      return false;
    }
    try {
      await this.store.backup(backupFileName);
      Logger.info('RdbHelper', `RdbStore backed up to ${backupFileName}`);
      return true;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('RdbHelper', `RdbStore backup failed: code=${err.code}, msg=${err.message}`);
      return false;
    }
  }

  async restoreDatabase(backupFileName: string): Promise<boolean> {
    if (this.store === null) {
      return false;
    }
    try {
      await this.store.restore(backupFileName);
      Logger.info('RdbHelper', `RdbStore restored from ${backupFileName}`);
      return true;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('RdbHelper', `RdbStore restore failed: code=${err.code}, msg=${err.message}`);
      return false;
    }
  }

  private async createSchema(rdb: relationalStore.RdbStore): Promise<void> {
    try {
      await rdb.executeSql(SQL_CREATE_BOOKS);
      await rdb.executeSql(SQL_CREATE_CONTACTS);
      await rdb.executeSql(SQL_CREATE_RECORDS);
      await rdb.executeSql(SQL_CREATE_REMINDERS);
      for (let i: number = 0; i < SQL_INDEXES.length; i++) {
        await rdb.executeSql(SQL_INDEXES[i]);
      }
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('RdbHelper', `createSchema failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`建表初始化失败: ${err.message}`);
    }
  }
}
