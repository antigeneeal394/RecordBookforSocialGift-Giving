import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { AppConstants } from '../constants/AppConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { RdbHelper } from '../database/RdbHelper';
import { AppInfoParams } from '../model/RouteParams';
import { LatestBackupInfo, PrivacySettings } from '../model/SettingsModel';
import {
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_PRIVACY_CONSENTED,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { PrivacyService } from '../service/PrivacyService';
import { DateUtil } from '../utils/DateUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * 离线合规、权限清单、版本日志与使用帮助/脱敏诊断专页
 */
@Entry
@Component
struct AppInfoPage {
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;
  @StorageLink(APP_STORAGE_PRIVACY_CONSENTED) privacyConsentAccepted: boolean = false;

  @State activeSection: string = 'privacy'; // 'privacy' | 'permissions' | 'changelog' | 'help'
  @State bookCount: number = 0;
  @State contactCount: number = 0;
  @State recordCount: number = 0;
  @State reminderCount: number = 0;
  @State dbSchemaVersion: number = AppConstants.DB_VERSION;
  @State localSafetySnapshotText: string = '已就绪';
  @State lockStatusText: string = '未开启';
  @State biometricSupportText: string = '未检测到生物特征';
  @State latestBackupText: string = '尚未备份';

  aboutToAppear(): void {
    const rawParams: Object | undefined | null = UiHelper.getParams(this.getUIContext());
    if (rawParams !== undefined && rawParams !== null) {
      const params: AppInfoParams = rawParams as AppInfoParams;
      if (
        params.section === 'privacy' ||
        params.section === 'permissions' ||
        params.section === 'changelog' ||
        params.section === 'help'
      ) {
        this.activeSection = params.section;
      }
    }
    this.refreshDiagnostics();
  }

  onBackPress(): boolean {
    return this.privacyConsentAccepted && this.isAppLocked;
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  private refreshDiagnostics(): void {
    const app: AppStateService = AppStateService.getInstance();
    this.bookCount = app.getBooks().length;
    this.contactCount = app.getContacts().length;
    this.recordCount = app.getRecords().length;
    this.reminderCount = app.getReminders().length;
    const schemaVer: number = RdbHelper.getInstance().getSchemaVersion();
    this.dbSchemaVersion = schemaVer > 0 ? schemaVer : AppConstants.DB_VERSION;
    this.localSafetySnapshotText = app.hasLocalSafetySnapshot() ? '已生成自动升级保护快照' : '将在有数据时自动生成';

    const privacy: PrivacyService = PrivacyService.getInstance();
    const settings: PrivacySettings = privacy.getSettings();
    if (settings.appLockEnabled && privacy.hasPinConfigured()) {
      this.lockStatusText = settings.biometricEnabled ? '已开启（PIN + 生物识别）' : '已开启（4 位 PIN）';
    } else {
      this.lockStatusText = '未开启';
    }
    if (this.activeSection === 'help' && settings.privacyConsentAccepted) {
      this.biometricSupportText = privacy.isBiometricSupported() ? '已录入系统生物特征' : '未录入或不支持';
    } else {
      this.biometricSupportText = settings.privacyConsentAccepted ? '点击帮助诊断实时检测' : '同意隐私政策后检测';
    }
    const latest: LatestBackupInfo = LatestBackupInfo.resolve(settings);
    this.latestBackupText = latest.hasBackup
      ? `${DateUtil.formatTimestamp(latest.timestamp)}（${latest.channelLabel}）`
      : '尚未备份';
  }

  private getPageTitle(): string {
    if (this.activeSection === 'permissions') {
      return '权限清单与关于应用';
    }
    if (this.activeSection === 'changelog') {
      return '版本说明与更新日志';
    }
    if (this.activeSection === 'help') {
      return '使用帮助与脱敏诊断';
    }
    return '隐私政策与用户协议';
  }

  private buildDesensitizedDiagnosticText(): string {
    const lines: string[] = [
      `应用名称：礼记·人情簿`,
      `应用版本：v${AppConstants.APP_VERSION_NAME} (${AppConstants.APP_VERSION_CODE})`,
      `系统架构：HarmonyOS 5.0.0 (API 12) · Stage 模型 · ArkTS + RelationalStore`,
      `数据库架构：v${this.dbSchemaVersion}（版本迁移、事务回滚与降级保护已启用）`,
      `升级快照保护：${this.localSafetySnapshotText}`,
      `当前主题：${this.palette().name}`,
      `隐私锁状态：${this.lockStatusText}`,
      `生物识别状态：${this.biometricSupportText}`,
      `最新备份状态：${this.latestBackupText}`,
      `账本规模（已脱敏）：礼簿 ${this.bookCount} 本 / 亲友 ${this.contactCount} 位 / 明细 ${this.recordCount} 笔 / 提醒 ${this.reminderCount} 条`,
      `隐私说明：以上信息不含任何亲友姓名、金额数字、日期或备注内容。`
    ];
    return lines.join('\n');
  }

  private handleCopyDiagnostics(): void {
    const diagText: string = this.buildDesensitizedDiagnosticText();
    try {
      const pasteData: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, diagText);
      const sysPasteboard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      sysPasteboard.setData(pasteData).then(() => {
        UiHelper.showToast(this.getUIContext(), '脱敏诊断信息已复制到剪贴板');
      }).catch((err: BusinessError) => {
        UiHelper.showToast(this.getUIContext(), `复制失败（${err.code}）`);
      });
    } catch (_e) {
      UiHelper.showToast(this.getUIContext(), '当前设备暂不支持写入剪贴板');
    }
  }

  private confirmRevokeConsent(): void {
    UiHelper.showConfirmDialog(
      this.getUIContext(),
      '撤回隐私政策同意',
      '撤回同意不会删除您已保存的本地礼簿与账本记录。确认撤回后，应用将安全退出并在下次打开时重新弹出《隐私政策与用户协议》提示。确定撤回吗？',
      '确认撤回并退出',
      ThemeColors.VERMILION,
      () => {
        AppStateService.getInstance().revokePrivacyConsent().then(() => {
          UiHelper.terminateAbility(this.getUIContext());
        }).catch(() => {
          UiHelper.showToast(this.getUIContext(), '撤回状态保存失败，请重试');
        });
      }
    );
  }

  @Builder
  SectionTab(key: string, label: string) {
    Text(label)
      .layoutWeight(1)
      .height(34)
      .padding({ left: 2, right: 2 })
      .textAlign(TextAlign.Center)
      .fontSize(12)
      .minFontSize(10)
      .maxFontSize(12)
      .fontWeight(this.activeSection === key ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.activeSection === key ? this.palette().primary : ThemeColors.INK_SECONDARY)
      .backgroundColor(this.activeSection === key ? ThemeColors.PAPER_CARD : '#00000000')
      .border({
        width: this.activeSection === key ? 1 : 0,
        color: ThemeColors.PAPER_BORDER
      })
      .borderRadius(9)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .onClick(() => {
        this.activeSection = key;
        if (key === 'help') {
          this.refreshDiagnostics();
        }
      })
  }

  @Builder
  InfoParagraphCard(title: string, body: string) {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeColors.INK_PRIMARY)
      Text(body)
        .fontSize(13)
        .fontColor(ThemeColors.INK_SECONDARY)
        .lineHeight(20)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(ThemeColors.PAPER_CARD)
    .border({ width: 1, color: ThemeColors.PAPER_BORDER })
    .borderRadius(14)
    .alignItems(HorizontalAlign.Start)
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

          Text(this.getPageTitle())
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

      // 顶部四栏快捷切换
      Row() {
        Row({ space: 4 }) {
          this.SectionTab('privacy', '隐私政策')
          this.SectionTab('permissions', '权限关于')
          this.SectionTab('changelog', '版本日志')
          this.SectionTab('help', '帮助诊断')
        }
        .width('100%')
        .padding(4)
        .backgroundColor(ThemeColors.PAPER_SURFACE)
        .border({ width: 1, color: ThemeColors.PAPER_BORDER })
        .borderRadius(12)
      }
      .width('100%')
      .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
      .padding({ left: 16, right: 16, top: 10, bottom: 8 })

      Scroll() {
        Column({ space: 12 }) {
          if (this.activeSection === 'privacy') {
            this.InfoParagraphCard(
              '《礼记·人情簿》隐私政策与用户协议',
              '应用名称：礼记·人情簿（包名：com.antigeneeal.giftbook）\n开发者：antigeneeal（个人开发者）\n生效与更新日期：2026年12月22日\n我们高度重视您的个人隐私与账本数据安全，请在使用前仔细阅读以下条款。'
            )
            this.InfoParagraphCard(
              '1. 纯本地离线存储承诺',
              '《礼记·人情簿》所有礼簿、亲友档案、礼金往来明细与日程提醒均存储于您本机 HarmonyOS 应用沙箱内的 RelationalStore 数据库与 Preferences 中。本应用未声明网络访问权限（ohos.permission.INTERNET），不设任何自有服务器，绝不上传、收集或分析您的个人账本数据。'
            )
            this.InfoParagraphCard(
              '2. 隐私锁、权限最小化与生物识别安全',
              '本应用仅按需声明生物识别认证（ohos.permission.ACCESS_BIOMETRIC）与系统后台代理提醒（ohos.permission.PUBLISH_AGENT_REMINDER）两项普通权限。开启应用锁后，您设置的 4 位数字隐私密码采用随机盐值 + 纯本地 SHA-256 哈希保存，不存明文；生物识别解锁仅调用系统级 UserAuthenticationKit 验证本人身份，不获取或留存您的人脸与指纹原始特征。'
            )
            this.InfoParagraphCard(
              '3. 云备份、换机与您的数据控制权',
              '本应用通过鸿蒙原生 BackupExtensionAbility 响应系统整机云备份与华为手机克隆，是否开启及同步频率完全由您在系统「设置 → 华为账号 → 云空间 → 云备份」中自主决定。您可随时查阅、修改、通过 JSON/CSV 完整导出数据，或在「我的 → 清空全部账本记录」一键删除全部本地数据。'
            )
            this.InfoParagraphCard(
              '4. 零广告与零第三方 SDK 追踪',
              '本应用未集成任何第三方广告、统计分析、推送或社交 SDK，零行为埋点追踪、零账号强制登录，不向任何第三方共享、转让或公开披露您的个人信息。'
            )
            this.InfoParagraphCard(
              '5. 未成年人保护与联系我们',
              '本应用主要面向成年人家庭人情往来记录场景，不主动收集未成年人信息；如未成年人在监护人指导下使用，数据亦仅留存于本机设备。如对本政策有疑问，可在应用商店页面或通过项目反馈入口（https://github.com/antigeneeal394/RecordBookforSocialGift-Giving/issues）联系开发者（antigeneeal），我们将在 15 个工作日内响应处理。'
            )

            if (this.privacyConsentAccepted) {
              Column({ space: 10 }) {
                Text('撤回隐私政策同意')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Text('您享有随时撤回隐私政策同意的权利。撤回不会删除本地已记录的账本数据，应用将安全退出并在下次打开时重新向您提示隐私政策。')
                  .fontSize(12.5)
                  .fontColor(ThemeColors.INK_SECONDARY)
                  .lineHeight(19)
                Button('撤回隐私政策同意')
                  .width('100%')
                  .height(40)
                  .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.VERMILION)
                  .backgroundColor(ThemeColors.VERMILION_SOFT)
                  .border({ width: 1, color: '#F0D0CD' })
                  .borderRadius(10)
                  .onClick(() => {
                    this.confirmRevokeConsent();
                  })
              }
              .width('100%')
              .padding(16)
              .backgroundColor(ThemeColors.PAPER_CARD)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .borderRadius(14)
              .alignItems(HorizontalAlign.Start)
            }
          } else if (this.activeSection === 'permissions') {
            Column({ space: 12 }) {
              Text('已声明系统权限清单（最小必要原则）')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)

              Column({ space: 4 }) {
                Row({ space: 8 }) {
                  Text('生物识别认证')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .layoutWeight(1)
                  Text('按需使用')
                    .fontSize(11)
                    .fontColor(ThemeColors.JADE)
                    .backgroundColor(ThemeColors.JADE_SOFT)
                    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                    .borderRadius(8)
                }
                .width('100%')
                Text('ohos.permission.ACCESS_BIOMETRIC')
                  .fontSize(11)
                  .fontColor(ThemeColors.INK_MUTED)
                Text('仅在您主动启用生物识别解锁时调起系统人脸/指纹验证，保护账本隐私。')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_SECONDARY)
                  .lineHeight(18)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)

              Divider().color(ThemeColors.DIVIDER)

              Column({ space: 4 }) {
                Row({ space: 8 }) {
                  Text('系统后台代理提醒')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .layoutWeight(1)
                  Text('按需使用')
                    .fontSize(11)
                    .fontColor(ThemeColors.JADE)
                    .backgroundColor(ThemeColors.JADE_SOFT)
                    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                    .borderRadius(8)
                }
                .width('100%')
                Text('ohos.permission.PUBLISH_AGENT_REMINDER')
                  .fontSize(11)
                  .fontColor(ThemeColors.INK_MUTED)
                Text('用于在重要红白事日程到期前由系统准时发出本地通知，应用关闭后仍可触发。')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_SECONDARY)
                  .lineHeight(18)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)

              Divider().color(ThemeColors.DIVIDER)

              Column({ space: 4 }) {
                Row({ space: 8 }) {
                  Text('网络与全盘存储权限')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .layoutWeight(1)
                  Text('未申请')
                    .fontSize(11)
                    .fontColor(ThemeColors.SLATE)
                    .backgroundColor(ThemeColors.SLATE_SOFT)
                    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                    .borderRadius(8)
                }
                .width('100%')
                Text('备份与导出均通过系统安全文件选择器（FilePicker）单次授权目标文件，未申请网络与全盘读写权限。')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_SECONDARY)
                  .lineHeight(18)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)

              Divider().color(ThemeColors.DIVIDER)

              Column({ space: 4 }) {
                Row({ space: 8 }) {
                  Text('系统剪贴板（仅写入）')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .layoutWeight(1)
                  Text('按需触发')
                    .fontSize(11)
                    .fontColor(ThemeColors.JADE)
                    .backgroundColor(ThemeColors.JADE_SOFT)
                    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                    .borderRadius(8)
                }
                .width('100%')
                Text('仅在您主动点击「帮助诊断 → 复制脱敏诊断信息」或「礼簿详情 → 复制汇总」（已开启金额脱敏时同步脱敏）时写入剪贴板，绝不读取您的剪贴板内容。')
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

            this.InfoParagraphCard(
              '关于《礼记 · 人情簿》',
              `当前版本：v${AppConstants.APP_VERSION_NAME}\n目标框架：HarmonyOS 5.0.0 (API 12) · Stage 模型\n核心技术：ArkTS · ArkUI · RelationalStore · FormExtensionAbility · BackupExtensionAbility\n视觉设计：新中式雅色主题，兼顾红事与白事往来场景。`
            )
          } else if (this.activeSection === 'changelog') {
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                Text(`v${AppConstants.APP_VERSION_NAME}`)
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.palette().primary)
                Text('当前版本')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.WHITE)
                  .backgroundColor(this.palette().primary)
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(8)
                Blank()
                Text('HarmonyOS NEXT')
                  .fontSize(11)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .flexShrink(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Text(
                '• 全新四栏导航「礼簿 / 日程 / 统计 / 我的」+ 鸿蒙原生矢量图标与圆形快捷记账按钮\n' +
                '• 礼簿页集成「往来明细 / 礼簿管理 / 亲友档案」三段切换，支持专场礼簿新建、编辑与详情管理\n' +
                '• 日程页内置页内跨年/跨月与 4×3 有事月份直选农历日历，与「待还备忘」平级切换\n' +
                '• 表单全面升级卡片式农历日期选框与 4 列自适应事由印章网格（兼顾婚礼、满月、乔迁、奠仪等红白事）\n' +
                '• 内置多维可视化统计看板（年度 KPI、Canvas 圆环占比、12 月收支柱状图与亲友往来排行）\n' +
                '• 接入鸿蒙原生 BackupExtensionAbility（系统云备份 + 华为手机克隆），支持 JSON/CSV 离线备份并自动记录最新备份日期\n' +
                '• 支持 4 位 PIN 隐私锁、人脸/指纹解锁、金额隐私脱敏、2×2 / 2×4 桌面服务卡片与 4 套新中式主题皮肤'
              )
                .fontSize(13)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(22)
            }
            .width('100%')
            .padding(16)
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)
          } else {
            this.InfoParagraphCard(
              '版本更新会丢失账本数据吗？',
              '不会。直接覆盖升级（请勿先卸载旧版）时，系统会完整保留本地 RelationalStore 数据库与偏好设置；应用内置了版本化增量表结构迁移、升级前自动快照、事务回滚与降级保护机制。建议同时开启华为云备份或定期导出 JSON，做到本地与云端双保险。'
            )
            this.InfoParagraphCard(
              '如何免服务器跨设备同步或换机？',
              '推荐开启系统「设置 → 华为账号 → 云空间 → 云备份」，或在换机时直接使用「华为手机克隆」，本应用已接入鸿蒙原生备份框架，换机后自动恢复全部账本并清理旧机失效卡片。平时也可在「我的」页一键导出 JSON 离线备份留存。'
            )
            this.InfoParagraphCard(
              '如何添加桌面服务卡片？',
              '返回系统桌面，长按《礼记·人情簿》图标 → 点击「服务卡片」，即可选择 2×2 紧凑卡片或 2×4 宽屏双栏卡片添加到桌面，随时查看本年收支与近期日程倒计时。'
            )
            this.InfoParagraphCard(
              '如何快速管理待还人情？',
              '记录收礼时标记为「待还礼」后，可在「日程 → 待还备忘」中按事由和金额筛选排序，还礼后点击即可一键标记已还；也能在往来明细中直接点击状态标签切换。'
            )

            // 脱敏环境诊断卡片
            Column({ space: 10 }) {
              Row() {
                Text('本地脱敏诊断信息')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Blank()
                Text('零隐私泄露')
                  .fontSize(11)
                  .fontColor(ThemeColors.JADE)
                  .backgroundColor(ThemeColors.JADE_SOFT)
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(8)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Text(this.buildDesensitizedDiagnosticText())
                .width('100%')
                .fontSize(12)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(19)
                .padding(12)
                .backgroundColor(ThemeColors.PAPER_SURFACE)
                .borderRadius(10)

              Button('复制脱敏诊断信息')
                .width('100%')
                .height(40)
                .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.WHITE)
                .backgroundColor(this.palette().primary)
                .borderRadius(10)
                .onClick(() => {
                  this.handleCopyDiagnostics();
                })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
        .padding({ left: 16, right: 16, top: 4, bottom: 28 })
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

      if (this.privacyConsentAccepted && this.isAppLocked) {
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
