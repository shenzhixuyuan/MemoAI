import { QuickPrompt } from '../service/QuickPrompts';
import { CARD_SLOTS, ChipStore, ChipEntry } from '../service/ChipStore';
import { HapticService } from '../service/HapticService';
import { uiFont } from '../service/AppearanceService';
import { LineIcon } from './LineIcon';
import { Motion } from '../common/Motion';
import { SETTING_ROW_PAD_V, SETTING_ROW_MIN_H } from './SettingsKit';

/**
 * 「删除自定义胶囊」的确认弹窗。
 *
 * 为什么单独建一个 struct、文案走 AppStorage：
 * CustomDialogController 的 builder 参数在**构造那一刻**求值，而控制器必须作为成员初始化。
 * 直接传 label 会永远停在组件创建时的那只胶囊上（上一版清空记忆弹窗就踩过这个坑）。
 * 所以打开前把名字写进 AppStorage，弹窗用 @StorageProp 读。
 */
const DELETE_LABEL_KEY: string = 'chipDeleteLabel';

@CustomDialog
struct ChipDeleteDialog {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  controller?: CustomDialogController;
  @StorageProp(DELETE_LABEL_KEY) label: string = '';
  onConfirm: () => void = (): void => {};

  build() {
    Column() {
      Column() {
        Text('删除「' + this.label + '」')
          .fontSize(17).fontWeight(FontWeight.Bold).fontColor('#333333')
          .lineHeight(24).width('100%').textAlign(TextAlign.Center)
        Text('这只是你自己加的胶囊，删掉就不在列表里了。点底部「撤销」可以找回来。')
          .fontSize(14).fontColor('#666666').lineHeight(21)
          .width('100%').textAlign(TextAlign.Center).margin({ top: 12 })
      }
      .width('100%').padding({ left: 20, right: 20, top: 24, bottom: 22 })

      Divider().color('#E5E5EA').strokeWidth(0.5)

      Row() {
        Row() {
          Text('取消').fontSize(16).fontColor('#333333')
        }
        .layoutWeight(1).height(50).justifyContent(FlexAlign.Center)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => { HapticService.tap(); this.controller?.close(); })

        Divider().vertical(true).height(22).strokeWidth(0.5).color('#E5E5EA')

        Row() {
          Text('删除').fontSize(16).fontWeight(FontWeight.Medium).fontColor('#FF3B30')
        }
        .layoutWeight(1).height(50).justifyContent(FlexAlign.Center)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .onClick((): void => {
          HapticService.confirm();
          this.controller?.close();
          this.onConfirm();
        })
      }
      .width('100%').height(50)
    }
    .width(320).backgroundColor('#FFFFFF').borderRadius(18)
  }
}

/**
 * 快捷胶囊编辑器：**对话页长按 与「系统设置 → 主页小胶囊」共用这一个组件**。
 *
 * 一屏塞不下所有事了（2026-12-09 用户原话），所以按「干什么」劈成两页，顶部一段切换：
 *
 * - **顺序**：长按一行上下拖动改顺序（对话页那排绿字就按这个顺序排），
 *   顺带管「上不上桌面卡」「隐藏 / 删除」「加一只自定义」。
 * - **直发**：单独一页只管「点它要不要直接发出去」。这个开关和桌面卡无关 ——
 *   桌面上点胶囊永远是直接发，那是卡片本身的语义（点一下就是要答案）。
 *   以前这两件事挤在同一个开关里，一开就既上桌面又直发，谁也说不清它到底管哪个。
 *
 * 几件事是刻意这么设计的：
 *
 * 1) **内置胶囊 = 隐藏，自定义胶囊 = 真删**。
 *    内置的删掉就找不回（文案在代码里），所以只隐藏：灰掉、显示「已隐藏」，点「恢复」就回来；
 *    自定义的留在列表里只会越攒越乱，所以给它一个真「删除」（带确认），想反悔点底栏「撤销」。
 *    「恢复默认」本身也是破坏性的，所以它同样留了一份快照：底栏那个「撤销」既能撤隐藏，
 *    也能撤「恢复默认」，两种后悔都落在同一个按钮上。
 * 2) **改动立刻落库**，不做「草稿 + 完成才提交」。这是同一排按钮的两个入口，
 *    草稿模式会让两处数据分叉；关掉页面丢改动也比误删更难受。
 * 3) **排序用系统自带的拖拽排序（ForEach.onMove）而不是自己算位移**：
 *    长按抬起、让位补位、松手落位这些动画由框架负责，手感与本应用其它列表一致；
 *    自己拿 PanGesture 算 dy 换位，在滚动容器里会和列表滚动抢手势，越调越黏。
 */
