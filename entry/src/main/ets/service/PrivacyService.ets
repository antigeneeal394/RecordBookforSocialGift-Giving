import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { userAuth } from '@kit.UserAuthenticationKit';
import { AppConstants } from '../constants/AppConstants';
import { PrivacySettings } from '../model/SettingsModel';
import { CryptoUtil } from '../utils/CryptoUtil';
import { Logger } from '../utils/Logger';

const USER_AUTH_CANCELED_CODE: number = 12500003;

export class BiometricAuthOutcome {
  success: boolean = false;
  message: string = '';

  constructor(success: boolean, message: string) {
    this.success = success;
    this.message = message;
  }
}

class FormDimRecord {
  id: string = '';
  isWide: boolean = true;

  constructor(id: string, isWide: boolean) {
    this.id = id;
    this.isWide = isWide;
  }
}

/**
 * 隐私安全与偏好设置服务（金额脱敏、自定义 PIN 密码锁、HarmonyOS UserAuthenticationKit 生物识别、桌面卡片 ID 与尺寸管理）
 */
export class PrivacyService {
  private static instance: PrivacyService | null = null;
  private prefs: preferences.Preferences | null = null;
  private cachedSettings: PrivacySettings = new PrivacySettings();
  private formWriteChain: Promise<void> = Promise.resolve();

  private constructor() {
  }

  static getInstance(): PrivacyService {
    if (PrivacyService.instance === null) {
      PrivacyService.instance = new PrivacyService();
    }
    return PrivacyService.instance;
  }

  async init(context: common.Context): Promise<void> {
    if (this.prefs === null) {
      try {
        this.prefs = await preferences.getPreferences(context, AppConstants.PREFS_NAME);
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.error('PrivacyService', `getPreferences failed: code=${err.code}, msg=${err.message}`);
        throw new Error(`初始化偏好存储失败: ${err.message}`);
      }
      await this.reloadSettings();
    }
  }

  async reloadSettings(): Promise<PrivacySettings> {
    if (this.prefs === null) {
      return this.cachedSettings;
    }
    try {
      const settings: PrivacySettings = new PrivacySettings();
      settings.amountMasked = await this.prefs.get(AppConstants.PREF_KEY_AMOUNT_MASKED, false) as boolean;
      settings.appLockEnabled = await this.prefs.get(AppConstants.PREF_KEY_APP_LOCK_ENABLED, false) as boolean;
      settings.biometricEnabled = await this.prefs.get(AppConstants.PREF_KEY_BIOMETRIC_ENABLED, false) as boolean;
      settings.pinHash = await this.prefs.get(AppConstants.PREF_KEY_PIN_HASH, '') as string;
      settings.pinSalt = await this.prefs.get(AppConstants.PREF_KEY_PIN_SALT, '') as string;
      settings.privacyConsentAccepted = await this.prefs.get(AppConstants.PREF_KEY_PRIVACY_CONSENT_ACCEPTED, false) as boolean;
      settings.dataClearedByUser = await this.prefs.get(AppConstants.PREF_KEY_DATA_CLEARED_BY_USER, false) as boolean;
      settings.lastAppVersionCode = await this.prefs.get(AppConstants.PREF_KEY_LAST_APP_VERSION_CODE, 0) as number;
      settings.lastAppVersionName = await this.prefs.get(AppConstants.PREF_KEY_LAST_APP_VERSION_NAME, '') as string;
      settings.lastSystemBackupAt = await this.prefs.get(AppConstants.PREF_KEY_LAST_SYSTEM_BACKUP_AT, 0) as number;
      settings.lastSystemRestoreAt = await this.prefs.get(AppConstants.PREF_KEY_LAST_SYSTEM_RESTORE_AT, 0) as number;
      settings.lastManualBackupAt = await this.prefs.get(AppConstants.PREF_KEY_LAST_MANUAL_BACKUP_AT, 0) as number;
      settings.lastManualBackupType = await this.prefs.get(AppConstants.PREF_KEY_LAST_MANUAL_BACKUP_TYPE, '') as string;
      settings.themeId = await this.prefs.get(AppConstants.PREF_KEY_THEME_ID, 'vermilion') as string;
      this.cachedSettings = settings;
      return settings;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('PrivacyService', `reloadSettings failed: code=${err.code}, msg=${err.message}`);
      return this.cachedSettings;
    }
  }

  getSettings(): PrivacySettings {
    return this.cachedSettings;
  }

