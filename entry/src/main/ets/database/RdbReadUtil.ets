import { relationalStore } from '@kit.ArkData';
import { Logger } from '../utils/Logger';

/**
 * 跨版本兼容的 ResultSet 安全列读取与句柄关闭辅助工具
 * 防止旧版数据库行存在 NULL 或跨版本表结构演进时单列异常导致整表读取中断
 */
export class RdbReadUtil {
  static closeResultSet(resultSet: relationalStore.ResultSet | null, tag: string): void {
    if (resultSet !== null) {
      try {
        resultSet.close();
      } catch (_closeErr) {
        Logger.warn(tag, 'Failed to close ResultSet');
      }
    }
  }

  static getString(rs: relationalStore.ResultSet, columnName: string, fallback: string = ''): string {
    try {
      const idx: number = rs.getColumnIndex(columnName);
      if (idx < 0 || rs.isColumnNull(idx)) {
        return fallback;
      }
      return rs.getString(idx);
    } catch (_e) {
      return fallback;
    }
  }

  static getLong(rs: relationalStore.ResultSet, columnName: string, fallback: number = 0): number {
    try {
      const idx: number = rs.getColumnIndex(columnName);
      if (idx < 0 || rs.isColumnNull(idx)) {
        return fallback;
      }
      return rs.getLong(idx);
    } catch (_e) {
      return fallback;
    }
  }

  static getDouble(rs: relationalStore.ResultSet, columnName: string, fallback: number = 0): number {
    try {
      const idx: number = rs.getColumnIndex(columnName);
      if (idx < 0 || rs.isColumnNull(idx)) {
        return fallback;
      }
      return rs.getDouble(idx);
    } catch (_e) {
      return fallback;
    }
  }
}
