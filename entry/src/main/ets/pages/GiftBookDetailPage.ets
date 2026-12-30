import { common } from '@kit.AbilityKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { AppConstants, GiftDirection } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { EmptyStateView } from '../components/EmptyStateView';
import { GiftRecordRow } from '../components/GiftRecordRow';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { PrivacyMaskText } from '../components/PrivacyMaskText';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord, RecordFilter } from '../model/GiftRecord';
import { BatchImportParams, BookDetailParams, RecordEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_DATA_VERSION,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { BackupService } from '../service/BackupService';
import { PrivacyService } from '../service/PrivacyService';
import { AnalyticsEngine } from '../utils/AnalyticsEngine';
import { FormatUtil } from '../utils/FormatUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * 单个收礼礼簿详情页（礼簿横幅汇总、宾客搜索与排序、快捷/批量录礼、复制对账汇总、导出本簿 CSV、删除礼簿）
 */
@Entry
@Component
struct GiftBookDetailPage {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;

  @State bookId: string = '';
  @State book: GiftBook = new GiftBook();
  @State records: GiftRecord[] = [];
  @State totalRecordCount: number = 0;
  @State totalAmount: number = 0;
  @State maxAmount: number = 0;
  @State avgAmount: number = 0;
  @State searchKeyword: string = '';
  @State sortMode: string = 'date_desc'; // 'date_desc' | 'date_asc' | 'amount_desc' | 'amount_asc'
  private allBookRecordsCache: GiftRecord[] = [];
  @State filePickerBusy: boolean = false;
  private togglingIds: Set<string> = new Set<string>();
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
    const rawParams: Object | undefined | null = UiHelper.getParams(this.getUIContext());
    if (rawParams !== undefined && rawParams !== null) {
      const params: BookDetailParams = rawParams as BookDetailParams;
      this.bookId = params.bookId;
    }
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
      this.applyBookSearchFilter();
    }, MotionConstants.SEARCH_DEBOUNCE_MS);
  }

  onBackPress(): boolean {
    return this.isAppLocked;
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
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
    const sortAll: RecordFilter = new RecordFilter();
    sortAll.bookId = this.bookId;
    sortAll.sortMode = this.sortMode;
    this.allBookRecordsCache = AnalyticsEngine.filterRecords(this.allBookRecordsCache, sortAll);
    this.applyBookSearchFilter();
  }

  private getSortLabel(): string {
    if (this.sortMode === 'amount_desc') {
      return '金额高↓';
    }
    if (this.sortMode === 'amount_asc') {
      return '金额低↑';
    }
    if (this.sortMode === 'date_asc') {
      return '最早';
    }
    return '最新';
  }

  refreshData(): void {
    if (this.bookId.length === 0) {
      return;
    }
    const service: AppStateService = AppStateService.getInstance();
    const found: GiftBook | null = service.getBookById(this.bookId);
    if (found !== null) {
      this.book = found;
    }
    const allInBookFilter: RecordFilter = new RecordFilter();
    allInBookFilter.bookId = this.bookId;
    allInBookFilter.sortMode = this.sortMode;
    const allBookRecords: GiftRecord[] = AnalyticsEngine.filterRecords(service.getRecords(), allInBookFilter);
    this.allBookRecordsCache = allBookRecords;
    this.totalRecordCount = allBookRecords.length;
    let total: number = 0;
    let maxVal: number = 0;
    for (let i: number = 0; i < allBookRecords.length; i++) {
      total += allBookRecords[i].amount;
      if (allBookRecords[i].amount > maxVal) {
        maxVal = allBookRecords[i].amount;
      }
    }
    this.totalAmount = Math.round(total * 100) / 100;
    this.maxAmount = maxVal;
    this.avgAmount = allBookRecords.length > 0 ? Math.round((total / allBookRecords.length) * 100) / 100 : 0;
    this.applyBookSearchFilter();
  }

  private applyBookSearchFilter(): void {
    const sortFilter: RecordFilter = new RecordFilter();
    sortFilter.bookId = this.bookId;
    sortFilter.keyword = this.searchKeyword;
    sortFilter.sortMode = this.sortMode;
    this.records = AnalyticsEngine.filterRecords(this.allBookRecordsCache, sortFilter);
  }

  private addGuestRecord(): void {
    const params: RecordEditorParams = {
      presetDirection: GiftDirection.RECEIVE,
      presetBookId: this.book.id,
      presetCategory: this.book.category,
      presetEventDate: this.book.eventDate
    };
    UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
  }

  private openBatchImport(): void {
    if (this.book.id.length === 0 || this.deleting) {
      return;
    }
    const params: BatchImportParams = {
      presetDirection: GiftDirection.RECEIVE,
      presetBookId: this.book.id,
      presetCategory: this.book.category,
      presetEventDate: this.book.eventDate
    };
    UiHelper.pushUrl(this.getUIContext(), 'pages/BatchImportPage', params);
  }

  private copyBookSummary(): void {
    if (this.book.id.length === 0) {
      return;
    }
    const summaryText: string = FormatUtil.buildBookShareSummary(
      this.book.title,
      this.book.category,
      this.book.eventDate,
      this.book.lunarDate,
      this.allBookRecordsCache,
      this.amountMasked
    );
    try {
      const pasteData: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, summaryText);
      const sysPasteboard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      sysPasteboard.setData(pasteData).then(() => {
        UiHelper.showToast(
          this.getUIContext(),
          this.amountMasked ? '已复制脱敏礼簿汇总（未含真实金额）' : '已复制礼簿对账汇总到剪贴板'
        );
      }).catch((err: BusinessError) => {
        UiHelper.showToast(this.getUIContext(), `复制失败（${err.code}）`);
      });
    } catch (_e) {
      UiHelper.showToast(this.getUIContext(), '当前设备暂不支持写入剪贴板');
    }
  }

  private exportBookCsv(): void {
    if (this.filePickerBusy || this.deleting || this.book.id.length === 0) {
      return;
    }
    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    if (context === null) {
      UiHelper.showToast(this.getUIContext(), '无法获取应用上下文，请重试');
      return;
    }
    this.filePickerBusy = true;
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.exportCsvRecords(context, this.allBookRecordsCache, [this.book], this.book.title)
      .then((uri: string) => {
        this.filePickerBusy = false;
        AppStorage.setOrCreate('suppress_next_relock', false);
        if (uri.length > 0) {
          PrivacyService.getInstance().recordManualBackup('CSV').catch(() => {
            // 导出已成功，忽略时间记录刷盘异常
          });
          UiHelper.showToast(this.getUIContext(), `已导出「${this.book.title}」完整 CSV 礼单`);
        }
      })
      .catch((err: Error) => {
        this.filePickerBusy = false;
        AppStorage.setOrCreate('suppress_next_relock', false);
        UiHelper.showToast(this.getUIContext(), err.message);
      });
  }

  @State deleting: boolean = false;

  private confirmDeleteBook(): void {
    if (this.book.id.length === 0 || this.deleting || this.filePickerBusy) {
      return;
    }
    UiHelper.showConfirmDialog(
      this.getUIContext(),
      '删除礼簿',
      `确认删除「${this.book.title}」吗？簿内已登记的礼金记录不会被删除，将转为普通收礼记录保留。`,
      '删除礼簿',
      ThemeColors.VERMILION,
      () => {
        if (this.deleting) {
          return;
        }
        this.deleting = true;
        AppStateService.getInstance().deleteBook(this.book.id).then(() => {
          UiHelper.showToast(this.getUIContext(), '礼簿已删除');
          UiHelper.back(this.getUIContext());
        }).catch(() => {
          this.deleting = false;
          UiHelper.showToast(this.getUIContext(), '删除礼簿失败，请重试');
        });
      }
    );
  }

  build() {
    Stack() {
      Column() {
      // 顶栏
      Row() {
        Row() {
          Text('< 返回')
            .width(68)
            .height(44)
            .textAlign(TextAlign.Start)
            .fontSize(15)
            .minFontSize(11)
            .maxFontSize(15)
            .fontColor(ThemeColors.INK_SECONDARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .accessibilityText('返回')
            .onClick(() => {
              UiHelper.back(this.getUIContext());
            })

          Text('礼簿详情')
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontSize(17)
            .minFontSize(14)
            .maxFontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.INK_PRIMARY)

          Text(this.filePickerBusy ? '导出中' : '导出CSV')
            .width(72)
            .height(44)
            .textAlign(TextAlign.End)
            .fontSize(14)
            .minFontSize(11)
            .maxFontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette().primary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .enabled(!this.filePickerBusy && !this.deleting && this.book.id.length > 0)
            .opacity((this.filePickerBusy || this.deleting || this.book.id.length === 0) ? 0.5 : 1)
            .onClick(() => {
              this.exportBookCsv();
            })
        }
        .width('100%')
        .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
        .height('100%')
        .padding({ left: 16, right: 16 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height(52)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(ThemeColors.PAPER_CARD)
      .border({ width: { bottom: 1 }, color: ThemeColors.PAPER_BORDER })

      Scroll() {
        Column({ space: 14 }) {
          // 礼簿封面横幅
          Column({ space: 10 }) {
            Row() {
              Text(this.book.category)
                .fontSize(11)
                .fontColor(ThemeColors.WHITE)
                .backgroundColor(ThemeColors.WHITE_ALPHA_20)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(8)
                .maxLines(1)
              Blank()
              Text(this.deleting ? '删除中' : '删除礼簿')
                .height(32)
                .textAlign(TextAlign.Center)
                .fontSize(12)
                .fontColor(ThemeColors.WHITE_ALPHA_85)
                .backgroundColor('#26000000')
                .padding({ left: 10, right: 10 })
                .borderRadius(12)
                .maxLines(1)
                .enabled(!this.deleting && !this.filePickerBusy && this.book.id.length > 0)
                .opacity((this.deleting || this.filePickerBusy || this.book.id.length === 0) ? 0.55 : 1)
                .onClick(() => {
                  this.confirmDeleteBook();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text(this.book.title.length > 0 ? this.book.title : '收礼礼簿')
              .fontSize(21)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.WHITE)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Text(this.book.eventDate.length > 0
              ? `${this.book.eventDate} · 农历${this.book.lunarDate}${this.book.note.length > 0 ? ` · ${this.book.note}` : ''}`
              : (this.book.note.length > 0 ? this.book.note : '礼簿信息已更新或不存在'))
              .fontSize(12)
              .fontColor(ThemeColors.WHITE_ALPHA_85)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Column({ space: 2 }) {
              Text('礼簿累计收礼')
                .fontSize(12)
                .fontColor(ThemeColors.WHITE_ALPHA_85)
              PrivacyMaskText({
                amount: this.totalAmount,
                mode: 'plain',
                textFontSize: 28,
                minTextFontSize: 18,
                textColor: '#FCE9C2',
                textFontWeight: FontWeight.Bold
              })
              Text(this.amountMasked ? '金额已隐私脱敏' : FormatUtil.toChineseCapitalAmount(this.totalAmount))
                .fontSize(11)
                .fontColor(ThemeColors.WHITE_ALPHA_85)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .margin({ top: 4 })

            Row() {
              Column({ space: 2 }) {
                Text('宾客人次').fontSize(11).fontColor(ThemeColors.WHITE_ALPHA_85).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(`${this.totalRecordCount} 人`).fontSize(15).minFontSize(11).maxFontSize(15).fontWeight(FontWeight.Bold).fontColor(ThemeColors.WHITE).maxLines(1)
              }.layoutWeight(1).padding({ right: 6 }).alignItems(HorizontalAlign.Start)

              Column({ space: 2 }) {
                Text('最高单笔').fontSize(11).fontColor(ThemeColors.WHITE_ALPHA_85).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                PrivacyMaskText({
                  amount: this.maxAmount,
                  mode: 'plain',
                  textFontSize: 15,
                  minTextFontSize: 11,
                  textColor: ThemeColors.WHITE,
                  textFontWeight: FontWeight.Bold
                })
              }.layoutWeight(1).padding({ right: 6 }).alignItems(HorizontalAlign.Start)

              Column({ space: 2 }) {
                Text('人均礼金').fontSize(11).fontColor(ThemeColors.WHITE_ALPHA_85).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                PrivacyMaskText({
                  amount: this.avgAmount,
                  mode: 'plain',
                  textFontSize: 15,
                  minTextFontSize: 11,
                  textColor: ThemeColors.WHITE,
                  textFontWeight: FontWeight.Bold
                })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .padding({ top: 10 })
            .border({ width: { top: 1 }, color: ThemeColors.WHITE_ALPHA_20 })
          }
          .width('100%')
          .padding(18)
          .borderRadius(16)
          .linearGradient({
            angle: 135,
            colors: [
              [AppConstants.getCoverOption(this.book.coverColor).primaryColor, 0.0],
              [AppConstants.getCoverOption(this.book.coverColor).secondaryColor, 1.0]
            ]
          })
          .alignItems(HorizontalAlign.Start)

          // 搜索 + 快捷录礼
          Row({ space: 10 }) {
            Row({ space: 6 }) {
              TextInput({ placeholder: '按宾客姓名检索礼单...', text: this.searchKeyword })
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
                  .height(32)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .padding({ left: 8, right: 6 })
                  .onClick(() => {
                    this.clearSearchTimer();
                    this.searchKeyword = '';
                    this.applyBookSearchFilter();
                  })
              }
            }
            .layoutWeight(1)
            .padding({ left: 10, right: 10 })
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .borderRadius(12)
            .alignItems(VerticalAlign.Center)

            Button('+ 录礼金')
              .height(40)
              .constraintSize({ maxWidth: 112 })
              .padding({ left: 12, right: 12 })
              .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 11, maxFontSize: 14 })
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.WHITE)
              .backgroundColor(ThemeColors.VERMILION)
              .borderRadius(12)
              .onClick(() => {
                this.addGuestRecord();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          // 便捷工具行：批量录礼、复制汇总、排序切换（窄屏/大字号自动换行不溢出）
          Flex({
            direction: FlexDirection.Row,
            wrap: FlexWrap.Wrap,
            justifyContent: FlexAlign.SpaceBetween,
            alignItems: ItemAlign.Center
          }) {
            Row({ space: 8 }) {
              Text('批量录礼')
                .height(32)
                .textAlign(TextAlign.Center)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.JADE_DARK)
                .backgroundColor(ThemeColors.JADE_SOFT)
                .border({ width: 1, color: ThemeColors.JADE_BORDER })
                .padding({ left: 10, right: 10 })
                .borderRadius(12)
                .maxLines(1)
                .stateStyles({
                  normal: this.tapNormalStyle,
                  pressed: this.tapPressedStyle
                })
                .onClick(() => {
                  this.openBatchImport();
                })

              Text('复制汇总')
                .height(32)
                .textAlign(TextAlign.Center)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.GOLD_DARK)
                .backgroundColor(ThemeColors.GOLD_SOFT)
                .border({ width: 1, color: ThemeColors.GOLD })
                .padding({ left: 10, right: 10 })
                .borderRadius(12)
                .maxLines(1)
                .stateStyles({
                  normal: this.tapNormalStyle,
                  pressed: this.tapPressedStyle
                })
                .onClick(() => {
                  this.copyBookSummary();
                })
            }
            .margin({ right: 8, bottom: 4 })

            Text(`${this.getSortLabel()} ▾`)
              .height(32)
              .textAlign(TextAlign.Center)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.palette().primary)
              .backgroundColor(ThemeColors.PAPER_CARD)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .padding({ left: 10, right: 10 })
              .borderRadius(12)
              .maxLines(1)
              .margin({ bottom: 4 })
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

          // 宾客明细列表
          if (this.records.length === 0) {
            EmptyStateView({
              sealChar: '礼',
              title: '礼簿尚未登记宾客礼金',
              subtitle: '点击“+ 录礼金”，快速录入本场往来收到的每一份心意',
              actionLabel: '录入第一笔礼金',
              onAction: (): void => {
                this.addGuestRecord();
              }
            })
          } else {
            Column({ space: 10 }) {
              ForEach(this.records, (rec: GiftRecord) => {
                GiftRecordRow({
                  record: rec,
                  onRowClick: (item: GiftRecord): void => {
                    const params: RecordEditorParams = { recordId: item.id };
                    UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
                  },
                  onToggleRepay: (item: GiftRecord): void => {
                    if (this.togglingIds.has(item.id)) {
                      return;
                    }
                    this.togglingIds.add(item.id);
                    AppStateService.getInstance().toggleRepayStatus(item.id).then(() => {
                      this.togglingIds.delete(item.id);
                    }).catch(() => {
                      this.togglingIds.delete(item.id);
                      UiHelper.showToast(this.getUIContext(), '更新还礼状态失败，请重试');
                    });
                  }
                })
              }, (rec: GiftRecord): string => `${rec.id}_${rec.updatedAt}_${rec.repayStatus}`)
            }
            .width('100%')
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
        .padding({ left: 16, right: 16, top: 14, bottom: 28 })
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

      if (this.isAppLocked) {
        PrivacyLockOverlay({
          onUnlocked: (): void => {
            this.isAppLocked = false;
          }
        })
          .zIndex(100)
      }
    }
    .width('100%')
    .height('100%')
  }
}
