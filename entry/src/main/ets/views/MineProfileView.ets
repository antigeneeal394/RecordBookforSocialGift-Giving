import { RepayStatus } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';
import { SealBadge } from '../components/SealBadge';
import { GiftRecord } from '../model/GiftRecord';
import { PrivacySettings } from '../model/SettingsModel';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  AppStateService
} from '../service/AppStateService';
import { PrivacyService } from '../service/PrivacyService';
import { DateUtil } from '../utils/DateUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * Tab 4：我的（账本资产概览、人情统计/礼簿/待还工具入口、隐私脱敏快捷开关与安全备份中心）
 */
@Component
export struct MineProfileView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshAll') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @Prop @Watch('refreshAll') refreshTick: number = 0;

  onSwitchTab: (tabIndex: number) => void = (_tabIndex: number): void => {};

  @State bookCount: number = 0;
  @State contactCount: number = 0;
  @State recordCount: number = 0;
  @State pendingRepayCount: number = 0;
  @State appLockEnabled: boolean = false;
  @State biometricEnabled: boolean = false;
  @State hasPin: boolean = false;
  @State lastSystemBackupAt: number = 0;
  @State currentYear: number = new Date().getFullYear();

  aboutToAppear(): void {
    this.refreshAll();
    PrivacyService.getInstance().reloadSettings().then(() => {
      this.refreshAll();
    });
  }

  refreshAll(): void {
    const app: AppStateService = AppStateService.getInstance();
    this.bookCount = app.getBooks().length;
    this.contactCount = app.getContacts().length;
    const records: GiftRecord[] = app.getRecords();
    this.recordCount = records.length;
    let pending: number = 0;
    for (let i: number = 0; i < records.length; i++) {
      if (records[i].repayStatus === RepayStatus.PENDING) {
        pending += 1;
      }
    }
    this.pendingRepayCount = pending;
    this.currentYear = new Date().getFullYear();

    const privacy: PrivacyService = PrivacyService.getInstance();
    const settings: PrivacySettings = privacy.getSettings();
    this.appLockEnabled = settings.appLockEnabled;
    this.biometricEnabled = settings.biometricEnabled;
    this.hasPin = privacy.hasPinConfigured();
    this.lastSystemBackupAt = settings.lastSystemBackupAt;
  }

  private getLockSummaryText(): string {
    if (this.appLockEnabled && this.hasPin) {
      if (this.biometricEnabled) {
        return '已开启 · 4 位密码锁 + 生物识别';
      }
      return '已开启 · 4 位数字隐私密码';
    }
    return '未开启 · 支持 4 位密码与人脸/指纹解锁';
  }

  private getCloudBackupSummaryText(): string {
    if (this.lastSystemBackupAt > 0) {
      return `最近系统备份：${DateUtil.formatTimestamp(this.lastSystemBackupAt)}`;
    }
    return '已接入系统云备份与华为手机克隆，零服务器零费用';
  }

  build() {
    Column() {
      // 顶栏
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text('我的')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.INK_PRIMARY)
            .maxLines(1)
          Text('统计分析、礼簿管理与隐私备份中心')
            .fontSize(12)
            .fontColor(ThemeColors.INK_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })

      Scroll() {
        Column({ space: 14 }) {
          // 顶部朱砂典雅身份与账本资产卡（4 项数据各自独立点击，零嵌套冲突）
          Column({ space: 14 }) {
            Row({ space: 12 }) {
              SealBadge({
                sealText: '礼',
                accentColor: '#FCE9C2',
                badgeSize: 42,
                filled: false
              })

              Column({ space: 3 }) {
                Text('礼记 · 人情簿')
                  .fontSize(17)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.WHITE)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text('红白往来有据可查 · 本机离线安全存储')
                  .fontSize(12)
                  .fontColor('#FCE9C2')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Row() {
              Column({ space: 3 }) {
                Text(`${this.bookCount}`)
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.WHITE)
                  .maxLines(1)
                Text('收礼礼簿')
                  .fontSize(11)
                  .fontColor(ThemeColors.WHITE_ALPHA_85)
                  .maxLines(1)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Center)
              .onClick(() => {
                UiHelper.pushUrl(this.getUIContext(), 'pages/GiftBookListPage');
              })

              Column().width(1).height(26).backgroundColor(ThemeColors.WHITE_ALPHA_20)

              Column({ space: 3 }) {
                Text(`${this.contactCount}`)
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.WHITE)
                  .maxLines(1)
                Text('亲友档案')
                  .fontSize(11)
                  .fontColor(ThemeColors.WHITE_ALPHA_85)
                  .maxLines(1)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Center)
              .onClick(() => {
                this.onSwitchTab(1);
              })

              Column().width(1).height(26).backgroundColor(ThemeColors.WHITE_ALPHA_20)

              Column({ space: 3 }) {
                Text(`${this.recordCount}`)
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.WHITE)
                  .maxLines(1)
                Text('礼金明细')
                  .fontSize(11)
                  .fontColor(ThemeColors.WHITE_ALPHA_85)
                  .maxLines(1)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Center)
              .onClick(() => {
                UiHelper.pushUrl(this.getUIContext(), 'pages/AnalyticsPage');
              })

              Column().width(1).height(26).backgroundColor(ThemeColors.WHITE_ALPHA_20)

              Column({ space: 3 }) {
                Text(`${this.pendingRepayCount}`)
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FCE9C2')
                  .maxLines(1)
                Text('待还人情')
                  .fontSize(11)
                  .fontColor('#FCE9C2')
                  .maxLines(1)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Center)
              .onClick(() => {
                UiHelper.pushUrl(this.getUIContext(), 'pages/PendingRepayPage');
              })
            }
            .width('100%')
            .padding({ top: 10 })
            .border({ width: { top: 1 }, color: ThemeColors.WHITE_ALPHA_20 })
            .alignItems(VerticalAlign.Center)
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
          .border({ width: 1, color: '#55D8B168' })
          .shadow({ radius: 12, color: '#248C1B18', offsetY: 5 })

          // 模块 1：账本与统计工具
          Column() {
            Text('账本与统计')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)
              .padding({ top: 14, bottom: 6 })

            Row({ space: 12 }) {
              SealBadge({
                sealText: '计',
                accentColor: ThemeColors.VERMILION,
                badgeSize: 34,
                filled: false
              })

              Column({ space: 2 }) {
                Text('人情统计看板')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('年度收支趋势、事由圆环占比、亲友往来排行')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text(`${this.currentYear}年 >`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.VERMILION)
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/AnalyticsPage');
            })

            Divider().color(ThemeColors.DIVIDER)

            Row({ space: 12 }) {
              SealBadge({
                sealText: '簿',
                accentColor: ThemeColors.GOLD_DARK,
                badgeSize: 34,
                filled: false
              })

              Column({ space: 2 }) {
                Text('收礼礼簿管理')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('统一管理婚礼、满月、乔迁、奠仪等专场礼簿')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text(`${this.bookCount} 本 >`)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.GOLD_DARK)
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/GiftBookListPage');
            })

            Divider().color(ThemeColors.DIVIDER)

            Row({ space: 12 }) {
              SealBadge({
                sealText: '还',
                accentColor: ThemeColors.AMBER,
                badgeSize: 34,
                filled: false
              })

              Column({ space: 2 }) {
                Text('待还人情清单')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('按事由与金额筛选排序，还礼后一键核销')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text(this.pendingRepayCount > 0 ? `${this.pendingRepayCount} 笔 >` : '查看 >')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.pendingRepayCount > 0 ? ThemeColors.AMBER : ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 12, bottom: 14 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/PendingRepayPage');
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 模块 2：隐私与访问安全（高频脱敏开关直接就手，深度配置进入安全备份中心）
          Column() {
            Text('隐私与安全')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)
              .padding({ top: 14, bottom: 6 })

            Row({ space: 12 }) {
              SealBadge({
                sealText: '隐',
                accentColor: ThemeColors.SLATE,
                badgeSize: 34,
                filled: false
              })

              Column({ space: 2 }) {
                Text('金额隐私脱敏')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('隐藏具体礼金数值，适合公开场合翻阅')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.amountMasked })
                .selectedColor(ThemeColors.VERMILION)
                .onChange((isOn: boolean) => {
                  if (isOn !== this.amountMasked) {
                    AppStateService.getInstance().setAmountMasked(isOn).then(() => {
                      UiHelper.showToast(this.getUIContext(), isOn ? '已开启金额隐私脱敏' : '已恢复显示具体金额');
                    });
                  }
                })
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .alignItems(VerticalAlign.Center)

            Divider().color(ThemeColors.DIVIDER)

            Row({ space: 12 }) {
              SealBadge({
                sealText: '锁',
                accentColor: ThemeColors.VERMILION,
                badgeSize: 34,
                filled: false
              })

              Column({ space: 2 }) {
                Text('密码锁与生物识别')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text(this.getLockSummaryText())
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text(this.appLockEnabled && this.hasPin ? '已开启 >' : '去设置 >')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.appLockEnabled && this.hasPin ? ThemeColors.JADE : ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 12, bottom: 14 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/BackupPrivacyPage');
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 模块 3：数据同步与离线备份
          Column() {
            Text('数据备份与迁移')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)
              .padding({ top: 14, bottom: 6 })

            Row({ space: 12 }) {
              SealBadge({
                sealText: '云',
                accentColor: ThemeColors.JADE,
                badgeSize: 34,
                filled: false
              })

              Column({ space: 2 }) {
                Text('鸿蒙云备份与手机克隆')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text(this.getCloudBackupSummaryText())
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('已接入 >')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.JADE)
            }
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/BackupPrivacyPage');
            })

            Divider().color(ThemeColors.DIVIDER)

            Row({ space: 12 }) {
              SealBadge({
                sealText: '档',
                accentColor: ThemeColors.GOLD_DARK,
                badgeSize: 34,
                filled: false
              })

              Column({ space: 2 }) {
                Text('JSON / CSV 离线导入导出')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('全量归档恢复、导出 Excel/WPS 表格与数据重置')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('管理 >')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.INK_SECONDARY)
            }
            .width('100%')
            .padding({ top: 12, bottom: 14 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/BackupPrivacyPage');
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 鸿蒙桌面服务卡片提示条
          Row({ space: 12 }) {
            SealBadge({
              sealText: '卡',
              accentColor: ThemeColors.GOLD_DARK,
              badgeSize: 36,
              filled: false
            })

            Column({ space: 2 }) {
              Text('鸿蒙桌面服务卡片已就绪')
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
              Text('长按桌面图标添加 2×2 / 2×4「礼记·人情概览」卡片，实时查看本年收支与近期日程倒计时')
                .fontSize(11)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(17)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(ThemeColors.GOLD_SOFT)
          .borderRadius(14)
          .border({ width: 1, color: '#E8D5AE' })

          // 底部版本注脚
          Column({ space: 2 }) {
            Text('礼记 · 人情簿 · HarmonyOS NEXT 本地离线版')
              .fontSize(11)
              .fontColor(ThemeColors.INK_MUTED)
            Text('全部数据仅存于本机与您的系统云备份，零第三方服务器')
              .fontSize(11)
              .fontColor(ThemeColors.INK_MUTED)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding({ top: 4, bottom: 44 })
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