@Component
export struct ChipEditor {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 点「完成」后由调用方关闭编辑界面（改动已经落库，这里只负责收尾） */
  onDone: () => void = (): void => {};

  @State entries: ChipEntry[] = [];
  @State loaded: boolean = false;
  /** 当前页：'order' = 排序（拖拽 + 上桌面），'send' = 直发开关 */
  @State tab: string = 'order';
  /** 展开「添加自定义胶囊」的输入区 */
  @State showAdd: boolean = false;
  @State newLabel: string = '';
  @State newPrompt: string = '';
  @State hint: string = '';
  /** 刚隐藏的那一条：底栏给一个「撤销」，比只靠「恢复」好找 */
  @State lastHiddenId: string = '';
  /** 撤销目标类型：'hide' = 撤销刚才的隐藏，'reset' = 撤销「恢复默认」。空串 = 没有可撤销的 */
  @State undoKind: string = '';
  /** 「恢复默认」前的快照。恢复默认会把自定义胶囊、顺序、隐藏状态一起冲掉，必须有后悔的落点 */
  private beforeReset: ChipEntry[] = [];
  /** 等确认删除的那一行（-1 = 没有） */
  private pendingDelete: number = -1;
  /** 刚删掉的自定义胶囊与它原来的位置：撤销时原位插回，顺序不乱 */
  private lastDeleted: ChipEntry | undefined = undefined;
  private lastDeletedAt: number = -1;

  private deleteDialog: CustomDialogController = new CustomDialogController({
    builder: ChipDeleteDialog({
      onConfirm: (): void => { this.doDelete(); }
    }),
    customStyle: true,
    autoCancel: true,
    alignment: DialogAlignment.Center
  });

  aboutToAppear(): void {
    this.reload();
  }

  private async reload(): Promise<void> {
    this.entries = await ChipStore.loadEntries();
    this.loaded = true;
  }

  private f(n: number): number {
    return uiFont(n);
  }

  /**
   * ForEach 的 key。
   *
   * **必须把 hidden / onCard / autoSend 编进去**：ForEach 按 key 做 diff，key 不变就复用旧节点、
   * 不重新执行 item builder，行内那个小开关的底色和滑块位置会一直停在打开编辑器时的样子
   * —— 表现就是「拨了没反应，退出去再进来才对」。
   * **不能把 index 编进去**：拖拽排序是「同一批节点换位置」，key 里带下标会让每一行都被判成
   * 新节点、整列表重建，框架准备的让位动画还没播就被新树顶掉了（看起来就是闪一下、不动）。
   */
  private static rowKey(e: ChipEntry): string {
    return e.chip.id + '_' + (e.hidden ? 'h' : 'v') +
      '_' + (e.autoSend ? 'a' : 'm') + '_' + (e.onCard ? 'c' : 'n') + '_' + e.chip.label;
  }

  private visibleCount(): number {
    let n: number = 0;
    for (const e of this.entries) {
      if (!e.hidden) {
        n++;
      }
    }
    return n;
  }

  /** 直发页的数据源：隐藏的胶囊在对话页根本点不到，不列在这里 */
  private visibleEntries(): ChipEntry[] {
    return this.entries.filter((e: ChipEntry): boolean => !e.hidden);
  }

  /** 按 id 找回它在完整列表里的下标（直发页是过滤后的列表，下标对不上） */
  private indexOfEntry(id: string): number {
    for (let i: number = 0; i < this.entries.length; i++) {
      if (this.entries[i].chip.id === id) {
        return i;
      }
    }
    return -1;
  }

