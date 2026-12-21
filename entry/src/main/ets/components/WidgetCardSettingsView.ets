import { uiFont } from '../service/AppearanceService';
import { HapticService } from '../service/HapticService';
import { WidgetService } from '../service/WidgetService';
import { ChipStore } from '../service/ChipStore';
import { QuickPrompt } from '../service/QuickPrompts';
import {
  CardFont, chipFont, emptySnapshot, noteFont, noteLines, SIZE_LABELS, WIDGET_KEY_CHIP_SIZE,
  WIDGET_KEY_NOTE_SIZE, WidgetChipData, WidgetSnapshot
} from '../widget/WidgetModel';
import { NoteDao } from '../data/NoteDao';
import { NoteItem } from '../model/MemoryModel';
import { SETTING_CARD_GAP } from './SettingsKit';

/**
 * 「我的 → 系统设置 → 桌面卡片」的二级页：**便签卡与快捷提问卡共用这一个组件**。
 *
 * 为什么两张卡要共享：它们除了预览形状和一句说明，其余内容完全一样
 * （怎么放到桌面、现在放了几张、点卡片会回到这里）。复制两份必然出现「只改了一处」。
 *
 * 这一页存在的唯一理由：**卡片上点一下就能进来**。桌面卡片点进来 → 切到设置 Tab → 打开这一页，
 * 用户在这里能看清「我现在这张卡显示的是什么、怎么换」，而不是在桌面上抓瞎。
 */
