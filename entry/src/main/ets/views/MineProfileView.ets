import { common } from '@kit.AbilityKit';
import { AppConstants } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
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
  @State pinSaving: boolean = false;
  @State showJsonRestoreOptions: boolean = false;
  @State statusBanner: string = '';

  private filePickerBusy: boolean = false;
  private biometricAuthBusy: boolean = false;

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

  aboutToAppear(): void {
    this.refreshAll();
    PrivacyService.getInstance().reloadSettings().then(() => {
      this.refreshAll();
    }).catch(() => {
      // 保留当前缓存设置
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
    this.biometricSupported = settings.privacyConsentAccepted ? privacy.isBiometricSupported() : false;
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
    }).catch(() => {
      UiHelper.showToast(this.getUIContext(), '切换主题失败，请重试');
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
    }).catch(() => {
      this.refreshAll();
      UiHelper.showToast(this.getUIContext(), '更新隐私应用锁失败，请重试');
    });
  }

  private handleSavePin(): void {
    if (this.pinSaving) {
      return;
    }
    const pinRegex: RegExp = /^\d{4}$/;
    if (!pinRegex.test(this.newPin)) {
      UiHelper.showToast(this.getUIContext(), '请输入 4 位纯数字密码');
      return;
    }
    if (this.newPin !== this.confirmPin) {
      UiHelper.showToast(this.getUIContext(), '两次输入的密码不一致');
      return;
    }
    this.pinSaving = true;
    PrivacyService.getInstance().setPinCode(this.newPin).then(() => {
      this.pinSaving = false;
      this.showPinSetup = false;
      this.newPin = '';
      this.confirmPin = '';
      this.refreshAll();
      UiHelper.showToast(this.getUIContext(), '4 位隐私密码设置成功，应用锁已开启');
    }).catch((err: Error) => {
      this.pinSaving = false;
      UiHelper.showToast(this.getUIContext(), err.message.length > 0 ? err.message : '保存隐私密码失败，请重试');
    });
  }

  private handleToggleBiometric(nextOn: boolean): void {
    if (nextOn === this.biometricEnabled) {
      return;
    }
    if (nextOn) {
      if (this.biometricAuthBusy) {
        return;
      }
      if (!this.appLockEnabled || !this.hasPin) {
        this.biometricEnabled = true;
        Promise.resolve().then(() => {
          this.biometricEnabled = false;
        });
        UiHelper.showToast(this.getUIContext(), '请先开启隐私应用锁');
        return;
      }
      this.biometricAuthBusy = true;
      this.biometricEnabled = true;
      PrivacyService.getInstance().authenticateWithSystemBiometric('验证生物特征以启用快捷解锁')
        .then((outcome: BiometricAuthOutcome) => {
          this.biometricAuthBusy = false;
          if (outcome.success) {
            PrivacyService.getInstance().setBiometricEnabled(true).then(() => {
              this.refreshAll();
              UiHelper.showToast(this.getUIContext(), '已启用系统生物识别解锁');
            }).catch(() => {
              this.refreshAll();
              UiHelper.showToast(this.getUIContext(), '保存生物识别开关失败，请重试');
            });
          } else {
            this.biometricEnabled = false;
            UiHelper.showToast(this.getUIContext(), outcome.message);
          }
        }).catch(() => {
          this.biometricAuthBusy = false;
          this.biometricEnabled = false;
          UiHelper.showToast(this.getUIContext(), '生物识别验证异常，请重试');
        });
    } else {
      PrivacyService.getInstance().setBiometricEnabled(false).then(() => {
        this.refreshAll();
        UiHelper.showToast(this.getUIContext(), '已关闭生物识别解锁');
      }).catch(() => {
        this.refreshAll();
        UiHelper.showToast(this.getUIContext(), '关闭生物识别解锁失败，请重试');
      });
    }
  }

  private handleExportJson(): void {
    if (this.filePickerBusy) {
      return;
    }
    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    if (context === null) {
      UiHelper.showToast(this.getUIContext(), '无法获取应用上下文，请重试');
      return;
    }
    this.filePickerBusy = true;
    const payload: BackupPayload = AppStateService.getInstance().buildBackupPayload();
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.exportJsonBackup(context, payload).then((uri: string) => {
      this.filePickerBusy = false;
      AppStorage.setOrCreate('suppress_next_relock', false);
      if (uri.length > 0) {
        PrivacyService.getInstance().recordManualBackup('JSON').then(() => {
          this.refreshAll();
        }).catch(() => {
          // 备份文件已导出成功，忽略时间记录刷盘异常
        });
        this.statusBanner = `JSON 全量备份已导出（${payload.books.length} 本礼簿，${payload.records.length} 笔往来）`;
        UiHelper.showToast(this.getUIContext(), 'JSON 全量备份导出成功');
      }
    }).catch((err: Error) => {
      this.filePickerBusy = false;
      AppStorage.setOrCreate('suppress_next_relock', false);
      UiHelper.showToast(this.getUIContext(), err.message);
    });
  }

  private handleImportJson(replaceExisting: boolean): void {
    if (this.filePickerBusy) {
      return;
    }
    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    if (context === null) {
      UiHelper.showToast(this.getUIContext(), '无法获取应用上下文，请重试');
      return;
    }
    this.filePickerBusy = true;
    this.showJsonRestoreOptions = false;
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.pickTextFile(context, ['.json']).then((rawText: string | null) => {
      this.filePickerBusy = false;
      AppStorage.setOrCreate('suppress_next_relock', false);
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
      this.filePickerBusy = false;
      AppStorage.setOrCreate('suppress_next_relock', false);
      UiHelper.showToast(this.getUIContext(), err.message);
    });
  }

  private handleExportCsv(): void {
    if (this.filePickerBusy) {
      return;
    }
    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    if (context === null) {
      UiHelper.showToast(this.getUIContext(), '无法获取应用上下文，请重试');
      return;
    }
    this.filePickerBusy = true;
    const app: AppStateService = AppStateService.getInstance();
    const totalRecords: number = app.getRecords().length;
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.exportCsvRecords(context, app.getRecords(), app.getBooks()).then((uri: string) => {
      this.filePickerBusy = false;
      AppStorage.setOrCreate('suppress_next_relock', false);
      if (uri.length > 0) {
        PrivacyService.getInstance().recordManualBackup('CSV').then(() => {
          this.refreshAll();
        }).catch(() => {
          // 备份文件已导出成功，忽略时间记录刷盘异常
        });
        this.statusBanner = `CSV 礼金表格已导出（共 ${totalRecords} 笔，支持 Excel/WPS 直接打开）`;
        UiHelper.showToast(this.getUIContext(), 'CSV 表格导出成功');
      }
    }).catch((err: Error) => {
      this.filePickerBusy = false;
      AppStorage.setOrCreate('suppress_next_relock', false);
      UiHelper.showToast(this.getUIContext(), err.message);
    });
  }

  private handleImportCsv(): void {
    if (this.filePickerBusy) {
      return;
    }
    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    if (context === null) {
      UiHelper.showToast(this.getUIContext(), '无法获取应用上下文，请重试');
      return;
    }
    this.filePickerBusy = true;
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.pickTextFile(context, ['.csv']).then((rawText: string | null) => {
      this.filePickerBusy = false;
      AppStorage.setOrCreate('suppress_next_relock', false);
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
      this.filePickerBusy = false;
      AppStorage.setOrCreate('suppress_next_relock', false);
      UiHelper.showToast(this.getUIContext(), err.message);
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
        AppStateService.getInstance().clearAllData().then(() => {
          this.statusBanner = '本地账本数据已清空';
          UiHelper.showToast(this.getUIContext(), '已清空全部账本记录');
        }).catch(() => {
          UiHelper.showToast(this.getUIContext(), '清空账本失败，请重试');
        });
      }
    );
  }

  private openAppInfo(section: string): void {
    const params: AppInfoParams = { section: section };
    UiHelper.pushUrl(this.getUIContext(), 'pages/AppInfoPage', params);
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
        .height(36)
        .padding({ left: 10, right: 10 })
        .backgroundColor(this.palette().primarySoft)
        .border({ width: 1, color: this.palette().primaryBorder })
        .borderRadius(18)
        .flexShrink(0)
        .alignItems(VerticalAlign.Center)
        .accessibilityText(`当前主题：${this.palette().name}，点击${this.showThemePicker ? '收起' : '展开'}主题选择`)
        .stateStyles({
          normal: this.tapNormalStyle,
          pressed: this.tapPressedStyle
        })
        .onClick(() => {
          this.showThemePicker = !this.showThemePicker;
        })
      }
      .width('100%')
      .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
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

              Row({ space: 6 }) {
                ForEach(ThemePalettes.ALL, (item: ThemePalette) => {
                  Column({ space: 6 }) {
                    Stack({ alignContent: Alignment.Center }) {
                      Column()
                        .width(28)
                        .height(28)
                        .backgroundColor(item.primary)
                        .border({
                          width: this.themeId === item.id ? 2 : 0,
                          color: ThemeColors.GOLD
                        })
                        .borderRadius(14)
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
                      .minFontSize(10)
                      .maxFontSize(11)
                      .fontWeight(this.themeId === item.id ? FontWeight.Bold : FontWeight.Medium)
                      .fontColor(this.themeId === item.id ? item.primary : ThemeColors.INK_SECONDARY)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .layoutWeight(1)
                  .padding({ top: 10, bottom: 10, left: 2, right: 2 })
                  .backgroundColor(this.themeId === item.id ? item.primarySoft : ThemeColors.PAPER_SURFACE)
                  .border({
                    width: this.themeId === item.id ? 1.5 : 1,
                    color: this.themeId === item.id ? item.primary : ThemeColors.PAPER_BORDER
                  })
                  .borderRadius(12)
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
            .border({ width: 1, color: this.palette().primaryBorder })
            .borderRadius(16)
            .transition(TransitionEffect.OPACITY.animation({ duration: MotionConstants.PANEL_MS, curve: Curve.FastOutSlowIn }))
          }

          if (this.statusBanner.length > 0) {
            Row({ space: 8 }) {
              Text(this.statusBanner)
                .layoutWeight(1)
                .fontSize(12)
                .fontColor(ThemeColors.JADE_DARK)
                .lineHeight(18)
              Text('×')
                .width(36)
                .height(36)
                .textAlign(TextAlign.Center)
                .fontSize(18)
                .fontColor(ThemeColors.JADE)
                .accessibilityText('关闭提示')
                .onClick(() => {
                  this.statusBanner = '';
                })
            }
            .width('100%')
            .padding({ left: 12, right: 8, top: 10, bottom: 10 })
            .backgroundColor(ThemeColors.JADE_SOFT)
            .border({ width: 1, color: ThemeColors.JADE_BORDER })
            .borderRadius(12)
            .alignItems(VerticalAlign.Center)
          }

          // 卡片 1：隐私与安全（原位开关，无需多绕二级页）
          Column() {
            SettingsToggleRow({
              iconRes: $r('sys.symbol.key_shield_fill'),
              iconBg: '#EAF2FC',
              iconColor: '#2E66B2',
              rowTitle: '隐私应用锁',
              rowSubtitle: '进入账本前通过 4 位数字密码、指纹或人脸解锁',
              isOn: this.appLockEnabled,
              accentColor: this.palette().primary,
              topPad: 14,
              bottomPad: 14,
              onToggle: (isOn: boolean): void => {
                this.handleToggleAppLock(isOn);
              }
            })

            if (this.hasPin && this.appLockEnabled) {
              this.IndentedDivider()

              SettingsToggleRow({
                iconRes: $r('sys.symbol.touchid'),
                iconBg: '#EAF6F3',
                iconColor: '#1F7A63',
                rowTitle: '生物识别快捷解锁',
                rowSubtitle: this.biometricSupported
                  ? '调用系统人脸或指纹控件快速验证解锁'
                  : '当前设备未检测到已录入的人脸/指纹，可使用 PIN 码',
                isOn: this.biometricEnabled,
                accentColor: this.palette().primary,
                topPad: 12,
                bottomPad: 12,
                onToggle: (isOn: boolean): void => {
                  this.handleToggleBiometric(isOn);
                }
              })
            }

            if (this.hasPin) {
              this.IndentedDivider()

              SettingsActionRow({
                iconRes: $r('sys.symbol.key_fill'),
                iconBg: '#FAF3E4',
                iconColor: '#7D581D',
                rowTitle: '修改 4 位隐私密码',
                rowSubtitle: '采用加盐 SHA-256 本地保存，随时可更新',
                trailingText: this.showPinSetup ? '收起' : '修改 >',
                trailingColor: this.palette().primary,
                trailingSize: 12,
                trailingMedium: true,
                topPad: 12,
                bottomPad: 12,
                onTap: (): void => {
                  this.showPinSetup = !this.showPinSetup;
                  this.newPin = '';
                  this.confirmPin = '';
                }
              })
            }

            if (this.showPinSetup) {
              Column({ space: 10 }) {
                TextInput({ placeholder: '输入新的 4 位数字密码', text: this.newPin })
                  .width('100%')
                  .height(40)
                  .type(InputType.NUMBER_PASSWORD)
                  .maxLength(4)
                  .backgroundColor(ThemeColors.PAPER_CARD)
                  .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                  .borderRadius(10)
                  .padding({ left: 12, right: 12 })
                  .onChange((v: string) => {
                    this.newPin = v;
                  })

                TextInput({ placeholder: '再次确认 4 位数字密码', text: this.confirmPin })
                  .width('100%')
                  .height(40)
                  .type(InputType.NUMBER_PASSWORD)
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
                    .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
                    .fontSize(13)
                    .fontColor(ThemeColors.INK_SECONDARY)
                    .backgroundColor(ThemeColors.PAPER_SURFACE)
                    .borderRadius(8)
                    .enabled(!this.pinSaving)
                    .onClick(() => {
                      this.showPinSetup = false;
                    })
                  Button(this.pinSaving ? '保存中...' : '保存密码')
                    .layoutWeight(2)
                    .height(36)
                    .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
                    .fontSize(13)
                    .fontColor(ThemeColors.WHITE)
                    .backgroundColor(this.palette().primary)
                    .borderRadius(8)
                    .enabled(!this.pinSaving)
                    .opacity(this.pinSaving ? 0.6 : 1)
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
              .transition(TransitionEffect.OPACITY.animation({ duration: MotionConstants.PANEL_MS, curve: Curve.FastOutSlowIn }))
            }

            this.IndentedDivider()

            SettingsToggleRow({
              iconRes: this.amountMasked ? $r('sys.symbol.eye_slash') : $r('sys.symbol.eye'),
              iconBg: '#F0EEFC',
              iconColor: '#5F4BB6',
              rowTitle: '金额隐私隐藏模式',
              rowSubtitle: '开启后礼簿、统计与亲友金额均以 **** 掩码显示',
              isOn: this.amountMasked,
              accentColor: this.palette().primary,
              topPad: 14,
              bottomPad: 14,
              onToggle: (isOn: boolean): void => {
                if (isOn !== this.amountMasked) {
                  AppStateService.getInstance().setAmountMasked(isOn).then(() => {
                    UiHelper.showToast(this.getUIContext(), isOn ? '已开启金额隐私隐藏模式' : '已恢复显示具体金额');
                  }).catch(() => {
                    UiHelper.showToast(this.getUIContext(), '切换脱敏状态失败，请重试');
                  });
                }
              }
            })
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)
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
                .maxLines(1)
                .flexShrink(0)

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
            .border({ width: 1, color: this.latestBackup.hasBackup ? ThemeColors.JADE_BORDER : '#F0D7B0' })
            .borderRadius(10)
            .alignItems(VerticalAlign.Center)

            SettingsActionRow({
              iconRes: $r('sys.symbol.icloud'),
              iconBg: '#EAF5FC',
              iconColor: '#1D7EC2',
              rowTitle: '华为云备份与手机克隆',
              rowSubtitle: '系统云备份与华为手机克隆自动加密迁移，零服务器零费用',
              trailingText: '已就绪 >',
              trailingColor: ThemeColors.INK_SECONDARY,
              trailingSize: 12,
              trailingMedium: true,
              topPad: 13,
              bottomPad: 13,
              onTap: (): void => {
                UiHelper.pushUrl(this.getUIContext(), 'pages/BackupPrivacyPage');
              }
            })

            this.IndentedDivider()

            SettingsActionRow({
              iconRes: $r('sys.symbol.externaldrive_fill'),
              iconBg: '#EAF6F1',
              iconColor: '#1F7A5C',
              rowTitle: '导出全量备份（JSON）',
              rowSubtitle: '完整备份礼簿、亲友档案、礼金明细与日程提醒',
              trailingText: '>',
              trailingColor: ThemeColors.INK_MUTED,
              trailingSize: 14,
              trailingMedium: false,
              topPad: 13,
              bottomPad: 13,
              onTap: (): void => {
                this.handleExportJson();
              }
            })

            this.IndentedDivider()

            SettingsActionRow({
              iconRes: $r('sys.symbol.arrow_counterclockwise_clock'),
              iconBg: '#EBF5FA',
              iconColor: '#247BA0',
              rowTitle: '从 JSON 备份恢复',
              rowSubtitle: '换机或重装后一键还原历史账本，可选合并或覆盖',
              trailingText: this.showJsonRestoreOptions ? '▴' : '>',
              trailingColor: ThemeColors.INK_MUTED,
              trailingSize: 14,
              trailingMedium: false,
              topPad: 13,
              bottomPad: 13,
              onTap: (): void => {
                this.showJsonRestoreOptions = !this.showJsonRestoreOptions;
              }
            })

            if (this.showJsonRestoreOptions) {
              Row({ space: 10 }) {
                Button('合并导入 JSON')
                  .layoutWeight(1)
                  .height(36)
                  .padding({ left: 8, right: 8 })
                  .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 12 })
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
                  .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 12 })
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
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .borderRadius(12)
              .transition(TransitionEffect.OPACITY.animation({ duration: MotionConstants.PANEL_MS, curve: Curve.FastOutSlowIn }))
            }

            this.IndentedDivider()

            SettingsActionRow({
              iconRes: $r('sys.symbol.download'),
              iconBg: '#F1EFFC',
              iconColor: '#624CAB',
              rowTitle: '导入 CSV 礼金表格',
              rowSubtitle: '从标准 CSV 表格批量导入明细，自动识别并关联收礼礼簿',
              trailingText: '>',
              trailingColor: ThemeColors.INK_MUTED,
              trailingSize: 14,
              trailingMedium: false,
              topPad: 13,
              bottomPad: 13,
              onTap: (): void => {
                this.handleImportCsv();
              }
            })

            this.IndentedDivider()

            SettingsActionRow({
              iconRes: $r('sys.symbol.upload'),
              iconBg: '#E9F6F6',
              iconColor: '#1D8282',
              rowTitle: '导出礼金明细为 CSV',
              rowSubtitle: '调用系统文件选择器保存，UTF-8 BOM 支持 Excel 直接打开',
              trailingText: '>',
              trailingColor: ThemeColors.INK_MUTED,
              trailingSize: 14,
              trailingMedium: false,
              topPad: 13,
              bottomPad: 13,
              onTap: (): void => {
                this.handleExportCsv();
              }
            })

            this.IndentedDivider()

            SettingsActionRow({
              iconRes: $r('sys.symbol.trash'),
              iconBg: '#FDEEEE',
              iconColor: '#C4312B',
              rowTitle: '清空全部账本记录',
              rowSubtitle: '删除全部本地礼簿、亲友、礼金明细与提醒（建议先备份）',
              trailingText: '>',
              trailingColor: ThemeColors.INK_MUTED,
              trailingSize: 14,
              trailingMedium: false,
              topPad: 13,
              bottomPad: 14,
              onTap: (): void => {
                this.confirmClearAll();
              }
            })
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)

          // 卡片 3：版本日志、使用帮助、隐私政策与权限合规（纯本地离线可查）
          Column() {
            SettingsActionRow({
              iconRes: $r('sys.symbol.arrow_up_circle'),
              iconBg: '#EAF6F3',
              iconColor: '#1F7A63',
              rowTitle: '版本说明与更新日志',
              rowSubtitle: '查看当前版本功能特性与迭代更新记录',
              trailingText: `v${AppConstants.APP_VERSION_NAME} >`,
              trailingColor: ThemeColors.INK_SECONDARY,
              trailingSize: 12,
              trailingMedium: false,
              topPad: 13,
              bottomPad: 13,
              onTap: (): void => {
                this.openAppInfo('changelog');
              }
            })

            this.IndentedDivider()

            SettingsActionRow({
              iconRes: $r('sys.symbol.ellipsis_message'),
              iconBg: '#EAF2FC',
              iconColor: '#2E66B2',
              rowTitle: '使用帮助与脱敏诊断',
              rowSubtitle: '换机备份与卡片使用指引，支持一键复制不含隐私的诊断信息',
              trailingText: '>',
              trailingColor: ThemeColors.INK_MUTED,
              trailingSize: 14,
              trailingMedium: false,
              topPad: 13,
              bottomPad: 13,
              onTap: (): void => {
                this.openAppInfo('help');
              }
            })

            this.IndentedDivider()

            SettingsActionRow({
              iconRes: $r('sys.symbol.checkmark_shield_fill'),
              iconBg: '#EAF6F1',
              iconColor: '#1F7A5C',
              rowTitle: '隐私政策与用户协议',
              rowSubtitle: '纯本地离线存储承诺，未申请网络权限，随时查阅完整条款',
              trailingText: '>',
              trailingColor: ThemeColors.INK_MUTED,
              trailingSize: 14,
              trailingMedium: false,
              topPad: 13,
              bottomPad: 13,
              onTap: (): void => {
                this.openAppInfo('privacy');
              }
            })

            this.IndentedDivider()

            SettingsActionRow({
              iconRes: $r('sys.symbol.list_bullet_square'),
              iconBg: '#EEF0F2',
              iconColor: '#5D646B',
              rowTitle: '权限清单与关于应用',
              rowSubtitle: '透明说明系统权限用途、技术架构与版本合规信息',
              trailingText: '合规说明 >',
              trailingColor: ThemeColors.INK_SECONDARY,
              trailingSize: 12,
              trailingMedium: false,
              topPad: 13,
              bottomPad: 14,
              onTap: (): void => {
                this.openAppInfo('permissions');
              }
            })
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)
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
          .border({ width: 1, color: this.palette().primaryBorder })
          .borderRadius(14)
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
        .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
        .padding({ left: 16, right: 16 })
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
  }
}

