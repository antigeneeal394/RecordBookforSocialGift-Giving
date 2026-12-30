import { GiftDirection } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { PrivacyConsentOverlay } from '../components/PrivacyConsentOverlay';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { RecordEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_PRIVACY_CONSENTED,
  APP_STORAGE_THEME_ID,
  APP_STORAGE_WIDGET_ROUTE
} from '../service/AppStateService';
import { UiHelper } from '../utils/UiHelper';
import { AnalyticsView } from '../views/AnalyticsView';
import { CalendarProfileView } from '../views/CalendarProfileView';
import { LedgerHomeView } from '../views/LedgerHomeView';
import { MineProfileView } from '../views/MineProfileView';

@Entry
@Component
struct Index {
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;
  @StorageLink(APP_STORAGE_PRIVACY_CONSENTED) privacyConsentAccepted: boolean = false;
  @StorageLink(APP_STORAGE_WIDGET_ROUTE) @Watch('onWidgetRouteChanged') pendingWidgetRoute: string = '';
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;

  @State currentTab: number = 0;
  @State pageShowTick: number = 0;

  private tabsController: TabsController = new TabsController();

  @Styles
  tapNormalStyle() {
    .scale({ x: 1, y: 1 })
    .opacity(1)
  }

  @Styles
  tapPressedStyle() {
    .scale({ x: 0.92, y: 0.92 })
    .opacity(0.8)
  }

  aboutToAppear(): void {
    this.consumeWidgetRoute();
  }

  onPageShow(): void {
    this.pageShowTick += 1;
    this.consumeWidgetRoute();
  }

  onWidgetRouteChanged(): void {
    this.consumeWidgetRoute();
  }

