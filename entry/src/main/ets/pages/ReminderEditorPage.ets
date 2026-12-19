import { common } from '@kit.AbilityKit';
import { AppConstants, CategoryOption, ReminderStatus } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { ReminderEvent } from '../model/ReminderEvent';
import { ReminderEditorParams } from '../model/RouteParams';
import { AppStateService } from '../service/AppStateService';
import { DateParts, DateUtil } from '../utils/DateUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * 新建 / 编辑人情提醒与喜事待办页（支持农历预览与 HarmonyOS 后台代理提醒同步）
 */
@Entry
@Component
struct ReminderEditorPage {
  @State editingId: string = '';
  @State title: string = '';
  @State contactName: string = '';
  @State relationGroup: string = '朋友';
  @State category: string = '婚礼';
  @State eventDate: string = DateUtil.addDays(DateUtil.todayStr(), 7);
  @State lunarDisplay: string = '';
  @State plannedAmountText: string = '600';
  @State advanceDays: number = 3;
  @State note: string = '';

  private existingSystemReminderId: number = -1;
  private existingCreatedAt: number = 0;
  private existingStatus: ReminderStatus = ReminderStatus.UPCOMING;
  private readonly advanceOptions: number[] = [0, 1, 3, 7, 15];
  private readonly budgetPresets: number[] = [300, 500, 600, 800, 1000, 2000];

  aboutToAppear(): void {
    const rawParams: Object | undefined | null = UiHelper.getParams(this.getUIContext());
    if (rawParams !== undefined && rawParams !== null) {
      const params: ReminderEditorParams = rawParams as ReminderEditorParams;
      if (params.reminderId !== undefined && params.reminderId.length > 0) {
        const existing: ReminderEvent | null = AppStateService.getInstance().getReminderById(params.reminderId);
        if (existing !== null) {
          this.editingId = existing.id;
          this.title = existing.title;
          this.contactName = existing.contactName;
          this.relationGroup = existing.relationGroup;
          this.category = existing.category;
          this.eventDate = existing.eventDate;
          this.plannedAmountText = existing.plannedAmount > 0 ? existing.plannedAmount.toString() : '';
          this.advanceDays = existing.advanceDays;
          this.note = existing.note;
          this.existingSystemReminderId = existing.systemReminderId;
          this.existingCreatedAt = existing.createdAt;
          this.existingStatus = existing.status;
        }
      } else if (params.presetEventDate !== undefined && DateUtil.isValidDateString(params.presetEventDate)) {
        this.eventDate = params.presetEventDate;
      }
    }
    this.lunarDisplay = DateUtil.solarToLunar(this.eventDate).fullText;
  }

  private pickDate(): void {
    const p: DateParts = DateUtil.parseDateParts(this.eventDate);
    UiHelper.showDatePicker(
      this.getUIContext(),
      new Date('2020-01-01'),
      new Date('2050-12-31'),
      new Date(p.year, p.month - 1, p.day),
      (d: Date) => {
        this.eventDate = DateUtil.formatDate(d.getFullYear(), d.getMonth() + 1, d.getDate());
        this.lunarDisplay = DateUtil.solarToLunar(this.eventDate).fullText;
      }
    );
  }

  private handleSave(): void {
    const cleanTitle: string = this.title.trim();
    if (cleanTitle.length === 0) {
      UiHelper.showToast(this.getUIContext(), '请输入喜事或提醒标题');
      return;
    }
    const amt: number = Number.parseFloat(this.plannedAmountText.trim());
    const ev: ReminderEvent = new ReminderEvent();
    ev.id = this.editingId;
    ev.title = cleanTitle;
    ev.contactName = this.contactName.trim().length > 0 ? this.contactName.trim() : cleanTitle;
    ev.relationGroup = this.relationGroup;
    ev.category = this.category;
    ev.eventDate = this.eventDate;
    ev.plannedAmount = Number.isFinite(amt) && amt > 0 ? Math.round(amt * 100) / 100 : 0;
    ev.advanceDays = this.advanceDays;
    ev.systemReminderId = this.existingSystemReminderId;
    ev.status = this.existingStatus;
    ev.note = this.note.trim();
    ev.createdAt = this.existingCreatedAt;

    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    AppStateService.getInstance().saveReminder(ev, context !== null ? context : undefined).then((saved: ReminderEvent) => {
      const sysTip: string = saved.systemReminderId >= 0 ? '（已同步系统日历提醒）' : '（已加入应用喜事日程）';
      UiHelper.showToast(this.getUIContext(), `提醒已保存${sysTip}`);
      UiHelper.back(this.getUIContext());
    });
  }

  private handleDelete(): void {
    if (this.editingId.length === 0) {
      return;
    }
    UiHelper.showConfirmDialog(
      this.getUIContext(),
      '删除提醒',
      `确认删除「${this.title}」吗？`,
      '删除',
      ThemeColors.VERMILION,
      () => {
        AppStateService.getInstance().deleteReminder(this.editingId).then(() => {
          UiHelper.showToast(this.getUIContext(), '提醒已删除');
          UiHelper.back(this.getUIContext());
        });
      }
    );
  }

