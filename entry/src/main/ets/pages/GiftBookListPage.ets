import { AppConstants, BookCoverOption } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { CategoryGridSelector } from '../components/CategoryGridSelector';
import { EmptyStateView } from '../components/EmptyStateView';
import { LunarDatePickerDialog } from '../components/LunarDatePickerDialog';
import { PrivacyMaskText } from '../components/PrivacyMaskText';
import { GiftBook, GiftBookSummary } from '../model/GiftBook';
import { BookDetailParams, GiftBookListParams } from '../model/RouteParams';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  AppStateService
} from '../service/AppStateService';
import { AnalyticsEngine } from '../utils/AnalyticsEngine';
import { DateUtil } from '../utils/DateUtil';
import { FormatUtil } from '../utils/FormatUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * 全部收礼礼簿管理页（支持新建/编辑礼簿、封面色系选择、农历日期换算）
 */
@Entry
@Component
struct GiftBookListPage {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;

  @State summaries: GiftBookSummary[] = [];
  @State showFormPanel: boolean = false;
  @State editingBookId: string = '';
  @State formTitle: string = '';
  @State formCategory: string = '婚礼';
  @State formDate: string = DateUtil.todayStr();
  @State formCoverColor: string = '#B82925';
  @State formNote: string = '';
  @State pickerSeedDate: string = DateUtil.todayStr();
  @State pickerOpenTick: number = 0;

  private editingCreatedAt: number = 0;
  private listScroller: Scroller = new Scroller();

