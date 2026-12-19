import { common } from '@kit.AbilityKit';
import { ThemeColors } from '../constants/ThemeConstants';
import { BackupImportSummary, BackupPayload, PrivacySettings } from '../model/SettingsModel';
import {
  APP_STORAGE_AMOUNT_MASKED,
  APP_STORAGE_DATA_VERSION,
  AppStateService
} from '../service/AppStateService';
import { BackupService } from '../service/BackupService';
import { BiometricAuthOutcome, PrivacyService } from '../service/PrivacyService';
import { UiHelper } from '../utils/UiHelper';

/**
 * 数据备份与隐私保护中心（JSON 全量备份/恢复、CSV 表格导出/导入、4位 PIN 锁、系统生物识别、金额脱敏）
 */
@Entry
@Component
struct BackupPrivacyPage {
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshCounts') dataVersion: number = 0;

  @State appLockEnabled: boolean = false;
  @State biometricEnabled: boolean = false;
  @State biometricSupported: boolean = false;
  @State hasPin: boolean = false;

  @State showPinSetup: boolean = false;
  @State newPin: string = '';
  @State confirmPin: string = '';

  @State bookCount: number = 0;
  @State contactCount: number = 0;
  @State recordCount: number = 0;
  @State reminderCount: number = 0;
  @State statusBanner: string = '';

  aboutToAppear(): void {
    this.refreshState();
  }

  refreshCounts(): void {
    const app: AppStateService = AppStateService.getInstance();
    this.bookCount = app.getBooks().length;
    this.contactCount = app.getContacts().length;
    this.recordCount = app.getRecords().length;
    this.reminderCount = app.getReminders().length;
  }

