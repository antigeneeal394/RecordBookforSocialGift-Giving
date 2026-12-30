import { ThemeColors } from '../constants/ThemeConstants';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import { CalendarDayCell, CalendarHelper } from '../utils/CalendarHelper';
import { DateParts, DateUtil, LunarInfo } from '../utils/DateUtil';

/**
 * 新中式卡片式农历日历选择器（@CustomDialog）
 * 支持公历/农历同步预览、年份/月份快捷翻页、左右手势翻月、回今天与窄屏自适应，替代滚轮 DatePickerDialog
 */
@CustomDialog
export struct LunarDatePickerDialog {
  controller?: CustomDialogController;
  dialogTitle: string = '选择日期';
  minYear: number = 1950;
  maxYear: number = 2050;
  @Link seedDate: string;
  @Link @Watch('syncFromSeed') openTick: number;
  onConfirm: (dateStr: string) => void = (): void => {};

  @State selectedDate: string = '';
  @State displayYear: number = 2026;
  @State displayMonth: number = 1;
  @State todayStr: string = '';
  @State selectedLunar: LunarInfo = new LunarInfo();
  @State selectedWeekday: string = '';
  @State calendarWeeks: CalendarDayCell[][] = [];

  private readonly weekdayHeaders: string[] = ['日', '一', '二', '三', '四', '五', '六'];
  private readonly emptyReminders: ReminderEvent[] = [];
  private readonly emptyRecords: GiftRecord[] = [];
  private readonly emptyBooks: GiftBook[] = [];

  aboutToAppear(): void {
    this.syncFromSeed();
  }

  syncFromSeed(): void {
    const today: string = DateUtil.todayStr();
    this.todayStr = today;
    const base: string = DateUtil.isValidDateString(this.seedDate) ? this.seedDate : today;
    const parts: DateParts = DateUtil.parseDateParts(base);
    this.selectedDate = base;
    this.displayYear = this.clampYear(parts.year);
    this.displayMonth = parts.month;
    this.rebuildGrid();
  }

  private clampYear(year: number): number {
    if (year < this.minYear) {
      return this.minYear;
    }
    if (year > this.maxYear) {
      return this.maxYear;
    }
    return year;
  }

  private rebuildGrid(): void {
    this.selectedLunar = DateUtil.solarToLunar(this.selectedDate);
    this.selectedWeekday = DateUtil.getWeekdayLabel(this.selectedDate);
    const cells: CalendarDayCell[] = CalendarHelper.buildMonthGrid(
      this.displayYear,
      this.displayMonth,
      this.todayStr,
      this.emptyReminders,
      this.emptyRecords,
      this.emptyBooks
    );
    this.calendarWeeks = CalendarHelper.buildMonthWeeks(cells);
  }

  private shiftMonth(deltaMonths: number): void {
    const next: DateParts = DateUtil.shiftMonth(this.displayYear, this.displayMonth, deltaMonths);
    if (next.year < this.minYear) {
      this.displayYear = this.minYear;
      this.displayMonth = 1;
    } else if (next.year > this.maxYear) {
      this.displayYear = this.maxYear;
      this.displayMonth = 12;
    } else {
      this.displayYear = next.year;
      this.displayMonth = next.month;
    }
    this.rebuildGrid();
  }

  private selectDayCell(cell: CalendarDayCell): void {
    if (cell.year < this.minYear || cell.year > this.maxYear) {
      return;
    }
    this.selectedDate = cell.dateStr;
    this.displayYear = cell.year;
    this.displayMonth = cell.month;
    this.rebuildGrid();
  }

  private jumpToToday(): void {
    const today: string = DateUtil.todayStr();
    const parts: DateParts = DateUtil.parseDateParts(today);
    this.todayStr = today;
    this.selectedDate = today;
    this.displayYear = this.clampYear(parts.year);
    this.displayMonth = parts.month;
    this.rebuildGrid();
  }

  private isViewingSelectedMonth(): boolean {
    const p: DateParts = DateUtil.parseDateParts(this.selectedDate);
    return p.year === this.displayYear && p.month === this.displayMonth;
  }

