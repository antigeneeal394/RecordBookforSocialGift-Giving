import { preferences } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { BackupExtensionAbility, BundleVersion, fileIo as fs } from '@kit.CoreFileKit';
import { AppConstants } from '../constants/AppConstants';
import { ContactDao } from '../database/ContactDao';
import { GiftBookDao } from '../database/GiftBookDao';
import { GiftRecordDao } from '../database/GiftRecordDao';
import { RdbHelper } from '../database/RdbHelper';
import { ReminderDao } from '../database/ReminderDao';
import { Contact } from '../model/Contact';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import { BackupPayload } from '../model/SettingsModel';
import { BackupCodec } from '../utils/BackupCodec';
import { DateUtil } from '../utils/DateUtil';
import { Logger } from '../utils/Logger';

interface BackupResultInfo {
  type: string;
  errorCode: number;
  errorInfo: string;
}

/**
 * 鸿蒙原生系统备份恢复扩展能力（支持华为手机克隆 + 系统整机云备份，零服务器零费用）
 * 严格遵循 BackupExtensionAbility 隔离约束：不引入 ArkUI / FormKit / BackgroundTasksKit / UserAuthenticationKit
 * - 备份阶段：SQLite 原生一致性落盘快照 + filesDir 便携 JSON 快照双保险，并记录系统备份时间
 * - 恢复阶段：校验 SQLite 数据完整性（必要时从 RDB 备份或 JSON 快照自愈），自动清理旧机失效卡片 ID / 提醒 ID / 生物识别标记
 */
export default class GiftBackupExtensionAbility extends BackupExtensionAbility {
  private bookDao: GiftBookDao = new GiftBookDao();
  private contactDao: ContactDao = new ContactDao();
  private recordDao: GiftRecordDao = new GiftRecordDao();
  private reminderDao: ReminderDao = new ReminderDao();

  async onBackupEx(backupInfo: string): Promise<string> {
    Logger.info('GiftBackupExtensionAbility', `onBackupEx start infoLen=${backupInfo.length}`);
    try {
      await RdbHelper.getInstance().init(this.context);

      const books: GiftBook[] = await this.bookDao.queryAll();
      const contacts: Contact[] = await this.contactDao.queryAll();
      const records: GiftRecord[] = await this.recordDao.queryAll();
      const reminders: ReminderEvent[] = await this.reminderDao.queryAll();

      // 1. 生成独立 JSON 快照存入 filesDir，作为跨版本/WAL 异常时的兜底自愈数据源
      const payload: BackupPayload = new BackupPayload();
      payload.exportedAt = DateUtil.todayStr();
      payload.books = books;
      payload.contacts = contacts;
      payload.records = records;
      payload.reminders = reminders;
      const jsonText: string = BackupCodec.encodeBackupJson(payload);
      this.writeSnapshotFile(this.getSnapshotFilePath(), jsonText);

      // 2. 触发 SQLite 原生一致备份（自动归并 WAL 日志）
      await RdbHelper.getInstance().backupDatabase(AppConstants.SYSTEM_RDB_BACKUP_NAME);

      // 3. 记录系统备份时间戳并刷盘 Preferences
      await this.updatePrefsOnBackup();

      Logger.info(
        'GiftBackupExtensionAbility',
        `onBackupEx completed: books=${books.length}, contacts=${contacts.length}, records=${records.length}, reminders=${reminders.length}`
      );
      return this.buildResultJson(0, '');
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      const errMsg: string = typeof err.message === 'string' && err.message.length > 0 ? err.message : 'backup failed';
      Logger.error('GiftBackupExtensionAbility', `onBackupEx error: code=${err.code}, msg=${errMsg}`);
      return this.buildResultJson(1, errMsg);
    }
  }

  async onRestoreEx(bundleVersion: BundleVersion, restoreInfo: string): Promise<string> {
    Logger.info(
      'GiftBackupExtensionAbility',
      `onRestoreEx start version=${bundleVersion.name}(${bundleVersion.code}) infoLen=${restoreInfo.length}`
    );
    try {
      await RdbHelper.getInstance().init(this.context);

      let totalCount: number = await this.countAllEntities();

      // 若系统恢复后主库为空，优先尝试 SQLite 原生备份恢复
      if (totalCount === 0) {
        const rdbRestored: boolean = await RdbHelper.getInstance().restoreDatabase(AppConstants.SYSTEM_RDB_BACKUP_NAME);
        if (rdbRestored) {
          totalCount = await this.countAllEntities();
        }
      }

      // 若 SQLite 仍为空，回退读取 filesDir 中的便携 JSON 快照重建全部表数据
      if (totalCount === 0) {
        const recovered: number = await this.restoreFromSnapshotFile();
        totalCount += recovered;
      }

      // 新设备环境清理：重置旧设备的系统代理提醒 ID（旧设备 reminderId 在新机无效）
      const restoredReminders: ReminderEvent[] = await this.reminderDao.queryAll();
      for (let i: number = 0; i < restoredReminders.length; i++) {
        const rem: ReminderEvent = restoredReminders[i];
        if (rem.systemReminderId >= 0) {
          await this.reminderDao.updateSystemReminderId(rem.id, -1);
        }
      }

      // 清理旧设备的桌面卡片绑定与生物识别授权状态，保留 PIN 密码与脱敏偏好
      await this.sanitizePrefsOnRestore(totalCount > 0);

      Logger.info('GiftBackupExtensionAbility', `onRestoreEx completed: restoredEntities=${totalCount}`);
      return this.buildResultJson(0, '');
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      const errMsg: string = typeof err.message === 'string' && err.message.length > 0 ? err.message : 'restore failed';
      Logger.error('GiftBackupExtensionAbility', `onRestoreEx error: code=${err.code}, msg=${errMsg}`);
      return this.buildResultJson(1, errMsg);
    }
  }

