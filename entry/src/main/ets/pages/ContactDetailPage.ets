import { AppConstants, GiftDirection } from '../constants/AppConstants';
import { MotionConstants } from '../constants/MotionConstants';
import { LayoutConstants, ThemeColors, ThemePalette, ThemePalettes } from '../constants/ThemeConstants';
import { EmptyStateView } from '../components/EmptyStateView';
import { GiftRecordRow } from '../components/GiftRecordRow';
import { PrivacyLockOverlay } from '../components/PrivacyLockOverlay';
import { PrivacyMaskText } from '../components/PrivacyMaskText';
import { Contact } from '../model/Contact';
import { GiftRecord } from '../model/GiftRecord';
import { ContactDetailParams, RecordEditorParams } from '../model/RouteParams';
import {
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_DATA_VERSION,
  APP_STORAGE_THEME_ID,
  AppStateService
} from '../service/AppStateService';
import { FormatUtil } from '../utils/FormatUtil';
import { UiHelper } from '../utils/UiHelper';

/**
 * 亲友双向人情往来档案详情页
 */
@Entry
@Component
struct ContactDetailPage {
  @StorageProp(APP_STORAGE_DATA_VERSION) @Watch('refreshData') dataVersion: number = 0;
  @StorageProp(APP_STORAGE_THEME_ID) themeId: string = ThemePalettes.DEFAULT_ID;
  @StorageLink(APP_STORAGE_APP_LOCKED) isAppLocked: boolean = false;

  @State contactId: string = '';
  @State contact: Contact = new Contact();
  @State records: GiftRecord[] = [];
  @State totalReceived: number = 0;
  @State totalGiven: number = 0;
  @State netBalance: number = 0;

  @State editingProfile: boolean = false;
  @State editName: string = '';
  @State editRelation: string = '朋友';
  @State editPhone: string = '';
  @State editNote: string = '';
  @State saving: boolean = false;

  private pageScroller: Scroller = new Scroller();
  private togglingIds: Set<string> = new Set<string>();
  private readonly relationRows: string[][] = AppConstants.chunkStrings(AppConstants.RELATION_GROUPS, 4);

  aboutToAppear(): void {
    const rawParams: Object | undefined | null = UiHelper.getParams(this.getUIContext());
    if (rawParams !== undefined && rawParams !== null) {
      const params: ContactDetailParams = rawParams as ContactDetailParams;
      this.contactId = params.contactId;
    }
    this.refreshData();
  }

  onBackPress(): boolean {
    return this.isAppLocked;
  }

  private palette(): ThemePalette {
    return ThemePalettes.get(this.themeId);
  }

  refreshData(): void {
    if (this.contactId.length === 0) {
      return;
    }
    const service: AppStateService = AppStateService.getInstance();
    const found: Contact | null = service.getContactById(this.contactId);
    if (found !== null) {
      this.contact = found;
    }

    const allRecords: GiftRecord[] = service.getRecords();
    const cid: string = this.contactId;
    const cname: string = this.contact.name;
    const matched: GiftRecord[] = [];
    let recSum: number = 0;
    let givSum: number = 0;
    for (let i: number = 0; i < allRecords.length; i++) {
      const r: GiftRecord = allRecords[i];
      if (r.contactId === cid || (cname.length > 0 && r.contactName === cname)) {
        matched.push(r);
        if (r.direction === GiftDirection.RECEIVE) {
          recSum += r.amount;
        } else {
          givSum += r.amount;
        }
      }
    }
    this.records = matched;
    this.totalReceived = Math.round(recSum * 100) / 100;
    this.totalGiven = Math.round(givSum * 100) / 100;
    this.netBalance = Math.round((recSum - givSum) * 100) / 100;
  }

  private openEditProfile(): void {
    this.editName = this.contact.name;
    this.editRelation = this.contact.relationGroup;
    this.editPhone = this.contact.phone;
    this.editNote = this.contact.note;
    this.editingProfile = true;
    MotionConstants.scrollToTopSmooth(this.pageScroller);
  }

  @State deleting: boolean = false;

