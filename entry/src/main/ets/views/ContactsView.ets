import { GiftDirection } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { EmptyStateView } from '../components/EmptyStateView';
import { PrivacyMaskText } from '../components/PrivacyMaskText';
import { Contact, ContactLedgerSummary } from '../model/Contact';
import { GiftRecord } from '../model/GiftRecord';
import { ContactDetailParams, RecordEditorParams } from '../model/RouteParams';
import { APP_STORAGE_DATA_VERSION, APP_STORAGE_THEME_ID, AppStateService } from '../service/AppStateService';
import { AnalyticsEngine } from '../utils/AnalyticsEngine';
import { FormatUtil } from '../utils/FormatUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * 亲友往来档案视图（关系分组、双向收/送聚合、净差额与待还标注，嵌入合并后的「礼簿」页）
 */
@Component
export struct ContactsView {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @Prop showTitleHeader: boolean = true;
  @Prop bottomSafePadding: number = 38;

  @State selectedRelation: string = '全部';
  @State searchKeyword: string = '';
  @State sortMode: string = 'default'; // 'default' | 'total_desc' | 'net_desc' | 'net_asc' | 'recent_desc'
  @State allSummaries: ContactLedgerSummary[] = [];
  @State visibleSummaries: ContactLedgerSummary[] = [];
  @State totalPendingContacts: number = 0;

  private readonly relationTabs: string[] = ['全部', '亲戚', '朋友', '同事', '同学', '邻里', '长辈', '其他'];
  private searchTimer: number = -1;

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

  @Styles
  cardNormalStyle() {
    .scale({ x: 1, y: 1 })
    .opacity(1)
  }

  @Styles
  cardPressedStyle() {
    .scale({ x: 0.985, y: 0.985 })
    .opacity(0.86)
  }

  aboutToAppear(): void {
    this.refreshData();
  }

  aboutToDisappear(): void {
    this.clearSearchTimer();
  }

  private clearSearchTimer(): void {
    if (this.searchTimer >= 0) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
  }

