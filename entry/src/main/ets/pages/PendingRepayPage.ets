import { RepayStatus } from '../constants/AppConstants';
import { LayoutConstants, ThemeColors } from '../constants/ThemeConstants';
import { PendingRepayListView } from '../components/PendingRepayListView';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { GiftRecord } from '../model/GiftRecord';
import {
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_DATA_VERSION,
  AppStateService
} from '../service/AppStateService';
import { UiHelper } from '../utils/UiHelper';

/**
 * 待还人情清单独立专页（从首页总账卡「待还 >」快捷直达，复用 PendingRepayListView）
 */
@Entry
@Component
struct PendingRepayPage {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshCount') dataVersion: number = 0;
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;
  @State allPendingCount: number = 0;

  aboutToAppear(): void {
    this.refreshCount();
  }

  onBackPress(): boolean {
    return this.isAppLocked;
  }

  refreshCount(): void {
    const records: GiftRecord[] = AppStateService.getInstance().getRecords();
    let count: number = 0;
    for (let i: number = 0; i < records.length; i++) {
      if (records[i].repayStatus === RepayStatus.PENDING) {
        count += 1;
      }
    }
    this.allPendingCount = count;
  }

  build() {
    Stack() {
      Column() {
        // 顶栏
        Row() {
          Row() {
            Text('< 返回')
              .width(68)
              .height(44)
              .textAlign(TextAlign.Start)
              .fontSize(15)
              .minFontSize(11)
              .maxFontSize(15)
              .fontColor(ThemeColors.INK_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .accessibilityText('返回')
              .onClick(() => {
                UiHelper.back(this.getUIContext());
              })

            Text('待还人情清单')
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
              .fontSize(17)
              .minFontSize(14)
              .maxFontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Text(`${this.allPendingCount} 笔`)
              .width(68)
              .height(44)
              .textAlign(TextAlign.End)
              .fontSize(13)
              .minFontSize(11)
              .maxFontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColors.AMBER)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
          .height('100%')
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height(52)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(ThemeColors.PAPER_CARD)
        .border({ width: { bottom: 1 }, color: ThemeColors.PAPER_BORDER })

        Column() {
          PendingRepayListView({
            showEmptyBackAction: true,
            bottomSafePadding: 20
          })
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColors.PAPER_BG)

      if (this.isAppLocked) {
        PrivacyLockOverlay({
          onUnlocked: (): void => {
            this.isAppLocked = false;
          }
        })
          .zIndex(100)
      }
    }
    .width('100%')
    .height('100%')
  }
}
