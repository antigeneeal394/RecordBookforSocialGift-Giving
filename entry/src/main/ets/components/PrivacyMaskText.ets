import { GiftDirection } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { APP_STORAGE_AMOUNT_MASKED } from '../service/AppStateService';
import { FormatUtil } from '../utils/FormatUtil';

/**
 * 自动响应全局“金额脱敏模式”的礼金数值展示组件
 */
@Component
export struct PrivacyMaskText {
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @Prop amount: number = 0;
  @Prop mode: string = 'plain'; // 'plain' | 'signed_receive' | 'signed_give' | 'net'
  @Prop textFontSize: number = 16;
  @Prop minTextFontSize: number = 0;
  @Prop textColor: string = ThemeColors.INK_PRIMARY;
  @Prop textFontWeight: FontWeight = FontWeight.Bold;

  private getFormattedText(): string {
    if (this.mode === 'signed_receive') {
      return FormatUtil.formatSignedAmount(this.amount, GiftDirection.RECEIVE, this.amountMasked);
    }
    if (this.mode === 'signed_give') {
      return FormatUtil.formatSignedAmount(this.amount, GiftDirection.GIVE, this.amountMasked);
    }
    if (this.mode === 'net') {
      return FormatUtil.formatNetBalance(this.amount, this.amountMasked);
    }
    return FormatUtil.formatAmount(this.amount, this.amountMasked);
  }

  build() {
    if (this.minTextFontSize > 0 && this.minTextFontSize < this.textFontSize) {
      Text(this.getFormattedText())
        .fontSize(this.textFontSize)
        .minFontSize(this.minTextFontSize)
        .maxFontSize(this.textFontSize)
        .fontColor(this.textColor)
        .fontWeight(this.textFontWeight)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    } else {
      Text(this.getFormattedText())
        .fontSize(this.textFontSize)
        .fontColor(this.textColor)
        .fontWeight(this.textFontWeight)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
  }
}
