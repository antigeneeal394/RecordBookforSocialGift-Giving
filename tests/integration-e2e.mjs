#!/usr/bin/env node
/**
 * 礼记·人情簿（HarmonyOS NEXT API 12+）端到端全功能集成测试套件
 *
 * 使用 Node 22 原生 node:sqlite (DatabaseSync) 与完整 HarmonyOS Kit 仿真层，
 * 直接编译并运行 entry/src/main/ets 下的真实生产代码：
 *   - database/: RdbHelper, GiftBookDao, ContactDao, GiftRecordDao, ReminderDao
 *   - service/:  PrivacyService, BackupService, ReminderSyncService, WidgetSyncService, AppStateService
 *   - abilities: EntryAbility, GiftWidgetFormAbility
 * 覆盖用户选定的全部六大核心模块与端到端业务闭环。
 */

import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT = path.resolve(__dirname, '..');
const ETS_ROOT = path.join(ROOT, 'entry', 'src', 'main', 'ets');

const modulesToCopy = [
  'constants/ThemeConstants.ets',
  'constants/AppConstants.ets',
  'model/GiftBook.ets',
  'model/GiftRecord.ets',
  'model/Contact.ets',
  'model/ReminderEvent.ets',
  'model/StatisticsModel.ets',
  'model/SettingsModel.ets',
  'utils/Logger.ets',
  'utils/DateUtil.ets',
  'utils/FormatUtil.ets',
  'utils/CryptoUtil.ets',
  'utils/BackupCodec.ets',
  'utils/AnalyticsEngine.ets',
  'utils/CalendarHelper.ets',
  'utils/GiftTextParser.ets',
  'utils/SafeFileUtil.ets',
  'database/RdbHelper.ets',
  'database/RdbReadUtil.ets',
  'database/GiftBookDao.ets',
  'database/ContactDao.ets',
  'database/GiftRecordDao.ets',
  'database/ReminderDao.ets',
  'service/PrivacyService.ets',
  'service/BackupService.ets',
  'service/ReminderSyncService.ets',
  'service/WidgetSyncService.ets',
  'service/AppStateService.ets',
  'entryability/EntryAbility.ets',
  'entryformability/GiftWidgetFormAbility.ets',
  'entrybackupability/GiftBackupExtensionAbility.ets'
];

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'liji-e2e-'));

