import {
  AppConstants,
  GiftDirection,
  RepayStatus
} from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { CategoryGridSelector } from '../components/CategoryGridSelector';
import { LunarDatePickerDialog } from '../components/LunarDatePickerDialog';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { Contact } from '../model/Contact';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { RecordEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { AnalyticsEngine, ContactHistoryHint } from '../utils/AnalyticsEngine';
import { DateUtil } from '../utils/DateUtil';
import { FormatUtil } from '../utils/FormatUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * 记一笔 / 编辑礼金页（支持收礼与随礼、快捷吉利金额、中文大写实时预览、农历换算、历史往来参考、连录模式）
 */
@Entry
@Component
struct RecordEditorPage {
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;
  @State editingId: string = '';
  @State giftDirection: GiftDirection = GiftDirection.GIVE;
  @State amountText: string = '';
  @State contactId: string = '';
  @State contactName: string = '';
  @State relationGroup: string = '朋友';
  @State category: string = '婚礼';
  @State bookId: string = '';
  @State eventDate: string = DateUtil.todayStr();
  @State lunarDisplay: string = DateUtil.solarToLunar(DateUtil.todayStr()).fullText;
  @State repayStatus: RepayStatus = RepayStatus.NONE;
  @State note: string = '';

  @State books: GiftBook[] = [];
  @State historyHint: ContactHistoryHint | null = null;
  @State nameSuggestions: string[] = [];
  @State batchSavedCount: number = 0;
  @State saving: boolean = false;
  @State pickerSeedDate: string = DateUtil.todayStr();
  @State pickerOpenTick: number = 0;

  private pageScroller: Scroller = new Scroller();
  private createdAtBackup: number = 0;
  private hintTimer: number = -1;
  private readonly amountRows: number[][] = AppConstants.chunkNumbers(AppConstants.PRESET_AMOUNTS, 4);
  private readonly relationRows: string[][] = AppConstants.chunkStrings(AppConstants.RELATION_GROUPS, 4);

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
        this.lunarDisplay = DateUtil.solarToLunar(pickedDate).fullText;
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: ThemeColors.DIALOG_MASK
  });

  aboutToAppear(): void {
    const service: AppStateService = AppStateService.getInstance();
    this.books = service.getBooks();

    const rawParams: Object | undefined | null = UiHelper.getParams(this.getUIContext());
    if (rawParams !== undefined && rawParams !== null) {
      const params: RecordEditorParams = rawParams as RecordEditorParams;
      if (params.recordId !== undefined && params.recordId.length > 0) {
        const existing: GiftRecord | null = service.getRecordById(params.recordId);
        if (existing !== null) {
          this.editingId = existing.id;
          this.giftDirection = existing.direction;
          this.amountText = existing.amount.toString();
          this.contactId = existing.contactId;
          this.contactName = existing.contactName;
          this.relationGroup = existing.relationGroup;
          this.category = existing.category;
          this.bookId = existing.bookId;
          this.eventDate = existing.eventDate;
          this.lunarDisplay = DateUtil.solarToLunar(existing.eventDate).fullText;
          this.repayStatus = existing.repayStatus;
          this.note = existing.note;
          this.createdAtBackup = existing.createdAt;
          this.refreshContactHints();
          return;
        }
      }

      if (params.presetDirection !== undefined) {
        this.giftDirection = params.presetDirection;
      }
      if (params.presetBookId !== undefined) {
        this.bookId = params.presetBookId;
      }
      if (params.presetContactId !== undefined) {
        this.contactId = params.presetContactId;
      }
      if (params.presetContactName !== undefined) {
        this.contactName = params.presetContactName;
      }
      if (params.presetRelationGroup !== undefined && params.presetRelationGroup.length > 0) {
        this.relationGroup = params.presetRelationGroup;
      }
      if (params.presetCategory !== undefined && params.presetCategory.length > 0) {
        this.category = params.presetCategory;
      }
      if (params.presetAmount !== undefined && params.presetAmount > 0) {
        this.amountText = params.presetAmount.toString();
      }
      if (params.presetEventDate !== undefined && DateUtil.isValidDateString(params.presetEventDate)) {
        this.eventDate = params.presetEventDate;
        this.lunarDisplay = DateUtil.solarToLunar(this.eventDate).fullText;
      }
    }
    this.refreshContactHints();
  }

  aboutToDisappear(): void {
    this.clearHintTimer();
    if (this.datePickerController !== null) {
      this.datePickerController.close();
      this.datePickerController = null;
    }
  }

  private clearHintTimer(): void {
    if (this.hintTimer >= 0) {
      clearTimeout(this.hintTimer);
      this.hintTimer = -1;
    }
  }

  private scheduleContactHints(): void {
    this.clearHintTimer();
    this.hintTimer = setTimeout(() => {
      this.hintTimer = -1;
      this.refreshContactHints();
    }, MotionConstants.HINT_DEBOUNCE_MS);
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  private refreshContactHints(): void {
    const service: AppStateService = AppStateService.getInstance();
    const records: GiftRecord[] = service.getRecords();
    const contacts: Contact[] = service.getContacts();
    this.historyHint = AnalyticsEngine.getContactHistoryHint(records, this.contactName, this.editingId);
    this.nameSuggestions = AnalyticsEngine.suggestContactNames(contacts, records, this.contactName, 3);
  }

  private selectSuggestedName(name: string): void {
    this.clearHintTimer();
    const trimmed: string = name.trim();
    const contacts: Contact[] = AppStateService.getInstance().getContacts();
    let matchedId: string = '';
    let matchedRel: string = '';
    for (let i: number = 0; i < contacts.length; i++) {
      if (contacts[i].name.trim() === trimmed) {
        matchedId = contacts[i].id;
        if (AppConstants.RELATION_GROUPS.includes(contacts[i].relationGroup)) {
          matchedRel = contacts[i].relationGroup;
        }
        break;
      }
    }
    this.contactName = name;
    this.contactId = matchedId;
    if (matchedRel.length > 0) {
      this.relationGroup = matchedRel;
    }
    this.refreshContactHints();
  }

  private getParsedAmount(): number {
    const cleaned: string = this.amountText.trim().replace(/,/g, '');
    const numericRegex: RegExp = /^\d+(?:\.\d+)?$/;
    if (!numericRegex.test(cleaned)) {
      return 0;
    }
    const num: number = Number.parseFloat(cleaned);
    if (!Number.isFinite(num) || num <= 0) {
      return 0;
    }
    const rounded: number = Math.round(num * 100) / 100;
    return rounded >= 0.01 && rounded < 1000000000000 ? rounded : 0;
  }

  private openDatePicker(): void {
    this.pickerSeedDate = this.eventDate;
    this.pickerOpenTick += 1;
    if (this.datePickerController !== null) {
      this.datePickerController.open();
    }
  }

  @State deleting: boolean = false;

  private handleSave(continueNext: boolean = false): void {
    if (this.saving || this.deleting) {
      return;
    }
    const cleanName: string = this.contactName.trim();
    const amountVal: number = this.getParsedAmount();
    if (cleanName.length === 0) {
      UiHelper.showToast(this.getUIContext(), '请填写亲友姓名');
      return;
    }
    if (amountVal <= 0) {
      UiHelper.showToast(this.getUIContext(), '请输入有效的礼金金额（0.01 元以上）');
      return;
    }

    this.saving = true;
    const rec: GiftRecord = new GiftRecord();
    rec.id = this.editingId;
    rec.direction = this.giftDirection;
    rec.bookId = this.giftDirection === GiftDirection.RECEIVE ? this.bookId : '';
    rec.contactId = this.contactId;
    rec.contactName = cleanName;
    rec.relationGroup = this.relationGroup;
    rec.category = this.category;
    rec.amount = amountVal;
    rec.eventDate = this.eventDate;
    rec.repayStatus = this.repayStatus;
    rec.note = this.note.trim();
    rec.createdAt = this.createdAtBackup;

    AppStateService.getInstance().saveRecord(rec).then(() => {
      this.saving = false;
      if (continueNext && this.editingId.length === 0) {
        this.clearHintTimer();
        this.batchSavedCount += 1;
        this.contactName = '';
        this.contactId = '';
        this.amountText = '';
        this.note = '';
        this.repayStatus = RepayStatus.NONE;
        this.historyHint = null;
        this.nameSuggestions = [];
        MotionConstants.scrollToTopSmooth(this.pageScroller);
        UiHelper.showToast(this.getUIContext(), `已记入（本次连录第 ${this.batchSavedCount} 笔），可继续录入`);
        return;
      }
      UiHelper.showToast(this.getUIContext(), this.editingId.length > 0 ? '礼金记录已更新' : '已记入礼簿');
      UiHelper.back(this.getUIContext());
    }).catch((err: Error) => {
      this.saving = false;
      UiHelper.showToast(this.getUIContext(), `保存失败：${err.message}`);
    });
  }

  private handleDelete(): void {
    if (this.editingId.length === 0 || this.deleting || this.saving) {
      return;
    }
    UiHelper.showConfirmDialog(
      this.getUIContext(),
      '删除记录',
      `确认删除与「${this.contactName}」的这笔礼金记录吗？`,
      '确认删除',
      ThemeColors.VERMILION,
      () => {
        if (this.deleting) {
          return;
        }
        this.deleting = true;
        AppStateService.getInstance().deleteRecord(this.editingId).then(() => {
          UiHelper.showToast(this.getUIContext(), '已删除该记录');
          UiHelper.back(this.getUIContext());
        }).catch(() => {
          this.deleting = false;
          UiHelper.showToast(this.getUIContext(), '删除记录失败，请重试');
        });
      }
    );
  }

  @Builder
  RepayOptionChip(label: string, status: RepayStatus) {
    Text(label)
      .layoutWeight(1)
      .height(36)
      .textAlign(TextAlign.Center)
      .fontSize(13)
      .fontWeight(this.repayStatus === status ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.repayStatus === status ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
      .backgroundColor(this.repayStatus === status ? ThemeColors.AMBER : ThemeColors.PAPER_SURFACE)
      .borderRadius(10)
      .maxLines(1)
      .onClick(() => {
        this.repayStatus = status;
      })
  }

  onBackPress(): boolean {
    return this.isAppLocked;
  }

  build() {
    Stack() {
      Column() {
      // 顶栏
      Row() {
        Row() {
          Text('取消')
            .width(68)
            .height(44)
            .textAlign(TextAlign.Start)
            .fontSize(15)
            .minFontSize(11)
            .maxFontSize(15)
            .fontColor(ThemeColors.INK_SECONDARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => {
              UiHelper.back(this.getUIContext());
            })

          Text(this.editingId.length > 0 ? '编辑礼金记录' : '记一笔人情')
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontSize(17)
            .minFontSize(14)
            .maxFontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.INK_PRIMARY)

          if (this.editingId.length > 0) {
            Text(this.deleting ? '删除中' : '删除')
              .width(68)
              .height(44)
              .textAlign(TextAlign.End)
              .fontSize(15)
              .minFontSize(11)
              .maxFontSize(15)
              .fontColor(ThemeColors.VERMILION)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .enabled(!this.saving && !this.deleting)
              .opacity((this.saving || this.deleting) ? 0.5 : 1)
              .onClick(() => {
                this.handleDelete();
              })
          } else {
            Text(this.saving ? '保存中' : '保存')
              .width(68)
              .height(44)
              .textAlign(TextAlign.End)
              .fontSize(15)
              .minFontSize(11)
              .maxFontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.palette().primary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .enabled(!this.saving && !this.deleting)
              .opacity((this.saving || this.deleting) ? 0.5 : 1)
              .onClick(() => {
                this.handleSave();
              })
          }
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

      Scroll(this.pageScroller) {
        Column({ space: 14 }) {
          // 收礼 / 随礼模式切换
          Row({ space: 10 }) {
            Button('随礼（支出）')
              .layoutWeight(1)
              .height(42)
              .padding({ left: 8, right: 8 })
              .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 11, maxFontSize: 15 })
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.giftDirection === GiftDirection.GIVE ? ThemeColors.WHITE : ThemeColors.JADE)
              .backgroundColor(this.giftDirection === GiftDirection.GIVE ? ThemeColors.JADE : ThemeColors.JADE_SOFT)
              .borderRadius(12)
              .onClick(() => {
                this.giftDirection = GiftDirection.GIVE;
              })

            Button('收礼（入账）')
              .layoutWeight(1)
              .height(42)
              .padding({ left: 8, right: 8 })
              .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 11, maxFontSize: 15 })
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.WHITE : ThemeColors.VERMILION)
              .backgroundColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.VERMILION_SOFT)
              .borderRadius(12)
              .onClick(() => {
                this.giftDirection = GiftDirection.RECEIVE;
              })
          }
          .width('100%')

          // 金额输入卡 + 传统大写金额实时预览 + 吉利金额快捷网格
          Column({ space: 10 }) {
            if (this.batchSavedCount > 0 && this.editingId.length === 0) {
              Row() {
                Text(`本次已连录 ${this.batchSavedCount} 笔 · 保留事由/日期/礼簿`)
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.JADE_DARK)
                  .backgroundColor(ThemeColors.JADE_SOFT)
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .borderRadius(8)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
            }

            Row({ space: 8 }) {
              Text('¥')
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)

              TextInput({ placeholder: '输入礼金金额，如 600', text: this.amountText })
                .layoutWeight(1)
                .height(48)
                .maxLength(16)
                .type(InputType.NUMBER_DECIMAL)
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
                .backgroundColor(Color.Transparent)
                .onChange((val: string) => {
                  this.amountText = val;
                })
            }
            .width('100%')

            // 传统礼簿大写金额预览条
            Row({ space: 6 }) {
              Text('大写')
                .fontSize(11)
                .fontColor(ThemeColors.GOLD_DARK)
                .backgroundColor(ThemeColors.GOLD_SOFT)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(4)
              Text(FormatUtil.toChineseCapitalAmount(this.getParsedAmount()))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.INK_SECONDARY)
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ top: 6, bottom: 6 })
            .border({ width: { top: 1 }, color: ThemeColors.DIVIDER })

            // 常用吉利金额 4 列自适应等宽网格
            Column({ space: 8 }) {
              ForEach(this.amountRows, (row: number[], rIdx: number) => {
                Row({ space: 6 }) {
                  ForEach(row, (amt: number) => {
                    Text(`¥${amt}`)
                      .layoutWeight(1)
                      .constraintSize({ minHeight: 34 })
                      .padding({ left: 2, right: 2, top: 4, bottom: 4 })
                      .textAlign(TextAlign.Center)
                      .fontSize(12)
                      .minFontSize(10)
                      .maxFontSize(12)
                      .fontWeight(this.getParsedAmount() === amt ? FontWeight.Bold : FontWeight.Normal)
                      .fontColor(this.getParsedAmount() === amt ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                      .backgroundColor(this.getParsedAmount() === amt
                        ? (this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)
                        : ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .onClick(() => {
                        this.amountText = amt.toString();
                      })
                  }, (amt: number): string =>
                    `pa_${amt}_${this.getParsedAmount() === amt ? 1 : 0}_${this.giftDirection}`
                  )
                }
                .width('100%')
              }, (_row: number[], rIdx: number): string => `pa_row_${rIdx}_${this.amountText}_${this.giftDirection}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)

          // 亲友姓名与关系
          Column({ space: 10 }) {
            Text('往来亲友')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            TextInput({ placeholder: '输入亲友姓名（自动关联往来档案）', text: this.contactName })
              .height(42)
              .maxLength(50)
              .fontSize(15)
              .fontColor(ThemeColors.INK_PRIMARY)
              .backgroundColor(ThemeColors.PAPER_BG)
              .borderRadius(10)
              .padding({ left: 12, right: 12 })
              .onChange((val: string) => {
                if (val !== this.contactName) {
                  this.contactName = val;
                  this.contactId = '';
                  this.scheduleContactHints();
                }
              })

            // 仅在输入文字且未精确匹配时给出轻量联想，支持窄屏自动换行防止右侧裁切
            if (this.nameSuggestions.length > 0) {
              Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
                Text('联想')
                  .fontSize(11)
                  .fontColor(ThemeColors.INK_MUTED)
                  .margin({ right: 6, bottom: 4 })
                ForEach(this.nameSuggestions, (sug: string) => {
                  Text(sug)
                    .fontSize(12)
                    .fontColor(this.palette().primary)
                    .backgroundColor(this.palette().primarySoft)
                    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                    .margin({ right: 6, bottom: 4 })
                    .borderRadius(10)
                    .maxLines(1)
                    .constraintSize({ maxWidth: 110 })
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .stateStyles({
                      normal: this.tapNormalStyle,
                      pressed: this.tapPressedStyle
                    })
                    .onClick(() => {
                      this.selectSuggestedName(sug);
                    })
                }, (sug: string): string => `sug_${sug}_${this.themeId}`)
              }
              .width('100%')
              .transition(TransitionEffect.OPACITY.animation({ duration: 150, curve: Curve.FastOutSlowIn }))
            }

            // 精确匹配到历史往来时展示收/送/净差额参考与一键填入上次金额
            if (this.historyHint !== null) {
              Column({ space: 6 }) {
                Row({ space: 6 }) {
                  Text('往来参考')
                    .fontSize(11)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.GOLD_DARK)
                    .backgroundColor(ThemeColors.PAPER_CARD)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(6)
                    .maxLines(1)
                    .flexShrink(0)
                  Text(`收 ${FormatUtil.formatAmount(this.historyHint.totalReceived, this.amountMasked)} · 送 ${FormatUtil.formatAmount(this.historyHint.totalGiven, this.amountMasked)}（共 ${this.historyHint.recordCount} 笔）`)
                    .layoutWeight(1)
                    .fontSize(12)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                Row({ space: 8 }) {
                  Text(`上次：${this.historyHint.lastEventDate} ${this.historyHint.lastCategory} ${this.historyHint.lastDirection === GiftDirection.RECEIVE ? '收' : '送'} ${FormatUtil.formatAmount(this.historyHint.lastAmount, this.amountMasked)}`)
                    .layoutWeight(1)
                    .fontSize(11)
                    .fontColor(ThemeColors.INK_SECONDARY)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  if (this.historyHint.lastAmount > 0 && this.amountText !== this.historyHint.lastAmount.toString()) {
                    Text('填上次金额')
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(ThemeColors.JADE_DARK)
                      .backgroundColor(ThemeColors.JADE_SOFT)
                      .border({ width: 1, color: ThemeColors.JADE_BORDER })
                      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                      .borderRadius(8)
                      .maxLines(1)
                      .flexShrink(0)
                      .stateStyles({
                        normal: this.tapNormalStyle,
                        pressed: this.tapPressedStyle
                      })
                      .onClick(() => {
                        if (this.historyHint !== null) {
                          this.amountText = this.historyHint.lastAmount.toString();
                        }
                      })
                  }
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
              }
              .width('100%')
              .padding(10)
              .backgroundColor(ThemeColors.GOLD_SOFT)
              .border({ width: 1, color: '#E5CFA0' })
              .borderRadius(10)
              .alignItems(HorizontalAlign.Start)
              .transition(TransitionEffect.OPACITY.animation({ duration: 160, curve: Curve.FastOutSlowIn }))
            }

            Text('关系分组')
              .fontSize(13)
              .fontColor(ThemeColors.INK_SECONDARY)
              .margin({ top: 4 })

            Column({ space: 8 }) {
              ForEach(this.relationRows, (row: string[], rIdx: number) => {
                Row({ space: 6 }) {
                  ForEach(row, (rel: string) => {
                    Text(rel)
                      .layoutWeight(1)
                      .constraintSize({ minHeight: 34 })
                      .padding({ left: 2, right: 2, top: 4, bottom: 4 })
                      .textAlign(TextAlign.Center)
                      .fontSize(13)
                      .minFontSize(10)
                      .maxFontSize(13)
                      .fontWeight(this.relationGroup === rel ? FontWeight.Bold : FontWeight.Normal)
                      .fontColor(this.relationGroup === rel ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                      .backgroundColor(this.relationGroup === rel ? this.palette().primary : ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .onClick(() => {
                        this.relationGroup = rel;
                      })
                  }, (rel: string): string => `rg_${rel}_${this.relationGroup === rel ? 1 : 0}_${this.themeId}`)

                  ForEach(AppConstants.buildSpacerIndices(row.length, 4), (spIdx: number) => {
                    Column()
                      .layoutWeight(1)
                      .height(34)
                  }, (spIdx: number): string => `rg_sp_${rIdx}_${spIdx}`)
                }
                .width('100%')
              }, (_row: string[], rIdx: number): string => `rg_row_${rIdx}_${this.relationGroup}_${this.themeId}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)

          // 事由选择（自适应手机屏宽 4 列印章网格）
          Column({ space: 10 }) {
            Text('人情事由')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            CategoryGridSelector({
              selectedCategory: this.category,
              onSelect: (categoryLabel: string): void => {
                this.category = categoryLabel;
              }
            })
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)

          // 归属收礼礼簿（仅收礼模式下展示）
          if (this.giftDirection === GiftDirection.RECEIVE && this.books.length > 0) {
            Column({ space: 10 }) {
              Text('归属收礼礼簿（可选）')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)

              Scroll() {
                Row({ space: 8 }) {
                  Text('不归属礼簿')
                    .fontSize(12)
                    .fontColor(this.bookId.length === 0 ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                    .backgroundColor(this.bookId.length === 0 ? ThemeColors.GOLD_DARK : ThemeColors.PAPER_SURFACE)
                    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                    .borderRadius(14)
                    .onClick(() => {
                      this.bookId = '';
                    })

                  ForEach(this.books, (b: GiftBook) => {
                    Text(b.title)
                      .fontSize(12)
                      .fontColor(this.bookId === b.id ? ThemeColors.WHITE : ThemeColors.INK_PRIMARY)
                      .backgroundColor(this.bookId === b.id ? this.palette().primary : ThemeColors.PAPER_SURFACE)
                      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                      .borderRadius(14)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .constraintSize({ maxWidth: 160 })
                      .onClick(() => {
                        this.bookId = b.id;
                        this.category = b.category;
                      })
                  }, (b: GiftBook): string => `bk_${b.id}_${this.bookId === b.id ? 1 : 0}_${this.themeId}`)
                }
              }
              .width('100%')
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)
          }

          // 日期（公历 + 农历自动换算）、还礼标记与备注
          Column({ space: 12 }) {
            Row() {
              Column({ space: 2 }) {
                Text('发生日期')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text(`农历 ${this.lunarDisplay}`)
                  .fontSize(12)
                  .fontColor(ThemeColors.GOLD_DARK)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .padding({ right: 8 })
              .alignItems(HorizontalAlign.Start)

              Text(`${this.eventDate} 更改 >`)
                .fontSize(14)
                .minFontSize(11)
                .maxFontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.JADE)
                .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                .backgroundColor(ThemeColors.JADE_SOFT)
                .border({ width: 1, color: ThemeColors.JADE_BORDER })
                .borderRadius(10)
                .maxLines(1)
                .flexShrink(0)
                .onClick(() => {
                  this.openDatePicker();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Divider().color(ThemeColors.DIVIDER)

            Column({ space: 8 }) {
              Text('还礼状态标记')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)

              Row({ space: 8 }) {
                this.RepayOptionChip('无需标记', RepayStatus.NONE)
                this.RepayOptionChip('待还礼', RepayStatus.PENDING)
                this.RepayOptionChip('已还礼', RepayStatus.REPAID)
              }
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            Divider().color(ThemeColors.DIVIDER)

            Column({ space: 6 }) {
              Text('备注说明')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)

              TextArea({ placeholder: '例如：地点、同行亲友、伴手礼或回礼备注...', text: this.note })
                .height(84)
                .maxLength(300)
                .fontSize(14)
                .fontColor(ThemeColors.INK_PRIMARY)
                .backgroundColor(ThemeColors.PAPER_BG)
                .borderRadius(10)
                .padding(10)
                .onChange((val: string) => {
                  this.note = val;
                })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)

          if (this.editingId.length > 0) {
            Button(this.saving ? '正在保存...' : '保存修改')
              .width('100%')
              .height(48)
              .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.WHITE)
              .backgroundColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)
              .enabled(!this.saving && !this.deleting)
              .opacity((this.saving || this.deleting) ? 0.65 : 1)
              .borderRadius(14)
              .margin({ top: 4, bottom: 28 })
              .onClick(() => {
                this.handleSave(false);
              })
          } else {
            Row({ space: 10 }) {
              Button('保存并连录')
                .layoutWeight(1)
                .height(48)
                .padding({ left: 8, right: 8 })
                .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 11, maxFontSize: 14 })
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)
                .backgroundColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION_SOFT : ThemeColors.JADE_SOFT)
                .border({
                  width: 1,
                  color: this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE
                })
                .borderRadius(14)
                .enabled(!this.saving && !this.deleting)
                .opacity((this.saving || this.deleting) ? 0.65 : 1)
                .accessibilityText('保存并继续再记一笔')
                .onClick(() => {
                  this.handleSave(true);
                })

              Button(this.saving ? '正在保存...' : '确认记入礼簿')
                .layoutWeight(1.2)
                .height(48)
                .padding({ left: 8, right: 8 })
                .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 11, maxFontSize: 15 })
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.WHITE)
                .backgroundColor(this.giftDirection === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)
                .enabled(!this.saving && !this.deleting)
                .opacity((this.saving || this.deleting) ? 0.65 : 1)
                .borderRadius(14)
                .onClick(() => {
                  this.handleSave(false);
                })
            }
            .width('100%')
            .margin({ top: 4, bottom: 28 })
          }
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
