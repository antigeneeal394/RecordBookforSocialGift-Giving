import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppConstants } from '../constants/AppConstants';
import { Logger } from '../utils/Logger';

export type RdbMigrationExecutor = (rdb: relationalStore.RdbStore, toVersion: number) => Promise<void>;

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

const SQL_CREATE_WIDGET_FORMS: string = `
CREATE TABLE IF NOT EXISTS ${AppConstants.TABLE_WIDGET_FORMS} (
  form_id TEXT PRIMARY KEY,
  is_wide INTEGER NOT NULL DEFAULT 1,
  updated_at INTEGER NOT NULL
)`;

const SQL_CREATE_SHARED_SETTINGS: string = `
CREATE TABLE IF NOT EXISTS ${AppConstants.TABLE_SHARED_SETTINGS} (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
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
 * 升级零丢数保障：
 * 1. 固定数据库文件名与 S2 安全等级，绝不重建/删表
 * 2. 基于 store.version 逐版本幂等迁移（迁移前自动生成 SQLite 安全备份 + 事务回滚保护）
 * 3. 版本降级场景只读兼容，严禁清空或覆盖旧数据
 * 4. 跨版本备份恢复后自动执行表结构补齐与升级迁移
 */
export class RdbHelper {
  private static instance: RdbHelper | null = null;
  private store: relationalStore.RdbStore | null = null;
  private initPromise: Promise<void> | null = null;
  private txChain: Promise<void> = Promise.resolve();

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
    if (this.initPromise !== null) {
      return await this.initPromise;
    }
    const task: Promise<void> = this.performInit(context).finally((): void => {
      this.initPromise = null;
    });
    this.initPromise = task;
    return await task;
  }

  private async performInit(context: common.Context): Promise<void> {
    const config: relationalStore.StoreConfig = {
      name: AppConstants.DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S2
    };
    try {
      const openedStore: relationalStore.RdbStore = await relationalStore.getRdbStore(context, config);
      this.store = openedStore;
      await this.ensureSchemaUpToDate(openedStore, AppConstants.DB_VERSION);
      Logger.info('RdbHelper', `RelationalStore initialized successfully (schema v${this.getSchemaVersion()})`);
    } catch (e) {
      this.store = null;
      const err: BusinessError = e as BusinessError;
      Logger.error('RdbHelper', `Failed to init RdbStore: code=${err.code}, msg=${err.message}`);
      throw new Error(`数据库初始化失败: ${err.message}`);
    }
  }

  isInitialized(): boolean {
    return this.store !== null;
  }

  getStore(): relationalStore.RdbStore {
    if (this.store === null) {
      throw new Error('RdbStore 尚未初始化，请先调用 RdbHelper.getInstance().init(context)');
    }
    return this.store;
  }

  getSchemaVersion(): number {
    if (this.store === null) {
      return 0;
    }
    return this.readStoreVersion(this.store);
  }

  /**
   * 串行事务包装器：通过 Promise 链严格隔离并发异步事务，避免多路 await 交错导致部分提交或回滚失效
   */
  runInTransaction(action: () => Promise<void>): Promise<void> {
    const execute = async (): Promise<void> => {
      const rdb: relationalStore.RdbStore = this.getStore();
      try {
        rdb.beginTransaction();
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.error('RdbHelper', `beginTransaction failed: code=${err.code}, msg=${err.message}`);
        throw new Error(`开启数据库事务失败: ${err.message}`);
      }
      try {
        await action();
        try {
          rdb.commit();
        } catch (commitErr) {
          const err: BusinessError = commitErr as BusinessError;
          Logger.error('RdbHelper', `commit failed: code=${err.code}, msg=${err.message}`);
          throw new Error(`提交数据库事务失败: ${err.message}`);
        }
      } catch (e) {
        try {
          rdb.rollBack();
          Logger.warn('RdbHelper', 'Database transaction rolled back safely');
        } catch (rbErr) {
          const rErr: BusinessError = rbErr as BusinessError;
          Logger.error('RdbHelper', `rollBack failed: code=${rErr.code}, msg=${rErr.message}`);
        }
        if (e instanceof Error) {
          throw e;
        }
        const bErr: BusinessError = e as BusinessError;
        throw new Error(bErr.message ?? '数据库事务执行失败');
      }
    };
    const next: Promise<void> = this.txChain.then(execute, execute);
    this.txChain = next.then((): void => {}, (): void => {});
    return next;
  }

  /**
   * 幂等检查指定表是否已存在某列（用于安全增量迁移，避免重复 ALTER 报错）
   */
  async hasColumn(tableName: string, columnName: string): Promise<boolean> {
    const rdb: relationalStore.RdbStore = this.getStore();
    return await this.hasColumnOnStore(rdb, tableName, columnName);
  }

  /**
   * 幂等新增列：若列不存在则执行 ALTER TABLE ADD COLUMN，绝不删表或清空历史行
   */
  async addColumnIfMissing(tableName: string, columnName: string, columnDefinition: string): Promise<void> {
    const rdb: relationalStore.RdbStore = this.getStore();
    await this.addColumnIfMissingOnStore(rdb, tableName, columnName, columnDefinition);
  }

  /**
   * 版本化表结构校验与增量迁移入口：
   * - 始终先执行幂等建表与建索引
   * - currentVersion < targetVersion：先备份原库，再逐版本在事务内增量迁移并推进 store.version
   * - currentVersion > targetVersion：降级保护，保留数据不删表不降版本号
   */
  async ensureSchemaUpToDate(
    rdb: relationalStore.RdbStore,
    targetVersion: number = AppConstants.DB_VERSION,
    customMigrator?: RdbMigrationExecutor
  ): Promise<void> {
    await this.createSchema(rdb);

    const currentVersion: number = this.readStoreVersion(rdb);
    if (currentVersion === targetVersion) {
      return;
    }

    if (currentVersion > targetVersion) {
      Logger.warn(
        'RdbHelper',
        `Detected newer DB schema v${currentVersion} > app target v${targetVersion}; preserving all existing data without downgrade`
      );
      return;
    }

    // 首次启动或旧版 v1.0.0（此前未写入 user_version，值为 0）
    if (currentVersion === 0 && targetVersion === 1) {
      this.writeStoreVersion(rdb, 1);
      Logger.info('RdbHelper', 'Stamped baseline DB schema version to v1');
      return;
    }

    const startVersion: number = currentVersion === 0 ? 1 : currentVersion;
    if (startVersion < targetVersion) {
      // 任何跨版本表结构升级前先对原库生成完整一致的安全备份
      const backedUp: boolean = await this.backupStoreSilently(rdb, AppConstants.PRE_UPGRADE_RDB_BACKUP_NAME);
      Logger.info(
        'RdbHelper',
        `Upgrading DB schema v${startVersion} -> v${targetVersion} (preUpgradeBackup=${backedUp})`
      );

      for (let nextVer: number = startVersion + 1; nextVer <= targetVersion; nextVer++) {
        await this.runMigrationVersionStep(rdb, nextVer, customMigrator);
      }
      Logger.info('RdbHelper', `DB schema upgrade completed at v${targetVersion}`);
    } else if (currentVersion === 0) {
      this.writeStoreVersion(rdb, targetVersion);
    }
  }

  async backupDatabase(backupFileName: string): Promise<boolean> {
    if (this.store === null) {
      return false;
    }
    return await this.backupStoreSilently(this.store, backupFileName);
  }

  async restoreDatabase(backupFileName: string): Promise<boolean> {
    if (this.store === null) {
      return false;
    }
    try {
      await this.store.restore(backupFileName);
      // 跨版本备份恢复后立即校验并自动迁移表结构至当前版本，确保旧版备份可无缝在新版使用
      await this.ensureSchemaUpToDate(this.store, AppConstants.DB_VERSION);
      Logger.info('RdbHelper', `RdbStore restored from ${backupFileName} and schema verified`);
      return true;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('RdbHelper', `RdbStore restore failed: code=${err.code}, msg=${err.message}`);
      return false;
    }
  }

  private async runMigrationVersionStep(
    rdb: relationalStore.RdbStore,
    toVersion: number,
    customMigrator?: RdbMigrationExecutor
  ): Promise<void> {
    await this.runInTransaction(async (): Promise<void> => {
      if (customMigrator !== undefined) {
        await customMigrator(rdb, toVersion);
      } else {
        await this.applyBuiltInMigration(rdb, toVersion);
      }
      this.writeStoreVersion(rdb, toVersion);
    });
  }

  /**
   * 内置版本增量迁移注册表：
   * 未来发布新版本需要新增表或字段时，请递增 AppConstants.DB_VERSION 并在此按 toVersion 递增分支：
   * 例如：
   *   if (toVersion === 2) {
   *     await this.addColumnIfMissingOnStore(rdb, AppConstants.TABLE_RECORDS, 'tag', "TEXT DEFAULT ''");
   *   }
   * 严禁使用 DROP TABLE / 清空历史数据。
   */
  private async applyBuiltInMigration(rdb: relationalStore.RdbStore, toVersion: number): Promise<void> {
    Logger.info('RdbHelper', `Applying built-in migration to schema v${toVersion}`);
    await this.createSchema(rdb);
  }

  private static readonly SQL_IDENTIFIER_RE: RegExp = /^[a-zA-Z_][a-zA-Z0-9_]*$/;

  private assertSafeIdentifier(identifier: string, label: string): void {
    if (!RdbHelper.SQL_IDENTIFIER_RE.test(identifier)) {
      throw new Error(`非法数据库${label}标识符: ${identifier}`);
    }
  }

  private async hasColumnOnStore(
    rdb: relationalStore.RdbStore,
    tableName: string,
    columnName: string
  ): Promise<boolean> {
    this.assertSafeIdentifier(tableName, '表名');
    this.assertSafeIdentifier(columnName, '列名');
    let rs: relationalStore.ResultSet | null = null;
    try {
      rs = await rdb.querySql(`PRAGMA table_info(${tableName})`);
      const nameIdx: number = rs.getColumnIndex('name');
      if (nameIdx < 0) {
        return false;
      }
      while (rs.goToNextRow()) {
        if (rs.getString(nameIdx) === columnName) {
          return true;
        }
      }
      return false;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('RdbHelper', `hasColumn(${tableName}.${columnName}) failed: code=${err.code}`);
      return false;
    } finally {
      if (rs !== null) {
        try {
          rs.close();
        } catch (_closeErr) {
          Logger.warn('RdbHelper', 'Failed to close PRAGMA table_info ResultSet');
        }
      }
    }
  }

  private async addColumnIfMissingOnStore(
    rdb: relationalStore.RdbStore,
    tableName: string,
    columnName: string,
    columnDefinition: string
  ): Promise<void> {
    this.assertSafeIdentifier(tableName, '表名');
    this.assertSafeIdentifier(columnName, '列名');
    const exists: boolean = await this.hasColumnOnStore(rdb, tableName, columnName);
    if (exists) {
      return;
    }
    try {
      await rdb.executeSql(`ALTER TABLE ${tableName} ADD COLUMN ${columnName} ${columnDefinition}`);
      Logger.info('RdbHelper', `Added column ${tableName}.${columnName}`);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('RdbHelper', `addColumn(${tableName}.${columnName}) failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`数据库新增字段失败(${tableName}.${columnName}): ${err.message}`);
    }
  }

  private readStoreVersion(rdb: relationalStore.RdbStore): number {
    try {
      return rdb.version;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('RdbHelper', `readStoreVersion failed: code=${err.code}`);
      return 0;
    }
  }

  private writeStoreVersion(rdb: relationalStore.RdbStore, version: number): void {
    try {
      rdb.version = version;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('RdbHelper', `writeStoreVersion(${version}) failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`写入数据库版本号失败: ${err.message}`);
    }
  }

  private async backupStoreSilently(rdb: relationalStore.RdbStore, backupFileName: string): Promise<boolean> {
    try {
      await rdb.backup(backupFileName);
      Logger.info('RdbHelper', `RdbStore backed up to ${backupFileName}`);
      return true;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('RdbHelper', `RdbStore backup failed: code=${err.code}, msg=${err.message}`);
      return false;
    }
  }

  private async createSchema(rdb: relationalStore.RdbStore): Promise<void> {
    try {
      await rdb.executeSql(SQL_CREATE_BOOKS);
      await rdb.executeSql(SQL_CREATE_CONTACTS);
      await rdb.executeSql(SQL_CREATE_RECORDS);
      await rdb.executeSql(SQL_CREATE_REMINDERS);
      await rdb.executeSql(SQL_CREATE_WIDGET_FORMS);
      await rdb.executeSql(SQL_CREATE_SHARED_SETTINGS);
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
