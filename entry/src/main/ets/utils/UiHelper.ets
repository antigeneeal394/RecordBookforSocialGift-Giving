import { promptAction, router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from './Logger';

/**
 * 统一封装 ArkUI 路由跳转与轻提示调用，集中捕获 @throws 异常，避免各页面重复样板与编译告警
 */
export class UiHelper {
  static showToast(message: string): void {
    try {
      promptAction.showToast({ message: message });
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `showToast failed: code=${err.code}, msg=${err.message}`);
    }
  }

  static pushUrl(url: string, params?: Object): void {
    try {
      const promise: Promise<void> = params !== undefined
        ? router.pushUrl({ url: url, params: params })
        : router.pushUrl({ url: url });
      promise.catch((err: BusinessError) => {
        Logger.warn('UiHelper', `pushUrl(${url}) rejected: code=${err.code}, msg=${err.message}`);
      });
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `pushUrl(${url}) threw: code=${err.code}, msg=${err.message}`);
    }
  }

  static back(): void {
    try {
      router.back();
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `router.back failed: code=${err.code}, msg=${err.message}`);
    }
  }

  static getParams(): Object | undefined | null {
    try {
      return router.getParams();
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `router.getParams failed: code=${err.code}, msg=${err.message}`);
      return undefined;
    }
  }
}
