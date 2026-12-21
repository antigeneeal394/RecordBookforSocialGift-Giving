import { common } from '@kit.AbilityKit';
import { AppConstants } from '../constants/AppConstants';
import { ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { AppInfoParams } from '../model/RouteParams';
import { BackupImportSummary, BackupPayload, LatestBackupInfo, PrivacySettings } from '../model/SettingsModel';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { BackupService } from '../service/BackupService';
import { BiometricAuthOutcome, PrivacyService } from '../service/PrivacyService';
import { DateUtil } from '../utils/DateUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * Tab 4：我的（扁平化隐私锁/脱敏开关、主题切换、最新备份日期与一键备份恢复、合规关于与脱敏诊断）
 */
@Component
export struct MineProfileView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshAll') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @Prop @Watch('refreshAll') refreshTick: number = 0;

  @State appLockEnabled: boolean = false;
  @State biometricEnabled: boolean = false;
  @State biometricSupported: boolean = false;
  @State hasPin: boolean = false;
  @State latestBackup: LatestBackupInfo = new LatestBackupInfo();

  @State showThemePicker: boolean = false;
  @State showPinSetup: boolean = false;
  @State newPin: string = '';
  @State confirmPin: string = '';
  @State showJsonRestoreOptions: boolean = false;
  @State statusBanner: string = '';

  aboutToAppear(): void {
    this.refreshAll();
    PrivacyService.getInstance().reloadSettings().then(() => {
      this.refreshAll();
    });
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  refreshAll(): void {
    const privacy: PrivacyService = PrivacyService.getInstance();
    const settings: PrivacySettings = privacy.getSettings();
    this.appLockEnabled = settings.appLockEnabled;
    this.biometricEnabled = settings.biometricEnabled;
    this.biometricSupported = privacy.isBiometricSupported();
    this.hasPin = privacy.hasPinConfigured();
    this.latestBackup = LatestBackupInfo.resolve(settings);
  }

  private handleSelectTheme(target: ThemePalette): void {
    this.showThemePicker = false;
    if (target.id === this.themeId) {
      return;
    }
    AppStateService.getInstance().setThemeId(target.id).then(() => {
      UiHelper.showToast(this.getUIContext(), `已切换为「${target.name}」主题`);
    });
  }

  private handleToggleAppLock(nextOn: boolean): void {
    if (nextOn === this.appLockEnabled) {
      return;
    }
    if (nextOn && !this.hasPin) {
      this.appLockEnabled = true;
      Promise.resolve().then(() => {
        this.appLockEnabled = false;
      });
      this.showPinSetup = true;
      this.newPin = '';
      this.confirmPin = '';
      UiHelper.showToast(this.getUIContext(), '请先设置 4 位数字隐私密码');
      return;
    }
    PrivacyService.getInstance().setAppLockEnabled(nextOn).then(() => {
      this.refreshAll();
      UiHelper.showToast(this.getUIContext(), nextOn ? '已开启隐私应用锁' : '已关闭隐私应用锁');
    });
  }

  private handleSavePin(): void {
    const pinRegex: RegExp = /^\d{4}$/;
    if (!pinRegex.test(this.newPin)) {
      UiHelper.showToast(this.getUIContext(), '请输入 4 位纯数字密码');
      return;
    }
    if (this.newPin !== this.confirmPin) {
      UiHelper.showToast(this.getUIContext(), '两次输入的密码不一致');
      return;
    }
    PrivacyService.getInstance().setPinCode(this.newPin).then(() => {
      this.showPinSetup = false;
      this.newPin = '';
      this.confirmPin = '';
      this.refreshAll();
      UiHelper.showToast(this.getUIContext(), '4 位隐私密码设置成功，应用锁已开启');
    });
  }

  private handleToggleBiometric(nextOn: boolean): void {
    if (nextOn === this.biometricEnabled) {
      return;
    }
    if (nextOn) {
      if (!this.appLockEnabled || !this.hasPin) {
        this.biometricEnabled = true;
        Promise.resolve().then(() => {
          this.biometricEnabled = false;
        });
        UiHelper.showToast(this.getUIContext(), '请先开启隐私应用锁');
        return;
      }
      this.biometricEnabled = true;
      PrivacyService.getInstance().authenticateWithSystemBiometric('验证生物特征以启用快捷解锁')
        .then((outcome: BiometricAuthOutcome) => {
          if (outcome.success) {
            PrivacyService.getInstance().setBiometricEnabled(true).then(() => {
              this.refreshAll();
              UiHelper.showToast(this.getUIContext(), '已启用系统生物识别解锁');
            });
          } else {
            this.biometricEnabled = false;
            UiHelper.showToast(this.getUIContext(), outcome.message);
          }
        });
    } else {
      PrivacyService.getInstance().setBiometricEnabled(false).then(() => {
        this.refreshAll();
        UiHelper.showToast(this.getUIContext(), '已关闭生物识别解锁');
      });
    }
  }

  private handleExportJson(): void {
    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    if (context === null) {
      UiHelper.showToast(this.getUIContext(), '无法获取应用上下文，请重试');
      return;
    }
    const payload: BackupPayload = AppStateService.getInstance().buildBackupPayload();
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.exportJsonBackup(context, payload).then((uri: string) => {
      if (uri.length > 0) {
        PrivacyService.getInstance().recordManualBackup('JSON').then(() => {
          this.refreshAll();
        });
        this.statusBanner = `JSON 全量备份已导出（${payload.books.length} 本礼簿，${payload.records.length} 笔往来）`;
        UiHelper.showToast(this.getUIContext(), 'JSON 全量备份导出成功');
      }
    }).catch((err: Error) => {
      AppStorage.setOrCreate('suppress_next_relock', false);
      UiHelper.showToast(this.getUIContext(), err.message);
    });
  }

  private handleImportJson(replaceExisting: boolean): void {
    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    if (context === null) {
      UiHelper.showToast(this.getUIContext(), '无法获取应用上下文，请重试');
      return;
    }
    this.showJsonRestoreOptions = false;
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.pickTextFile(context, ['.json']).then((rawText: string | null) => {
      if (rawText === null) {
        return;
      }
      AppStateService.getInstance().importJsonBackup(rawText, replaceExisting)
        .then((summary: BackupImportSummary) => {
          this.statusBanner =
            `JSON 恢复完成：${summary.booksCount} 本礼簿 · ${summary.contactsCount} 位亲友 · ${summary.recordsCount} 笔往来 · ${summary.remindersCount} 条提醒`;
          UiHelper.showToast(this.getUIContext(), 'JSON 备份恢复完成');
        })
        .catch((err: Error) => {
          UiHelper.showToast(this.getUIContext(), `解析失败：${err.message}`);
        });
    }).catch((err: Error) => {
      AppStorage.setOrCreate('suppress_next_relock', false);
      UiHelper.showToast(this.getUIContext(), err.message);
    });
  }

  private handleExportCsv(): void {
    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    if (context === null) {
      UiHelper.showToast(this.getUIContext(), '无法获取应用上下文，请重试');
      return;
    }
    const app: AppStateService = AppStateService.getInstance();
    const totalRecords: number = app.getRecords().length;
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.exportCsvRecords(context, app.getRecords(), app.getBooks()).then((uri: string) => {
      if (uri.length > 0) {
        PrivacyService.getInstance().recordManualBackup('CSV').then(() => {
          this.refreshAll();
        });
        this.statusBanner = `CSV 礼金表格已导出（共 ${totalRecords} 笔，支持 Excel/WPS 直接打开）`;
        UiHelper.showToast(this.getUIContext(), 'CSV 表格导出成功');
      }
    }).catch((err: Error) => {
      AppStorage.setOrCreate('suppress_next_relock', false);
      UiHelper.showToast(this.getUIContext(), err.message);
    });
  }

  private handleImportCsv(): void {
    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    if (context === null) {
      UiHelper.showToast(this.getUIContext(), '无法获取应用上下文，请重试');
      return;
    }
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.pickTextFile(context, ['.csv']).then((rawText: string | null) => {
      if (rawText === null) {
        return;
      }
      AppStateService.getInstance().importCsvRecords(rawText).then((summary: BackupImportSummary) => {
        this.statusBanner = `CSV 导入成功：新增 ${summary.recordsCount} 笔明细，跳过 ${summary.skippedCount} 行无效数据`;
        UiHelper.showToast(this.getUIContext(), `成功导入 ${summary.recordsCount} 笔记录`);
      }).catch((err: Error) => {
        UiHelper.showToast(this.getUIContext(), `导入失败：${err.message}`);
      });
    }).catch((err: Error) => {
      AppStorage.setOrCreate('suppress_next_relock', false);
      UiHelper.showToast(this.getUIContext(), err.message);
    });
  }

  private handleSeedSample(): void {
    AppStateService.getInstance().seedSampleData().then(() => {
      this.statusBanner = '已载入示例礼簿、亲友与日程提醒数据';
      UiHelper.showToast(this.getUIContext(), '示例数据已载入');
    });
  }

  private confirmClearAll(): void {
    UiHelper.showConfirmDialog(
      this.getUIContext(),
      '清空全部账本记录',
      '此操作将删除全部本地礼簿、亲友、礼金明细及日程提醒，建议先导出 JSON 备份。确定清空吗？',
      '确认清空',
      ThemeColors.VERMILION,
      () => {
        AppStateService.getInstance().clearAllDataWithoutSeed().then(() => {
          this.statusBanner = '本地账本数据已清空';
          UiHelper.showToast(this.getUIContext(), '已清空全部账本记录');
        });
      }
    );
  }

  private openAppInfo(section: string): void {
    const params: AppInfoParams = { section: section };
    UiHelper.pushUrl(this.getUIContext(), 'pages/AppInfoPage', params);
  }

  @Builder
  SoftIconBox(iconRes: Resource, bgColor: string, iconColor: string) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(36)
        .height(36)
        .borderRadius(10)
        .backgroundColor(bgColor)
      SymbolGlyph(iconRes)
        .fontSize(18)
        .fontColor([iconColor])
    }
    .width(36)
    .height(36)
  }

  @Builder
  IndentedDivider() {
    Divider()
      .color(ThemeColors.DIVIDER)
      .margin({ left: 48 })
  }

  build() {
    Column() {
      // 顶栏（左侧标题 + 右侧主题皮肤切换胶囊）
      Row({ space: 10 }) {
        Text('我的')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.INK_PRIMARY)
          .layoutWeight(1)
          .maxLines(1)

        Row({ space: 5 }) {
          SymbolGlyph($r('sys.symbol.paintpalette_fill'))
            .fontSize(14)
            .fontColor([this.palette().primary])
          Text(this.palette().name)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette().primary)
            .maxLines(1)
          Text(this.showThemePicker ? '▴' : '▾')
            .fontSize(10)
            .fontColor(this.palette().primary)
        }
        .height(32)
        .padding({ left: 10, right: 10 })
        .backgroundColor(this.palette().primarySoft)
        .border({ width: 1, color: this.palette().primaryBorder })
        .borderRadius(16)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.showThemePicker = !this.showThemePicker;
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 14 }) {
          // 展开式主题色选择卡（四套新中式雅色一键切换并全应用联动）
          if (this.showThemePicker) {
            Column({ space: 10 }) {
              Row() {
                Text('选择主题风格')
                  .fontSize(13)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                Blank()
                Text('全应用实时生效')
                  .fontSize(11)
                  .fontColor(ThemeColors.INK_MUTED)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              Row({ space: 8 }) {
                ForEach(ThemePalettes.ALL, (item: ThemePalette) => {
                  Column({ space: 6 }) {
                    Stack({ alignContent: Alignment.Center }) {
                      Column()
                        .width(28)
                        .height(28)
                        .borderRadius(14)
                        .backgroundColor(item.primary)
                        .border({
                          width: this.themeId === item.id ? 2 : 0,
                          color: ThemeColors.GOLD
                        })
                      if (this.themeId === item.id) {
                        Text('✓')
                          .fontSize(12)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(ThemeColors.WHITE)
                      }
                    }
                    .width(28)
                    .height(28)

                    Text(item.name)
                      .fontSize(11)
                      .fontWeight(this.themeId === item.id ? FontWeight.Bold : FontWeight.Medium)
                      .fontColor(this.themeId === item.id ? item.primary : ThemeColors.INK_SECONDARY)
                      .maxLines(1)
                  }
                  .layoutWeight(1)
                  .padding({ top: 10, bottom: 10, left: 4, right: 4 })
                  .backgroundColor(this.themeId === item.id ? item.primarySoft : ThemeColors.PAPER_SURFACE)
                  .borderRadius(12)
                  .border({
                    width: this.themeId === item.id ? 1.5 : 1,
                    color: this.themeId === item.id ? item.primary : ThemeColors.PAPER_BORDER
                  })
                  .alignItems(HorizontalAlign.Center)
                  .onClick(() => {
                    this.handleSelectTheme(item);
                  })
                }, (item: ThemePalette): string => `theme_${item.id}_${this.themeId === item.id ? 1 : 0}`)
              }
              .width('100%')
            }
            .width('100%')
            .padding(14)
            .backgroundColor(ThemeColors.PAPER_CARD)
            .borderRadius(16)
            .border({ width: 1, color: this.palette().primaryBorder })
          }

          if (this.statusBanner.length > 0) {
            Row({ space: 8 }) {
              Text(this.statusBanner)
                .layoutWeight(1)
                .fontSize(12)
                .fontColor(ThemeColors.JADE_DARK)
                .lineHeight(18)
              Text('×')
                .width(24)
                .height(24)
                .textAlign(TextAlign.Center)
                .fontSize(16)
                .fontColor(ThemeColors.JADE)
                .onClick(() => {
                  this.statusBanner = '';
                })
            }
            .width('100%')
            .padding({ left: 12, right: 8, top: 10, bottom: 10 })
            .backgroundColor(ThemeColors.JADE_SOFT)
            .borderRadius(12)
            .border({ width: 1, color: ThemeColors.JADE_BORDER })
            .alignItems(VerticalAlign.Center)
          }

          // 卡片 1：隐私与安全（原位开关，无需多绕二级页）
          Column() {
            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.key_shield_fill'), '#EAF2FC', '#2E66B2')

              Column({ space: 2 }) {
                Text('隐私应用锁')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('进入账本前通过 4 位数字密码、指纹或人脸解锁')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.appLockEnabled })
                .selectedColor(this.palette().primary)
                .onChange((isOn: boolean) => {
                  this.handleToggleAppLock(isOn);
                })
            }
            .width('100%')
            .padding({ top: 14, bottom: 14 })
            .alignItems(VerticalAlign.Center)

            if (this.hasPin && this.appLockEnabled) {
              this.IndentedDivider()

              Row({ space: 12 }) {
                this.SoftIconBox($r('sys.symbol.touchid'), '#EAF6F3', '#1F7A63')

                Column({ space: 2 }) {
                  Text('生物识别快捷解锁')
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .maxLines(1)
                  Text(this.biometricSupported
                    ? '调用系统人脸或指纹控件快速验证解锁'
                    : '当前设备未检测到已录入的人脸/指纹，可使用 PIN 码')
                    .fontSize(12)
                    .fontColor(ThemeColors.INK_MUTED)
                    .maxLines(2)
                    .lineHeight(17)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Toggle({ type: ToggleType.Switch, isOn: this.biometricEnabled })
                  .selectedColor(this.palette().primary)
                  .onChange((isOn: boolean) => {
                    this.handleToggleBiometric(isOn);
                  })
              }
              .width('100%')
              .padding({ top: 12, bottom: 12 })
              .alignItems(VerticalAlign.Center)
            }

            if (this.hasPin) {
              this.IndentedDivider()

              Row({ space: 12 }) {
                this.SoftIconBox($r('sys.symbol.key_fill'), '#FAF3E4', '#9E732D')

                Column({ space: 2 }) {
                  Text('修改 4 位隐私密码')
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .maxLines(1)
                  Text('采用加盐 SHA-256 本地保存，随时可更新')
                    .fontSize(12)
                    .fontColor(ThemeColors.INK_MUTED)
                    .maxLines(2)
                    .lineHeight(17)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Text(this.showPinSetup ? '收起' : '修改 >')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette().primary)
              }
              .width('100%')
              .padding({ top: 12, bottom: 12 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.showPinSetup = !this.showPinSetup;
                this.newPin = '';
                this.confirmPin = '';
              })
            }

            if (this.showPinSetup) {
              Column({ space: 10 }) {
                TextInput({ placeholder: '输入新的 4 位数字密码', text: this.newPin })
                  .height(40)
                  .type(InputType.Password)
                  .maxLength(4)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                  .borderRadius(10)
                  .padding({ left: 12, right: 12 })
                  .onChange((v: string) => {
                    this.newPin = v;
                  })

                TextInput({ placeholder: '再次确认 4 位数字密码', text: this.confirmPin })
                  .height(40)
                  .type(InputType.Password)
                  .maxLength(4)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                  .borderRadius(10)
                  .padding({ left: 12, right: 12 })
                  .onChange((v: string) => {
                    this.confirmPin = v;
                  })

                Row({ space: 10 }) {
                  Button('取消')
                    .layoutWeight(1)
                    .height(36)
                    .fontSize(13)
                    .fontColor(ThemeColors.INK_SECONDARY)
                    .backgroundColor(ThemeColors.PAPER_SURFACE)
                    .borderRadius(8)
                    .onClick(() => {
                      this.showPinSetup = false;
                    })
                  Button('保存密码')
                    .layoutWeight(2)
                    .height(36)
                    .fontSize(13)
                    .fontColor(ThemeColors.WHITE)
                    .backgroundColor(this.palette().primary)
                    .borderRadius(8)
                    .onClick(() => {
                      this.handleSavePin();
                    })
                }
                .width('100%')
              }
              .width('100%')
              .padding(12)
              .backgroundColor(ThemeColors.EDITOR_PANEL_BG)
              .border({ width: 1, color: ThemeColors.GOLD })
              .borderRadius(12)
              .margin({ top: 4, bottom: 10 })
            }

            this.IndentedDivider()

            Row({ space: 12 }) {
              this.SoftIconBox(
                this.amountMasked ? $r('sys.symbol.eye_slash') : $r('sys.symbol.eye'),
                '#F0EEFC',
                '#5F4BB6'
              )

              Column({ space: 2 }) {
                Text('金额隐私隐藏模式')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('开启后礼簿、统计与亲友金额均以 **** 掩码显示')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.amountMasked })
                .selectedColor(this.palette().primary)
                .onChange((isOn: boolean) => {
                  if (isOn !== this.amountMasked) {
                    AppStateService.getInstance().setAmountMasked(isOn).then(() => {
                      UiHelper.showToast(this.getUIContext(), isOn ? '已开启金额隐私隐藏模式' : '已恢复显示具体金额');
                    });
                  }
                })
            }
            .width('100%')
            .padding({ top: 14, bottom: 14 })
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 卡片 2：数据备份与管理（顶部突出展示最新一次备份日期，全部备份恢复与清理一键直达）
          Column() {
            // 最新一次备份日期状态条
            Row({ space: 8 }) {
              Text('最新备份')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.latestBackup.hasBackup ? ThemeColors.JADE_DARK : ThemeColors.AMBER)
                .backgroundColor(ThemeColors.PAPER_CARD)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(6)

              Text(this.latestBackup.hasBackup
                ? `${DateUtil.formatTimestamp(this.latestBackup.timestamp)} · ${this.latestBackup.channelLabel}`
                : '尚未备份 · 建议开启云备份或导出 JSON')
                .layoutWeight(1)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.latestBackup.hasBackup ? ThemeColors.JADE_DARK : ThemeColors.AMBER)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 9, bottom: 9 })
            .margin({ top: 12, bottom: 4 })
            .backgroundColor(this.latestBackup.hasBackup ? ThemeColors.JADE_SOFT : ThemeColors.AMBER_SOFT)
            .borderRadius(10)
            .border({ width: 1, color: this.latestBackup.hasBackup ? ThemeColors.JADE_BORDER : '#F0D7B0' })
            .alignItems(VerticalAlign.Center)

            // 华为云备份与手机克隆
            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.icloud'), '#EAF5FC', '#1D7EC2')

              Column({ space: 2 }) {
                Text('华为云备份与手机克隆')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('系统云备份与华为手机克隆自动加密迁移，零服务器零费用')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('已就绪 >')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.INK_SECONDARY)
            }
            .width('100%')
            .padding({ top: 13, bottom: 13 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              UiHelper.pushUrl(this.getUIContext(), 'pages/BackupPrivacyPage');
            })

            this.IndentedDivider()

            // 导出全量备份 JSON
            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.externaldrive_fill'), '#EAF6F1', '#1F7A5C')

              Column({ space: 2 }) {
                Text('导出全量备份（JSON）')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('完整备份礼簿、亲友档案、礼金明细与日程提醒')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('>')
                .fontSize(14)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 13, bottom: 13 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.handleExportJson();
            })

            this.IndentedDivider()

            // 从 JSON 备份恢复（展开合并/覆盖双选项，防误覆盖）
            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.arrow_counterclockwise_clock'), '#EBF5FA', '#247BA0')

              Column({ space: 2 }) {
                Text('从 JSON 备份恢复')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('换机或重装后一键还原历史账本，可选合并或覆盖')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text(this.showJsonRestoreOptions ? '▴' : '>')
                .fontSize(14)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 13, bottom: 13 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.showJsonRestoreOptions = !this.showJsonRestoreOptions;
            })

            if (this.showJsonRestoreOptions) {
              Row({ space: 10 }) {
                Button('合并导入 JSON')
                  .layoutWeight(1)
                  .height(36)
                  .padding({ left: 8, right: 8 })
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette().primary)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .border({ width: 1, color: this.palette().primaryBorder })
                  .borderRadius(9)
                  .onClick(() => {
                    this.handleImportJson(false);
                  })

                Button('覆盖恢复 JSON')
                  .layoutWeight(1)
                  .height(36)
                  .padding({ left: 8, right: 8 })
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.AMBER)
                  .backgroundColor(ThemeColors.AMBER_SOFT)
                  .border({ width: 1, color: '#F0D7B0' })
                  .borderRadius(9)
                  .onClick(() => {
                    UiHelper.showConfirmDialog(
                      this.getUIContext(),
                      '覆盖恢复备份',
                      '覆盖恢复会先清空当前本地记录，再导入所选 JSON 备份文件，确定继续吗？',
                      '选择备份文件',
                      ThemeColors.VERMILION,
                      () => {
                        this.handleImportJson(true);
                      }
                    );
                  })
              }
              .width('100%')
              .padding(10)
              .margin({ top: 2, bottom: 10 })
              .backgroundColor(ThemeColors.PAPER_SURFACE)
              .borderRadius(12)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            }

            this.IndentedDivider()

            // 导入 CSV 礼金表格
            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.download'), '#F1EFFC', '#624CAB')

              Column({ space: 2 }) {
                Text('导入 CSV 礼金表格')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('从标准 CSV 表格批量导入明细，自动识别并关联收礼礼簿')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('>')
                .fontSize(14)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 13, bottom: 13 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.handleImportCsv();
            })

            this.IndentedDivider()

            // 导出礼金明细为 CSV
            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.upload'), '#E9F6F6', '#1D8282')

              Column({ space: 2 }) {
                Text('导出礼金明细为 CSV')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('调用系统文件选择器保存，UTF-8 BOM 支持 Excel 直接打开')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('>')
                .fontSize(14)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 13, bottom: 13 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.handleExportCsv();
            })

            this.IndentedDivider()

            // 载入示例体验数据
            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.gift_fill'), '#FAF3E4', '#9E732D')

              Column({ space: 2 }) {
                Text('载入示例体验数据')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('一键载入红白事示例礼簿、亲友与日程提醒方便体验')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('>')
                .fontSize(14)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 13, bottom: 13 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.handleSeedSample();
            })

            this.IndentedDivider()

            // 清空全部账本记录（高危红色图标区隔）
            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.trash'), '#FDEEEE', '#C4312B')

              Column({ space: 2 }) {
                Text('清空全部账本记录')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('删除全部本地礼簿、亲友、礼金明细与提醒（建议先备份）')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('>')
                .fontSize(14)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 13, bottom: 14 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.confirmClearAll();
            })
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 卡片 3：版本日志、使用帮助、隐私政策与权限合规（纯本地离线可查）
          Column() {
            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.arrow_up_circle'), '#EAF6F3', '#1F7A63')

              Column({ space: 2 }) {
                Text('版本说明与更新日志')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('查看当前版本功能特性与迭代更新记录')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text(`v${AppConstants.APP_VERSION_NAME} >`)
                .fontSize(12)
                .fontColor(ThemeColors.INK_SECONDARY)
            }
            .width('100%')
            .padding({ top: 13, bottom: 13 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.openAppInfo('changelog');
            })

            this.IndentedDivider()

            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.ellipsis_message'), '#EAF2FC', '#2E66B2')

              Column({ space: 2 }) {
                Text('使用帮助与脱敏诊断')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('换机备份与卡片使用指引，支持一键复制不含隐私的诊断信息')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('>')
                .fontSize(14)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 13, bottom: 13 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.openAppInfo('help');
            })

            this.IndentedDivider()

            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.checkmark_shield_fill'), '#EAF6F1', '#1F7A5C')

              Column({ space: 2 }) {
                Text('隐私政策与用户协议')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('纯本地离线存储承诺，未申请网络权限，随时查阅完整条款')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('>')
                .fontSize(14)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')
            .padding({ top: 13, bottom: 13 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.openAppInfo('privacy');
            })

            this.IndentedDivider()

            Row({ space: 12 }) {
              this.SoftIconBox($r('sys.symbol.list_bullet_square'), '#EEF0F2', '#5D646B')

              Column({ space: 2 }) {
                Text('权限清单与关于应用')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .maxLines(1)
                Text('透明说明系统权限用途、技术架构与版本合规信息')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
                  .maxLines(2)
                  .lineHeight(17)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('合规说明 >')
                .fontSize(12)
                .fontColor(ThemeColors.INK_SECONDARY)
            }
            .width('100%')
            .padding({ top: 13, bottom: 14 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.openAppInfo('permissions');
            })
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 鸿蒙桌面服务卡片提示条（随主题色柔和联动）
          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.square_fill_grid_2x2'))
              .fontSize(18)
              .fontColor([this.palette().primary])
              .margin({ top: 2 })

            Text('长按桌面《礼记·人情簿》图标 → 服务卡片，可添加 2×2 或 2×4 人情概览卡片，实时查看本年收支与近期日程倒计时。')
              .layoutWeight(1)
              .fontSize(12)
              .fontColor(ThemeColors.INK_SECONDARY)
              .lineHeight(18)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(this.palette().primarySoft)
          .borderRadius(14)
          .border({ width: 1, color: this.palette().primaryBorder })
          .alignItems(VerticalAlign.Top)

          // 底部极简版本号与技术栈注脚
          Column({ space: 3 }) {
            Text(`礼记 · 人情簿 v${AppConstants.APP_VERSION_NAME}`)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColors.INK_SECONDARY)
            Text('HarmonyOS 5.0.0 (API 12) · Stage 模型 · ArkTS + RelationalStore')
              .fontSize(11)
              .fontColor(ThemeColors.INK_MUTED)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding({ top: 4, bottom: 46 })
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
