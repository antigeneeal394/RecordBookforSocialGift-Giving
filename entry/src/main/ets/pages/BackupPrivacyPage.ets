import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { RdbHelper } from '../database/RdbHelper';
import { LatestBackupInfo, PrivacySettings } from '../model/SettingsModel';
import {
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_DATA_VERSION,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { PrivacyService } from '../service/PrivacyService';
import { DateUtil } from '../utils/DateUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * 华为云备份与手机克隆专页（展示系统备份/恢复记录、最新备份时间、升级保护快照状态与系统操作指引）
 * 隐私开关与手动 JSON/CSV 备份恢复已扁平化直达「我的」页，避免双处重复维护
 */
@Entry
@Component
struct BackupPrivacyPage {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshState') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;

  @State lastSystemBackupAt: number = 0;
  @State lastSystemRestoreAt: number = 0;
  @State latestBackup: LatestBackupInfo = new LatestBackupInfo();
  @State dbSchemaVersion: number = 1;
  @State hasAutoSnapshot: boolean = false;
  @State bookCount: number = 0;
  @State recordCount: number = 0;

  aboutToAppear(): void {
    this.refreshState();
    PrivacyService.getInstance().reloadSettings().then(() => {
      this.refreshState();
    }).catch(() => {
      // 保留当前缓存设置
    });
  }

  onBackPress(): boolean {
    return this.isAppLocked;
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  refreshState(): void {
    const app: AppStateService = AppStateService.getInstance();
    this.bookCount = app.getBooks().length;
    this.recordCount = app.getRecords().length;
    this.hasAutoSnapshot = app.hasLocalSafetySnapshot();
    const schemaVer: number = RdbHelper.getInstance().getSchemaVersion();
    this.dbSchemaVersion = schemaVer > 0 ? schemaVer : 1;

    const privacy: PrivacyService = PrivacyService.getInstance();
    const settings: PrivacySettings = privacy.getSettings();
    this.lastSystemBackupAt = settings.lastSystemBackupAt;
    this.lastSystemRestoreAt = settings.lastSystemRestoreAt;
    this.latestBackup = LatestBackupInfo.resolve(settings);
  }

  private handleRefreshSystemBackupStatus(): void {
    PrivacyService.getInstance().reloadSettings().then(() => {
      this.refreshState();
      UiHelper.showToast(this.getUIContext(), '已刷新系统备份状态');
    }).catch(() => {
      UiHelper.showToast(this.getUIContext(), '刷新系统备份状态失败，请重试');
    });
  }

  build() {
    Stack() {
      Column() {
      // 顶栏
      Row() {
        Row() {
          Text('< 返回')
            .width(64)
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

          Text('华为云备份与手机克隆')
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontSize(17)
            .minFontSize(13)
            .maxFontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.INK_PRIMARY)

          Row()
            .width(64)
            .height(44)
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
          // 最新一次备份日期总览卡
          Row({ space: 10 }) {
            Column({ space: 3 }) {
              Text('最新一次备份')
                .fontSize(12)
                .fontColor(ThemeColors.INK_MUTED)
              Text(this.latestBackup.hasBackup
                ? DateUtil.formatTimestamp(this.latestBackup.timestamp)
                : '尚未备份')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.latestBackup.hasBackup ? ThemeColors.JADE_DARK : ThemeColors.AMBER)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.latestBackup.hasBackup
                ? `备份方式：${this.latestBackup.channelLabel}`
                : '建议开启系统云备份或在「我的」页导出 JSON 备份')
                .fontSize(12)
                .fontColor(ThemeColors.INK_SECONDARY)
                .maxLines(2)
                .lineHeight(17)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Text(this.latestBackup.hasBackup ? '已保护' : '待备份')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.latestBackup.hasBackup ? ThemeColors.JADE : ThemeColors.AMBER)
              .backgroundColor(this.latestBackup.hasBackup ? ThemeColors.JADE_SOFT : ThemeColors.AMBER_SOFT)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(999)
              .maxLines(1)
              .flexShrink(0)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: this.latestBackup.hasBackup ? ThemeColors.JADE_BORDER : ThemeColors.PAPER_BORDER })
          .borderRadius(14)
          .alignItems(VerticalAlign.Center)

          // 鸿蒙原生系统备份与手机克隆状态卡
          Column({ space: 12 }) {
            Row() {
              Text('鸿蒙原生云备份框架')
                .layoutWeight(1)
                .padding({ right: 8 })
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              Text('已接入')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.JADE)
                .backgroundColor(ThemeColors.JADE_SOFT)
                .borderRadius(999)
                .padding({ left: 10, right: 10, top: 3, bottom: 3 })
                .maxLines(1)
                .flexShrink(0)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text('无需服务器与额外费用，依托鸿蒙原生 BackupExtensionAbility 自动保护全部礼簿、亲友档案、礼金明细、日程提醒与隐私密码。')
              .fontSize(12)
              .fontColor(ThemeColors.INK_MUTED)
              .lineHeight(18)

            Column({ space: 6 }) {
              Row({ space: 8 }) {
                Text('当前账本规模')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_SECONDARY)
                  .maxLines(1)
                  .flexShrink(0)
                Blank()
                Text(`${this.bookCount} 本礼簿 · ${this.recordCount} 笔往来`)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .textAlign(TextAlign.End)
                  .flexShrink(1)
              }
              .width('100%')

              Row({ space: 8 }) {
                Text('本地升级保护')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_SECONDARY)
                  .maxLines(1)
                  .flexShrink(0)
                Blank()
                Text(this.hasAutoSnapshot ? `数据库 v${this.dbSchemaVersion} · 快照已就绪` : `数据库 v${this.dbSchemaVersion} · 迁移保护已启用`)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.JADE_DARK)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .textAlign(TextAlign.End)
                  .flexShrink(1)
              }
              .width('100%')

              if (this.lastSystemBackupAt > 0) {
                Row({ space: 8 }) {
                  Text('最近系统备份')
                    .fontSize(12)
                    .fontColor(ThemeColors.INK_SECONDARY)
                    .maxLines(1)
                    .flexShrink(0)
                  Blank()
                  Text(DateUtil.formatTimestamp(this.lastSystemBackupAt))
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.JADE)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .flexShrink(1)
                }
                .width('100%')
              }

              if (this.lastSystemRestoreAt > 0) {
                Row({ space: 8 }) {
                  Text('最近系统恢复')
                    .fontSize(12)
                    .fontColor(ThemeColors.INK_SECONDARY)
                    .maxLines(1)
                    .flexShrink(0)
                  Blank()
                  Text(DateUtil.formatTimestamp(this.lastSystemRestoreAt))
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.GOLD_DARK)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .flexShrink(1)
                }
                .width('100%')
              }

              if (this.lastSystemBackupAt === 0 && this.lastSystemRestoreAt === 0) {
                Text('等待系统首次备份（开启系统云备份或使用手机克隆后将自动触发并记录时间）')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .lineHeight(17)
                  .margin({ top: 2 })
              }
            }
            .width('100%')
            .padding(12)
            .backgroundColor(ThemeColors.PAPER_SURFACE)
            .borderRadius(12)
            .alignItems(HorizontalAlign.Start)

            Button('刷新系统备份状态')
              .width('100%')
              .height(40)
              .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColors.WHITE)
              .backgroundColor(this.palette().primary)
              .borderRadius(10)
              .onClick(() => {
                this.handleRefreshSystemBackupStatus();
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)

          // 系统开启指引与换机说明卡
          Column({ space: 10 }) {
            Text('开启方式与安全说明')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            Column({ space: 3 }) {
              Text('1. 开启系统整机云备份')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.INK_PRIMARY)
              Text('前往系统「设置 → 华为账号 → 云空间 → 云备份」，开启后系统会在设备充电并连接 WLAN 时自动加密备份本应用全部数据。')
                .fontSize(12)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(18)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            Divider().color(ThemeColors.DIVIDER)

            Column({ space: 3 }) {
              Text('2. 华为手机克隆无损换机')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.INK_PRIMARY)
              Text('换机时通过「手机克隆」迁移《礼记·人情簿》，新机恢复阶段会自动执行跨版本表结构迁移、双通道自愈校验，并自动清理旧机失效卡片与提醒绑定。')
                .fontSize(12)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(18)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            Divider().color(ThemeColors.DIVIDER)

            Column({ space: 3 }) {
              Text('3. 离线备份与版本升级提示')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.INK_PRIMARY)
              Text('如需本地留档或换平台查看，可返回「我的」页一键导出 JSON 全量备份或 CSV 表格；应用版本更新时请直接覆盖安装，切勿先卸载旧版。')
                .fontSize(12)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(18)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)
          .margin({ bottom: 28 })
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