  private async commit(): Promise<void> {
    await ChipStore.saveEntries(this.entries);
  }

  /** 内置胶囊只能隐藏：文案在代码里，真删了再也找不回。保留位置，随时能恢复 */
  private async hide(index: number): Promise<void> {
    if (index < 0 || index >= this.entries.length) {
      return;
    }
    HapticService.tap();
    const next: ChipEntry[] = this.entries.slice();
    next[index] = {
      chip: next[index].chip, hidden: true, autoSend: next[index].autoSend,
      onCard: next[index].onCard, onAt: next[index].onAt
    };
    this.entries = next;
    this.lastHiddenId = next[index].chip.id;
    this.undoKind = 'hide';
    this.hint = '已隐藏「' + next[index].chip.label + '」· 点右侧「撤销」可恢复';
    await this.commit();
  }

  /**
   * 拖动排序落库。
   *
   * ForEach.onMove 只报告「从第几行挪到第几行」，数组得自己动 —— 框架要的正是
   * 「只改顺序、其余字段一个别动」，它才能把这次换位接上让位动画。
   * 改动立刻落库并广播：对话页那排绿字与桌面卡片都靠 CHIPS_CHANGED 重排。
   */
  private async moveRow(from: number, to: number): Promise<void> {
    const size: number = this.entries.length;
    if (from === to || from < 0 || to < 0 || from >= size || to >= size) {
      return;
    }
    const next: ChipEntry[] = this.entries.slice();
    const moved: ChipEntry[] = next.splice(from, 1);
    next.splice(to, 0, moved[0]);
    this.entries = next;
    HapticService.tap();
    this.undoKind = '';
    this.hint = '「' + moved[0].chip.label + '」已挪到第 ' + String(to + 1) + ' 位';
    await this.commit();
  }

  /**
   * 上桌面开关。
   *
   * 打开 = 这只出现在桌面那张 4×2 上，**顺序就是打开的顺序**（先开的占第一格），
   * 所以打开时记一个时间戳（onAt），关掉时清 0。
   * 桌面只有四个格子，所以最多允许打开 4 只：第 5 只直接拒绝并提示，而不是悄悄把它挤掉 ——
   * 挤掉的话用户会以为「我明明开了」，实际是别人被顶下去了。
   */
  private async toggleOnCard(index: number): Promise<void> {
    if (index < 0 || index >= this.entries.length) {
      return;
    }
    const on: boolean = !this.entries[index].onCard;
    if (on && ChipStore.countEnabled(this.entries) >= CARD_SLOTS) {
      HapticService.tap();
      this.hint = '桌面只有 4 格，先关掉一只再打开这只';
      return;
    }
    HapticService.tap();
    const next: ChipEntry[] = this.entries.slice();
    next[index] = {
      chip: next[index].chip,
      hidden: next[index].hidden,
      autoSend: next[index].autoSend,
      onCard: on,
      onAt: on ? Date.now() : 0
    };
    this.entries = next;
    this.undoKind = '';
    this.hint = on
      ? '「' + next[index].chip.label + '」已放到桌面第 ' +
        String(ChipStore.countEnabled(next)) + ' 格'
      : '「' + next[index].chip.label + '」已从桌面撤下';
    await this.commit();
  }

  /**
   * 直发开关（对话页语义，与桌面卡无关）。
   *
   * 打开 = 在对话页点它直接把话发出去；关掉 = 只把话填进输入框，用户可以改完再发。
   * **没有数量上限**：它管的是一句话发不发，不像桌面卡只有四个格子。
   */
  private async toggleDirect(index: number): Promise<void> {
    if (index < 0 || index >= this.entries.length) {
      return;
    }
    const on: boolean = !this.entries[index].autoSend;
    HapticService.tap();
    const next: ChipEntry[] = this.entries.slice();
    next[index] = {
      chip: next[index].chip,
      hidden: next[index].hidden,
      autoSend: on,
      onCard: next[index].onCard,
      onAt: next[index].onAt
    };
    this.entries = next;
    this.undoKind = '';
    this.hint = on
      ? '「' + next[index].chip.label + '」点一下就发'
      : '「' + next[index].chip.label + '」只填进输入框';
    await this.commit();
  }