  private jumpToSelectedMonth(): void {
    const p: DateParts = DateUtil.parseDateParts(this.selectedDate);
    this.displayYear = this.clampYear(p.year);
    this.displayMonth = p.month;
    this.rebuildGrid();
  }

  private getCellBg(cell: CalendarDayCell): string {
    if (this.selectedDate === cell.dateStr) {
      return ThemeColors.JADE;
    }
    if (cell.isToday) {
      return ThemeColors.JADE_SOFT;
    }
    return '#00000000';
  }

  build() {
    Column() {
      // 顶部黛青松墨抬头卡：与主页面朱砂红日历明确区分，层级一目了然
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text(this.dialogTitle)
              .fontSize(11)
              .fontColor('#C8E8DD')
              .maxLines(1)
            if (!this.isViewingSelectedMonth()) {
              Text('已选')
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.JADE_DARK)
                .backgroundColor('#C8E8DD')
                .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                .borderRadius(8)
            }
          }
          .alignItems(VerticalAlign.Center)

          Text(`${DateUtil.toDisplayDate(this.selectedDate)} ${this.selectedWeekday}`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.WHITE)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(`农历 ${this.selectedLunar.fullText}`)
            .fontSize(12)
            .fontColor('#FCE9C2')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .onClick(() => {
          if (!this.isViewingSelectedMonth()) {
            this.jumpToSelectedMonth();
          }
        })

