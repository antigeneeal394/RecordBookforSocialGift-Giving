import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { Logger } from './Logger';

/**
 * 原子文件读写工具（仅依赖 CoreFileKit / ArkTS，可在主进程与 BackupExtensionAbility 隔离进程中安全复用）
 * 写入采用「临时文件 + fsync + 原子 rename」两阶段提交，防止写入中断或断电导致旧快照被截断损坏
 */
export class SafeFileUtil {
  static writeTextAtomic(filePath: string, content: string): boolean {
    if (filePath.length === 0) {
      return false;
    }
    const tmpPath: string = `${filePath}.tmp`;
    let file: fs.File | null = null;
    try {
      file = fs.openSync(tmpPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, content);
      try {
        fs.fsyncSync(file.fd);
      } catch (_syncErr) {
        // 部分文件系统不支持 fsync，忽略并继续关闭与原子重命名
      }
      fs.closeSync(file);
      file = null;
      fs.renameSync(tmpPath, filePath);
      return true;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('SafeFileUtil', `writeTextAtomic failed: code=${err.code}, msg=${err.message}`);
      SafeFileUtil.deleteIfExists(tmpPath);
      return false;
    } finally {
      if (file !== null) {
        try {
          fs.closeSync(file);
        } catch (_closeErr) {
          Logger.warn('SafeFileUtil', 'Failed to close temp file');
        }
      }
    }
  }

  static readTextSafe(filePath: string): string | null {
    if (filePath.length === 0) {
      return null;
    }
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
      if (size <= 0 || size > 50 * 1024 * 1024) {
        if (size > 50 * 1024 * 1024) {
          Logger.warn('SafeFileUtil', `readTextSafe skipped oversized file: size=${size}`);
        }
        return null;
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
      const err: BusinessError = e as BusinessError;
      Logger.warn('SafeFileUtil', `readTextSafe failed: code=${err.code}, msg=${err.message}`);
      return null;
    } finally {
      if (file !== null) {
        try {
          fs.closeSync(file);
        } catch (_closeErr) {
          Logger.warn('SafeFileUtil', 'Failed to close file after read');
        }
      }
    }
  }

  static fileExists(filePath: string): boolean {
    if (filePath.length === 0) {
      return false;
    }
    try {
      return fs.accessSync(filePath);
    } catch (_e) {
      return false;
    }
  }

  static deleteIfExists(filePath: string): void {
    if (filePath.length === 0) {
      return;
    }
    try {
      if (fs.accessSync(filePath)) {
        fs.unlinkSync(filePath);
      }
    } catch (_e) {
      // 文件不存在或已删除时安全忽略
    }
  }
}
