import { AppConstants, CategoryOption, GiftDirection, ReminderStatus, RepayStatus } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { EmptyStateView } from '../components/EmptyStateView';
import { PrivacyMaskText } from '../components/PrivacyMaskText';
import { SealBadge } from '../components/SealBadge';
import { GiftRecord } from '../model/GiftRecord';
import { ReminderEvent } from '../model/ReminderEvent';
import { GiftBookListParams, RecordEditorParams, ReminderEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  AppStateService
} from '../service/AppStateService';
import { APP_STORAGE_APP_LOCK_ENABLED } from '../service/PrivacyService';
import { DateUtil, LunarInfo } from '../utils/DateUtil';
import { FormatUtil } from '../utils/FormatUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * Tab 4：人情提醒、喜事待办日历、待还礼清单与隐私/备份中心
 */
@Component
export struct CalendarProfileView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @StorageProp(APP_STORAGE_APP_LOCK_ENABLED) appLockOn: boolean = false;

  @State upcomingReminders: ReminderEvent[] = [];
  @State completedReminders: ReminderEvent[] = [];
  @State pendingRepayRecords: GiftRecord[] = [];
  @State showCompleted: boolean = false;
  @State todaySolar: string = '';
  @State todayLunar: LunarInfo = new LunarInfo();

  aboutToAppear(): void {
    this.todaySolar = DateUtil.toDisplayDate(DateUtil.todayStr());
    this.todayLunar = DateUtil.solarToLunar(DateUtil.todayStr());
    this.refreshData();
  }

  refreshData(): void {
    const service: AppStateService = AppStateService.getInstance();
    const allReminders: ReminderEvent[] = service.getReminders();
    const upcoming: ReminderEvent[] = [];
    const done: ReminderEvent[] = [];
    for (let i: number = 0; i < allReminders.length; i++) {
      if (allReminders[i].status === ReminderStatus.UPCOMING) {
        upcoming.push(allReminders[i]);
      } else {
        done.push(allReminders[i]);
      }
    }
    this.upcomingReminders = upcoming;
    this.completedReminders = done;

    const allRecords: GiftRecord[] = service.getRecords();
    const pending: GiftRecord[] = [];
    for (let i: number = 0; i < allRecords.length; i++) {
      if (allRecords[i].repayStatus === RepayStatus.PENDING) {
        pending.push(allRecords[i]);
      }
    }
    this.pendingRepayRecords = pending;
  }

  private openReminderEditor(reminderId?: string): void {
    const params: ReminderEditorParams = { reminderId: reminderId };
    UiHelper.pushUrl(this.getUIContext(), 'pages/ReminderEditorPage', params);
  }

  private handleConvertToRecord(item: ReminderEvent): void {
    AppStateService.getInstance().convertReminderToRecord(item.id).then((saved: GiftRecord | null) => {
      if (saved !== null) {
        const amtText: string = FormatUtil.formatAmount(saved.amount, this.amountMasked);
        UiHelper.showToast(this.getUIContext(), `已转为随礼记录（${amtText}）并标记完成`);
      }
    });
  }

  private handleMarkDone(item: ReminderEvent): void {
    AppStateService.getInstance().markReminderDone(item.id).then(() => {
      UiHelper.showToast(this.getUIContext(), '已标记为完成');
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

  private handleMarkRepaid(rec: GiftRecord): void {
    AppStateService.getInstance().toggleRepayStatus(rec.id).then(() => {
      UiHelper.showToast(this.getUIContext(), `已将「${rec.contactName}」标记为已还礼`);
    });
  }

  private getCategoryOpt(cat: string): CategoryOption {
    return AppConstants.getCategoryOption(cat);
  }

  build() {
    Column() {
      // 顶栏
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text('喜事日程与设置')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.INK_PRIMARY)
            .maxLines(1)
          Text('重要日子不遗漏，人情往来更体面')
            .fontSize(12)
            .fontColor(ThemeColors.INK_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button('+ 新建提醒')
          .height(34)
          .padding({ left: 14, right: 14 })
          .fontSize(13)
          .fontColor(ThemeColors.WHITE)
          .backgroundColor(ThemeColors.VERMILION)
          .borderRadius(17)
          .onClick(() => {
            this.openReminderEditor(undefined);
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })

      Scroll() {
        Column({ space: 16 }) {
          // 今日农历黄历感卡片
          Row({ space: 14 }) {
            SealBadge({
              sealText: this.todayLunar.zodiac.length > 0 ? this.todayLunar.zodiac : '吉',
              accentColor: '#FCE9C2',
              badgeSize: 50,
              filled: false
            })

            Column({ space: 4 }) {
              Text(this.todaySolar)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.WHITE)
              Text(`农历 ${this.todayLunar.fullText}`)
                .fontSize(13)
                .fontColor('#FCE9C2')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(`待赴喜事 ${this.upcomingReminders.length} 件 · 待还人情 ${this.pendingRepayRecords.length} 笔`)
                .fontSize(11)
                .fontColor(ThemeColors.WHITE_ALPHA_85)
                .maxLines(1)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(16)
          .borderRadius(16)
          .linearGradient({
            angle: 135,
            colors: [
              [ThemeColors.VERMILION, 0.0],
              [ThemeColors.VERMILION_DARK, 1.0]
            ]
          })

          // 即将到来的喜事提醒
          Column({ space: 10 }) {
            Row() {
              Row({ space: 6 }) {
                Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.VERMILION)
                Text('即将到来的喜事提醒')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
              }
              Blank()
              if (this.completedReminders.length > 0) {
                Text(this.showCompleted ? '隐藏已完成' : `已完成(${this.completedReminders.length})`)
                  .fontSize(12)
                  .fontColor(ThemeColors.VERMILION)
                  .padding({ left: 8, top: 6, bottom: 6 })
                  .onClick(() => {
                    this.showCompleted = !this.showCompleted;
                  })
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            if (this.upcomingReminders.length === 0) {
              EmptyStateView({
                sealChar: '吉',
                title: '近期暂无待办喜事',
                subtitle: '添加亲友婚礼、满月、乔迁或寿宴日期，系统将提前提醒您备礼',
                actionLabel: '添加喜事提醒',
                onAction: (): void => {
                  this.openReminderEditor(undefined);
                }
              })
            } else {
              Column({ space: 10 }) {
                ForEach(this.upcomingReminders, (item: ReminderEvent) => {
                  Column({ space: 10 }) {
                    // 顶部喜事内容区（独立点击进入编辑，与底部操作栏零嵌套冲突）
                    Row({ space: 12 }) {
                      SealBadge({
                        sealText: this.getCategoryOpt(item.category).sealChar,
                        accentColor: this.getCategoryOpt(item.category).color,
                        badgeSize: 42,
                        filled: false
                      })

                      Column({ space: 4 }) {
                        Row({ space: 6 }) {
                          Text(item.title)
                            .fontSize(15)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(ThemeColors.INK_PRIMARY)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .layoutWeight(1)

                          Text(DateUtil.formatCountdownLabel(DateUtil.daysFromToday(item.eventDate)))
                            .fontSize(11)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(DateUtil.daysFromToday(item.eventDate) <= 3
                              ? ThemeColors.WHITE : ThemeColors.VERMILION)
                            .backgroundColor(DateUtil.daysFromToday(item.eventDate) <= 3
                              ? ThemeColors.VERMILION : ThemeColors.VERMILION_SOFT)
                            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                            .borderRadius(10)
                            .maxLines(1)
                        }
                        .width('100%')
                        .alignItems(VerticalAlign.Center)

                        Text(`${item.eventDate} · 农历${item.lunarDate} · 提前${item.advanceDays}天提醒`)
                          .fontSize(12)
                          .fontColor(ThemeColors.INK_MUTED)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })

                        if (item.note.length > 0) {
                          Text(item.note)
                            .fontSize(12)
                            .fontColor(ThemeColors.INK_SECONDARY)
                            .maxLines(2)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                        }
                      }
                      .layoutWeight(1)
                      .alignItems(HorizontalAlign.Start)
                    }
                    .width('100%')
                    .onClick(() => {
                      this.openReminderEditor(item.id);
                    })

                    // 底部独立操作栏（兄弟节点，互不误触）
                    Row({ space: 8 }) {
                      Row({ space: 4 }) {
                        if (item.plannedAmount > 0) {
                          Text('预算')
                            .fontSize(12)
                            .fontColor(ThemeColors.INK_MUTED)
                          PrivacyMaskText({
                            amount: item.plannedAmount,
                            mode: 'plain',
                            textFontSize: 13,
                            textColor: ThemeColors.GOLD_DARK,
                            textFontWeight: FontWeight.Bold
                          })
                        }
                      }
                      .layoutWeight(1)
                      .height(32)
                      .alignItems(VerticalAlign.Center)
                      .onClick(() => {
                        this.openReminderEditor(item.id);
                      })

                      Button('标记已办')
                        .height(32)
                        .padding({ left: 10, right: 10 })
                        .fontSize(12)
                        .fontColor(ThemeColors.INK_SECONDARY)
                        .backgroundColor(ThemeColors.PAPER_SURFACE)
                        .borderRadius(16)
                        .onClick(() => {
                          this.handleMarkDone(item);
                        })

                      Button('一键转记账')
                        .height(32)
                        .padding({ left: 12, right: 12 })
                        .fontSize(12)
                        .fontColor(ThemeColors.WHITE)
                        .backgroundColor(ThemeColors.VERMILION)
                        .borderRadius(16)
                        .onClick(() => {
                          this.handleConvertToRecord(item);
                        })
                    }
                    .width('100%')
                    .padding({ top: 8 })
                    .border({ width: { top: 1 }, color: ThemeColors.DIVIDER })
                    .alignItems(VerticalAlign.Center)
                  }
                  .width('100%')
                  .padding(14)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .borderRadius(14)
                  .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                }, (item: ReminderEvent): string => `${item.id}_${item.updatedAt}`)
              }
              .width('100%')
            }

            if (this.showCompleted && this.completedReminders.length > 0) {
              Column({ space: 8 }) {
                ForEach(this.completedReminders, (doneItem: ReminderEvent) => {
                  Row({ space: 10 }) {
                    Text('已办')
                      .fontSize(11)
                      .fontColor(ThemeColors.JADE)
                      .backgroundColor(ThemeColors.JADE_SOFT)
                      .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                      .borderRadius(6)
                    Text(doneItem.title)
                      .fontSize(14)
                      .fontColor(ThemeColors.INK_MUTED)
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(doneItem.eventDate)
                      .fontSize(12)
                      .fontColor(ThemeColors.INK_MUTED)
                  }
                  .width('100%')
                  .padding(12)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .borderRadius(12)
                  .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                  .onClick(() => {
                    this.openReminderEditor(doneItem.id);
                  })
                }, (doneItem: ReminderEvent): string => `done_${doneItem.id}`)
              }
              .width('100%')
            }
          }
          .width('100%')

          // 待还人情备忘清单
          if (this.pendingRepayRecords.length > 0) {
            Column({ space: 10 }) {
              Row() {
                Row({ space: 6 }) {
                  Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.AMBER)
                  Text('待还人情备忘')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColors.INK_PRIMARY)
                }
                Blank()
                Text(`${this.pendingRepayRecords.length} 笔待回礼`)
                  .fontSize(12)
                  .fontColor(ThemeColors.AMBER)
              }
              .width('100%')

              Column({ space: 8 }) {
                ForEach(this.pendingRepayRecords, (rec: GiftRecord) => {
                  Row({ space: 8 }) {
                    Column({ space: 3 }) {
                      Row({ space: 6 }) {
                        Text(rec.contactName)
                          .fontSize(15)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(ThemeColors.INK_PRIMARY)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .constraintSize({ maxWidth: 100 })
                        PrivacyMaskText({
                          amount: rec.amount,
                          mode: 'plain',
                          textFontSize: 13,
                          textColor: ThemeColors.VERMILION,
                          textFontWeight: FontWeight.Bold
                        })
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Center)

                      Text(`${rec.category} · ${rec.eventDate}`)
                        .fontSize(11)
                        .fontColor(ThemeColors.INK_MUTED)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)
                    .onClick(() => {
                      const params: RecordEditorParams = { recordId: rec.id };
                      UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
                    })

                    Button('已还')
                      .height(32)
                      .padding({ left: 10, right: 10 })
                      .fontSize(12)
                      .fontColor(ThemeColors.JADE)
                      .backgroundColor(ThemeColors.JADE_SOFT)
                      .borderRadius(16)
                      .onClick(() => {
                        this.handleMarkRepaid(rec);
                      })

                    Button('去回礼')
                      .height(32)
                      .padding({ left: 10, right: 10 })
                      .fontSize(12)
                      .fontColor(ThemeColors.WHITE)
                      .backgroundColor(ThemeColors.AMBER)
                      .borderRadius(16)
                      .onClick(() => {
                        this.handleQuickRepay(rec);
                      })
                  }
                  .width('100%')
                  .padding(12)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .borderRadius(12)
                  .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                  .alignItems(VerticalAlign.Center)
                }, (rec: GiftRecord): string => `pend_${rec.id}_${rec.updatedAt}`)
              }
              .width('100%')
            }
            .width('100%')
          }

          // 隐私保护与账本工具面板
          Column({ space: 2 }) {
            Row() {
              Column({ space: 2 }) {
                Text('金额脱敏显示')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text('开启后首页、统计与桌面卡片均隐藏具体礼金数额')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
              }
              .layoutWeight(1)
              .padding({ right: 8 })
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.amountMasked })
                .selectedColor(ThemeColors.VERMILION)
                .onChange((isOn: boolean) => {
                  AppStateService.getInstance().setAmountMasked(isOn);
                })
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })

            Divider().color(ThemeColors.DIVIDER)

            Row() {
              Column({ space: 2 }) {
                Text('隐私锁、生物识别与数据备份')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text(`密码锁：${this.appLockOn ? '已开启' : '未开启'} · 支持手机克隆、系统云备份与 JSON/CSV`)
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
              }
              .layoutWeight(1)
              .padding({ right: 8 })
              .alignItems(HorizontalAlign.Start)

              Text('进入 >')
                .fontSize(13)
                .fontColor(ThemeColors.VERMILION)
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/BackupPrivacyPage');
            })

            Divider().color(ThemeColors.DIVIDER)

            Row() {
              Column({ space: 2 }) {
                Text('礼簿管理')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text('新建、归档或查看婚礼/满月/乔迁专题收礼礼簿')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
              }
              .layoutWeight(1)
              .padding({ right: 8 })
              .alignItems(HorizontalAlign.Start)

              Text('查看 >')
                .fontSize(13)
                .fontColor(ThemeColors.GOLD_DARK)
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .onClick(() => {
              const params: GiftBookListParams = { autoCreate: false };
              UiHelper.pushUrl(this.getUIContext(), 'pages/GiftBookListPage', params);
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 4, bottom: 4 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })

          // 鸿蒙桌面服务卡片提示卡
          Row({ space: 12 }) {
            SealBadge({
              sealText: '卡',
              accentColor: ThemeColors.GOLD_DARK,
              badgeSize: 38,
              filled: false
            })
            Column({ space: 3 }) {
              Text('鸿蒙桌面服务卡片已就绪')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
              Text('长按桌面图标 → 服务卡片，添加 2×2 或 2×4「礼记·人情概览」卡片，实时查看本年收支与近期喜事倒计时。')
                .fontSize(12)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(18)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(ThemeColors.GOLD_SOFT)
          .borderRadius(14)
          .border({ width: 1, color: '#E8D5AE' })
          .margin({ bottom: 38 })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColors.PAPER_BG)
  }
}
