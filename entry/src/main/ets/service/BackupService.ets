import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { BackupPayload } from '../model/SettingsModel';
import { BackupCodec } from '../utils/BackupCodec';
import { DateUtil } from '../utils/DateUtil';
import { Logger } from '../utils/Logger';

/**
 * 基于 CoreFileKit DocumentViewPicker 的 JSON / CSV 导入导出服务
 * 无需申请敏感存储权限，通过系统文件选择器安全完成沙箱外读写
 */
export class BackupService {
  static async exportJsonBackup(
    context: common.UIAbilityContext,
    payload: BackupPayload
  ): Promise<string> {
    const dateStamp: string = DateUtil.todayStr().split('-').join('');
    const defaultName: string = `礼记人情簿_全量备份_${dateStamp}.json`;
    const content: string = BackupCodec.encodeBackupJson(payload);
    return await BackupService.saveTextWithPicker(context, defaultName, 'JSON备份|.json', content);
  }

  static async exportCsvRecords(
    context: common.UIAbilityContext,
    records: GiftRecord[],
    books: GiftBook[],
    filePrefix: string = '礼记人情簿_明细'
  ): Promise<string> {
    const dateStamp: string = DateUtil.todayStr().split('-').join('');
    const sanitizedPrefix: string = BackupService.sanitizeFileNamePart(filePrefix, '礼记人情簿_明细');
    const defaultName: string = `${sanitizedPrefix}_${dateStamp}.csv`;
    const content: string = BackupCodec.encodeRecordsToCsv(records, books);
    return await BackupService.saveTextWithPicker(context, defaultName, 'CSV表格|.csv', content);
  }

  static sanitizeFileNamePart(raw: string, fallback: string): string {
    let cleaned: string = raw.trim().replace(/[\\/:*?"<>|\r\n]/g, '_').replace(/^\.+|\.+$/g, '').trim();
    if (cleaned.length > 48) {
      const code: number = cleaned.charCodeAt(47);
      const cutLen: number = (code >= 0xd800 && code <= 0xdbff) ? 47 : 48;
      cleaned = cleaned.slice(0, cutLen).replace(/\.+$/g, '').trim();
    }
    return cleaned.length > 0 ? cleaned : fallback;
  }

  static async pickTextFile(
    context: common.UIAbilityContext,
    suffixFilters: string[]
  ): Promise<string | null> {
    try {
      const selectOptions: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      selectOptions.maxSelectNumber = 1;
      selectOptions.fileSuffixFilters = suffixFilters;
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const uris: string[] = await documentPicker.select(selectOptions);
      if (uris.length === 0) {
        return null;
      }
      return BackupService.readTextFromUri(uris[0]);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('BackupService', `pickTextFile failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`读取文件失败: ${err.message}`);
    }
  }

  private static async saveTextWithPicker(
    context: common.UIAbilityContext,
    defaultName: string,
    suffixChoice: string,
    content: string
  ): Promise<string> {
    try {
      const saveOptions: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
      saveOptions.newFileNames = [defaultName];
      saveOptions.fileSuffixChoices = [suffixChoice];
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const uris: string[] = await documentPicker.save(saveOptions);
      if (uris.length === 0) {
        return '';
      }
      const targetUri: string = uris[0];
      const file: fs.File = fs.openSync(targetUri, fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, content);
      } finally {
        try {
          fs.closeSync(file);
        } catch (_closeErr) {
          Logger.warn('BackupService', 'Failed to close exported file handle');
        }
      }
      Logger.info('BackupService', `Exported file successfully (${content.length} chars)`);
      return targetUri;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('BackupService', `saveTextWithPicker failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`导出文件失败: ${err.message}`);
    }
  }

  private static readonly MAX_IMPORT_FILE_BYTES: number = 20 * 1024 * 1024;

  private static readTextFromUri(uri: string): string {
    let file: fs.File | null = null;
    try {
      file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const stat: fs.Stat = fs.statSync(file.fd);
      const size: number = stat.size;
      if (size <= 0) {
        return '';
      }
      if (size > BackupService.MAX_IMPORT_FILE_BYTES) {
        throw new Error('所选备份文件超过 20 MB 上限，请确认文件是否正确');
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      let totalRead: number = 0;
      while (totalRead < size) {
        const readLen: number = fs.readSync(file.fd, buffer, {
          offset: totalRead,
          length: size - totalRead
        });
        if (readLen <= 0) {
          break;
        }
        totalRead += readLen;
      }
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      return decoder.decodeToString(new Uint8Array(buffer, 0, totalRead));
    } catch (e) {
      if (e instanceof Error && e.message.includes('20 MB')) {
        throw e;
      }
      const err: BusinessError = e as BusinessError;
      Logger.error('BackupService', `readTextFromUri failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`读取文件内容失败: ${err.message}`);
    } finally {
      if (file !== null) {
        try {
          fs.closeSync(file);
        } catch (_closeErr) {
          Logger.warn('BackupService', 'Failed to close imported file handle');
        }
      }
    }
  }
}
