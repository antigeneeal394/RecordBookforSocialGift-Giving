import { promptAction, router } from '@kit.ArkUI';
import {
  AppConstants,
  CategoryOption,
  GiftDirection,
  RepayStatus
} from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { Contact } from '../model/Contact';
import { GiftBook } from '../model/GiftBook';
import { GiftRecord } from '../model/GiftRecord';
import { RecordEditorParams } from '../model/RouteParams';
import { AppStateService } from '../service/AppStateService';
import { DateParts, DateUtil } from '../utils/DateUtil';
import { FormatUtil } from '../utils/FormatUtil';

/**
 * 记一笔 / 编辑礼金页（支持收礼与随礼、快捷吉利金额、中文大写实时预览、农历换算、绑定礼簿、待还标记）
 */
@Entry
@Component
struct RecordEditorPage {
  @State editingId: string = '';
  @State direction: GiftDirection = GiftDirection.GIVE;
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
  @State recentContacts: Contact[] = [];
  @State saving: boolean = false;

  private createdAtBackup: number = 0;

  aboutToAppear(): void {
    const service: AppStateService = AppStateService.getInstance();
    this.books = service.getBooks();
    this.recentContacts = service.getContacts().slice(0, 10);

    const rawParams: Object | undefined = router.getParams();
    if (rawParams !== undefined && rawParams !== null) {
      const params: RecordEditorParams = rawParams as RecordEditorParams;
      if (params.recordId !== undefined && params.recordId.length > 0) {
        const existing: GiftRecord | null = service.getRecordById(params.recordId);
        if (existing !== null) {
          this.editingId = existing.id;
          this.direction = existing.direction;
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
          return;
        }
      }

      if (params.presetDirection !== undefined) {
        this.direction = params.presetDirection;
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
  }

  private getParsedAmount(): number {
    const num: number = Number.parseFloat(this.amountText.trim());
    return Number.isFinite(num) && num > 0 ? num : 0;
  }

  private openDatePicker(): void {
    const parts: DateParts = DateUtil.parseDateParts(this.eventDate);
    DatePickerDialog.show({
      start: new Date('1980-01-01'),
      end: new Date('2050-12-31'),
      selected: new Date(parts.year, parts.month - 1, parts.day),
      onDateAccept: (val: Date) => {
        const formatted: string = DateUtil.formatDate(val.getFullYear(), val.getMonth() + 1, val.getDate());
        this.eventDate = formatted;
        this.lunarDisplay = DateUtil.solarToLunar(formatted).fullText;
      }
    });
  }

  private handleSave(): void {
    if (this.saving) {
      return;
    }
    const cleanName: string = this.contactName.trim();
    const amountVal: number = this.getParsedAmount();
    if (cleanName.length === 0) {
      promptAction.showToast({ message: '请填写亲友姓名' });
      return;
    }
    if (amountVal <= 0) {
      promptAction.showToast({ message: '请输入有效的礼金金额' });
      return;
    }

    this.saving = true;
    const rec: GiftRecord = new GiftRecord();
    rec.id = this.editingId;
    rec.direction = this.direction;
    rec.bookId = this.direction === GiftDirection.RECEIVE ? this.bookId : '';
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
      promptAction.showToast({ message: this.editingId.length > 0 ? '礼金记录已更新' : '已记入礼簿' });
      router.back();
    }).catch((err: Error) => {
      this.saving = false;
      promptAction.showToast({ message: `保存失败：${err.message}` });
    });
  }

