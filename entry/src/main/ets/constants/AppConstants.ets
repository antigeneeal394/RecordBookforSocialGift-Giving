export enum GiftDirection {
  RECEIVE = 'RECEIVE',
  GIVE = 'GIVE'
}

export enum RepayStatus {
  NONE = 'NONE',
  PENDING = 'PENDING',
  REPAID = 'REPAID'
}

export enum ReminderStatus {
  UPCOMING = 'UPCOMING',
  DONE = 'DONE',
  CANCELLED = 'CANCELLED'
}

export class CategoryOption {
  id: string = '';
  label: string = '';
  sealChar: string = '';
  color: string = '#B82925';
  softBg: string = '#FDF0EE';
  defaultDirection: GiftDirection = GiftDirection.GIVE;

  constructor(
    id: string,
    label: string,
    sealChar: string,
    color: string,
    defaultDirection: GiftDirection,
    softBg: string = '#FDF0EE'
  ) {
    this.id = id;
    this.label = label;
    this.sealChar = sealChar;
    this.color = color;
    this.defaultDirection = defaultDirection;
    this.softBg = softBg;
  }
}

export class BookCoverOption {
  id: string = '';
  label: string = '';
  primaryColor: string = '#B82925';
  secondaryColor: string = '#8C1B18';

  constructor(id: string, label: string, primaryColor: string, secondaryColor: string) {
    this.id = id;
    this.label = label;
    this.primaryColor = primaryColor;
    this.secondaryColor = secondaryColor;
  }
}

export class AppConstants {
  // 以下数据库名与偏好文件名在后续所有版本中严禁更改，确保覆盖升级后原样读取用户历史数据
  static readonly DB_NAME: string = 'liji_giftbook.db';
  static readonly DB_VERSION: number = 1;
  static readonly BACKUP_SCHEMA_VERSION: number = 1;
  static readonly PREFS_NAME: string = 'liji_giftbook_prefs';
  static readonly SYSTEM_RDB_BACKUP_NAME: string = 'liji_system_backup.db';
  static readonly SYSTEM_SNAPSHOT_FILE: string = 'liji_system_backup_snapshot.json';
  static readonly PRE_UPGRADE_RDB_BACKUP_NAME: string = 'liji_pre_upgrade_backup.db';
  static readonly AUTO_UPGRADE_SNAPSHOT_FILE: string = 'liji_auto_upgrade_snapshot.json';

  static readonly APP_VERSION_CODE: number = 1000000;
  static readonly APP_VERSION_NAME: string = '1.0.0';

  static readonly PREF_KEY_AMOUNT_MASKED: string = 'privacy_amount_masked';
  static readonly PREF_KEY_APP_LOCK_ENABLED: string = 'privacy_app_lock_enabled';
  static readonly PREF_KEY_BIOMETRIC_ENABLED: string = 'privacy_biometric_enabled';
  static readonly PREF_KEY_PIN_HASH: string = 'privacy_pin_hash';
  static readonly PREF_KEY_PIN_SALT: string = 'privacy_pin_salt';
  static readonly PREF_KEY_PRIVACY_CONSENT_ACCEPTED: string = 'app_privacy_consent_accepted';
  static readonly PREF_KEY_DATA_CLEARED_BY_USER: string = 'app_data_cleared_by_user';
  static readonly PREF_KEY_LAST_APP_VERSION_CODE: string = 'app_last_version_code';
  static readonly PREF_KEY_LAST_APP_VERSION_NAME: string = 'app_last_version_name';
  static readonly PREF_KEY_FORM_IDS: string = 'widget_form_ids';
  static readonly PREF_KEY_FORM_DIMS: string = 'widget_form_dims';
  static readonly PREF_KEY_LAST_SYSTEM_BACKUP_AT: string = 'system_last_backup_at';
  static readonly PREF_KEY_LAST_SYSTEM_RESTORE_AT: string = 'system_last_restore_at';
  static readonly PREF_KEY_LAST_MANUAL_BACKUP_AT: string = 'manual_last_backup_at';
  static readonly PREF_KEY_LAST_MANUAL_BACKUP_TYPE: string = 'manual_last_backup_type';
  static readonly PREF_KEY_THEME_ID: string = 'app_theme_id';

  static readonly TABLE_BOOKS: string = 'gift_books';
  static readonly TABLE_CONTACTS: string = 'contacts';
  static readonly TABLE_RECORDS: string = 'gift_records';
  static readonly TABLE_REMINDERS: string = 'reminder_events';
  static readonly TABLE_WIDGET_FORMS: string = 'widget_forms';
  static readonly TABLE_SHARED_SETTINGS: string = 'shared_settings';

