import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN: number = 0x4C4A;
const LOG_TAG: string = 'LiJiGiftBook';

export class Logger {
  static info(moduleName: string, message: string): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, '[%{public}s] %{public}s', moduleName, message);
  }

  static warn(moduleName: string, message: string): void {
    hilog.warn(LOG_DOMAIN, LOG_TAG, '[%{public}s] %{public}s', moduleName, message);
  }

  static error(moduleName: string, message: string): void {
    hilog.error(LOG_DOMAIN, LOG_TAG, '[%{public}s] %{public}s', moduleName, message);
  }
}