  private scheduleSearchFilter(): void {
    this.clearSearchTimer();
    this.searchTimer = setTimeout(() => {
      this.searchTimer = -1;
      this.applyFiltersAndSort();
    }, MotionConstants.SEARCH_DEBOUNCE_MS);
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  private cycleSortMode(): void {
    if (this.sortMode === 'default') {
      this.sortMode = 'total_desc';
    } else if (this.sortMode === 'total_desc') {
      this.sortMode = 'net_desc';
    } else if (this.sortMode === 'net_desc') {
      this.sortMode = 'net_asc';
    } else if (this.sortMode === 'net_asc') {
      this.sortMode = 'recent_desc';
    } else {
      this.sortMode = 'default';
    }
    this.applyFiltersAndSort();
  }

  private getSortLabel(): string {
    if (this.sortMode === 'total_desc') {
      return '往来总额';
    }
    if (this.sortMode === 'net_desc') {
      return '收多于送';
    }
    if (this.sortMode === 'net_asc') {
      return '送多于收';
    }
    if (this.sortMode === 'recent_desc') {
      return '最近往来';
    }
    return '待还优先';
  }

  refreshData(): void {
    const service: AppStateService = AppStateService.getInstance();
    const contacts: Contact[] = service.getContacts();
    const records: GiftRecord[] = service.getRecords();
    const summaries: ContactLedgerSummary[] = AnalyticsEngine.computeContactSummaries(contacts, records);
    this.allSummaries = summaries;

    let pendingCount: number = 0;
    for (let i: number = 0; i < summaries.length; i++) {
      if (summaries[i].pendingRepayCount > 0) {
        pendingCount++;
      }
    }
    this.totalPendingContacts = pendingCount;
    this.applyFiltersAndSort();
  }

  private applyFiltersAndSort(): void {
    const kw: string = this.searchKeyword.trim().toLowerCase();
    const list: ContactLedgerSummary[] = this.allSummaries;
    const selRel: string = this.selectedRelation;
    const filtered: ContactLedgerSummary[] = [];
    for (let i: number = 0; i < list.length; i++) {
      const s: ContactLedgerSummary = list[i];
      if (selRel !== '全部' && s.contact.relationGroup !== selRel) {
        continue;
      }
      if (kw.length > 0) {
        const matchName: boolean = s.contact.name.toLowerCase().includes(kw);
        const matchNote: boolean = s.contact.note.toLowerCase().includes(kw);
        const matchRel: boolean = s.contact.relationGroup.toLowerCase().includes(kw);
        if (!matchName && !matchNote && !matchRel) {
          continue;
        }
      }
      filtered.push(s);
    }
    this.visibleSummaries = AnalyticsEngine.sortContactSummaries(filtered, this.sortMode);
  }

  private openContactDetail(contactId: string): void {
    const params: ContactDetailParams = { contactId: contactId };
    UiHelper.pushUrl(this.getUIContext(), 'pages/ContactDetailPage', params);
  }

  private getAvatarBg(relation: string): string {
    if (relation === '亲戚' || relation === '长辈') {
      return ThemeColors.VERMILION;
    }
    if (relation === '同事') {
      return ThemeColors.JADE;
    }
    if (relation === '同学') {
      return '#3D6A8A';
    }
    return ThemeColors.GOLD_DARK;
  }

  build() {
    Column() {
      if (this.showTitleHeader) {
        // 独立模式顶栏
        Row({ space: 10 }) {
          Column({ space: 2 }) {
            Text('亲友往来档案')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColors.INK_PRIMARY)
              .maxLines(1)
            Text(`共 ${this.allSummaries.length} 位亲友 · ${this.totalPendingContacts} 位有待还人情`)
              .fontSize(12)
              .fontColor(ThemeColors.INK_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button('+ 记往来')
            .height(34)
            .constraintSize({ maxWidth: 120 })
            .padding({ left: 12, right: 12 })
            .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 13 })
            .fontSize(13)
            .fontColor(ThemeColors.WHITE)
            .backgroundColor(this.palette().primary)
            .borderRadius(17)
            .onClick(() => {
              const params: RecordEditorParams = { presetDirection: GiftDirection.GIVE };
              UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
            })
        }
        .width('100%')
        .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
        .padding({ left: 16, right: 16, top: 14, bottom: 10 })
      } else {
        // 嵌入礼簿页时的紧凑统计提示行 + 排序切换
        Row({ space: 8 }) {
          Text(`共 ${this.allSummaries.length} 位 · ${this.totalPendingContacts} 位待还`)
            .layoutWeight(1)
            .fontSize(12)
            .fontColor(ThemeColors.INK_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(`${this.getSortLabel()} ▾`)
            .height(32)
            .textAlign(TextAlign.Center)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette().primary)
            .backgroundColor(ThemeColors.PAPER_CARD)
            .border({ width: 1, color: ThemeColors.PAPER_BORDER })
            .padding({ left: 10, right: 10 })
            .borderRadius(16)
            .maxLines(1)
            .flexShrink(0)
            .accessibilityText(`当前排序：${this.getSortLabel()}，点击切换`)
            .stateStyles({
              normal: this.tapNormalStyle,
              pressed: this.tapPressedStyle
            })
            .onClick(() => {
              this.cycleSortMode();
            })
        }
        .width('100%')
        .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
        .padding({ left: 16, right: 16, top: 2, bottom: 8 })
        .alignItems(VerticalAlign.Center)
      }

      // 搜索与关系分组胶囊
      Column({ space: 10 }) {
        Row({ space: 6 }) {
          TextInput({ placeholder: '搜索亲友姓名、关系或备注...', text: this.searchKeyword })
            .layoutWeight(1)
            .height(38)
            .maxLength(60)
            .fontSize(14)
            .fontColor(ThemeColors.INK_PRIMARY)
            .placeholderColor(ThemeColors.INK_MUTED)
            .backgroundColor(Color.Transparent)
            .padding({ left: 4, right: 4 })
            .onChange((val: string) => {
              this.searchKeyword = val;
              this.scheduleSearchFilter();
            })

          if (this.searchKeyword.length > 0) {
            Text('清空')
              .height(34)
              .textAlign(TextAlign.Center)
              .fontSize(12)
              .fontColor(ThemeColors.INK_MUTED)
              .padding({ left: 8, right: 6 })
              .onClick(() => {
                this.clearSearchTimer();
                this.searchKeyword = '';
                this.applyFiltersAndSort();
              })
          }
        }
        .width('100%')
        .padding({ left: 10, right: 10 })
        .backgroundColor(ThemeColors.PAPER_CARD)
        .border({ width: 1, color: ThemeColors.PAPER_BORDER })
        .borderRadius(12)
        .alignItems(VerticalAlign.Center)

        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.relationTabs, (rel: string) => {
              Text(rel)
                .fontSize(13)
                .fontWeight(this.selectedRelation === rel ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.selectedRelation === rel ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                .backgroundColor(this.selectedRelation === rel ? this.palette().primary : ThemeColors.PAPER_CARD)
                .border({
                  width: 1,
                  color: this.selectedRelation === rel ? this.palette().primary : ThemeColors.PAPER_BORDER
                })
                .padding({ left: 13, right: 13, top: 6, bottom: 6 })
                .borderRadius(16)
                .stateStyles({
                  normal: this.tapNormalStyle,
                  pressed: this.tapPressedStyle
                })
                .onClick(() => {
                  if (this.selectedRelation === rel) {
                    return;
                  }
                  this.selectedRelation = rel;
                  this.applyFiltersAndSort();
                })
            }, (rel: string): string => `rel_${rel}_${this.themeId}_${this.selectedRelation === rel ? 1 : 0}`)
          }
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
      .padding({ left: 16, right: 16, bottom: 10 })

      // 亲友列表（虚拟化 List，支持大数量亲友档案流畅滚动）
      if (this.visibleSummaries.length === 0) {
        Scroll() {
          Column({ space: 10 }) {
            EmptyStateView({
              sealChar: '友',
              title: this.allSummaries.length === 0 ? '还没有亲友档案' : '暂无匹配的亲友档案',
              subtitle: this.allSummaries.length === 0
                ? '记账时输入亲友姓名会自动建立双向人情往来档案'
                : '请尝试更换搜索关键词或切换关系分组',
              actionLabel: '去记一笔',
              onAction: (): void => {
                const params: RecordEditorParams = { presetDirection: GiftDirection.GIVE };
                UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
              }
            })
          }
          .width('100%')
          .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
          .padding({ left: 16, right: 16, bottom: this.bottomSafePadding })
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring)
        .scrollBar(BarState.Off)
      } else {
        List({ space: 10 }) {
          ForEach(this.visibleSummaries, (item: ContactLedgerSummary) => {
            ListItem() {
              Column({ space: 10 }) {
                Row({ space: 10 }) {
                  // 姓氏印章圆形头像
                  Stack({ alignContent: Alignment.Center }) {
                    Column()
                      .width(44)
                      .height(44)
                      .borderRadius(22)
                      .backgroundColor(this.getAvatarBg(item.contact.relationGroup))
                    Text(FormatUtil.getAvatarChar(item.contact.name))
                      .fontSize(18)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColors.WHITE)
                  }
                  .width(44)
                  .height(44)
                  .flexShrink(0)

                  Column({ space: 4 }) {
                    Row({ space: 5 }) {
                      Text(item.contact.name)
                        .fontSize(16)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(ThemeColors.INK_PRIMARY)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .flexShrink(1)

                      Text(item.contact.relationGroup)
                        .fontSize(11)
                        .fontColor(ThemeColors.INK_SECONDARY)
                        .backgroundColor(ThemeColors.PAPER_SURFACE)
                        .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                        .borderRadius(6)
                        .maxLines(1)
                        .flexShrink(0)

                      if (item.pendingRepayCount > 0) {
                        Text(`待还${item.pendingRepayCount}`)
                          .fontSize(10)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(ThemeColors.AMBER)
                          .backgroundColor(ThemeColors.AMBER_SOFT)
                          .padding({ left: 5, right: 5, top: 2, bottom: 2 })
                          .borderRadius(6)
                          .maxLines(1)
                          .flexShrink(0)
                      }
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)

                    Text(item.lastEventDate.length > 0
                      ? `最近：${item.lastEventDate} · ${item.lastCategory}（共 ${item.recordCount} 笔）`
                      : (item.contact.note.length > 0 ? item.contact.note : '暂无往来记录'))
                      .fontSize(12)
                      .fontColor(ThemeColors.INK_MUTED)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  Column({ space: 2 }) {
                    Text('净往来')
                      .fontSize(11)
                      .fontColor(ThemeColors.INK_MUTED)
                      .maxLines(1)
                    PrivacyMaskText({
                      amount: item.netBalance,
                      mode: 'net',
                      textFontSize: 16,
                      minTextFontSize: 11,
                      textColor: item.netBalance >= 0 ? ThemeColors.VERMILION : ThemeColors.JADE,
                      textFontWeight: FontWeight.Bold
                    })
                  }
                  .constraintSize({ maxWidth: 104 })
                  .flexShrink(0)
                  .alignItems(HorizontalAlign.End)
                }
                .width('100%')

                // 双向收礼 / 随礼明细栏（标签与金额上下排布，320vp 窄屏不截断大额数字）
                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Text('收TA礼')
                      .fontSize(11)
                      .fontColor(ThemeColors.INK_MUTED)
                      .maxLines(1)
                    PrivacyMaskText({
                      amount: item.totalReceived,
                      mode: 'plain',
                      textFontSize: 14,
                      minTextFontSize: 10,
                      textColor: ThemeColors.VERMILION,
                      textFontWeight: FontWeight.Medium
                    })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  Column({ space: 2 }) {
                    Text('送TA礼')
                      .fontSize(11)
                      .fontColor(ThemeColors.INK_MUTED)
                      .maxLines(1)
                    PrivacyMaskText({
                      amount: item.totalGiven,
                      mode: 'plain',
                      textFontSize: 14,
                      minTextFontSize: 10,
                      textColor: ThemeColors.JADE,
                      textFontWeight: FontWeight.Medium
                    })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  Text('查看详情 >')
                    .fontSize(12)
                    .fontColor(ThemeColors.GOLD_DARK)
                    .maxLines(1)
                    .flexShrink(0)
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                .padding({ top: 8 })
                .border({ width: { top: 1 }, color: ThemeColors.DIVIDER })
              }
              .width('100%')
              .padding(14)
              .backgroundColor(ThemeColors.PAPER_CARD)
              .border({ width: 1, color: ThemeColors.PAPER_BORDER })
              .borderRadius(14)
              .stateStyles({
                normal: this.cardNormalStyle,
                pressed: this.cardPressedStyle
              })
              .onClick(() => {
                this.openContactDetail(item.contact.id);
              })
            }
          }, (item: ContactLedgerSummary): string => `${item.contact.id}_${item.contact.updatedAt}_${item.recordCount}_${item.totalReceived}_${item.totalGiven}_${item.netBalance}_${item.pendingRepayCount}`)
        }
        .width('100%')
        .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
        .layoutWeight(1)
        .padding({ left: 16, right: 16, bottom: this.bottomSafePadding })
        .edgeEffect(EdgeEffect.Spring)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeColors.PAPER_BG)
  }
}