  private saveProfile(): void {
    if (this.saving || this.deleting) {
      return;
    }
    const nameClean: string = this.editName.trim();
    if (nameClean.length === 0) {
      UiHelper.showToast(this.getUIContext(), '姓名不能为空');
      return;
    }
    this.saving = true;
    const updated: Contact = this.contact.clone();
    updated.name = nameClean;
    updated.relationGroup = this.editRelation;
    updated.phone = this.editPhone.trim();
    updated.note = this.editNote.trim();
    AppStateService.getInstance().saveContact(updated).then((saved: Contact) => {
      this.saving = false;
      this.contactId = saved.id;
      this.contact = saved;
      this.editingProfile = false;
      UiHelper.showToast(this.getUIContext(), '亲友档案已更新');
    }).catch(() => {
      this.saving = false;
      UiHelper.showToast(this.getUIContext(), '保存档案失败，请重试');
    });
  }

  private confirmDeleteContact(): void {
    if (this.contact.id.length === 0 || this.deleting || this.saving) {
      return;
    }
    UiHelper.showConfirmDialog(
      this.getUIContext(),
      '删除亲友档案',
      `确认删除「${this.contact.name}」的档案吗？已记录的礼金往来明细不会被删除，将完整保留在总账中。`,
      '确认删除',
      ThemeColors.VERMILION,
      () => {
        if (this.deleting) {
          return;
        }
        this.deleting = true;
        AppStateService.getInstance().deleteContact(this.contact.id).then(() => {
          UiHelper.showToast(this.getUIContext(), '已删除该亲友档案');
          UiHelper.back(this.getUIContext());
        }).catch(() => {
          this.deleting = false;
          UiHelper.showToast(this.getUIContext(), '删除档案失败，请重试');
        });
      }
    );
  }

  private openQuickRecord(direction: GiftDirection): void {
    const params: RecordEditorParams = {
      presetDirection: direction,
      presetContactId: this.contact.id,
      presetContactName: this.contact.name,
      presetRelationGroup: this.contact.relationGroup
    };
    UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
  }

