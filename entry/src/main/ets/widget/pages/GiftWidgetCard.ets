interface WidgetRouterParams {
  targetPage: string;
}

interface WidgetRouterAction {
  action: string;
  abilityName: string;
  params: WidgetRouterParams;
}

interface WidgetMessageParams {
  action: string;
}

interface WidgetMessageAction {
  action: string;
  params: WidgetMessageParams;
}

const widgetStorage: LocalStorage = new LocalStorage();

/**
 * 礼记·人情簿 鸿蒙桌面服务卡片（支持 2×2 紧凑视图与 2×4 宽屏双栏视图）
 * 严格遵循 ArkTS 卡片轻量化约束，零外部业务模块导入
 */
@Entry(widgetStorage)
@Component
struct GiftWidgetCard {
  @LocalStorageProp('yearLabel') yearLabel: string = '本年人情账';
  @LocalStorageProp('receivedText') receivedText: string = '¥0';
  @LocalStorageProp('givenText') givenText: string = '¥0';
  @LocalStorageProp('netText') netText: string = '¥0';
  @LocalStorageProp('pendingCount') pendingCount: number = 0;
  @LocalStorageProp('nextEventTitle') nextEventTitle: string = '近期暂无日程提醒';
  @LocalStorageProp('nextEventDate') nextEventDate: string = '点击快速记一笔';
  @LocalStorageProp('nextEventDaysText') nextEventDaysText: string = '礼记';
  @LocalStorageProp('isWide') isWide: boolean = true;

  private openAppPage(targetPage: string): void {
    const routerParams: WidgetRouterParams = {
      targetPage: targetPage
    };
    const actionPayload: WidgetRouterAction = {
      action: 'router',
      abilityName: 'EntryAbility',
      params: routerParams
    };
    postCardAction(this, actionPayload);
  }

  private triggerRefresh(): void {
    const msgParams: WidgetMessageParams = {
      action: 'refresh'
    };
    const actionPayload: WidgetMessageAction = {
      action: 'message',
      params: msgParams
    };
    postCardAction(this, actionPayload);
  }

  build() {
    Stack() {
      if (this.isWide) {
        // 2×4 新中式双栏服务卡片
        Row({ space: 10 }) {
          // 左栏：朱砂礼簿本年收支概览
          Column({ space: 6 }) {
            Row({ space: 6 }) {
              Text('礼')
                .width(20)
                .height(20)
                .textAlign(TextAlign.Center)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor('#B82925')
                .backgroundColor('#FCE9C2')
                .borderRadius(5)

              Text(this.yearLabel)
                .layoutWeight(1)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFF7E6')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }

            Column({ space: 2 }) {
              Text('净结余')
                .fontSize(10)
                .fontColor('#B8FFFFFF')
              Text(this.netText)
                .fontSize(19)
                .minFontSize(13)
                .maxFontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FCE9C2')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            Blank()

            Row({ space: 6 }) {
              Column({ space: 1 }) {
                Text('收礼')
                  .fontSize(10)
                  .fontColor('#A8FFFFFF')
                  .maxLines(1)
                Text(this.receivedText)
                  .fontSize(12)
                  .minFontSize(10)
                  .maxFontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Column({ space: 1 }) {
                Text('随礼')
                  .fontSize(10)
                  .fontColor('#A8FFFFFF')
                  .maxLines(1)
                Text(this.givenText)
                  .fontSize(12)
                  .minFontSize(10)
                  .maxFontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
          }
          .layoutWeight(1.05)
          .height('100%')
          .padding(10)
          .borderRadius(14)
          .linearGradient({
            angle: 135,
            colors: [
              ['#B82925', 0.0],
              ['#8C1B18', 1.0]
            ]
          })
          .alignItems(HorizontalAlign.Start)
          .onClick(() => {
            this.openAppPage('home');
          })

          // 右栏：近期日程倒计时 + 一键记账入口（各触控区独立兄弟节点，零嵌套点击冲突）
          Column({ space: 4 }) {
            Row({ space: 4 }) {
              Text(this.nextEventDaysText)
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor('#B82925')
                .backgroundColor('#FDF0EE')
                .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                .borderRadius(6)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1)
                .onClick(() => {
                  this.openAppPage('calendar');
                })

              Blank()

              Text('刷新')
                .fontSize(11)
                .fontColor('#6B5B53')
                .backgroundColor('#F3ECE0')
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(8)
                .maxLines(1)
                .flexShrink(0)
                .onClick(() => {
                  this.triggerRefresh();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            // 中间日程详情区域（点击跳转日程 Tab）
            Column({ space: 3 }) {
              Text(this.nextEventTitle)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor('#231A17')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              Text(this.nextEventDate)
                .fontSize(11)
                .fontColor('#6B5B53')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              if (this.pendingCount > 0) {
                Text(`待还人情 ${this.pendingCount} 笔`)
                  .fontSize(10)
                  .fontColor('#C87A19')
                  .maxLines(1)
              }
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Start)
            .onClick(() => {
              this.openAppPage('calendar');
            })

            Row({ space: 6 }) {
              Text('记随礼')
                .layoutWeight(1)
                .height(28)
                .textAlign(TextAlign.Center)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
                .backgroundColor('#276B59')
                .borderRadius(8)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .onClick(() => {
                  this.openAppPage('quick_give');
                })

              Text('记收礼')
                .layoutWeight(1)
                .height(28)
                .textAlign(TextAlign.Center)
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
                .backgroundColor('#B82925')
                .borderRadius(8)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .onClick(() => {
                  this.openAppPage('quick_receive');
                })
            }
            .width('100%')
          }
          .layoutWeight(1)
          .height('100%')
          .padding(10)
          .backgroundColor('#FFFFFF')
          .border({ width: 1, color: '#EAE1D3' })
          .borderRadius(14)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .height('100%')
        .padding(8)
        .backgroundColor('#F8F4EC')
      } else {
        // 2×2 紧凑新中式服务卡片（概览区与快捷记账按钮独立兄弟节点，零嵌套点击冲突）
        Column({ space: 4 }) {
          Column({ space: 4 }) {
            Row({ space: 4 }) {
              Text('礼记')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FCE9C2')
                .maxLines(1)
                .flexShrink(0)
              Blank()
              Text(this.nextEventDaysText)
                .fontSize(10)
                .fontColor('#FFFFFF')
                .backgroundColor('#33FFFFFF')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(6)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1)
            }
            .width('100%')

            Column({ space: 2 }) {
              Text('本年净结余')
                .fontSize(10)
                .fontColor('#B8FFFFFF')
                .maxLines(1)
              Text(this.netText)
                .fontSize(20)
                .minFontSize(13)
                .maxFontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFF7E6')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            Text(this.nextEventTitle)
              .fontSize(11)
              .fontColor('#E6FFFFFF')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .onClick(() => {
            this.openAppPage('home');
          })

          Row({ space: 6 }) {
            Text('+ 记一笔')
              .layoutWeight(1)
              .height(28)
              .textAlign(TextAlign.Center)
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor('#8C1B18')
              .backgroundColor('#FFF7E8')
              .borderRadius(8)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .onClick(() => {
                this.openAppPage('quick_give');
              })
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .padding(10)
        .linearGradient({
          angle: 135,
          colors: [
            ['#B82925', 0.0],
            ['#8C1B18', 1.0]
          ]
        })
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .height('100%')
  }
}
