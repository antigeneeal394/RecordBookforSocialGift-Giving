import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { MotionConstants } from '../constants/MotionConstants';
import { Logger } from './Logger';

/**
 * 统一封装基于 UIContext 的 ArkUI 路由、轻提示、弹窗与宿主上下文获取（API 12+ 非废弃接口）
 * 集中捕获 @throws 异常，避免各页面产生废弃接口或未捕获异常编译告警
 */
export class UiHelper {
  private static lastPushUrl: string = '';
  private static lastPushTime: number = 0;

  static showToast(uiContext: UIContext, message: string): void {
    try {
      uiContext.getPromptAction().showToast({ message: message });
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `showToast failed: code=${err.code}, msg=${err.message}`);
    }
  }

  static pushUrl(uiContext: UIContext, url: string, params?: Object): void {
    const now: number = Date.now();
    if (url === UiHelper.lastPushUrl && now - UiHelper.lastPushTime < MotionConstants.ROUTE_THROTTLE_MS) {
      return;
    }
    UiHelper.lastPushUrl = url;
    UiHelper.lastPushTime = now;
    try {
      const promise: Promise<void> = params !== undefined
        ? uiContext.getRouter().pushUrl({ url: url, params: params })
        : uiContext.getRouter().pushUrl({ url: url });
      promise.catch((err: BusinessError) => {
        Logger.warn('UiHelper', `pushUrl(${url}) rejected: code=${err.code}, msg=${err.message}`);
      });
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `pushUrl(${url}) threw: code=${err.code}, msg=${err.message}`);
    }
  }

  static back(uiContext: UIContext): void {
    try {
      uiContext.getRouter().back();
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `router.back failed: code=${err.code}, msg=${err.message}`);
    }
  }

  static getParams(uiContext: UIContext): Object | undefined | null {
    try {
      return uiContext.getRouter().getParams();
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `router.getParams failed: code=${err.code}, msg=${err.message}`);
      return undefined;
    }
  }

  static showConfirmDialog(
    uiContext: UIContext,
    title: string,
    message: string,
    confirmLabel: string,
    confirmColor: string,
    onConfirm: () => void
  ): void {
    try {
      const options: AlertDialogParamWithButtons = {
        title: title,
        message: message,
        autoCancel: true,
        primaryButton: {
          value: '取消',
          action: () => {}
        },
        secondaryButton: {
          value: confirmLabel,
          fontColor: confirmColor,
          action: () => {
            onConfirm();
          }
        }
      };
      uiContext.showAlertDialog(options);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `showAlertDialog failed: code=${err.code}, msg=${err.message}`);
    }
  }

  static getAbilityContext(uiContext: UIContext): common.UIAbilityContext | null {
    try {
      const hostCtx: common.Context | undefined = uiContext.getHostContext();
      if (hostCtx !== undefined) {
        return hostCtx as common.UIAbilityContext;
      }
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `getHostContext failed: code=${err.code}, msg=${err.message}`);
    }
    return null;
  }

  static terminateAbility(uiContext: UIContext): void {
    const ctx: common.UIAbilityContext | null = UiHelper.getAbilityContext(uiContext);
    if (ctx === null) {
      return;
    }
    try {
      ctx.terminateSelf().catch((err: BusinessError) => {
        Logger.warn('UiHelper', `terminateSelf rejected: code=${err.code}, msg=${err.message}`);
      });
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('UiHelper', `terminateSelf threw: code=${err.code}, msg=${err.message}`);
    }
  }
}