const KIT_MOCK_SOURCE = `
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';

// ---- Global HarmonyOS AppStorage mock ----
const appStorageMap = new Map<string, any>();
(globalThis as any).AppStorage = {
  setOrCreate(key: string, val: any): void {
    appStorageMap.set(key, val);
  },
  get<T>(key: string): T | undefined {
    return appStorageMap.get(key) as T | undefined;
  },
  clear(): void {
    appStorageMap.clear();
  }
};

export const mockHarness = {
  dbPath: path.join(os.tmpdir(), 'liji_e2e_' + Date.now() + '.sqlite'),
  failNextRdbRestore: false,
  failInsertOnId: '',
  prefsStore: new Map<string, Map<string, any>>(),
  publishedReminders: new Map<number, any>(),
  nextReminderId: 100,
  notificationEnabled: true,
  biometricAvailable: true,
  biometricResultCode: 12500000, // SUCCESS
  failCsprng: false,
  lastAuthChallenge: null as Uint8Array | null,
  widgetUpdates: [] as Array<{ formId: string; data: any }>,
  invalidWidgetIds: new Set<string>(),
  maxFormsWidgetIds: new Set<string>(),
  pickerSaveTarget: '',
  pickerSelectTarget: '',
  loadedPages: [] as string[],
  statusBarProps: null as any,
  resetPickerDir(dir: string): void {
    fs.mkdirSync(dir, { recursive: true });
    this.pickerSaveTarget = path.join(dir, 'exported_file.dat');
    this.pickerSelectTarget = this.pickerSaveTarget;
  }
};

// ---- @kit.PerformanceAnalysisKit ----
export const hilog = {
  info: (_d: number, _t: string, _f: string, ..._a: any[]): void => {},
  warn: (_d: number, _t: string, _f: string, ..._a: any[]): void => {},
  error: (_d: number, _t: string, _f: string, ..._a: any[]): void => {}
};

// ---- @kit.BasicServicesKit ----
export interface BusinessError {
  code: number;
  message: string;
}
export const BusinessError = {};

// ---- @kit.AbilityKit ----
export const ConfigurationConstant = {
  ColorMode: { COLOR_MODE_LIGHT: 1, COLOR_MODE_DARK: 0 }
};

export class UIAbility {
  context: any = {
    getApplicationContext: () => ({
      setColorMode: (_m: number) => {}
    })
  };
}

export namespace AbilityConstant {
  export interface LaunchParam {
    launchReason: number;
  }
}
export const AbilityConstant = {};

export interface Want {
  bundleName?: string;
  parameters?: Record<string, Object>;
}
export const Want = {};

export namespace common {
  export type Context = Record<string, any>;
  export type UIAbilityContext = Record<string, any>;
}
export const common = {};

// ---- @kit.ArkUI ----
export const KeyboardAvoidMode = {
  OFFSET: 0,
  RESIZE: 1,
  NONE: 2,
  OFFSET_WITH_CARET: 3,
  RESIZE_WITH_CARET: 4
};
export namespace window {
  export interface SystemBarProperties {
    statusBarColor?: string;
    statusBarContentColor?: string;
    navigationBarColor?: string;
    navigationBarContentColor?: string;
  }
  export interface Window {
    setWindowSystemBarProperties(props: SystemBarProperties): Promise<void>;
    getUIContext(): { setKeyboardAvoidMode(mode: number): void };
  }
  export interface WindowStage {
    loadContent(page: string, cb: (err: BusinessError) => void): void;
    getMainWindowSync(): Window;
  }
}
export const window = {};

// ---- @kit.ArkData (Real SQLite-backed relationalStore + preferences) ----
class SqliteResultSet {
  private rows: Record<string, any>[];
  private cols: string[];
  private idx: number = -1;

  constructor(rows: Record<string, any>[], cols: string[]) {
    this.rows = rows;
    this.cols = cols;
  }
  goToNextRow(): boolean {
    this.idx++;
    return this.idx < this.rows.length;
  }
  getColumnIndex(name: string): number {
    const i = this.cols.indexOf(name);
    if (i < 0) throw new Error('Column not found in ResultSet: ' + name);
    return i;
  }
  isColumnNull(colIdx: number): boolean {
    const v = this.rows[this.idx][this.cols[colIdx]];
    return v === null || v === undefined;
  }
  getString(colIdx: number): string {
    const v = this.rows[this.idx][this.cols[colIdx]];
    return v === null || v === undefined ? '' : String(v);
  }
  getLong(colIdx: number): number {
    return Number(this.rows[this.idx][this.cols[colIdx]] ?? 0);
  }
  getDouble(colIdx: number): number {
    return Number(this.rows[this.idx][this.cols[colIdx]] ?? 0);
  }
  close(): void {}
}

class MockRdbPredicates {
  table: string;
  wheres: Array<{ col: string; val: any }> = [];
  orders: Array<{ col: string; dir: 'ASC' | 'DESC' }> = [];

  constructor(table: string) {
    this.table = table;
  }
  equalTo(col: string, val: any): MockRdbPredicates {
    this.wheres.push({ col, val });
    return this;
  }
  orderByAsc(col: string): MockRdbPredicates {
    this.orders.push({ col, dir: 'ASC' });
    return this;
  }
  orderByDesc(col: string): MockRdbPredicates {
    this.orders.push({ col, dir: 'DESC' });
    return this;
  }
}

class SqliteRdbStore {
  private db: DatabaseSync;
  private dbPath: string;

  constructor(dbPath: string) {
    this.dbPath = dbPath;
    this.db = new DatabaseSync(dbPath);
  }
  get version(): number {
    const row = this.db.prepare('PRAGMA user_version').get() as { user_version: number } | undefined;
    return row ? Number(row.user_version) : 0;
  }
  set version(v: number) {
    this.db.exec(\`PRAGMA user_version = \${Math.floor(v)}\`);
  }
  beginTransaction(): void {
    this.db.exec('BEGIN TRANSACTION');
  }
  commit(): void {
    this.db.exec('COMMIT');
  }
  rollBack(): void {
    this.db.exec('ROLLBACK');
  }
  async executeSql(sql: string): Promise<void> {
    this.db.exec(sql);
  }
  async querySql(sql: string): Promise<SqliteResultSet> {
    const rows = this.db.prepare(sql).all() as Record<string, any>[];
    const cols = rows.length > 0 ? Object.keys(rows[0]) : [];
    return new SqliteResultSet(rows, cols);
  }
  async backup(destName: string): Promise<void> {
    const backupPath = path.join(path.dirname(this.dbPath), destName);
    fs.copyFileSync(this.dbPath, backupPath);
  }
  async restore(srcName: string): Promise<void> {
    if (mockHarness.failNextRdbRestore) {
      const err: BusinessError = { code: 14800010, message: 'Simulated RDB backup missing or incompatible' };
      throw err;
    }
    const backupPath = path.join(path.dirname(this.dbPath), srcName);
    if (!fs.existsSync(backupPath)) {
      const err: BusinessError = { code: 14800010, message: 'RDB backup file not found: ' + srcName };
      throw err;
    }
    this.db.close();
    fs.copyFileSync(backupPath, this.dbPath);
    this.db = new DatabaseSync(this.dbPath);
  }
  async insert(table: string, bucket: Record<string, any>): Promise<number> {
    if (mockHarness.failInsertOnId && bucket['id'] === mockHarness.failInsertOnId) {
      const err: BusinessError = { code: 14800011, message: 'Simulated write failure for rollback test' };
      throw err;
    }
    const keys = Object.keys(bucket);
    const placeholders = keys.map(() => '?').join(', ');
    const sql = \`INSERT INTO \${table} (\${keys.join(', ')}) VALUES (\${placeholders})\`;
    const stmt = this.db.prepare(sql);
    const info = stmt.run(...keys.map((k) => bucket[k]));
    return Number(info.lastInsertRowid);
  }
  async update(bucket: Record<string, any>, pred: MockRdbPredicates): Promise<number> {
    const setKeys = Object.keys(bucket);
    const setClause = setKeys.map((k) => \`\${k} = ?\`).join(', ');
    const whereClause = pred.wheres.length > 0
      ? ' WHERE ' + pred.wheres.map((w) => \`\${w.col} = ?\`).join(' AND ')
      : '';
    const sql = \`UPDATE \${pred.table} SET \${setClause}\${whereClause}\`;
    const params = [...setKeys.map((k) => bucket[k]), ...pred.wheres.map((w) => w.val)];
    const info = this.db.prepare(sql).run(...params);
    return Number(info.changes);
  }
  async delete(pred: MockRdbPredicates): Promise<number> {
    const whereClause = pred.wheres.length > 0
      ? ' WHERE ' + pred.wheres.map((w) => \`\${w.col} = ?\`).join(' AND ')
      : '';
    const sql = \`DELETE FROM \${pred.table}\${whereClause}\`;
    const info = this.db.prepare(sql).run(...pred.wheres.map((w) => w.val));
    return Number(info.changes);
  }
  async query(pred: MockRdbPredicates): Promise<SqliteResultSet> {
    const whereClause = pred.wheres.length > 0
      ? ' WHERE ' + pred.wheres.map((w) => \`\${w.col} = ?\`).join(' AND ')
      : '';
    const orderClause = pred.orders.length > 0
      ? ' ORDER BY ' + pred.orders.map((o) => \`\${o.col} \${o.dir}\`).join(', ')
      : '';
    const sql = \`SELECT * FROM \${pred.table}\${whereClause}\${orderClause}\`;
    const stmt = this.db.prepare(sql);
    const rows = stmt.all(...pred.wheres.map((w) => w.val)) as Record<string, any>[];
    const tableInfo = this.db.prepare(\`PRAGMA table_info(\${pred.table})\`).all() as Array<{ name: string }>;
    const cols = tableInfo.map((c) => c.name);
    return new SqliteResultSet(rows, cols);
  }
}

export const relationalStore = {
  SecurityLevel: { S1: 1, S2: 2, S3: 3, S4: 4 },
  RdbPredicates: MockRdbPredicates,
  async getRdbStore(_ctx: any, _cfg: any): Promise<SqliteRdbStore> {
    return new SqliteRdbStore(mockHarness.dbPath);
  }
};

export const preferences = {
  async getPreferences(_ctx: any, name: string): Promise<any> {
    if (!mockHarness.prefsStore.has(name)) {
      mockHarness.prefsStore.set(name, new Map<string, any>());
    }
    const bag = mockHarness.prefsStore.get(name)!;
    return {
      async get(key: string, def: any): Promise<any> {
        return bag.has(key) ? bag.get(key) : def;
      },
      async put(key: string, val: any): Promise<void> {
        bag.set(key, val);
      },
      async flush(): Promise<void> {}
    };
  }
};

// ---- @kit.UserAuthenticationKit ----
export const userAuth = {
  UserAuthType: { PIN: 1, FACE: 2, FINGERPRINT: 4 },
  AuthTrustLevel: { ATL1: 10000, ATL2: 20000, ATL3: 30000, ATL4: 40000 },
  UserAuthResultCode: { SUCCESS: 12500000, FAIL: 12500001, CANCELED: 12500003 },
  getAvailableStatus(type: number, _atl: number): void {
    if (!mockHarness.biometricAvailable && (type === 2 || type === 4)) {
      const err: BusinessError = { code: 12500005, message: 'Not enrolled' };
      throw err;
    }
  },
  getUserAuthInstance(authParam: any, _widgetParam: any): any {
    mockHarness.lastAuthChallenge = authParam?.challenge instanceof Uint8Array ? authParam.challenge : null;
    let cb: any = null;
    return {
      on(_evt: string, handler: any): void {
        cb = handler;
      },
      off(_evt: string): void {
        cb = null;
      },
      start(): void {
        if (cb && typeof cb.onResult === 'function') {
          cb.onResult({ result: mockHarness.biometricResultCode });
        }
      }
    };
  }
};

// ---- @kit.CoreFileKit ----
export interface BundleVersion {
  code: number;
  name: string;
}
export const BundleVersion = {};

export class BackupExtensionAbility {
  context: any = { filesDir: '' };
}

export const fileIo = {
  OpenMode: { READ_ONLY: 0o0, READ_WRITE: 0o2, CREATE: 0o100, TRUNC: 0o1000 },
  accessSync(filePath: string): boolean {
    return fs.existsSync(filePath);
  },
  openSync(uri: string, mode: number): { fd: number } {
    const flags = mode === 0 ? 'r' : 'w';
    const fd = fs.openSync(uri, flags);
    return { fd };
  },
  writeSync(fd: number, content: string): number {
    return fs.writeSync(fd, content, 0, 'utf8');
  },
  statSync(fd: number): { size: number } {
    const st = fs.fstatSync(fd);
    return { size: st.size };
  },
  readSync(fd: number, buf: ArrayBuffer): number {
    const view = Buffer.from(buf);
    return fs.readSync(fd, view, 0, view.length, 0);
  },
  fsyncSync(fd: number): void {
    fs.fsyncSync(fd);
  },
  renameSync(oldPath: string, newPath: string): void {
    fs.renameSync(oldPath, newPath);
  },
  unlinkSync(filePath: string): void {
    fs.unlinkSync(filePath);
  },
  closeSync(file: { fd: number }): void {
    fs.closeSync(file.fd);
  }
};

class DocumentSaveOptions {
  newFileNames: string[] = [];
  fileSuffixChoices: string[] = [];
}

class DocumentSelectOptions {
  maxSelectNumber: number = 1;
  fileSuffixFilters: string[] = [];
}

class DocumentViewPicker {
  constructor(_ctx: any) {}
  async save(_opts: DocumentSaveOptions): Promise<string[]> {
    return mockHarness.pickerSaveTarget ? [mockHarness.pickerSaveTarget] : [];
  }
  async select(_opts: DocumentSelectOptions): Promise<string[]> {
    return mockHarness.pickerSelectTarget ? [mockHarness.pickerSelectTarget] : [];
  }
}

export const picker = {
  DocumentSaveOptions,
  DocumentSelectOptions,
  DocumentViewPicker
};

// ---- @kit.ArkTS ----
export const util = {
  TextDecoder: {
    create(_enc: string): { decodeToString: (arr: Uint8Array) => string } {
      const dec = new TextDecoder('utf-8');
      return {
        decodeToString: (arr: Uint8Array): string => dec.decode(arr)
      };
    }
  }
};

// ---- @kit.NotificationKit & @kit.BackgroundTasksKit ----
export const notificationManager = {
  SlotType: { SOCIAL_COMMUNICATION: 2 },
  async isNotificationEnabled(): Promise<boolean> {
    return mockHarness.notificationEnabled;
  },
  async requestEnableNotification(_ctx: any): Promise<void> {
    // keep configured state
  }
};

export const reminderAgentManager = {
  ReminderType: { REMINDER_TYPE_CALENDAR: 1 },
  async publishReminder(req: any): Promise<number> {
    const dt = req.dateTime;
    const scheduled = new Date(dt.year, dt.month - 1, dt.day, dt.hour, dt.minute, dt.second);
    if (scheduled.getTime() < Date.now() - 1000) {
      const err: BusinessError = { code: 401, message: 'Reminder time cannot be in the past' };
      throw err;
    }
    const id = mockHarness.nextReminderId++;
    mockHarness.publishedReminders.set(id, req);
    return id;
  },
  async cancelReminder(id: number): Promise<void> {
    mockHarness.publishedReminders.delete(id);
  }
};

// ---- @kit.FormKit ----
export class FormExtensionAbility {
  context: any = {};
}

export const formInfo = {
  FormParam: {
    IDENTITY_KEY: 'ohos.extra.param.key.form_identity',
    DIMENSION_KEY: 'ohos.extra.param.key.form_dimension'
  },
  FormState: { READY: 1 }
};

export const formBindingData = {
  createFormBindingData(obj: any): { data: any } {
    return { data: JSON.parse(JSON.stringify(obj)) };
  }
};

export const formProvider = {
  async updateForm(formId: string, bindingData: { data: any }): Promise<void> {
    if (mockHarness.invalidWidgetIds.has(formId)) {
      const err: BusinessError = { code: 16501001, message: 'Form not found' };
      throw err;
    }
    if (mockHarness.maxFormsWidgetIds.has(formId)) {
      const err: BusinessError = { code: 16501002, message: 'Max forms reached' };
      throw err;
    }
    mockHarness.widgetUpdates.push({ formId, data: bindingData.data });
  }
};

// ---- @kit.CryptoArchitectureKit ----
export namespace cryptoFramework {
  export interface DataBlob {
    data: Uint8Array;
  }
  export interface Random {
    generateRandomSync(len: number): DataBlob;
  }
}
export const cryptoFramework = {
  createRandom(): { generateRandomSync(len: number): { data: Uint8Array } } {
    if (mockHarness.failCsprng) {
      const err: BusinessError = { code: 17620002, message: 'CSPRNG unavailable' };
      throw err;
    }
    return {
      generateRandomSync(len: number): { data: Uint8Array } {
        return { data: new Uint8Array(randomBytes(len)) };
      }
    };
  }
};
`;

