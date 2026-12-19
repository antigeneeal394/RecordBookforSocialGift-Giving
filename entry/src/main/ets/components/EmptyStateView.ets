import { ThemeColors } from '../constants/ThemeConstants';
import { SealBadge } from './SealBadge';

/**
 * 宣纸雅致空状态占位组件
 */
@Component
export struct EmptyStateView {
  @Prop sealChar: string = '礼';
  @Prop title: string = '暂无记录';
  @Prop subtitle: string = '轻点下方按钮，记下第一笔温暖的人情往来';
  @Prop actionLabel: string = '';
  onAction: () => void = (): void => {};

  build() {
    Column({ space: 12 }) {
      SealBadge({
        sealText: this.sealChar,
        accentColor: ThemeColors.VERMILION,
        badgeSize: 54,
        filled: false
      })
        .opacity(0.75)

      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColors.INK_PRIMARY)

      Text(this.subtitle)
        .fontSize(13)
        .fontColor(ThemeColors.INK_MUTED)
        .textAlign(TextAlign.Center)
        .lineHeight(20)
        .maxLines(3)

      if (this.actionLabel.length > 0) {
        Button(this.actionLabel)
          .height(38)
          .padding({ left: 22, right: 22 })
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColors.WHITE)
          .backgroundColor(ThemeColors.VERMILION)
          .borderRadius(19)
          .margin({ top: 4 })
          .onClick(() => {
            this.onAction();
          })
      }
    }
    .width('100%')
    .padding({ top: 40, bottom: 40, left: 24, right: 24 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}
