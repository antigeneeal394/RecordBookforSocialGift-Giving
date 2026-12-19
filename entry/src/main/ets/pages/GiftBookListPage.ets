import { ThemeColors } from '../constants/ThemeConstants';
import { GiftBookManagerView } from '../components/GiftBookManagerView';
import { GiftBookListParams } from '../model/RouteParams';
import { UiHelper } from '../utils/UiHelper';

/**
 * 收礼礼簿管理独立页（复用 GiftBookManagerView，保持深链与兼容跳转完整可用）
 */
@Entry
@Component
struct GiftBookListPage {
  @State autoCreate: boolean = false;
  @State toggleFormTick: number = 0;
  @State formOpen: boolean = false;

  aboutToAppear(): void {
    const rawParams: Object | undefined | null = UiHelper.getParams(this.getUIContext());
    if (rawParams !== undefined && rawParams !== null) {
      const params: GiftBookListParams = rawParams as GiftBookListParams;
      if (params.autoCreate === true) {
        this.autoCreate = true;
      }
    }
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

        Text('收礼礼簿管理')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.INK_PRIMARY)

        Text(this.formOpen ? '收起' : '+ 新建')
          .width(72)
          .height(44)
          .textAlign(TextAlign.End)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.VERMILION)
          .onClick(() => {
            this.toggleFormTick += 1;
          })
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(ThemeColors.PAPER_CARD)
      .border({ width: { bottom: 1 }, color: ThemeColors.PAPER_BORDER })

      Column() {
        GiftBookManagerView({
          toggleFormTick: this.toggleFormTick,
          autoCreateOnAppear: this.autoCreate,
          bottomSafePadding: 24,
          onFormVisibleChange: (visible: boolean): void => {
            this.formOpen = visible;
          }
        })
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ top: 10 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColors.PAPER_BG)
  }
}
