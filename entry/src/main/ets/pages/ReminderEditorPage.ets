import { common } from '@kit.AbilityKit';
import { AppConstants, ReminderStatus } from '../constants/AppConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { CategoryGridSelector } from '../components/CategoryGridSelector';
import { LunarDatePickerDialog } from '../components/LunarDatePickerDialog';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { ReminderEvent } from '../model/ReminderEvent';
import { ReminderEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { DateUtil } from '../utils/DateUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * 新建 / 编辑人情提醒与红白事待办页（支持农历预览与 HarmonyOS 后台代理提醒同步）
 */
@Entry
@Component
struct ReminderEditorPage {
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;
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
  @State pickerSeedDate: string = DateUtil.addDays(DateUtil.todayStr(), 7);
  @State pickerOpenTick: number = 0;
  @State saving: boolean = false;

  private existingSystemReminderId: number = -1;
  private existingCreatedAt: number = 0;
  private existingStatus: ReminderStatus = ReminderStatus.UPCOMING;
  private readonly advanceRows: number[][] = AppConstants.chunkNumbers([0, 1, 3, 7, 15], 3);
  private readonly budgetRows: number[][] = AppConstants.chunkNumbers([300, 500, 600, 800, 1000, 2000], 3);
  private readonly relationRows: string[][] = AppConstants.chunkStrings(AppConstants.RELATION_GROUPS, 4);

  datePickerController: CustomDialogController | null = new CustomDialogController({
    builder: LunarDatePickerDialog({
      dialogTitle: '选择事项日期',
      minYear: 2020,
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

  aboutToDisappear(): void {
    if (this.datePickerController !== null) {
      this.datePickerController.close();
      this.datePickerController = null;
    }
  }

  onBackPress(): boolean {
    return this.isAppLocked;
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  private pickDate(): void {
    this.pickerSeedDate = this.eventDate;
    this.pickerOpenTick += 1;
    if (this.datePickerController !== null) {
      this.datePickerController.open();
    }
  }

  @State deleting: boolean = false;

  private handleSave(): void {
    if (this.saving || this.deleting) {
      return;
    }
    const cleanTitle: string = this.title.trim();
    if (cleanTitle.length === 0) {
      UiHelper.showToast(this.getUIContext(), '请输入事项或提醒标题');
      return;
    }
    let parsedPlannedAmount: number = 0;
    const rawBudget: string = this.plannedAmountText.trim().replace(/,/g, '');
    if (rawBudget.length > 0) {
      const numericRegex: RegExp = /^\d+(?:\.\d+)?$/;
      const amt: number = numericRegex.test(rawBudget) ? Number.parseFloat(rawBudget) : NaN;
      const rounded: number = Number.isFinite(amt) ? Math.round(amt * 100) / 100 : -1;
      if (rounded < 0 || (amt > 0 && rounded < 0.01) || rounded >= 1000000000000) {
        UiHelper.showToast(this.getUIContext(), '请输入有效的预计礼金金额');
        return;
      }
      parsedPlannedAmount = rounded;
    }
    this.saving = true;
    const ev: ReminderEvent = new ReminderEvent();
    ev.id = this.editingId;
    ev.title = cleanTitle;
    ev.contactName = this.contactName.trim().length > 0 ? this.contactName.trim() : cleanTitle;
    ev.relationGroup = this.relationGroup;
    ev.category = this.category;
    ev.eventDate = this.eventDate;
    ev.plannedAmount = parsedPlannedAmount;
    ev.advanceDays = this.advanceDays;
    ev.systemReminderId = this.existingSystemReminderId;
    ev.status = this.existingStatus;
    ev.note = this.note.trim();
    ev.createdAt = this.existingCreatedAt;

    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    // 系统通知授权弹窗可能短暂触发 onBackground，防止已开启隐私锁时误锁屏
    AppStorage.setOrCreate('suppress_next_relock', true);
    AppStateService.getInstance().saveReminder(ev, context !== null ? context : undefined).then((saved: ReminderEvent) => {
      this.saving = false;
      AppStorage.setOrCreate('suppress_next_relock', false);
      const sysTip: string = saved.systemReminderId >= 0 ? '（已同步系统日历提醒）' : '（已加入应用人情日程）';
      UiHelper.showToast(this.getUIContext(), `提醒已保存${sysTip}`);
      UiHelper.back(this.getUIContext());
    }).catch(() => {
      this.saving = false;
      AppStorage.setOrCreate('suppress_next_relock', false);
      UiHelper.showToast(this.getUIContext(), '保存提醒失败，请重试');
    });
  }

  private handleDelete(): void {
    if (this.editingId.length === 0 || this.deleting || this.saving) {
      return;
    }
    UiHelper.showConfirmDialog(
      this.getUIContext(),
      '删除提醒',
      `确认删除「${this.title}」吗？`,
      '删除',
      ThemeColors.VERMILION,
      () => {
        if (this.deleting) {
          return;
        }
        this.deleting = true;
        AppStateService.getInstance().deleteReminder(this.editingId).then(() => {
          UiHelper.showToast(this.getUIContext(), '提醒已删除');
          UiHelper.back(this.getUIContext());
        }).catch(() => {
          this.deleting = false;
          UiHelper.showToast(this.getUIContext(), '删除提醒失败，请重试');
        });
      }
    );
  }

  build() {
    Stack() {
      Column() {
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

          Text(this.editingId.length > 0 ? '编辑人情提醒' : '新建人情提醒')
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

      Scroll() {
        Column({ space: 14 }) {
          // 标题与亲友
          Column({ space: 10 }) {
            Text('提醒标题')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            TextInput({ placeholder: '例如：朋友婚礼答谢宴、长辈白事吊唁、乔迁宴', text: this.title })
              .height(42)
              .maxLength(50)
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
              .maxLength(50)
              .fontSize(14)
              .backgroundColor(ThemeColors.PAPER_BG)
              .borderRadius(10)
              .padding({ left: 12, right: 12 })
              .onChange((v: string) => {
                this.contactName = v;
              })

            Column({ space: 8 }) {
              ForEach(this.relationRows, (row: string[], rIdx: number) => {
                Row({ space: 6 }) {
                  ForEach(row, (rel: string) => {
                    Text(rel)
                      .layoutWeight(1)
                      .constraintSize({ minHeight: 34 })
                      .padding({ left: 2, right: 2, top: 4, bottom: 4 })
                      .textAlign(TextAlign.Center)
                      .fontSize(12)
                      .minFontSize(10)
                      .maxFontSize(12)
                      .fontWeight(this.relationGroup === rel ? FontWeight.Bold : FontWeight.Normal)
                      .fontColor(this.relationGroup === rel ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                      .backgroundColor(this.relationGroup === rel ? this.palette().primary : ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .onClick(() => {
                        this.relationGroup = rel;
                      })
                  }, (rel: string): string => `rr_${rel}_${this.relationGroup === rel ? 1 : 0}_${this.themeId}`)

                  ForEach(AppConstants.buildSpacerIndices(row.length, 4), (spIdx: number) => {
                    Column()
                      .layoutWeight(1)
                      .height(34)
                  }, (spIdx: number): string => `rr_sp_${rIdx}_${spIdx}`)
                }
                .width('100%')
              }, (_row: string[], rIdx: number): string => `rr_row_${rIdx}_${this.relationGroup}_${this.themeId}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)

          // 事由分类（4 列自适应印章网格，涵盖红事、白事及日常探望）
          Column({ space: 10 }) {
            Text('事项事由')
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

          // 日期（公历+农历）与提前提醒天数
          Column({ space: 12 }) {
            Row() {
              Column({ space: 3 }) {
                Text('事项日期')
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
                .minFontSize(11)
                .maxFontSize(14)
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

            Divider().color(ThemeColors.DIVIDER)

            Column({ space: 8 }) {
              Text('提前提醒（上午 09:00 推送提醒）')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)

              Column({ space: 8 }) {
                ForEach(this.advanceRows, (row: number[], rIdx: number) => {
                  Row({ space: 8 }) {
                    ForEach(row, (d: number) => {
                      Text(d === 0 ? '当天' : `提前${d}天`)
                        .layoutWeight(1)
                        .constraintSize({ minHeight: 34 })
                        .padding({ left: 2, right: 2, top: 4, bottom: 4 })
                        .textAlign(TextAlign.Center)
                        .fontSize(12)
                        .minFontSize(10)
                        .maxFontSize(12)
                        .fontWeight(this.advanceDays === d ? FontWeight.Bold : FontWeight.Normal)
                        .fontColor(this.advanceDays === d ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                        .backgroundColor(this.advanceDays === d ? this.palette().primary : ThemeColors.PAPER_SURFACE)
                        .borderRadius(10)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .onClick(() => {
                          this.advanceDays = d;
                        })
                    }, (d: number): string => `adv_${d}_${this.advanceDays === d ? 1 : 0}_${this.themeId}`)

                    ForEach(AppConstants.buildSpacerIndices(row.length, 3), (spIdx: number) => {
                      Column()
                        .layoutWeight(1)
                        .height(34)
                    }, (spIdx: number): string => `adv_sp_${rIdx}_${spIdx}`)
                  }
                  .width('100%')
                }, (_row: number[], rIdx: number): string => `adv_row_${rIdx}_${this.advanceDays}_${this.themeId}`)
              }
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)

          // 礼金预算与备注
          Column({ space: 10 }) {
            Text('预计礼金预算（元）')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            TextInput({ placeholder: '如 800（选填）', text: this.plannedAmountText })
              .height(42)
              .maxLength(16)
              .type(InputType.NUMBER_DECIMAL)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .backgroundColor(ThemeColors.PAPER_BG)
              .borderRadius(10)
              .padding({ left: 12, right: 12 })
              .onChange((v: string) => {
                this.plannedAmountText = v;
              })

            Column({ space: 8 }) {
              ForEach(this.budgetRows, (row: number[], rIdx: number) => {
                Row({ space: 8 }) {
                  ForEach(row, (amt: number) => {
                    Text(`¥${amt}`)
                      .layoutWeight(1)
                      .constraintSize({ minHeight: 34 })
                      .padding({ left: 2, right: 2, top: 4, bottom: 4 })
                      .textAlign(TextAlign.Center)
                      .fontSize(12)
                      .minFontSize(10)
                      .maxFontSize(12)
                      .fontWeight(this.plannedAmountText === amt.toString() ? FontWeight.Bold : FontWeight.Normal)
                      .fontColor(this.plannedAmountText === amt.toString() ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                      .backgroundColor(this.plannedAmountText === amt.toString() ? this.palette().primary : ThemeColors.PAPER_SURFACE)
                      .borderRadius(10)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .onClick(() => {
                        this.plannedAmountText = amt.toString();
                      })
                  }, (amt: number): string => `bp_${amt}_${this.plannedAmountText === amt.toString() ? 1 : 0}_${this.themeId}`)
                }
                .width('100%')
              }, (_row: number[], rIdx: number): string => `bp_row_${rIdx}_${this.plannedAmountText}_${this.themeId}`)
            }
            .width('100%')

            TextArea({ placeholder: '备注（如地点、回礼参考金额、吊唁或备礼说明）', text: this.note })
              .height(80)
              .maxLength(300)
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
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)

          Button(this.saving ? '正在保存...' : '保存人情提醒')
            .width('100%')
            .height(48)
            .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.WHITE)
            .backgroundColor(this.palette().primary)
            .enabled(!this.saving && !this.deleting)
            .opacity((this.saving || this.deleting) ? 0.65 : 1)
            .borderRadius(14)
            .margin({ bottom: 28 })
            .onClick(() => {
              this.handleSave();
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