const E2E_RUNNER_SOURCE = `
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { mockHarness } from './kit_mocks.ts';
import { AppConstants, GiftDirection, ReminderStatus, RepayStatus } from './constants/AppConstants.ts';
import { RdbHelper } from './database/RdbHelper.ts';
import { RdbReadUtil } from './database/RdbReadUtil.ts';
import { Contact } from './model/Contact.ts';
import { GiftBook } from './model/GiftBook.ts';
import { GiftRecord, RecordFilter } from './model/GiftRecord.ts';
import { ReminderEvent } from './model/ReminderEvent.ts';
import { AnalyticsEngine } from './utils/AnalyticsEngine.ts';
import { CalendarHelper } from './utils/CalendarHelper.ts';
import { DateUtil } from './utils/DateUtil.ts';
import { FormatUtil } from './utils/FormatUtil.ts';
import { GiftTextParser } from './utils/GiftTextParser.ts';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_DATA_VERSION,
  APP_STORAGE_PRIVACY_CONSENTED,
  APP_STORAGE_WIDGET_ROUTE,
  AppStateService
} from './service/AppStateService.ts';
import { BackupService } from './service/BackupService.ts';
import { PrivacyService } from './service/PrivacyService.ts';
import EntryAbility from './entryability/EntryAbility.ts';
import GiftBackupExtensionAbility from './entrybackupability/GiftBackupExtensionAbility.ts';
import GiftWidgetFormAbility from './entryformability/GiftWidgetFormAbility.ts';

let passed = 0;
const failed: Array<{ name: string; err: string }> = [];

async function test(name: string, fn: () => Promise<void>): Promise<void> {
  try {
    await fn();
    passed++;
    console.log('  [PASS] ' + name);
  } catch (e) {
    const msg = e instanceof Error ? e.message : String(e);
    failed.push({ name, err: msg });
    console.error('  [FAIL] ' + name + ': ' + msg);
  }
}

async function main(): Promise<void> {
  const ctx: Record<string, any> = {};
  const app = AppStateService.getInstance();
  const privacy = PrivacyService.getInstance();
  const ioDir = fs.mkdtempSync(path.join(os.tmpdir(), 'liji-io-'));
  mockHarness.resetPickerDir(ioDir);

  console.log('\\n=== E2E 端到端全功能集成测试（真实 SQLite + HarmonyOS Kit 仿真） ===');

  await test('模块1 - 启动初始化、建表 DDL、首次隐私政策待同意态与纯净空白启动', async () => {
    await app.init(ctx);
    assert.equal(app.getBooks().length, 0, '正式版首次启动应保持纯净空白（0 本礼簿）');
    assert.equal(app.getContacts().length, 0, '正式版首次启动应保持纯净空白（0 位亲友）');
    assert.equal(app.getRecords().length, 0, '正式版首次启动应保持纯净空白（0 笔记录）');
    assert.equal(app.getReminders().length, 0, '正式版首次启动应保持纯净空白（0 条提醒）');
    assert.equal(privacy.getSettings().privacyConsentAccepted, false, '首次启动尚未点击同意前 privacyConsentAccepted 必须为 false');
    assert.equal(AppStorage.get<boolean>(APP_STORAGE_PRIVACY_CONSENTED), false, 'AppStorage 首次启动应触发隐私政策弹窗');
    assert.ok((AppStorage.get<number>(APP_STORAGE_DATA_VERSION) ?? 0) >= 1);

    // 模拟用户点击「同意并继续」并校验持久化
    await app.acceptPrivacyConsent();
    assert.equal(AppStorage.get<boolean>(APP_STORAGE_PRIVACY_CONSENTED), true);
    await privacy.reloadSettings();
    assert.equal(privacy.getSettings().privacyConsentAccepted, true, '同意隐私政策后应持久化至 Preferences');

    const emptySnap = AnalyticsEngine.buildWidgetSnapshot(app.getRecords(), app.getReminders(), false);
    assert.equal(emptySnap.receivedText, '¥0');
    assert.equal(emptySnap.givenText, '¥0');
    assert.equal(emptySnap.netText, '¥0');
    assert.equal(emptySnap.nextEventTitle, '近期暂无日程提醒');
  });

  await test('模块1 - 专题收礼礼簿 CRUD、挂接礼金记录及删除礼簿保留记录', async () => {
    const curYear = DateUtil.extractYear(DateUtil.todayStr());

    // 先创建两本常驻测试礼簿与真实往来明细供后续统计/CSV/云备份全链路验证
    const weddingBook = new GiftBook();
    weddingBook.title = '婚礼答谢礼簿';
    weddingBook.category = '婚礼';
    weddingBook.eventDate = \`\${curYear}-05-18\`;
    weddingBook.coverColor = '#B82925';
    const savedWedding = await app.saveBook(weddingBook);

    const houseBook = new GiftBook();
    houseBook.title = '乔迁暖居礼簿';
    houseBook.category = '乔迁';
    houseBook.eventDate = \`\${curYear}-10-03\`;
    houseBook.coverColor = '#276B59';
    const savedHouse = await app.saveBook(houseBook);

    const recA = new GiftRecord();
    recA.direction = GiftDirection.RECEIVE;
    recA.bookId = savedWedding.id;
    recA.contactName = '赵启明';
    recA.relationGroup = '同事';
    recA.category = '婚礼';
    recA.amount = 1000;
    recA.eventDate = \`\${curYear}-05-18\`;
    recA.repayStatus = RepayStatus.PENDING;
    await app.saveRecord(recA);

    const recB = new GiftRecord();
    recB.direction = GiftDirection.RECEIVE;
    recB.bookId = savedHouse.id;
    recB.contactName = '钱思远';
    recB.relationGroup = '朋友';
    recB.category = '乔迁';
    recB.amount = 800;
    recB.eventDate = \`\${curYear}-10-03\`;
    recB.repayStatus = RepayStatus.NONE;
    await app.saveRecord(recB);

    const book = new GiftBook();
    book.title = '宝宝满月喜宴礼簿';
    book.category = '满月';
    book.eventDate = \`\${curYear}-11-11\`;
    book.coverColor = '#A67832';
    book.note = '金桂堂二楼';
    const savedBook = await app.saveBook(book);
    assert.ok(savedBook.id.startsWith('book_'));
    assert.ok(savedBook.lunarDate.length > 0);

    const rec = new GiftRecord();
    rec.direction = GiftDirection.RECEIVE;
    rec.bookId = savedBook.id;
    rec.contactName = '陆景明';
    rec.relationGroup = '同学';
    rec.category = '满月';
    rec.amount = 666;
    rec.eventDate = \`\${curYear}-11-11\`;
    rec.repayStatus = RepayStatus.PENDING;
    const savedRec = await app.saveRecord(rec);
    assert.ok(savedRec.contactId.length > 0, '记账时应自动创建并关联新亲友档案');
    assert.equal(app.getContactById(savedRec.contactId)?.name, '陆景明');

    const summaries = AnalyticsEngine.computeBookSummaries(app.getBooks(), app.getRecords());
    const foundSum = summaries.find((s) => s.book.id === savedBook.id);
    assert.ok(foundSum);
    assert.equal(foundSum.totalAmount, 666);
    assert.equal(foundSum.recordCount, 1);

    // 删除礼簿后记录保留且 bookId 置空
    await app.deleteBook(savedBook.id);
    assert.equal(app.getBookById(savedBook.id), null);
    const detached = app.getRecordById(savedRec.id);
    assert.ok(detached);
    assert.equal(detached.bookId, '');
    assert.equal(detached.amount, 666);
  });

  await test('模块2 - 亲友双向往来聚合、资料改名级联同步与待还礼三态切换', async () => {
    const targetContact = app.getContacts().find((c) => c.name === '陆景明');
    assert.ok(targetContact);
    const updatedContact = targetContact.clone();
    updatedContact.name = '陆景明（大学班长）';
    updatedContact.relationGroup = '朋友';
    updatedContact.phone = '13999990000';
    await app.saveContact(updatedContact);

    // 所有关联礼金记录应同步更新姓名和分组
    const linkedRecs = app.getRecords().filter((r) => r.contactId === updatedContact.id);
    assert.equal(linkedRecs.length, 1);
    assert.equal(linkedRecs[0].contactName, '陆景明（大学班长）');
    assert.equal(linkedRecs[0].relationGroup, '朋友');

    // 给 TA 回礼 800 元，检验净差额 = 666 - 800 = -134
    const repayRec = new GiftRecord();
    repayRec.direction = GiftDirection.GIVE;
    repayRec.contactId = updatedContact.id;
    repayRec.contactName = updatedContact.name;
    repayRec.relationGroup = updatedContact.relationGroup;
    repayRec.category = '乔迁';
    repayRec.amount = 800;
    repayRec.eventDate = \`\${DateUtil.extractYear(DateUtil.todayStr())}-12-01\`;
    await app.saveRecord(repayRec);

    const summaries = AnalyticsEngine.computeContactSummaries(app.getContacts(), app.getRecords());
    const luSum = summaries.find((s) => s.contact.id === updatedContact.id);
    assert.ok(luSum);
    assert.equal(luSum.totalReceived, 666);
    assert.equal(luSum.totalGiven, 800);
    assert.equal(luSum.netBalance, -134);
    assert.equal(luSum.pendingRepayCount, 1);

    // 切换还礼状态: PENDING -> REPAID -> NONE -> PENDING
    const s1 = await app.toggleRepayStatus(linkedRecs[0].id);
    assert.equal(s1, RepayStatus.REPAID);
    const afterRepaidSum = AnalyticsEngine.computePendingRepaySummary(app.getRecords());
    const s2 = await app.toggleRepayStatus(linkedRecs[0].id);
    assert.equal(s2, RepayStatus.NONE);
    const s3 = await app.toggleRepayStatus(linkedRecs[0].id);
    assert.equal(s3, RepayStatus.PENDING);

    // 验证待还人情清单专页的汇总、搜索、动态事由筛选与排序
    const pendingSum = AnalyticsEngine.computePendingRepaySummary(app.getRecords());
    assert.equal(pendingSum.count, afterRepaidSum.count + 1);
    assert.equal(Math.round((pendingSum.totalAmount - afterRepaidSum.totalAmount) * 100) / 100, 666);
    const chips = AnalyticsEngine.buildPendingCategoryChips(app.getRecords());
    assert.equal(chips[0].key, 'ALL');
    assert.equal(chips[0].count, pendingSum.count);
    const luSearch = AnalyticsEngine.filterAndSortPendingRepay(app.getRecords(), '大学班长', '满月', 'amount_desc');
    assert.equal(luSearch.length, 1);
    assert.equal(luSearch[0].amount, 666);

    // 验证编辑记录修改亲友姓名时自动重绑正确亲友（不张冠李戴）+ 删除亲友档案事务化解除关联且保留历史礼金记录
    const editCopy = linkedRecs[0].clone();
    const oldContactId = editCopy.contactId;
    editCopy.contactName = '陆景行改名测试';
    const relinkedRec = await app.saveRecord(editCopy);
    assert.notEqual(relinkedRec.contactId, oldContactId, '编辑记录修改亲友姓名后应重绑到对应新亲友档案');
    const tempContactId = relinkedRec.contactId;
    assert.ok(app.getContactById(tempContactId) !== null);

    await app.deleteContact(tempContactId);
    assert.equal(app.getContactById(tempContactId), null, '删除亲友档案后应从 contacts 表移除');
    const preservedRec = app.getRecordById(relinkedRec.id);
    assert.ok(preservedRec !== null, '删除亲友档案后历史礼金记录必须完整保留');
    assert.equal(preservedRec!.contactId, '', '删除亲友档案后关联记录的 contactId 应清空防悬空引用');
    // 还原原姓名供后续模块统计一致
    const restoreCopy = preservedRec!.clone();
    restoreCopy.contactName = '陆景行';
    await app.saveRecord(restoreCopy);

    // 验证 CSV 导出文件名安全过滤非法路径字符
    assert.equal(BackupService.sanitizeFileNamePart('2026/05:婚礼*?簿', 'fallback'), '2026_05_婚礼__簿');
    assert.equal(BackupService.sanitizeFileNamePart('   ', 'fallback'), 'fallback');
  });

  await test('模块3 - 年度统计看板、事由圆环占比、12月趋势与 Top 排行一致性', async () => {
    const curYear = DateUtil.extractYear(DateUtil.todayStr());
    const recs = app.getRecords();
    const overview = AnalyticsEngine.computeOverview(recs, curYear);
    const monthly = AnalyticsEngine.computeMonthlyTrend(recs, curYear);
    const sumMonthRecv = Math.round(monthly.reduce((a, m) => a + m.received, 0) * 100) / 100;
    const sumMonthGive = Math.round(monthly.reduce((a, m) => a + m.given, 0) * 100) / 100;
    assert.equal(sumMonthRecv, overview.totalReceived, '12个月收礼之和应严格等于年度收礼总额');
    assert.equal(sumMonthGive, overview.totalGiven, '12个月随礼之和应严格等于年度随礼总额');

    const cats = AnalyticsEngine.computeCategoryBreakdown(recs, 'ALL', curYear);
    const catRatioSum = cats.reduce((a, c) => a + c.ratio, 0);
    assert.ok(Math.abs(catRatioSum - 1) < 0.0001, '事由占比之和应为 100%');

    const top = AnalyticsEngine.computeTopContacts(app.getContacts(), recs, curYear, 5);
    assert.ok(top.length > 0 && top.length <= 5);
    for (let i = 1; i < top.length; i++) {
      assert.ok(top[i - 1].totalAmount >= top[i].totalAmount, '排行榜应按往来总额降序');
    }
  });

  await test('模块4 - 喜事提醒创建、系统代理提醒调度（含当天晚于9点场景）与一键转记账', async () => {
    const today = DateUtil.todayStr();
    const ev = new ReminderEvent();
    ev.title = '张文博新居入伙';
    ev.contactName = '张文博';
    ev.relationGroup = '邻里';
    ev.category = '乔迁';
    ev.eventDate = DateUtil.addDays(today, 5);
    ev.plannedAmount = 600;
    ev.advanceDays = 2;
    const savedEv = await app.saveReminder(ev, ctx);
    assert.ok(savedEv.systemReminderId >= 100, '应成功发布系统代理提醒');
    assert.ok(mockHarness.publishedReminders.has(savedEv.systemReminderId));

    // 测试当天 advanceDays=0 场景（无论当前几点均不应因早于09:00而发布失败）
    const todayEv = new ReminderEvent();
    todayEv.title = '今日压岁红包备忘';
    todayEv.contactName = '外甥';
    todayEv.relationGroup = '亲戚';
    todayEv.category = '压岁';
    todayEv.eventDate = today;
    todayEv.plannedAmount = 500;
    todayEv.advanceDays = 0;
    const savedToday = await app.saveReminder(todayEv, ctx);
    assert.ok(savedToday.systemReminderId >= 100, '当天喜事提醒即使已过上午9点也应自动调整到未来时间成功发布');

    // 验证月历网格翻月定位与有事日期实时标记（保存后立即可见待办喜事标记点）
    const evParts = DateUtil.parseDateParts(savedEv.eventDate);
    const beforeGrid = CalendarHelper.buildMonthGrid(
      evParts.year,
      evParts.month,
      today,
      app.getReminders(),
      app.getRecords(),
      app.getBooks()
    );
    const beforeEvCell = beforeGrid.find((c) => c.dateStr === savedEv.eventDate);
    assert.ok(beforeEvCell, '月历应包含提醒目标日期格');
    assert.equal(beforeEvCell.hasReminder, true, '有待办喜事的日期必须标记 hasReminder=true');
    assert.ok(CalendarHelper.filterRemindersByDate(app.getReminders(), savedEv.eventDate).some((r) => r.id === savedEv.id));

    // 一键转记账应生成随礼记录、标记提醒为 DONE 并取消系统代理提醒
    const beforeCount = app.getRecords().length;
    const converted = await app.convertReminderToRecord(savedEv.id);
    assert.ok(converted);
    assert.equal(converted.direction, GiftDirection.GIVE);
    assert.equal(converted.amount, 600);
    assert.equal(app.getRecords().length, beforeCount + 1);
    assert.equal(app.getReminderById(savedEv.id)?.status, ReminderStatus.DONE);
    assert.equal(mockHarness.publishedReminders.has(savedEv.systemReminderId), false, '完成后应取消原系统代理提醒');

    // 转换后月历标记应自动切换：提醒变为已办，且当日同步出现礼金标记点
    const afterGrid = CalendarHelper.buildMonthGrid(
      evParts.year,
      evParts.month,
      today,
      app.getReminders(),
      app.getRecords(),
      app.getBooks()
    );
    const afterEvCell = afterGrid.find((c) => c.dateStr === savedEv.eventDate);
    assert.ok(afterEvCell);
    assert.equal(afterEvCell.hasDoneReminder, true, '转记账后目标日期应标记已办提醒');
    const convertedParts = DateUtil.parseDateParts(converted.eventDate);
    const recGrid = CalendarHelper.buildMonthGrid(
      convertedParts.year,
      convertedParts.month,
      today,
      app.getReminders(),
      app.getRecords(),
      app.getBooks()
    );
    const recCell = recGrid.find((c) => c.dateStr === converted.eventDate);
    assert.ok(recCell && recCell.hasRecord, '转记账生成的随礼记录日期应在月历上标记 hasRecord=true');

    await app.deleteReminder(savedToday.id);
    assert.equal(mockHarness.publishedReminders.has(savedToday.systemReminderId), false);
  });

  await test('模块5 - 隐私锁 PIN、生物识别认证、脱敏模式与 JSON/CSV 端到端导出恢复', async () => {
    // 设置 4 位 PIN 并校验（验证 CryptoArchitectureKit CSPRNG 生成 32 位十六进制盐且每次随机不同）
    await privacy.setPinCode('1357');
    const firstSalt = privacy.getSettings().pinSalt;
    const firstHash = privacy.getSettings().pinHash;
    assert.match(firstSalt, /^[0-9a-f]{32}$/, 'CSPRNG 生成的 PIN 盐应为 32 位十六进制字符串');
    await privacy.setPinCode('1357');
    const secondSalt = privacy.getSettings().pinSalt;
    const secondHash = privacy.getSettings().pinHash;
    assert.notEqual(secondSalt, firstSalt, '两次设置相同 PIN 应生成不同的随机盐');
    assert.notEqual(secondHash, firstHash, '随机盐不同时哈希值应不同');
    assert.equal(privacy.hasPinConfigured(), true);
    assert.equal(privacy.verifyPinCode('1357'), true);
    assert.equal(privacy.verifyPinCode('2468'), false);
    assert.equal(privacy.getSettings().appLockEnabled, true);

    // 系统生物识别成功与取消分支，并校验传入 16 字节随机 challenge
    mockHarness.lastAuthChallenge = null;
    mockHarness.biometricResultCode = 12500000;
    const bioOk = await privacy.authenticateWithSystemBiometric();
    assert.equal(bioOk.success, true);
    assert.ok(mockHarness.lastAuthChallenge && mockHarness.lastAuthChallenge.length === 16, 'userAuth challenge 应为 16 字节 Uint8Array');

    mockHarness.biometricResultCode = 12500003;
    const bioCancel = await privacy.authenticateWithSystemBiometric();
    assert.equal(bioCancel.success, false);

    // CSPRNG 不可用异常回退验证：不应崩溃，仍能正常设置/校验 PIN 并拉起生物识别
    mockHarness.failCsprng = true;
    try {
      await privacy.setPinCode('9753');
      assert.equal(privacy.verifyPinCode('9753'), true, 'CSPRNG 回退路径应正常完成 PIN 哈希校验');
      assert.equal(privacy.verifyPinCode('1357'), false);
      mockHarness.lastAuthChallenge = null;
      mockHarness.biometricResultCode = 12500000;
      const fallbackBio = await privacy.authenticateWithSystemBiometric();
      assert.equal(fallbackBio.success, true);
      assert.ok(mockHarness.lastAuthChallenge && mockHarness.lastAuthChallenge.length === 16, '回退路径 challenge 仍应为 16 字节');
    } finally {
      mockHarness.failCsprng = false;
    }
    await privacy.setPinCode('1357');

    // RdbReadUtil.closeResultSet 公共工具安全校验（null / 正常关闭 / close 抛错吞异常）
    RdbReadUtil.closeResultSet(null, 'TestDao');
    let closedFlag = false;
    RdbReadUtil.closeResultSet({ close: () => { closedFlag = true; } } as any, 'TestDao');
    assert.equal(closedFlag, true, 'closeResultSet 应调用句柄 close()');
    RdbReadUtil.closeResultSet({ close: () => { throw new Error('already closed'); } } as any, 'TestDao');

    // 导出 JSON 全量备份 -> 清空数据 -> 覆盖恢复 -> 数量完全还原
    const beforeBooks = app.getBooks().length;
    const beforeRecords = app.getRecords().length;
    const beforeContacts = app.getContacts().length;
    const beforeReminders = app.getReminders().length;

    mockHarness.pickerSaveTarget = path.join(ioDir, 'backup.json');
    const jsonUri = await BackupService.exportJsonBackup(ctx, app.buildBackupPayload());
    assert.equal(jsonUri, mockHarness.pickerSaveTarget);
    assert.ok(fs.existsSync(jsonUri));
    const jsonBackupTs = Date.now();
    await privacy.recordManualBackup('JSON', jsonBackupTs);
    await privacy.reloadSettings();
    assert.equal(privacy.getSettings().lastManualBackupAt, jsonBackupTs);
    assert.equal(privacy.getSettings().lastManualBackupType, 'JSON');

    await app.clearAllData();
    assert.equal(app.getRecords().length, 0);
    assert.equal(app.getBooks().length, 0);

    mockHarness.pickerSelectTarget = jsonUri;
    const readJson = await BackupService.pickTextFile(ctx, ['.json']);
    assert.ok(readJson);
    const importSum = await app.importJsonBackup(readJson, true);
    assert.equal(importSum.booksCount, beforeBooks);
    assert.equal(importSum.recordsCount, beforeRecords);
    assert.equal(importSum.contactsCount, beforeContacts);
    assert.equal(importSum.remindersCount, beforeReminders);

    // 导出 CSV -> 清空 -> 从 CSV 批量导入（含 UTF-8 BOM 与礼簿名自动还原）
    mockHarness.pickerSaveTarget = path.join(ioDir, 'records.csv');
    const csvUri = await BackupService.exportCsvRecords(ctx, app.getRecords(), app.getBooks());
    const csvContent = fs.readFileSync(csvUri, 'utf8');
    assert.ok(csvContent.startsWith('\\uFEFF'));
    const csvBackupTs = jsonBackupTs + 1000;
    await privacy.recordManualBackup('CSV', csvBackupTs);
    await privacy.reloadSettings();
    assert.equal(privacy.getSettings().lastManualBackupAt, csvBackupTs);
    assert.equal(privacy.getSettings().lastManualBackupType, 'CSV');

    await app.clearAllData();
    mockHarness.pickerSelectTarget = csvUri;
    const readCsv = await BackupService.pickTextFile(ctx, ['.csv']);
    assert.ok(readCsv);
    const csvImport = await app.importCsvRecords(readCsv);
    assert.equal(csvImport.recordsCount, beforeRecords);
    assert.equal(csvImport.skippedCount, 0);
    assert.ok(app.getBooks().length >= 2, 'CSV 导入含礼簿名称列时应自动还原/关联收礼礼簿');

    // 主题皮肤切换与持久化验证
    await app.setThemeId('jade');
    await privacy.reloadSettings();
    assert.equal(privacy.getSettings().themeId, 'jade');
    await app.setThemeId('vermilion');
  });

  await test('模块6 - 桌面服务卡片（2×2 与 2×4）生命周期、尺寸记忆与脱敏同步', async () => {
    mockHarness.widgetUpdates.length = 0;
    const formAbility = new GiftWidgetFormAbility();

    // 添加 2×2 卡片（dimension = 2）与 2×4 卡片（dimension = 3）
    const initSmall = formAbility.onAddForm({
      parameters: {
        'ohos.extra.param.key.form_identity': 'form_2x2',
        'ohos.extra.param.key.form_dimension': 2
      }
    });
    assert.equal(initSmall.data.isWide, false, '2×2 卡片初始化 isWide 必须为 false');
    assert.equal(initSmall.data.nextEventDate, '点击快速记一笔', 'WidgetSnapshot 初始副文案应与原卡片一致');
    assert.equal(initSmall.data.nextEventDaysText, '礼记', 'WidgetSnapshot 初始角标文案应与原卡片一致');

    const initWide = formAbility.onAddForm({
      parameters: {
        'ohos.extra.param.key.form_identity': 'form_2x4',
        'ohos.extra.param.key.form_dimension': 3
      }
    });
    assert.equal(initWide.data.isWide, true, '2×4 卡片初始化 isWide 必须为 true');

    // 等待异步 DB 同步完成
    await new Promise((r) => setTimeout(r, 80));

    // 触发系统定时更新 onUpdateForm 与用户点击刷新 onFormEvent，校验 2×2 卡片尺寸不被覆盖为 true！
    mockHarness.widgetUpdates.length = 0;
    formAbility.onUpdateForm('form_2x2');
    formAbility.onFormEvent('form_2x4', '{"action":"refresh"}');
    await new Promise((r) => setTimeout(r, 80));

    const smallUpdate = mockHarness.widgetUpdates.find((u) => u.formId === 'form_2x2');
    const wideUpdate = mockHarness.widgetUpdates.find((u) => u.formId === 'form_2x4');
    assert.ok(smallUpdate, '2×2 卡片应收到更新推送');
    assert.ok(wideUpdate, '2×4 卡片应收到更新推送');
    assert.equal(smallUpdate.data.isWide, false, '2×2 卡片在 onUpdateForm 后仍须保持 isWide=false');
    assert.equal(wideUpdate.data.isWide, true, '2×4 卡片在 onFormEvent 后仍须保持 isWide=true');

    // 开启全局金额脱敏开关 -> 所有桌面卡片应实时收到 ¥ **** 且保留各自尺寸
    mockHarness.widgetUpdates.length = 0;
    await app.setAmountMasked(true);
    const smallMasked = mockHarness.widgetUpdates.find((u) => u.formId === 'form_2x2');
    const wideMasked = mockHarness.widgetUpdates.find((u) => u.formId === 'form_2x4');
    assert.ok(smallMasked && wideMasked);
    assert.equal(smallMasked.data.netText, '¥ ****');
    assert.equal(smallMasked.data.isWide, false, '脱敏推送后 2×2 卡片仍须保持 isWide=false');
    assert.equal(wideMasked.data.receivedText, '¥ ****');
    assert.equal(wideMasked.data.isWide, true);

    // FormKit 16501002（卡片数量达到上限）不得误删有效卡片 ID
    mockHarness.maxFormsWidgetIds.add('form_2x4');
    await app.setAmountMasked(false);
    assert.equal((await privacy.getFormIds()).includes('form_2x4'), true, '16501002 不得误删有效卡片 ID');
    mockHarness.maxFormsWidgetIds.delete('form_2x4');

    // 失效卡片（16501001）自动清理
    mockHarness.invalidWidgetIds.add('form_2x2');
    await app.setAmountMasked(false);
    const remainingIds = await privacy.getFormIds();
    assert.equal(remainingIds.includes('form_2x2'), false, '失效的卡片 ID 应自动清理');
    assert.equal(remainingIds.includes('form_2x4'), true);

    formAbility.onRemoveForm('form_2x4');
    await new Promise((r) => setTimeout(r, 50));
    assert.equal((await privacy.getFormIds()).includes('form_2x4'), false);
  });

  await test('生命周期 - EntryAbility 卡片深链路由（含 postCardAction JSON params）、窗口加载与防误锁', async () => {
    const ability = new EntryAbility();
    ability.onCreate({ parameters: { targetPage: 'quick_give' } }, { launchReason: 1 });
    ability.onNewWant({ parameters: { targetPage: 'calendar' } }, { launchReason: 1 });
    assert.equal(AppStorage.get<string>(APP_STORAGE_WIDGET_ROUTE), 'calendar');

    // 验证真实 HarmonyOS postCardAction router 事件传入的 JSON 字符串 params 解析
    ability.onNewWant({ parameters: { params: '{"targetPage":"quick_receive"}' } }, { launchReason: 1 });
    assert.equal(AppStorage.get<string>(APP_STORAGE_WIDGET_ROUTE), 'quick_receive');

    // 验证 onWindowStageCreate 加载首页并设置系统栏（Promise 返回安全捕获）
    mockHarness.loadedPages.length = 0;
    mockHarness.statusBarProps = null;
    let keyboardAvoidModeApplied: number = -1;
    ability.onWindowStageCreate({
      loadContent: (page: string, cb: (err: any) => void) => {
        mockHarness.loadedPages.push(page);
        cb({ code: 0, message: '' });
      },
      getMainWindowSync: () => ({
        setWindowSystemBarProperties: async (props: any) => {
          mockHarness.statusBarProps = props;
        },
        getUIContext: () => ({
          setKeyboardAvoidMode: (mode: number) => {
            keyboardAvoidModeApplied = mode;
          }
        })
      })
    });
    await new Promise((r) => setTimeout(r, 40));
    assert.deepEqual(mockHarness.loadedPages, ['pages/Index']);
    assert.equal(mockHarness.statusBarProps?.statusBarColor, '#F8F4EC');
    assert.equal(keyboardAvoidModeApplied, 1, 'EntryAbility 应启用 KeyboardAvoidMode.RESIZE');

    // 已启用 PIN 锁，进入后台应自动落锁
    AppStorage.setOrCreate(APP_STORAGE_APP_LOCKED, false);
    AppStorage.setOrCreate('suppress_next_relock', false);
    ability.onBackground();
    assert.equal(AppStorage.get<boolean>(APP_STORAGE_APP_LOCKED), true);

    // 打开系统文件选择器前设置 suppress_next_relock，退后台不应锁屏
    AppStorage.setOrCreate(APP_STORAGE_APP_LOCKED, false);
    AppStorage.setOrCreate('suppress_next_relock', true);
    ability.onBackground();
    assert.equal(AppStorage.get<boolean>(APP_STORAGE_APP_LOCKED), false);
    assert.equal(AppStorage.get<boolean>('suppress_next_relock'), false);

    // 模拟未触发退后台即取消选择器（.then 分支主动归零 suppress_next_relock），随后退后台必须正常落锁
    AppStorage.setOrCreate(APP_STORAGE_APP_LOCKED, false);
    AppStorage.setOrCreate('suppress_next_relock', true);
    AppStorage.setOrCreate('suppress_next_relock', false);
    ability.onBackground();
    assert.equal(AppStorage.get<boolean>(APP_STORAGE_APP_LOCKED), true, '选择器返回重置防误锁标志后，下次退后台必须正常落锁');

    // 撤回隐私政策同意后：退后台不得触发隐私锁，且已保存账本数据完整留存；重新同意后恢复正常
    const recCountBeforeRevoke = app.getRecords().length;
    await app.revokePrivacyConsent();
    assert.equal(AppStorage.get<boolean>(APP_STORAGE_PRIVACY_CONSENTED), false);
    assert.equal(privacy.getSettings().privacyConsentAccepted, false);
    assert.equal(app.getRecords().length, recCountBeforeRevoke, '撤回隐私政策同意不得删除本地账本记录');
    AppStorage.setOrCreate(APP_STORAGE_APP_LOCKED, false);
    ability.onBackground();
    assert.equal(AppStorage.get<boolean>(APP_STORAGE_APP_LOCKED), false, '未同意隐私政策前退后台不得弹出隐私锁');
    await app.acceptPrivacyConsent();
    assert.equal(AppStorage.get<boolean>(APP_STORAGE_PRIVACY_CONSENTED), true);
  });

  await test('模块7 - 鸿蒙原生 BackupExtensionAbility（手机克隆/系统云备份、双通道自愈与新机数据净化）', async () => {
    const backupFilesDir = fs.mkdtempSync(path.join(os.tmpdir(), 'liji-backup-ext-'));
    const backupAbility = new GiftBackupExtensionAbility();
    backupAbility.context = { filesDir: backupFilesDir };

    // 准备带系统提醒 ID、旧机桌面卡片 ID、生物识别开启、脱敏开启的真实业务状态
    const futureRem = new ReminderEvent();
    futureRem.title = '克隆前待办喜宴';
    futureRem.contactName = '陈知行';
    futureRem.relationGroup = '同事';
    futureRem.category = '婚礼';
    futureRem.eventDate = DateUtil.addDays(DateUtil.todayStr(), 10);
    futureRem.plannedAmount = 800;
    futureRem.advanceDays = 1;
    const savedFutureRem = await app.saveReminder(futureRem, ctx);
    assert.ok(savedFutureRem.systemReminderId >= 100, '备份前应存在有效的旧机系统提醒 ID');

    await privacy.addFormId('old_phone_form_1', true);
    await privacy.setBiometricEnabled(true);
    await app.setAmountMasked(true);
    assert.equal((await privacy.getFormIds()).includes('old_phone_form_1'), true);
    assert.equal(privacy.getSettings().biometricEnabled, true);
    assert.equal(privacy.getSettings().amountMasked, true);

    const expectBooks = app.getBooks().length;
    const expectContacts = app.getContacts().length;
    const expectRecords = app.getRecords().length;
    const expectReminders = app.getReminders().length;
    assert.ok(expectBooks > 0 && expectRecords > 0 && expectReminders > 0);

    // 1. 触发系统备份 onBackupEx
    const backupResRaw = await backupAbility.onBackupEx('{"scene":"cloud_backup"}');
    const backupRes = JSON.parse(backupResRaw);
    assert.equal(backupRes.type, 'ErrorInfo');
    assert.equal(backupRes.errorCode, 0, 'onBackupEx 应返回 errorCode=0');
    assert.equal(backupRes.errorInfo, '');

    const snapshotPath = path.join(backupFilesDir, AppConstants.SYSTEM_SNAPSHOT_FILE);
    assert.ok(fs.existsSync(snapshotPath), 'onBackupEx 应在 filesDir 生成独立 JSON 自愈快照');
    const rdbBackupPath = path.join(path.dirname(mockHarness.dbPath), AppConstants.SYSTEM_RDB_BACKUP_NAME);
    assert.ok(fs.existsSync(rdbBackupPath), 'onBackupEx 应生成 SQLite 原生备份文件');

    await privacy.reloadSettings();
    assert.ok(privacy.getSettings().lastSystemBackupAt > 0, 'onBackupEx 后应持久化最近系统备份时间');

    // 2. 场景 A：模拟换机后主库为空，走 SQLite 原生备份恢复 + 旧机状态清理
    await app.clearAllData();
    assert.equal(app.getRecords().length, 0);
    assert.equal(privacy.getSettings().dataClearedByUser, true);

    const restoreResRaw1 = await backupAbility.onRestoreEx({ code: 1000000, name: '1.0.0' }, '{"scene":"phone_clone"}');
    const restoreRes1 = JSON.parse(restoreResRaw1);
    assert.equal(restoreRes1.type, 'ErrorInfo');
    assert.equal(restoreRes1.errorCode, 0, 'RDB 恢复场景 onRestoreEx 应返回 errorCode=0');

    await app.reloadAllFromDb();
    await privacy.reloadSettings();
    assert.equal(app.getBooks().length, expectBooks, 'RDB 恢复后礼簿数量应完全一致');
    assert.equal(app.getContacts().length, expectContacts, 'RDB 恢复后亲友数量应完全一致');
    assert.equal(app.getRecords().length, expectRecords, 'RDB 恢复后礼金记录数量应完全一致');
    assert.equal(app.getReminders().length, expectReminders, 'RDB 恢复后提醒数量应完全一致');
    for (const rem of app.getReminders()) {
      assert.equal(rem.systemReminderId, -1, '恢复后旧机系统提醒 ID 必须全部归零重置为 -1');
    }
    assert.equal((await privacy.getFormIds()).length, 0, '恢复后旧机桌面卡片 ID 必须清空');
    assert.equal(privacy.getSettings().biometricEnabled, false, '恢复后新机生物识别开关应重置为关闭');
    assert.equal(privacy.hasPinConfigured(), true, '恢复后自定义 4 位 PIN 密码应完整保留');
    assert.equal(privacy.verifyPinCode('1357'), true, '恢复后原 PIN 密码应仍可正常校验通过');
    assert.equal(privacy.getSettings().amountMasked, true, '恢复后脱敏偏好应完整保留');
    assert.equal(privacy.getSettings().dataClearedByUser, false, '恢复含业务数据时应清除 dataClearedByUser 标记');
    assert.ok(privacy.getSettings().lastSystemRestoreAt > 0, 'onRestoreEx 后应持久化最近系统恢复时间');

    // 3. 场景 B：模拟 SQLite 备份不可用时，回退至 filesDir 便携 JSON 快照完整自愈
    await app.clearAllData();
    assert.equal(app.getRecords().length, 0);
    mockHarness.failNextRdbRestore = true;
    let restoreResRaw2 = '';
    try {
      restoreResRaw2 = await backupAbility.onRestoreEx({ code: 1000000, name: '1.0.0' }, '{"scene":"cloud_restore"}');
    } finally {
      mockHarness.failNextRdbRestore = false;
    }
    const restoreRes2 = JSON.parse(restoreResRaw2);
    assert.equal(restoreRes2.type, 'ErrorInfo');
    assert.equal(restoreRes2.errorCode, 0, 'JSON 快照兜底自愈场景 onRestoreEx 应返回 errorCode=0');

    await app.reloadAllFromDb();
    assert.equal(app.getBooks().length, expectBooks, 'JSON 快照自愈后礼簿数量应完全一致');
    assert.equal(app.getContacts().length, expectContacts, 'JSON 快照自愈后亲友数量应完全一致');
    assert.equal(app.getRecords().length, expectRecords, 'JSON 快照自愈后礼金记录数量应完全一致');
    assert.equal(app.getReminders().length, expectReminders, 'JSON 快照自愈后提醒数量应完全一致');
    for (const rem of app.getReminders()) {
      assert.equal(rem.systemReminderId, -1, 'JSON 快照自愈后系统提醒 ID 必须为 -1');
    }

    fs.rmSync(backupFilesDir, { recursive: true, force: true });
    if (fs.existsSync(rdbBackupPath)) {
      fs.rmSync(rdbBackupPath, { force: true });
    }
  });

  await test('模块8 - 版本更新零数据丢失全链路演练（表结构迁移、失败回滚、降级兼容、事务保护与异常自愈）', async () => {
    const rdbHelper = RdbHelper.getInstance();
    const store = rdbHelper.getStore();
    const upgradeFilesDir = path.join(ioDir, 'upgrade_sandbox');
    fs.mkdirSync(upgradeFilesDir, { recursive: true });
    const upgradeCtx: Record<string, any> = { filesDir: upgradeFilesDir };

    // 1. 模拟已运行过旧版（v1.0.0 未写 user_version，值为 0）且存有真实用户记录
    await app.clearAllData();
    const userBook = new GiftBook();
    userBook.title = '真实升级留存礼簿';
    userBook.category = '婚礼';
    userBook.eventDate = '2026-06-06';
    const savedBook = await app.saveBook(userBook);

    const userRec = new GiftRecord();
    userRec.direction = GiftDirection.RECEIVE;
    userRec.bookId = savedBook.id;
    userRec.contactName = '陆景明';
    userRec.relationGroup = '亲戚';
    userRec.category = '婚礼';
    userRec.amount = 2888;
    userRec.eventDate = '2026-06-06';
    userRec.repayStatus = RepayStatus.PENDING;
    userRec.note = '绝不能在版本更新时丢失的关键数据';
    const savedRec = await app.saveRecord(userRec);

    store.version = 0;
    await privacy.recordAppVersion(900000, '0.9.0');
    (rdbHelper as any).store = null;
    (app as any).initialized = false;
    await app.init(upgradeCtx);
    const upgradedStore = rdbHelper.getStore();

    assert.equal(rdbHelper.getSchemaVersion(), 1, '旧版 user_version=0 升级启动后应平滑标记为 v1');
    assert.equal(app.getBooks().length, 1, '升级启动后不得误注入示例礼簿');
    assert.equal(app.getRecords().length, 1, '升级启动后用户记录应完整留存');
    assert.equal(app.getRecords()[0].amount, 2888);
    assert.equal(app.hasLocalSafetySnapshot(), true, '检测到版本更新后应自动生成本地原子升级保护快照');
    assert.equal(privacy.getSettings().lastAppVersionCode, AppConstants.APP_VERSION_CODE);
    const preUpgradeDbPath = path.join(path.dirname(mockHarness.dbPath), AppConstants.PRE_UPGRADE_RDB_BACKUP_NAME);
    assert.ok(fs.existsSync(preUpgradeDbPath), '升级前应自动留存 SQLite 安全备份文件');

    // 2. 模拟未来跨版本表结构增量升级 v1 -> v2（幂等新增列 + 自动备份 + 100% 保留历史行）
    await rdbHelper.ensureSchemaUpToDate(upgradedStore, 2, async (_rdb, toVer) => {
      if (toVer === 2) {
        await rdbHelper.addColumnIfMissing(AppConstants.TABLE_RECORDS, 'migration_tag', "TEXT DEFAULT ''");
        // 再次调用应幂等无报错
        await rdbHelper.addColumnIfMissing(AppConstants.TABLE_RECORDS, 'migration_tag', "TEXT DEFAULT ''");
      }
    });
    assert.equal(rdbHelper.getSchemaVersion(), 2, '迁移完成后数据库版本号应推进至 v2');
    assert.equal(await rdbHelper.hasColumn(AppConstants.TABLE_RECORDS, 'migration_tag'), true);
    await app.reloadAllFromDb();
    assert.equal(app.getRecords().length, 1, 'v1->v2 迁移后原记录数量应完整保留');
    assert.equal(app.getRecords()[0].id, savedRec.id);
    assert.equal(app.getRecords()[0].amount, 2888);

    // 3. 模拟升级脚本中途异常（v2 -> v3），验证事务自动回滚、版本号不推进且历史数据零损坏
    let migFailed = false;
    try {
      await rdbHelper.ensureSchemaUpToDate(upgradedStore, 3, async (rdb, toVer) => {
        if (toVer === 3) {
          await rdb.executeSql(\`UPDATE \${AppConstants.TABLE_RECORDS} SET amount = 1 WHERE id = '\${savedRec.id}'\`);
          throw new Error('Simulated v3 migration failure');
        }
      });
    } catch (_err) {
      migFailed = true;
    }
    assert.equal(migFailed, true, '失败的迁移步骤应抛出错误以便上层感知');
    assert.equal(rdbHelper.getSchemaVersion(), 2, '迁移失败回滚后版本号必须保持原值 v2');
    await app.reloadAllFromDb();
    assert.equal(app.getRecords()[0].amount, 2888, '事务回滚后原金额必须 100% 还原为 2888');

    // 4. 模拟降级打开场景（库版本 v2 > 应用目标 v1），验证降级保护不删表、不降版本号、数据完整可读
    await rdbHelper.ensureSchemaUpToDate(upgradedStore, 1);
    assert.equal(rdbHelper.getSchemaVersion(), 2, '降级场景禁止覆盖/降级数据库版本号');
    await app.reloadAllFromDb();
    assert.equal(app.getRecords().length, 1);
    assert.equal(app.getRecords()[0].contactName, '陆景明');

    // 5. 模拟覆盖恢复 JSON 中途写入失败，验证事务原子回滚保护原有全部数据不丢失
    const badReplacePayload = JSON.stringify({
      schemaVersion: 1,
      books: [],
      contacts: [],
      records: [
        { id: 'rec_ok_1', direction: 'GIVE', contactName: '甲', amount: 100, eventDate: '2026-07-01' },
        { id: 'rec_boom_rollback', direction: 'GIVE', contactName: '乙', amount: 200, eventDate: '2026-07-02' }
      ],
      reminders: []
    });
    mockHarness.failInsertOnId = 'rec_boom_rollback';
    let importRolledBack = false;
    try {
      await app.importJsonBackup(badReplacePayload, true);
    } catch (_err) {
      importRolledBack = true;
    } finally {
      mockHarness.failInsertOnId = '';
    }
    assert.equal(importRolledBack, true, '中途写入异常应中断导入并触发事务回滚');
    await app.reloadAllFromDb();
    assert.equal(app.getRecords().length, 1, '覆盖恢复失败回滚后原用户记录必须完整保留');
    assert.equal(app.getRecords()[0].contactName, '陆景明');
    assert.equal(app.getRecords()[0].amount, 2888);

    // 6. 模拟跨版本备份恢复：恢复旧版 v1 备份后自动触发 ensureSchemaUpToDate 校验
    const restoredOk = await rdbHelper.restoreDatabase(AppConstants.PRE_UPGRADE_RDB_BACKUP_NAME);
    assert.equal(restoredOk, true, 'restoreDatabase 应成功恢复升级前备份');
    assert.ok(rdbHelper.getSchemaVersion() >= AppConstants.DB_VERSION, '恢复后数据库版本号应自动同步至当前应用版本');
    await app.reloadAllFromDb();
    assert.equal(app.getRecords().length, 1);
    assert.equal(app.getRecords()[0].contactName, '陆景明');

    // 7. 模拟升级途中主库意外被清空（但并非用户主动清空）时，自动从本地升级安全快照自愈
    await rdbHelper.runInTransaction(async () => {
      await upgradedStore.executeSql(\`DELETE FROM \${AppConstants.TABLE_RECORDS}\`);
      await upgradedStore.executeSql(\`DELETE FROM \${AppConstants.TABLE_BOOKS}\`);
      await upgradedStore.executeSql(\`DELETE FROM \${AppConstants.TABLE_CONTACTS}\`);
      await upgradedStore.executeSql(\`DELETE FROM \${AppConstants.TABLE_REMINDERS}\`);
    });
    await privacy.recordAppVersion(999000, '0.9.9');
    (app as any).initialized = false;
    await app.init(upgradeCtx);
    assert.equal(app.getRecords().length, 1, '非主动清空的升级空库应自动从升级安全快照自愈恢复');
    assert.equal(app.getRecords()[0].contactName, '陆景明');
    assert.equal(app.getRecords()[0].amount, 2888);

    // 8. 模拟用户主动点击「清空全部账本记录」后再经历版本更新：绝不误复活旧数据或示例数据
    await app.clearAllData();
    assert.equal(app.getRecords().length, 0);
    assert.equal(app.hasLocalSafetySnapshot(), false, '用户主动清空后应同步清除本地升级快照');
    assert.equal(privacy.getSettings().dataClearedByUser, true);
    assert.equal(privacy.getSettings().privacyConsentAccepted, true, '清空账本记录不应重置用户已同意隐私政策的状态');

    await privacy.recordAppVersion(999500, '0.9.95');
    (app as any).initialized = false;
    await app.init(upgradeCtx);
    assert.equal(app.getBooks().length, 0, '主动清空后跨版本更新不得误注入示例礼簿');
    assert.equal(app.getRecords().length, 0, '主动清空后跨版本更新不得误复活已清空记录');
    assert.equal(AppStorage.get<boolean>(APP_STORAGE_PRIVACY_CONSENTED), true, '版本升级后已同意隐私政策状态应完整保留');

    fs.rmSync(upgradeFilesDir, { recursive: true, force: true });
    if (fs.existsSync(preUpgradeDbPath)) {
      fs.rmSync(preUpgradeDbPath, { force: true });
    }
  });

  await test('Wave 6 - 脱敏提醒通知、空 JSON 防误覆盖、非法 SQL 标识符拦截与并发 init 去重', async () => {
    const rdbHelper = RdbHelper.getInstance();

    // 1. 并发 init 去重
    (app as any).initialized = false;
    let initCalls = 0;
    const origReload = app.reloadAllFromDb.bind(app);
    (app as any).reloadAllFromDb = async () => {
      initCalls++;
      await new Promise((r) => setTimeout(r, 15));
      return await origReload();
    };
    try {
      await Promise.all([app.init(ctx), app.init(ctx)]);
    } finally {
      (app as any).reloadAllFromDb = origReload;
    }
    assert.equal(initCalls, 1, '并发调用 AppStateService.init() 应去重为一次初始化');

    // 2. 开启金额脱敏后发布系统代理提醒，通知内容不得泄露真实金额
    await app.setAmountMasked(true);
    const maskedRem = new ReminderEvent();
    maskedRem.title = '隐私脱敏提醒测试';
    maskedRem.contactName = '周明';
    maskedRem.relationGroup = '朋友';
    maskedRem.category = '婚礼';
    maskedRem.eventDate = DateUtil.addDays(DateUtil.todayStr(), 4);
    maskedRem.plannedAmount = 1688;
    maskedRem.advanceDays = 1;
    const savedMaskedRem = await app.saveReminder(maskedRem, ctx);
    const publishedReq = mockHarness.publishedReminders.get(savedMaskedRem.systemReminderId);
    assert.ok(publishedReq, '脱敏模式下应成功发布提醒');
    assert.ok(!String(publishedReq.content).includes('1688'), '脱敏模式下提醒通知不得泄露真实金额');
    assert.ok(String(publishedReq.content).includes('****'), '脱敏模式下提醒通知应展示脱敏金额');
    await app.setAmountMasked(false);

    // 3. replaceExisting = true 遇到空/无关 JSON 对象时必须拒绝并保留既有数据
    const book = new GiftBook();
    book.title = '防空覆盖保护簿';
    book.category = '婚礼';
    book.eventDate = DateUtil.todayStr();
    await app.saveBook(book);
    const beforeBooks = app.getBooks().length;
    const beforeRems = app.getReminders().length;
    let emptyRejected = false;
    try {
      await app.importJsonBackup('{"foo":"bar"}', true);
    } catch (_err) {
      emptyRejected = true;
    }
    assert.equal(emptyRejected, true, '空或无关 JSON 不得允许覆盖现有账本');
    assert.equal(app.getBooks().length, beforeBooks, '拒绝空 JSON 覆盖后礼簿必须完整保留');
    assert.equal(app.getReminders().length, beforeRems, '拒绝空 JSON 覆盖后提醒必须完整保留');

    // 4. RdbHelper 必须拦截非法 SQL 表名/列名标识符
    let badTableRejected = false;
    try {
      await rdbHelper.hasColumn('gift_records); DROP TABLE gift_records; --', 'id');
    } catch (_err) {
      badTableRejected = true;
    }
    assert.equal(badTableRejected, true, '非法表名标识符必须被拦截');
    let badColRejected = false;
    try {
      await rdbHelper.addColumnIfMissing(AppConstants.TABLE_RECORDS, 'bad-col;x', "TEXT DEFAULT ''");
    } catch (_err) {
      badColRejected = true;
    }
    assert.equal(badColRejected, true, '非法列名标识符必须被拦截');

    await app.clearAllData();
  });

  await test('Wave 7 - 跨进程 SQLite 卡片状态一致性、遗留偏好迁移与恢复清理', async () => {
    const rdbHelper = RdbHelper.getInstance();
    const formAbility = new GiftWidgetFormAbility();

    // 1. 写入脱敏开启与两张卡片元数据至 SQLite
    await app.setAmountMasked(true);
    await privacy.addFormId('form_cross_1', false);
    await privacy.addFormId('form_cross_2', true);

    // 2. 模拟 Preferences 跨进程缓存过期（内存中 cachedSettings 与 prefs 均为 false）
    const prefBag = mockHarness.prefsStore.get(AppConstants.PREFS_NAME);
    assert.ok(prefBag);
    prefBag.set(AppConstants.PREF_KEY_AMOUNT_MASKED, false);
    (privacy as any).cachedSettings.amountMasked = false;

    mockHarness.widgetUpdates.length = 0;
    formAbility.onUpdateForm('form_cross_1');
    await new Promise((r) => setTimeout(r, 80));
    const crossUpdate = mockHarness.widgetUpdates.find((u) => u.formId === 'form_cross_1');
    assert.ok(crossUpdate, 'form_cross_1 应收到更新推送');
    assert.equal(crossUpdate.data.netText, '¥ ****', '卡片进程应从 SQLite shared_settings 读取最新脱敏态，而非过期 Preferences');
    assert.equal(crossUpdate.data.isWide, false, 'form_cross_1 尺寸应保持 2×2 (isWide=false)');

    // 3. 模拟独立卡片进程尚未初始化 RDB 时触发 onRemoveForm
    (rdbHelper as any).store = null;
    formAbility.onRemoveForm('form_cross_2');
    await new Promise((r) => setTimeout(r, 80));
    assert.equal(rdbHelper.isInitialized(), true, 'onRemoveForm 应先初始化 RdbHelper');
    assert.equal((await privacy.getFormIds()).includes('form_cross_2'), false, 'form_cross_2 应已从 SQLite widget_forms 移除');
    assert.equal((await privacy.getFormIds()).includes('form_cross_1'), true);

    // 4. 模拟旧版 Preferences 卡片元数据一次性无缝迁移至 SQLite 且删除后不复活
    await privacy.clearAllFormIds();
    prefBag.set(AppConstants.PREF_KEY_FORM_IDS, JSON.stringify(['legacy_w1']));
    prefBag.set(AppConstants.PREF_KEY_FORM_DIMS, JSON.stringify([{ id: 'legacy_w1', isWide: false }]));
    const migratedIds = await privacy.getFormIds();
    assert.deepEqual(migratedIds, ['legacy_w1'], '遗留 Preferences 卡片 ID 应自动迁移至 SQLite');
    assert.equal(await privacy.getFormDimension('legacy_w1'), false, '遗留卡片尺寸应同步迁移');
    assert.equal(prefBag.get(AppConstants.PREF_KEY_FORM_IDS), '[]', '迁移后应清空遗留 Preferences 键防止删除后复活');
    await privacy.removeFormId('legacy_w1');
    assert.deepEqual(await privacy.getFormIds(), [], '删除已迁移卡片后不得复活');

    // 5. 系统恢复 onRestoreEx 应清空 SQLite widget_forms 且保留 shared_settings 脱敏偏好
    await privacy.addFormId('old_sqlite_form', true);
    assert.equal((await privacy.getFormIds()).includes('old_sqlite_form'), true);
    const backupFilesDir = fs.mkdtempSync(path.join(os.tmpdir(), 'liji-w7-restore-'));
    const backupAbility = new GiftBackupExtensionAbility();
    backupAbility.context = { filesDir: backupFilesDir };
    try {
      const resRaw = await backupAbility.onRestoreEx({ code: 1000000, name: '1.0.0' }, '{"scene":"phone_clone"}');
      assert.equal(JSON.parse(resRaw).errorCode, 0);
      assert.deepEqual(await privacy.getFormIds(), [], 'onRestoreEx 必须清空 SQLite widget_forms');
      assert.equal(await privacy.getSharedAmountMasked(), true, 'onRestoreEx 必须保留 shared_settings 脱敏开关');
    } finally {
      fs.rmSync(backupFilesDir, { recursive: true, force: true });
    }
    await app.setAmountMasked(false);
  });

  await test('Wave 8 - 批量粘贴原子导入、同名去重、异常回滚、多维排序与脱敏汇总', async () => {
    await app.clearAllData();
    const book = new GiftBook();
    book.title = '乔迁暖居专场';
    book.category = '乔迁';
    book.eventDate = '2026-10-08';
    const savedBook = await app.saveBook(book);

    const rawList = [
      '1. 陈明远 800 同事',
      '林语柔，1,200，朋友，现金',
      '陈明远 200 补记',
      '无效行',
      '苏晚晴600'
    ].join('\\n');
    const parsed = GiftTextParser.parseBatchText(
      rawList,
      GiftDirection.RECEIVE,
      '朋友',
      savedBook.category,
      savedBook.eventDate,
      savedBook.id
    );
    assert.equal(parsed.items.length, 4);
    assert.equal(parsed.skipped.length, 1);

    const imported = await app.saveRecordsBatch(parsed.items);
    assert.equal(imported, 4, '应单事务原子导入 4 笔');
    assert.equal(app.getRecords().length, 4);
    // 陈明远出现 2 次，只能建立 1 个亲友档案
    const chenContacts = app.getContacts().filter((c) => c.name === '陈明远');
    assert.equal(chenContacts.length, 1, '同批导入同名亲友必须去重复用同一档案');
    assert.equal(app.getContacts().length, 3);

    // 校验历史往来参考与排序
    const hint = AnalyticsEngine.getContactHistoryHint(app.getRecords(), '陈明远');
    assert.ok(hint !== null);
    assert.equal(hint.totalReceived, 1000);
    assert.equal(hint.recordCount, 2);

    const fAmtDesc = new RecordFilter();
    fAmtDesc.bookId = savedBook.id;
    fAmtDesc.sortMode = 'amount_desc';
    const sortedBookRecs = AnalyticsEngine.filterRecords(app.getRecords(), fAmtDesc);
    assert.equal(sortedBookRecs[0].contactName, '林语柔');
    assert.equal(sortedBookRecs[0].amount, 1200);
    assert.equal(sortedBookRecs[sortedBookRecs.length - 1].amount, 200);

    // 校验脱敏与明文对账汇总文本
    const plainSum = FormatUtil.buildBookShareSummary(savedBook.title, savedBook.category, savedBook.eventDate, savedBook.lunarDate, sortedBookRecs, false);
    assert.ok(plainSum.includes('¥2,800') && plainSum.includes('贰仟捌佰元整') && plainSum.includes('林语柔'));
    const maskedSum = FormatUtil.buildBookShareSummary(savedBook.title, savedBook.category, savedBook.eventDate, savedBook.lunarDate, sortedBookRecs, true);
    assert.ok(!maskedSum.includes('2,800') && !maskedSum.includes('1,200') && maskedSum.includes('¥ ****'));

    // 校验批量导入遇到非法记录时整批回滚不污染已有数据
    const badBatch = new GiftRecord();
    badBatch.contactName = '合法回滚测试';
    badBatch.amount = 500;
    badBatch.direction = GiftDirection.GIVE;
    badBatch.eventDate = '2026-10-09';
    const invalidRow = new GiftRecord();
    invalidRow.contactName = '';
    invalidRow.amount = 100;
    let rolledBack = false;
    try {
      await app.saveRecordsBatch([badBatch, invalidRow]);
    } catch (_err) {
      rolledBack = true;
    }
    assert.equal(rolledBack, true, '批内含非法记录必须抛错并回滚');
    assert.equal(app.getRecords().length, 4, '回滚后原 4 笔记录应完整保留');
    assert.equal(app.getContacts().length, 3, '回滚后不得残留新建亲友档案');

    await app.clearAllData();
  });

  await test('Wave 10 - 事务并发串行隔离、JSON 恢复重置提醒 ID 与脱敏切换重调度系统提醒', async () => {
    const rdbHelper = RdbHelper.getInstance();
    await app.clearAllData();

    // 1. 并发 runInTransaction 必须严格串行：事务 A 抛错回滚不得污染事务 B，事务 B 也不得把 A 的脏写提交
    let txAFailed = false;
    const txA = rdbHelper.runInTransaction(async () => {
      const s = rdbHelper.getStore();
      await s.executeSql(
        \`INSERT INTO \${AppConstants.TABLE_BOOKS} (id, title, category, event_date, lunar_date, cover_color, note, is_archived, created_at, updated_at) VALUES ('tx_fail_book', '回滚测试', '婚礼', '2026-11-01', '', '#B82925', '', 0, 1, 1)\`
      );
      await new Promise((r) => setTimeout(r, 20));
      throw new Error('txA simulated failure');
    }).catch(() => {
      txAFailed = true;
    });
    const txB = rdbHelper.runInTransaction(async () => {
      const s = rdbHelper.getStore();
      await s.executeSql(
        \`INSERT INTO \${AppConstants.TABLE_BOOKS} (id, title, category, event_date, lunar_date, cover_color, note, is_archived, created_at, updated_at) VALUES ('tx_ok_book', '保留测试', '乔迁', '2026-11-02', '', '#276B59', '', 0, 2, 2)\`
      );
    });
    await Promise.all([txA, txB]);
    assert.equal(txAFailed, true, 'txA 应抛出异常并触发回滚');
    await app.reloadAllFromDb();
    assert.equal(app.getBookById('tx_fail_book'), null, 'txA 失败回滚的礼簿不得残留');
    assert.ok(app.getBookById('tx_ok_book') !== null, '并发排队的 txB 礼簿应正常提交');

    // 2. importJsonBackup（覆盖与合并）必须重置 systemReminderId 为 -1，避免旧机 ID 冲突或误删新 ID
    const rem = new ReminderEvent();
    rem.title = '待切换脱敏提醒';
    rem.contactName = '顾北辰';
    rem.relationGroup = '同事';
    rem.category = '婚礼';
    rem.eventDate = DateUtil.addDays(DateUtil.todayStr(), 5);
    rem.plannedAmount = 1888;
    rem.advanceDays = 1;
    const savedRem = await app.saveReminder(rem, ctx);
    assert.ok(savedRem.systemReminderId >= 0);
    const beforeReq = mockHarness.publishedReminders.get(savedRem.systemReminderId);
    assert.ok(beforeReq && String(beforeReq.content).includes('1,888'), '初始明文提醒应含金额');

    // 3. 切换金额脱敏时应自动静默重调度已有提醒，避免锁屏通知泄露金额
    await app.setAmountMasked(true);
    const updatedAfterMask = app.getReminderById(savedRem.id);
    assert.ok(updatedAfterMask && updatedAfterMask.systemReminderId >= 0);
    const maskedReq = mockHarness.publishedReminders.get(updatedAfterMask.systemReminderId);
    assert.ok(maskedReq && !String(maskedReq.content).includes('1,888') && String(maskedReq.content).includes('****'), '开启脱敏后已注册系统提醒应同步更新为脱敏文本');
    await app.setAmountMasked(false);
    const updatedAfterUnmask = app.getReminderById(savedRem.id);
    assert.ok(updatedAfterUnmask && updatedAfterUnmask.systemReminderId >= 0);
    const unmaskedReq = mockHarness.publishedReminders.get(updatedAfterUnmask.systemReminderId);
    assert.ok(unmaskedReq && String(unmaskedReq.content).includes('1,888'), '关闭脱敏后已注册系统提醒应恢复金额显示');

    // 校验 JSON 恢复重置 systemReminderId 为 -1（覆盖恢复场景）
    const jsonPayload = JSON.stringify({
      schemaVersion: 1,
      books: [],
      contacts: [],
      records: [],
      reminders: [
        {
          id: 'rem_restore_id_test',
          title: '跨机恢复提醒',
          contactName: '苏宁',
          relationGroup: '朋友',
          category: '满月',
          eventDate: DateUtil.addDays(DateUtil.todayStr(), 10),
          plannedAmount: 600,
          advanceDays: 2,
          systemReminderId: savedRem.systemReminderId,
          status: 'UPCOMING',
          note: ''
        }
      ]
    });
    await app.importJsonBackup(jsonPayload, true);
    const restoredRem = app.getReminderById('rem_restore_id_test');
    assert.ok(restoredRem !== null);
    assert.equal(restoredRem.systemReminderId, -1, 'importJsonBackup 覆盖恢复后 systemReminderId 必须重置为 -1');

    await app.clearAllData();
  });

  fs.rmSync(ioDir, { recursive: true, force: true });
  if (fs.existsSync(mockHarness.dbPath)) {
    fs.rmSync(mockHarness.dbPath, { force: true });
  }

  console.log('\\n========================================');
  console.log(\`端到端集成测试完成：通过 \${passed} 项，失败 \${failed.length} 项\`);
  console.log('========================================\\n');
  if (failed.length > 0) {
    process.exit(1);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
`;

