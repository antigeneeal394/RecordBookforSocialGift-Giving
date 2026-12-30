import { GiftDirection, RepayStatus } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { EmptyStateView } from '../components/EmptyStateView';
import { GiftBookManagerView } from '../components/GiftBookManagerView';
import { GiftRecordRow } from '../components/GiftRecordRow';
import { PrivacyMaskText } from '../components/PrivacyMaskText';
import { SealBadge } from '../components/SealBadge';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord, RecordFilter } from '../model/GiftRecord';
import { RecordEditorParams } from '../model/RouteParams';
import { OverviewStats } from '../model/StatisticsModel';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { AnalyticsEngine } from '../utils/AnalyticsEngine';
import { DateUtil } from '../utils/DateUtil';
import { UiHelper } from '../utils/UiHelper';
import { ContactsView } from './ContactsView';

const HOME_RECORDS_PAGE_SIZE: number = 20;

/**
 * Tab 1：合并后的「礼簿」首页（顶部三段切换：「往来明细」「礼簿管理」「亲友档案」，去重精简、零重复展示）
 */
@Component
export struct LedgerHomeView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;

  @State activeSegment: number = 0; // 0 = 往来明细, 1 = 礼簿管理, 2 = 亲友档案
  @State selectedYear: number = 0; // 0 = 全部
  @State availableYears: number[] = [];
  @State directionFilter: string = 'ALL'; // 'ALL' | 'RECEIVE' | 'GIVE' | 'PENDING'
  @State searchKeyword: string = '';
  @State sortMode: string = 'date_desc'; // 'date_desc' | 'date_asc' | 'amount_desc' | 'amount_asc'
  @State visibleRecordLimit: number = HOME_RECORDS_PAGE_SIZE;

  @State bookCount: number = 0;
  @State contactCount: number = 0;
  @State totalRecordCount: number = 0;
  @State bookFormOpen: boolean = false;
  @State bookFormToggleTick: number = 0;
  @State todayLunarText: string = DateUtil.solarToLunar(DateUtil.todayStr()).fullText;

  @State overview: OverviewStats = new OverviewStats();
  @State filteredRecords: GiftRecord[] = [];
  private todayDateKey: string = DateUtil.todayStr();
  private allRecordsCache: GiftRecord[] = [];
  private bookTitleMap: Map<string, string> = new Map<string, string>();
  private togglingIds: Set<string> = new Set<string>();
  private segmentTabsController: TabsController = new TabsController();
  private searchTimer: number = -1;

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

  aboutToAppear(): void {
    this.refreshData();
  }

  aboutToDisappear(): void {
    this.clearSearchTimer();
  }

  private clearSearchTimer(): void {
    if (this.searchTimer >= 0) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
  }

  private scheduleSearchFilter(): void {
    this.clearSearchTimer();
    this.searchTimer = setTimeout(() => {
      this.searchTimer = -1;
      this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
      this.applyRecordFilter();
    }, MotionConstants.SEARCH_DEBOUNCE_MS);
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  private switchSegment(index: number): void {
    if (this.activeSegment === index) {
      return;
    }
    try {
      this.segmentTabsController.changeIndex(index);
    } catch (_err) {
      this.activeSegment = index;
    }
  }

  private cycleSortMode(): void {
    if (this.sortMode === 'date_desc') {
      this.sortMode = 'amount_desc';
    } else if (this.sortMode === 'amount_desc') {
      this.sortMode = 'amount_asc';
    } else if (this.sortMode === 'amount_asc') {
      this.sortMode = 'date_asc';
    } else {
      this.sortMode = 'date_desc';
    }
    this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
    this.applyRecordFilter();
  }

  private getSortLabel(): string {
    if (this.sortMode === 'amount_desc') {
      return '金额高到低';
    }
    if (this.sortMode === 'amount_asc') {
      return '金额低到高';
    }
    if (this.sortMode === 'date_asc') {
      return '最早日期';
    }
    return '最新日期';
  }

  refreshData(): void {
    const today: string = DateUtil.todayStr();
    if (today !== this.todayDateKey) {
      this.todayDateKey = today;
      this.todayLunarText = DateUtil.solarToLunar(today).fullText;
    }
    const service: AppStateService = AppStateService.getInstance();
    const allBooks: GiftBook[] = service.getBooks();
    const allRecords: GiftRecord[] = service.getRecords();
    this.allRecordsCache = allRecords;
    this.bookCount = allBooks.length;
    this.contactCount = service.getContacts().length;
    this.totalRecordCount = allRecords.length;

    this.bookTitleMap = new Map<string, string>();
    for (let i: number = 0; i < allBooks.length; i++) {
      this.bookTitleMap.set(allBooks[i].id, allBooks[i].title);
    }

    this.availableYears = AnalyticsEngine.extractAvailableYears(allRecords);
    if (this.selectedYear > 0 && !this.availableYears.includes(this.selectedYear)) {
      this.selectedYear = 0;
    }
    this.overview = AnalyticsEngine.computeOverview(allRecords, this.selectedYear);
    this.applyRecordFilter();
  }

  private applyRecordFilter(): void {
    const filter: RecordFilter = new RecordFilter();
    filter.year = this.selectedYear;
    filter.keyword = this.searchKeyword;
    filter.sortMode = this.sortMode;
    if (this.directionFilter === 'PENDING') {
      filter.onlyPendingRepay = true;
    } else {
      filter.direction = this.directionFilter;
    }
    this.filteredRecords = AnalyticsEngine.filterRecords(this.allRecordsCache, filter);
  }

  private getVisibleRecords(): GiftRecord[] {
    if (this.filteredRecords.length <= this.visibleRecordLimit) {
      return this.filteredRecords;
    }
    return this.filteredRecords.slice(0, this.visibleRecordLimit);
  }

  private openRecordEditor(params: RecordEditorParams): void {
    UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
  }

  private toggleMask(): void {
    const nextMasked: boolean = !this.amountMasked;
    AppStateService.getInstance().setAmountMasked(nextMasked).then(() => {
      UiHelper.showToast(this.getUIContext(), nextMasked ? '已开启金额隐私脱敏' : '已恢复显示具体金额');
    }).catch(() => {
      UiHelper.showToast(this.getUIContext(), '切换脱敏状态失败，请重试');
    });
  }

  private handleToggleRepay(record: GiftRecord): void {
    if (this.togglingIds.has(record.id)) {
      return;
    }
    this.togglingIds.add(record.id);
    AppStateService.getInstance().toggleRepayStatus(record.id).then((nextStatus: RepayStatus) => {
      this.togglingIds.delete(record.id);
      let msg: string = '已更新还礼状态';
      if (nextStatus === RepayStatus.REPAID) {
        msg = `已将「${record.contactName}」标为已还礼`;
      } else if (nextStatus === RepayStatus.PENDING) {
        msg = `已将「${record.contactName}」标为待还礼`;
      } else {
        msg = '已清除还礼标记';
      }
      UiHelper.showToast(this.getUIContext(), msg);
    }).catch(() => {
      this.togglingIds.delete(record.id);
      UiHelper.showToast(this.getUIContext(), '更新还礼状态失败，请重试');
    });
  }

  @Builder
  YearPill(label: string, yearVal: number) {
    Text(label)
      .fontSize(12)
      .fontWeight(this.selectedYear === yearVal ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.selectedYear === yearVal ? this.palette().primary : ThemeColors.WHITE_ALPHA_85)
      .backgroundColor(this.selectedYear === yearVal ? ThemeColors.WHITE : ThemeColors.WHITE_ALPHA_20)
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(12)
      .stateStyles({
        normal: this.tapNormalStyle,
        pressed: this.tapPressedStyle
      })
      .onClick(() => {
        if (this.selectedYear === yearVal) {
          return;
        }
        this.selectedYear = yearVal;
        this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
        this.overview = AnalyticsEngine.computeOverview(this.allRecordsCache, this.selectedYear);
        this.applyRecordFilter();
      })
  }

  @Builder
  FilterChip(label: string, key: string) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.directionFilter === key ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.directionFilter === key ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
      .backgroundColor(this.directionFilter === key ? this.palette().primary : ThemeColors.PAPER_CARD)
      .border({
        width: 1,
        color: this.directionFilter === key ? this.palette().primary : ThemeColors.PAPER_BORDER
      })
      .padding({ left: 13, right: 13, top: 6, bottom: 6 })
      .borderRadius(16)
      .stateStyles({
        normal: this.tapNormalStyle,
        pressed: this.tapPressedStyle
      })
      .onClick(() => {
        if (this.directionFilter === key) {
          return;
        }
        this.directionFilter = key;
        this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
        this.applyRecordFilter();
      })
  }

  private getSegmentCount(index: number): number {
    if (index === 1) {
      return this.bookCount;
    }
    if (index === 2) {
      return this.contactCount;
    }
    return 0;
  }

  @Builder
  SegmentTab(index: number, label: string) {
    Row({ space: 3 }) {
      Text(label)
        .fontSize(13)
        .minFontSize(10)
        .maxFontSize(13)
        .fontWeight(this.activeSegment === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.activeSegment === index ? this.palette().primary : ThemeColors.INK_SECONDARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)
      if (this.getSegmentCount(index) > 0) {
        Text(`${this.getSegmentCount(index)}`)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.activeSegment === index ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
          .backgroundColor(this.activeSegment === index ? this.palette().primary : ThemeColors.PAPER_BORDER)
          .padding({ left: 4, right: 4, top: 1, bottom: 1 })
          .borderRadius(8)
          .maxLines(1)
          .flexShrink(0)
      }
    }
    .layoutWeight(1)
    .height(36)
    .padding({ left: 4, right: 4 })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.activeSegment === index ? ThemeColors.PAPER_CARD : '#00000000')
    .border({
      width: this.activeSegment === index ? 1 : 0,
      color: ThemeColors.PAPER_BORDER
    })
    .borderRadius(10)
    .stateStyles({
      normal: this.tapNormalStyle,
      pressed: this.tapPressedStyle
    })
    .onClick(() => {
      this.switchSegment(index);
    })
  }

  build() {
    Column() {
      // 顶部栏（按当前分段仅展示 1 个主操作按钮，杜绝与底部导航重复）
      Row({ space: 8 }) {
        Row({ space: 10 }) {
          SealBadge({
            sealText: '礼',
            accentColor: this.palette().primary,
            badgeSize: 34,
            filled: true
          })

          Column({ space: 1 }) {
            Text('礼记 · 人情簿')
              .fontSize(18)
              .minFontSize(14)
              .maxFontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.todayLunarText)
              .fontSize(11)
              .fontColor(ThemeColors.INK_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)

        if (this.activeSegment === 0) {
          Text(this.amountMasked ? '已脱敏' : '脱敏')
            .height(34)
            .textAlign(TextAlign.Center)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.amountMasked ? ThemeColors.WHITE : this.palette().primary)
            .backgroundColor(this.amountMasked ? this.palette().primary : this.palette().primarySoft)
            .padding({ left: 12, right: 12 })
            .borderRadius(17)
            .maxLines(1)
            .flexShrink(0)
            .accessibilityText(this.amountMasked ? '金额已脱敏，点击恢复显示' : '点击隐藏具体金额')
            .stateStyles({
              normal: this.tapNormalStyle,
              pressed: this.tapPressedStyle
            })
            .onClick(() => {
              this.toggleMask();
            })
        } else if (this.activeSegment === 1) {
          Button(this.bookFormOpen ? '收起表单' : '+ 新建礼簿')
            .height(34)
            .constraintSize({ maxWidth: 124 })
            .padding({ left: 12, right: 12 })
            .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 13 })
            .fontSize(13)
            .fontColor(this.bookFormOpen ? ThemeColors.INK_SECONDARY : ThemeColors.WHITE)
            .backgroundColor(this.bookFormOpen ? ThemeColors.PAPER_SURFACE : this.palette().primary)
            .borderRadius(17)
            .onClick(() => {
              this.bookFormToggleTick += 1;
            })
        } else {
          Button('+ 记往来')
            .height(34)
            .constraintSize({ maxWidth: 120 })
            .padding({ left: 12, right: 12 })
            .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 13 })
            .fontSize(13)
            .fontColor(ThemeColors.WHITE)
            .backgroundColor(this.palette().primary)
            .borderRadius(17)
            .onClick(() => {
              const params: RecordEditorParams = { presetDirection: GiftDirection.GIVE };
              this.openRecordEditor(params);
            })
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      // 合并后的三段切换器：「往来明细」 | 「礼簿管理」 | 「亲友档案」
      Row() {
        Row({ space: 4 }) {
          this.SegmentTab(0, '往来明细')
          this.SegmentTab(1, '礼簿管理')
          this.SegmentTab(2, '亲友档案')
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

      // 使用 Tabs 保活「往来明细」「礼簿管理」「亲友档案」，双向绑定 index 并由 TabsController.changeIndex 驱动动效
      Tabs({ barPosition: BarPosition.Start, index: $$this.activeSegment, controller: this.segmentTabsController }) {
        TabContent() {
        // 分段 0：往来明细（精简朱砂总账卡 + 搜索筛选流水）
        Scroll() {
          Column({ space: 14 }) {
            // 紧致朱砂红人情总账汇总卡（去除与中央「记一笔」悬浮按钮重复的双记账按钮）
            Column({ space: 12 }) {
              Row({ space: 10 }) {
                Text('人情总账')
                  .fontSize(13)
                  .fontColor(ThemeColors.WHITE_ALPHA_85)
                  .maxLines(1)

                Scroll() {
                  Row({ space: 6 }) {
                    this.YearPill('全部', 0)
                    ForEach(this.availableYears, (y: number) => {
                      this.YearPill(`${y}年`, y)
                    }, (y: number): string => `yr_${y}_${this.themeId}_${this.selectedYear === y ? 1 : 0}`)
                  }
                }
                .layoutWeight(1)
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
                .align(Alignment.End)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Column({ space: 3 }) {
                Text('人情净结余（收礼 - 随礼）')
                  .fontSize(12)
                  .fontColor(ThemeColors.WHITE_ALPHA_85)

                PrivacyMaskText({
                  amount: this.overview.netBalance,
                  mode: 'net',
                  textFontSize: 28,
                  minTextFontSize: 18,
                  textColor: '#FFF7E6',
                  textFontWeight: FontWeight.Bold
                })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)

              Row() {
                Column({ space: 4 }) {
                  Text(`收礼 · ${this.overview.receiveCount}笔`)
                    .fontSize(11)
                    .fontColor(ThemeColors.WHITE_ALPHA_85)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  PrivacyMaskText({
                    amount: this.overview.totalReceived,
                    mode: 'plain',
                    textFontSize: 16,
                    minTextFontSize: 11,
                    textColor: ThemeColors.WHITE,
                    textFontWeight: FontWeight.Bold
                  })
                }
                .layoutWeight(1)
                .padding({ right: 6 })
                .alignItems(HorizontalAlign.Start)
                .stateStyles({
                  normal: this.tapNormalStyle,
                  pressed: this.tapPressedStyle
                })
                .onClick(() => {
                  this.directionFilter = GiftDirection.RECEIVE;
                  this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
                  this.applyRecordFilter();
                })

                Column().width(1).height(28).backgroundColor(ThemeColors.WHITE_ALPHA_20)

                Column({ space: 4 }) {
                  Text(`随礼 · ${this.overview.giveCount}笔`)
                    .fontSize(11)
                    .fontColor(ThemeColors.WHITE_ALPHA_85)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  PrivacyMaskText({
                    amount: this.overview.totalGiven,
                    mode: 'plain',
                    textFontSize: 16,
                    minTextFontSize: 11,
                    textColor: ThemeColors.WHITE,
                    textFontWeight: FontWeight.Bold
                  })
                }
                .layoutWeight(1)
                .padding({ left: 8, right: 6 })
                .alignItems(HorizontalAlign.Start)
                .stateStyles({
                  normal: this.tapNormalStyle,
                  pressed: this.tapPressedStyle
                })
                .onClick(() => {
                  this.directionFilter = GiftDirection.GIVE;
                  this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
                  this.applyRecordFilter();
                })

                Column().width(1).height(28).backgroundColor(ThemeColors.WHITE_ALPHA_20)

                Column({ space: 4 }) {
                  Text(`待还 · ${this.overview.pendingRepayCount}笔 >`)
                    .fontSize(11)
                    .fontColor('#FCE9C2')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  PrivacyMaskText({
                    amount: this.overview.pendingRepayAmount,
                    mode: 'plain',
                    textFontSize: 16,
                    minTextFontSize: 11,
                    textColor: '#FCE9C2',
                    textFontWeight: FontWeight.Bold
                  })
                }
                .layoutWeight(1)
                .padding({ left: 8 })
                .alignItems(HorizontalAlign.Start)
                .stateStyles({
                  normal: this.tapNormalStyle,
                  pressed: this.tapPressedStyle
                })
                .onClick(() => {
                  UiHelper.pushUrl(this.getUIContext(), 'pages/PendingRepayPage');
                })
              }
              .width('100%')
              .padding({ top: 10 })
              .border({ width: { top: 1 }, color: ThemeColors.WHITE_ALPHA_20 })
            }
            .width('100%')
            .padding(16)
            .linearGradient({
              angle: 140,
              colors: [
                [this.palette().primary, 0.0],
                [this.palette().primaryDark, 1.0]
              ]
            })
            .border({ width: 1, color: '#55D8B168' })
            .borderRadius(18)
            .shadow({ radius: 14, color: this.palette().shadowColor, offsetY: 6 })

            // 人情往来明细列表
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                Row({ space: 6 }) {
                  Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.GOLD).flexShrink(0)
                  Text('人情往来明细')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .flexShrink(1)
                  Text(`${this.filteredRecords.length} 笔`)
                    .fontSize(12)
                    .fontColor(ThemeColors.INK_MUTED)
                    .maxLines(1)
                    .flexShrink(0)
                }
                .layoutWeight(1)
                .alignItems(VerticalAlign.Center)

                Text(`${this.getSortLabel()} ▾`)
                  .height(32)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette().primary)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                  .padding({ left: 10, right: 10 })
                  .borderRadius(16)
                  .maxLines(1)
                  .flexShrink(0)
                  .accessibilityText(`当前排序：${this.getSortLabel()}，点击切换`)
                  .stateStyles({
                    normal: this.tapNormalStyle,
                    pressed: this.tapPressedStyle
                  })
                  .onClick(() => {
                    this.cycleSortMode();
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              // 搜索框（带一键清空）
              Row({ space: 6 }) {
                TextInput({ placeholder: '搜索亲友姓名、事由或备注...', text: this.searchKeyword })
                  .layoutWeight(1)
                  .height(38)
                  .maxLength(60)
                  .fontSize(14)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .placeholderColor(ThemeColors.INK_MUTED)
                  .backgroundColor(Color.Transparent)
                  .padding({ left: 4, right: 4 })
                  .onChange((val: string) => {
                    this.searchKeyword = val;
                    this.scheduleSearchFilter();
                  })

                if (this.searchKeyword.length > 0) {
                  Text('清空')
                    .height(34)
                    .textAlign(TextAlign.Center)
                    .fontSize(12)
                    .fontColor(ThemeColors.INK_MUTED)
                    .padding({ left: 8, right: 6 })
                    .onClick(() => {
                      this.clearSearchTimer();
                      this.searchKeyword = '';
                      this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
                      this.applyRecordFilter();
                    })
                }
              }
              .width('100%')
              .padding({ left: 10, right: 10 })
              .backgroundColor(ThemeColors.PAPER_CARD)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .borderRadius(12)
              .alignItems(VerticalAlign.Center)

              // 筛选胶囊（支持窄屏/大字号横向滑动不溢出）
              Scroll() {
                Row({ space: 8 }) {
                  this.FilterChip('全部', 'ALL')
                  this.FilterChip('收礼', GiftDirection.RECEIVE)
                  this.FilterChip('随礼', GiftDirection.GIVE)
                  this.FilterChip('待还礼', 'PENDING')
                }
              }
              .width('100%')
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)

              if (this.filteredRecords.length === 0) {
                EmptyStateView({
                  sealChar: '礼',
                  title: this.totalRecordCount === 0 ? '还没有人情往来记录' : '暂无符合条件的礼金记录',
                  subtitle: this.totalRecordCount === 0
                    ? '点击下方“+”或按钮记下第一笔，所有记录仅存本机沙箱安全可靠'
                    : '可尝试清空搜索词或切换年度/收随筛选条件',
                  actionLabel: this.totalRecordCount === 0 ? '记下第一笔' : '立即记一笔',
                  onAction: (): void => {
                    const params: RecordEditorParams = { presetDirection: GiftDirection.GIVE };
                    this.openRecordEditor(params);
                  }
                })
              } else {
                Column({ space: 10 }) {
                  ForEach(this.getVisibleRecords(), (rec: GiftRecord) => {
                    GiftRecordRow({
                      record: rec,
                      bookTitle: rec.bookId.length > 0 ? (this.bookTitleMap.get(rec.bookId) ?? '') : '',
                      onRowClick: (item: GiftRecord): void => {
                        const params: RecordEditorParams = { recordId: item.id };
                        this.openRecordEditor(params);
                      },
                      onToggleRepay: (item: GiftRecord): void => {
                        this.handleToggleRepay(item);
                      }
                    })
                  }, (rec: GiftRecord): string => `${rec.id}_${rec.updatedAt}_${rec.repayStatus}_${rec.bookId.length > 0 ? (this.bookTitleMap.get(rec.bookId) ?? '') : ''}`)

                  if (this.filteredRecords.length > this.visibleRecordLimit) {
                    Row() {
                      Text(`加载更多（剩余 ${this.filteredRecords.length - this.visibleRecordLimit} 笔）`)
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.palette().primary)
                    }
                    .width('100%')
                    .height(40)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(ThemeColors.PAPER_CARD)
                    .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                    .borderRadius(12)
                    .stateStyles({
                      normal: this.tapNormalStyle,
                      pressed: this.tapPressedStyle
                    })
                    .onClick(() => {
                      this.visibleRecordLimit += HOME_RECORDS_PAGE_SIZE;
                    })
                  }
                }
                .width('100%')
              }
            }
            .width('100%')
            .padding({ bottom: 42 })
          }
          .width('100%')
          .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
          .padding({ left: 16, right: 16, top: 2 })
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring)
        .scrollBar(BarState.Off)
        }

        TabContent() {
        // 分段 1：礼簿管理（完整新建/编辑/专场礼簿管理，直接置于合并后的「礼簿」页内）
        Column() {
          GiftBookManagerView({
            toggleFormTick: this.bookFormToggleTick,
            autoCreateOnAppear: false,
            bottomSafePadding: 44,
            onFormVisibleChange: (visible: boolean): void => {
              this.bookFormOpen = visible;
            }
          })
        }
        .width('100%')
        .height('100%')
        }

        TabContent() {
        // 分段 2：亲友档案（合并原「亲友」页内容，无重复顶栏）
        Column() {
          ContactsView({
            showTitleHeader: false,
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