@Component
struct SettingsToggleRow {
  @Prop iconRes: Resource = $r('sys.symbol.eye');
  @Prop iconBg: string = '#EAF2FC';
  @Prop iconColor: string = '#2E66B2';
  @Prop rowTitle: string = '';
  @Prop rowSubtitle: string = '';
  @Prop isOn: boolean = false;
  @Prop accentColor: string = ThemeColors.VERMILION;
  @Prop topPad: number = 13;
  @Prop bottomPad: number = 13;
  onToggle: (nextOn: boolean) => void = (): void => {};

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(36)
          .height(36)
          .borderRadius(10)
          .backgroundColor(this.iconBg)
        SymbolGlyph(this.iconRes)
          .fontSize(18)
          .fontColor([this.iconColor])
      }
      .width(36)
      .height(36)
      .flexShrink(0)

      Column({ space: 2 }) {
        Text(this.rowTitle)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColors.INK_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.rowSubtitle)
          .fontSize(12)
          .fontColor(ThemeColors.INK_MUTED)
          .maxLines(2)
          .lineHeight(17)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: this.isOn })
        .selectedColor(this.accentColor)
        .flexShrink(0)
        .accessibilityText(`${this.rowTitle}，当前${this.isOn ? '已开启' : '已关闭'}`)
        .onChange((nextOn: boolean) => {
          this.onToggle(nextOn);
        })
    }
    .width('100%')
    .padding({ top: this.topPad, bottom: this.bottomPad })
    .alignItems(VerticalAlign.Center)
  }
}