  private async restore(index: number): Promise<void> {
    if (index < 0 || index >= this.entries.length) {
      return;
    }
    HapticService.confirm();
    const next: ChipEntry[] = this.entries.slice();
    next[index] = {
      chip: next[index].chip, hidden: false, autoSend: next[index].autoSend,
      onCard: next[index].onCard, onAt: next[index].onAt
    };
    this.entries = next;
    this.lastHiddenId = '';
    this.undoKind = '';
    this.hint = '已恢复「' + next[index].chip.label + '」';
    await this.commit();
  }

  /**
   * 自定义胶囊的删除：先确认再删。
   * 自定义胶囊只会越加越多，光靠「隐藏」列表会一直变长 —— 用户要的是「这一只不要了」。
   */
  private confirmDelete(index: number): void {
    if (index < 0 || index >= this.entries.length) {
      return;
    }
    HapticService.tap();
    this.pendingDelete = index;
    AppStorage.setOrCreate(DELETE_LABEL_KEY, this.entries[index].chip.label);
    this.deleteDialog.open();
  }

  /** 弹窗里点了「删除」才走到这里：真删，并留一份用于「撤销」 */
  private async doDelete(): Promise<void> {
    const index: number = this.pendingDelete;
    this.pendingDelete = -1;
    if (index < 0 || index >= this.entries.length) {
      return;
    }
    const next: ChipEntry[] = this.entries.slice();
    const gone: ChipEntry = next[index];
    next.splice(index, 1);
    this.entries = next;
    this.lastDeleted = gone;
    this.lastDeletedAt = index;
    this.lastHiddenId = '';
    this.undoKind = 'delete';
    this.hint = '已删除「' + gone.chip.label + '」· 点右侧「撤销」可找回';
    await this.commit();
  }

  /** 撤销：隐藏 → 放回来；删除 → 原位插回；恢复默认 → 整份快照写回 */
  private async undo(): Promise<void> {
    if (this.undoKind === 'delete') {
      const gone: ChipEntry | undefined = this.lastDeleted;
      if (gone === undefined) {
        this.undoKind = '';
        return;
      }
      HapticService.tap();
      const next: ChipEntry[] = this.entries.slice();
      let at: number = this.lastDeletedAt;
      if (at < 0 || at > next.length) {
        at = next.length;
      }
      next.splice(at, 0, gone);
      this.entries = next;
      await this.commit();
      this.lastDeleted = undefined;
      this.lastDeletedAt = -1;
      this.undoKind = '';
      this.hint = '已找回「' + gone.chip.label + '」';
      return;
    }
    if (this.undoKind === 'reset') {
      if (this.beforeReset.length === 0) {
        this.undoKind = '';
        return;
      }
      HapticService.tap();
      this.entries = this.beforeReset.slice();
      await this.commit();
      this.beforeReset = [];
      this.undoKind = '';
      this.hint = '已还原成恢复默认之前的设置';
      return;
    }
    for (let i: number = 0; i < this.entries.length; i++) {
      if (this.entries[i].chip.id === this.lastHiddenId && this.entries[i].hidden) {
        await this.restore(i);
        return;
      }
    }
    this.lastHiddenId = '';
    this.undoKind = '';
  }

  private async addCustom(): Promise<void> {
    const label: string = this.newLabel.trim();
    const prompt: string = this.newPrompt.trim();
    if (label.length === 0) {
      this.hint = '请先给小胶囊起个名字';
      return;
    }
    if (prompt.length === 0) {
      this.hint = '提示词不能为空：点了它要把这句话发给 AI';
      return;
    }
    HapticService.confirm();
    const chip: QuickPrompt = {
      id: ChipStore.newId(),
      label: label.length > 10 ? label.substring(0, 10) : label,
      prompt: prompt,
      kind: 'text'
    } as QuickPrompt;
    const next: ChipEntry[] = this.entries.slice();
    next.push({ chip: chip, hidden: false, autoSend: false, onCard: false, onAt: 0 });
    this.entries = next;
    await this.commit();
    this.newLabel = '';
    this.newPrompt = '';
    this.showAdd = false;
    this.lastHiddenId = '';
    this.undoKind = '';
    this.hint = '已添加「' + chip.label + '」，在对话页就能点到了';
  }

