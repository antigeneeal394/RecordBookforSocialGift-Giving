import { GiftDirection } from '../constants/AppConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { BarTrendChart } from '../components/BarTrendChart';
import { EmptyStateView } from '../components/EmptyStateView';
import { PrivacyMaskText } from '../components/PrivacyMaskText';
import { RingChartView } from '../components/RingChartView';
import { SealBadge } from '../components/SealBadge';
import { Contact } from '../model/Contact';
import { GiftRecord } from '../model/GiftRecord';
import { ContactDetailParams } from '../model/RouteParams';
import { CategoryStat, ContactRankItem, MonthlyStat, OverviewStats } from '../model/StatisticsModel';
import { APP_STORAGE_DATA_VERSION, APP_STORAGE_THEME_ID, AppStateService } from '../service/AppStateService';
import { AnalyticsEngine } from '../utils/AnalyticsEngine';
import { FormatUtil } from '../utils/FormatUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * Tab 3：统计分析看板（年度/月度收支趋势、事由圆环占比、亲友往来排行）
 */
@Component
export struct AnalyticsView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @Prop showTitleHeader: boolean = true;
  @Prop bottomSafePadding: number = 38;

  @State selectedYear: number = new Date().getFullYear(); // 0 = 全部年度
  @State trendYear: number = new Date().getFullYear();
  @State availableYears: number[] = [];
  @State breakdownMode: string = 'ALL'; // 'ALL' | 'RECEIVE' | 'GIVE'

  @State overview: OverviewStats = new OverviewStats();
  @State categoryStats: CategoryStat[] = [];
  @State categoryTotal: number = 0;
  @State monthlyStats: MonthlyStat[] = [];
  @State topContacts: ContactRankItem[] = [];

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

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  refreshData(): void {
    const service: AppStateService = AppStateService.getInstance();
    const records: GiftRecord[] = service.getRecords();
    const contacts: Contact[] = service.getContacts();
    const currentYear: number = new Date().getFullYear();

    this.availableYears = AnalyticsEngine.extractAvailableYears(records);
    if (this.selectedYear > 0 && !this.availableYears.includes(this.selectedYear)) {
      this.selectedYear = currentYear;
    }
    this.overview = AnalyticsEngine.computeOverview(records, this.selectedYear);
    const cats: CategoryStat[] = AnalyticsEngine.computeCategoryBreakdown(records, this.breakdownMode, this.selectedYear);
    this.categoryStats = cats;

    let sumCat: number = 0;
    for (let i: number = 0; i < cats.length; i++) {
      sumCat += cats[i].amount;
    }
    this.categoryTotal = Math.round(sumCat * 100) / 100;

    const targetTrendYear: number = this.selectedYear > 0 ? this.selectedYear : currentYear;
    this.trendYear = targetTrendYear;
    this.monthlyStats = AnalyticsEngine.computeMonthlyTrend(records, targetTrendYear);
    this.topContacts = AnalyticsEngine.computeTopContacts(contacts, records, this.selectedYear, 8);
  }

  private getBreakdownTitle(): string {
    if (this.breakdownMode === GiftDirection.RECEIVE) {
      return '收礼总额';
    }
    if (this.breakdownMode === GiftDirection.GIVE) {
      return '随礼总额';
    }
    return '往来总额';
  }

  private getRankBadgeColor(index: number): string {
    if (index === 0) {
      return this.palette().primary;
    }
    if (index === 1) {
      return ThemeColors.GOLD;
    }
    if (index === 2) {
      return ThemeColors.JADE;
    }
    return ThemeColors.INK_MUTED;
  }

  @Builder
  ModeButton(label: string, key: string) {
    Text(label)
      .fontSize(12)
      .fontWeight(this.breakdownMode === key ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.breakdownMode === key ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
      .backgroundColor(this.breakdownMode === key ? this.palette().primary : ThemeColors.PAPER_SURFACE)
      .padding({ left: 9, right: 9, top: 6, bottom: 6 })
      .borderRadius(12)
      .maxLines(1)
      .flexShrink(0)
      .stateStyles({
        normal: this.tapNormalStyle,
        pressed: this.tapPressedStyle
      })
      .onClick(() => {
        if (this.breakdownMode === key) {
          return;
        }
        this.breakdownMode = key;
        this.refreshData();
      })
  }

  build() {
    Column() {
      // 顶栏 + 年度切换
      Column({ space: 10 }) {
        if (this.showTitleHeader) {
          Row() {
            Column({ space: 2 }) {
              Text('人情统计看板')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
                .maxLines(1)
              Text('收支有度，心中有数')
                .fontSize(12)
                .fontColor(ThemeColors.INK_MUTED)
                .maxLines(1)
            }
            .alignItems(HorizontalAlign.Start)
            Blank()
          }
          .width('100%')
        }

        Scroll() {
          Row({ space: 8 }) {
            Text('全部年度')
              .fontSize(13)
              .fontWeight(this.selectedYear === 0 ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.selectedYear === 0 ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
              .backgroundColor(this.selectedYear === 0 ? this.palette().primary : ThemeColors.PAPER_CARD)
              .border({ width: 1, color: this.selectedYear === 0 ? this.palette().primary : ThemeColors.PAPER_BORDER })
              .padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .borderRadius(16)
              .stateStyles({
                normal: this.tapNormalStyle,
                pressed: this.tapPressedStyle
              })
              .onClick(() => {
                if (this.selectedYear === 0) {
                  return;
                }
                this.selectedYear = 0;
                this.refreshData();
              })

            ForEach(this.availableYears, (y: number) => {
              Text(`${y}年`)
                .fontSize(13)
                .fontWeight(this.selectedYear === y ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.selectedYear === y ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                .backgroundColor(this.selectedYear === y ? this.palette().primary : ThemeColors.PAPER_CARD)
                .border({ width: 1, color: this.selectedYear === y ? this.palette().primary : ThemeColors.PAPER_BORDER })
                .padding({ left: 14, right: 14, top: 6, bottom: 6 })
                .borderRadius(16)
                .stateStyles({
                  normal: this.tapNormalStyle,
                  pressed: this.tapPressedStyle
                })
                .onClick(() => {
                  if (this.selectedYear === y) {
                    return;
                  }
                  this.selectedYear = y;
                  this.refreshData();
                })
            }, (y: number): string => `ay_${y}_${this.themeId}_${this.selectedYear === y ? 1 : 0}`)
          }
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
      .padding({ left: 16, right: 16, top: this.showTitleHeader ? 14 : 10, bottom: 10 })

      Scroll() {
        Column({ space: 14 }) {
          // 三栏 KPI 汇总
          Row({ space: 8 }) {
            Column({ space: 6 }) {
              Text('收礼总计')
                .fontSize(12)
                .fontColor(ThemeColors.INK_MUTED)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              PrivacyMaskText({
                amount: this.overview.totalReceived,
                mode: 'plain',
                textFontSize: 16,
                minTextFontSize: 10,
                textColor: ThemeColors.VERMILION,
                textFontWeight: FontWeight.Bold
              })
              Text(`${this.overview.receiveCount} 笔入账`)
                .fontSize(11)
                .fontColor(ThemeColors.INK_SECONDARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .padding({ left: 9, right: 9, top: 11, bottom: 11 })
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .borderRadius(14)
            .alignItems(HorizontalAlign.Start)

            Column({ space: 6 }) {
              Text('随礼总计')
                .fontSize(12)
                .fontColor(ThemeColors.INK_MUTED)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              PrivacyMaskText({
                amount: this.overview.totalGiven,
                mode: 'plain',
                textFontSize: 16,
                minTextFontSize: 10,
                textColor: ThemeColors.JADE,
                textFontWeight: FontWeight.Bold
              })
              Text(`${this.overview.giveCount} 笔支出`)
                .fontSize(11)
                .fontColor(ThemeColors.INK_SECONDARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .padding({ left: 9, right: 9, top: 11, bottom: 11 })
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .borderRadius(14)
            .alignItems(HorizontalAlign.Start)

            Column({ space: 6 }) {
              Text('净结余')
                .fontSize(12)
                .fontColor(ThemeColors.INK_MUTED)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              PrivacyMaskText({
                amount: this.overview.netBalance,
                mode: 'net',
                textFontSize: 16,
                minTextFontSize: 10,
                textColor: this.overview.netBalance >= 0 ? ThemeColors.GOLD_DARK : ThemeColors.INK_PRIMARY,
                textFontWeight: FontWeight.Bold
              })
              Text(`待还 ${this.overview.pendingRepayCount} 笔`)
                .fontSize(11)
                .fontColor(ThemeColors.AMBER)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .padding({ left: 9, right: 9, top: 11, bottom: 11 })
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .borderRadius(14)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')

          // 事由分类占比卡片（原生 Canvas 圆环图）
          Column({ space: 14 }) {
            Row({ space: 6 }) {
              Row({ space: 6 }) {
                Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.VERMILION)
                Text('事由分类占比')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .flexShrink(1)
              }
              .layoutWeight(1)
              .alignItems(VerticalAlign.Center)

              Row({ space: 4 }) {
                this.ModeButton('全部', 'ALL')
                this.ModeButton('收礼', GiftDirection.RECEIVE)
                this.ModeButton('随礼', GiftDirection.GIVE)
              }
              .flexShrink(0)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.categoryStats.length === 0) {
              EmptyStateView({
                sealChar: '计',
                title: '该时段暂无统计数据',
                subtitle: '切换年度或添加人情记录后即可生成事由占比图表'
              })
            } else {
              Column({ space: 14 }) {
                RingChartView({
                  items: this.categoryStats,
                  centerTitle: this.getBreakdownTitle(),
                  centerTotal: this.categoryTotal
                })

                Column({ space: 10 }) {
                  ForEach(this.categoryStats, (cat: CategoryStat) => {
                    Column({ space: 5 }) {
                      Row({ space: 10 }) {
                        SealBadge({
                          sealText: cat.sealChar,
                          accentColor: cat.color,
                          badgeSize: 30,
                          filled: false
                        })

                        Text(cat.category)
                          .fontSize(14)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(ThemeColors.INK_PRIMARY)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .flexShrink(1)

                        Text(`${cat.count}笔`)
                          .fontSize(12)
                          .fontColor(ThemeColors.INK_MUTED)
                          .maxLines(1)

                        Blank()

                        Text(FormatUtil.formatPercent(cat.ratio))
                          .fontSize(12)
                          .fontColor(ThemeColors.INK_SECONDARY)
                          .margin({ right: 6 })
                          .maxLines(1)

                        PrivacyMaskText({
                          amount: cat.amount,
                          mode: 'plain',
                          textFontSize: 14,
                          minTextFontSize: 11,
                          textColor: ThemeColors.INK_PRIMARY,
                          textFontWeight: FontWeight.Bold
                        })
                      }
                      .width('100%')

                      // 比例条
                      Stack({ alignContent: Alignment.Start }) {
                        Row()
                          .width('100%')
                          .height(5)
                          .borderRadius(3)
                          .backgroundColor(ThemeColors.PAPER_SURFACE)
                        Row()
                          .width(`${Math.max(3, Math.round(cat.ratio * 100))}%`)
                          .height(5)
                          .borderRadius(3)
                          .backgroundColor(cat.color)
                      }
                      .width('100%')
                    }
                    .width('100%')
                  }, (cat: CategoryStat): string => `${cat.category}_${cat.count}_${cat.amount}_${Math.round(cat.ratio * 10000)}`)
                }
                .width('100%')
              }
              .width('100%')
              .alignItems(HorizontalAlign.Center)
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)

          // 月度收支柱状图卡片
          Column({ space: 10 }) {
            Row() {
              Row({ space: 6 }) {
                Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.JADE)
                Text(`${this.trendYear} 年月度收支趋势`)
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')

            BarTrendChart({
              months: this.monthlyStats
            })
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)

          // 亲友礼金往来排行 Top 8
          Column({ space: 12 }) {
            Row() {
              Row({ space: 6 }) {
                Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.GOLD)
                Text('亲友往来排行')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
              }
              Blank()
              Text('按双向往来总额')
                .fontSize(12)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')

            if (this.topContacts.length === 0) {
              Text('暂无排行数据')
                .fontSize(13)
                .fontColor(ThemeColors.INK_MUTED)
                .padding({ top: 12, bottom: 12 })
            } else {
              Column({ space: 10 }) {
                ForEach(this.topContacts, (rank: ContactRankItem, index: number) => {
                  Row({ space: 10 }) {
                    Text(`${index + 1}`)
                      .width(24)
                      .height(24)
                      .flexShrink(0)
                      .borderRadius(12)
                      .textAlign(TextAlign.Center)
                      .fontSize(12)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.WHITE)
                      .backgroundColor(this.getRankBadgeColor(index))

                    Column({ space: 2 }) {
                      Row({ space: 6 }) {
                        Text(rank.contactName)
                          .fontSize(15)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(ThemeColors.INK_PRIMARY)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .flexShrink(1)
                        Text(rank.relationGroup)
                          .fontSize(11)
                          .fontColor(ThemeColors.INK_SECONDARY)
                          .backgroundColor(ThemeColors.PAPER_SURFACE)
                          .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                          .borderRadius(6)
                          .maxLines(1)
                          .flexShrink(0)
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)
                      Text(`共 ${rank.recordCount} 笔往来`)
                        .fontSize(11)
                        .fontColor(ThemeColors.INK_MUTED)
                        .maxLines(1)
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    Column({ space: 2 }) {
                      PrivacyMaskText({
                        amount: rank.totalAmount,
                        mode: 'plain',
                        textFontSize: 15,
                        minTextFontSize: 11,
                        textColor: ThemeColors.INK_PRIMARY,
                        textFontWeight: FontWeight.Bold
                      })
                      PrivacyMaskText({
                        amount: rank.netBalance,
                        mode: 'net',
                        textFontSize: 11,
                        minTextFontSize: 10,
                        textColor: rank.netBalance >= 0 ? ThemeColors.VERMILION : ThemeColors.JADE,
                        textFontWeight: FontWeight.Normal
                      })
                    }
                    .constraintSize({ maxWidth: 108 })
                    .flexShrink(0)
                    .alignItems(HorizontalAlign.End)
                  }
                  .width('100%')
                  .padding({ top: 8, bottom: 8 })
                  .onClick(() => {
                    const params: ContactDetailParams = { contactId: rank.contactId };
                    UiHelper.pushUrl(this.getUIContext(), 'pages/ContactDetailPage', params);
                  })
                }, (rank: ContactRankItem, index: number): string => `${index}_${rank.contactId}_${rank.contactName}_${rank.relationGroup}_${rank.recordCount}_${rank.totalAmount}_${rank.netBalance}_${this.themeId}`)
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)
          .margin({ bottom: this.bottomSafePadding })
        }
        .width('100%')
        .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
        .padding({ left: 16, right: 16 })
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .edgeEffect(EdgeEffect.Spring)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeColors.PAPER_BG)
  }
}