        Text('今天')
          .height(32)
          .padding({ left: 12, right: 12 })
          .textAlign(TextAlign.Center)
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.JADE_DARK)
          .backgroundColor(ThemeColors.JADE_SOFT)
          .borderRadius(16)
          .onClick(() => {
            this.jumpToToday();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 14, top: 14, bottom: 14 })
      .linearGradient({
        angle: 135,
        colors: [
          [ThemeColors.JADE, 0.0],
          [ThemeColors.JADE_DARK, 1.0]
        ]
      })
      .alignItems(VerticalAlign.Center)

      // 年月翻页栏与日期网格（可滚动兜底，防止横屏/分屏裁切底部操作按钮）
      Scroll() {
        Column() {
          // 年月翻页栏（黛青浅底，与底层宣纸/朱砂日历明显区隔）
          Row({ space: 4 }) {
            Text('«')
              .width(30)
              .height(38)
              .flexShrink(0)
              .textAlign(TextAlign.Center)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.JADE)
              .backgroundColor(ThemeColors.JADE_SOFT)
              .borderRadius(8)
              .accessibilityText('上一年')
              .onClick(() => {
                this.shiftMonth(-12);
              })

            Text('‹')
              .width(30)
              .height(38)
              .flexShrink(0)
              .textAlign(TextAlign.Center)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.JADE_DARK)
              .backgroundColor(ThemeColors.JADE_SOFT)
              .borderRadius(8)
              .accessibilityText('上一月')
              .onClick(() => {
                this.shiftMonth(-1);
              })

            Text(`${this.displayYear}年${this.displayMonth}月`)
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
              .fontSize(15)
              .minFontSize(12)
              .maxFontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.JADE_DARK)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Text('›')
              .width(30)
              .height(38)
              .flexShrink(0)
              .textAlign(TextAlign.Center)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.JADE_DARK)
              .backgroundColor(ThemeColors.JADE_SOFT)
              .borderRadius(8)
              .accessibilityText('下一月')
              .onClick(() => {
                this.shiftMonth(1);
              })

            Text('»')
              .width(30)
              .height(38)
              .flexShrink(0)
              .textAlign(TextAlign.Center)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.JADE)
              .backgroundColor(ThemeColors.JADE_SOFT)
              .borderRadius(8)
              .accessibilityText('下一年')
              .onClick(() => {
                this.shiftMonth(12);
              })
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 12, bottom: 8 })
          .alignItems(VerticalAlign.Center)

          // 星期栏
          Row({ space: 2 }) {
            ForEach(this.weekdayHeaders, (dayLabel: string, wIdx: number) => {
              Text(dayLabel)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(wIdx === 0 || wIdx === 6 ? ThemeColors.JADE : ThemeColors.INK_MUTED)
            }, (dayLabel: string): string => `dp_wk_${dayLabel}`)
          }
          .width('100%')
          .padding({ left: 10, right: 10, bottom: 4 })

          // 卡片式日期网格（支持左右滑翻月）
          Column({ space: 3 }) {
            ForEach(this.calendarWeeks, (week: CalendarDayCell[]) => {
              Row({ space: 2 }) {
                ForEach(week, (cell: CalendarDayCell) => {
                  Column({ space: 1 }) {
                    Text(`${cell.day}`)
                      .fontSize(14)
                      .fontWeight(this.selectedDate === cell.dateStr || cell.isToday ? FontWeight.Bold : FontWeight.Medium)
                      .fontColor(this.selectedDate === cell.dateStr
                        ? ThemeColors.WHITE
                        : (cell.isToday
                          ? ThemeColors.JADE
                          : (cell.inCurrentMonth ? ThemeColors.INK_PRIMARY : ThemeColors.INK_MUTED)))
                      .maxLines(1)

                    Text(cell.lunarLabel)
                      .fontSize(10)
                      .fontColor(this.selectedDate === cell.dateStr
                        ? '#D6EFE6'
                        : (cell.isFestival && cell.inCurrentMonth ? ThemeColors.GOLD_DARK : ThemeColors.INK_MUTED))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .layoutWeight(1)
                  .constraintSize({ minHeight: 42 })
                  .padding({ top: 3, bottom: 3 })
                  .justifyContent(FlexAlign.Center)
                  .alignItems(HorizontalAlign.Center)
                  .backgroundColor(this.getCellBg(cell))
                  .border({
                    width: this.selectedDate !== cell.dateStr && cell.isToday ? 1 : 0,
                    color: ThemeColors.JADE
                  })
                  .borderRadius(10)
                  .opacity(cell.inCurrentMonth ? 1.0 : 0.38)
                  .onClick(() => {
                    this.selectDayCell(cell);
                  })
                }, (cell: CalendarDayCell): string =>
                  `dp_d_${cell.dateStr}_${cell.inCurrentMonth ? 1 : 0}_${this.selectedDate === cell.dateStr ? 1 : 0}`
                )
              }
              .width('100%')
            }, (_week: CalendarDayCell[], weekIdx: number): string =>
              `dp_row_${this.displayYear}_${this.displayMonth}_${weekIdx}_${this.selectedDate}`
            )
          }
          .width('100%')
          .padding({ left: 10, right: 10, bottom: 10 })
          .gesture(
            PanGesture({ direction: PanDirection.Horizontal, distance: 12 })
              .onActionEnd((event: GestureEvent) => {
                if (Math.abs(event.offsetX) > 40 && Math.abs(event.offsetX) > Math.abs(event.offsetY)) {
                  if (event.offsetX > 0) {
                    this.shiftMonth(-1);
                  } else {
                    this.shiftMonth(1);
                  }
                }
              })
          )
        }
        .width('100%')
      }
      .width('100%')
      .flexShrink(1)
      .scrollBar(BarState.Off)

      // 底部操作按钮
      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(40)
          .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
          .fontSize(14)
          .fontColor(ThemeColors.INK_SECONDARY)
          .backgroundColor(ThemeColors.PAPER_SURFACE)
          .borderRadius(10)
          .onClick(() => {
            if (this.controller !== undefined) {
              this.controller.close();
            }
          })

        Button('确定选择')
          .layoutWeight(1.3)
          .height(40)
          .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.WHITE)
          .backgroundColor(ThemeColors.JADE)
          .borderRadius(10)
          .onClick(() => {
            const chosen: string = this.selectedDate;
            if (this.controller !== undefined) {
              this.controller.close();
            }
            this.onConfirm(chosen);
          })
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 14 })
      .border({ width: { top: 1 }, color: ThemeColors.DIVIDER })
    }
    .width('92%')
    .constraintSize({ maxWidth: 360, maxHeight: '92%' })
    .backgroundColor(ThemeColors.PAPER_CARD)
    .border({ width: 1.5, color: ThemeColors.JADE_BORDER })
    .borderRadius(20)
    .shadow({ radius: 28, color: '#5916100E', offsetY: 12 })
    .clip(true)
  }
}
