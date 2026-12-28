import { GiftDirection } from '../constants/AppConstants';

export interface RecordEditorParams {
  recordId?: string;
  presetDirection?: GiftDirection;
  presetBookId?: string;
  presetContactId?: string;
  presetContactName?: string;
  presetRelationGroup?: string;
  presetCategory?: string;
  presetAmount?: number;
  presetEventDate?: string;
}

export interface BookDetailParams {
  bookId: string;
}

export interface ContactDetailParams {
  contactId: string;
}

export interface ReminderEditorParams {
  reminderId?: string;
  presetEventDate?: string;
}

export interface AppInfoParams {
  section?: string;
}

export interface BatchImportParams {
  presetDirection?: GiftDirection;
  presetBookId?: string;
  presetCategory?: string;
  presetEventDate?: string;
}
