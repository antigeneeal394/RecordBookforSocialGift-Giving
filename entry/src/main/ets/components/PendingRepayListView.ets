import { AppConstants, CategoryOption, GiftDirection, RepayStatus } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors } from '../constants/ThemeConstants';
import { EmptyStateView } from './EmptyStateView';
import { PrivacyMaskText } from './PrivacyMaskText';
import { SealBadge } from './SealBadge';
import { GiftRecord } from '../model/GiftRecord';
import { RecordEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  AppStateService
} from '../service/AppStateService';
import {
  AnalyticsEngine,
  PendingCategoryChip,
  PendingRepaySummary
} from '../utils/AnalyticsEngine';
import { UiHelper } from '../utils/UiHelper';

class SortOptionItem {
  key: string = 'date_desc';
  label: string = '最新优先';

  constructor(key: string, label: string) {
    this.key = key;
    this.label = label;
  }
}

/**
 * 可复用的高容量待还人情清单视图（基于虚拟化 List）
 * 支持实时搜索、动态事由分组筛选、三态排序、总额汇总与一键已还/去回礼；
 * 同时承载于「日程 → 待还备忘」分段与独立专页 PendingRepayPage。
 */
@Component
export struct PendingRepayListView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @Prop showEmptyBackAction: boolean = false;
  @Prop bottomSafePadding: number = 24;

  @State allPendingCount: number = 0;
  @State filteredRecords: GiftRecord[] = [];
  @State filteredSummary: PendingRepaySummary = new PendingRepaySummary();
  @State categoryChips: PendingCategoryChip[] = [];
  @State searchKeyword: string = '';
  @State selectedCategory: string = 'ALL';
  @State sortMode: string = 'date_desc';

  private allPendingCache: GiftRecord[] = [];
  private togglingIds: Set<string> = new Set<string>();
  private searchTimer: number = -1;

  private readonly sortOptions: SortOptionItem[] = [
    new SortOptionItem('date_desc', '最新优先'),
    new SortOptionItem('date_asc', '最早优先'),
    new SortOptionItem('amount_desc', '金额高到低')
  ];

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
      this.applyFiltersAndSort();
    }, MotionConstants.SEARCH_DEBOUNCE_MS);
  }

  refreshData(): void {
    const allRecords: GiftRecord[] = AppStateService.getInstance().getRecords();
    const allPending: GiftRecord[] = [];
    for (let i: number = 0; i < allRecords.length; i++) {
      if (allRecords[i].repayStatus === RepayStatus.PENDING) {
        allPending.push(allRecords[i]);
      }
    }
    this.allPendingCache = allPending;
    this.allPendingCount = allPending.length;
    const chips: PendingCategoryChip[] = AnalyticsEngine.buildPendingCategoryChips(allPending);
    this.categoryChips = chips;

    // 若当前选中的事由已全部还清，自动切回“全部”
    const curCat: string = this.selectedCategory;
    if (curCat !== 'ALL') {
      let exists: boolean = false;
      for (let i: number = 0; i < chips.length; i++) {
        if (chips[i].key === curCat) {
          exists = true;
          break;
        }
      }
      if (!exists) {
        this.selectedCategory = 'ALL';
      }
    }

    this.applyFiltersAndSort();
  }

  private applyFiltersAndSort(): void {
    const filtered: GiftRecord[] = AnalyticsEngine.filterAndSortPendingRepay(
      this.allPendingCache,
      this.searchKeyword,
      this.selectedCategory,
      this.sortMode
    );
    this.filteredRecords = filtered;
    this.filteredSummary = AnalyticsEngine.computePendingRepaySummary(filtered);
  }

  private getCategoryOpt(cat: string): CategoryOption {
    return AppConstants.getCategoryOption(cat);
  }

  private handleMarkRepaid(rec: GiftRecord): void {
    if (this.togglingIds.has(rec.id)) {
      return;
    }
    this.togglingIds.add(rec.id);
    AppStateService.getInstance().toggleRepayStatus(rec.id).then(() => {
      this.togglingIds.delete(rec.id);
      UiHelper.showToast(this.getUIContext(), `已将「${rec.contactName}」标记为已还礼`);
    }).catch(() => {
      this.togglingIds.delete(rec.id);
      UiHelper.showToast(this.getUIContext(), '更新还礼状态失败，请重试');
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

  private openRecordDetail(recordId: string): void {
    const params: RecordEditorParams = { recordId: recordId };
    UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
  }

  private openQuickReceive(): void {
    const params: RecordEditorParams = { presetDirection: GiftDirection.RECEIVE };
    UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
  }

  build() {
    Column() {
      // 顶部固定筛选工具区（汇总横幅 + 搜索 + 动态事由标签 + 排序）
      Column({ space: 10 }) {
        // 待还汇总横幅
        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text(this.selectedCategory === 'ALL' && this.searchKeyword.trim().length === 0
              ? '当前待还人情总计'
              : '当前筛选结果小计')
              .fontSize(12)
              .fontColor(ThemeColors.INK_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`共 ${this.filteredSummary.count} 笔待回礼`)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Column({ space: 2 }) {
            Text('待还参考总额')
              .fontSize(11)
              .fontColor(ThemeColors.INK_MUTED)
              .maxLines(1)
            PrivacyMaskText({
              amount: this.filteredSummary.totalAmount,
              mode: 'plain',
              textFontSize: 18,
              minTextFontSize: 12,
              textColor: ThemeColors.AMBER,
              textFontWeight: FontWeight.Bold
            })
          }
          .constraintSize({ maxWidth: 140 })
          .flexShrink(0)
          .alignItems(HorizontalAlign.End)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .backgroundColor(ThemeColors.AMBER_SOFT)
        .border({ width: 1, color: '#EEDAB5' })
        .borderRadius(14)
        .alignItems(VerticalAlign.Center)

        // 搜索框
        Row({ space: 8 }) {
          TextInput({ placeholder: '搜索亲友姓名、事由、关系或备注', text: this.searchKeyword })
            .layoutWeight(1)
            .height(38)
            .maxLength(60)
            .fontSize(13)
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
              .padding({ left: 10, right: 8 })
              .onClick(() => {
                this.clearSearchTimer();
                this.searchKeyword = '';
                this.applyFiltersAndSort();
              })
          }
        }
        .width('100%')
        .padding({ left: 10, right: 10 })
        .backgroundColor(ThemeColors.PAPER_CARD)
        .border({ width: 1, color: ThemeColors.PAPER_BORDER })
        .borderRadius(12)
        .alignItems(VerticalAlign.Center)

        // 按事由动态筛选（仅显示存在待还记录的事由与笔数）
        if (this.categoryChips.length > 1) {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.categoryChips, (chip: PendingCategoryChip) => {
                Text(`${chip.label}(${chip.count})`)
                  .height(34)
                  .padding({ left: 12, right: 12 })
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontWeight(this.selectedCategory === chip.key ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(this.selectedCategory === chip.key ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                  .backgroundColor(this.selectedCategory === chip.key ? ThemeColors.AMBER : ThemeColors.PAPER_CARD)
                  .border({
                    width: this.selectedCategory === chip.key ? 0 : 1,
                    color: ThemeColors.PAPER_BORDER
                  })
                  .borderRadius(17)
                  .stateStyles({
                    normal: this.tapNormalStyle,
                    pressed: this.tapPressedStyle
                  })
                  .onClick(() => {
                    if (this.selectedCategory === chip.key) {
                      return;
                    }
                    this.selectedCategory = chip.key;
                    this.applyFiltersAndSort();
                  })
              }, (chip: PendingCategoryChip): string => `cat_${chip.key}_${chip.count}_${this.selectedCategory === chip.key ? 1 : 0}`)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
        }

        // 排序切换栏（横向滚动兜底，防止大字号下右侧裁切）
        Row({ space: 6 }) {
          Text('排序')
            .fontSize(12)
            .fontColor(ThemeColors.INK_MUTED)

          Scroll() {
            Row({ space: 6 }) {
              ForEach(this.sortOptions, (opt: SortOptionItem) => {
                Text(opt.label)
                  .height(32)
                  .padding({ left: 10, right: 10 })
                  .textAlign(TextAlign.Center)
                  .fontSize(11)
                  .fontWeight(this.sortMode === opt.key ? FontWeight.Medium : FontWeight.Regular)
                  .fontColor(this.sortMode === opt.key ? ThemeColors.AMBER : ThemeColors.INK_SECONDARY)
                  .backgroundColor(this.sortMode === opt.key ? ThemeColors.AMBER_SOFT : ThemeColors.PAPER_SURFACE)
                  .borderRadius(16)
                  .stateStyles({
                    normal: this.tapNormalStyle,
                    pressed: this.tapPressedStyle
                  })
                  .onClick(() => {
                    if (this.sortMode === opt.key) {
                      return;
                    }
                    this.sortMode = opt.key;
                    this.applyFiltersAndSort();
                  })
              }, (opt: SortOptionItem): string => `sort_${opt.key}_${this.sortMode === opt.key ? 1 : 0}`)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
      .padding({ left: 16, right: 16, top: 4, bottom: 10 })

      // 虚拟化滚动列表（支持上百条待还人情流畅滚动）
      if (this.filteredRecords.length === 0) {
        Scroll() {
          Column() {
            EmptyStateView({
              sealChar: '清',
              title: this.allPendingCount === 0 ? '暂无待还人情' : '未找到匹配的待还记录',
              subtitle: this.allPendingCount === 0
                ? '所有人情往来均已妥帖回礼，记收礼时可勾选「待还礼」自动纳入此清单'
                : '请尝试更换搜索关键词或切换事由筛选',
              actionLabel: this.allPendingCount === 0
                ? (this.showEmptyBackAction ? '返回上一页' : '记一笔收礼')
                : '重置筛选条件',
              onAction: (): void => {
                if (this.allPendingCount === 0) {
                  if (this.showEmptyBackAction) {
                    UiHelper.back(this.getUIContext());
                  } else {
                    this.openQuickReceive();
                  }
                } else {
                  this.searchKeyword = '';
                  this.selectedCategory = 'ALL';
                  this.refreshData();
                }
              }
            })
          }
          .width('100%')
          .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
          .padding({ left: 16, right: 16, top: 12, bottom: this.bottomSafePadding })
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring)
        .scrollBar(BarState.Off)
      } else {
        List({ space: 8 }) {
          ForEach(this.filteredRecords, (rec: GiftRecord) => {
            ListItem() {
              Column({ space: 8 }) {
                // 上层信息区（独立跳转记录编辑，与下方按钮栏零嵌套点击冲突，320vp 窄屏姓名与金额不挤压）
                Row({ space: 10 }) {
                  SealBadge({
                    sealText: this.getCategoryOpt(rec.category).sealChar,
                    accentColor: this.getCategoryOpt(rec.category).color,
                    badgeSize: 36,
                    filled: false
                  })

                  Column({ space: 3 }) {
                    Row({ space: 6 }) {
                      Text(rec.contactName)
                        .fontSize(15)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(ThemeColors.INK_PRIMARY)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)

                      PrivacyMaskText({
                        amount: rec.amount,
                        mode: 'plain',
                        textFontSize: 15,
                        minTextFontSize: 11,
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
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  this.openRecordDetail(rec.id);
                })

                // 下层独立备注与操作栏（兄弟节点，互不误触）
                Row({ space: 8 }) {
                  Text(rec.note.length > 0 ? rec.note : '待安排回礼')
                    .layoutWeight(1)
                    .fontSize(11)
                    .fontColor(rec.note.length > 0 ? ThemeColors.INK_SECONDARY : ThemeColors.INK_MUTED)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .onClick(() => {
                      this.openRecordDetail(rec.id);
                    })

                  Button('已还')
                    .height(34)
                    .padding({ left: 12, right: 12 })
                    .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 12 })
                    .fontSize(12)
                    .fontColor(ThemeColors.JADE)
                    .backgroundColor(ThemeColors.JADE_SOFT)
                    .borderRadius(17)
                    .enabled(!this.togglingIds.has(rec.id))
                    .opacity(this.togglingIds.has(rec.id) ? 0.55 : 1)
                    .onClick(() => {
                      this.handleMarkRepaid(rec);
                    })

                  Button('去回礼')
                    .height(34)
                    .padding({ left: 12, right: 12 })
                    .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 12 })
                    .fontSize(12)
                    .fontColor(ThemeColors.WHITE)
                    .backgroundColor(ThemeColors.AMBER)
                    .borderRadius(17)
                    .onClick(() => {
                      this.handleQuickRepay(rec);
                    })
                }
                .width('100%')
                .padding({ top: 7 })
                .border({ width: { top: 1 }, color: ThemeColors.DIVIDER })
                .alignItems(VerticalAlign.Center)
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 11, bottom: 10 })
              .backgroundColor(ThemeColors.PAPER_CARD)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .borderRadius(12)
            }
          }, (rec: GiftRecord): string => `pend_list_${rec.id}_${rec.updatedAt}_${this.amountMasked ? 1 : 0}`)
        }
        .width('100%')
        .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
        .layoutWeight(1)
        .padding({ left: 16, right: 16, bottom: this.bottomSafePadding })
        .edgeEffect(EdgeEffect.Spring)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
  }
}