  private async restoreDefault(): Promise<void> {
    HapticService.confirm();
    // 先把现状整份留底，再恢复默认。「恢复默认」只冲掉自定义胶囊和排序，
    // 桌面卡的四格选择与开关由 ChipStore 按 id 接回来（不在 reset 的清空范围内）。
    this.beforeReset = this.entries.slice();
    await ChipStore.reset();
    await this.reload();
    this.lastHiddenId = '';
    this.undoKind = 'reset';
    this.hint = '已恢复默认，' + String(this.visibleCount()) + ' 只全部可见；桌面卡片选择保留 · 点右侧「撤销」可还原';
  }

  /**
   * 排序页的一行：拖动把手 + 名称/提示词 + 上桌面开关 + 隐藏/删除。
   *
   * 左上角那个三横线不是按钮，是「这行可以长按拖动」的唯一视觉线索 ——
   * 没有它，用户只能靠说明文字去猜，而说明文字在滚动后就不在视野里了。
   *
   * ⚠️ 这里**刻意不接收 index**：拖拽排序后 ForEach 不会重建 key 没变的行
   * （这正是让位动画能播的前提），闭包里捕获的下标会永远停在重新排序之前的那个，
   * 表现就是「挪过位置之后点隐藏，藏的是另一只」——和 21.2 长按删错同一个坑。
   * 所以所有操作一律在点击那一刻按 id 重新定位。
   */
  @Builder
  chipRow(e: ChipEntry) {
    Row({ space: 8 }) {
      LineIcon({ name: 'drag', color: '#C4CCC7', iconSize: 16 })
        .flexShrink(0)
        .accessibilityLevel('no')

      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(e.chip.label).fontSize(this.f(15))
            .fontColor(e.hidden ? '#B3B3B3' : '#232323')
            .decoration({ type: e.hidden ? TextDecorationType.LineThrough : TextDecorationType.None })
            .maxLines(1)
            .flexShrink(1)
          if (e.hidden) {
            Text('已隐藏')
              .fontSize(this.f(9)).fontColor('#8C8C8C')
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .backgroundColor('#F2F4F3').borderRadius(6)
              .flexShrink(0)
          } else if (e.chip.id.startsWith('c_')) {
            Text('自定义')
              .fontSize(this.f(9)).fontColor('#059669').fontFamily(this.interfaceFont)
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .backgroundColor('#ECFDF5').borderRadius(6)
              .flexShrink(0)
          }
          if (!e.hidden) {
            Blank()
            // 上桌面开关：只管「这只摆不摆在桌面那张卡上」，与对话页点它发不发无关
            // （那个在「直发」页）。打开＝卡上出现，关掉＝撤下。
            Row() {
              Column()
                .width(16).height(16).borderRadius(8)
                .backgroundColor('#FFFFFF')
                .shadow({ radius: 2, color: '#1A000000', offsetY: 1 })
            }
            .width(38).height(22)
            .padding({ left: 3, right: 3 })
            .borderRadius(11)
            .backgroundColor(e.onCard ? '#10B981' : '#E3E7E5')
            .justifyContent(e.onCard ? FlexAlign.End : FlexAlign.Start)
            .animation({ duration: 180, curve: Curve.EaseOut })
            .accessibilityRole(AccessibilityRoleType.SWITCH)
            .accessibilityText(e.onCard ? '放到桌面卡片：已开启' : '放到桌面卡片：已关闭')
            .onClick((): void => { this.toggleOnCard(this.indexOfEntry(e.chip.id)); })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(e.chip.prompt)
          .fontSize(this.f(11)).fontColor('#8C8C8C').maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      if (!e.hidden) {
        Row() {
          // 两种胶囊给两种语义，别用同一个词糊弄：
          // 内置的文案在代码里，删了就找不回 —— 只能「隐藏」（收起来、随时恢复）；
          // 自定义的是用户自己加的，列表会一直变长 —— 给真「删除」，带确认、可撤销。
          // 颜色一律中性灰：一屏八行里飘红最刺眼，风险交给确认弹窗去说。
          Text(e.chip.id.startsWith('c_') ? '删除' : '隐藏')
            .fontSize(this.f(12)).fontColor('#8C8C8C')
        }
        .height(40).padding({ left: 8, right: 8 })
        .justifyContent(FlexAlign.Center)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText(e.chip.id.startsWith('c_') ? '删除这只自定义胶囊' : '隐藏这个胶囊')
        .onClick((): void => {
          if (e.chip.id.startsWith('c_')) {
            this.confirmDelete(this.indexOfEntry(e.chip.id));
          } else {
            this.hide(this.indexOfEntry(e.chip.id));
          }
        })
      } else {
        Row() {
          Text('恢复').fontSize(this.f(12)).fontColor('#059669').fontFamily(this.interfaceFont)
        }
        .height(40).padding({ left: 10, right: 10 })
        .justifyContent(FlexAlign.Center)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('恢复显示这个胶囊')
        .onClick((): void => { this.restore(this.indexOfEntry(e.chip.id)); })
      }
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
  }

  /**
   * 直发页的一行：名称 + 提示词 + 一个开关。
   *
   * 这一页刻意只放一个开关（不放隐藏/删除/上桌面）：它回答的是一个很窄的问题 ——
   * 「点这只，是直接发出去，还是先填进输入框让我改」。把别的操作堆上来，
   * 就又回到了「一屏塞不下」的老问题。
   */
  @Builder
  directRow(e: ChipEntry) {
    Row({ space: 10 }) {
      Column({ space: 4 }) {
        Text(e.chip.label).fontSize(this.f(15)).fontColor('#232323').fontFamily(this.interfaceFont).maxLines(1)
        Text(e.chip.prompt)
          .fontSize(this.f(11)).fontColor('#8C8C8C').maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      Text(e.autoSend ? '点一下就发' : '只填进输入框')
        .fontSize(this.f(11))
        .fontColor(e.autoSend ? '#059669' : '#8C8C8C')
        .maxLines(1).flexShrink(0)
        .animation({ duration: 160, curve: Curve.EaseOut })

      Row() {
        Column()
          .width(16).height(16).borderRadius(8)
          .backgroundColor('#FFFFFF')
          .shadow({ radius: 2, color: '#1A000000', offsetY: 1 })
      }
      .width(38).height(22)
      .padding({ left: 3, right: 3 })
      .borderRadius(11)
      .backgroundColor(e.autoSend ? '#10B981' : '#E3E7E5')
      .justifyContent(e.autoSend ? FlexAlign.End : FlexAlign.Start)
      .animation({ duration: 180, curve: Curve.EaseOut })
      .accessibilityRole(AccessibilityRoleType.SWITCH)
      .accessibilityText(e.chip.label + (e.autoSend ? '：点一下就发' : '：只填进输入框'))
      .onClick((): void => { this.toggleDirect(this.indexOfEntry(e.chip.id)); })
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
  }

  /** 顶部分段：「顺序」/「直发」。选中态 = 白底 + 绿字，与设置页的分段控件同一套 */
  @Builder
  segmentBar() {
    Row() {
      Row({ space: 2 }) {
        this.segmentItem('order', '顺序')
        this.segmentItem('send', '直发')
      }
      .width('100%').padding(3)
      .backgroundColor('#F0F3F1').borderRadius(11)
    }
    .width('100%').padding({ left: 16, right: 16, top: 6 })
  }

  @Builder
  segmentItem(value: string, label: string) {
    Row() {
      Text(label)
        .fontSize(this.f(14))
        .fontColor(this.tab === value ? '#059669' : '#8C8C8C')
        .fontWeight(this.tab === value ? FontWeight.Medium : FontWeight.Normal)
    }
    .layoutWeight(1).height(34).justifyContent(FlexAlign.Center)
    .borderRadius(9)
    .backgroundColor(this.tab === value ? '#FFFFFF' : Color.Transparent)
    .shadow({ radius: 4, color: this.tab === value ? '#14000000' : '#00000000', offsetY: 1 })
    .animation({ duration: 160, curve: Curve.EaseOut })
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(label + (this.tab === value ? '，当前页' : '，点一下切到这一页'))
    .onClick((): void => {
      if (this.tab === value) {
        return;
      }
      HapticService.tap();
      this.tab = value;
      this.hint = '';
      this.undoKind = '';
    })
  }

  @Builder
  addPanel() {
    Column({ space: 10 }) {
      Column({ space: 4 }) {
        Text('名称').fontSize(this.f(11)).fontColor('#8C8C8C').width('100%')
        TextInput({ text: this.newLabel, placeholder: '最多 10 个字，显示在胶囊上' })
          .height(40).fontSize(this.f(14)).fontColor('#232323').fontFamily(this.interfaceFont)
          .placeholderColor('#B3B3B3')
          .backgroundColor('#F7F9F8').borderRadius(10)
          .border({ width: 1, color: '#E8ECE9' })
          .padding({ left: 12, right: 10 })
          .maxLength(10)
          .onChange((v: string): void => { this.newLabel = v; })
      }
      .width('100%').alignItems(HorizontalAlign.Start)

      Column({ space: 4 }) {
        Text('提示词').fontSize(this.f(11)).fontColor('#8C8C8C').width('100%')
        TextArea({ text: this.newPrompt, placeholder: '点这只胶囊时，把这段话发给 AI' })
          .height(76).fontSize(this.f(13)).fontColor('#232323').fontFamily(this.interfaceFont)
          .placeholderColor('#B3B3B3')
          .backgroundColor('#F7F9F8').borderRadius(10)
          .border({ width: 1, color: '#E8ECE9' })
          .padding(10)
          .onChange((v: string): void => { this.newPrompt = v; })
      }
      .width('100%').alignItems(HorizontalAlign.Start)

      Row({ space: 10 }) {
        Row() {
          Text('取消').fontSize(this.f(13)).fontColor('#8C8C8C')
        }
        .layoutWeight(1).height(40).justifyContent(FlexAlign.Center)
        .borderRadius(10).backgroundColor('#F2F4F3')
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('取消添加')
        .onClick((): void => {
          HapticService.tap();
          this.showAdd = false;
          this.newLabel = '';
          this.newPrompt = '';
        })

        Row() {
          Text('添加').fontSize(this.f(13)).fontColor('#FFFFFF').fontWeight(FontWeight.Medium)
        }
        .layoutWeight(1).height(40).justifyContent(FlexAlign.Center)
        .borderRadius(10).backgroundColor('#10B981')
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('确认添加')
        .onClick((): void => { this.addCustom(); })
      }
      .width('100%')
    }
    .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 14 })
  }

  build() {
    Column() {
      // 两页切换：一页管顺序（顺带管桌面），一页管直发。功能分家，一屏就不用挤了
      this.segmentBar()

      // 说明文字跟着当前页变：这句话是这两个开关唯一说清楚的地方，不能省
      Text(this.tab === 'order'
        ? '长按任意一行可以上下拖动，对话页那排绿字就按这个顺序排。右侧开关＝把这只摆到桌面快捷提问卡上。'
        : '打开＝点一下就发出去，不用再按发送；关掉＝只把话填进输入框，你可以先改再发。桌面卡上的胶囊始终是点了就发。')
        .fontSize(this.f(11)).fontColor('#B3B3B3').lineHeight(16)
        .width('100%').padding({ left: 16, right: 16, top: 8, bottom: 8 })
        .animation({ duration: 160, curve: Curve.EaseOut })

      if (this.loaded && this.entries.length === 0) {
        Text('一只胶囊都没有了。点下方「恢复默认」可以全部找回。')
          .fontSize(this.f(12)).fontColor('#B3B3B3')
          .width('100%').padding({ left: 16, right: 16, top: 24, bottom: 24 })
      }

      if (this.tab === 'order') {
        /**
         * 顺序页：List + ForEach.onMove。
         *
         * onMove 是框架自带的拖拽排序入口：长按抬起、经过谁谁让位、松手落位都由它负责，
         * 我们只需要在回调里把数组按 (from → to) 挪一下并落库。
         * 行内 Divider 放进 ListItem 里，而不是像以前那样夹在 ForEach 两项之间 ——
         * 拖拽排序要求每次迭代只产出一个 ListItem。
         */
        List() {
          ForEach(this.entries, (e: ChipEntry) => {
            ListItem() {
              this.chipRow(e)
            }
            .width('100%')
          }, (e: ChipEntry) => ChipEditor.rowKey(e))
            .onMove((from: number, to: number): void => { this.moveRow(from, to); })
        }
        .width('100%').layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        // 分割线交给 List 画：行内自己判断「是不是最后一行」在拖拽排序后会失真
        // （没重建的行还留着旧下标），而 List 的分割线是按实际布局画的。
        .divider({ strokeWidth: 0.5, color: '#F2F2F2', startMargin: 16, endMargin: 16 })
        .transition(Motion.fade(140))
      } else {
        // 直发页：只列「现在对话页看得到的」那几只，隐藏的不出现在这里
        List() {
          ForEach(this.visibleEntries(), (e: ChipEntry) => {
            ListItem() {
              this.directRow(e)
            }
            .width('100%')
          }, (e: ChipEntry) => 'send_' + ChipEditor.rowKey(e))
        }
        .width('100%').layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .divider({ strokeWidth: 0.5, color: '#F2F2F2', startMargin: 16, endMargin: 16 })
        .transition(Motion.fade(140))
      }

      if (this.showAdd) {
        this.addPanel()
      }

      if (this.hint.length > 0) {
        Row({ space: 8 }) {
          Text(this.hint).fontSize(this.f(11)).fontColor('#8C8C8C').layoutWeight(1)
          if (this.undoKind.length > 0) {
            Text('撤销')
              .fontSize(this.f(12)).fontColor('#059669').fontFamily(this.interfaceFont)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor('#ECFDF5').borderRadius(8)
              .accessibilityRole(AccessibilityRoleType.BUTTON)
              .accessibilityText(this.undoKind === 'reset' ? '撤销恢复默认' :
                (this.undoKind === 'delete' ? '找回刚删除的胶囊' : '撤销刚才的隐藏'))
              .onClick((): void => { this.undo(); })
          }
        }
        .width('100%').padding({ left: 16, right: 16, bottom: 6 })
        .alignItems(VerticalAlign.Center)
      }

      // 底栏：加一只 / 恢复默认 / 完成
      Column({ space: 12 }) {
        Row({ space: 10 }) {
          Row() {
            Text('＋ 添加自定义').fontSize(this.f(13)).fontColor('#059669').fontFamily(this.interfaceFont)
          }
          .layoutWeight(1).height(42).justifyContent(FlexAlign.Center)
          .borderRadius(11).backgroundColor('#ECFDF5')
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText('添加自定义胶囊')
          .onClick((): void => {
            HapticService.tap();
            this.showAdd = !this.showAdd;
            this.hint = '';
            this.undoKind = '';
          })

          Row() {
            Text('恢复默认').fontSize(this.f(13)).fontColor('#8C8C8C')
          }
          .layoutWeight(1).height(42).justifyContent(FlexAlign.Center)
          .borderRadius(11).backgroundColor('#F2F4F3')
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText('恢复默认胶囊')
          .onClick((): void => { this.restoreDefault(); })
        }
        .width('100%')

        Row() {
          Text('完成').fontSize(this.f(15)).fontColor('#FFFFFF').fontWeight(FontWeight.Medium)
        }
        .width('100%').height(46).justifyContent(FlexAlign.Center)
        .borderRadius(12).backgroundColor('#10B981')
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('完成并关闭')
        .onClick((): void => { HapticService.confirm(); this.onDone(); })
      }
      .width('100%').padding({ left: 16, right: 16, top: 14, bottom: 16 })
    }
    .width('100%').height('100%')
  }
}