  private refreshState(): void {
    const privacy: PrivacyService = PrivacyService.getInstance();
    const settings: PrivacySettings = privacy.getSettings();
    this.appLockEnabled = settings.appLockEnabled;
    this.biometricEnabled = settings.biometricEnabled;
    this.hasPin = privacy.hasPinConfigured();
    this.biometricSupported = privacy.isBiometricSupported();
    this.refreshCounts();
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
      this.refreshState();
      UiHelper.showToast(this.getUIContext(), nextOn ? '已开启应用隐私锁' : '已关闭应用隐私锁');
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
      this.refreshState();
      UiHelper.showToast(this.getUIContext(), '4 位隐私密码设置成功，隐私锁已开启');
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
        UiHelper.showToast(this.getUIContext(), '请先设置并开启 4 位隐私密码');
        return;
      }
      this.biometricEnabled = true;
      PrivacyService.getInstance().authenticateWithSystemBiometric('验证生物特征以启用快捷解锁')
        .then((outcome: BiometricAuthOutcome) => {
          if (outcome.success) {
            PrivacyService.getInstance().setBiometricEnabled(true).then(() => {
              this.refreshState();
              UiHelper.showToast(this.getUIContext(), '已启用系统生物识别解锁');
            });
          } else {
            this.biometricEnabled = false;
            UiHelper.showToast(this.getUIContext(), outcome.message);
          }
        });
    } else {
      PrivacyService.getInstance().setBiometricEnabled(false).then(() => {
        this.refreshState();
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
        this.statusBanner = `JSON 全量备份已导出（${payload.books.length} 个礼簿，${payload.records.length} 笔往来）`;
        UiHelper.showToast(this.getUIContext(), 'JSON 备份导出成功');
      }
    }).catch((err: Error) => {
      UiHelper.showToast(this.getUIContext(), err.message);
    });
  }

  private handleImportJson(replaceExisting: boolean): void {
    const context: common.UIAbilityContext | null = UiHelper.getAbilityContext(this.getUIContext());
    if (context === null) {
      UiHelper.showToast(this.getUIContext(), '无法获取应用上下文，请重试');
      return;
    }
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.pickTextFile(context, ['.json']).then((rawText: string | null) => {
      if (rawText === null) {
        return;
      }
      AppStateService.getInstance().importJsonBackup(rawText, replaceExisting)
        .then((summary: BackupImportSummary) => {
          this.statusBanner =
            `已导入：${summary.booksCount} 个礼簿 · ${summary.contactsCount} 位亲友 · ${summary.recordsCount} 笔礼金 · ${summary.remindersCount} 条提醒`;
          UiHelper.showToast(this.getUIContext(), 'JSON 备份恢复完成');
        })
        .catch((err: Error) => {
          UiHelper.showToast(this.getUIContext(), `解析失败：${err.message}`);
        });
    }).catch((err: Error) => {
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
    AppStorage.setOrCreate('suppress_next_relock', true);
    BackupService.exportCsvRecords(context, app.getRecords(), app.getBooks()).then((uri: string) => {
      if (uri.length > 0) {
        this.statusBanner = `CSV 礼金明细已导出（共 ${this.recordCount} 笔，UTF-8 BOM 编码可直接用 Excel/WPS 打开）`;
        UiHelper.showToast(this.getUIContext(), 'CSV 表格导出成功');
      }
    }).catch((err: Error) => {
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
        this.statusBanner = `CSV 导入成功：新增 ${summary.recordsCount} 笔记录，跳过 ${summary.skippedCount} 行无效数据`;
        UiHelper.showToast(this.getUIContext(), `成功导入 ${summary.recordsCount} 笔记录`);
      }).catch((err: Error) => {
        UiHelper.showToast(this.getUIContext(), `导入失败：${err.message}`);
      });
    }).catch((err: Error) => {
      UiHelper.showToast(this.getUIContext(), err.message);
    });
  }

  private confirmClearAll(): void {
    UiHelper.showConfirmDialog(
      this.getUIContext(),
      '清空全部本地数据',
      '此操作将清除所有礼簿、亲友、礼金明细及提醒，建议先导出 JSON 备份。确定清空吗？',
      '确认清空',
      ThemeColors.VERMILION,
      () => {
        AppStateService.getInstance().clearAllDataWithoutSeed().then(() => {
          this.statusBanner = '本地账本数据已清空';
          UiHelper.showToast(this.getUIContext(), '已清空全部本地数据');
        });
      }
    );
  }

  private handleSeedSample(): void {
    AppStateService.getInstance().seedSampleData().then(() => {
      this.statusBanner = '已载入体验示例礼簿与人情往来记录';
      UiHelper.showToast(this.getUIContext(), '示例数据已载入');
    });
  }

  build() {
    Column() {
      // 顶栏
      Row() {
        Text('< 返回')
          .width(72)
          .height(44)
          .textAlign(TextAlign.Start)
          .fontSize(15)
          .fontColor(ThemeColors.INK_SECONDARY)
          .onClick(() => {
            UiHelper.back(this.getUIContext());
          })

        Text('隐私保护与数据备份')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.INK_PRIMARY)

        Row()
          .width(72)
          .height(44)
      }
      .width('100%')
      .height(52)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(ThemeColors.PAPER_CARD)
      .border({ width: { bottom: 1 }, color: ThemeColors.PAPER_BORDER })

      Scroll() {
        Column({ space: 14 }) {
          // 本地账本数据统计摘要
          Row() {
            Column({ space: 2 }) {
              Text(`${this.bookCount}`).fontSize(18).fontWeight(FontWeight.Bold).fontColor(ThemeColors.VERMILION)
              Text('收礼礼簿').fontSize(11).fontColor(ThemeColors.INK_MUTED)
            }.layoutWeight(1)

            Column({ space: 2 }) {
              Text(`${this.contactCount}`).fontSize(18).fontWeight(FontWeight.Bold).fontColor(ThemeColors.INK_PRIMARY)
              Text('亲友档案').fontSize(11).fontColor(ThemeColors.INK_MUTED)
            }.layoutWeight(1)

            Column({ space: 2 }) {
              Text(`${this.recordCount}`).fontSize(18).fontWeight(FontWeight.Bold).fontColor(ThemeColors.JADE)
              Text('礼金明细').fontSize(11).fontColor(ThemeColors.INK_MUTED)
            }.layoutWeight(1)

            Column({ space: 2 }) {
              Text(`${this.reminderCount}`).fontSize(18).fontWeight(FontWeight.Bold).fontColor(ThemeColors.GOLD_DARK)
              Text('喜事提醒').fontSize(11).fontColor(ThemeColors.INK_MUTED)
            }.layoutWeight(1)
          }
          .width('100%')
          .padding(14)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(14)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })

          if (this.statusBanner.length > 0) {
            Text(this.statusBanner)
              .width('100%')
              .fontSize(12)
              .fontColor(ThemeColors.JADE)
              .backgroundColor(ThemeColors.JADE_SOFT)
              .padding(12)
              .borderRadius(10)
          }

          // 隐私锁与金额脱敏区
          Column({ space: 4 }) {
            Text('隐私与访问安全')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)
              .padding({ top: 10, bottom: 6 })

            Row() {
              Column({ space: 2 }) {
                Text('金额脱敏开关').fontSize(14).fontWeight(FontWeight.Medium).fontColor(ThemeColors.INK_PRIMARY)
                Text('隐藏所有具体礼金数值，适合公开场合翻阅').fontSize(12).fontColor(ThemeColors.INK_MUTED)
              }
              .layoutWeight(1)
              .padding({ right: 12 })
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.amountMasked })
                .selectedColor(ThemeColors.VERMILION)
                .onChange((isOn: boolean) => {
                  AppStateService.getInstance().setAmountMasked(isOn);
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 10, bottom: 10 })

            Divider().color(ThemeColors.DIVIDER)

            Row() {
              Column({ space: 2 }) {
                Text('应用密码锁（4 位 PIN）').fontSize(14).fontWeight(FontWeight.Medium).fontColor(ThemeColors.INK_PRIMARY)
                Text('启动或后台切回时验证密码，采用加盐 SHA-256 本地存储').fontSize(12).fontColor(ThemeColors.INK_MUTED)
              }
              .layoutWeight(1)
              .padding({ right: 12 })
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.appLockEnabled })
                .selectedColor(ThemeColors.VERMILION)
                .onChange((isOn: boolean) => {
                  this.handleToggleAppLock(isOn);
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 10, bottom: 10 })

            if (this.hasPin) {
              Row() {
                Text('修改 4 位隐私密码')
                  .fontSize(13)
                  .fontColor(ThemeColors.VERMILION)
                Blank()
                Text('设置 >')
                  .fontSize(13)
                  .fontColor(ThemeColors.VERMILION)
              }
              .width('100%')
              .padding({ top: 10, bottom: 12 })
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
                  .backgroundColor(ThemeColors.PAPER_BG)
                  .borderRadius(10)
                  .padding({ left: 12, right: 12 })
                  .onChange((v: string) => {
                    this.newPin = v;
                  })

                TextInput({ placeholder: '再次确认 4 位数字密码', text: this.confirmPin })
                  .height(40)
                  .type(InputType.Password)
                  .maxLength(4)
                  .backgroundColor(ThemeColors.PAPER_BG)
                  .borderRadius(10)
                  .padding({ left: 12, right: 12 })
                  .onChange((v: string) => {
                    this.confirmPin = v;
                  })

                Row({ space: 10 }) {
                  Button('取消')
                    .layoutWeight(1)
                    .height(38)
                    .fontSize(13)
                    .fontColor(ThemeColors.INK_SECONDARY)
                    .backgroundColor(ThemeColors.PAPER_SURFACE)
                    .borderRadius(8)
                    .onClick(() => {
                      this.showPinSetup = false;
                    })
                  Button('保存密码')
                    .layoutWeight(2)
                    .height(38)
                    .fontSize(13)
                    .fontColor(ThemeColors.WHITE)
                    .backgroundColor(ThemeColors.VERMILION)
                    .borderRadius(8)
                    .onClick(() => {
                      this.handleSavePin();
                    })
                }
                .width('100%')
              }
              .width('100%')
              .padding(12)
              .backgroundColor(ThemeColors.VERMILION_SOFT)
              .borderRadius(12)
              .margin({ bottom: 8 })
            }

            Divider().color(ThemeColors.DIVIDER)

            Row() {
              Column({ space: 2 }) {
                Text('系统生物识别解锁（人脸 / 指纹）').fontSize(14).fontWeight(FontWeight.Medium).fontColor(ThemeColors.INK_PRIMARY)
                Text(this.biometricSupported
                  ? '调用 HarmonyOS 系统认证控件快捷解锁'
                  : '当前设备未检测到已录入的人脸/指纹，可使用 PIN 密码锁')
                  .fontSize(12)
                  .fontColor(ThemeColors.INK_MUTED)
              }
              .layoutWeight(1)
              .padding({ right: 12 })
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: this.biometricEnabled })
                .selectedColor(ThemeColors.VERMILION)
                .onChange((isOn: boolean) => {
                  this.handleToggleBiometric(isOn);
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .padding({ top: 10, bottom: 12 })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // JSON & CSV 备份导入导出区
          Column({ space: 10 }) {
            Column({ space: 2 }) {
              Text('离线数据备份与迁移（纯本地，不上云）')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
              Text('JSON 包含全部收礼礼簿、亲友档案、礼金明细与喜事提醒')
                .fontSize(12)
                .fontColor(ThemeColors.INK_MUTED)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            Button('导出 JSON 全量备份')
              .width('100%')
              .height(44)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColors.WHITE)
              .backgroundColor(ThemeColors.VERMILION)
              .borderRadius(12)
              .onClick(() => {
                this.handleExportJson();
              })

            Row({ space: 10 }) {
              Button('合并导入 JSON')
                .layoutWeight(1)
                .height(40)
                .padding({ left: 8, right: 8 })
                .fontSize(13)
                .fontColor(ThemeColors.VERMILION)
                .backgroundColor(ThemeColors.VERMILION_SOFT)
                .borderRadius(10)
                .onClick(() => {
                  this.handleImportJson(false);
                })

              Button('覆盖恢复 JSON')
                .layoutWeight(1)
                .height(40)
                .padding({ left: 8, right: 8 })
                .fontSize(13)
                .fontColor(ThemeColors.AMBER)
                .backgroundColor(ThemeColors.AMBER_SOFT)
                .borderRadius(10)
                .onClick(() => {
                  UiHelper.showConfirmDialog(
                    this.getUIContext(),
                    '覆盖恢复备份',
                    '覆盖恢复将先清空当前本地记录，再导入所选 JSON 备份文件，确定继续吗？',
                    '选择备份文件',
                    ThemeColors.VERMILION,
                    () => {
                      this.handleImportJson(true);
                    }
                  );
                })
            }
            .width('100%')

            Divider().color(ThemeColors.DIVIDER).margin({ top: 4, bottom: 4 })

            Row({ space: 10 }) {
              Button('导出 CSV 表格')
                .layoutWeight(1)
                .height(42)
                .padding({ left: 8, right: 8 })
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.WHITE)
                .backgroundColor(ThemeColors.JADE)
                .borderRadius(10)
                .onClick(() => {
                  this.handleExportCsv();
                })

              Button('从 CSV 批量导入')
                .layoutWeight(1)
                .height(42)
                .padding({ left: 8, right: 8 })
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.JADE)
                .backgroundColor(ThemeColors.JADE_SOFT)
                .borderRadius(10)
                .onClick(() => {
                  this.handleImportCsv();
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)

          // 示例数据与重置区
          Column({ space: 10 }) {
            Text('体验数据与重置')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            Row({ space: 10 }) {
              Button('载入示例体验数据')
                .layoutWeight(1)
                .height(40)
                .padding({ left: 8, right: 8 })
                .fontSize(13)
                .fontColor(ThemeColors.GOLD_DARK)
                .backgroundColor(ThemeColors.GOLD_SOFT)
                .borderRadius(10)
                .onClick(() => {
                  this.handleSeedSample();
                })

              Button('清空全部数据')
                .layoutWeight(1)
                .height(40)
                .padding({ left: 8, right: 8 })
                .fontSize(13)
                .fontColor(ThemeColors.VERMILION)
                .backgroundColor(ThemeColors.VERMILION_SOFT)
                .borderRadius(10)
                .onClick(() => {
                  this.confirmClearAll();
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .borderRadius(16)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .alignItems(HorizontalAlign.Start)
          .margin({ bottom: 28 })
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