  async setThemeId(themeId: string): Promise<void> {
    this.cachedSettings.themeId = themeId;
    if (this.prefs !== null) {
      try {
        await this.prefs.put(AppConstants.PREF_KEY_THEME_ID, themeId);
        await this.prefs.flush();
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.warn('PrivacyService', `setThemeId flush failed: code=${err.code}`);
      }
    }
  }

  async recordManualBackup(backupType: string, timestamp: number = Date.now()): Promise<void> {
    this.cachedSettings.lastManualBackupAt = timestamp;
    this.cachedSettings.lastManualBackupType = backupType;
    if (this.prefs !== null) {
      try {
        await this.prefs.put(AppConstants.PREF_KEY_LAST_MANUAL_BACKUP_AT, timestamp);
        await this.prefs.put(AppConstants.PREF_KEY_LAST_MANUAL_BACKUP_TYPE, backupType);
        await this.prefs.flush();
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.warn('PrivacyService', `recordManualBackup flush failed: code=${err.code}`);
      }
    }
  }

  async setAmountMasked(masked: boolean): Promise<void> {
    this.cachedSettings.amountMasked = masked;
    if (this.prefs !== null) {
      try {
        await this.prefs.put(AppConstants.PREF_KEY_AMOUNT_MASKED, masked);
        await this.prefs.flush();
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.warn('PrivacyService', `setAmountMasked flush failed: code=${err.code}`);
      }
    }
  }

  async setPrivacyConsentAccepted(accepted: boolean): Promise<void> {
    this.cachedSettings.privacyConsentAccepted = accepted;
    if (this.prefs !== null) {
      try {
        await this.prefs.put(AppConstants.PREF_KEY_PRIVACY_CONSENT_ACCEPTED, accepted);
        await this.prefs.flush();
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.warn('PrivacyService', `setPrivacyConsentAccepted flush failed: code=${err.code}`);
      }
    }
  }

  async setDataClearedByUser(cleared: boolean): Promise<void> {
    this.cachedSettings.dataClearedByUser = cleared;
    if (this.prefs !== null) {
      try {
        await this.prefs.put(AppConstants.PREF_KEY_DATA_CLEARED_BY_USER, cleared);
        await this.prefs.flush();
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.warn('PrivacyService', `setDataClearedByUser flush failed: code=${err.code}`);
      }
    }
  }

  async recordAppVersion(versionCode: number, versionName: string): Promise<void> {
    this.cachedSettings.lastAppVersionCode = versionCode;
    this.cachedSettings.lastAppVersionName = versionName;
    if (this.prefs !== null) {
      try {
        await this.prefs.put(AppConstants.PREF_KEY_LAST_APP_VERSION_CODE, versionCode);
        await this.prefs.put(AppConstants.PREF_KEY_LAST_APP_VERSION_NAME, versionName);
        await this.prefs.flush();
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.warn('PrivacyService', `recordAppVersion flush failed: code=${err.code}`);
      }
    }
  }

  async setPinCode(pin: string): Promise<void> {
    const salt: string = this.generateSecureSalt();
    const hash: string = CryptoUtil.hashPin(pin, salt);
    if (this.prefs !== null) {
      try {
        await this.prefs.put(AppConstants.PREF_KEY_PIN_SALT, salt);
        await this.prefs.put(AppConstants.PREF_KEY_PIN_HASH, hash);
        await this.prefs.put(AppConstants.PREF_KEY_APP_LOCK_ENABLED, true);
        await this.prefs.flush();
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.error('PrivacyService', `setPinCode flush failed: code=${err.code}`);
        throw new Error(`保存隐私密码失败: ${err.message}`);
      }
    }
    this.cachedSettings.pinSalt = salt;
    this.cachedSettings.pinHash = hash;
    this.cachedSettings.appLockEnabled = true;
  }

  private generateSecureRandomBytes(length: number): Uint8Array {
    try {
      const rand: cryptoFramework.Random = cryptoFramework.createRandom();
      const blob: cryptoFramework.DataBlob = rand.generateRandomSync(length);
      if (blob.data.length === length) {
        return blob.data;
      }
    } catch (_e) {
      Logger.warn('PrivacyService', 'CryptoArchitectureKit CSPRNG unavailable, using fallback entropy');
    }
    return CryptoUtil.generateChallengeBytes(length);
  }

  private generateSecureSalt(): string {
    const bytes: Uint8Array = this.generateSecureRandomBytes(16);
    let hex: string = '';
    for (let i: number = 0; i < bytes.length; i++) {
      hex += bytes[i].toString(16).padStart(2, '0');
    }
    return hex;
  }

