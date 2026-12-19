import { ThemeColors } from '../constants/ThemeConstants';

/**
 * 新中式朱砂方印徽章（用于事由印章：囍、诞、居、寿、榜、礼 等）
 */
@Component
export struct SealBadge {
  @Prop sealText: string = '礼';
  @Prop accentColor: string = ThemeColors.VERMILION;
  @Prop badgeSize: number = 40;
  @Prop filled: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(this.badgeSize)
        .height(this.badgeSize)
        .borderRadius(10)
        .backgroundColor(this.filled ? this.accentColor : ThemeColors.PAPER_BG)
        .border({
          width: 1.5,
          color: this.accentColor
        })

      Column()
        .width(this.badgeSize - 6)
        .height(this.badgeSize - 6)
        .borderRadius(7)
        .border({
          width: 0.75,
          color: this.filled ? ThemeColors.WHITE_ALPHA_65 : this.accentColor
        })
        .opacity(this.filled ? 0.5 : 0.35)

      Text(this.sealText)
        .fontSize(Math.round(this.badgeSize * 0.44))
        .fontWeight(FontWeight.Bold)
        .fontColor(this.filled ? ThemeColors.WHITE : this.accentColor)
        .maxLines(1)
    }
    .width(this.badgeSize)
    .height(this.badgeSize)
  }
}