@Component
export struct WidgetCardSettingsView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 'note' = 便签卡（4×2）· 'chip' = 快捷提问卡（4×2） */
  @Prop kind: string = 'note';
  /** 点的是桌面上哪一张卡（formId）。空 = 从菜单进来的，作用于全局默认 */
  @Prop cardId: string = '';
  /** 点「调整胶囊」：交给 SettingsView 切到胶囊编辑页 */
  onOpenChips: () => void = (): void => {};

  @State snap: WidgetSnapshot = emptySnapshot();
  @State formCount: number = 0;
  @State chips: WidgetChipData[] = [];
  /** 这张卡显示的那条便签（0 = 自动） */
  @State pinnedId: number = 0;
  /** 「换一条」展开了没 */
  @State showPick: boolean = false;
  /** 可选的便签（最近 20 条，够挑；再多就得做搜索了） */
  @State notes: NoteItem[] = [];
  /** 字号档位 0~3（小 / 标准 / 大 / 特大），预览和桌面用的是同一个值 */
  @State sizeIdx: number = 1;

  aboutToAppear(): void {
    this.reload().catch((): void => {});
  }

  async reload(): Promise<void> {
    // 预览直接读快照：和桌面显示的是同一份数据，不存在「预览好看、桌面不对」
    this.snap = await WidgetService.preview();
    this.formCount = await WidgetService.countForms();
    // 针对具体某张卡时读它自己的 pin，否则读全局默认
    this.pinnedId = await WidgetService.pinOf(this.cardId);
    this.sizeIdx = this.isNote() ? this.snap.noteSize : this.snap.chipSize;
    // 和桌面卡同一口径：开关打开的、按打开顺序取前四只
    const list: QuickPrompt[] = await ChipStore.loadForCard(4);
    const out: WidgetChipData[] = [];
    for (const c of list) {
      out.push({ id: c.id, label: c.label });
    }
    this.chips = out;
  }

  /** 展开「换一条」时按需查库：不展开就不查，进这一页不该为了一个没打开的列表付出代价 */
  private openPicker(): void {
    HapticService.tap();
    this.showPick = !this.showPick;
    if (!this.showPick) {
      return;
    }
    new NoteDao().listAll(20).then((items: NoteItem[]): void => {
      this.notes = items;
    }).catch((): void => {});
  }

  /** 选定了某一条：写进偏好并立刻推卡片，收起列表 */
  private async pickNote(n: NoteItem): Promise<void> {
    const id: number = n.id !== undefined ? n.id : 0;
    if (id <= 0) {
      return;
    }
    HapticService.confirm();
    await WidgetService.setPinFor(this.cardId, id);
    this.showPick = false;
    await this.reload();
  }

  /** 改回自动：卡片回到「置顶优先，其次最近改过」 */
  private async clearPin(): Promise<void> {
    HapticService.tap();
    await WidgetService.setPinFor(this.cardId, 0);
    await this.reload();
  }

  /**
   * 改字号。
   * 立刻写偏好并 sync：桌面上的卡片是另一个进程，不推一次它不会自己变。
   * 预览这边靠 this.snap 重读 —— 因为挂断前先给了 sizeIdx，界面先动，数据随后到，
   * 不会出现「点了一下没反应」。
   */
  private async applySize(i: number): Promise<void> {
    if (i === this.sizeIdx) {
      return;
    }
    HapticService.tap();
    this.sizeIdx = i;
    await WidgetService.setSize(this.isNote() ? WIDGET_KEY_NOTE_SIZE : WIDGET_KEY_CHIP_SIZE, i);
    await this.reload();
  }

  /** 预览用的字号：**和桌面完全同一套数值**，不乘应用内的字体缩放 */
  private noteFit(): CardFont {
    return noteFont(this.sizeIdx);
  }

  private chipFit(): number {
    return chipFont(this.sizeIdx);
  }

  /** 便签卡现在显示的是哪一条 */
  private pinnedLabel(): string {
    if (this.pinnedId > 0 && this.snap.noteTitle.length > 0) {
      return '正在显示：' + this.snap.noteTitle;
    }
    if (this.pinnedId > 0 && this.snap.noteId > 0) {
      // 无标题便签：标题是空的，用正文开头代替，不然这里会显示成「正在显示：」
      const body: string = this.snap.noteBody.replace(/\n/g, ' ');
      return '正在显示：' + (body.length > 12 ? body.substring(0, 12) + '…' : body);
    }
    if (this.pinnedId > 0) {
      return '已固定一条便签，但它可能已被删除 —— 桌面会回落到自动';
    }
    return '自动：置顶优先；没有置顶就显示最近改过的那一条';
  }

  private f(n: number): number {
    return uiFont(n);
  }

  private isNote(): boolean {
    return this.kind === 'note';
  }

  /** 步骤里要写的是**桌面卡片列表里那个名字**（form_config 的 displayName），不是这一页的标题 */
  private cardName(): string {
    return this.isNote() ? '便签' : '快捷提问';
  }

  private sizeText(): string {
    return '4×2';
  }

  build() {
    Column({ space: SETTING_CARD_GAP }) {
      // ── 预览 ────────────────────────────────────────────────
      Column({ space: 10 }) {
        Text('它就是桌面上那张卡')
          .fontSize(this.f(12)).fontColor('#8C8C8C')
          .width('100%')
        Row() {
          if (this.isNote()) {
            this.notePreview()
          } else {
            this.chipPreview()
          }
        }
        .width('100%').justifyContent(FlexAlign.Center)
      }
      .width('100%').padding({ left: 16, right: 16, top: 14, bottom: 16 })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // ── 怎么放到桌面 ───────────────────────────────────────
      Column({ space: 10 }) {
        Text('怎么放到桌面')
          .fontSize(this.f(15)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont)
          .width('100%')
        this.step('1', '长按桌面空白处，点「服务卡片」')
        this.step('2', '在卡片列表里找到 MemoAI')
        this.step('3', '选「' + this.cardName() + '」，拖到桌面')
        Text('已经放在桌面上时，点那张卡任意位置就会回到这一页。')
          .fontSize(this.f(11)).fontColor('#9A9A9A').lineHeight(17)
          .width('100%').margin({ top: 2 })
        if (this.isNote()) {
          // 多张便签卡是这页最容易被忽略的能力：步骤里说清楚，不然用户会以为只能放一张
          Text('想同时看几条？同一个「便签」可以反复拖到桌面，放几张都行；每张卡在下面单独选它显示哪一条。')
            .fontSize(this.f(11)).fontColor('#9A9A9A').lineHeight(17)
            .width('100%')
        }
      }
      .width('100%').padding(16)
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // ── 显示什么 ───────────────────────────────────────────
      Column({ space: 10 }) {
        Row() {
          Text(this.cardId.length > 0 && this.isNote() ? '这张卡显示什么' : '显示什么')
            .fontSize(this.f(15)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont)
          Blank()
          Text(this.sizeText())
            .fontSize(this.f(10)).fontColor('#3E7153')
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor('#EDF3EF').borderRadius(7)
        }
        .width('100%')

        if (this.isNote()) {
          // 现在显示的是哪一条：固定的那条 / 自动回落，两种状态要一眼能分清
          Row({ space: 7 }) {
            Row()
              .width(6).height(6).borderRadius(3)
              .backgroundColor(this.pinnedId > 0 ? '#3E7153' : '#C4C8C5')
              .margin({ top: 6 })
            Text(this.pinnedLabel())
              .fontSize(this.f(12)).fontColor('#666666').lineHeight(18)
              .layoutWeight(1).maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%').alignItems(VerticalAlign.Top)

          Row({ space: 8 }) {
            this.linkButton(this.showPick ? '收起' : '换一条', (): void => { this.openPicker(); })
            if (this.pinnedId > 0) {
              this.linkButton('改回自动', (): void => { this.clearPin(); })
            }
            this.linkButton('打开便签', (): void => {
              // 设置页不能直接切 Tab：交给 Index 的 navTab 通道，和对话空态「去配置」同一条路
              AppStorage.setOrCreate('navTab', 1);
            })
          }
          .width('100%')

          if (this.showPick) {
            // 就近选，不跳去便签页：用户在调卡片，跳走再回来是两段路
            Scroll() {
              Column({ space: 6 }) {
                if (this.notes.length === 0) {
                  Text('还没有便签，先去便签页写一条')
                    .fontSize(this.f(11)).fontColor('#B3B3B3').padding(12)
                }
                ForEach(this.notes, (n: NoteItem) => {
                  Row({ space: 8 }) {
                    Column({ space: 2 }) {
                      Text(n.title.length > 0 ? n.title : '无标题')
                        .fontSize(this.f(12)).fontColor('#232323').fontFamily(this.interfaceFont)
                        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                      Text(n.content)
                        .fontSize(this.f(10)).fontColor('#9A9A9A')
                        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                    }
                    .layoutWeight(1).alignItems(HorizontalAlign.Start)
                    if (this.snap.noteId === n.id) {
                      Text('显示中')
                        .fontSize(this.f(9)).fontColor('#2E5F43').fontFamily(this.interfaceFont)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .backgroundColor('#FFFFFF').borderRadius(6)
                    }
                  }
                  .width('100%').padding({ left: 10, right: 10, top: 8, bottom: 8 })
                  .backgroundColor(this.snap.noteId === n.id ? '#EDF3EF' : '#F7F9F8')
                  .borderRadius(9)
                  .alignItems(VerticalAlign.Center)
                  .accessibilityRole(AccessibilityRoleType.BUTTON)
                  .accessibilityText('让桌面便签卡显示：' + n.title)
                  .onClick((): void => { this.pickNote(n); })
                }, (n: NoteItem, index: number) => String(n.id) + '_' + String(index) + '_' + n.title)
              }
              .width('100%')
            }
            .width('100%')
            .constraintSize({ maxHeight: 250 })
            .scrollBar(BarState.Auto)
            .align(Alignment.Top)
          }
        } else {
          Text('显示「顺序」页右侧开关打开的前四只，按打开先后摆。点「调整胶囊」拨开关挑哪几只上卡；关掉的不会出现在这里。')
            .fontSize(this.f(12)).fontColor('#666666').lineHeight(19)
            .width('100%')
          this.linkButton('调整胶囊', (): void => { this.onOpenChips(); })
        }

        // ── 字号 ─────────────────────────────────────────────
        // 放在「显示什么」里：字号就是「显示成什么样」，单独开一块反而显得琐碎
        Column({ space: 8 }) {
          Row() {
            Text('字号')
              .fontSize(this.f(12)).fontColor('#232323').fontFamily(this.interfaceFont)
            Blank()
            Text(SIZE_LABELS[this.sizeIdx] !== undefined ? SIZE_LABELS[this.sizeIdx] : '标准')
              .fontSize(this.f(11)).fontColor('#3E7153')
          }
          .width('100%')

          Row({ space: 6 }) {
            ForEach(SIZE_LABELS, (label: string, i: number) => {
              Text(label)
                .fontSize(this.f(12))
                .fontColor(this.sizeIdx === i ? '#2E5F43' : '#8C8C8C')
                .fontWeight(this.sizeIdx === i ? FontWeight.Medium : FontWeight.Normal)
                .textAlign(TextAlign.Center)
                .layoutWeight(1)
                .height(34)
                .borderRadius(9)
                .backgroundColor(this.sizeIdx === i ? '#ECFDF5' : '#F4F6F4')
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .accessibilityText('字号' + label)
                .onClick((): void => { this.applySize(i); })
            }, (label: string, i: number) => label + String(i))
          }
          .width('100%')

          if (this.isNote()) {
            // 说明一句，否则用户会以为「把标题也调大了」：
            // 1.11 起标题固定当一行浅灰引言，字号只作用在正文上。
            Text('字号只管正文；标题固定为一行浅灰引言，不再跟着放大。')
              .fontSize(this.f(11)).fontColor('#9A9A9A').lineHeight(16)
              .width('100%')
          }
        }
        .width('100%')
        .margin({ top: 2 })
      }
      .width('100%').padding(16)
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // ── 状态 ───────────────────────────────────────────────
      Row({ space: 8 }) {
        Row()
          .width(6).height(6).borderRadius(3)
          .backgroundColor(this.formCount > 0 ? '#3E7153' : '#C4C8C5')
        Text(this.statusText())
          .fontSize(this.f(11)).fontColor('#8C8C8C').layoutWeight(1)
      }
      .width('100%').padding({ left: 16, right: 16, top: 4 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    /**
     * 这里原来还挂着 `.padding({ left: 16, right: 16, bottom: 96 })`。
     *
     * 左右各 16 是早期自成一套时留下的 —— 外层子页容器（SettingsView）已经给了
     * 16 的页边距，再叠一次，卡片的左右边距就变成 32，比其它所有设置页窄一圈，
     * 在「系统设置 → 桌面便签卡 / 快捷提问卡」里一眼就能看出不是同一套版式。
     * 底部那 96 同理：容器现在留 140 避让悬浮导航，这里再留就是双份。
     * 1.17 起左右与底部留白统一交给容器，本页只负责纵向间距。
     */
    .alignItems(HorizontalAlign.Start)
  }

  private statusText(): string {
    if (this.formCount <= 0) {
      return '桌面上还没有 MemoAI 的卡片';
    }
    return '桌面上有 ' + String(this.formCount) + ' 张 MemoAI 卡片';
  }

  @Builder
  step(no: string, text: string) {
    Row({ space: 10 }) {
      Text(no)
        .fontSize(this.f(10)).fontColor('#3E7153')
        .width(18).height(18).borderRadius(9)
        .backgroundColor('#EDF3EF')
        .textAlign(TextAlign.Center)
      Text(text)
        .fontSize(this.f(12)).fontColor('#666666').layoutWeight(1)
        .lineHeight(18)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  linkButton(label: string, action: () => void) {
    Row() {
      Text(label)
        .fontSize(this.f(13)).fontColor('#2E5F43').fontFamily(this.interfaceFont).fontWeight(FontWeight.Medium)
    }
    .height(38)
    .padding({ left: 16, right: 16 })
    .borderRadius(12)
    .backgroundColor('#EDF3EF')
    .justifyContent(FlexAlign.Center)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(label)
    .onClick((): void => {
      HapticService.tap();
      action();
    })
  }

  /**
   * 便签卡预览。
   * 尺寸、内边距、字号全部**照抄桌面那张卡**（含 noteFont 的档位），
   * 所以这里看到的换行位置就是桌面上的换行位置。
   * 固定高 141、四周裁切：字号调到特大时宁可少显示半行，也不能让文字跑出边框。
   */
  @Builder
  notePreview() {
    Row({ space: 0 }) {
      Row()
        .width(2).height('100%').borderRadius(1)
        .backgroundColor('#993E7153')
      Column() {
        Row({ space: 4 }) {
          Text('便签').fontSize(11).fontColor('#A6A6A6').lineHeight(15)
          if (this.snap.notePinned) {
            Text('★').fontSize(9).fontColor('#CFC2A0').lineHeight(15)
          }
          Blank()
          Text(this.snap.noteDate.length > 0 ? this.snap.noteDate : '--')
            .fontSize(10).fontColor('#C4C4C4').lineHeight(15)
        }
        .width('100%').height(15).alignItems(VerticalAlign.Center)

        if (this.snap.hasNote) {
          if (this.snap.noteTitle.length > 0) {
            // 预览里的标题必须和桌面同为「浅灰引言」：字号、颜色、行高、边距一个不差，
            // 否则用户在设置页调好的排版，一上桌面就变样。
            Text(this.snap.noteTitle)
              .fontSize(this.noteFit().title).fontColor('#9A9A9A')
              .lineHeight(18)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%').margin({ top: 4 })
          }
          Text(this.snap.noteBody)
            .fontSize(this.noteFit().body).fontColor('#3A3A3A')
            .lineHeight(this.noteFit().line)
            .maxLines(noteLines(this.noteFit(), this.snap.noteTitle.length > 0))
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .margin({ top: 3 })
        } else {
          Column({ space: 4 }) {
            Text('还没有便签')
              .fontSize(14).fontColor('#8C8C8C')
            Text('写一条就显示在这里')
              .fontSize(12).fontColor('#B3B3B3')
          }
          .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
        }
        Blank()
      }
      .layoutWeight(1).height('100%')
      .padding({ left: 10, right: 2 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%').height(141)
    .padding({ left: 12, right: 12, top: 11, bottom: 11 })
    .backgroundColor('#E6FFFFFF')
    .borderRadius(18)
    .border({ width: 0.5, color: '#E8EBE9' })
    .alignItems(VerticalAlign.Top)
    .clip(true)
  }

  /** 快捷提问卡预览：与桌面一致，两列两排，字号同一套 */
  @Builder
  chipPreview() {
    Column() {
      Row({ space: 5 }) {
        Row().width(3).height(12).borderRadius(2).backgroundColor('#3E7153')
        Text('快捷提问').fontSize(12).fontColor('#8C8C8C')
        Blank()
        Text('点一下直接问').fontSize(10).fontColor('#B3B3B3')
      }
      .width('100%').alignItems(VerticalAlign.Center)

      Column({ space: 8 }) {
        Row({ space: 8 }) {
          this.previewPill(0)
          this.previewPill(1)
        }
        .width('100%').layoutWeight(1)

        Row({ space: 8 }) {
          this.previewPill(2)
          this.previewPill(3)
        }
        .width('100%').layoutWeight(1)
      }
      .width('100%').layoutWeight(1).margin({ top: 9 })
    }
    .width('100%').height(141)
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor('#FBFBF9')
    .borderRadius(18)
    .border({ width: 0.5, color: '#E8EBE9' })
    .alignItems(HorizontalAlign.Start)
    .clip(true)
  }

  @Builder
  previewPill(i: number) {
    Row() {
      Text(i < this.chips.length ? this.chips[i].label : '＋')
        .fontSize(this.chipFit())
        .fontColor(i < this.chips.length ? '#059669' : '#9AB3A6')
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1).height('100%').borderRadius(12)
    .backgroundColor(i < this.chips.length ? '#ECFDF5' : '#F4F6F4')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 10, right: 10 })
  }
}
