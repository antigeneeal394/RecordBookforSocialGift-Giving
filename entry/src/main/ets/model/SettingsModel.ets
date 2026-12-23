import { GiftBook } from './GiftBook';
import { Contact } from './Contact';
import { GiftRecord } from './GiftRecord';
import { ReminderEvent } from './ReminderEvent';

export class PrivacySettings {
  amountMasked: boolean = false;
  appLockEnabled: boolean = false;
  biometricEnabled: boolean = false;
  pinHash: string = '';
  pinSalt: string = '';
  privacyConsentAccepted: boolean = false;
  dataClearedByUser: boolean = false;
  lastAppVersionCode: number = 0;
  lastAppVersionName: string = '';
  lastSystemBackupAt: number = 0;
  lastSystemRestoreAt: number = 0;
  lastManualBackupAt: number = 0;
  lastManualBackupType: string = '';
  themeId: string = 'vermilion';
}

export class LatestBackupInfo {
  hasBackup: boolean = false;
  timestamp: number = 0;
  channelLabel: string = '';

  static resolve(settings: PrivacySettings): LatestBackupInfo {
    const info: LatestBackupInfo = new LatestBackupInfo();
    const sysTs: number = settings.lastSystemBackupAt > 0 ? settings.lastSystemBackupAt : 0;
    const manTs: number = settings.lastManualBackupAt > 0 ? settings.lastManualBackupAt : 0;
    if (sysTs <= 0 && manTs <= 0) {
      return info;
    }
    info.hasBackup = true;
    if (sysTs >= manTs) {
      info.timestamp = sysTs;
      info.channelLabel = '系统云备份 / 手机克隆';
    } else {
      info.timestamp = manTs;
      info.channelLabel = settings.lastManualBackupType === 'CSV' ? 'CSV 表格导出' : 'JSON 离线备份';
    }
    return info;
  }
}

export class BackupPayload {
  schemaVersion: number = 1;
  appName: string = '礼记·人情簿';
  exportedAt: string = '';
  books: GiftBook[] = [];
  contacts: Contact[] = [];
  records: GiftRecord[] = [];
  reminders: ReminderEvent[] = [];
}

export class BackupImportSummary {
  booksCount: number = 0;
  contactsCount: number = 0;
  recordsCount: number = 0;
  remindersCount: number = 0;
  skippedCount: number = 0;
}
