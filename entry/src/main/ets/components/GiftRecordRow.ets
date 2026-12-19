import { AppConstants, CategoryOption, GiftDirection, RepayStatus } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { GiftRecord } from '../model/GiftRecord';
import { PrivacyMaskText } from './PrivacyMaskText';
import { SealBadge } from './SealBadge';

/**
 * 礼金往来单笔明细卡片行
 */
@Component
export struct GiftRecordRow {
  @Prop record: GiftRecord = new GiftRecord();
  @Prop bookTitle: string = '';
  onRowClick: (record: GiftRecord) => void = (): void => {};
  onToggleRepay: (record: GiftRecord) => void = (): void => {};

  private getCategory(): CategoryOption {
    return AppConstants.getCategoryOption(this.record.category);
  }

  build() {
    Row({ space: 12 }) {
      SealBadge({
        sealText: this.getCategory().sealChar,
        accentColor: this.getCategory().color,
        badgeSize: 42,
        filled: false
      })

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(this.record.contactName)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColors.INK_PRIMARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 110 })

          Text(this.record.relationGroup)
            .fontSize(11)
            .fontColor(ThemeColors.INK_SECONDARY)
            .backgroundColor(ThemeColors.PAPER_SURFACE)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(6)

          Text(this.record.category)
            .fontSize(11)
            .fontColor(this.getCategory().color)
            .backgroundColor(ThemeColors.VERMILION_SOFT)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(6)
        }
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          Text(`${this.record.eventDate} · ${this.record.lunarDate}`)
            .fontSize(12)
            .fontColor(ThemeColors.INK_MUTED)
            .maxLines(1)

          if (this.bookTitle.length > 0) {
            Text(`· ${this.bookTitle}`)
              .fontSize(11)
              .fontColor(ThemeColors.GOLD_DARK)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
        }
        .width('100%')

        if (this.record.note.length > 0) {
          Text(this.record.note)
            .fontSize(12)
            .fontColor(ThemeColors.INK_SECONDARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 4 }) {
        PrivacyMaskText({
          amount: this.record.amount,
          mode: this.record.direction === GiftDirection.RECEIVE ? 'signed_receive' : 'signed_give',
          textFontSize: 16,
          textColor: this.record.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE,
          textFontWeight: FontWeight.Bold
        })

        Row({ space: 4 }) {
          Text(this.record.direction === GiftDirection.RECEIVE ? '收礼' : '随礼')
            .fontSize(11)
            .fontColor(this.record.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)

          if (this.record.repayStatus === RepayStatus.PENDING) {
            Text('待还礼')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColors.AMBER)
              .backgroundColor(ThemeColors.AMBER_SOFT)
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .borderRadius(4)
              .onClick(() => {
                this.onToggleRepay(this.record);
              })
          } else if (this.record.repayStatus === RepayStatus.REPAID) {
            Text('已还礼')
              .fontSize(10)
              .fontColor(ThemeColors.JADE)
              .backgroundColor(ThemeColors.JADE_SOFT)
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .borderRadius(4)
              .onClick(() => {
                this.onToggleRepay(this.record);
              })
          }
        }
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(ThemeColors.PAPER_CARD)
    .borderRadius(14)
    .border({ width: 1, color: ThemeColors.PAPER_BORDER })
    .onClick(() => {
      this.onRowClick(this.record);
    })
  }
}