  verifyPinCode(pin: string): boolean {
    return CryptoUtil.verifyPin(pin, this.cachedSettings.pinSalt, this.cachedSettings.pinHash);
  }

  hasPinConfigured(): boolean {
    return this.cachedSettings.pinHash.length > 0;
  }

  async setAppLockEnabled(enabled: boolean): Promise<void> {
    this.cachedSettings.appLockEnabled = enabled;
    if (!enabled) {
      this.cachedSettings.biometricEnabled = false;
    }
    if (this.prefs !== null) {
      try {
        await this.prefs.put(AppConstants.PREF_KEY_APP_LOCK_ENABLED, enabled);
        if (!enabled) {
          await this.prefs.put(AppConstants.PREF_KEY_BIOMETRIC_ENABLED, false);
        }
        await this.prefs.flush();
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.warn('PrivacyService', `setAppLockEnabled flush failed: code=${err.code}`);
      }
    }
  }

  async setBiometricEnabled(enabled: boolean): Promise<void> {
    this.cachedSettings.biometricEnabled = enabled;
    if (this.prefs !== null) {
      try {
        await this.prefs.put(AppConstants.PREF_KEY_BIOMETRIC_ENABLED, enabled);
        await this.prefs.flush();
      } catch (e) {
        const err: BusinessError = e as BusinessError;
        Logger.warn('PrivacyService', `setBiometricEnabled flush failed: code=${err.code}`);
      }
    }
  }

  getAvailableAuthTypes(): userAuth.UserAuthType[] {
    const candidates: userAuth.UserAuthType[] = [
      userAuth.UserAuthType.FACE,
      userAuth.UserAuthType.FINGERPRINT,
      userAuth.UserAuthType.PIN
    ];
    const available: userAuth.UserAuthType[] = [];
    for (let i: number = 0; i < candidates.length; i++) {
      try {
        userAuth.getAvailableStatus(candidates[i], userAuth.AuthTrustLevel.ATL2);
        available.push(candidates[i]);
      } catch (_e) {
        // Current auth type not enrolled on device
      }
    }
    return available;
  }

  isBiometricSupported(): boolean {
    const types: userAuth.UserAuthType[] = this.getAvailableAuthTypes();
    for (let i: number = 0; i < types.length; i++) {
      if (types[i] === userAuth.UserAuthType.FACE || types[i] === userAuth.UserAuthType.FINGERPRINT) {
        return true;
      }
    }
    return false;
  }

  authenticateWithSystemBiometric(promptTitle: string = '验证身份以打开礼记·人情簿'): Promise<BiometricAuthOutcome> {
    return new Promise<BiometricAuthOutcome>((resolve: (value: BiometricAuthOutcome) => void) => {
      const types: userAuth.UserAuthType[] = this.getAvailableAuthTypes();
      if (types.length === 0) {
        resolve(new BiometricAuthOutcome(false, '当前设备未启用人脸、指纹或锁屏密码，请使用应用 PIN 码解锁'));
        return;
      }

      let authInstance: userAuth.UserAuthInstance | null = null;
      let subscribed: boolean = false;
      try {
        const authParam: userAuth.AuthParam = {
          challenge: this.generateSecureRandomBytes(16),
          authType: types,
          authTrustLevel: userAuth.AuthTrustLevel.ATL2
        };
        const widgetParam: userAuth.WidgetParam = {
          title: promptTitle
        };
        authInstance = userAuth.getUserAuthInstance(authParam, widgetParam);
        const activeInstance: userAuth.UserAuthInstance = authInstance;
        activeInstance.on('result', {
          onResult: (result: userAuth.UserAuthResult): void => {
            try {
              activeInstance.off('result');
            } catch (_offErr) {
              Logger.warn('PrivacyService', 'Failed to unsubscribe userAuth listener');
            }
            if (result.result === userAuth.UserAuthResultCode.SUCCESS) {
              resolve(new BiometricAuthOutcome(true, '认证成功'));
            } else if (result.result === USER_AUTH_CANCELED_CODE) {
              resolve(new BiometricAuthOutcome(false, '已取消系统验证'));
            } else {
              resolve(new BiometricAuthOutcome(false, `验证未通过（错误码 ${result.result}）`));
            }
          }
        });
        subscribed = true;
        activeInstance.start();
      } catch (e) {
        if (subscribed && authInstance !== null) {
          try {
            authInstance.off('result');
          } catch (_offErr) {
            Logger.warn('PrivacyService', 'Failed to cleanup userAuth listener after start error');
          }
        }
        const err: BusinessError = e as BusinessError;
        Logger.error('PrivacyService', `UserAuth start failed: code=${err.code}, msg=${err.message}`);
        resolve(new BiometricAuthOutcome(false, '无法拉起生物识别控件，请改用应用密码'));
      }
    });
  }

