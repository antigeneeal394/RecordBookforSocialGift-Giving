import { ThemeColors } from '../constants/ThemeConstants';
import { SealBadge } from '../components/SealBadge';
import { LatestBackupInfo, PrivacySettings } from '../model/SettingsModel';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  AppStateService
} from '../service/AppStateService';
import { PrivacyService } from '../service/PrivacyService';
import { DateUtil } from '../utils/DateUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * Tab 4：我的（去重精简后的最新备份状态、隐私安全与桌面服务卡片中心）
 */
@Component
export struct MineProfileView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshAll') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @Prop @Watch('refreshAll') refreshTick: number = 0;

  @State appLockEnabled: boolean = false;
  @State biometricEnabled: boolean = false;
  @State hasPin: boolean = false;
  @State latestBackup: LatestBackupInfo = new LatestBackupInfo();

  aboutToAppear(): void {
    this.refreshAll();
    PrivacyService.getInstance().reloadSettings().then(() => {
      this.refreshAll();
    });
  }

  refreshAll(): void {
    const privacy: PrivacyService = PrivacyService.getInstance();
    const settings: PrivacySettings = privacy.getSettings();
    this.appLockEnabled = settings.appLockEnabled;
    this.biometricEnabled = settings.biometricEnabled;
    this.hasPin = privacy.hasPinConfigured();
    this.latestBackup = LatestBackupInfo.resolve(settings);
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
          Text('数据备份、隐私安全与桌面服务卡片')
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
          // 顶部典雅品牌标识卡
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
          .alignItems(VerticalAlign.Center)

          // 模块 1：数据备份与同步（突出展示最新一次备份日期与备份方式，单入口零重复）
          Column({ space: 12 }) {
            Row() {
              Text('数据备份与同步')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
              Blank()
              Text(this.latestBackup.hasBackup ? '已保护' : '待备份')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.latestBackup.hasBackup ? ThemeColors.JADE : ThemeColors.AMBER)
                .backgroundColor(this.latestBackup.hasBackup ? ThemeColors.JADE_SOFT : ThemeColors.AMBER_SOFT)
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                .borderRadius(999)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            // 最新一次备份日期展示条
            Row({ space: 10 }) {
              SealBadge({
                sealText: '备',
                accentColor: this.latestBackup.hasBackup ? ThemeColors.JADE : ThemeColors.AMBER,
                badgeSize: 36,
                filled: false
              })

              Column({ space: 2 }) {
                Text('最新备份日期')
                  .fontSize(11)
                  .fontColor(ThemeColors.INK_MUTED)
                Text(this.latestBackup.hasBackup
                  ? DateUtil.formatTimestamp(this.latestBackup.timestamp)
                  : '尚未备份')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.latestBackup.hasBackup ? ThemeColors.JADE_DARK : ThemeColors.AMBER)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(this.latestBackup.hasBackup
                  ? `方式：${this.latestBackup.channelLabel}`
                  : '建议开启鸿蒙系统云备份或手动导出 JSON')
                  .fontSize(11)
                  .fontColor(ThemeColors.INK_SECONDARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('去备份 >')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.JADE)
            }
            .width('100%')
            .padding(12)
            .backgroundColor(this.latestBackup.hasBackup ? ThemeColors.JADE_SOFT : ThemeColors.PAPER_SURFACE)
            .borderRadius(12)
            .border({ width: 1, color: this.latestBackup.hasBackup ? ThemeColors.JADE_BORDER : ThemeColors.PAPER_BORDER })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/BackupPrivacyPage');
            })

            Row({ space: 6 }) {
              Text('鸿蒙系统云备份')
                .fontSize(11)
                .fontColor(ThemeColors.JADE_DARK)
                .backgroundColor(ThemeColors.JADE_SOFT)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(8)
              Text('手机克隆换机')
                .fontSize(11)
                .fontColor(ThemeColors.INK_SECONDARY)
                .backgroundColor(ThemeColors.PAPER_SURFACE)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(8)
              Text('JSON / CSV')
                .fontSize(11)
                .fontColor(ThemeColors.GOLD_DARK)
                .backgroundColor(ThemeColors.GOLD_SOFT)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(8)
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 模块 2：隐私与安全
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

          // 鸿蒙桌面服务卡片提示条（全应用唯一一处，避免重复）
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