  private getSnapshotFilePath(): string {
    return `${this.context.filesDir}/${AppConstants.SYSTEM_SNAPSHOT_FILE}`;
  }

  private async countAllEntities(): Promise<number> {
    const books: GiftBook[] = await this.bookDao.queryAll();
    const contacts: Contact[] = await this.contactDao.queryAll();
    const records: GiftRecord[] = await this.recordDao.queryAll();
    const reminders: ReminderEvent[] = await this.reminderDao.queryAll();
    return books.length + contacts.length + records.length + reminders.length;
  }

  private writeSnapshotFile(filePath: string, content: string): void {
    let file: fs.File | null = null;
    try {
      file = fs.openSync(filePath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, content);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('GiftBackupExtensionAbility', `writeSnapshotFile failed: code=${err.code}, msg=${err.message}`);
    } finally {
      if (file !== null) {
        try {
          fs.closeSync(file);
        } catch (_closeErr) {
          Logger.warn('GiftBackupExtensionAbility', 'Failed to close snapshot file after write');
        }
      }
    }
  }

  private readSnapshotFile(filePath: string): string | null {
    try {
      if (!fs.accessSync(filePath)) {
        return null;
      }
    } catch (_accessErr) {
      return null;
    }

    let file: fs.File | null = null;
    try {
      file = fs.openSync(filePath, fs.OpenMode.READ_ONLY);
      const stat: fs.Stat = fs.statSync(file.fd);
      const size: number = stat.size;
      if (size <= 0) {
        return null;
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const readLen: number = fs.readSync(file.fd, buffer);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      return decoder.decodeToString(new Uint8Array(buffer, 0, readLen));
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('GiftBackupExtensionAbility', `readSnapshotFile failed: code=${err.code}, msg=${err.message}`);
      return null;
    } finally {
      if (file !== null) {
        try {
          fs.closeSync(file);
        } catch (_closeErr) {
          Logger.warn('GiftBackupExtensionAbility', 'Failed to close snapshot file after read');
        }
      }
    }
  }

  private async restoreFromSnapshotFile(): Promise<number> {
    const raw: string | null = this.readSnapshotFile(this.getSnapshotFilePath());
    if (raw === null || raw.trim().length === 0) {
      return 0;
    }
    const payload: BackupPayload = BackupCodec.decodeBackupJson(raw);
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
    return payload.books.length + payload.contacts.length + payload.records.length + payload.reminders.length;
  }

  private async updatePrefsOnBackup(): Promise<void> {
    try {
      const prefs: preferences.Preferences = await preferences.getPreferences(this.context, AppConstants.PREFS_NAME);
      await prefs.put(AppConstants.PREF_KEY_LAST_SYSTEM_BACKUP_AT, Date.now());
      await prefs.flush();
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('GiftBackupExtensionAbility', `updatePrefsOnBackup ignored: code=${err.code}`);
    }
  }

  private async sanitizePrefsOnRestore(hasRestoredData: boolean): Promise<void> {
    try {
      const prefs: preferences.Preferences = await preferences.getPreferences(this.context, AppConstants.PREFS_NAME);
      await prefs.put(AppConstants.PREF_KEY_FORM_IDS, '[]');
      await prefs.put(AppConstants.PREF_KEY_FORM_DIMS, '[]');
      await prefs.put(AppConstants.PREF_KEY_BIOMETRIC_ENABLED, false);
      if (hasRestoredData) {
        await prefs.put(AppConstants.PREF_KEY_SAMPLE_SEEDED, true);
      }
      await prefs.put(AppConstants.PREF_KEY_LAST_SYSTEM_RESTORE_AT, Date.now());
      await prefs.flush();
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('GiftBackupExtensionAbility', `sanitizePrefsOnRestore ignored: code=${err.code}`);
    }
  }

  private buildResultJson(errorCode: number, errorInfo: string): string {
    const result: BackupResultInfo = {
      type: 'ErrorInfo',
      errorCode: errorCode,
      errorInfo: errorInfo
    };
    return JSON.stringify(result);
  }
}