try {
  fs.writeFileSync(path.join(tmpDir, 'kit_mocks.ts'), KIT_MOCK_SOURCE, 'utf8');

  for (const rel of modulesToCopy) {
    const srcPath = path.join(ETS_ROOT, rel);
    const dstPath = path.join(tmpDir, rel.replace(/\.ets$/, '.ts'));
    fs.mkdirSync(path.dirname(dstPath), { recursive: true });
    let raw = fs.readFileSync(srcPath, 'utf8');
    const relDepth = path.dirname(dstPath).split(path.sep).length - tmpDir.split(path.sep).length;
    const prefixToRoot = relDepth === 0 ? './' : '../'.repeat(relDepth);
    // Redirect @kit.* imports to kit_mocks.ts
    raw = raw.replace(/from\s+['"]@kit\.[^'"]+['"]/g, `from '${prefixToRoot}kit_mocks.ts'`);
    // Append .ts to relative imports
    raw = raw.replace(/(from\s+['"])(\.[^'"]+)(['"])/g, (m, p1, spec, p3) => {
      if (spec.endsWith('.ts')) return m;
      return `${p1}${spec}.ts${p3}`;
    });
    fs.writeFileSync(dstPath, raw, 'utf8');
  }

  const runnerPath = path.join(tmpDir, 'run-e2e.ts');
  fs.writeFileSync(runnerPath, E2E_RUNNER_SOURCE, 'utf8');

  execFileSync(process.execPath, ['--experimental-transform-types', runnerPath], {
    cwd: tmpDir,
    stdio: 'inherit'
  });
} finally {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}
