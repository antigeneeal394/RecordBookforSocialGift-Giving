import { GiftDirection } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { RecordEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_WIDGET_ROUTE
} from '../service/AppStateService';
import { UiHelper } from '../utils/UiHelper';
import { CalendarProfileView } from '../views/CalendarProfileView';
import { ContactsView } from '../views/ContactsView';
import { LedgerHomeView } from '../views/LedgerHomeView';
import { MineProfileView } from '../views/MineProfileView';

@Entry
@Component
struct Index {
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;
  @StorageLink(APP_STORAGE_WIDGET_ROUTE) @Watch('onWidgetRouteChanged') pendingWidgetRoute: string = '';

  @State currentTab: number = 0;
  @State pageShowTick: number = 0;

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

  private consumeWidgetRoute(): void {
    if (this.pendingWidgetRoute.length === 0 || this.isAppLocked) {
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
      this.currentTab = 2;
    } else if (target === 'mine') {
      this.currentTab = 3;
    } else if (target === 'analytics') {
      UiHelper.pushUrl(this.getUIContext(), 'pages/AnalyticsPage');
    }
  }

  @Builder
  NavTabItem(index: number, sealChar: string, label: string) {
    Column({ space: 3 }) {
      Text(sealChar)
        .width(26)
        .height(26)
        .textAlign(TextAlign.Center)
        .fontSize(13)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.currentTab === index ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
        .backgroundColor(this.currentTab === index ? ThemeColors.VERMILION : ThemeColors.PAPER_SURFACE)
        .borderRadius(8)
        .border({
          width: 1,
          color: this.currentTab === index ? ThemeColors.VERMILION : ThemeColors.PAPER_BORDER
        })

      Text(label)
        .fontSize(11)
        .fontWeight(this.currentTab === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.currentTab === index ? ThemeColors.VERMILION : ThemeColors.INK_MUTED)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.currentTab = index;
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        // 主视图区域
        Stack() {
          if (this.currentTab === 0) {
            LedgerHomeView()
          } else if (this.currentTab === 1) {
            ContactsView()
          } else if (this.currentTab === 2) {
            CalendarProfileView()
          } else {
            MineProfileView({
              refreshTick: this.pageShowTick,
              onSwitchTab: (tabIndex: number): void => {
                this.currentTab = tabIndex;
              }
            })
          }
        }
        .layoutWeight(1)
        .width('100%')

        // 新中式底部导航栏：经典「礼簿 / 亲友 / 日程 / 我的」（中央预留 72vp 给悬浮「记一笔」按钮）
        Row() {
          this.NavTabItem(0, '簿', '礼簿')
          this.NavTabItem(1, '友', '亲友')

          Column()
            .width(72)
            .height('100%')

          this.NavTabItem(2, '历', '日程')
          this.NavTabItem(3, '我', '我的')
        }
        .width('100%')
        .height(64)
        .backgroundColor(ThemeColors.PAPER_CARD)
        .border({ width: { top: 1 }, color: ThemeColors.PAPER_BORDER })
        .padding({ left: 6, right: 6, bottom: 2 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColors.PAPER_BG)

      // 中央悬浮朱砂「记一笔」按钮（作为根 Stack 独立兄弟层，整个 54×54 圆形区域 100% 可响应点击）
      Column({ space: 2 }) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(52)
            .height(52)
            .borderRadius(26)
            .linearGradient({
              angle: 135,
              colors: [
                [ThemeColors.VERMILION, 0.0],
                [ThemeColors.VERMILION_DARK, 1.0]
              ]
            })
            .border({ width: 2, color: '#F2D69B' })
            .shadow({ radius: 10, color: '#408C1B18', offsetY: 4 })

          Text('记')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.WHITE)
        }
        .width(52)
        .height(52)

        Text('记一笔')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColors.VERMILION)
      }
      .width(68)
      .margin({ bottom: 8 })
      .alignItems(HorizontalAlign.Center)
      .zIndex(10)
      .onClick(() => {
        const params: RecordEditorParams = { presetDirection: GiftDirection.GIVE };
        UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
      })

      // 隐私锁全屏拦截层（最高层级 + 彻底阻断底层触摸穿透）
      if (this.isAppLocked) {
        PrivacyLockOverlay({
          onUnlocked: (): void => {
            this.isAppLocked = false;
            this.consumeWidgetRoute();
          }
        })
          .zIndex(100)
      }
    }
    .width('100%')
    .height('100%')
  }
}
