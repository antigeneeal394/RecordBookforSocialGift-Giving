import { ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { APP_STORAGE_THEME_ID } from '../service/AppStateService';
import { BiometricAuthOutcome, PrivacyService } from '../service/PrivacyService';
import { SealBadge } from './SealBadge';

/**
 * 新中式应用隐私锁全屏蒙层（严格遵循生物识别开关 + 4 位应用 PIN 密码键盘 + 主题联动）
 */
@Component
export struct PrivacyLockOverlay {
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @State pinInput: string = '';
  @State errorMessage: string = '';
  @State biometricEnabled: boolean = false;
  onUnlocked: () => void = (): void => {};

  private biometricBusy: boolean = false;
  private readonly pinSlots: number[] = [0, 1, 2, 3];
  private readonly keypadRows: string[][] = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['生物', '0', '删除']
  ];

  @Styles
  keyNormalStyle() {
    .scale({ x: 1, y: 1 })
    .opacity(1)
  }

  @Styles
  keyPressedStyle() {
    .scale({ x: 0.92, y: 0.92 })
    .opacity(0.82)
  }

  aboutToAppear(): void {
    this.biometricEnabled = PrivacyService.getInstance().getSettings().biometricEnabled;
    if (this.biometricEnabled) {
      this.triggerBiometric();
    }
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  private triggerBiometric(): void {
    if (this.biometricBusy) {
      return;
    }
    this.biometricBusy = true;
    PrivacyService.getInstance().authenticateWithSystemBiometric('验证身份以打开礼记·人情簿')
      .then((outcome: BiometricAuthOutcome) => {
        this.biometricBusy = false;
        if (outcome.success) {
          this.errorMessage = '';
          this.onUnlocked();
        } else {
          this.errorMessage = outcome.message;
        }
      }).catch(() => {
        this.biometricBusy = false;
        this.errorMessage = '生物识别验证异常，请使用 4 位隐私密码';
      });
  }

  private handleKeyPress(key: string): void {
    if (key === '生物') {
      if (this.biometricEnabled) {
        this.triggerBiometric();
      } else {
        this.errorMessage = '未开启生物识别解锁，请输入 4 位隐私密码';
      }
      return;
    }
    if (key === '删除') {
      if (this.pinInput.length > 0) {
        this.pinInput = this.pinInput.substring(0, this.pinInput.length - 1);
      }
      this.errorMessage = '';
      return;
    }
    if (this.pinInput.length >= 4) {
      return;
    }
    this.pinInput += key;
    this.errorMessage = '';
    if (this.pinInput.length === 4) {
      if (PrivacyService.getInstance().verifyPinCode(this.pinInput)) {
        this.pinInput = '';
        this.onUnlocked();
      } else {
        this.errorMessage = '密码不正确，请重新输入';
        this.pinInput = '';
      }
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // 全屏不透明底层背景板：拦截空白处触摸，防止穿透到底层页面且不与上层按键形成嵌套点击
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColors.PAPER_BG)
        .onClick(() => {
          // 吞掉背景空白处点击，彻底阻断底层交互穿透
        })

      Scroll() {
        Column() {
          Column({ space: 12 }) {
            SealBadge({
              sealText: '礼',
              accentColor: this.palette().primary,
              badgeSize: 64,
              filled: true
            })

            Text('礼记 · 人情簿')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)

            Text('已启用隐私锁，请验证后查看账本')
              .fontSize(13)
              .fontColor(ThemeColors.INK_SECONDARY)

            Row({ space: 18 }) {
              ForEach(this.pinSlots, (dotIndex: number) => {
                Column()
                  .width(14)
                  .height(14)
                  .backgroundColor(dotIndex < this.pinInput.length ? this.palette().primary : Color.Transparent)
                  .border({
                    width: 1.5,
                    color: dotIndex < this.pinInput.length ? this.palette().primary : ThemeColors.GOLD
                  })
                  .borderRadius(7)
              }, (dotIndex: number): string => `dot_${dotIndex}_${dotIndex < this.pinInput.length ? 1 : 0}_${this.themeId}`)
            }
            .margin({ top: 18 })

            Text(this.errorMessage.length > 0 ? this.errorMessage : '请输入 4 位隐私密码')
              .fontSize(13)
              .fontColor(this.errorMessage.length > 0 ? ThemeColors.VERMILION : ThemeColors.INK_MUTED)
              .textAlign(TextAlign.Center)
              .padding({ left: 24, right: 24 })
              .margin({ top: 8 })
          }
          .margin({ top: 32 })
          .alignItems(HorizontalAlign.Center)

          Column({ space: 12 }) {
            ForEach(this.keypadRows, (row: string[], rowIndex: number) => {
              Row({ space: 16 }) {
                ForEach(row, (key: string) => {
                  Button(key)
                    .layoutWeight(1)
                    .constraintSize({ minWidth: 52, maxWidth: 78 })
                    .height(56)
                    .padding({ left: 4, right: 4 })
                    .labelStyle({
                      maxLines: 1,
                      overflow: TextOverflow.Ellipsis,
                      minFontSize: key.length > 1 ? 11 : 18,
                      maxFontSize: key.length > 1 ? 14 : 23
                    })
                    .fontSize(key.length > 1 ? 14 : 23)
                    .fontWeight(key.length > 1 ? FontWeight.Medium : FontWeight.Bold)
                    .fontColor(
                      key === '生物' && !this.biometricEnabled
                        ? ThemeColors.INK_MUTED
                        : (key.length > 1 ? this.palette().primary : ThemeColors.INK_PRIMARY)
                    )
                    .backgroundColor(
                      key === '生物' && !this.biometricEnabled
                        ? ThemeColors.PAPER_SURFACE
                        : (key.length > 1 ? this.palette().primarySoft : ThemeColors.PAPER_CARD)
                    )
                    .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                    .borderRadius(28)
                    .accessibilityText(key === '生物' ? '使用生物识别解锁' : (key === '删除' ? '删除一位密码' : `数字${key}`))
                    .stateStyles({
                      normal: this.keyNormalStyle,
                      pressed: this.keyPressedStyle
                    })
                    .onClick(() => {
                      this.handleKeyPress(key);
                    })
                }, (key: string): string => `k_${rowIndex}_${key}_${this.themeId}_${this.biometricEnabled ? 1 : 0}`)
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
            }, (row: string[], rowIndex: number): string => `row_${rowIndex}_${this.themeId}_${this.biometricEnabled ? 1 : 0}`)
          }
          .width('100%')
          .constraintSize({ maxWidth: 304 })
          .padding({ left: 20, right: 20 })
          .margin({ top: 24, bottom: 32 })
        }
        .width('100%')
        .constraintSize({ minHeight: '100%' })
        .justifyContent(FlexAlign.SpaceBetween)
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}