  private handleDelete(): void {
    if (this.editingId.length === 0) {
      return;
    }
    AlertDialog.show({
      title: '删除记录',
      message: `确认删除与「${this.contactName}」的这笔礼金记录吗？`,
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '确认删除',
        fontColor: ThemeColors.VERMILION,
        action: () => {
          AppStateService.getInstance().deleteRecord(this.editingId).then(() => {
            promptAction.showToast({ message: '已删除该记录' });
            router.back();
          });
        }
      }
    });
  }

  @Builder
  RepayOptionChip(label: string, status: RepayStatus) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.repayStatus === status ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.repayStatus === status ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
      .backgroundColor(this.repayStatus === status ? ThemeColors.AMBER : ThemeColors.PAPER_SURFACE)
      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .borderRadius(16)
      .margin({ right: 10, bottom: 8 })
      .onClick(() => {
        this.repayStatus = status;
      })
  }

  build() {
    Column() {
      // 顶栏
      Row() {
        Text('取消')
          .width(68)
          .height(44)
          .textAlign(TextAlign.Start)
          .fontSize(15)
          .fontColor(ThemeColors.INK_SECONDARY)
          .onClick(() => {
            router.back();
          })

        Text(this.editingId.length > 0 ? '编辑礼金记录' : '记一笔人情')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.INK_PRIMARY)

        if (this.editingId.length > 0) {
          Text('删除')
            .width(68)
            .height(44)
            .textAlign(TextAlign.End)
            .fontSize(15)
            .fontColor(ThemeColors.VERMILION)
            .onClick(() => {
              this.handleDelete();
            })
        } else {
          Text('保存')
            .width(68)
            .height(44)
            .textAlign(TextAlign.End)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.VERMILION)
            .onClick(() => {
              this.handleSave();
            })
        }
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(ThemeColors.PAPER_CARD)
      .border({ width: { bottom: 1 }, color: ThemeColors.PAPER_BORDER })

      Scroll() {
        Column({ space: 14 }) {
          // 收礼 / 随礼模式切换
          Row({ space: 10 }) {
            Button('随礼（支出）')
              .layoutWeight(1)
              .height(42)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.direction === GiftDirection.GIVE ? ThemeColors.WHITE : ThemeColors.JADE)
              .backgroundColor(this.direction === GiftDirection.GIVE ? ThemeColors.JADE : ThemeColors.JADE_SOFT)
              .borderRadius(12)
              .onClick(() => {
                this.direction = GiftDirection.GIVE;
              })

            Button('收礼（入账）')
              .layoutWeight(1)
              .height(42)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.direction === GiftDirection.RECEIVE ? ThemeColors.WHITE : ThemeColors.VERMILION)
              .backgroundColor(this.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.VERMILION_SOFT)
              .borderRadius(12)
              .onClick(() => {
                this.direction = GiftDirection.RECEIVE;
              })
          }
          .width('100%')

          // 金额输入卡 + 传统大写金额实时预览 + 吉利金额快捷选择
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              Text('¥')
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)

              TextInput({ placeholder: '输入礼金金额，如 600', text: this.amountText })
                .layoutWeight(1)
                .height(48)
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

            // 常用吉利金额快捷胶囊
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(AppConstants.PRESET_AMOUNTS, (amt: number) => {
                Text(`¥${amt}`)
                  .fontSize(12)
                  .fontWeight(this.getParsedAmount() === amt ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.getParsedAmount() === amt ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                  .backgroundColor(this.getParsedAmount() === amt
                    ? (this.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)
                    : ThemeColors.PAPER_SURFACE)
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .borderRadius(14)
                  .margin({ right: 8, bottom: 8 })
                  .onClick(() => {
                    this.amountText = amt.toString();
                  })
              }, (amt: number): string => `pa_${amt}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })

          // 亲友姓名与关系
          Column({ space: 10 }) {
            Text('往来亲友')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            TextInput({ placeholder: '输入亲友姓名（自动关联往来档案）', text: this.contactName })
              .height(42)
              .fontSize(15)
              .fontColor(ThemeColors.INK_PRIMARY)
              .backgroundColor(ThemeColors.PAPER_BG)
              .borderRadius(10)
              .padding({ left: 12, right: 12 })
              .onChange((val: string) => {
                this.contactName = val;
                this.contactId = '';
              })

            if (this.recentContacts.length > 0) {
              Scroll() {
                Row({ space: 8 }) {
                  ForEach(this.recentContacts, (ct: Contact) => {
                    Text(ct.name)
                      .fontSize(12)
                      .fontColor(this.contactName === ct.name ? ThemeColors.VERMILION : ThemeColors.INK_SECONDARY)
                      .backgroundColor(this.contactName === ct.name ? ThemeColors.VERMILION_SOFT : ThemeColors.PAPER_SURFACE)
                      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                      .borderRadius(12)
                      .onClick(() => {
                        this.contactId = ct.id;
                        this.contactName = ct.name;
                        this.relationGroup = ct.relationGroup;
                      })
                  }, (ct: Contact): string => `rc_${ct.id}`)
                }
              }
              .width('100%')
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
            }

            Text('关系分组')
              .fontSize(13)
              .fontColor(ThemeColors.INK_SECONDARY)
              .margin({ top: 4 })

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(AppConstants.RELATION_GROUPS, (rel: string) => {
                Text(rel)
                  .fontSize(13)
                  .fontWeight(this.relationGroup === rel ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.relationGroup === rel ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                  .backgroundColor(this.relationGroup === rel ? ThemeColors.VERMILION : ThemeColors.PAPER_SURFACE)
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .borderRadius(14)
                  .margin({ right: 8, bottom: 8 })
                  .onClick(() => {
                    this.relationGroup = rel;
                  })
              }, (rel: string): string => `rg_${rel}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 事由选择（印章网格）
          Column({ space: 10 }) {
            Text('人情事由')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(AppConstants.CATEGORIES, (cat: CategoryOption) => {
                Row({ space: 5 }) {
                  Text(cat.sealChar)
                    .width(20)
                    .height(20)
                    .textAlign(TextAlign.Center)
                    .fontSize(11)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.category === cat.label ? ThemeColors.WHITE : cat.color)
                    .backgroundColor(this.category === cat.label ? cat.color : ThemeColors.PAPER_BG)
                    .borderRadius(5)
                    .border({ width: 1, color: cat.color })

                  Text(cat.label)
                    .fontSize(13)
                    .fontWeight(this.category === cat.label ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.category === cat.label ? ThemeColors.VERMILION : ThemeColors.INK_PRIMARY)
                }
                .padding({ left: 10, right: 12, top: 7, bottom: 7 })
                .backgroundColor(this.category === cat.label ? ThemeColors.VERMILION_SOFT : ThemeColors.PAPER_BG)
                .borderRadius(12)
                .border({
                  width: 1,
                  color: this.category === cat.label ? ThemeColors.VERMILION : ThemeColors.PAPER_BORDER
                })
                .margin({ right: 8, bottom: 8 })
                .onClick(() => {
                  this.category = cat.label;
                })
              }, (cat: CategoryOption): string => `cat_${cat.id}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 归属收礼礼簿（仅收礼模式下展示）
          if (this.direction === GiftDirection.RECEIVE && this.books.length > 0) {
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
                      .backgroundColor(this.bookId === b.id ? ThemeColors.VERMILION : ThemeColors.PAPER_SURFACE)
                      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                      .borderRadius(14)
                      .onClick(() => {
                        this.bookId = b.id;
                        this.category = b.category;
                      })
                  }, (b: GiftBook): string => `bk_${b.id}`)
                }
              }
              .width('100%')
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(ThemeColors.PAPER_CARD)
            .borderRadius(16)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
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
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .padding({ right: 8 })
              .alignItems(HorizontalAlign.Start)

              Text(`${this.eventDate}  更改 >`)
                .fontSize(14)
                .fontColor(ThemeColors.VERMILION)
                .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                .backgroundColor(ThemeColors.VERMILION_SOFT)
                .borderRadius(10)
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

              Flex({ wrap: FlexWrap.Wrap }) {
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
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })

          Button(this.editingId.length > 0 ? '保存修改' : '确认记入礼簿')
            .width('100%')
            .height(48)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.WHITE)
            .backgroundColor(this.direction === GiftDirection.RECEIVE ? ThemeColors.VERMILION : ThemeColors.JADE)
            .borderRadius(14)
            .margin({ top: 4, bottom: 28 })
            .onClick(() => {
              this.handleSave();
            })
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