@Component
struct SettingsActionRow {
  @Prop iconRes: Resource = $r('sys.symbol.eye');
  @Prop iconBg: string = '#EAF2FC';
  @Prop iconColor: string = '#2E66B2';
  @Prop rowTitle: string = '';
  @Prop rowSubtitle: string = '';
  @Prop trailingText: string = '>';
  @Prop trailingColor: string = ThemeColors.INK_MUTED;
  @Prop trailingSize: number = 14;
  @Prop trailingMedium: boolean = false;
  @Prop topPad: number = 13;
  @Prop bottomPad: number = 13;
  onTap: () => void = (): void => {};

  @Styles
  rowNormalStyle() {
    .opacity(1)
  }

  @Styles
  rowPressedStyle() {
    .opacity(0.68)
  }

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(36)
          .height(36)
          .borderRadius(10)
          .backgroundColor(this.iconBg)
        SymbolGlyph(this.iconRes)
          .fontSize(18)
          .fontColor([this.iconColor])
      }
      .width(36)
      .height(36)
      .flexShrink(0)

      Column({ space: 2 }) {
        Text(this.rowTitle)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColors.INK_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.rowSubtitle)
          .fontSize(12)
          .fontColor(ThemeColors.INK_MUTED)
          .maxLines(2)
          .lineHeight(17)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.trailingText)
        .fontSize(this.trailingSize)
        .fontWeight(this.trailingMedium ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.trailingColor)
        .maxLines(1)
        .flexShrink(0)
    }
    .width('100%')
    .padding({ top: this.topPad, bottom: this.bottomPad })
    .alignItems(VerticalAlign.Center)
    .stateStyles({
      normal: this.rowNormalStyle,
      pressed: this.rowPressedStyle
    })
    .onClick(() => {
      this.onTap();
    })
  }
}