  datePickerController: CustomDialogController | null = new CustomDialogController({
    builder: LunarDatePickerDialog({
      dialogTitle: '选择礼簿日期',
      minYear: 1980,
      maxYear: 2050,
      seedDate: this.pickerSeedDate,
      openTick: this.pickerOpenTick,
      onConfirm: (pickedDate: string): void => {
        this.formDate = pickedDate;
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: ThemeColors.DIALOG_MASK
  });

  private scrollToTop(): void {
    try {
      this.listScroller.scrollEdge(Edge.Top);
    } catch (_err) {
      // 首次渲染前尚未挂载 Scroller 时安全忽略
    }
  }

  aboutToAppear(): void {
    this.refreshData();
    const rawParams: Object | undefined | null = UiHelper.getParams(this.getUIContext());
    if (rawParams !== undefined && rawParams !== null) {
      const params: GiftBookListParams = rawParams as GiftBookListParams;
      if (params.autoCreate === true) {
        this.openCreateForm();
      }
    }
  }

  aboutToDisappear(): void {
    if (this.datePickerController !== null) {
      this.datePickerController.close();
      this.datePickerController = null;
    }
  }

  refreshData(): void {
    const service: AppStateService = AppStateService.getInstance();
    this.summaries = AnalyticsEngine.computeBookSummaries(service.getBooks(), service.getRecords());
  }

  private openCreateForm(): void {
    this.editingBookId = '';
    this.editingCreatedAt = 0;
    this.formTitle = '';
    this.formCategory = '婚礼';
    this.formDate = DateUtil.todayStr();
    this.formCoverColor = '#B82925';
    this.formNote = '';
    this.showFormPanel = true;
    this.scrollToTop();
  }

  private openEditForm(book: GiftBook): void {
    this.editingBookId = book.id;
    this.editingCreatedAt = book.createdAt;
    this.formTitle = book.title;
    this.formCategory = book.category;
    this.formDate = book.eventDate;
    this.formCoverColor = book.coverColor;
    this.formNote = book.note;
    this.showFormPanel = true;
    this.scrollToTop();
  }

  private pickDate(): void {
    this.pickerSeedDate = this.formDate;
    this.pickerOpenTick += 1;
    if (this.datePickerController !== null) {
      this.datePickerController.open();
    }
  }

  private handleSaveBook(): void {
    const cleanTitle: string = this.formTitle.trim();
    if (cleanTitle.length === 0) {
      UiHelper.showToast(this.getUIContext(), '请输入礼簿名称，如“宝宝满月酒礼簿”');
      return;
    }
    const book: GiftBook = new GiftBook();
    book.id = this.editingBookId;
    book.title = cleanTitle;
    book.category = this.formCategory;
    book.eventDate = this.formDate;
    book.coverColor = this.formCoverColor;
    book.note = this.formNote.trim();
    book.createdAt = this.editingCreatedAt;

    AppStateService.getInstance().saveBook(book).then(() => {
      this.showFormPanel = false;
      UiHelper.showToast(this.getUIContext(), this.editingBookId.length > 0 ? '礼簿已更新' : '新礼簿创建成功');
    });
  }

  private getCoverPrimary(color: string): string {
    return AppConstants.getCoverOption(color).primaryColor;
  }

  private getCoverSecondary(color: string): string {
    return AppConstants.getCoverOption(color).secondaryColor;
  }

  private openBookDetail(bookId: string): void {
    const params: BookDetailParams = { bookId: bookId };
    UiHelper.pushUrl(this.getUIContext(), 'pages/GiftBookDetailPage', params);
  }

  build() {
    Column() {
      // 顶栏
      Row() {
        Text('< 返回')
          .width(72)
          .height(44)
          .textAlign(TextAlign.Start)
          .fontSize(15)
          .fontColor(ThemeColors.INK_SECONDARY)
          .onClick(() => {
            UiHelper.back(this.getUIContext());
          })

        Text('我的收礼礼簿')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.INK_PRIMARY)

        Text(this.showFormPanel ? '收起' : '+ 新建')
          .width(72)
          .height(44)
          .textAlign(TextAlign.End)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.VERMILION)
          .onClick(() => {
            if (this.showFormPanel) {
              this.showFormPanel = false;
            } else {
              this.openCreateForm();
            }
          })
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(ThemeColors.PAPER_CARD)
      .border({ width: { bottom: 1 }, color: ThemeColors.PAPER_BORDER })

      Scroll(this.listScroller) {
        Column({ space: 14 }) {
          if (this.showFormPanel) {
            Column({ space: 12 }) {
              Row({ space: 8 }) {
                Text(this.editingBookId.length > 0 ? '编辑礼簿信息' : '新建专题收礼礼簿')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(this.editingBookId.length > 0 ? '编辑中' : '新建模式')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.GOLD_DARK)
                  .backgroundColor(ThemeColors.GOLD_SOFT)
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(8)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              TextInput({ placeholder: '礼簿标题，如：结婚喜宴礼簿、乔迁宴或奠仪簿', text: this.formTitle })
                .height(42)
                .fontSize(14)
                .backgroundColor(ThemeColors.PAPER_CARD)
                .borderRadius(10)
                .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                .padding({ left: 12, right: 12 })
                .onChange((v: string) => {
                  this.formTitle = v;
                })

              // 事由选择（4 列自适应印章网格）
              CategoryGridSelector({
                selectedCategory: this.formCategory,
                onSelect: (categoryLabel: string): void => {
                  this.formCategory = categoryLabel;
                }
              })

              // 礼簿封面配色
              Row({ space: 10 }) {
                Text('封面色')
                  .fontSize(13)
                  .fontColor(ThemeColors.INK_SECONDARY)

                ForEach(AppConstants.BOOK_COVERS, (cov: BookCoverOption) => {
                  Stack({ alignContent: Alignment.Center }) {
                    Column()
                      .width(30)
                      .height(30)
                      .borderRadius(15)
                      .backgroundColor(cov.primaryColor)
                      .border({
                        width: this.formCoverColor === cov.primaryColor ? 2.5 : 1,
                        color: this.formCoverColor === cov.primaryColor ? ThemeColors.GOLD : ThemeColors.PAPER_BORDER
                      })
                    if (this.formCoverColor === cov.primaryColor) {
                      Text('✓')
                        .fontSize(12)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(ThemeColors.WHITE)
                    }
                  }
                  .width(32)
                  .height(32)
                  .onClick(() => {
                    this.formCoverColor = cov.primaryColor;
                  })
                }, (cov: BookCoverOption): string => `cov_${cov.id}`)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Row() {
                Text(`日期：${this.formDate}（农历${DateUtil.toLunarText(this.formDate)}）`)
                  .layoutWeight(1)
                  .padding({ right: 8 })
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .fontSize(13)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text('更改日期 >')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.JADE)
                  .backgroundColor(ThemeColors.JADE_SOFT)
                  .border({ width: 1, color: ThemeColors.JADE_BORDER })
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .borderRadius(10)
                  .onClick(() => {
                    this.pickDate();
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .padding({ top: 4, bottom: 4 })

              TextInput({ placeholder: '地点或备注（选填）', text: this.formNote })
                .height(40)
                .fontSize(13)
                .backgroundColor(ThemeColors.PAPER_CARD)
                .borderRadius(10)
                .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                .padding({ left: 12, right: 12 })
                .onChange((v: string) => {
                  this.formNote = v;
                })

              Row({ space: 10 }) {
                Button('取消')
                  .layoutWeight(1)
                  .height(40)
                  .fontColor(ThemeColors.INK_SECONDARY)
                  .backgroundColor(ThemeColors.PAPER_SURFACE)
                  .borderRadius(10)
                  .onClick(() => {
                    this.showFormPanel = false;
                  })

                Button(this.editingBookId.length > 0 ? '保存修改' : '创建礼簿')
                  .layoutWeight(2)
                  .height(40)
                  .fontColor(ThemeColors.WHITE)
                  .backgroundColor(ThemeColors.VERMILION)
                  .borderRadius(10)
                  .onClick(() => {
                    this.handleSaveBook();
                  })
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .backgroundColor(ThemeColors.EDITOR_PANEL_BG)
            .borderRadius(16)
            .border({ width: 1.5, color: ThemeColors.GOLD })
            .alignItems(HorizontalAlign.Start)
          }

          if (this.summaries.length === 0) {
            EmptyStateView({
              sealChar: '簿',
              title: '尚未创建收礼礼簿',
              subtitle: '办婚礼、满月、乔迁、寿宴或白事等往来时，创建一个专题礼簿可统一汇总所有宾客礼金',
              actionLabel: '新建第一个礼簿',
              onAction: (): void => {
                this.openCreateForm();
              }
            })
          } else {
            ForEach(this.summaries, (item: GiftBookSummary) => {
              Row() {
                Column({ space: 12 }) {
                  Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
                  Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
                  Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
                  Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
                }
                .width(22)
                .height('100%')
                .justifyContent(FlexAlign.Center)
                .backgroundColor('#26000000')
                .onClick(() => {
                  this.openBookDetail(item.book.id);
                })

                Column({ space: 4 }) {
                  Row({ space: 8 }) {
                    Text(item.book.title)
                      .fontSize(17)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.WHITE)
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .padding({ top: 3, bottom: 3 })
                      .onClick(() => {
                        this.openBookDetail(item.book.id);
                      })

                    Text('编辑')
                      .fontSize(12)
                      .fontColor('#FCE9C2')
                      .backgroundColor(ThemeColors.WHITE_ALPHA_20)
                      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
                      .borderRadius(10)
                      .onClick(() => {
                        this.openEditForm(item.book);
                      })
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  Column({ space: 4 }) {
                    Text(`${item.book.category} · ${item.book.eventDate} · 农历${item.book.lunarDate}`)
                      .fontSize(12)
                      .fontColor(ThemeColors.WHITE_ALPHA_85)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })

                    if (item.book.note.length > 0) {
                      Text(item.book.note)
                        .fontSize(12)
                        .fontColor(ThemeColors.WHITE_ALPHA_65)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }

                    Blank()

                    Row() {
                      Text(`共 ${item.recordCount} 位宾客 · 均额 ${FormatUtil.formatAmount(Math.round(item.avgAmount), this.amountMasked)}`)
                        .layoutWeight(1)
                        .padding({ right: 8 })
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .fontSize(12)
                        .fontColor(ThemeColors.WHITE_ALPHA_85)

                      PrivacyMaskText({
                        amount: item.totalAmount,
                        mode: 'plain',
                        textFontSize: 20,
                        textColor: '#FCE9C2',
                        textFontWeight: FontWeight.Bold
                      })
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Bottom)
                  }
                  .width('100%')
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  .onClick(() => {
                    this.openBookDetail(item.book.id);
                  })
                }
                .layoutWeight(1)
                .height('100%')
                .padding(14)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')
              .height(144)
              .borderRadius(16)
              .clip(true)
              .linearGradient({
                angle: 135,
                colors: [
                  [this.getCoverPrimary(item.book.coverColor), 0.0],
                  [this.getCoverSecondary(item.book.coverColor), 1.0]
                ]
              })
            }, (item: GiftBookSummary): string => `${item.book.id}_${item.totalAmount}_${item.recordCount}`)
          }
        }
        .width('100%')
        .padding(16)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColors.PAPER_BG)
  }
}