  async getFormIds(): Promise<string[]> {
    await this.formWriteChain;
    return await this.readFormIdsFromPrefs();
  }

  async addFormId(formId: string, isWide?: boolean): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    await this.enqueueFormOp(async (): Promise<void> => {
      const ids: string[] = await this.readFormIdsFromPrefs();
      const dims: Map<string, boolean> = await this.readFormDimensionsFromPrefs();
      if (!ids.includes(formId)) {
        ids.push(formId);
      }
      if (isWide !== undefined) {
        dims.set(formId, isWide);
      }
      await this.flushFormMetadata(ids, dims);
    });
  }

  async getFormDimension(formId: string): Promise<boolean> {
    if (formId.length === 0) {
      return true;
    }
    await this.formWriteChain;
    const dims: Map<string, boolean> = await this.readFormDimensionsFromPrefs();
    const val: boolean | undefined = dims.get(formId);
    return val !== undefined ? val : true;
  }

  async removeFormId(formId: string): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    await this.enqueueFormOp(async (): Promise<void> => {
      const ids: string[] = await this.readFormIdsFromPrefs();
      const dims: Map<string, boolean> = await this.readFormDimensionsFromPrefs();
      const filtered: string[] = [];
      for (let i: number = 0; i < ids.length; i++) {
        if (ids[i] !== formId) {
          filtered.push(ids[i]);
        }
      }
      dims.delete(formId);
      await this.flushFormMetadata(filtered, dims);
    });
  }

  private enqueueFormOp(op: () => Promise<void>): Promise<void> {
    const next: Promise<void> = this.formWriteChain.then(op, op);
    this.formWriteChain = next;
    return next;
  }

  private async readFormIdsFromPrefs(): Promise<string[]> {
    if (this.prefs === null) {
      return [];
    }
    try {
      const raw: string = await this.prefs.get(AppConstants.PREF_KEY_FORM_IDS, '[]') as string;
      const parsed: Object | null = JSON.parse(raw) as Object | null;
      if (Array.isArray(parsed)) {
        const rawArr: (Object | null)[] = parsed as (Object | null)[];
        const ids: string[] = [];
        for (let i: number = 0; i < rawArr.length; i++) {
          const item: Object | null = rawArr[i];
          if (typeof item === 'string') {
            ids.push(item);
          }
        }
        return ids;
      }
    } catch (_e) {
      Logger.warn('PrivacyService', 'Failed to parse stored widget formIds');
    }
    return [];
  }

  private async readFormDimensionsFromPrefs(): Promise<Map<string, boolean>> {
    const map: Map<string, boolean> = new Map<string, boolean>();
    if (this.prefs === null) {
      return map;
    }
    try {
      const raw: string = await this.prefs.get(AppConstants.PREF_KEY_FORM_DIMS, '[]') as string;
      const parsed: Object | null = JSON.parse(raw) as Object | null;
      if (Array.isArray(parsed)) {
        const entries: (Object | null)[] = parsed as (Object | null)[];
        for (let i: number = 0; i < entries.length; i++) {
          const item: Object | null = entries[i];
          if (item !== null && typeof item === 'object' && !Array.isArray(item)) {
            const rec: Record<string, Object | null> = item as Record<string, Object | null>;
            const idVal: Object | null | undefined = rec['id'];
            const wideVal: Object | null | undefined = rec['isWide'];
            if (typeof idVal === 'string' && typeof wideVal === 'boolean') {
              map.set(idVal, wideVal);
            }
          }
        }
      }
    } catch (_e) {
      Logger.warn('PrivacyService', 'Failed to parse stored widget dimensions');
    }
    return map;
  }

  private async flushFormMetadata(ids: string[], dims: Map<string, boolean>): Promise<void> {
    if (this.prefs === null) {
      return;
    }
    const list: FormDimRecord[] = [];
    dims.forEach((wide: boolean, id: string) => {
      list.push(new FormDimRecord(id, wide));
    });
    try {
      await this.prefs.put(AppConstants.PREF_KEY_FORM_IDS, JSON.stringify(ids));
      await this.prefs.put(AppConstants.PREF_KEY_FORM_DIMS, JSON.stringify(list));
      await this.prefs.flush();
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('PrivacyService', `flushFormMetadata failed: code=${err.code}`);
    }
  }
}