  static readonly RELATION_GROUPS: string[] = [
    '亲戚',
    '朋友',
    '同事',
    '同学',
    '邻里',
    '长辈',
    '其他'
  ];

  static readonly PRESET_AMOUNTS: number[] = [
    200,
    300,
    500,
    600,
    800,
    1000,
    2000,
    5000
  ];

  static readonly CATEGORIES: CategoryOption[] = [
    new CategoryOption('wedding', '婚礼', '囍', '#B82925', GiftDirection.GIVE, '#FDF0EE'),
    new CategoryOption('fullmoon', '满月', '诞', '#D15B3E', GiftDirection.RECEIVE, '#FDF2EE'),
    new CategoryOption('birthday_one', '周岁', '岁', '#C69749', GiftDirection.GIVE, '#FAF3E4'),
    new CategoryOption('housewarming', '乔迁', '居', '#276B59', GiftDirection.GIVE, '#EDF6F3'),
    new CategoryOption('longevity', '贺寿', '寿', '#A8382B', GiftDirection.GIVE, '#FCEEEB'),
    new CategoryOption('graduation', '升学', '榜', '#3D6A8A', GiftDirection.GIVE, '#EDF3F8'),
    new CategoryOption('opening', '开业', '兴', '#C87A19', GiftDirection.GIVE, '#FDF5E7'),
    new CategoryOption('festival', '压岁', '福', '#C0392B', GiftDirection.GIVE, '#FDF0EE'),
    new CategoryOption('visit', '探望', '安', '#4F7A65', GiftDirection.GIVE, '#EEF5F1'),
    new CategoryOption('funeral', '奠仪', '奠', '#5D646B', GiftDirection.GIVE, '#EEF0F2'),
    new CategoryOption('other', '其他', '礼', '#7A6356', GiftDirection.GIVE, '#F4EFEA')
  ];

  static readonly BOOK_COVERS: BookCoverOption[] = [
    new BookCoverOption('vermilion', '朱砂囍红', '#B82925', '#8C1B18'),
    new BookCoverOption('gold', '鎏金雅褐', '#A67832', '#7A541F'),
    new BookCoverOption('jade', '黛青松墨', '#276B59', '#1A4C3F'),
    new BookCoverOption('plum', '绛紫瑞云', '#7B334E', '#572035'),
    new BookCoverOption('slate', '素雅玄墨', '#4E565E', '#333940')
  ];

  static getCategoryOption(labelOrId: string): CategoryOption {
    for (let i = 0; i < AppConstants.CATEGORIES.length; i++) {
      const opt: CategoryOption = AppConstants.CATEGORIES[i];
      if (opt.label === labelOrId || opt.id === labelOrId) {
        return opt;
      }
    }
    return AppConstants.CATEGORIES[AppConstants.CATEGORIES.length - 1];
  }

  static getCoverOption(colorOrId: string): BookCoverOption {
    for (let i = 0; i < AppConstants.BOOK_COVERS.length; i++) {
      const opt: BookCoverOption = AppConstants.BOOK_COVERS[i];
      if (opt.id === colorOrId || opt.primaryColor === colorOrId) {
        return opt;
      }
    }
    return AppConstants.BOOK_COVERS[0];
  }

  static chunkCategories(columns: number): CategoryOption[][] {
    const safeCols: number = columns > 0 ? columns : 4;
    const rows: CategoryOption[][] = [];
    for (let i: number = 0; i < AppConstants.CATEGORIES.length; i += safeCols) {
      rows.push(AppConstants.CATEGORIES.slice(i, i + safeCols));
    }
    return rows;
  }

  static chunkStrings(items: string[], columns: number): string[][] {
    const safeCols: number = columns > 0 ? columns : 4;
    const rows: string[][] = [];
    for (let i: number = 0; i < items.length; i += safeCols) {
      rows.push(items.slice(i, i + safeCols));
    }
    return rows;
  }

  static chunkNumbers(items: number[], columns: number): number[][] {
    const safeCols: number = columns > 0 ? columns : 4;
    const rows: number[][] = [];
    for (let i: number = 0; i < items.length; i += safeCols) {
      rows.push(items.slice(i, i + safeCols));
    }
    return rows;
  }

  static buildSpacerIndices(rowLength: number, columns: number): number[] {
    const list: number[] = [];
    const missing: number = columns - rowLength;
    for (let i: number = 0; i < missing; i++) {
      list.push(i);
    }
    return list;
  }
}