  build() {
    Stack() {
      Column() {
      // 顶栏
      Row() {
        Row() {
          Text('< 返回')
            .width(68)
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

          Text('亲友往来详情')
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontSize(17)
            .minFontSize(14)
            .maxFontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColors.INK_PRIMARY)

          Text(this.editingProfile ? '收起' : '编辑资料')
            .width(72)
            .height(44)
            .textAlign(TextAlign.End)
            .fontSize(14)
            .minFontSize(11)
            .maxFontSize(14)
            .fontColor(this.palette().primary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .onClick(() => {
              if (this.editingProfile) {
                this.editingProfile = false;
              } else {
                this.openEditProfile();
              }
            })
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

      Scroll(this.pageScroller) {
        Column({ space: 14 }) {
          // 亲友主资料卡
          Column({ space: 14 }) {
            Row({ space: 14 }) {
              Stack({ alignContent: Alignment.Center }) {
                Column()
                  .width(52)
                  .height(52)
                  .borderRadius(26)
                  .backgroundColor(this.palette().primary)
                Text(FormatUtil.getAvatarChar(this.contact.name))
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.WHITE)
              }
              .width(52)
              .height(52)
              .flexShrink(0)

              Column({ space: 4 }) {
                Row({ space: 8 }) {
                  Text(this.contact.name)
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColors.INK_PRIMARY)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .flexShrink(1)
                  Text(this.contact.relationGroup)
                    .fontSize(12)
                    .fontColor(this.palette().primary)
                    .backgroundColor(this.palette().primarySoft)
                    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                    .borderRadius(8)
                    .maxLines(1)
                    .flexShrink(0)
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                if (this.contact.phone.length > 0) {
                  Text(`电话：${this.contact.phone}`)
                    .fontSize(12)
                    .fontColor(ThemeColors.INK_SECONDARY)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                if (this.contact.note.length > 0) {
                  Text(this.contact.note)
                    .fontSize(12)
                    .fontColor(ThemeColors.INK_MUTED)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')

            // 三栏双向统计
            Row() {
              Column({ space: 4 }) {
                Text('收到TA的礼金').fontSize(11).fontColor(ThemeColors.INK_MUTED).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                PrivacyMaskText({
                  amount: this.totalReceived,
                  mode: 'plain',
                  textFontSize: 16,
                  minTextFontSize: 11,
                  textColor: ThemeColors.VERMILION,
                  textFontWeight: FontWeight.Bold
                })
              }
              .layoutWeight(1)
              .padding({ left: 2, right: 2 })
              .alignItems(HorizontalAlign.Center)

              Column().width(1).height(30).backgroundColor(ThemeColors.DIVIDER)

              Column({ space: 4 }) {
                Text('送给TA的礼金').fontSize(11).fontColor(ThemeColors.INK_MUTED).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                PrivacyMaskText({
                  amount: this.totalGiven,
                  mode: 'plain',
                  textFontSize: 16,
                  minTextFontSize: 11,
                  textColor: ThemeColors.JADE,
                  textFontWeight: FontWeight.Bold
                })
              }
              .layoutWeight(1)
              .padding({ left: 2, right: 2 })
              .alignItems(HorizontalAlign.Center)

              Column().width(1).height(30).backgroundColor(ThemeColors.DIVIDER)

              Column({ space: 4 }) {
                Text('人情净差额').fontSize(11).fontColor(ThemeColors.INK_MUTED).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                PrivacyMaskText({
                  amount: this.netBalance,
                  mode: 'net',
                  textFontSize: 16,
                  minTextFontSize: 11,
                  textColor: this.netBalance >= 0 ? ThemeColors.VERMILION : ThemeColors.JADE,
                  textFontWeight: FontWeight.Bold
                })
              }
              .layoutWeight(1)
              .padding({ left: 2, right: 2 })
              .alignItems(HorizontalAlign.Center)
            }
            .width('100%')
            .padding({ top: 10, bottom: 6 })
            .border({ width: { top: 1 }, color: ThemeColors.DIVIDER })

            // 快捷双向记账按钮
            Row({ space: 10 }) {
              Button('给TA随礼 / 回礼')
                .layoutWeight(1)
                .height(40)
                .padding({ left: 8, right: 8 })
                .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 13 })
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.WHITE)
                .backgroundColor(ThemeColors.JADE)
                .borderRadius(10)
                .onClick(() => {
                  this.openQuickRecord(GiftDirection.GIVE);
                })

              Button('记TA送我的礼')
                .layoutWeight(1)
                .height(40)
                .padding({ left: 8, right: 8 })
                .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis, minFontSize: 10, maxFontSize: 13 })
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColors.WHITE)
                .backgroundColor(ThemeColors.VERMILION)
                .borderRadius(10)
                .onClick(() => {
                  this.openQuickRecord(GiftDirection.RECEIVE);
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeColors.PAPER_CARD)
          .border({ width: 1, color: ThemeColors.PAPER_BORDER })
          .borderRadius(16)

          // 编辑资料面板（暖米金框独立底色，与上方静态资料卡明确区分）
          if (this.editingProfile) {
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                Text('编辑亲友档案')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(ThemeColors.INK_PRIMARY)
                  .layoutWeight(1)
                Text('编辑中')
                  .fontSize(11)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColors.GOLD_DARK)
                  .backgroundColor(ThemeColors.GOLD_SOFT)
                  .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                  .borderRadius(8)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              TextInput({ placeholder: '亲友姓名', text: this.editName })
                .height(40)
                .maxLength(50)
                .backgroundColor(ThemeColors.PAPER_CARD)
                .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                .borderRadius(10)
                .padding({ left: 12, right: 12 })
                .onChange((v: string) => {
                  this.editName = v;
                })

              Column({ space: 8 }) {
                ForEach(this.relationRows, (row: string[], rIdx: number) => {
                  Row({ space: 6 }) {
                    ForEach(row, (rel: string) => {
                      Text(rel)
                        .layoutWeight(1)
                        .constraintSize({ minHeight: 34 })
                        .padding({ left: 2, right: 2, top: 4, bottom: 4 })
                        .textAlign(TextAlign.Center)
                        .fontSize(12)
                        .minFontSize(10)
                        .maxFontSize(12)
                        .fontWeight(this.editRelation === rel ? FontWeight.Bold : FontWeight.Normal)
                        .fontColor(this.editRelation === rel ? ThemeColors.WHITE : ThemeColors.INK_SECONDARY)
                        .backgroundColor(this.editRelation === rel ? this.palette().primary : ThemeColors.PAPER_SURFACE)
                        .borderRadius(10)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .onClick(() => {
                          this.editRelation = rel;
                        })
                    }, (rel: string): string => `er_${rel}_${this.editRelation === rel ? 1 : 0}_${this.themeId}`)

                    ForEach(AppConstants.buildSpacerIndices(row.length, 4), (spIdx: number) => {
                      Column()
                        .layoutWeight(1)
                        .height(34)
                    }, (spIdx: number): string => `er_sp_${rIdx}_${spIdx}`)
                  }
                  .width('100%')
                }, (_row: string[], rIdx: number): string => `er_row_${rIdx}_${this.editRelation}_${this.themeId}`)
              }
              .width('100%')

              TextInput({ placeholder: '联系电话（选填）', text: this.editPhone })
                .height(40)
                .maxLength(30)
                .type(InputType.PhoneNumber)
                .backgroundColor(ThemeColors.PAPER_CARD)
                .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                .borderRadius(10)
                .padding({ left: 12, right: 12 })
                .onChange((v: string) => {
                  this.editPhone = v;
                })

              TextInput({ placeholder: '亲友备注（如：大学室友、大舅家）', text: this.editNote })
                .height(40)
                .maxLength(300)
                .backgroundColor(ThemeColors.PAPER_CARD)
                .border({ width: 1, color: ThemeColors.PAPER_BORDER })
                .borderRadius(10)
                .padding({ left: 12, right: 12 })
                .onChange((v: string) => {
                  this.editNote = v;
                })

              Row({ space: 10 }) {
                Button(this.deleting ? '正在删除...' : '删除档案')
                  .layoutWeight(1)
                  .height(40)
                  .padding({ left: 8, right: 8 })
                  .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
                  .fontSize(13)
                  .fontColor(ThemeColors.VERMILION)
                  .backgroundColor(ThemeColors.VERMILION_SOFT)
                  .enabled(!this.saving && !this.deleting)
                  .opacity((this.saving || this.deleting) ? 0.65 : 1)
                  .borderRadius(10)
                  .onClick(() => {
                    this.confirmDeleteContact();
                  })

                Button(this.saving ? '正在保存...' : '保存档案修改')
                  .layoutWeight(2)
                  .height(40)
                  .padding({ left: 8, right: 8 })
                  .labelStyle({ maxLines: 1, overflow: TextOverflow.Ellipsis })
                  .fontSize(14)
                  .fontColor(ThemeColors.WHITE)
                  .backgroundColor(this.palette().primary)
                  .enabled(!this.saving && !this.deleting)
                  .opacity((this.saving || this.deleting) ? 0.65 : 1)
                  .borderRadius(10)
                  .onClick(() => {
                    this.saveProfile();
                  })
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .backgroundColor(ThemeColors.EDITOR_PANEL_BG)
            .border({ width: 1.5, color: ThemeColors.GOLD })
            .borderRadius(16)
            .alignItems(HorizontalAlign.Start)
            .transition(TransitionEffect.OPACITY.animation({ duration: MotionConstants.PANEL_MS, curve: Curve.FastOutSlowIn }))
          }

          // 双向时间线
          Row() {
            Row({ space: 6 }) {
              Column().width(3).height(15).borderRadius(2).backgroundColor(ThemeColors.GOLD)
              Text('往来时间线')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColors.INK_PRIMARY)
            }
            Blank()
            Text(`共 ${this.records.length} 笔`)
              .fontSize(12)
              .fontColor(ThemeColors.INK_MUTED)
          }
          .width('100%')

          if (this.records.length === 0) {
            EmptyStateView({
              sealChar: '礼',
              title: '尚无与该亲友的往来记录',
              subtitle: '点击上方按钮记录第一笔收礼或随礼'
            })
          } else {
            Column({ space: 10 }) {
              ForEach(this.records, (rec: GiftRecord) => {
                GiftRecordRow({
                  record: rec,
                  onRowClick: (item: GiftRecord): void => {
                    const params: RecordEditorParams = { recordId: item.id };
                    UiHelper.pushUrl(this.getUIContext(), 'pages/RecordEditorPage', params);
                  },
                  onToggleRepay: (item: GiftRecord): void => {
                    if (this.togglingIds.has(item.id)) {
                      return;
                    }
                    this.togglingIds.add(item.id);
                    AppStateService.getInstance().toggleRepayStatus(item.id).then(() => {
                      this.togglingIds.delete(item.id);
                    }).catch(() => {
                      this.togglingIds.delete(item.id);
                      UiHelper.showToast(this.getUIContext(), '更新还礼状态失败，请重试');
                    });
                  }
                })
              }, (rec: GiftRecord): string => `${rec.id}_${rec.updatedAt}_${rec.repayStatus}`)
            }
            .width('100%')
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: LayoutConstants.MAX_CONTENT_WIDTH })
        .padding({ left: 16, right: 16, top: 14, bottom: 28 })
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
