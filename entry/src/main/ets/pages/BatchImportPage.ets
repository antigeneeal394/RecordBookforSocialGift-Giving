import { AppConstants, GiftDirection } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { LunarDatePickerDialog } from '../components/LunarDatePickerDialog';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { BatchImportParams } from '../model/RouteParams';
import {
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { DateUtil } from '../utils/DateUtil';
import { FormatUtil } from '../utils/FormatUtil';
import { BatchParseResult, BatchParseSkipped, GiftTextParser } from '../utils/GiftTextParser';
import { UiHelper } from '../utils/UiHelper';

const PREVIEW_LIMIT: number = 30;

/**
 * 批量文本粘贴录礼页（纯本地离线解析，支持空格/逗号/顿号/冒号及“张三600”紧凑写法，单事务原子导入）
 */
@Entry
@Component
struct BatchImportPage {
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;

  @State giftDirection: GiftDirection = GiftDirection.RECEIVE;
  @State bookId: string = '';
  @State bookTitle: string = '';
  @State category: string = '婚礼';
  @State relationGroup: string = '朋友';
  @State eventDate: string = DateUtil.todayStr();
  @State eventDateLunar: string = DateUtil.toLunarText(DateUtil.todayStr());
  @State rawText: string = '';
  @State parsedItems: GiftRecord[] = [];
  @State skippedLines: BatchParseSkipped[] = [];
  @State parsedTotalAmount: number = 0;
  @State showSkippedDetail: boolean = false;
  @State saving: boolean = false;
  @State pickerSeedDate: string = DateUtil.todayStr();
  @State pickerOpenTick: number = 0;

  private parseTimer: number = -1;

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

  datePickerController: CustomDialogController | null = new CustomDialogController({
    builder: LunarDatePickerDialog({
      dialogTitle: '选择发生日期',
      minYear: 1980,
      maxYear: 2050,
      seedDate: this.pickerSeedDate,
      openTick: this.pickerOpenTick,
      onConfirm: (pickedDate: string): void => {
        this.eventDate = pickedDate;
        this.eventDateLunar = DateUtil.toLunarText(pickedDate);
        this.reparse();
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: ThemeColors.DIALOG_MASK
  });

  aboutToAppear(): void {
    const rawParams: Object | undefined | null = UiHelper.getParams(this.getUIContext());
    if (rawParams !== undefined && rawParams !== null) {
      const params: BatchImportParams = rawParams as BatchImportParams;
      if (params.presetDirection !== undefined) {
        this.giftDirection = params.presetDirection;
      }
      if (params.presetBookId !== undefined && params.presetBookId.length > 0) {
        this.bookId = params.presetBookId;
        const book: GiftBook | null = AppStateService.getInstance().getBookById(params.presetBookId);
        if (book !== null) {
          this.bookTitle = book.title;
        }
      }
      if (params.presetCategory !== undefined && params.presetCategory.length > 0) {
        this.category = params.presetCategory;
      }
      if (params.presetEventDate !== undefined && DateUtil.isValidDateString(params.presetEventDate)) {
        this.eventDate = params.presetEventDate;
        this.eventDateLunar = DateUtil.toLunarText(params.presetEventDate);
      }
    }
  }

  aboutToDisappear(): void {
    this.clearParseTimer();
    if (this.datePickerController !== null) {
      this.datePickerController.close();
      this.datePickerController = null;
    }
  }

  private clearParseTimer(): void {
    if (this.parseTimer >= 0) {
      clearTimeout(this.parseTimer);
      this.parseTimer = -1;
    }
  }

  private scheduleReparse(): void {
    this.clearParseTimer();
    this.parseTimer = setTimeout(() => {
      this.parseTimer = -1;
      this.reparse();
    }, MotionConstants.BATCH_PARSE_DEBOUNCE_MS);
  }

  onBackPress(): boolean {
    return this.isAppLocked;
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  private openDatePicker(): void {
    this.pickerSeedDate = this.eventDate;
    this.pickerOpenTick += 1;
    if (this.datePickerController !== null) {
      this.datePickerController.open();
    }
  }

  private reparse(): void {
    this.clearParseTimer();
    const res: BatchParseResult = GiftTextParser.parseBatchText(
      this.rawText,
      this.giftDirection,
      this.relationGroup,
      this.category,
      this.eventDate,
      this.bookId
    );
    this.parsedItems = res.items;
    this.skippedLines = res.skipped;
    let sum: number = 0;
    for (let i: number = 0; i < res.items.length; i++) {
      sum += res.items[i].amount;
    }
    this.parsedTotalAmount = Math.round(sum * 100) / 100;
    if (res.skipped.length === 0) {
      this.showSkippedDetail = false;
    }
  }

  private getPreviewItems(): GiftRecord[] {
    if (this.parsedItems.length <= PREVIEW_LIMIT) {
      return this.parsedItems;
    }
    return this.parsedItems.slice(0, PREVIEW_LIMIT);
  }

  private handleImport(): void {
    if (this.saving) {
      return;
    }
    if (this.parseTimer >= 0) {
      this.reparse();
    }
    if (this.parsedItems.length === 0) {
      return;
    }
    this.saving = true;
    const count: number = this.parsedItems.length;
    AppStateService.getInstance().saveRecordsBatch(this.parsedItems).then(() => {
      this.saving = false;
      UiHelper.showToast(this.getUIContext(), `已批量导入 ${count} 笔礼金记录`);
      UiHelper.back(this.getUIContext());
    }).catch((err: Error) => {
      this.saving = false;
      UiHelper.showToast(this.getUIContext(), `导入失败：${err.message}`);
    });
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

            Text('批量录礼')
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontSize(17)
              .minFontSize(14)
              .maxFontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            Text('清空')
              .width(68)
              .height(44)
              .textAlign(TextAlign.End)
              .fontSize(14)
              .minFontSize(11)
              .maxFontSize(14)
              .fontColor(this.rawText.length > 0 ? this.palette().primary : ThemeColors.INK_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .enabled(this.rawText.length > 0 && !this.saving)
              .onClick(() => {
                this.rawText = '';
                this.reparse();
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
            // 默认参数卡片
            Column({ space: 10 }) {
              if (this.bookTitle.length > 0) {
                Row({ space: 8 }) {
                  Text('目标礼簿')
                    .fontSize(13)
                    .fontColor(ThemeColors.INK_SECONDARY)
                  Text(this.bookTitle)
                    .layoutWeight(1)
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.palette().primary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.category)
                    .fontSize(11)
                    .fontColor(ThemeColors.GOLD_DARK)
                    .backgroundColor(ThemeColors.GOLD_SOFT)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .borderRadius(8)
                    .maxLines(1)
                    .flexShrink(0)
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
              } else {
                Row({ space: 8 }) {
                  Text('收礼')
                    .layoutWeight(1)
                    .height(34)
                    .textAlign(TextAlign.Center)
                    .fontSize(13)
                    .fontWeight(this.giftDirection === GiftDirection.RECEIVE ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                    .backgroundColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.PAPER_SURFACE)
                    .borderRadius(10)
                    .stateStyles({
                      normal: this.tapNormalStyle,
                      pressed: this.tapPressedStyle
                    })
                    .onClick(() => {
                      this.giftDirection = GiftDirection.RECEIVE;
                      this.reparse();
                    })
                  Text('随礼')
                    .layoutWeight(1)
                    .height(34)
                    .textAlign(TextAlign.Center)
                    .fontSize(13)
                    .fontWeight(this.giftDirection === GiftDirection.GIVE ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.giftDirection === GiftDirection.GIVE ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                    .backgroundColor(this.giftDirection === GiftDirection.GIVE ? ThemeColors.JADE : ThemeColors.PAPER_SURFACE)
                    .borderRadius(10)
                    .stateStyles({
                      normal: this.tapNormalStyle,
                      pressed: this.tapPressedStyle
                    })
                    .onClick(() => {
                      this.giftDirection = GiftDirection.GIVE;
                      this.reparse();
                    })
                }
                .width('100%')
              }

              // 默认日期
              Row() {
                Text(`默认日期：${this.eventDate}（农历${this.eventDateLunar}）`)
                  .layoutWeight(1)
                  .padding({ right: 8 })
                  .fontSize(13)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text('更改 >')
                  .height(32)
                  .textAlign(TextAlign.Center)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.JADE)
                  .backgroundColor(ThemeColors.JADE_SOFT)
                  .border({ width: 1, color: ThemeColors.JADE_BORDER })
                  .padding({ left: 10, right: 10 })
                  .borderRadius(12)
                  .maxLines(1)
                  .flexShrink(0)
                  .stateStyles({
                    normal: this.tapNormalStyle,
                    pressed: this.tapPressedStyle
                  })
                  .onClick(() => {
                    this.openDatePicker();
                  })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              // 默认关系（文本行内未写明关系时使用）
              Row({ space: 6 }) {
                Text('默认关系')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(1)
                  .flexShrink(0)
                Scroll() {
                  Row({ space: 6 }) {
                    ForEach(AppConstants.RELATION_GROUPS, (rel: string) => {
                      Text(rel)
                        .fontSize(12)
                        .fontColor(this.relationGroup === rel ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                        .backgroundColor(this.relationGroup === rel ? this.palette().primary : ThemeColors.PAPER_SURFACE)
                        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                        .borderRadius(10)
                        .stateStyles({
                          normal: this.tapNormalStyle,
                          pressed: this.tapPressedStyle
                        })
                        .onClick(() => {
                          this.relationGroup = rel;
                          this.reparse();
                        })
                    }, (rel: string): string => `bi_rel_${rel}_${this.relationGroup === rel ? 1 : 0}_${this.themeId}`)
                  }
                }
                .layoutWeight(1)
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding(14)
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .borderRadius(14)

            // 粘贴输入区
            Column({ space: 8 }) {
              Text('粘贴礼单文本（每行一笔，单次最多 500 笔）')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)

              Text('支持空格、逗号、顿号、冒号或“张三600”写法；可选填写关系、事由与备注。')
                .fontSize(12)
                .fontColor(ThemeColors.INK_MUTED)
                .lineHeight(18)

              TextArea({
                placeholder: '示例：\n张三 600\n李四，1000，同事，老同学\n王五 800 亲戚 婚礼 现金红包\n赵六500',
                text: this.rawText
              })
                .width('100%')
                .height(168)
                .maxLength(20000)
                .fontSize(14)
                .fontColor(ThemeColors.INK_PRIMARY)
                .backgroundColor(ThemeColors.PAPER_BG)
                .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                .borderRadius(12)
                .padding(12)
                .onChange((val: string) => {
                  this.rawText = val;
                  this.scheduleReparse();
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .borderRadius(14)
            .alignItems(HorizontalAlign.Start)

            // 实时解析结果摘要
            if (this.parsedItems.length > 0 || this.skippedLines.length > 0) {
              Column({ space: 10 }) {
                Flex({
                  direction: FlexDirection.Row,
                  wrap: FlexWrap.Wrap,
                  justifyContent: FlexAlign.SpaceBetween,
                  alignItems: ItemAlign.Center
                }) {
                  Row({ space: 8 }) {
                    Text(`可导入 ${this.parsedItems.length} 笔`)
                      .fontSize(14)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.JADE_DARK)
                      .maxLines(1)
                    if (this.parsedItems.length > 0) {
                      Text(`合计 ${FormatUtil.formatAmount(this.parsedTotalAmount, false)}`)
                        .fontSize(12)
                        .fontColor(ThemeColors.INK_SECONDARY)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .flexShrink(1)
                    }
                  }
                  .margin({ right: 8, bottom: 2 })
                  .alignItems(VerticalAlign.Center)

                  if (this.skippedLines.length > 0) {
                    Text(`跳过 ${this.skippedLines.length} 行 ${this.showSkippedDetail ? '▴' : '▾'}`)
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(ThemeColors.AMBER)
                      .backgroundColor(ThemeColors.AMBER_SOFT)
                      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                      .borderRadius(8)
                      .maxLines(1)
                      .margin({ bottom: 2 })
                      .accessibilityText(`查看或收起跳过的 ${this.skippedLines.length} 行`)
                      .stateStyles({
                        normal: this.tapNormalStyle,
                        pressed: this.tapPressedStyle
                      })
                      .onClick(() => {
                        this.showSkippedDetail = !this.showSkippedDetail;
                      })
                  }
                }
                .width('100%')

                if (this.showSkippedDetail && this.skippedLines.length > 0) {
                  Column({ space: 4 }) {
                    ForEach(this.skippedLines.slice(0, 10), (sk: BatchParseSkipped) => {
                      Text(`第 ${sk.lineNumber} 行（${sk.reason}）：${sk.rawLine}`)
                        .fontSize(11)
                        .fontColor(ThemeColors.AMBER)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }, (sk: BatchParseSkipped): string => `sk_${sk.lineNumber}_${sk.reason}`)
                    if (this.skippedLines.length > 10) {
                      Text(`…其余 ${this.skippedLines.length - 10} 行未展示`)
                        .fontSize(11)
                        .fontColor(ThemeColors.INK_MUTED)
                    }
                  }
                  .width('100%')
                  .padding(10)
                  .backgroundColor(ThemeColors.AMBER_SOFT)
                  .borderRadius(10)
                  .alignItems(HorizontalAlign.Start)
                  .transition(TransitionEffect.OPACITY.animation({ duration: MotionConstants.PANEL_MS, curve: Curve.FastOutSlowIn }))
                }

                if (this.parsedItems.length > 0) {
                  Column({ space: 6 }) {
                    ForEach(this.getPreviewItems(), (item: GiftRecord, idx: number) => {
                      Row({ space: 8 }) {
                        Text(`${idx + 1}.`)
                          .fontSize(12)
                          .fontColor(ThemeColors.INK_MUTED)
                          .width(24)
                          .flexShrink(0)
                        Column({ space: 2 }) {
                          Row({ space: 6 }) {
                            Text(item.contactName)
                              .fontSize(13)
                              .fontWeight(FontWeight.Medium)
                              .fontColor(ThemeColors.INK_PRIMARY)
                              .maxLines(1)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                              .flexShrink(1)
                            Text(item.relationGroup)
                              .fontSize(10)
                              .fontColor(ThemeColors.INK_SECONDARY)
                              .backgroundColor(ThemeColors.PAPER_SURFACE)
                              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                              .borderRadius(4)
                              .maxLines(1)
                              .flexShrink(0)
                            Text(item.category)
                              .fontSize(10)
                              .fontColor(ThemeColors.GOLD_DARK)
                              .backgroundColor(ThemeColors.GOLD_SOFT)
                              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                              .borderRadius(4)
                              .maxLines(1)
                              .flexShrink(0)
                          }
                          .width('100%')
                          .alignItems(VerticalAlign.Center)
                          if (item.note.length > 0) {
                            Text(item.note)
                              .fontSize(11)
                              .fontColor(ThemeColors.INK_MUTED)
                              .maxLines(1)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                          }
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)

                        Text(FormatUtil.formatAmount(item.amount, false))
                          .fontSize(13)
                          .minFontSize(10)
                          .maxFontSize(13)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .constraintSize({ maxWidth: 100 })
                          .flexShrink(0)
                      }
                      .width('100%')
                      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                      .backgroundColor(ThemeColors.PAPER_BG)
                      .borderRadius(8)
                      .alignItems(VerticalAlign.Center)
                    }, (item: GiftRecord, idx: number): string => `bi_pv_${idx}_${item.contactName}_${item.amount}_${item.relationGroup}_${item.category}_${item.eventDate}_${item.note}`)

                    if (this.parsedItems.length > PREVIEW_LIMIT) {
                      Text(`预览前 ${PREVIEW_LIMIT} 笔，导入时将完整写入全部 ${this.parsedItems.length} 笔`)
                        .fontSize(11)
                        .fontColor(ThemeColors.INK_MUTED)
                        .textAlign(TextAlign.Center)
                        .width('100%')
                        .padding({ top: 4 })
                    }
                  }
                  .width('100%')
                }
              }
              .width('100%')
              .padding(14)
              .backgroundColor(ThemeColors.PAPER_CARD)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .borderRadius(14)
              .alignItems(HorizontalAlign.Start)
            }

            Button(this.saving ? '正在导入...' : `确认导入 ${this.parsedItems.length} 笔记录`)
              .width('100%')
              .height(48)
              .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 12, maxFontSize: 16 })
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.WHITE)
              .backgroundColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)
              .enabled(!this.saving && this.parsedItems.length > 0)
              .opacity((this.saving || this.parsedItems.length === 0) ? 0.55 : 1)
              .borderRadius(14)
              .margin({ top: 2, bottom: 28 })
              .onClick(() => {
                this.handleImport();
              })
          }
          .width('100%')
          .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
          .padding(16)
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
