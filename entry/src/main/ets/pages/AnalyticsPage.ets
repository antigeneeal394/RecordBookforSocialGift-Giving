import { ThemeColors } from '../constants/ThemeConstants';
import { APP_STORAGE_AMOUNT_MASKED, AppStateService } from '../service/AppStateService';
import { UiHelper } from '../utils/UiHelper';
import { AnalyticsView } from '../views/AnalyticsView';

/**
 * 人情统计看板独立专页（从「礼簿」顶栏或「我的」入口进入，复用 AnalyticsView）
 */
@Entry
@Component
struct AnalyticsPage {
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;

  private toggleMask(): void {
    const nextMasked: boolean = !this.amountMasked;
    AppStateService.getInstance().setAmountMasked(nextMasked).then(() => {
      UiHelper.showToast(this.getUIContext(), nextMasked ? '已开启金额隐私脱敏' : '已恢复显示具体金额');
    });
  }

  build() {
    Column() {
      // 顶栏
      Row() {
        Text('< 返回')
          .width(72)
          .height(44)
          .textAlign(TextAlign.Start)
          .fontSize(15)
          .fontColor(ThemeColors.INK_SECONDARY)
          .onClick(() => {
            UiHelper.back(this.getUIContext());
          })

        Text('人情统计看板')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.INK_PRIMARY)

        Row() {
          Text(this.amountMasked ? '已脱敏' : '脱敏')
            .height(30)
            .textAlign(TextAlign.Center)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.amountMasked ? ThemeColors.WHITE : ThemeColors.VERMILION)
            .backgroundColor(this.amountMasked ? ThemeColors.VERMILION : ThemeColors.VERMILION_SOFT)
            .padding({ left: 10, right: 10 })
            .borderRadius(15)
            .maxLines(1)
            .onClick(() => {
              this.toggleMask();
            })
        }
        .width(72)
        .height(44)
        .justifyContent(FlexAlign.End)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(ThemeColors.PAPER_CARD)
      .border({ width: { bottom: 1 }, color: ThemeColors.PAPER_BORDER })

      Column() {
        AnalyticsView({
          showTitleHeader: false,
          bottomSafePadding: 24
        })
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColors.PAPER_BG)
  }
}
