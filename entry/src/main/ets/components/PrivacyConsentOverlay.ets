import { ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { AppInfoParams } from '../model/RouteParams';
import { APP_STORAGE_THEME_ID, AppStateService } from '../service/AppStateService';
import { UiHelper } from '../utils/UiHelper';
import { SealBadge } from './SealBadge';

/**
 * 首次启动《隐私政策与用户协议》合规同意弹窗（满足华为应用市场《审核指南》第 7.5 项）
 * - 支持应用内纯离线直达阅读完整《隐私政策与用户协议》及《系统权限清单》
 * - 明确提供「不同意并退出」（调用 terminateSelf 退出）与「同意并继续」双选项
 * - 采用 Stack 独立遮罩层阻断底层页面点击穿透，内部零嵌套 .onClick 冲突
 */
@Component
export struct PrivacyConsentOverlay {
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @State isSubmitting: boolean = false;
  onAccepted: () => void = (): void => {};

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  private openPolicySection(section: string): void {
    const params: AppInfoParams = { section: section };
    UiHelper.pushUrl(this.getUIContext(), 'pages/AppInfoPage', params);
  }

  private handleDecline(): void {
    UiHelper.terminateAbility(this.getUIContext());
  }

  private handleAccept(): void {
    if (this.isSubmitting) {
      return;
    }
    this.isSubmitting = true;
    AppStateService.getInstance().acceptPrivacyConsent().then(() => {
      this.isSubmitting = false;
      this.onAccepted();
    }).catch(() => {
      this.isSubmitting = false;
      this.onAccepted();
    });
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 独立遮罩层：拦截外部空白点击，杜绝误触底层页面且与弹窗卡片零嵌套点击冲突
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColors.DIALOG_MASK)
        .onClick(() => {
          // 吞掉遮罩点击事件，用户必须明确选择「同意并继续」或「不同意并退出」
        })

      // 居中合规弹窗卡片（适配 360vp 窄屏与平板大屏）
      Column({ space: 0 }) {
        // 顶部新中式宣纸抬头
        Column({ space: 8 }) {
          SealBadge({
            sealText: '礼',
            accentColor: this.palette().primary,
            badgeSize: 44,
            filled: true
          })

          Text('隐私政策与用户协议提示')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.INK_PRIMARY)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text('《礼记·人情簿》 · 纯本地离线隐私守护')
            .fontSize(12)
            .fontColor(ThemeColors.INK_MUTED)
            .textAlign(TextAlign.Center)
            .maxLines(1)
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 20, bottom: 12 })
        .alignItems(HorizontalAlign.Center)

        Divider().color(ThemeColors.DIVIDER)

        // 中部可滚动正文区（固定 maxHeight 保障小屏/大字号下底部双按钮永不裁切）
        Scroll() {
          Column({ space: 10 }) {
            Text() {
              Span('欢迎使用《礼记·人情簿》！我们高度重视您的个人信息与隐私安全。在您开始使用前，请仔细阅读并充分理解')
                .fontSize(13)
                .fontColor(ThemeColors.INK_PRIMARY)
              Span('《隐私政策与用户协议》')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette().primary)
                .decoration({ type: TextDecorationType.Underline, color: this.palette().primary })
                .onClick(() => {
                  this.openPolicySection('privacy');
                })
              Span('的全部内容：')
                .fontSize(13)
                .fontColor(ThemeColors.INK_PRIMARY)
            }
            .lineHeight(20)

            Column({ space: 8 }) {
              Text('1. 纯本地离线存储：您录入的礼簿、亲友档案、礼金明细与日程提醒均仅保存在您本机 HarmonyOS 应用沙箱中。本应用未申请网络权限，无自有服务器、无账号登录、无广告且零第三方 SDK。')
                .fontSize(12.5)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(19)

              Text('2. 最小必要权限：本应用仅在您主动开启人脸/指纹解锁或设置日程提醒时，按需使用生物识别认证（ACCESS_BIOMETRIC）与系统后台代理提醒（PUBLISH_AGENT_REMINDER）两项普通权限。')
                .fontSize(12.5)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(19)

              Text('3. 数据完全自主可控：您可随时导出 JSON/CSV 备份或一键清空本地记录；是否开启华为云备份与手机克隆完全由您在系统「云空间」中自主管理。')
                .fontSize(12.5)
                .fontColor(ThemeColors.INK_SECONDARY)
                .lineHeight(19)
            }
            .width('100%')
            .padding(12)
            .backgroundColor(ThemeColors.PAPER_SURFACE)
            .borderRadius(12)
            .alignItems(HorizontalAlign.Start)

            // 显眼可点击的离线完整协议与权限清单入口（独立兄弟行，零嵌套点击冲突）
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Text('阅读完整《隐私政策与用户协议》')
                  .layoutWeight(1)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette().primary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text('查看 >')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.palette().primary)
              }
              .width('100%')
              .height(40)
              .padding({ left: 12, right: 12 })
              .backgroundColor(this.palette().primarySoft)
              .borderRadius(10)
              .alignItems(VerticalAlign.Center)
              .accessibilityText('打开隐私政策与用户协议')
              .onClick(() => {
                this.openPolicySection('privacy');
              })

              Row({ space: 8 }) {
                Text('查看《系统权限使用清单》')
                  .layoutWeight(1)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.JADE_DARK)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text('查看 >')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.JADE_DARK)
              }
              .width('100%')
              .height(40)
              .padding({ left: 12, right: 12 })
              .backgroundColor(ThemeColors.JADE_SOFT)
              .borderRadius(10)
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.openPolicySection('permissions');
              })
            }
            .width('100%')

            Text('点击「同意并继续」即表示您已阅读并同意上述《隐私政策与用户协议》；若您不同意，可点击「不同意并退出」关闭应用。')
              .fontSize(12)
              .fontColor(ThemeColors.INK_MUTED)
              .lineHeight(18)
          }
          .width('100%')
          .padding({ left: 18, right: 18, top: 14, bottom: 14 })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .flexShrink(1)
        .constraintSize({ maxHeight: 320 })
        .scrollBar(BarState.Auto)

        Divider().color(ThemeColors.DIVIDER)

        // 底部双按钮操作栏（明确提供「不同意并退出」与「同意并继续」）
        Row({ space: 10 }) {
          Button('不同意并退出')
            .layoutWeight(1)
            .height(44)
            .padding({ left: 6, right: 6 })
            .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 13 })
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColors.INK_SECONDARY)
            .backgroundColor(ThemeColors.PAPER_SURFACE)
            .borderRadius(12)
            .onClick(() => {
              this.handleDecline();
            })

          Button('同意并继续')
            .layoutWeight(1.2)
            .height(44)
            .padding({ left: 6, right: 6 })
            .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 13 })
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.WHITE)
            .backgroundColor(this.palette().primary)
            .enabled(!this.isSubmitting)
            .opacity(this.isSubmitting ? 0.65 : 1)
            .borderRadius(12)
            .onClick(() => {
              this.handleAccept();
            })
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 14, bottom: 16 })
      }
      .width('90%')
      .constraintSize({ maxWidth: 380, maxHeight: '92%' })
      .backgroundColor(ThemeColors.PAPER_CARD)
      .border({ width: 1, color: ThemeColors.PAPER_BORDER })
      .borderRadius(20)
      .shadow({ radius: 24, color: '#40000000', offsetY: 8 })
    }
    .width('100%')
    .height('100%')
  }
}
