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
  sampleSeeded: boolean = false;
  lastSystemBackupAt: number = 0;
  lastSystemRestoreAt: number = 0;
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