  build() {
    Column() {
      Row() {
        Text('取消')
          .width(68)
          .height(44)
          .textAlign(TextAlign.Start)
          .fontSize(15)
          .fontColor(ThemeColors.INK_SECONDARY)
          .onClick(() => {
            UiHelper.back(this.getUIContext());
          })

        Text(this.editingId.length > 0 ? '编辑喜事提醒' : '新建喜事提醒')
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
          // 标题与亲友
          Column({ space: 10 }) {
            Text('提醒标题')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            TextInput({ placeholder: '例如：林致远婚礼答谢宴、表弟新房乔迁', text: this.title })
              .height(42)
              .fontSize(15)
              .backgroundColor(ThemeColors.PAPER_BG)
              .borderRadius(10)
              .padding({ left: 12, right: 12 })
              .onChange((v: string) => {
                this.title = v;
              })

            Text('相关亲友')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            TextInput({ placeholder: '亲友姓名（转记账时自动关联）', text: this.contactName })
              .height(42)
              .fontSize(14)
              .backgroundColor(ThemeColors.PAPER_BG)
              .borderRadius(10)
              .padding({ left: 12, right: 12 })
              .onChange((v: string) => {
                this.contactName = v;
              })

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(AppConstants.RELATION_GROUPS, (rel: string) => {
                Text(rel)
                  .fontSize(12)
                  .fontColor(this.relationGroup === rel ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                  .backgroundColor(this.relationGroup === rel ? ThemeColors.VERMILION : ThemeColors.PAPER_SURFACE)
                  .padding({ left: 11, right: 11, top: 5, bottom: 5 })
                  .borderRadius(12)
                  .margin({ right: 8, bottom: 8 })
                  .onClick(() => {
                    this.relationGroup = rel;
                  })
              }, (rel: string): string => `rr_${rel}`)
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 事由分类
          Column({ space: 10 }) {
            Text('喜事类型')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(AppConstants.CATEGORIES, (cat: CategoryOption) => {
                Text(`${cat.sealChar} ${cat.label}`)
                  .fontSize(12)
                  .fontColor(this.category === cat.label ? ThemeColors.WHITE : ThemeColors.INK_PRIMARY)
                  .backgroundColor(this.category === cat.label ? ThemeColors.VERMILION : ThemeColors.PAPER_SURFACE)
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .borderRadius(12)
                  .margin({ right: 8, bottom: 8 })
                  .onClick(() => {
                    this.category = cat.label;
                  })
              }, (cat: CategoryOption): string => `rcat_${cat.id}`)
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 日期（公历+农历）与提前提醒天数
          Column({ space: 12 }) {
            Row() {
              Column({ space: 3 }) {
                Text('喜事日期')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text(`农历 ${this.lunarDisplay} · ${DateUtil.formatCountdownLabel(DateUtil.daysFromToday(this.eventDate))}`)
                  .fontSize(12)
                  .fontColor(ThemeColors.GOLD_DARK)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .padding({ right: 8 })
              .alignItems(HorizontalAlign.Start)

              Text(`${this.eventDate} >`)
                .fontSize(14)
                .fontColor(ThemeColors.VERMILION)
                .backgroundColor(ThemeColors.VERMILION_SOFT)
                .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                .borderRadius(10)
                .onClick(() => {
                  this.pickDate();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Divider().color(ThemeColors.DIVIDER)

            Column({ space: 8 }) {
              Text('提前提醒（上午 09:00 推送提醒）')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)

              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.advanceOptions, (d: number) => {
                  Text(d === 0 ? '当天' : `提前${d}天`)
                    .fontSize(12)
                    .fontWeight(this.advanceDays === d ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(this.advanceDays === d ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                    .backgroundColor(this.advanceDays === d ? ThemeColors.VERMILION : ThemeColors.PAPER_SURFACE)
                    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                    .borderRadius(14)
                    .margin({ right: 8, bottom: 8 })
                    .onClick(() => {
                      this.advanceDays = d;
                    })
                }, (d: number): string => `adv_${d}`)
              }
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })

          // 礼金预算与备注
          Column({ space: 10 }) {
            Text('预计礼金预算（元）')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            TextInput({ placeholder: '如 800（选填）', text: this.plannedAmountText })
              .height(42)
              .type(InputType.NUMBER_DECIMAL)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .backgroundColor(ThemeColors.PAPER_BG)
              .borderRadius(10)
              .padding({ left: 12, right: 12 })
              .onChange((v: string) => {
                this.plannedAmountText = v;
              })

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.budgetPresets, (amt: number) => {
                Text(`¥${amt}`)
                  .fontSize(12)
                  .fontWeight(this.plannedAmountText === amt.toString() ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.plannedAmountText === amt.toString() ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                  .backgroundColor(this.plannedAmountText === amt.toString() ? ThemeColors.VERMILION : ThemeColors.PAPER_SURFACE)
                  .padding({ left: 11, right: 11, top: 6, bottom: 6 })
                  .borderRadius(12)
                  .margin({ right: 8, bottom: 8 })
                  .onClick(() => {
                    this.plannedAmountText = amt.toString();
                  })
              }, (amt: number): string => `bp_${amt}`)
            }
            .width('100%')

            TextArea({ placeholder: '备注（如酒店地址、回礼参考金额、礼物建议）', text: this.note })
              .height(80)
              .fontSize(14)
              .backgroundColor(ThemeColors.PAPER_BG)
              .borderRadius(10)
              .padding(10)
              .onChange((v: string) => {
                this.note = v;
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          Button('保存喜事提醒')
            .width('100%')
            .height(48)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.WHITE)
            .backgroundColor(ThemeColors.VERMILION)
            .borderRadius(14)
            .margin({ bottom: 28 })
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
