import { AppConstants, BookCoverOption, GiftDirection, RepayStatus } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { EmptyStateView } from '../components/EmptyStateView';
import { GiftRecordRow } from '../components/GiftRecordRow';
import { PrivacyMaskText } from '../components/PrivacyMaskText';
import { SealBadge } from '../components/SealBadge';
import { GiftBook, GiftBookSummary } from '../model/GiftBook';
import { GiftRecord, RecordFilter } from '../model/GiftRecord';
import { BookDetailParams, GiftBookListParams, RecordEditorParams } from '../model/RouteParams';
import { OverviewStats } from '../model/StatisticsModel';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  AppStateService
} from '../service/AppStateService';
import { AnalyticsEngine } from '../utils/AnalyticsEngine';
import { DateUtil } from '../utils/DateUtil';
import { UiHelper } from '../utils/UiHelper';

const HOME_RECORDS_PAGE_SIZE: number = 20;

/**
 * Tab 1：礼簿首页（朱砂总览卡 + 我的礼簿横滑 + 往来筛选流水）
 */
@Component
export struct LedgerHomeView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;

  @State selectedYear: number = 0; // 0 = 全部
  @State availableYears: number[] = [];
  @State directionFilter: string = 'ALL'; // 'ALL' | 'RECEIVE' | 'GIVE' | 'PENDING'
  @State searchKeyword: string = '';
  @State visibleRecordLimit: number = HOME_RECORDS_PAGE_SIZE;

  @State overview: OverviewStats = new OverviewStats();
  @State bookSummaries: GiftBookSummary[] = [];
  @State filteredRecords: GiftRecord[] = [];
  private bookTitleMap: Map<string, string> = new Map<string, string>();

  aboutToAppear(): void {
    this.refreshData();
  }

  refreshData(): void {
    const service: AppStateService = AppStateService.getInstance();
    const allBooks: GiftBook[] = service.getBooks();
    const allRecords: GiftRecord[] = service.getRecords();

    this.bookTitleMap = new Map<string, string>();
    for (let i: number = 0; i < allBooks.length; i++) {
      this.bookTitleMap.set(allBooks[i].id, allBooks[i].title);
    }

    this.availableYears = AnalyticsEngine.extractAvailableYears(allRecords);
    this.overview = AnalyticsEngine.computeOverview(allRecords, this.selectedYear);
    this.bookSummaries = AnalyticsEngine.computeBookSummaries(allBooks, allRecords);

    const filter: RecordFilter = new RecordFilter();
    filter.year = this.selectedYear;
    filter.keyword = this.searchKeyword;
    if (this.directionFilter === 'PENDING') {
      filter.onlyPendingRepay = true;
    } else {
      filter.direction = this.directionFilter;
    }
    this.filteredRecords = AnalyticsEngine.filterRecords(allRecords, filter);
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

  private openBookDetail(bookId: string): void {
    const params: BookDetailParams = { bookId: bookId };
    UiHelper.pushUrl(this.getUIContext(), 'pages/GiftBookDetailPage', params);
  }

  private openBookList(autoCreate: boolean): void {
    const params: GiftBookListParams = { autoCreate: autoCreate };
    UiHelper.pushUrl(this.getUIContext(), 'pages/GiftBookListPage', params);
  }

  private toggleMask(): void {
    const nextMasked: boolean = !this.amountMasked;
    AppStateService.getInstance().setAmountMasked(nextMasked).then(() => {
      UiHelper.showToast(this.getUIContext(), nextMasked ? '已开启金额隐私脱敏' : '已恢复显示具体金额');
    });
  }

  private handleToggleRepay(record: GiftRecord): void {
    AppStateService.getInstance().toggleRepayStatus(record.id).then((nextStatus: RepayStatus) => {
      let msg: string = '已更新还礼状态';
      if (nextStatus === RepayStatus.REPAID) {
        msg = `已将「${record.contactName}」标为已还礼`;
      } else if (nextStatus === RepayStatus.PENDING) {
        msg = `已将「${record.contactName}」标为待还礼`;
      } else {
        msg = '已清除还礼标记';
      }
      UiHelper.showToast(this.getUIContext(), msg);
    });
  }

  @Builder
  YearPill(label: string, yearVal: number) {
    Text(label)
      .fontSize(12)
      .fontWeight(this.selectedYear === yearVal ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.selectedYear === yearVal ? ThemeColors.VERMILION : ThemeColors.WHITE_ALPHA_85)
      .backgroundColor(this.selectedYear === yearVal ? ThemeColors.WHITE : ThemeColors.WHITE_ALPHA_20)
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .borderRadius(12)
      .onClick(() => {
        this.selectedYear = yearVal;
        this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
        this.refreshData();
      })
  }

  @Builder
  FilterChip(label: string, key: string) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.directionFilter === key ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.directionFilter === key ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
      .backgroundColor(this.directionFilter === key ? ThemeColors.VERMILION : ThemeColors.PAPER_CARD)
      .border({
        width: 1,
        color: this.directionFilter === key ? ThemeColors.VERMILION : ThemeColors.PAPER_BORDER
      })
      .padding({ left: 13, right: 13, top: 6, bottom: 6 })
      .borderRadius(16)
      .onClick(() => {
        this.directionFilter = key;
        this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
        this.refreshData();
      })
  }

  @Builder
  GiftBookCard(item: GiftBookSummary) {
    Column() {
      Row() {
        // 左侧传统线装书脊装饰条
        Column({ space: 10 }) {
          Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
          Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
          Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
          Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
        }
        .width(18)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#26000000')

        Column() {
          Row() {
            Text(item.book.category)
              .fontSize(11)
              .fontColor(ThemeColors.WHITE)
              .backgroundColor(ThemeColors.WHITE_ALPHA_20)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(6)

            Blank()

            Text(`${item.recordCount} 笔`)
              .fontSize(11)
              .fontColor(ThemeColors.WHITE_ALPHA_85)
          }
          .width('100%')

          Text(item.book.title)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.WHITE)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 10 })

          Text(`${item.book.eventDate} · ${item.book.lunarDate}`)
            .fontSize(11)
            .fontColor(ThemeColors.WHITE_ALPHA_65)
            .margin({ top: 3 })
            .maxLines(1)

          Blank()

          Row() {
            Text('礼簿总额')
              .fontSize(11)
              .fontColor(ThemeColors.WHITE_ALPHA_65)
            Blank()
            PrivacyMaskText({
              amount: item.totalAmount,
              mode: 'plain',
              textFontSize: 16,
              textColor: '#FCE9C2',
              textFontWeight: FontWeight.Bold
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)
        }
        .layoutWeight(1)
        .height('100%')
        .padding({ left: 12, right: 12, top: 12, bottom: 12 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .height('100%')
    }
    .width(210)
    .height(134)
    .borderRadius(14)
    .clip(true)
    .linearGradient({
      angle: 135,
      colors: [
        [this.getBookPrimary(item.book.coverColor), 0.0],
        [this.getBookSecondary(item.book.coverColor), 1.0]
      ]
    })
    .border({ width: 1, color: '#40E2C07D' })
    .onClick(() => {
      this.openBookDetail(item.book.id);
    })
  }

  private getBookPrimary(coverColor: string): string {
    const opt: BookCoverOption = AppConstants.getCoverOption(coverColor);
    return opt.primaryColor;
  }

  private getBookSecondary(coverColor: string): string {
    const opt: BookCoverOption = AppConstants.getCoverOption(coverColor);
    return opt.secondaryColor;
  }

  build() {
    Column() {
      // 顶部栏
      Row({ space: 8 }) {
        Row({ space: 10 }) {
          SealBadge({
            sealText: '礼',
            accentColor: ThemeColors.VERMILION,
            badgeSize: 34,
            filled: true
          })

          Column({ space: 1 }) {
            Text('礼记 · 人情簿')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(DateUtil.solarToLunar(DateUtil.todayStr()).fullText)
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

        Row({ space: 8 }) {
          Text(this.amountMasked ? '已脱敏' : '脱敏')
            .height(32)
            .textAlign(TextAlign.Center)
            .fontSize(12)
            .fontColor(this.amountMasked ? ThemeColors.WHITE : ThemeColors.VERMILION)
            .backgroundColor(this.amountMasked ? ThemeColors.VERMILION : ThemeColors.VERMILION_SOFT)
            .padding({ left: 10, right: 10 })
            .borderRadius(16)
            .onClick(() => {
              this.toggleMask();
            })

          Text('设置')
            .height(32)
            .textAlign(TextAlign.Center)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColors.INK_SECONDARY)
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .padding({ left: 12, right: 12 })
            .borderRadius(16)
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/BackupPrivacyPage');
            })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 10 })

      Scroll() {
        Column({ space: 16 }) {
          // 朱砂红主账本汇总卡片
          Column({ space: 14 }) {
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
                  }, (y: number): string => `yr_${y}`)
                }
              }
              .layoutWeight(1)
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .align(Alignment.End)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Column({ space: 4 }) {
              Text('人情净结余（收礼 - 随礼）')
                .fontSize(12)
                .fontColor(ThemeColors.WHITE_ALPHA_65)

              PrivacyMaskText({
                amount: this.overview.netBalance,
                mode: 'net',
                textFontSize: 30,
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
                  .fontColor(ThemeColors.WHITE_ALPHA_65)
                  .maxLines(1)
                PrivacyMaskText({
                  amount: this.overview.totalReceived,
                  mode: 'plain',
                  textFontSize: 16,
                  textColor: ThemeColors.WHITE,
                  textFontWeight: FontWeight.Bold
                })
              }
              .layoutWeight(1)
              .padding({ right: 6 })
              .alignItems(HorizontalAlign.Start)
              .onClick(() => {
                this.directionFilter = GiftDirection.RECEIVE;
                this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
                this.refreshData();
              })

              Column().width(1).height(28).backgroundColor(ThemeColors.WHITE_ALPHA_20)

              Column({ space: 4 }) {
                Text(`随礼 · ${this.overview.giveCount}笔`)
                  .fontSize(11)
                  .fontColor(ThemeColors.WHITE_ALPHA_65)
                  .maxLines(1)
                PrivacyMaskText({
                  amount: this.overview.totalGiven,
                  mode: 'plain',
                  textFontSize: 16,
                  textColor: ThemeColors.WHITE,
                  textFontWeight: FontWeight.Bold
                })
              }
              .layoutWeight(1)
              .padding({ left: 8, right: 6 })
              .alignItems(HorizontalAlign.Start)
              .onClick(() => {
                this.directionFilter = GiftDirection.GIVE;
                this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
                this.refreshData();
              })

              Column().width(1).height(28).backgroundColor(ThemeColors.WHITE_ALPHA_20)

              Column({ space: 4 }) {
                Text(`待还 · ${this.overview.pendingRepayCount}笔 >`)
                  .fontSize(11)
                  .fontColor('#FCE9C2')
                  .maxLines(1)
                PrivacyMaskText({
                  amount: this.overview.pendingRepayAmount,
                  mode: 'plain',
                  textFontSize: 16,
                  textColor: '#FCE9C2',
                  textFontWeight: FontWeight.Bold
                })
              }
              .layoutWeight(1)
              .padding({ left: 8 })
              .alignItems(HorizontalAlign.Start)
              .onClick(() => {
                UiHelper.pushUrl(this.getUIContext(), 'pages/PendingRepayPage');
              })
            }
            .width('100%')
            .padding({ top: 10 })
            .border({ width: { top: 1 }, color: ThemeColors.WHITE_ALPHA_20 })

            // 快速操作双按钮
            Row({ space: 10 }) {
              Button('记一笔随礼')
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.VERMILION_DARK)
                .backgroundColor('#FFF7E8')
                .borderRadius(10)
                .onClick(() => {
                  const params: RecordEditorParams = { presetDirection: GiftDirection.GIVE };
                  this.openRecordEditor(params);
                })

              Button('记一笔收礼')
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.WHITE)
                .backgroundColor(ThemeColors.WHITE_ALPHA_20)
                .border({ width: 1, color: '#66FCE9C2' })
                .borderRadius(10)
                .onClick(() => {
                  const params: RecordEditorParams = { presetDirection: GiftDirection.RECEIVE };
                  this.openRecordEditor(params);
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(18)
          .borderRadius(18)
          .linearGradient({
            angle: 140,
            colors: [
              [ThemeColors.VERMILION, 0.0],
              [ThemeColors.VERMILION_DARK, 1.0]
            ]
          })
          .border({ width: 1, color: '#55D8B168' })
          .shadow({ radius: 14, color: '#288C1B18', offsetY: 6 })

          // 收礼礼簿专区
          Column({ space: 10 }) {
            Row() {
              Row({ space: 6 }) {
                Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.VERMILION)
                Text('我的礼簿')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text(`(${this.bookSummaries.length})`)
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
              }
              Blank()
              Text('管理礼簿 >')
                .fontSize(13)
                .fontColor(ThemeColors.VERMILION)
                .padding({ left: 8, top: 6, bottom: 6 })
                .onClick(() => {
                  this.openBookList(false);
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Scroll() {
              Row({ space: 12 }) {
                ForEach(this.bookSummaries, (summary: GiftBookSummary) => {
                  this.GiftBookCard(summary)
                }, (summary: GiftBookSummary): string => `${summary.book.id}_${summary.totalAmount}_${summary.recordCount}`)

                // 新建礼簿快捷卡
                Column({ space: 8 }) {
                  Text('+')
                    .fontSize(26)
                    .fontColor(ThemeColors.VERMILION)
                  Text('新建收礼礼簿')
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.INK_PRIMARY)
                  Text('婚礼 · 满月 · 乔迁')
                    .fontSize(11)
                    .fontColor(ThemeColors.INK_MUTED)
                }
                .width(136)
                .height(134)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .backgroundColor(ThemeColors.PAPER_CARD)
                .borderRadius(14)
                .border({ width: 1.5, color: ThemeColors.PAPER_BORDER, style: BorderStyle.Dashed })
                .onClick(() => {
                  this.openBookList(true);
                })
              }
            }
            .width('100%')
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
          }
          .width('100%')

          // 人情往来明细列表
          Column({ space: 10 }) {
            Row() {
              Row({ space: 6 }) {
                Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.GOLD)
                Text('人情往来明细')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
              }
              Blank()
              Text(`共 ${this.filteredRecords.length} 笔`)
                .fontSize(12)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')

            // 搜索框
            TextInput({ placeholder: '搜索亲友姓名、事由或备注...', text: this.searchKeyword })
              .height(40)
              .fontSize(14)
              .fontColor(ThemeColors.INK_PRIMARY)
              .placeholderColor(ThemeColors.INK_MUTED)
              .backgroundColor(ThemeColors.PAPER_CARD)
              .borderRadius(12)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .padding({ left: 14, right: 14 })
              .onChange((val: string) => {
                this.searchKeyword = val;
                this.visibleRecordLimit = HOME_RECORDS_PAGE_SIZE;
                this.refreshData();
              })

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
                title: '暂无符合条件的礼金记录',
                subtitle: '点击下方“记一笔”，记录每一份真挚的人情往来',
                actionLabel: '立即记一笔',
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
                }, (rec: GiftRecord): string => `${rec.id}_${rec.updatedAt}_${rec.repayStatus}`)

                if (this.filteredRecords.length > this.visibleRecordLimit) {
                  Row() {
                    Text(`加载更多（剩余 ${this.filteredRecords.length - this.visibleRecordLimit} 笔）`)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(ThemeColors.VERMILION)
                  }
                  .width('100%')
                  .height(40)
                  .justifyContent(FlexAlign.Center)
                  .alignItems(VerticalAlign.Center)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .borderRadius(12)
                  .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                  .onClick(() => {
                    this.visibleRecordLimit += HOME_RECORDS_PAGE_SIZE;
                  })
                }
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding({ bottom: 38 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColors.PAPER_BG)
  }
}
