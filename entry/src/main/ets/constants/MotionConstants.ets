import { UIContext } from '@kit.ArkUI';

/**
 * 统一动效时长、防抖间隔与基于 UIContext 的 ArkUI 动效工具（API 12+ 非废弃接口）
 */
export class MotionConstants {
  static readonly TAB_SWITCH_MS: number = 220;
  static readonly SEGMENT_MS: number = 200;
  static readonly PANEL_MS: number = 200;
  static readonly OVERLAY_MS: number = 180;
  static readonly PRESS_MS: number = 90;
  static readonly SCROLL_TOP_MS: number = 240;

  static readonly SEARCH_DEBOUNCE_MS: number = 100;
  static readonly BATCH_PARSE_DEBOUNCE_MS: number = 120;
  static readonly HINT_DEBOUNCE_MS: number = 90;
  static readonly ROUTE_THROTTLE_MS: number = 320;

  static runAnimate(uiContext: UIContext, durationMs: number, action: () => void): void {
    try {
      uiContext.animateTo({
        duration: durationMs,
        curve: Curve.FastOutSlowIn
      }, action);
    } catch (_err) {
      action();
    }
  }

  static scrollToTopSmooth(scroller: Scroller): void {
    try {
      scroller.scrollTo({
        xOffset: 0,
        yOffset: 0,
        animation: {
          duration: MotionConstants.SCROLL_TOP_MS,
          curve: Curve.FastOutSlowIn
        }
      });
    } catch (_err) {
      // 首次渲染前尚未挂载 Scroller 时安全忽略
    }
  }
}
