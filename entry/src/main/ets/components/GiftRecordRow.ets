import { AppConstants, CategoryOption, GiftDirection, RepayStatus } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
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

  @Styles
  rowNormalStyle() {
    .scale({ x: 1, y: 1 })
    .opacity(1)
  }

  @Styles
  rowPressedStyle() {
    .scale({ x: 0.985, y: 0.985 })
    .opacity(0.86)
  }

  @Styles
  pillNormalStyle() {
    .scale({ x: 1, y: 1 })
    .opacity(1)
  }

  @Styles
  pillPressedStyle() {
    .scale({ x: 0.93, y: 0.93 })
    .opacity(0.82)
  }

  private getCategory(): CategoryOption {
    return AppConstants.getCategoryOption(this.record.category);
  }

  build() {
    Row() {
      // 左侧印章 + 中间人情信息区（含卡片左/上下内边距，消除热区死角）
      Row({ space: 10 }) {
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
              .constraintSize({ maxWidth: 112 })
              .flexShrink(1)

            Text(this.record.relationGroup)
              .fontSize(11)
              .fontColor(ThemeColors.INK_SECONDARY)
              .backgroundColor(ThemeColors.PAPER_SURFACE)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
              .maxLines(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: 6 }) {
            Text(this.record.category)
              .fontSize(11)
              .fontColor(this.getCategory().color)
              .backgroundColor(this.getCategory().softBg)
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .borderRadius(5)
              .maxLines(1)

            Text(`${this.record.eventDate} · ${this.record.lunarDate}`)
              .fontSize(11)
              .fontColor(ThemeColors.INK_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.bookTitle.length > 0 || this.record.note.length > 0) {
            Text(this.bookTitle.length > 0 && this.record.note.length > 0
              ? `礼簿：${this.bookTitle} · ${this.record.note}`
              : (this.bookTitle.length > 0 ? `礼簿：${this.bookTitle}` : this.record.note))
              .fontSize(11)
              .fontColor(this.bookTitle.length > 0 ? ThemeColors.GOLD_DARK : ThemeColors.INK_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .padding({ left: 12, right: 6, top: 12, bottom: 12 })
      .alignItems(VerticalAlign.Center)
      .stateStyles({
        normal: this.rowNormalStyle,
        pressed: this.rowPressedStyle
      })
      .animation({ duration: MotionConstants.PRESS_MS, curve: Curve.EaseOut })
      .onClick(() => {
        this.onRowClick(this.record);
      })

      // 右侧金额与独立还礼操作区（兄弟节点隔离，零嵌套 onClick 冲突）
      Column({ space: 6 }) {
        Column({ space: 2 }) {
          PrivacyMaskText({
            amount: this.record.amount,
            mode: this.record.direction === GiftDirection.RECEIVE ? 'signed_receive' : 'signed_give',
            textFontSize: 16,
            textColor: this.record.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE,
            textFontWeight: FontWeight.Bold
          })

          Text(this.record.direction === GiftDirection.RECEIVE ? '收礼' : '随礼')
            .fontSize(11)
            .fontColor(this.record.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)
        }
        .padding({
          left: 6,
          right: 12,
          top: 12,
          bottom: this.record.repayStatus === RepayStatus.NONE ? 12 : 2
        })
        .alignItems(HorizontalAlign.End)
        .stateStyles({
          normal: this.rowNormalStyle,
          pressed: this.rowPressedStyle
        })
        .animation({ duration: MotionConstants.PRESS_MS, curve: Curve.EaseOut })
        .onClick(() => {
          this.onRowClick(this.record);
        })

        if (this.record.repayStatus === RepayStatus.PENDING) {
          Text('待还礼')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColors.AMBER)
            .backgroundColor(ThemeColors.AMBER_SOFT)
            .border({ width: 1, color: '#F0CF9B' })
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .margin({ right: 12, bottom: 10 })
            .borderRadius(8)
            .stateStyles({
              normal: this.pillNormalStyle,
              pressed: this.pillPressedStyle
            })
            .animation({ duration: MotionConstants.PRESS_MS, curve: Curve.EaseOut })
            .onClick(() => {
              this.onToggleRepay(this.record);
            })
        } else if (this.record.repayStatus === RepayStatus.REPAID) {
          Text('已还礼')
            .fontSize(11)
            .fontColor(ThemeColors.JADE)
            .backgroundColor(ThemeColors.JADE_SOFT)
            .border({ width: 1, color: '#BFE0D5' })
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .margin({ right: 12, bottom: 10 })
            .borderRadius(8)
            .stateStyles({
              normal: this.pillNormalStyle,
              pressed: this.pillPressedStyle
            })
            .animation({ duration: MotionConstants.PRESS_MS, curve: Curve.EaseOut })
            .onClick(() => {
              this.onToggleRepay(this.record);
            })
        }
      }
      .constraintSize({ minWidth: 86 })
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .backgroundColor(ThemeColors.PAPER_CARD)
    .border({ width: 1, color: ThemeColors.PAPER_BORDER })
    .borderRadius(14)
  }
}
