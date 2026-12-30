import { AppConstants, BookCoverOption } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { CategoryGridSelector } from './CategoryGridSelector';
import { EmptyStateView } from './EmptyStateView';
import { LunarDatePickerDialog } from './LunarDatePickerDialog';
import { PrivacyMaskText } from './PrivacyMaskText';
import { GiftBook, GiftBookSummary } from '../model/GiftBook';
import { BookDetailParams } from '../model/RouteParams';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { AnalyticsEngine } from '../utils/AnalyticsEngine';
import { DateUtil } from '../utils/DateUtil';
import { FormatUtil } from '../utils/FormatUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * 可复用收礼礼簿管理视图（支持新建/编辑专场礼簿、卡片式农历选期、封面配色与直达礼簿明细）
 */
@Component
export struct GiftBookManagerView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @Prop @Watch('onToggleFormTrigger') toggleFormTick: number = 0;
  @Prop autoCreateOnAppear: boolean = false;
  @Prop bottomSafePadding: number = 44;

  onFormVisibleChange: (visible: boolean) => void = (_visible: boolean): void => {};

  @State summaries: GiftBookSummary[] = [];
  @State showFormPanel: boolean = false;
  @State editingBookId: string = '';
  @State formTitle: string = '';
  @State formCategory: string = '婚礼';
  @State formDate: string = DateUtil.todayStr();
  @State formLunarText: string = DateUtil.toLunarText(DateUtil.todayStr());
  @State formCoverColor: string = '#B82925';
  @State formNote: string = '';
  @State pickerSeedDate: string = DateUtil.todayStr();
  @State pickerOpenTick: number = 0;
  @State saving: boolean = false;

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
        this.formLunarText = DateUtil.toLunarText(pickedDate);
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: ThemeColors.DIALOG_MASK
  });

  private scrollToTop(): void {
    MotionConstants.scrollToTopSmooth(this.listScroller);
  }

  private setFormVisible(visible: boolean): void {
    this.showFormPanel = visible;
    this.onFormVisibleChange(visible);
  }

  aboutToAppear(): void {
    this.refreshData();
    if (this.autoCreateOnAppear) {
      this.openCreateForm();
    }
  }

  aboutToDisappear(): void {
    if (this.datePickerController !== null) {
      this.datePickerController.close();
      this.datePickerController = null;
    }
  }

  onToggleFormTrigger(): void {
    if (this.toggleFormTick <= 0) {
      return;
    }
    if (this.showFormPanel) {
      this.setFormVisible(false);
    } else {
      this.openCreateForm();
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
    this.formLunarText = DateUtil.toLunarText(this.formDate);
    this.formCoverColor = '#B82925';
    this.formNote = '';
    this.setFormVisible(true);
    this.scrollToTop();
  }

  private openEditForm(book: GiftBook): void {
    this.editingBookId = book.id;
    this.editingCreatedAt = book.createdAt;
    this.formTitle = book.title;
    this.formCategory = book.category;
    this.formDate = book.eventDate;
    this.formLunarText = DateUtil.toLunarText(book.eventDate);
    this.formCoverColor = book.coverColor;
    this.formNote = book.note;
    this.setFormVisible(true);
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
    if (this.saving) {
      return;
    }
    const cleanTitle: string = this.formTitle.trim();
    if (cleanTitle.length === 0) {
      UiHelper.showToast(this.getUIContext(), '请输入礼簿名称，如“宝宝满月酒礼簿”');
      return;
    }
    const isEditing: boolean = this.editingBookId.length > 0;
    this.saving = true;
    const book: GiftBook = new GiftBook();
    book.id = this.editingBookId;
    book.title = cleanTitle;
    book.category = this.formCategory;
    book.eventDate = this.formDate;
    book.coverColor = this.formCoverColor;
    book.note = this.formNote.trim();
    book.createdAt = this.editingCreatedAt;

    AppStateService.getInstance().saveBook(book).then(() => {
      this.saving = false;
      this.setFormVisible(false);
      UiHelper.showToast(this.getUIContext(), isEditing ? '礼簿已更新' : '新礼簿创建成功');
    }).catch(() => {
      this.saving = false;
      UiHelper.showToast(this.getUIContext(), '保存礼簿失败，请重试');
    });
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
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

  private computeTotalBooksAmount(): number {
    const list: GiftBookSummary[] = this.summaries;
    let sum: number = 0;
    for (let i: number = 0; i < list.length; i++) {
      sum += list[i].totalAmount;
    }
    return Math.round(sum * 100) / 100;
  }

  build() {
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
              .maxLength(50)
              .fontSize(14)
              .backgroundColor(ThemeColors.PAPER_CARD)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .borderRadius(10)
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

            // 礼簿封面配色（支持窄屏与大字号自动换行，不裁切色块）
            Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
              Text('封面色')
                .fontSize(13)
                .fontColor(ThemeColors.INK_SECONDARY)
                .margin({ right: 8, bottom: 4 })

              ForEach(AppConstants.BOOK_COVERS, (cov: BookCoverOption) => {
                Stack({ alignContent: Alignment.Center }) {
                  Column()
                    .width(28)
                    .height(28)
                    .backgroundColor(cov.primaryColor)
                    .border({
                      width: this.formCoverColor === cov.primaryColor ? 2.5 : 1,
                      color: this.formCoverColor === cov.primaryColor ? ThemeColors.GOLD : ThemeColors.PAPER_BORDER
                    })
                    .borderRadius(14)
                  if (this.formCoverColor === cov.primaryColor) {
                    Text('✓')
                      .fontSize(12)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.WHITE)
                  }
                }
                .width(36)
                .height(36)
                .margin({ right: 6, bottom: 4 })
                .accessibilityText(`封面色 ${cov.label}${this.formCoverColor === cov.primaryColor ? '，已选中' : ''}`)
                .onClick(() => {
                  this.formCoverColor = cov.primaryColor;
                })
              }, (cov: BookCoverOption): string => `cov_${cov.id}_${this.formCoverColor === cov.primaryColor ? 1 : 0}`)
            }
            .width('100%')

            Row() {
              Text(`日期：${this.formDate}（农历${this.formLunarText}）`)
                .layoutWeight(1)
                .padding({ right: 8 })
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .fontSize(13)
                .fontColor(ThemeColors.INK_PRIMARY)
              Text('更改日期 >')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.JADE)
                .backgroundColor(ThemeColors.JADE_SOFT)
                .border({ width: 1, color: ThemeColors.JADE_BORDER })
                .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                .borderRadius(10)
                .maxLines(1)
                .flexShrink(0)
                .onClick(() => {
                  this.pickDate();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 4, bottom: 4 })

            TextInput({ placeholder: '地点或备注（选填）', text: this.formNote })
              .height(40)
              .maxLength(300)
              .fontSize(13)
              .backgroundColor(ThemeColors.PAPER_CARD)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .borderRadius(10)
              .padding({ left: 12, right: 12 })
              .onChange((v: string) => {
                this.formNote = v;
              })

            Row({ space: 10 }) {
              Button('取消')
                .layoutWeight(1)
                .height(40)
                .padding({ left: 8, right: 8 })
                .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
                .fontSize(14)
                .fontColor(ThemeColors.INK_SECONDARY)
                .backgroundColor(ThemeColors.PAPER_SURFACE)
                .borderRadius(10)
                .onClick(() => {
                  this.setFormVisible(false);
                })

              Button(this.saving ? '正在保存...' : (this.editingBookId.length > 0 ? '保存修改' : '创建礼簿'))
                .layoutWeight(2)
                .height(40)
                .padding({ left: 8, right: 8 })
                .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.WHITE)
                .backgroundColor(this.palette().primary)
                .enabled(!this.saving)
                .opacity(this.saving ? 0.65 : 1)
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
          .border({ width: 1.5, color: ThemeColors.GOLD })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)
          .transition(TransitionEffect.OPACITY.animation({ duration: MotionConstants.PANEL_MS, curve: Curve.FastOutSlowIn }))
        }

        if (this.summaries.length > 0) {
          Row({ space: 8 }) {
            Text(`共 ${this.summaries.length} 本专场收礼礼簿`)
              .fontSize(12)
              .fontColor(ThemeColors.INK_MUTED)
              .layoutWeight(1)
              .maxLines(1)
            Text('礼簿合计')
              .fontSize(12)
              .fontColor(ThemeColors.INK_MUTED)
              .maxLines(1)
              .flexShrink(0)
            PrivacyMaskText({
              amount: this.computeTotalBooksAmount(),
              mode: 'plain',
              textFontSize: 13,
              minTextFontSize: 10,
              textColor: this.palette().primary,
              textFontWeight: FontWeight.Bold
            })
          }
          .width('100%')
          .padding({ left: 2, right: 2 })
          .alignItems(VerticalAlign.Center)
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
            Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Stretch }) {
              Column({ space: 12 }) {
                Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
                Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
                Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
                Column().width(10).height(2).backgroundColor(ThemeColors.GOLD)
              }
              .width(22)
              .flexShrink(0)
              .justifyContent(FlexAlign.Center)
              .backgroundColor('#26000000')
              .accessibilityText(`打开礼簿：${item.book.title}`)
              .onClick(() => {
                this.openBookDetail(item.book.id);
              })

              Column() {
                Row({ space: 8 }) {
                  Text(item.book.title)
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColors.WHITE)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .padding({ left: 14, top: 14, bottom: 6, right: 4 })
                    .onClick(() => {
                      this.openBookDetail(item.book.id);
                    })

                  Text('编辑')
                    .height(32)
                    .textAlign(TextAlign.Center)
                    .fontSize(12)
                    .fontColor('#FCE9C2')
                    .backgroundColor(ThemeColors.WHITE_ALPHA_20)
                    .padding({ left: 12, right: 12 })
                    .margin({ top: 10, right: 14, bottom: 2 })
                    .borderRadius(12)
                    .maxLines(1)
                    .flexShrink(0)
                    .accessibilityText(`编辑礼簿：${item.book.title}`)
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
                      .fontColor(ThemeColors.WHITE_ALPHA_85)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }

                  Row({ space: 8 }) {
                    Text(`共 ${item.recordCount} 位宾客 · 均额 ${FormatUtil.formatAmount(Math.round(item.avgAmount), this.amountMasked)}`)
                      .layoutWeight(1)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .fontSize(12)
                      .fontColor(ThemeColors.WHITE_ALPHA_85)

                    PrivacyMaskText({
                      amount: item.totalAmount,
                      mode: 'plain',
                      textFontSize: 20,
                      minTextFontSize: 13,
                      textColor: '#FCE9C2',
                      textFontWeight: FontWeight.Bold
                    })
                  }
                  .width('100%')
                  .margin({ top: 12 })
                  .alignItems(VerticalAlign.Bottom)
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 4, bottom: 14 })
                .alignItems(HorizontalAlign.Start)
                .onClick(() => {
                  this.openBookDetail(item.book.id);
                })
              }
              .layoutWeight(1)
              .constraintSize({ minHeight: 144 })
              .justifyContent(FlexAlign.SpaceBetween)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .constraintSize({ minHeight: 144 })
            .borderRadius(16)
            .clip(true)
            .linearGradient({
              angle: 135,
              colors: [
                [this.getCoverPrimary(item.book.coverColor), 0.0],
                [this.getCoverSecondary(item.book.coverColor), 1.0]
              ]
            })
          }, (item: GiftBookSummary): string => `${item.book.id}_${item.book.updatedAt}_${item.totalAmount}_${item.recordCount}_${this.amountMasked ? 1 : 0}`)
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
      .padding({ left: 16, right: 16, top: 4, bottom: this.bottomSafePadding })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .edgeEffect(EdgeEffect.Spring)
    .scrollBar(BarState.Off)
  }
}
