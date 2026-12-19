import { AppConstants, CategoryOption, GiftDirection, ReminderStatus } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { EmptyStateView } from '../components/EmptyStateView';
import { PrivacyMaskText } from '../components/PrivacyMaskText';
import { SealBadge } from '../components/SealBadge';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import { BookDetailParams, GiftBookListParams, RecordEditorParams, ReminderEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  AppStateService
} from '../service/AppStateService';
import { APP_STORAGE_APP_LOCK_ENABLED } from '../service/PrivacyService';
import { AnalyticsEngine, PendingRepaySummary } from '../utils/AnalyticsEngine';
import { CalendarDayCell, CalendarHelper, MonthEventSummary } from '../utils/CalendarHelper';
import { DateParts, DateUtil, LunarInfo } from '../utils/DateUtil';
import { FormatUtil } from '../utils/FormatUtil';
import { UiHelper } from '../utils/UiHelper';

const MAX_INLINE_UPCOMING_REMINDERS: number = 3;
const MAX_INLINE_PENDING_REPAY: number = 4;
const MAX_INLINE_DAY_RECORDS: number = 5;

/**
 * Tab 4：人情提醒、可翻动喜事月历、待还礼清单与隐私/备份中心
 */
@Component
export struct CalendarProfileView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @StorageProp(APP_STORAGE_APP_LOCK_ENABLED) appLockOn: boolean = false;

  @State upcomingReminders: ReminderEvent[] = [];
  @State completedReminders: ReminderEvent[] = [];
  @State pendingRepayRecords: GiftRecord[] = [];
  @State pendingRepaySummary: PendingRepaySummary = new PendingRepaySummary();
  @State showCompleted: boolean = false;
  @State showAllUpcoming: boolean = false;
  @State showAllSelectedDayRecords: boolean = false;

  @State todayStr: string = '';
  @State selectedDate: string = '';
  @State displayYear: number = 2026;
  @State displayMonth: number = 12;
  @State selectedDateSolar: string = '';
  @State selectedDateWeekday: string = '';
  @State selectedDateLunar: LunarInfo = new LunarInfo();
  @State calendarWeeks: CalendarDayCell[][] = [];
  @State monthSummary: MonthEventSummary = new MonthEventSummary();
  @State selectedDateReminders: ReminderEvent[] = [];
  @State selectedDateRecords: GiftRecord[] = [];
  @State selectedDateBooks: GiftBook[] = [];

  private readonly weekdayHeaders: string[] = ['日', '一', '二', '三', '四', '五', '六'];

  aboutToAppear(): void {
    const today: string = DateUtil.todayStr();
    const parts: DateParts = DateUtil.parseDateParts(today);
    this.todayStr = today;
    this.selectedDate = today;
    this.displayYear = parts.year;
    this.displayMonth = parts.month;
    this.refreshData();
  }

  refreshData(): void {
    const today: string = DateUtil.todayStr();
    this.todayStr = today;
    if (this.selectedDate.length === 0) {
      const parts: DateParts = DateUtil.parseDateParts(today);
      this.selectedDate = today;
      this.displayYear = parts.year;
      this.displayMonth = parts.month;
    }

    const service: AppStateService = AppStateService.getInstance();
    const allReminders: ReminderEvent[] = service.getReminders();
    const upcoming: ReminderEvent[] = [];
    const done: ReminderEvent[] = [];
    for (let i: number = 0; i < allReminders.length; i++) {
      if (allReminders[i].status === ReminderStatus.UPCOMING) {
        upcoming.push(allReminders[i]);
      } else {
        done.push(allReminders[i]);
      }
    }
    done.sort((a: ReminderEvent, b: ReminderEvent): number => b.eventDate.localeCompare(a.eventDate));
    this.upcomingReminders = upcoming;
    this.completedReminders = done;

    const allRecords: GiftRecord[] = service.getRecords();
    const pending: GiftRecord[] = AnalyticsEngine.filterAndSortPendingRepay(allRecords, '', 'ALL', 'date_desc');
    this.pendingRepayRecords = pending;
    this.pendingRepaySummary = AnalyticsEngine.computePendingRepaySummary(pending);

    const allBooks: GiftBook[] = service.getBooks();
    this.rebuildCalendarState(allReminders, allRecords, allBooks);
  }

  private getVisibleUpcomingReminders(): ReminderEvent[] {
    if (this.showAllUpcoming || this.upcomingReminders.length <= MAX_INLINE_UPCOMING_REMINDERS) {
      return this.upcomingReminders;
    }
    return this.upcomingReminders.slice(0, MAX_INLINE_UPCOMING_REMINDERS);
  }

  private getPreviewPendingRepay(): GiftRecord[] {
    if (this.pendingRepayRecords.length <= MAX_INLINE_PENDING_REPAY) {
      return this.pendingRepayRecords;
    }
    return this.pendingRepayRecords.slice(0, MAX_INLINE_PENDING_REPAY);
  }

  private getVisibleSelectedDayRecords(): GiftRecord[] {
    if (this.showAllSelectedDayRecords || this.selectedDateRecords.length <= MAX_INLINE_DAY_RECORDS) {
      return this.selectedDateRecords;
    }
    return this.selectedDateRecords.slice(0, MAX_INLINE_DAY_RECORDS);
  }

  private openPendingRepayPage(): void {
    UiHelper.pushUrl(this.getUIContext(), 'pages/PendingRepayPage');
  }

  private rebuildCalendarState(
    allReminders: ReminderEvent[],
    allRecords: GiftRecord[],
    allBooks: GiftBook[]
  ): void {
    this.selectedDateSolar = DateUtil.toDisplayDate(this.selectedDate);
    this.selectedDateWeekday = DateUtil.getWeekdayLabel(this.selectedDate);
    this.selectedDateLunar = DateUtil.solarToLunar(this.selectedDate);

    const cells: CalendarDayCell[] = CalendarHelper.buildMonthGrid(
      this.displayYear,
      this.displayMonth,
      this.todayStr,
      allReminders,
      allRecords,
      allBooks
    );
    this.calendarWeeks = CalendarHelper.buildMonthWeeks(cells);
    this.monthSummary = CalendarHelper.computeMonthSummary(
      this.displayYear,
      this.displayMonth,
      allReminders,
      allRecords,
      allBooks
    );
    this.selectedDateReminders = CalendarHelper.filterRemindersByDate(allReminders, this.selectedDate);
    this.selectedDateRecords = CalendarHelper.filterRecordsByDate(allRecords, this.selectedDate);
    this.selectedDateBooks = CalendarHelper.filterBooksByDate(allBooks, this.selectedDate);
  }

  private refreshCalendarOnly(): void {
    const service: AppStateService = AppStateService.getInstance();
    this.rebuildCalendarState(service.getReminders(), service.getRecords(), service.getBooks());
  }

  private isViewingToday(): boolean {
    const todayParts: DateParts = DateUtil.parseDateParts(this.todayStr);
    return this.selectedDate === this.todayStr &&
      this.displayYear === todayParts.year &&
      this.displayMonth === todayParts.month;
  }

  private shiftCalendarMonth(deltaMonths: number): void {
    const nextMonthParts: DateParts = DateUtil.shiftMonth(this.displayYear, this.displayMonth, deltaMonths);
    const todayParts: DateParts = DateUtil.parseDateParts(this.todayStr);
    const curSelectedParts: DateParts = DateUtil.parseDateParts(this.selectedDate);
    this.displayYear = nextMonthParts.year;
    this.displayMonth = nextMonthParts.month;
    if (nextMonthParts.year === todayParts.year && nextMonthParts.month === todayParts.month) {
      this.selectedDate = this.todayStr;
    } else {
      this.selectedDate = DateUtil.clampDayOfMonth(nextMonthParts.year, nextMonthParts.month, curSelectedParts.day);
    }
    this.showAllSelectedDayRecords = false;
    this.refreshCalendarOnly();
  }

  private selectCalendarCell(cell: CalendarDayCell): void {
    this.selectedDate = cell.dateStr;
    this.displayYear = cell.year;
    this.displayMonth = cell.month;
    this.showAllSelectedDayRecords = false;
    this.refreshCalendarOnly();
  }

  private jumpToToday(): void {
    const today: string = DateUtil.todayStr();
    const parts: DateParts = DateUtil.parseDateParts(today);
    this.todayStr = today;
    this.selectedDate = today;
    this.displayYear = parts.year;
    this.displayMonth = parts.month;
    this.showAllSelectedDayRecords = false;
    this.refreshCalendarOnly();
  }

  private openCalendarDatePicker(): void {
    const p: DateParts = DateUtil.parseDateParts(this.selectedDate);
    UiHelper.showDatePicker(
      this.getUIContext(),
      new Date('1950-01-01'),
      new Date('2050-12-31'),
      new Date(p.year, p.month - 1, p.day),
      (picked: Date) => {
        const y: number = picked.getFullYear();
        const m: number = picked.getMonth() + 1;
        const d: number = picked.getDate();
        this.displayYear = y;
        this.displayMonth = m;
        this.selectedDate = DateUtil.formatDate(y, m, d);
        this.showAllSelectedDayRecords = false;
        this.refreshCalendarOnly();
      }
    );
  }

  private getCellBgColor(cell: CalendarDayCell): string {
    if (this.selectedDate === cell.dateStr) {
      return ThemeColors.VERMILION;
    }
    if (cell.isToday) {
      return ThemeColors.VERMILION_SOFT;
    }
    if (cell.inCurrentMonth && cell.hasReminder) {
      return '#FFF3F0';
    }
    if (cell.inCurrentMonth && cell.hasRecord) {
      return ThemeColors.GOLD_SOFT;
    }
    if (cell.inCurrentMonth && cell.hasDoneReminder) {
      return ThemeColors.JADE_SOFT;
    }
    return '#00000000';
  }

  private getCellBorderWidth(cell: CalendarDayCell): number {
    if (this.selectedDate === cell.dateStr) {
      return 0;
    }
    if (cell.isToday) {
      return 1;
    }
    if (cell.inCurrentMonth && cell.eventCount > 0) {
      return 1;
    }
    return 0;
  }

  private getCellBorderColor(cell: CalendarDayCell): string {
    if (cell.isToday) {
      return ThemeColors.VERMILION;
    }
    if (cell.hasReminder) {
      return '#F5CBC5';
    }
    if (cell.hasRecord) {
      return '#EAD8B5';
    }
    if (cell.hasDoneReminder) {
      return '#C6E2D9';
    }
    return '#00000000';
  }

  private openReminderEditor(reminderId?: string, presetEventDate?: string): void {
    const params: ReminderEditorParams = {
      reminderId: reminderId,
      presetEventDate: presetEventDate
    };
    UiHelper.pushUrl(this.getUIContext(), 'pages/ReminderEditorPage', params);
  }

  private openRecordEditorForDate(eventDate: string): void {
    const params: RecordEditorParams = {
      presetEventDate: eventDate
    };
    UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
  }

  private openRecordDetail(recordId: string): void {
    const params: RecordEditorParams = { recordId: recordId };
    UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
  }

  private openBookDetail(bookId: string): void {
    const params: BookDetailParams = { bookId: bookId };
    UiHelper.pushUrl(this.getUIContext(), 'pages/GiftBookDetailPage', params);
  }

  private handleConvertToRecord(item: ReminderEvent): void {
    AppStateService.getInstance().convertReminderToRecord(item.id).then((saved: GiftRecord | null) => {
      if (saved !== null) {
        const amtText: string = FormatUtil.formatAmount(saved.amount, this.amountMasked);
        UiHelper.showToast(this.getUIContext(), `已转为随礼记录（${amtText}）并标记完成`);
      }
    });
  }

  private handleMarkDone(item: ReminderEvent): void {
    AppStateService.getInstance().markReminderDone(item.id).then(() => {
      UiHelper.showToast(this.getUIContext(), '已标记为完成');
    });
  }

  private handleQuickRepay(rec: GiftRecord): void {
    const params: RecordEditorParams = {
      presetDirection: GiftDirection.GIVE,
      presetContactId: rec.contactId,
      presetContactName: rec.contactName,
      presetRelationGroup: rec.relationGroup,
      presetCategory: rec.category,
      presetAmount: rec.amount
    };
    UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
  }

  private handleMarkRepaid(rec: GiftRecord): void {
    AppStateService.getInstance().toggleRepayStatus(rec.id).then(() => {
      UiHelper.showToast(this.getUIContext(), `已将「${rec.contactName}」标记为已还礼`);
    });
  }

  private getCategoryOpt(cat: string): CategoryOption {
    return AppConstants.getCategoryOption(cat);
  }

  build() {
    Column() {
      // 顶栏
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text('喜事日程与设置')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.INK_PRIMARY)
            .maxLines(1)
          Text('重要日子不遗漏，人情往来更体面')
            .fontSize(12)
            .fontColor(ThemeColors.INK_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button('+ 新建提醒')
          .height(34)
          .padding({ left: 14, right: 14 })
          .fontSize(13)
          .fontColor(ThemeColors.WHITE)
          .backgroundColor(ThemeColors.VERMILION)
          .borderRadius(17)
          .onClick(() => {
            const preset: string | undefined = this.selectedDate !== this.todayStr ? this.selectedDate : undefined;
            this.openReminderEditor(undefined, preset);
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })

      Scroll() {
        Column({ space: 16 }) {
          // 选中日期农历黄历感卡片（随日历翻选实时联动）
          Row({ space: 12 }) {
            SealBadge({
              sealText: this.selectedDateLunar.zodiac.length > 0 ? this.selectedDateLunar.zodiac : '吉',
              accentColor: '#FCE9C2',
              badgeSize: 50,
              filled: false
            })

            Column({ space: 4 }) {
              Row({ space: 6 }) {
                Text(`${this.selectedDateSolar} ${this.selectedDateWeekday}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.WHITE)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)

                if (this.selectedDate === this.todayStr) {
                  Text('今日')
                    .fontSize(10)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FCE9C2')
                    .backgroundColor(ThemeColors.WHITE_ALPHA_20)
                    .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                    .borderRadius(8)
                } else {
                  Text('回今日')
                    .height(28)
                    .padding({ left: 10, right: 10 })
                    .textAlign(TextAlign.Center)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.VERMILION_DARK)
                    .backgroundColor('#FCE9C2')
                    .borderRadius(14)
                    .onClick(() => {
                      this.jumpToToday();
                    })
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Text(`农历 ${this.selectedDateLunar.fullText}`)
                .fontSize(13)
                .fontColor('#FCE9C2')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(`待赴喜事 ${this.upcomingReminders.length} 件 · 待还人情 ${this.pendingRepayRecords.length} 笔`)
                .fontSize(11)
                .fontColor(ThemeColors.WHITE_ALPHA_85)
                .maxLines(1)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(16)
          .borderRadius(16)
          .linearGradient({
            angle: 135,
            colors: [
              [ThemeColors.VERMILION, 0.0],
              [ThemeColors.VERMILION_DARK, 1.0]
            ]
          })

          // 可翻动的新中式喜事月历卡片（支持左右滑翻月、按钮翻月、日期直选与有事日期多维标记）
          Column({ space: 10 }) {
            // 月份翻动顶栏
            Row({ space: 6 }) {
              Text('‹')
                .width(38)
                .height(36)
                .textAlign(TextAlign.Center)
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
                .backgroundColor(ThemeColors.PAPER_SURFACE)
                .borderRadius(10)
                .onClick(() => {
                  this.shiftCalendarMonth(-1);
                })

              Row({ space: 4 }) {
                Text(`${this.displayYear}年${this.displayMonth}月`)
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('▾')
                  .fontSize(12)
                  .fontColor(ThemeColors.VERMILION)
              }
              .layoutWeight(1)
              .height(36)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.openCalendarDatePicker();
              })

              if (!this.isViewingToday()) {
                Text('今天')
                  .height(30)
                  .padding({ left: 10, right: 10 })
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.VERMILION)
                  .backgroundColor(ThemeColors.VERMILION_SOFT)
                  .borderRadius(15)
                  .onClick(() => {
                    this.jumpToToday();
                  })
              }

              Text('›')
                .width(38)
                .height(36)
                .textAlign(TextAlign.Center)
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
                .backgroundColor(ThemeColors.PAPER_SURFACE)
                .borderRadius(10)
                .onClick(() => {
                  this.shiftCalendarMonth(1);
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            // 星期栏
            Row({ space: 2 }) {
              ForEach(this.weekdayHeaders, (dayLabel: string, wIdx: number) => {
                Text(dayLabel)
                  .layoutWeight(1)
                  .textAlign(TextAlign.Center)
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(wIdx === 0 || wIdx === 6 ? ThemeColors.VERMILION : ThemeColors.INK_MUTED)
              }, (dayLabel: string): string => `wk_${dayLabel}`)
            }
            .width('100%')
            .padding({ top: 2, bottom: 2 })

            // 月历日期网格（支持水平滑动翻月，不干扰页面纵向滚动与单格点击）
            Column({ space: 4 }) {
              ForEach(this.calendarWeeks, (week: CalendarDayCell[]) => {
                Row({ space: 2 }) {
                  ForEach(week, (cell: CalendarDayCell) => {
                    Column({ space: 2 }) {
                      Text(`${cell.day}`)
                        .fontSize(14)
                        .fontWeight(this.selectedDate === cell.dateStr || cell.isToday || cell.eventCount > 0
                          ? FontWeight.Bold : FontWeight.Medium)
                        .fontColor(this.selectedDate === cell.dateStr
                          ? ThemeColors.WHITE
                          : (cell.isToday
                            ? ThemeColors.VERMILION
                            : (cell.inCurrentMonth ? ThemeColors.INK_PRIMARY : ThemeColors.INK_MUTED)))
                        .maxLines(1)

                      Text(cell.lunarLabel)
                        .fontSize(9)
                        .fontColor(this.selectedDate === cell.dateStr
                          ? '#FCE9C2'
                          : (cell.isFestival && cell.inCurrentMonth ? ThemeColors.VERMILION : ThemeColors.INK_MUTED))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })

                      Row({ space: 3 }) {
                        if (cell.hasReminder) {
                          Column()
                            .width(5)
                            .height(5)
                            .borderRadius(3)
                            .backgroundColor(this.selectedDate === cell.dateStr ? '#FCE9C2' : ThemeColors.VERMILION)
                        }
                        if (cell.hasRecord) {
                          Column()
                            .width(5)
                            .height(5)
                            .borderRadius(3)
                            .backgroundColor(this.selectedDate === cell.dateStr ? ThemeColors.WHITE : ThemeColors.GOLD_DARK)
                        }
                        if (!cell.hasReminder && cell.hasDoneReminder) {
                          Column()
                            .width(5)
                            .height(5)
                            .borderRadius(3)
                            .backgroundColor(this.selectedDate === cell.dateStr ? ThemeColors.WHITE_ALPHA_85 : ThemeColors.JADE)
                        }
                      }
                      .height(6)
                      .alignItems(VerticalAlign.Center)
                    }
                    .layoutWeight(1)
                    .height(52)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .backgroundColor(this.getCellBgColor(cell))
                    .borderRadius(10)
                    .border({ width: this.getCellBorderWidth(cell), color: this.getCellBorderColor(cell) })
                    .opacity(cell.inCurrentMonth ? 1.0 : 0.42)
                    .onClick(() => {
                      this.selectCalendarCell(cell);
                    })
                  }, (cell: CalendarDayCell): string =>
                    `d_${cell.dateStr}_${cell.inCurrentMonth ? 1 : 0}_${cell.hasReminder ? 1 : 0}_${cell.hasRecord ? 1 : 0}_${cell.hasDoneReminder ? 1 : 0}_${this.selectedDate === cell.dateStr ? 1 : 0}`
                  )
                }
                .width('100%')
              }, (_week: CalendarDayCell[], weekIdx: number): string =>
                `row_${this.displayYear}_${this.displayMonth}_${weekIdx}_${this.selectedDate}_${this.dataVersion}`
              )
            }
            .width('100%')
            .gesture(
              PanGesture({ direction: PanDirection.Horizontal, distance: 12 })
                .onActionEnd((event: GestureEvent) => {
                  if (Math.abs(event.offsetX) > 40 && Math.abs(event.offsetX) > Math.abs(event.offsetY)) {
                    if (event.offsetX > 0) {
                      this.shiftCalendarMonth(-1);
                    } else {
                      this.shiftCalendarMonth(1);
                    }
                  }
                })
            )

            // 标记图例与本月有事统计
            Row({ space: 6 }) {
              Row({ space: 8 }) {
                Row({ space: 4 }) {
                  Column().width(6).height(6).borderRadius(3).backgroundColor(ThemeColors.VERMILION)
                  Text('喜事')
                    .fontSize(11)
                    .fontColor(ThemeColors.INK_SECONDARY)
                }
                .alignItems(VerticalAlign.Center)

                Row({ space: 4 }) {
                  Column().width(6).height(6).borderRadius(3).backgroundColor(ThemeColors.GOLD_DARK)
                  Text('礼金')
                    .fontSize(11)
                    .fontColor(ThemeColors.INK_SECONDARY)
                }
                .alignItems(VerticalAlign.Center)

                Row({ space: 4 }) {
                  Column().width(6).height(6).borderRadius(3).backgroundColor(ThemeColors.JADE)
                  Text('已办')
                    .fontSize(11)
                    .fontColor(ThemeColors.INK_SECONDARY)
                }
                .alignItems(VerticalAlign.Center)
              }

              Blank()

              Text(this.monthSummary.eventDaysCount > 0
                ? `本月 ${this.monthSummary.eventDaysCount} 天有事`
                : '左右滑可翻月')
                .fontSize(11)
                .fontWeight(this.monthSummary.eventDaysCount > 0 ? FontWeight.Medium : FontWeight.Regular)
                .fontColor(this.monthSummary.eventDaysCount > 0 ? ThemeColors.VERMILION : ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 8 })
            .border({ width: { top: 1 }, color: ThemeColors.DIVIDER })
            .alignItems(VerticalAlign.Center)

            // 选中日期的当日事项明细区
            Column({ space: 8 }) {
              Row({ space: 6 }) {
                Column({ space: 2 }) {
                  Text(`${DateUtil.toShortDisplayDate(this.selectedDate)} · ${this.selectedDateWeekday}`)
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`农历${this.selectedDateLunar.shortText}${this.selectedDateLunar.festival.length > 0 ? ' · ' + this.selectedDateLunar.festival : ''}`)
                    .fontSize(11)
                    .fontColor(ThemeColors.INK_MUTED)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Button('+ 添提醒')
                  .height(30)
                  .padding({ left: 10, right: 10 })
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.VERMILION)
                  .backgroundColor(ThemeColors.VERMILION_SOFT)
                  .borderRadius(15)
                  .onClick(() => {
                    this.openReminderEditor(undefined, this.selectedDate);
                  })

                Button('+ 记一笔')
                  .height(30)
                  .padding({ left: 10, right: 10 })
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.GOLD_DARK)
                  .backgroundColor(ThemeColors.GOLD_SOFT)
                  .borderRadius(15)
                  .onClick(() => {
                    this.openRecordEditorForDate(this.selectedDate);
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              if (
                this.selectedDateReminders.length === 0 &&
                this.selectedDateBooks.length === 0 &&
                this.selectedDateRecords.length === 0
              ) {
                Text('当日暂无喜事提醒或礼金往来，可点击上方按钮快速记事')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .padding({ top: 2, bottom: 2 })
              } else {
                Column({ space: 6 }) {
                  ForEach(this.selectedDateReminders, (rem: ReminderEvent) => {
                    Row({ space: 8 }) {
                      Text(rem.status === ReminderStatus.UPCOMING ? '喜事' : '已办')
                        .fontSize(10)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(rem.status === ReminderStatus.UPCOMING ? ThemeColors.VERMILION : ThemeColors.JADE)
                        .backgroundColor(rem.status === ReminderStatus.UPCOMING ? ThemeColors.VERMILION_SOFT : ThemeColors.JADE_SOFT)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(6)

                      Text(rem.title)
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(ThemeColors.INK_PRIMARY)
                        .layoutWeight(1)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })

                      if (rem.plannedAmount > 0) {
                        PrivacyMaskText({
                          amount: rem.plannedAmount,
                          mode: 'plain',
                          textFontSize: 12,
                          textColor: ThemeColors.GOLD_DARK,
                          textFontWeight: FontWeight.Bold
                        })
                      } else {
                        Text('详情 >')
                          .fontSize(11)
                          .fontColor(ThemeColors.INK_MUTED)
                      }
                    }
                    .width('100%')
                    .padding(10)
                    .backgroundColor(ThemeColors.PAPER_CARD)
                    .borderRadius(10)
                    .alignItems(VerticalAlign.Center)
                    .onClick(() => {
                      this.openReminderEditor(rem.id);
                    })
                  }, (rem: ReminderEvent): string => `cal_rem_${rem.id}_${rem.updatedAt}`)

                  ForEach(this.selectedDateBooks, (book: GiftBook) => {
                    Row({ space: 8 }) {
                      Text('礼簿')
                        .fontSize(10)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(ThemeColors.GOLD_DARK)
                        .backgroundColor(ThemeColors.GOLD_SOFT)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(6)

                      Text(book.title)
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(ThemeColors.INK_PRIMARY)
                        .layoutWeight(1)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })

                      Text(`${book.category} >`)
                        .fontSize(11)
                        .fontColor(ThemeColors.GOLD_DARK)
                    }
                    .width('100%')
                    .padding(10)
                    .backgroundColor(ThemeColors.PAPER_CARD)
                    .borderRadius(10)
                    .alignItems(VerticalAlign.Center)
                    .onClick(() => {
                      this.openBookDetail(book.id);
                    })
                  }, (book: GiftBook): string => `cal_book_${book.id}_${book.updatedAt}`)

                  ForEach(this.getVisibleSelectedDayRecords(), (rec: GiftRecord) => {
                    Row({ space: 8 }) {
                      Text(rec.direction === GiftDirection.RECEIVE ? '收礼' : '随礼')
                        .fontSize(10)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(rec.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)
                        .backgroundColor(rec.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION_SOFT : ThemeColors.JADE_SOFT)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(6)

                      Text(`${rec.contactName} · ${rec.category}`)
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(ThemeColors.INK_PRIMARY)
                        .layoutWeight(1)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })

                      PrivacyMaskText({
                        amount: rec.amount,
                        mode: rec.direction === GiftDirection.RECEIVE ? 'signed_receive' : 'signed_give',
                        textFontSize: 13,
                        textColor: rec.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE,
                        textFontWeight: FontWeight.Bold
                      })
                    }
                    .width('100%')
                    .padding(10)
                    .backgroundColor(ThemeColors.PAPER_CARD)
                    .borderRadius(10)
                    .alignItems(VerticalAlign.Center)
                    .onClick(() => {
                      this.openRecordDetail(rec.id);
                    })
                  }, (rec: GiftRecord): string => `cal_rec_${rec.id}_${rec.updatedAt}_${this.amountMasked ? 1 : 0}`)

                  if (this.selectedDateRecords.length > MAX_INLINE_DAY_RECORDS) {
                    Row() {
                      Text(this.showAllSelectedDayRecords
                        ? '收起当日往来 ▴'
                        : `展开当日其余 ${this.selectedDateRecords.length - MAX_INLINE_DAY_RECORDS} 笔往来 ▾`)
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(ThemeColors.GOLD_DARK)
                    }
                    .width('100%')
                    .height(34)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(ThemeColors.PAPER_CARD)
                    .borderRadius(10)
                    .onClick(() => {
                      this.showAllSelectedDayRecords = !this.showAllSelectedDayRecords;
                    })
                  }
                }
                .width('100%')
              }
            }
            .width('100%')
            .padding(10)
            .backgroundColor(ThemeColors.PAPER_SURFACE)
            .borderRadius(12)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 14, bottom: 14 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 即将到来的喜事提醒（默认精选前 3 条，超出自动折叠以保持页面紧凑）
          Column({ space: 10 }) {
            Row() {
              Row({ space: 6 }) {
                Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.VERMILION)
                Text('即将到来的喜事提醒')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                if (this.upcomingReminders.length > 0) {
                  Text(`${this.upcomingReminders.length}`)
                    .fontSize(11)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColors.VERMILION)
                    .backgroundColor(ThemeColors.VERMILION_SOFT)
                    .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                    .borderRadius(8)
                }
              }
              .alignItems(VerticalAlign.Center)
              Blank()
              if (this.completedReminders.length > 0) {
                Text(this.showCompleted ? '隐藏已完成' : `已完成(${this.completedReminders.length})`)
                  .height(32)
                  .padding({ left: 10, right: 4 })
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontColor(ThemeColors.VERMILION)
                  .onClick(() => {
                    this.showCompleted = !this.showCompleted;
                  })
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.upcomingReminders.length === 0) {
              EmptyStateView({
                sealChar: '吉',
                title: '近期暂无待办喜事',
                subtitle: '添加亲友婚礼、满月、乔迁或寿宴日期，系统将提前提醒您备礼',
                actionLabel: '添加喜事提醒',
                onAction: (): void => {
                  this.openReminderEditor(undefined);
                }
              })
            } else {
              Column({ space: 10 }) {
                ForEach(this.getVisibleUpcomingReminders(), (item: ReminderEvent) => {
                  Column({ space: 10 }) {
                    // 顶部喜事内容区（独立点击进入编辑，与底部操作栏零嵌套冲突）
                    Row({ space: 12 }) {
                      SealBadge({
                        sealText: this.getCategoryOpt(item.category).sealChar,
                        accentColor: this.getCategoryOpt(item.category).color,
                        badgeSize: 42,
                        filled: false
                      })

                      Column({ space: 4 }) {
                        Row({ space: 6 }) {
                          Text(item.title)
                            .fontSize(15)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(ThemeColors.INK_PRIMARY)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .layoutWeight(1)

                          Text(DateUtil.formatCountdownLabel(DateUtil.daysFromToday(item.eventDate)))
                            .fontSize(11)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(DateUtil.daysFromToday(item.eventDate) <= 3
                              ? ThemeColors.WHITE : ThemeColors.VERMILION)
                            .backgroundColor(DateUtil.daysFromToday(item.eventDate) <= 3
                              ? ThemeColors.VERMILION : ThemeColors.VERMILION_SOFT)
                            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                            .borderRadius(10)
                            .maxLines(1)
                        }
                        .width('100%')
                        .alignItems(VerticalAlign.Center)

                        Text(`${item.eventDate} · 农历${item.lunarDate} · 提前${item.advanceDays}天提醒`)
                          .fontSize(12)
                          .fontColor(ThemeColors.INK_MUTED)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })

                        if (item.note.length > 0) {
                          Text(item.note)
                            .fontSize(12)
                            .fontColor(ThemeColors.INK_SECONDARY)
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                        }
                      }
                      .layoutWeight(1)
                      .alignItems(HorizontalAlign.Start)
                    }
                    .width('100%')
                    .onClick(() => {
                      this.openReminderEditor(item.id);
                    })

                    // 底部独立操作栏（兄弟节点，互不误触）
                    Row({ space: 8 }) {
                      Row({ space: 4 }) {
                        if (item.plannedAmount > 0) {
                          Text('预算')
                            .fontSize(12)
                            .fontColor(ThemeColors.INK_MUTED)
                          PrivacyMaskText({
                            amount: item.plannedAmount,
                            mode: 'plain',
                            textFontSize: 13,
                            textColor: ThemeColors.GOLD_DARK,
                            textFontWeight: FontWeight.Bold
                          })
                        }
                      }
                      .layoutWeight(1)
                      .height(32)
                      .alignItems(VerticalAlign.Center)
                      .onClick(() => {
                        this.openReminderEditor(item.id);
                      })

                      Button('标记已办')
                        .height(32)
                        .padding({ left: 10, right: 10 })
                        .fontSize(12)
                        .fontColor(ThemeColors.INK_SECONDARY)
                        .backgroundColor(ThemeColors.PAPER_SURFACE)
                        .borderRadius(16)
                        .onClick(() => {
                          this.handleMarkDone(item);
                        })

                      Button('一键转记账')
                        .height(32)
                        .padding({ left: 12, right: 12 })
                        .fontSize(12)
                        .fontColor(ThemeColors.WHITE)
                        .backgroundColor(ThemeColors.VERMILION)
                        .borderRadius(16)
                        .onClick(() => {
                          this.handleConvertToRecord(item);
                        })
                    }
                    .width('100%')
                    .padding({ top: 8 })
                    .border({ width: { top: 1 }, color: ThemeColors.DIVIDER })
                    .alignItems(VerticalAlign.Center)
                  }
                  .width('100%')
                  .padding(14)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .borderRadius(14)
                  .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                }, (item: ReminderEvent): string => `${item.id}_${item.updatedAt}`)

                if (this.upcomingReminders.length > MAX_INLINE_UPCOMING_REMINDERS) {
                  Row() {
                    Text(this.showAllUpcoming
                      ? '收起部分喜事 ▴'
                      : `展开其余 ${this.upcomingReminders.length - MAX_INLINE_UPCOMING_REMINDERS} 条喜事 ▾`)
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(ThemeColors.VERMILION)
                  }
                  .width('100%')
                  .height(38)
                  .justifyContent(FlexAlign.Center)
                  .alignItems(VerticalAlign.Center)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .borderRadius(12)
                  .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                  .onClick(() => {
                    this.showAllUpcoming = !this.showAllUpcoming;
                  })
                }
              }
              .width('100%')
            }

            if (this.showCompleted && this.completedReminders.length > 0) {
              Column() {
                ForEach(this.completedReminders, (doneItem: ReminderEvent, doneIdx: number) => {
                  Column() {
                    if (doneIdx > 0) {
                      Divider().color(ThemeColors.DIVIDER).margin({ left: 12, right: 12 })
                    }
                    Row({ space: 10 }) {
                      Text('已办')
                        .fontSize(11)
                        .fontColor(ThemeColors.JADE)
                        .backgroundColor(ThemeColors.JADE_SOFT)
                        .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                        .borderRadius(6)
                      Text(doneItem.title)
                        .fontSize(13)
                        .fontColor(ThemeColors.INK_MUTED)
                        .layoutWeight(1)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(doneItem.eventDate)
                        .fontSize(12)
                        .fontColor(ThemeColors.INK_MUTED)
                    }
                    .width('100%')
                    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                    .onClick(() => {
                      this.openReminderEditor(doneItem.id);
                    })
                  }
                  .width('100%')
                }, (doneItem: ReminderEvent, doneIdx: number): string => `done_${doneIdx}_${doneItem.id}_${doneItem.updatedAt}`)
              }
              .width('100%')
              .backgroundColor(ThemeColors.PAPER_CARD)
              .borderRadius(12)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            }
          }
          .width('100%')

          // 待还人情备忘（紧凑分组卡片：汇总总览 + 最多预览 4 笔 + 直达独立搜索筛选专页）
          if (this.pendingRepayRecords.length > 0) {
            Column({ space: 10 }) {
              Row() {
                Row({ space: 6 }) {
                  Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.AMBER)
                  Text('待还人情备忘')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColors.INK_PRIMARY)
                }
                .alignItems(VerticalAlign.Center)
                Blank()
                Text('管理全部 >')
                  .height(32)
                  .padding({ left: 10, right: 4 })
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.AMBER)
                  .onClick(() => {
                    this.openPendingRepayPage();
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Column() {
                // 顶部琥珀色汇总条（左双行汇总 + 右胶囊入口，大金额与大字号下均不挤压溢出）
                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Text(`共 ${this.pendingRepaySummary.count} 笔待回礼`)
                      .fontSize(12)
                      .fontColor(ThemeColors.INK_SECONDARY)
                      .maxLines(1)
                    Row({ space: 4 }) {
                      Text('参考合计')
                        .fontSize(11)
                        .fontColor(ThemeColors.INK_MUTED)
                      PrivacyMaskText({
                        amount: this.pendingRepaySummary.totalAmount,
                        mode: 'plain',
                        textFontSize: 15,
                        textColor: ThemeColors.VERMILION,
                        textFontWeight: FontWeight.Bold
                      })
                    }
                    .alignItems(VerticalAlign.Center)
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  Text('搜索 / 筛选 >')
                    .height(30)
                    .padding({ left: 10, right: 10 })
                    .textAlign(TextAlign.Center)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.AMBER)
                    .backgroundColor(ThemeColors.PAPER_CARD)
                    .borderRadius(15)
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 10, bottom: 10 })
                .backgroundColor(ThemeColors.AMBER_SOFT)
                .borderRadius({ topLeft: 15, topRight: 15 })
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  this.openPendingRepayPage();
                })

                // 紧凑分组预览行（最多展示前 4 笔，内部以细分割线串联，避免数十条卡片撑爆主页）
                ForEach(this.getPreviewPendingRepay(), (rec: GiftRecord, recIdx: number) => {
                  Column() {
                    if (recIdx > 0) {
                      Divider().color(ThemeColors.DIVIDER).margin({ left: 14, right: 14 })
                    }
                    Row({ space: 6 }) {
                      Column({ space: 2 }) {
                        Row({ space: 6 }) {
                          Text(rec.contactName)
                            .fontSize(14)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(ThemeColors.INK_PRIMARY)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .layoutWeight(1)

                          PrivacyMaskText({
                            amount: rec.amount,
                            mode: 'plain',
                            textFontSize: 14,
                            textColor: ThemeColors.VERMILION,
                            textFontWeight: FontWeight.Bold
                          })
                        }
                        .width('100%')
                        .alignItems(VerticalAlign.Center)

                        Text(`${rec.relationGroup} · ${rec.category} · ${rec.eventDate}`)
                          .fontSize(11)
                          .fontColor(ThemeColors.INK_MUTED)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                      .layoutWeight(1)
                      .alignItems(HorizontalAlign.Start)
                      .onClick(() => {
                        this.openRecordDetail(rec.id);
                      })

                      Button('已还')
                        .height(30)
                        .padding({ left: 10, right: 10 })
                        .fontSize(12)
                        .fontColor(ThemeColors.JADE)
                        .backgroundColor(ThemeColors.JADE_SOFT)
                        .borderRadius(15)
                        .onClick(() => {
                          this.handleMarkRepaid(rec);
                        })

                      Button('去回礼')
                        .height(30)
                        .padding({ left: 10, right: 10 })
                        .fontSize(12)
                        .fontColor(ThemeColors.WHITE)
                        .backgroundColor(ThemeColors.AMBER)
                        .borderRadius(15)
                        .onClick(() => {
                          this.handleQuickRepay(rec);
                        })
                    }
                    .width('100%')
                    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
                    .alignItems(VerticalAlign.Center)
                  }
                  .width('100%')
                }, (rec: GiftRecord, recIdx: number): string => `pend_${recIdx}_${rec.id}_${rec.updatedAt}_${this.amountMasked ? 1 : 0}`)

                if (this.pendingRepayRecords.length > MAX_INLINE_PENDING_REPAY) {
                  Divider().color(ThemeColors.DIVIDER)
                  Row() {
                    Text(`查看全部 ${this.pendingRepayRecords.length} 笔待还人情（还有 ${this.pendingRepayRecords.length - MAX_INLINE_PENDING_REPAY} 笔） >`)
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(ThemeColors.AMBER)
                  }
                  .width('100%')
                  .height(42)
                  .justifyContent(FlexAlign.Center)
                  .alignItems(VerticalAlign.Center)
                  .backgroundColor('#FFFBF5')
                  .borderRadius({ bottomLeft: 15, bottomRight: 15 })
                  .onClick(() => {
                    this.openPendingRepayPage();
                  })
                }
              }
              .width('100%')
              .backgroundColor(ThemeColors.PAPER_CARD)
              .borderRadius(16)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .clip(true)
            }
            .width('100%')
          }

          // 隐私保护与账本工具面板
          Column({ space: 2 }) {
            Row() {
              Column({ space: 2 }) {
                Text('金额脱敏显示')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text('开启后首页、统计与桌面卡片均隐藏具体礼金数额')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
              }
              .layoutWeight(1)
              .padding({ right: 8 })
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.amountMasked })
                .selectedColor(ThemeColors.VERMILION)
                .onChange((isOn: boolean) => {
                  AppStateService.getInstance().setAmountMasked(isOn);
                })
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })

            Divider().color(ThemeColors.DIVIDER)

            Row() {
              Column({ space: 2 }) {
                Text('隐私锁、生物识别与数据备份')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text(`密码锁：${this.appLockOn ? '已开启' : '未开启'} · 支持手机克隆、系统云备份与 JSON/CSV`)
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
              }
              .layoutWeight(1)
              .padding({ right: 8 })
              .alignItems(HorizontalAlign.Start)

              Text('进入 >')
                .fontSize(13)
                .fontColor(ThemeColors.VERMILION)
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/BackupPrivacyPage');
            })

            Divider().color(ThemeColors.DIVIDER)

            Row() {
              Column({ space: 2 }) {
                Text('礼簿管理')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text('新建、归档或查看婚礼/满月/乔迁专题收礼礼簿')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
              }
              .layoutWeight(1)
              .padding({ right: 8 })
              .alignItems(HorizontalAlign.Start)

              Text('查看 >')
                .fontSize(13)
                .fontColor(ThemeColors.GOLD_DARK)
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .onClick(() => {
              const params: GiftBookListParams = { autoCreate: false };
              UiHelper.pushUrl(this.getUIContext(), 'pages/GiftBookListPage', params);
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 4, bottom: 4 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })

          // 鸿蒙桌面服务卡片提示卡
          Row({ space: 12 }) {
            SealBadge({
              sealText: '卡',
              accentColor: ThemeColors.GOLD_DARK,
              badgeSize: 38,
              filled: false
            })
            Column({ space: 3 }) {
              Text('鸿蒙桌面服务卡片已就绪')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
              Text('长按桌面图标 → 服务卡片，添加 2×2 或 2×4「礼记·人情概览」卡片，实时查看本年收支与近期喜事倒计时。')
                .fontSize(12)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(18)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(ThemeColors.GOLD_SOFT)
          .borderRadius(14)
          .border({ width: 1, color: '#E8D5AE' })
          .margin({ bottom: 38 })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColors.PAPER_BG)
  }
}
