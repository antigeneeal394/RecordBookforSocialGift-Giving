import { router } from '@kit.ArkUI';
import { GiftDirection } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { RecordEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_WIDGET_ROUTE
} from '../service/AppStateService';
import { AnalyticsView } from '../views/AnalyticsView';
import { CalendarProfileView } from '../views/CalendarProfileView';
import { ContactsView } from '../views/ContactsView';
import { LedgerHomeView } from '../views/LedgerHomeView';

@Entry
@Component
struct Index {
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;
  @StorageLink(APP_STORAGE_WIDGET_ROUTE) @Watch('onWidgetRouteChanged') pendingWidgetRoute: string = '';

  @State currentTab: number = 0;

  aboutToAppear(): void {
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
      router.pushUrl({ url: 'pages/RecordEditorPage', params: params });
    } else if (target === 'quick_receive') {
      const params: RecordEditorParams = { presetDirection: GiftDirection.RECEIVE };
      router.pushUrl({ url: 'pages/RecordEditorPage', params: params });
    } else if (target === 'calendar') {
      this.currentTab = 3;
    } else if (target === 'analytics') {
      this.currentTab = 2;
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
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        // 主视图区域
        Stack() {
          if (this.currentTab === 0) {
            LedgerHomeView()
          } else if (this.currentTab === 1) {
            ContactsView()
          } else if (this.currentTab === 2) {
            AnalyticsView()
          } else {
            CalendarProfileView()
          }
        }
        .layoutWeight(1)
        .width('100%')

        // 新中式底部导航栏 + 中央朱砂「记一笔」按钮
        Row() {
          this.NavTabItem(0, '簿', '礼簿')
          this.NavTabItem(1, '友', '亲友')

          Column({ space: 2 }) {
            Stack({ alignContent: Alignment.Center }) {
              Column()
                .width(48)
                .height(48)
                .borderRadius(24)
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
                .fontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.WHITE)
            }
            .width(48)
            .height(48)
            .margin({ top: -18 })
          }
          .width(68)
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            const params: RecordEditorParams = { presetDirection: GiftDirection.GIVE };
            router.pushUrl({ url: 'pages/RecordEditorPage', params: params });
          })

          this.NavTabItem(2, '计', '统计')
          this.NavTabItem(3, '历', '日程')
        }
        .width('100%')
        .height(62)
        .backgroundColor(ThemeColors.PAPER_CARD)
        .border({ width: { top: 1 }, color: ThemeColors.PAPER_BORDER })
        .padding({ left: 6, right: 6, bottom: 2 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColors.PAPER_BG)

      // 隐私锁全屏拦截层
      if (this.isAppLocked) {
        PrivacyLockOverlay({
          onUnlocked: (): void => {
            this.isAppLocked = false;
            this.consumeWidgetRoute();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