  onBackPress(): boolean {
    if (this.privacyConsentAccepted && !this.isAppLocked && this.currentTab !== 0) {
      this.switchTab(0);
      return true;
    }
    return false;
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  private switchTab(index: number): void {
    if (this.currentTab === index) {
      return;
    }
    try {
      this.tabsController.changeIndex(index);
    } catch (_err) {
      this.currentTab = index;
    }
  }

  private consumeWidgetRoute(): void {
    if (this.pendingWidgetRoute.length === 0 || this.isAppLocked || !this.privacyConsentAccepted) {
      return;
    }
    const target: string = this.pendingWidgetRoute;
    this.pendingWidgetRoute = '';
    if (target === 'home') {
      this.currentTab = 0;
    } else if (target === 'quick_give') {
      const params: RecordEditorParams = { presetDirection: GiftDirection.GIVE };
      UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
    } else if (target === 'quick_receive') {
      const params: RecordEditorParams = { presetDirection: GiftDirection.RECEIVE };
      UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
    } else if (target === 'calendar') {
      this.currentTab = 1;
    } else if (target === 'analytics') {
      this.currentTab = 2;
    } else if (target === 'mine') {
      this.currentTab = 3;
    }
  }

  @Builder
  NavTabItem(index: number, normalIcon: Resource, activeIcon: Resource, label: string) {
    Column({ space: 4 }) {
      SymbolGlyph(this.currentTab === index ? activeIcon : normalIcon)
        .fontSize(22)
        .fontWeight(this.currentTab === index ? FontWeight.Medium : FontWeight.Regular)
        .fontColor([this.currentTab === index ? this.palette().primary : ThemeColors.INK_MUTED])

      Text(label)
        .fontSize(11)
        .minFontSize(10)
        .maxFontSize(11)
        .fontWeight(this.currentTab === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.currentTab === index ? this.palette().primary : ThemeColors.INK_MUTED)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .accessibilityText(`${label}${this.currentTab === index ? '，已选中' : ''}`)
    .stateStyles({
      normal: this.tapNormalStyle,
      pressed: this.tapPressedStyle
    })
    .animation({ duration: MotionConstants.PRESS_MS, curve: Curve.EaseOut })
    .onClick(() => {
      this.switchTab(index);
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        // 主视图区域：使用 Tabs 保活各主页面并启用原生硬件加速切换动画（双向绑定 index，符合华为 Tabs 开发规范）
        Tabs({ barPosition: BarPosition.End, index: $$this.currentTab, controller: this.tabsController }) {
          TabContent() {
            LedgerHomeView()
          }

          TabContent() {
            CalendarProfileView({
              refreshTick: this.pageShowTick
            })
          }

          TabContent() {
            AnalyticsView({
              showTitleHeader: true,
              bottomSafePadding: 42
            })
          }

          TabContent() {
            MineProfileView({
              refreshTick: this.pageShowTick
            })
          }
        }
        .barHeight(0)
        .scrollable(false)
        .animationDuration(MotionConstants.TAB_SWITCH_MS)
        .onChange((index: number) => {
          this.currentTab = index;
        })
        .layoutWeight(1)
        .width('100%')

        // 鸿蒙原生 SymbolGlyph 底部导航栏：「礼簿 / 日程 / 〔+〕 / 统计 / 我的」（宽屏/平板居中限宽，手机端满宽不变）
        Row() {
          Row() {
            this.NavTabItem(0, $r('sys.symbol.doc_text'), $r('sys.symbol.doc_text_fill'), '礼簿')
            this.NavTabItem(1, $r('sys.symbol.calendar'), $r('sys.symbol.calendar_fill'), '日程')

            Column()
              .width(72)
              .height('100%')

            this.NavTabItem(2, $r('sys.symbol.data_proportion'), $r('sys.symbol.data_proportion'), '统计')
            this.NavTabItem(3, $r('sys.symbol.person'), $r('sys.symbol.person_fill'), '我的')
          }
          .width('100%')
          .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
          .height('100%')
        }
        .width('100%')
        .height(64)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(ThemeColors.PAPER_CARD)
        .border({ width: { top: 1 }, color: ThemeColors.PAPER_BORDER })
        .padding({ left: 6, right: 6, bottom: 2 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColors.PAPER_BG)

      // 中央悬浮圆形「+」记一笔按钮（独立 Stack 兄弟层，整个圆形区域 100% 可响应点击并随主题联动）
      Column({ space: 2 }) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(52)
            .height(52)
            .linearGradient({
              angle: 135,
              colors: [
                [this.palette().primary, 0.0],
                [this.palette().primaryDark, 1.0]
              ]
            })
            .border({ width: 2, color: '#F2D69B' })
            .borderRadius(26)
            .shadow({ radius: 10, color: this.palette().shadowColor, offsetY: 4 })

          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(26)
            .fontWeight(FontWeight.Medium)
            .fontColor([ThemeColors.WHITE])
        }
        .width(52)
        .height(52)

        Text('记一笔')
          .fontSize(10)
          .minFontSize(10)
          .maxFontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.palette().primary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width(68)
      .margin({ bottom: 8 })
      .alignItems(HorizontalAlign.Center)
      .zIndex(10)
      .accessibilityText('记一笔人情往来')
      .stateStyles({
        normal: this.tapNormalStyle,
        pressed: this.tapPressedStyle
      })
      .animation({ duration: MotionConstants.PRESS_MS, curve: Curve.EaseOut })
      .onClick(() => {
        const params: RecordEditorParams = { presetDirection: GiftDirection.GIVE };
        UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
      })

      // 隐私锁全屏拦截层（已同意隐私政策后生效，彻底阻断底层触摸穿透）
      if (this.privacyConsentAccepted && this.isAppLocked) {
        PrivacyLockOverlay({
          onUnlocked: (): void => {
            this.isAppLocked = false;
            this.consumeWidgetRoute();
          }
        })
          .zIndex(100)
          .transition(TransitionEffect.OPACITY.animation({ duration: MotionConstants.OVERLAY_MS, curve: Curve.FastOutSlowIn }))
      }

      // 首次启动隐私政策同意弹窗（最高层级 zIndex 200，满足华为应用市场审核指南第 7.5 项）
      if (!this.privacyConsentAccepted) {
        PrivacyConsentOverlay({
          onAccepted: (): void => {
            this.privacyConsentAccepted = true;
            this.consumeWidgetRoute();
          }
        })
          .zIndex(200)
          .transition(TransitionEffect.OPACITY.animation({ duration: MotionConstants.OVERLAY_MS, curve: Curve.FastOutSlowIn }))
      }
    }
    .width('100%')
    .height('100%')
  }
}
