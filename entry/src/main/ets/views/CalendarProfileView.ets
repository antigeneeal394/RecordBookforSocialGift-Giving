import { AppConstants, CategoryOption, GiftDirection, ReminderStatus, RepayStatus } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { EmptyStateView } from '../components/EmptyStateView';
import { PendingRepayListView } from '../components/PendingRepayListView';
import { PrivacyMaskText } from '../components/PrivacyMaskText';
import { SealBadge } from '../components/SealBadge';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import { BookDetailParams, RecordEditorParams, ReminderEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { CalendarDayCell, CalendarHelper, MonthEventSummary } from '../utils/CalendarHelper';
import { DateParts, DateUtil, LunarInfo } from '../utils/DateUtil';
import { FormatUtil } from '../utils/FormatUtil';
import { UiHelper } from '../utils/UiHelper';

const MAX_INLINE_UPCOMING_REMINDERS: number = 3;
const MAX_INLINE_DAY_RECORDS: number = 5;
const CALENDAR_MIN_YEAR: number = 1950;
const CALENDAR_MAX_YEAR: number = 2050;

/**
 * Tab 2：日程与待办中心（顶部双分段：「人情日历」与「待还备忘」平级切换，涵盖红白事提醒与待还备忘）
 */
@Component
export struct CalendarProfileView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @Prop @Watch('onRefreshTickChanged') refreshTick: number = 0;

  @State activeSegment: number = 0; // 0 = 人情日历, 1 = 待还备忘
  @State upcomingReminders: ReminderEvent[] = [];
  @State completedReminders: ReminderEvent[] = [];
  @State pendingRepayCount: number = 0;
  @State showCompleted: boolean = false;
  @State showAllUpcoming: boolean = false;
  @State showAllSelectedDayRecords: boolean = false;

  private segmentTabsController: TabsController = new TabsController();

  @Styles
  tapNormalStyle() {
    .scale({ x: 1, y: 1 })
    .opacity(1)
  }

  @Styles
  tapPressedStyle() {
    .scale({ x: 0.95, y: 0.95 })
    .opacity(0.84)
  }

  @State todayStr: string = '';
  @State selectedDate: string = '';
  @State displayYear: number = 2026;
  @State displayMonth: number = 12;
  @State showYearMonthPicker: boolean = false;
  @State pickerYear: number = 2026;
  @State pickerYearEventMonths: number[] = [];
  @State selectedDateSolar: string = '';
  @State selectedDateWeekday: string = '';
  @State selectedDateLunar: LunarInfo = new LunarInfo();
  @State calendarWeeks: CalendarDayCell[][] = [];
  @State monthSummary: MonthEventSummary = new MonthEventSummary();
  @State selectedDateReminders: ReminderEvent[] = [];
  @State selectedDateRecords: GiftRecord[] = [];
  @State selectedDateBooks: GiftBook[] = [];

  private readonly weekdayHeaders: string[] = ['日', '一', '二', '三', '四', '五', '六'];
  private readonly monthRows: number[][] = AppConstants.chunkNumbers([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12], 4);
  private convertingIds: Set<string> = new Set<string>();
  private markingDoneIds: Set<string> = new Set<string>();

  aboutToAppear(): void {
    const today: string = DateUtil.todayStr();
    const parts: DateParts = DateUtil.parseDateParts(today);
    this.todayStr = today;
    this.selectedDate = today;
    this.displayYear = parts.year;
    this.displayMonth = parts.month;
    this.pickerYear = parts.year;
    this.refreshData();
  }

  onRefreshTickChanged(): void {
    if (DateUtil.todayStr() !== this.todayStr) {
      this.refreshData();
    }
  }

  refreshData(): void {
    const today: string = DateUtil.todayStr();
    this.todayStr = today;
    if (this.selectedDate.length === 0) {
      const parts: DateParts = DateUtil.parseDateParts(today);
      this.selectedDate = today;
      this.displayYear = parts.year;
      this.displayMonth = parts.month;
      this.pickerYear = parts.year;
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
    let pendingCount: number = 0;
    for (let i: number = 0; i < allRecords.length; i++) {
      if (allRecords[i].repayStatus === RepayStatus.PENDING) {
        pendingCount += 1;
      }
    }
    this.pendingRepayCount = pendingCount;

    const allBooks: GiftBook[] = service.getBooks();
    this.rebuildCalendarState(allReminders, allRecords, allBooks);
  }

  private getVisibleUpcomingReminders(): ReminderEvent[] {
    if (this.showAllUpcoming || this.upcomingReminders.length <= MAX_INLINE_UPCOMING_REMINDERS) {
      return this.upcomingReminders;
    }
    return this.upcomingReminders.slice(0, MAX_INLINE_UPCOMING_REMINDERS);
  }

  private getVisibleSelectedDayRecords(): GiftRecord[] {
    if (this.showAllSelectedDayRecords || this.selectedDateRecords.length <= MAX_INLINE_DAY_RECORDS) {
      return this.selectedDateRecords;
    }
    return this.selectedDateRecords.slice(0, MAX_INLINE_DAY_RECORDS);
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
    this.pickerYearEventMonths = CalendarHelper.getEventMonthsInYear(
      this.pickerYear,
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

  private refreshPickerYearEvents(): void {
    const service: AppStateService = AppStateService.getInstance();
    this.pickerYearEventMonths = CalendarHelper.getEventMonthsInYear(
      this.pickerYear,
      service.getReminders(),
      service.getRecords(),
      service.getBooks()
    );
  }

  private clampCalendarYear(year: number): number {
    return Math.max(CALENDAR_MIN_YEAR, Math.min(CALENDAR_MAX_YEAR, year));
  }

  private getTodayYear(): number {
    return DateUtil.parseDateParts(this.todayStr).year;
  }

  private getTodayMonth(): number {
    return DateUtil.parseDateParts(this.todayStr).month;
  }

  private isAtMinMonth(): boolean {
    return this.displayYear <= CALENDAR_MIN_YEAR && this.displayMonth <= 1;
  }

  private isAtMaxMonth(): boolean {
    return this.displayYear >= CALENDAR_MAX_YEAR && this.displayMonth >= 12;
  }

  private isViewingToday(): boolean {
    const todayParts: DateParts = DateUtil.parseDateParts(this.todayStr);
    return this.selectedDate === this.todayStr &&
      this.displayYear === todayParts.year &&
      this.displayMonth === todayParts.month;
  }

  private switchSegment(index: number): void {
    if (this.activeSegment === index) {
      return;
    }
    if (index === 1) {
      this.showYearMonthPicker = false;
    }
    try {
      this.segmentTabsController.changeIndex(index);
    } catch (_err) {
      this.activeSegment = index;
    }
  }

  private toggleYearMonthPicker(): void {
    if (this.showYearMonthPicker) {
      this.showYearMonthPicker = false;
      return;
    }
    this.pickerYear = this.displayYear;
    this.refreshPickerYearEvents();
    this.showYearMonthPicker = true;
  }

  private shiftPickerYear(deltaYears: number): void {
    const nextYear: number = this.clampCalendarYear(this.pickerYear + deltaYears);
    if (nextYear === this.pickerYear) {
      return;
    }
    this.pickerYear = nextYear;
    this.refreshPickerYearEvents();
  }

  private hasEventsInPickerMonth(month: number): boolean {
    return this.pickerYearEventMonths.includes(month);
  }

  private selectYearMonth(year: number, month: number): void {
    const safeYear: number = this.clampCalendarYear(year);
    const safeMonth: number = Math.max(1, Math.min(12, month));
    const todayParts: DateParts = DateUtil.parseDateParts(this.todayStr);
    const curSelectedParts: DateParts = DateUtil.parseDateParts(this.selectedDate);
    this.displayYear = safeYear;
    this.displayMonth = safeMonth;
    this.pickerYear = safeYear;
    this.showYearMonthPicker = false;
    if (safeYear === todayParts.year && safeMonth === todayParts.month) {
      this.selectedDate = this.todayStr;
    } else {
      this.selectedDate = DateUtil.clampDayOfMonth(safeYear, safeMonth, curSelectedParts.day);
    }
    this.showAllSelectedDayRecords = false;
    this.refreshCalendarOnly();
  }

  private shiftCalendarMonth(deltaMonths: number): void {
    if (deltaMonths === -12 || deltaMonths === 12) {
      const deltaYears: number = deltaMonths > 0 ? 1 : -1;
      const targetYear: number = this.clampCalendarYear(this.displayYear + deltaYears);
      if (targetYear === this.displayYear) {
        return;
      }
      this.selectYearMonth(targetYear, this.displayMonth);
      return;
    }
    const shifted: DateParts = DateUtil.shiftMonth(this.displayYear, this.displayMonth, deltaMonths);
    let targetYear: number = shifted.year;
    let targetMonth: number = shifted.month;
    if (targetYear < CALENDAR_MIN_YEAR) {
      targetYear = CALENDAR_MIN_YEAR;
      targetMonth = 1;
    } else if (targetYear > CALENDAR_MAX_YEAR) {
      targetYear = CALENDAR_MAX_YEAR;
      targetMonth = 12;
    }
    if (targetYear === this.displayYear && targetMonth === this.displayMonth) {
      return;
    }
    this.selectYearMonth(targetYear, targetMonth);
  }

  private selectCalendarCell(cell: CalendarDayCell): void {
    const safeYear: number = this.clampCalendarYear(cell.year);
    if (safeYear !== cell.year) {
      return;
    }
    this.selectedDate = cell.dateStr;
    this.displayYear = cell.year;
    this.displayMonth = cell.month;
    this.pickerYear = cell.year;
    this.showYearMonthPicker = false;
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
    this.pickerYear = parts.year;
    this.showYearMonthPicker = false;
    this.showAllSelectedDayRecords = false;
    this.refreshCalendarOnly();
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  private getCellBgColor(cell: CalendarDayCell): string {
    if (this.selectedDate === cell.dateStr) {
      return this.palette().primary;
    }
    if (cell.isToday) {
      return this.palette().primarySoft;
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
      return this.palette().primary;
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

  private openQuickGiveRecord(): void {
    const params: RecordEditorParams = {
      presetDirection: GiftDirection.GIVE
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
    if (this.convertingIds.has(item.id) || this.markingDoneIds.has(item.id)) {
      return;
    }
    this.convertingIds.add(item.id);
    AppStateService.getInstance().convertReminderToRecord(item.id).then((saved: GiftRecord | null) => {
      this.convertingIds.delete(item.id);
      if (saved !== null) {
        const amtText: string = FormatUtil.formatAmount(saved.amount, this.amountMasked);
        UiHelper.showToast(this.getUIContext(), `已转为随礼记录（${amtText}）并标记完成`);
      }
    }).catch(() => {
      this.convertingIds.delete(item.id);
      UiHelper.showToast(this.getUIContext(), '转记账失败，请重试');
    });
  }

  private handleMarkDone(item: ReminderEvent): void {
    if (this.markingDoneIds.has(item.id) || this.convertingIds.has(item.id)) {
      return;
    }
    this.markingDoneIds.add(item.id);
    AppStateService.getInstance().markReminderDone(item.id).then(() => {
      this.markingDoneIds.delete(item.id);
      UiHelper.showToast(this.getUIContext(), '已标记为完成');
    }).catch(() => {
      this.markingDoneIds.delete(item.id);
      UiHelper.showToast(this.getUIContext(), '更新提醒状态失败，请重试');
    });
  }

  private getCategoryOpt(cat: string): CategoryOption {
    return AppConstants.getCategoryOption(cat);
  }

  @Builder
  LegendDot(color: string, label: string) {
    Row({ space: 4 }) {
      Column().width(6).height(6).borderRadius(3).backgroundColor(color)
      Text(label)
        .fontSize(11)
        .fontColor(ThemeColors.INK_SECONDARY)
    }
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      // 顶栏（按当前分段动态展示主操作按钮）
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text('日程与待办')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.INK_PRIMARY)
            .maxLines(1)
          Text('红白日程不遗漏，人情往来更妥帖')
            .fontSize(12)
            .fontColor(ThemeColors.INK_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.activeSegment === 0) {
          Button('+ 新建提醒')
            .height(34)
            .constraintSize({ maxWidth: 124 })
            .padding({ left: 12, right: 12 })
            .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 13 })
            .fontSize(13)
            .fontColor(ThemeColors.WHITE)
            .backgroundColor(this.palette().primary)
            .borderRadius(17)
            .onClick(() => {
              const preset: string | undefined = this.selectedDate !== this.todayStr ? this.selectedDate : undefined;
              this.openReminderEditor(undefined, preset);
            })
        } else {
          Button('+ 记随礼')
            .height(34)
            .constraintSize({ maxWidth: 120 })
            .padding({ left: 12, right: 12 })
            .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 13 })
            .fontSize(13)
            .fontColor(ThemeColors.WHITE)
            .backgroundColor(ThemeColors.AMBER)
            .borderRadius(17)
            .onClick(() => {
              this.openQuickGiveRecord();
            })
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
      .padding({ left: 16, right: 16, top: 14, bottom: 8 })

      // 顶部平级双分段切换器：「人情日历」 | 「待还备忘」
      Row() {
        Row({ space: 4 }) {
          Row({ space: 5 }) {
            Text('人情日历')
              .fontSize(14)
              .minFontSize(11)
              .maxFontSize(14)
              .fontWeight(this.activeSegment === 0 ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.activeSegment === 0 ? this.palette().primary : ThemeColors.INK_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
            if (this.upcomingReminders.length > 0) {
              Text(`${this.upcomingReminders.length}`)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.activeSegment === 0 ? ThemeColors.WHITE : this.palette().primary)
                .backgroundColor(this.activeSegment === 0 ? this.palette().primary : this.palette().primarySoft)
                .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                .borderRadius(9)
                .maxLines(1)
                .flexShrink(0)
            }
          }
          .layoutWeight(1)
          .height(38)
          .padding({ left: 6, right: 6 })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .backgroundColor(this.activeSegment === 0 ? ThemeColors.PAPER_CARD : '#00000000')
          .border({
            width: this.activeSegment === 0 ? 1 : 0,
            color: ThemeColors.PAPER_BORDER
          })
          .borderRadius(10)
          .stateStyles({
            normal: this.tapNormalStyle,
            pressed: this.tapPressedStyle
          })
          .onClick(() => {
            this.switchSegment(0);
          })

          Row({ space: 5 }) {
            Text('待还备忘')
              .fontSize(14)
              .minFontSize(11)
              .maxFontSize(14)
              .fontWeight(this.activeSegment === 1 ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.activeSegment === 1 ? ThemeColors.AMBER : ThemeColors.INK_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
            if (this.pendingRepayCount > 0) {
              Text(`${this.pendingRepayCount}`)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.activeSegment === 1 ? ThemeColors.WHITE : ThemeColors.AMBER)
                .backgroundColor(this.activeSegment === 1 ? ThemeColors.AMBER : ThemeColors.AMBER_SOFT)
                .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                .borderRadius(9)
                .maxLines(1)
                .flexShrink(0)
            }
          }
          .layoutWeight(1)
          .height(38)
          .padding({ left: 6, right: 6 })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .backgroundColor(this.activeSegment === 1 ? ThemeColors.PAPER_CARD : '#00000000')
          .border({
            width: this.activeSegment === 1 ? 1 : 0,
            color: ThemeColors.PAPER_BORDER
          })
          .borderRadius(10)
          .stateStyles({
            normal: this.tapNormalStyle,
            pressed: this.tapPressedStyle
          })
          .onClick(() => {
            this.switchSegment(1);
          })
        }
        .width('100%')
        .padding(4)
        .backgroundColor(ThemeColors.PAPER_SURFACE)
        .border({ width: 1, color: ThemeColors.PAPER_BORDER })
        .borderRadius(14)
      }
      .width('100%')
      .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
      .padding({ left: 16, right: 16, bottom: 10 })

      // 使用 Tabs 保活「人情日历」与「待还备忘」，双向绑定 index 并由 TabsController.changeIndex 驱动动效
      Tabs({ barPosition: BarPosition.Start, index: $$this.activeSegment, controller: this.segmentTabsController }) {
        TabContent() {
        // 分段 0：人情日历（黄历抬头融合月历 + 即将到来的人情提醒）
        Scroll() {
          Column({ space: 16 }) {
            // 一体化新中式黄历月历卡（顶部紧致主题黄历条 + 页内直选年月/可翻动月历 + 当日事件明细）
            Column() {
              // 顶部主题黄历抬头条（消除重复大卡片，首屏直接展示月历）
              Row({ space: 10 }) {
                SealBadge({
                  sealText: this.selectedDateLunar.zodiac.length > 0 ? this.selectedDateLunar.zodiac : '历',
                  accentColor: '#FCE9C2',
                  badgeSize: 38,
                  filled: false
                })

                Column({ space: 2 }) {
                  Text(`${this.selectedDateSolar} ${this.selectedDateWeekday}`)
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColors.WHITE)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`农历 ${this.selectedDateLunar.fullText}`)
                    .fontSize(12)
                    .fontColor('#FCE9C2')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                if (this.isViewingToday()) {
                  Text('今日')
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FCE9C2')
                    .backgroundColor(ThemeColors.WHITE_ALPHA_20)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .borderRadius(10)
                } else {
                  Text('回今日')
                    .height(32)
                    .padding({ left: 12, right: 12 })
                    .textAlign(TextAlign.Center)
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.palette().primaryDark)
                    .backgroundColor('#FCE9C2')
                    .borderRadius(16)
                    .onClick(() => {
                      this.jumpToToday();
                    })
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              .borderRadius({ topLeft: 15, topRight: 15 })
              .linearGradient({
                angle: 135,
                colors: [
                  [this.palette().primary, 0.0],
                  [this.palette().primaryDark, 1.0]
                ]
              })
              .alignItems(VerticalAlign.Center)

              // 月历主体（直接页内切年/切月与 12 月快选，无多余套娃弹窗）
              Column({ space: 10 }) {
                if (this.showYearMonthPicker) {
                  // 页内年月直选顶栏（-5年 / -1年 / 当前选年 / +1年 / +5年）
                  Row({ space: 4 }) {
                    Text('-5')
                      .width(36)
                      .height(36)
                      .textAlign(TextAlign.Center)
                      .fontSize(12)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.INK_SECONDARY)
                      .backgroundColor(ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .opacity(this.pickerYear <= CALENDAR_MIN_YEAR ? 0.35 : 1.0)
                      .accessibilityText('前移5年')
                      .onClick(() => {
                        this.shiftPickerYear(-5);
                      })

                    Text('‹')
                      .width(32)
                      .height(36)
                      .textAlign(TextAlign.Center)
                      .fontSize(20)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.INK_PRIMARY)
                      .backgroundColor(ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .opacity(this.pickerYear <= CALENDAR_MIN_YEAR ? 0.35 : 1.0)
                      .accessibilityText('上一年')
                      .onClick(() => {
                        this.shiftPickerYear(-1);
                      })

                    Row({ space: 5 }) {
                      Text(`${this.pickerYear}年`)
                        .fontSize(15)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(this.palette().primary)
                        .maxLines(1)
                      Text('▴')
                        .fontSize(12)
                        .fontColor(this.palette().primary)
                    }
                    .layoutWeight(1)
                    .height(36)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(this.palette().primarySoft)
                    .border({ width: 1, color: this.palette().primary })
                    .borderRadius(10)
                    .accessibilityText(`${this.pickerYear}年，点击收起年月选择`)
                    .onClick(() => {
                      this.toggleYearMonthPicker();
                    })

                    Text('›')
                      .width(32)
                      .height(36)
                      .textAlign(TextAlign.Center)
                      .fontSize(20)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.INK_PRIMARY)
                      .backgroundColor(ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .opacity(this.pickerYear >= CALENDAR_MAX_YEAR ? 0.35 : 1.0)
                      .accessibilityText('下一年')
                      .onClick(() => {
                        this.shiftPickerYear(1);
                      })

                    Text('+5')
                      .width(36)
                      .height(36)
                      .textAlign(TextAlign.Center)
                      .fontSize(12)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.INK_SECONDARY)
                      .backgroundColor(ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .opacity(this.pickerYear >= CALENDAR_MAX_YEAR ? 0.35 : 1.0)
                      .accessibilityText('后移5年')
                      .onClick(() => {
                        this.shiftPickerYear(5);
                      })
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  // 4×3 月份直选面板（点选即跳转对应年月并回到日历格）
                  Column({ space: 8 }) {
                    ForEach(this.monthRows, (rowMonths: number[]) => {
                      Row({ space: 8 }) {
                        ForEach(rowMonths, (month: number) => {
                          Column({ space: 3 }) {
                            Text(`${month}月`)
                              .fontSize(14)
                              .fontWeight(
                                (this.pickerYear === this.displayYear && month === this.displayMonth) ||
                                (this.pickerYear === this.getTodayYear() && month === this.getTodayMonth())
                                  ? FontWeight.Bold : FontWeight.Medium
                              )
                              .fontColor(
                                this.pickerYear === this.displayYear && month === this.displayMonth
                                  ? ThemeColors.WHITE
                                  : (this.pickerYear === this.getTodayYear() && month === this.getTodayMonth()
                                    ? this.palette().primary
                                    : ThemeColors.INK_PRIMARY)
                              )
                              .maxLines(1)

                            Row() {
                              if (this.hasEventsInPickerMonth(month)) {
                                Column()
                                  .width(5)
                                  .height(5)
                                  .borderRadius(3)
                                  .backgroundColor(
                                    this.pickerYear === this.displayYear && month === this.displayMonth
                                      ? '#FCE9C2'
                                      : this.palette().primary
                                  )
                              }
                            }
                            .height(5)
                            .alignItems(VerticalAlign.Center)
                          }
                          .layoutWeight(1)
                          .constraintSize({ minHeight: 44 })
                          .padding({ top: 4, bottom: 4 })
                          .justifyContent(FlexAlign.Center)
                          .alignItems(HorizontalAlign.Center)
                          .backgroundColor(
                            this.pickerYear === this.displayYear && month === this.displayMonth
                              ? this.palette().primary
                              : (this.pickerYear === this.getTodayYear() && month === this.getTodayMonth()
                                ? this.palette().primarySoft
                                : ThemeColors.PAPER_CARD)
                          )
                          .border({
                            width: this.pickerYear === this.displayYear && month === this.displayMonth ? 0 : 1,
                            color: this.pickerYear === this.getTodayYear() && month === this.getTodayMonth()
                              ? this.palette().primary
                              : ThemeColors.PAPER_BORDER
                          })
                          .borderRadius(10)
                          .onClick(() => {
                            this.selectYearMonth(this.pickerYear, month);
                          })
                        }, (month: number): string =>
                          `ym_${this.pickerYear}_${month}_${this.displayYear}_${this.displayMonth}_${this.todayStr}_${this.hasEventsInPickerMonth(month) ? 1 : 0}_${this.themeId}`
                        )
                      }
                      .width('100%')
                    }, (_row: number[], rIdx: number): string =>
                      `ym_row_${this.pickerYear}_${rIdx}_${this.displayYear}_${this.displayMonth}_${this.dataVersion}_${this.pickerYearEventMonths.join(',')}_${this.themeId}`
                    )

                    Row({ space: 8 }) {
                      Row({ space: 4 }) {
                        Column().width(6).height(6).borderRadius(3).backgroundColor(this.palette().primary)
                        Text('有事月份')
                          .fontSize(11)
                          .fontColor(ThemeColors.INK_MUTED)
                      }
                      .alignItems(VerticalAlign.Center)

                      Blank()

                      if (this.pickerYear !== this.getTodayYear()) {
                        Text('今年')
                          .height(34)
                          .padding({ left: 12, right: 12 })
                          .textAlign(TextAlign.Center)
                          .fontSize(12)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.palette().primary)
                          .backgroundColor(this.palette().primarySoft)
                          .borderRadius(17)
                          .onClick(() => {
                            this.pickerYear = this.getTodayYear();
                            this.refreshPickerYearEvents();
                          })
                      }

                      Text('返回日历')
                        .height(34)
                        .padding({ left: 12, right: 12 })
                        .textAlign(TextAlign.Center)
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(ThemeColors.INK_SECONDARY)
                        .backgroundColor(ThemeColors.PAPER_CARD)
                        .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                        .borderRadius(17)
                        .onClick(() => {
                          this.showYearMonthPicker = false;
                        })
                    }
                    .width('100%')
                    .padding({ top: 4 })
                    .alignItems(VerticalAlign.Center)
                  }
                  .width('100%')
                  .padding(10)
                  .backgroundColor(ThemeColors.PAPER_SURFACE)
                  .borderRadius(12)
                  .transition(TransitionEffect.OPACITY.animation({ duration: MotionConstants.PANEL_MS, curve: Curve.FastOutSlowIn }))
                } else {
                  // 页内年月翻动顶栏（« 去年 / ‹ 上月 / YYYY年M月 ▾ 展开直选 / › 下月 / » 明年）
                  Row({ space: 4 }) {
                    Text('«')
                      .width(30)
                      .height(38)
                      .flexShrink(0)
                      .textAlign(TextAlign.Center)
                      .fontSize(16)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.INK_SECONDARY)
                      .backgroundColor(ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .opacity(this.displayYear <= CALENDAR_MIN_YEAR ? 0.35 : 1.0)
                      .accessibilityText('上一年')
                      .onClick(() => {
                        this.shiftCalendarMonth(-12);
                      })

                    Text('‹')
                      .width(30)
                      .height(38)
                      .flexShrink(0)
                      .textAlign(TextAlign.Center)
                      .fontSize(20)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.INK_PRIMARY)
                      .backgroundColor(ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .opacity(this.isAtMinMonth() ? 0.35 : 1.0)
                      .accessibilityText('上一月')
                      .onClick(() => {
                        this.shiftCalendarMonth(-1);
                      })

                    Row({ space: 4 }) {
                      Text(`${this.displayYear}年${this.displayMonth}月`)
                        .fontSize(15)
                        .minFontSize(12)
                        .maxFontSize(15)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(ThemeColors.INK_PRIMARY)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .flexShrink(1)
                      Text('▾')
                        .fontSize(12)
                        .fontColor(this.palette().primary)
                        .flexShrink(0)
                    }
                    .layoutWeight(1)
                    .height(38)
                    .padding({ left: 4, right: 4 })
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(ThemeColors.PAPER_SURFACE)
                    .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                    .borderRadius(10)
                    .accessibilityText(`${this.displayYear}年${this.displayMonth}月，点击展开年月选择`)
                    .onClick(() => {
                      this.toggleYearMonthPicker();
                    })

                    Text('›')
                      .width(30)
                      .height(38)
                      .flexShrink(0)
                      .textAlign(TextAlign.Center)
                      .fontSize(20)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.INK_PRIMARY)
                      .backgroundColor(ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .opacity(this.isAtMaxMonth() ? 0.35 : 1.0)
                      .accessibilityText('下一月')
                      .onClick(() => {
                        this.shiftCalendarMonth(1);
                      })

                    Text('»')
                      .width(30)
                      .height(38)
                      .flexShrink(0)
                      .textAlign(TextAlign.Center)
                      .fontSize(16)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.INK_SECONDARY)
                      .backgroundColor(ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .opacity(this.displayYear >= CALENDAR_MAX_YEAR ? 0.35 : 1.0)
                      .accessibilityText('下一年')
                      .onClick(() => {
                        this.shiftCalendarMonth(12);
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
                        .fontColor(wIdx === 0 || wIdx === 6 ? this.palette().primary : ThemeColors.INK_MUTED)
                    }, (dayLabel: string): string => `wk_${dayLabel}_${this.themeId}`)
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
                                  ? this.palette().primary
                                  : (cell.inCurrentMonth ? ThemeColors.INK_PRIMARY : ThemeColors.INK_MUTED)))
                              .maxLines(1)

                            Text(cell.lunarLabel)
                              .fontSize(10)
                              .fontColor(this.selectedDate === cell.dateStr
                                ? '#FCE9C2'
                                : (cell.isFestival && cell.inCurrentMonth ? this.palette().primary : ThemeColors.INK_MUTED))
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
                          .constraintSize({ minHeight: 50 })
                          .padding({ top: 3, bottom: 3 })
                          .justifyContent(FlexAlign.Center)
                          .alignItems(HorizontalAlign.Center)
                          .backgroundColor(this.getCellBgColor(cell))
                          .border({ width: this.getCellBorderWidth(cell), color: this.getCellBorderColor(cell) })
                          .borderRadius(10)
                          .opacity(cell.inCurrentMonth ? 1.0 : 0.42)
                          .onClick(() => {
                            this.selectCalendarCell(cell);
                          })
                        }, (cell: CalendarDayCell): string =>
                          `d_${cell.dateStr}_${cell.inCurrentMonth ? 1 : 0}_${cell.hasReminder ? 1 : 0}_${cell.hasRecord ? 1 : 0}_${cell.hasDoneReminder ? 1 : 0}_${this.selectedDate === cell.dateStr ? 1 : 0}_${this.themeId}`
                        )
                      }
                      .width('100%')
                    }, (_week: CalendarDayCell[], weekIdx: number): string =>
                      `row_${this.displayYear}_${this.displayMonth}_${weekIdx}_${this.selectedDate}_${this.dataVersion}_${this.themeId}`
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
                      this.LegendDot(ThemeColors.VERMILION, '提醒')
                      this.LegendDot(ThemeColors.GOLD_DARK, '礼金')
                      this.LegendDot(ThemeColors.JADE, '已办')
                    }

                    Blank()

                    Text(this.monthSummary.eventDaysCount > 0
                      ? `本月 ${this.monthSummary.eventDaysCount} 天有事`
                      : '左右滑可翻月')
                      .fontSize(11)
                      .fontWeight(this.monthSummary.eventDaysCount > 0 ? FontWeight.Medium : FontWeight.Regular)
                      .fontColor(this.monthSummary.eventDaysCount > 0 ? ThemeColors.VERMILION : ThemeColors.INK_MUTED)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .flexShrink(1)
                  }
                  .width('100%')
                  .padding({ top: 8 })
                  .border({ width: { top: 1 }, color: ThemeColors.DIVIDER })
                  .alignItems(VerticalAlign.Center)
                }

                // 选中日期的当日事项明细区
                Column({ space: 8 }) {
                  Flex({
                    direction: FlexDirection.Row,
                    wrap: FlexWrap.Wrap,
                    justifyContent: FlexAlign.SpaceBetween,
                    alignItems: ItemAlign.Center
                  }) {
                    Column({ space: 2 }) {
                      Text(`${DateUtil.toShortDisplayDate(this.selectedDate)} · 当日事项`)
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
                    .constraintSize({ minWidth: 132 })
                    .margin({ right: 8, bottom: 4 })
                    .alignItems(HorizontalAlign.Start)

                    Row({ space: 6 }) {
                      Button('+ 添提醒')
                        .height(34)
                        .padding({ left: 10, right: 10 })
                        .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 11 })
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(ThemeColors.VERMILION)
                        .backgroundColor(ThemeColors.VERMILION_SOFT)
                        .borderRadius(17)
                        .onClick(() => {
                          this.openReminderEditor(undefined, this.selectedDate);
                        })

                      Button('+ 记一笔')
                        .height(34)
                        .padding({ left: 10, right: 10 })
                        .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 11 })
                        .fontSize(11)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(ThemeColors.GOLD_DARK)
                        .backgroundColor(ThemeColors.GOLD_SOFT)
                        .borderRadius(17)
                        .onClick(() => {
                          this.openRecordEditorForDate(this.selectedDate);
                        })
                    }
                    .flexShrink(0)
                    .margin({ bottom: 4 })
                  }
                  .width('100%')

                  if (
                    this.selectedDateReminders.length === 0 &&
                    this.selectedDateBooks.length === 0 &&
                    this.selectedDateRecords.length === 0
                  ) {
                    Text('当日暂无日程提醒或礼金往来，可点击上方按钮快速记事')
                      .fontSize(12)
                      .fontColor(ThemeColors.INK_MUTED)
                      .padding({ top: 2, bottom: 2 })
                  } else {
                    Column({ space: 6 }) {
                      ForEach(this.selectedDateReminders, (rem: ReminderEvent) => {
                        Row({ space: 8 }) {
                          Text(rem.status === ReminderStatus.UPCOMING ? '提醒' : '已办')
                            .fontSize(10)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(rem.status === ReminderStatus.UPCOMING
                              ? (rem.category === '奠仪' ? ThemeColors.SLATE : ThemeColors.VERMILION)
                              : ThemeColors.JADE)
                            .backgroundColor(rem.status === ReminderStatus.UPCOMING
                              ? (rem.category === '奠仪' ? ThemeColors.SLATE_SOFT : ThemeColors.VERMILION_SOFT)
                              : ThemeColors.JADE_SOFT)
                            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                            .borderRadius(6)
                            .maxLines(1)
                            .flexShrink(0)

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
                              minTextFontSize: 10,
                              textColor: ThemeColors.GOLD_DARK,
                              textFontWeight: FontWeight.Bold
                            })
                          } else {
                            Text('详情 >')
                              .fontSize(11)
                              .fontColor(ThemeColors.INK_MUTED)
                              .maxLines(1)
                              .flexShrink(0)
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
                            .maxLines(1)
                            .flexShrink(0)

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
                            .maxLines(1)
                            .flexShrink(0)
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
                            .maxLines(1)
                            .flexShrink(0)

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
                            minTextFontSize: 10,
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
                        .height(36)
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
              .padding({ left: 12, right: 12, top: 12, bottom: 12 })
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .borderRadius(16)
            .clip(true)

            // 即将到来的人情提醒（默认精选前 3 条，超出支持展开）
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                Row({ space: 6 }) {
                  Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.VERMILION)
                  Text('即将到来的人情提醒')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .flexShrink(1)
                  if (this.upcomingReminders.length > 0) {
                    Text(`${this.upcomingReminders.length}`)
                      .fontSize(11)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.VERMILION)
                      .backgroundColor(ThemeColors.VERMILION_SOFT)
                      .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                      .borderRadius(8)
                      .maxLines(1)
                  }
                }
                .layoutWeight(1)
                .alignItems(VerticalAlign.Center)

                if (this.completedReminders.length > 0) {
                  Text(this.showCompleted ? '隐藏已完成' : `已完成(${this.completedReminders.length})`)
                    .height(36)
                    .padding({ left: 10, right: 4 })
                    .textAlign(TextAlign.Center)
                    .fontSize(12)
                    .fontColor(ThemeColors.VERMILION)
                    .maxLines(1)
                    .flexShrink(0)
                    .onClick(() => {
                      this.showCompleted = !this.showCompleted;
                    })
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              if (this.upcomingReminders.length === 0) {
                EmptyStateView({
                  sealChar: '历',
                  title: '近期暂无待办提醒',
                  subtitle: '添加亲友红白事、乔迁、寿宴或探望等重要日期，系统将提前提醒您备礼',
                  actionLabel: '添加人情提醒',
                  onAction: (): void => {
                    this.openReminderEditor(undefined);
                  }
                })
              } else {
                Column({ space: 10 }) {
                  ForEach(this.getVisibleUpcomingReminders(), (item: ReminderEvent) => {
                    Column({ space: 10 }) {
                      // 顶部日程内容区（独立点击进入编辑，与底部操作栏零嵌套冲突）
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
                                ? ThemeColors.WHITE
                                : (item.category === '奠仪' ? ThemeColors.SLATE : ThemeColors.VERMILION))
                              .backgroundColor(DateUtil.daysFromToday(item.eventDate) <= 3
                                ? (item.category === '奠仪' ? ThemeColors.SLATE : ThemeColors.VERMILION)
                                : (item.category === '奠仪' ? ThemeColors.SLATE_SOFT : ThemeColors.VERMILION_SOFT))
                              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                              .borderRadius(10)
                              .maxLines(1)
                              .flexShrink(0)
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
                      Row({ space: 6 }) {
                        Row({ space: 4 }) {
                          if (item.plannedAmount > 0) {
                            Text('预算')
                              .fontSize(11)
                              .fontColor(ThemeColors.INK_MUTED)
                              .maxLines(1)
                              .flexShrink(0)
                            PrivacyMaskText({
                              amount: item.plannedAmount,
                              mode: 'plain',
                              textFontSize: 13,
                              minTextFontSize: 10,
                              textColor: ThemeColors.GOLD_DARK,
                              textFontWeight: FontWeight.Bold
                            })
                          }
                        }
                        .layoutWeight(1)
                        .height(34)
                        .alignItems(VerticalAlign.Center)
                        .onClick(() => {
                          this.openReminderEditor(item.id);
                        })

                        Button('标记已办')
                          .height(34)
                          .padding({ left: 10, right: 10 })
                          .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 12 })
                          .fontSize(12)
                          .fontColor(ThemeColors.INK_SECONDARY)
                          .backgroundColor(ThemeColors.PAPER_SURFACE)
                          .borderRadius(17)
                          .onClick(() => {
                            this.handleMarkDone(item);
                          })

                        Button('一键转记账')
                          .height(34)
                          .padding({ left: 10, right: 10 })
                          .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 12 })
                          .fontSize(12)
                          .fontColor(ThemeColors.WHITE)
                          .backgroundColor(ThemeColors.VERMILION)
                          .borderRadius(17)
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
                    .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                    .borderRadius(14)
                  }, (item: ReminderEvent): string => `${item.id}_${item.updatedAt}_${this.todayStr}`)

                  if (this.upcomingReminders.length > MAX_INLINE_UPCOMING_REMINDERS) {
                    Row() {
                      Text(this.showAllUpcoming
                        ? '收起部分提醒 ▴'
                        : `展开其余 ${this.upcomingReminders.length - MAX_INLINE_UPCOMING_REMINDERS} 条提醒 ▾`)
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(ThemeColors.VERMILION)
                    }
                    .width('100%')
                    .height(38)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(ThemeColors.PAPER_CARD)
                    .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                    .borderRadius(12)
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
                          .maxLines(1)
                          .flexShrink(0)
                        Text(doneItem.title)
                          .fontSize(13)
                          .fontColor(ThemeColors.INK_MUTED)
                          .layoutWeight(1)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(doneItem.eventDate)
                          .fontSize(12)
                          .fontColor(ThemeColors.INK_MUTED)
                          .maxLines(1)
                          .flexShrink(0)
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
                .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                .borderRadius(12)
              }
            }
            .width('100%')
            .margin({ bottom: 42 })
          }
          .width('100%')
          .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
          .padding({ left: 16, right: 16 })
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring)
        .scrollBar(BarState.Off)
        }

        TabContent() {
        // 分段 1：待还备忘（外层原生 Column 承接满高尺寸，确保内嵌虚拟化 List 满高流畅滚动）
        Column() {
          PendingRepayListView({
            showEmptyBackAction: false,
            bottomSafePadding: 44
          })
        }
        .width('100%')
        .height('100%')
        }
      }
      .barHeight(0)
      .scrollable(false)
      .animationDuration(MotionConstants.SEGMENT_MS)
      .onChange((index: number) => {
        if (index === 1) {
          this.showYearMonthPicker = false;
        }
        this.activeSegment = index;
      })
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeColors.PAPER_BG)
  }
}
