import { BulkAddResult, FeedSource, LibFolder, LibSource, OpmlImportResult } from '../model/FeedModel';
import { FeedService } from '../service/FeedService';
import { HapticService } from '../service/HapticService';
import { uiFont } from '../service/AppearanceService';
import {
  SettingRow, SettingsDivider, SettingsSectionTitle,
  SETTING_CARD_PAD_V, SETTING_ROW_PAD_V, SETTING_ROW_MIN_H
} from './SettingsKit';

/**
 * RSS 订阅源管理（1.24 重做）。
 *
 * 用户原话（分两轮）：
 *  - 「源库按文件夹改成文件夹分类，现有的文件夹要支持编辑改名」
 *  - 「源地址长按更换文件夹，文件夹和源地址都要有删除功能；
 *     文件夹里面有源地址的时候不允许直接删除，里面只有一个地址的时候可以直接删除，
 *     并把这个地址移入未分类文件夹」
 *  - 「支持下添加 opml，再次添加的就放到一个未分类的文件夹里面」
 *  - 「每个文件夹里面弄一个一键加入」
 *
 * 所以这一页从一个「挑源清单」变成了**可编辑的源库**：
 *  - 分类不再是打包 json 里写死的 9 个，而是库里的 folder 列（源库表 feed_lib）
 *  - 两层：总览（我的订阅 / 导入 / 文件夹分类）＋ 文件夹页（源清单 + 一键加入 + 改名/删除）
 *  - 所有改库动作走 FeedService，界面只负责问一句和刷新
 */

/** 兜底分类（与 FeedDao.LEFTOVER_FOLDER 一致） */
const LEFTOVER: string = '未分类';

/**
 * 弹窗载荷走 AppStorage。
 *
 * 原因写在 ChipEditor 里：CustomDialogController 的 builder 参数在**构造那一刻**求值，
 * 而控制器必须是成员变量。直接传「当前选的源」会永远停在组件创建时那一条。
 */
const MOVE_KEY: string = 'feedMovePayload';
const CONFIRM_KEY: string = 'feedConfirmPayload';

interface MovePayload {
  title: string;
  current: string;
  folders: string[];
}

interface ConfirmPayload {
  title: string;
  message: string;
  confirmText: string;
  /** 'libMany' = 多选后批量删源库；'folder' = 删整个文件夹 */
  kind: string;
  id: number;
  /** kind === 'libMany' 时要删的源库 id 列表 */
  ids?: number[];
}

/** 换文件夹：列出除当前之外的分类，点一个就走 */
@CustomDialog
struct FeedMoveDialog {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  controller?: CustomDialogController;
  @StorageProp(MOVE_KEY) payloadJson: string = '';
  onPick: (folder: string) => void = (): void => {};

  private data(): MovePayload | undefined {
    try {
      return JSON.parse(this.payloadJson) as MovePayload;
    } catch (e) {
      return undefined;
    }
  }

  private folders(): string[] {
    const d: MovePayload | undefined = this.data();
    if (d === undefined) {
      return [];
    }
    const out: string[] = [];
    let hasLeftover: boolean = false;
    for (const f of d.folders) {
      if (f === d.current) {
        continue;
      }
      if (f === LEFTOVER) {
        hasLeftover = true;
      }
      out.push(f);
    }
    if (!hasLeftover && d.current !== LEFTOVER) {
      out.push(LEFTOVER);
    }
    return out;
  }

  build() {
    Column() {
      Column({ space: 6 }) {
        Text('移到哪个文件夹').fontSize(17).fontWeight(FontWeight.Bold).fontColor('#333333')
          .lineHeight(24).width('100%').textAlign(TextAlign.Center)
        Text(this.data() === undefined ? '' : '「' + (this.data() as MovePayload).title + '」')
          .fontSize(13).fontColor('#8C8C8C').lineHeight(19)
          .width('100%').textAlign(TextAlign.Center)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%').padding({ left: 20, right: 20, top: 20, bottom: 14 })

      Divider().color('#E5E5EA').strokeWidth(0.5)

      Scroll() {
        Column() {
          ForEach(this.folders(), (name: string) => {
            Row({ space: 8 }) {
              Text(name).fontSize(15).fontColor('#333333').fontFamily(this.interfaceFont)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              if (name === LEFTOVER) {
                Text('兜底').fontSize(10).fontColor('#8C8C8C')
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .backgroundColor('#F2F4F3').borderRadius(6)
              }
            }
            .width('100%').height(48).padding({ left: 20, right: 20 })
            .alignItems(VerticalAlign.Center)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText('移到 ' + name)
            .onClick((): void => {
              HapticService.tap();
              this.controller?.close();
              this.onPick(name);
            })
            Divider().color('#F0F0F0').strokeWidth(0.5).margin({ left: 20, right: 20 })
          }, (name: string) => name)
        }
        .width('100%')
      }
      .width('100%').constraintSize({ maxHeight: 300 }).scrollBar(BarState.Off)

      Divider().color('#E5E5EA').strokeWidth(0.5)

      Row() {
        Text('取消').fontSize(16).fontColor('#333333')
      }
      .width('100%').height(50).justifyContent(FlexAlign.Center)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .onClick((): void => { HapticService.tap(); this.controller?.close(); })
    }
    .width(320).backgroundColor('#FFFFFF').borderRadius(18)
  }
}

/** 文件夹改名：输入新名字（直接写在页里，不弹窗 —— 弹窗里管输入法光标最不稳） */

/** 删源 / 删文件夹的确认框（文案由外面算好塞进 AppStorage） */
@CustomDialog
struct FeedConfirmDialog {
  controller?: CustomDialogController;
  @StorageProp(CONFIRM_KEY) payloadJson: string = '';
  onConfirm: () => void = (): void => {};

  private data(): ConfirmPayload | undefined {
    try {
      return JSON.parse(this.payloadJson) as ConfirmPayload;
    } catch (e) {
      return undefined;
    }
  }

  build() {
    Column() {
      Column() {
        Text(this.data() === undefined ? '确认删除' : (this.data() as ConfirmPayload).title)
          .fontSize(17).fontWeight(FontWeight.Bold).fontColor('#333333')
          .lineHeight(24).width('100%').textAlign(TextAlign.Center)
        Text(this.data() === undefined ? '' : (this.data() as ConfirmPayload).message)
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
          Text(this.data() === undefined ? '删除' : (this.data() as ConfirmPayload).confirmText)
            .fontSize(16).fontWeight(FontWeight.Medium).fontColor('#FF3B30')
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

@Component
export struct FeedManageView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  /**
   * '' = 总览页；其它 = 该分类的文件夹页。
   *
   * 必须带 @Watch：总览和文件夹页是同一个 if 分支里的同一个实例，
   * 从总览点进来只会更新这个 @Prop，aboutToAppear 不会再跑一次 ——
   * 少了这个 watch，页面标题换了、清单却还是上一层的（表现为「0 个源」）。
   */
  @Prop @Watch('onFolderChanged') folder: string = '';
  @State sources: FeedSource[] = [];
  @State folders: LibFolder[] = [];
  @State rows: LibSource[] = [];
  @State urlInput: string = '';
  @State busy: string = '';
  @State hint: string = '';
  @State loaded: boolean = false;
  /** 批量加入的进度（加入中显示 done/total） */
  @State bulkDone: number = 0;
  @State bulkTotal: number = 0;
  /**
   * 多选模式（1.27 用户）：文件夹页勾选源 → 一键加入 / 一键删除。
   * 旧的「一键加入所有源」和每行右侧「删除」都去掉了，删源只能经多选走确认框。
   */
  @State selecting: boolean = false;
  @State picked: number[] = [];
  /** 正在改名：直接在页面里换成输入框，不弹窗 */
  @State renaming: boolean = false;
  @State renameValue: string = '';
  /** 正在换文件夹的那条（id + 当前分类），弹窗读 AppStorage */
  private movingId: number = 0;
  private movingFrom: string = '';
  /** 从总览点进某个文件夹（父页负责换面板，标题也跟着换） */
  onOpenFolder: (name: string) => void = (): void => {};
  /** 文件夹被删掉了：父页要退回总览，否则会停在一个不存在的分类上 */
  onFolderGone: () => void = (): void => {};

  private moveDialog: CustomDialogController = new CustomDialogController({
    builder: FeedMoveDialog({
      onPick: (name: string): void => { this.applyMove(name); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  private confirmDialog: CustomDialogController = new CustomDialogController({
    builder: FeedConfirmDialog({
      onConfirm: (): void => { this.applyConfirm(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  aboutToAppear(): void {
    this.load();
  }

  /** 总览 ↔ 文件夹页 在同一条 if 分支里切换，组件实例不重建，只能靠 watch 重取 */
  onFolderChanged(): void {
    this.hint = '';
    this.renaming = false;
    this.urlInput = '';
    this.rows = [];
    this.loaded = false;
    // 换文件夹时多选状态必须清掉：picked 里是上一个文件夹的行 id
    this.selecting = false;
    this.picked = [];
    this.load();
  }

  /**
   * @param override 改了文件夹名时用新名字取一次（@Prop 要等父页刷新才更新，
   *                 这里等它就会先按旧名查一遍，界面闪一下空列表）
   */
  private async load(override?: string): Promise<void> {
    const folder: string = override !== undefined ? override : this.folder;
    try {
      await FeedService.ensureLibrary();
      this.sources = await FeedService.listSources();
      this.folders = await FeedService.listFolders();
      this.rows = folder.length > 0 ? await FeedService.listFolderSources(folder) : [];
    } catch (e) {
      this.hint = '读取源库失败：' + (e as Error).message;
    }
    this.loaded = true;
  }

  private alreadyAdded(url: string): boolean {
    for (const s of this.sources) {
      if (s.url === url) {
        return true;
      }
    }
    return false;
  }

  /** 当前文件夹里已订阅的条数（顶部「N 个源 · 已加 M 个」） */
  private addedHere(): number {
    let n: number = 0;
    for (const r of this.rows) {
      if (this.alreadyAdded(r.url)) {
        n++;
      }
    }
    return n;
  }

  private isPicked(e: LibSource): boolean {
    return e.id !== undefined && this.picked.indexOf(e.id) >= 0;
  }

  private togglePick(e: LibSource): void {
    if (e.id === undefined) {
      return;
    }
    const i: number = this.picked.indexOf(e.id);
    if (i >= 0) {
      const next: number[] = this.picked.slice();
      next.splice(i, 1);
      this.picked = next;
    } else {
      this.picked = this.picked.concat([e.id]);
    }
  }

  private allPicked(): boolean {
    return this.rows.length > 0 && this.picked.length === this.rows.length;
  }

  private toggleAll(): void {
    HapticService.tap();
    if (this.allPicked()) {
      this.picked = [];
      return;
    }
    const next: number[] = [];
    for (const r of this.rows) {
      if (r.id !== undefined) {
        next.push(r.id);
      }
    }
    this.picked = next;
  }

  private toggleSelecting(): void {
    HapticService.tap();
    this.selecting = !this.selecting;
    this.picked = [];
  }

  private pickedRows(): LibSource[] {
    const out: LibSource[] = [];
    for (const r of this.rows) {
      if (r.id !== undefined && this.picked.indexOf(r.id) >= 0) {
        out.push(r);
      }
    }
    return out;
  }

  /** 选中的里面还没订阅的有几条（「加入」只加这些） */
  private pickedUnadded(): number {
    let n: number = 0;
    for (const r of this.pickedRows()) {
      if (!this.alreadyAdded(r.url)) {
        n++;
      }
    }
    return n;
  }

  private folderNames(): string[] {
    const out: string[] = [];
    for (const f of this.folders) {
      out.push(f.name);
    }
    return out;
  }

  /** 地址只留 host+path：整条 https:// 铺在行里又长又没信息量 */
  private shortUrl(u: string): string {
    if (u.startsWith('https://')) {
      return u.substring(8);
    }
    if (u.startsWith('http://')) {
      return u.substring(7);
    }
    return u;
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1800 });
  }

  /**
   * 源行第二行：退避中优先说「什么时候再试」，否则说失败次数/上次抓取时间。
   *
   * 加这一行是因为退避本身是隐形的 —— 不写出来，用户只会看到「这个源一直没更新」，
   * 而不知道是它自己连续挂了几次被暂停了。
   */
  private sourceStatus(s: FeedSource): string {
    const sleep: string = FeedService.sleepLabel(s);
    if (sleep.length > 0) {
      return sleep;
    }
    if (s.failCount > 0) {
      return '抓取失败 ' + String(s.failCount) + ' 次：' + s.lastError;
    }
    return this.dayLabel(s.lastFetchAt);
  }

  private dayLabel(ts: number): string {
    if (ts <= 0) {
      return '还没抓过';
    }
    const d: Date = new Date(ts);
    const now: Date = new Date();
    if (d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth() &&
      d.getDate() === now.getDate()) {
      return '上次抓取 今天 ' + (d.getHours() < 10 ? '0' : '') + String(d.getHours()) + ':' +
        (d.getMinutes() < 10 ? '0' : '') + String(d.getMinutes());
    }
    return '上次抓取 ' + String(d.getMonth() + 1) + '月' + String(d.getDate()) + '日';
  }

  // ---------------------------------------------------------------- 动作

  private async addUrl(): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    const url: string = this.urlInput.trim();
    if (url.length === 0) {
      this.toast('先贴一个订阅地址');
      return;
    }
    this.busy = 'add';
    this.hint = '正在抓取，确认它是不是有效的订阅源…';
    try {
      const src: FeedSource = await FeedService.addSource(url);
      this.urlInput = '';
      this.hint = '已加入「' + src.title + '」';
      HapticService.confirm();
      await this.load();
    } catch (e) {
      this.hint = '没加上：' + (e as Error).message;
    }
    this.busy = '';
  }

  private async addOne(e: LibSource): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    this.busy = 'add';
    this.hint = '正在抓「' + e.title + '」…';
    try {
      const src: FeedSource = await FeedService.addSource(e.url);
      this.hint = '已加入「' + src.title + '」';
      HapticService.confirm();
      await this.load();
    } catch (e2) {
      this.hint = '没加上：' + (e2 as Error).message;
    }
    this.busy = '';
  }

  private async removeSource(id: number): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    try {
      await FeedService.removeSource(id);
      this.hint = '已移除，它抓过的条目也一起清掉了';
      await this.load();
    } catch (e) {
      this.hint = '移除失败：' + (e as Error).message;
    }
  }

  /** 文件夹页里的「移除」：按地址找到已订阅那条，再走同一个删除路径 */
  private removeByUrl(url: string): void {
    for (const s of this.sources) {
      if (s.url === url && s.id !== undefined) {
        this.removeSource(s.id);
        return;
      }
    }
  }

  /** 多选后「加入」：只加勾中的、还没订阅的那些；串行抓并报进度 */
  private async bulkAddPicked(): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    const todo: LibSource[] = [];
    for (const r of this.pickedRows()) {
      if (!this.alreadyAdded(r.url)) {
        todo.push(r);
      }
    }
    if (todo.length === 0) {
      this.toast(this.picked.length === 0 ? '先勾选要加入的源' : '选中的源都加过了');
      return;
    }
    const urls: string[] = [];
    for (const r of todo) {
      urls.push(r.url);
    }
    this.busy = 'bulk';
    this.bulkDone = 0;
    this.bulkTotal = urls.length;
    this.hint = '正在逐个抓取并加入，慢一点，别退出…';
    try {
      const r: BulkAddResult = await FeedService.subscribeUrls(urls, (done: number, total: number): void => {
        this.bulkDone = done;
        this.bulkTotal = total;
      });
      HapticService.confirm();
      this.hint = '加了 ' + String(r.added) + ' 个，失败 ' + String(r.failed) + ' 个';
      this.picked = [];
      this.selecting = false;
      await this.load();
    } catch (e) {
      this.hint = '批量加入失败：' + (e as Error).message;
    }
    this.busy = '';
    this.bulkDone = 0;
    this.bulkTotal = 0;
  }

  /** 多选后「删除」：走确认框，一次从源库移走选中的这批（不影响已订阅的） */
  private askBulkDelete(): void {
    if (this.busy.length > 0) {
      return;
    }
    if (this.picked.length === 0) {
      this.toast('先勾选要删除的源');
      return;
    }
    const payload: ConfirmPayload = {
      title: '删掉选中的 ' + String(this.picked.length) + ' 个源？',
      message: '会从源库移走，不影响已经订阅的。',
      confirmText: '删除',
      kind: 'libMany',
      id: 0,
      ids: this.picked.slice()
    } as ConfirmPayload;
    AppStorage.setOrCreate(CONFIRM_KEY, JSON.stringify(payload));
    HapticService.tap();
    this.confirmDialog.open();
  }

  private async importOpml(): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    this.busy = 'opml';
    // 不写「选一个 .opml 文件…」：系统选择器自己会说，这行小字只会闪一下，啰嗦
    try {
      const r: OpmlImportResult | undefined = await FeedService.importOpml();
      if (r === undefined) {
        this.hint = '';
        this.busy = '';
        return;
      }
      HapticService.confirm();
      this.hint = '文件里 ' + String(r.total) + ' 个源，新收 ' + String(r.added) +
        ' 个进「未分类」，' + String(r.skipped) + ' 个已经有了';
      await this.load();
    } catch (e) {
      this.hint = '导入失败：' + (e as Error).message;
    }
    this.busy = '';
  }

  /** 长按：换文件夹 */
  private openMove(e: LibSource): void {
    if (e.id === undefined) {
      return;
    }
    this.movingId = e.id;
    this.movingFrom = e.folder;
    const payload: MovePayload = {
      title: e.title,
      current: e.folder,
      folders: this.folderNames()
    } as MovePayload;
    AppStorage.setOrCreate(MOVE_KEY, JSON.stringify(payload));
    HapticService.tap();
    this.moveDialog.open();
  }

  private async applyMove(folder: string): Promise<void> {
    if (folder === this.movingFrom || folder.length === 0) {
      return;
    }
    try {
      await FeedService.moveLibSource(this.movingId, folder);
      this.hint = '已移到「' + folder + '」';
      await this.load();
      if (this.folder.length > 0 && folder !== this.folder) {
        this.toast('已移到「' + folder + '」');
      }
    } catch (e) {
      this.toast('没移成：' + (e as Error).message);
    }
  }

  /** 删文件夹：≥2 个源直接拒绝（用户定的规则），1 个源顺手挪到未分类 */
  private async askDeleteFolder(): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    if (this.folder === LEFTOVER) {
      this.toast('「未分类」是兜底文件夹，不能删');
      return;
    }
    if (this.rows.length >= 2) {
      this.toast('里面有 ' + String(this.rows.length) + ' 个源，先把它们删掉或移走才能删文件夹');
      return;
    }
    const payload: ConfirmPayload = {
      title: '删掉「' + this.folder + '」？',
      message: this.rows.length === 1
        ? '这个文件夹里只有 1 个源，会把它移到「未分类」，文件夹本身消失。'
        : '这个文件夹里没有源，删掉之后分类就消失了。',
      confirmText: '删除文件夹',
      kind: 'folder',
      id: 0
    } as ConfirmPayload;
    AppStorage.setOrCreate(CONFIRM_KEY, JSON.stringify(payload));
    HapticService.tap();
    this.confirmDialog.open();
  }

  private async applyConfirm(): Promise<void> {
    let payload: ConfirmPayload | undefined = undefined;
    try {
      payload = JSON.parse(AppStorage.get<string>(CONFIRM_KEY) ?? '') as ConfirmPayload;
    } catch (e) {
      payload = undefined;
    }
    if (payload === undefined) {
      return;
    }
    try {
      if (payload.kind === 'folder') {
        const msg: string = await FeedService.removeFolder(this.folder);
        HapticService.confirm();
        this.toast(msg);
        this.onFolderGone();
      } else if (payload.kind === 'libMany') {
        const ids: number[] = payload.ids ?? [];
        const n: number = await FeedService.deleteLibSources(ids);
        HapticService.confirm();
        this.toast('已从源库删掉 ' + String(n) + ' 个');
        this.picked = [];
        this.selecting = false;
        await this.load();
      }
    } catch (e) {
      this.toast((e as Error).message);
    }
  }

  private openRename(): void {
    HapticService.tap();
    this.renameValue = this.folder;
    this.renaming = true;
  }

  private async applyRename(): Promise<void> {
    const name: string = this.renameValue.trim();
    if (name.length === 0 || name === this.folder) {
      this.renaming = false;
      return;
    }
    try {
      const ok: boolean = await FeedService.renameFolder(this.folder, name);
      if (!ok) {
        this.toast('已经有同名文件夹了，换个名字');
        return;
      }
      HapticService.confirm();
      this.renaming = false;
      // 父页持有当前文件夹名（标题也跟着它），改名后由它换标题；这里按新名重取一次
      this.onOpenFolder(name);
      await this.load(name);
    } catch (e) {
      this.toast((e as Error).message);
    }
  }

  // ---------------------------------------------------------------- 行

  /** 已订阅的一行：标题 + 抓取状态 + 移除 */
  @Builder
  sourceRow(s: FeedSource) {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Text(s.title).fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.sourceStatus(s))
          .fontSize(uiFont(11)).fontColor(s.failCount > 0 ? '#C0584A' : '#9A9A9A')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      Text('移除').fontSize(uiFont(12)).fontColor('#8C8C8C')
        .height(30).padding({ left: 10, right: 10 })
        .onClick((): void => {
          HapticService.tap();
          if (s.id !== undefined) {
            this.removeSource(s.id);
          }
        })
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(s.title + '，' + (s.failCount > 0 ? '抓取失败' : '正常'))
  }

  /**
   * 源库里的一行：标题 + 地址域 + 加入/移除 + 删除。
   * 长按整行换文件夹 —— 这是用户点名要的交互，所以行本身不挂 onClick，
   * 免得「长按还没到头就先跳走了」。
   */
  @Builder
  libRow(e: LibSource) {
    Row({ space: 8 }) {
      if (this.selecting) {
        // 多选：左侧勾选圈；行本身点一下切换选中
        Row() {
          if (this.isPicked(e)) {
            Text('✓').fontSize(uiFont(12)).fontColor('#FFFFFF').fontWeight(FontWeight.Bold)
          }
        }
        .width(22).height(22).borderRadius(11)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.isPicked(e) ? '#059669' : '#FFFFFF')
        .border({ width: 1.5, color: this.isPicked(e) ? '#059669' : '#C9C9C9' })
        .flexShrink(0)
        .accessibilityLevel('no')
      }

      Column({ space: 3 }) {
        Text(e.title).fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.shortUrl(e.url)).fontSize(uiFont(11)).fontColor('#B3B3B3')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      if (!this.selecting) {
        if (this.alreadyAdded(e.url)) {
          Text('移除').fontSize(uiFont(12)).fontColor('#8C8C8C')
            .height(30).padding({ left: 8, right: 8 })
            .onClick((): void => {
              HapticService.tap();
              this.removeByUrl(e.url);
            })
        } else {
          Text(this.busy === 'add' ? '…' : '加入')
            .fontSize(uiFont(12)).fontColor('#059669').fontFamily(this.interfaceFont)
            .fontWeight(FontWeight.Medium)
            .height(30).padding({ left: 12, right: 12 })
            .backgroundColor('#ECFDF5').borderRadius(10)
            .onClick((): void => { this.addOne(e); })
        }
      }
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => {
      // 非多选时行不响应点击（长按换文件夹不能被「按下就跳」打断）
      if (this.selecting) {
        HapticService.tap();
        this.togglePick(e);
      }
    })
    .gesture(
      LongPressGesture({ repeat: false, duration: 420 })
        .onAction((): void => {
          if (!this.selecting) {
            this.openMove(e);
          }
        })
    )
    .accessibilityGroup(true)
    .accessibilityText(e.title + (this.alreadyAdded(e.url) ? '，已订阅' : '，未订阅') +
      (this.selecting ? (this.isPicked(e) ? '，已选中' : '，未选中') : ''))
  }

  /** 总览的文件夹行：名字 + 「N 个源 · 已加 M 个」 */
  @Builder
  folderRow(f: LibFolder) {
    SettingRow({
      icon: 'folder',
      title: f.name,
      subtitle: String(f.count) + ' 个源 · 已加 ' + String(f.added) + ' 个',
      onTap: (): void => {
        HapticService.tap();
        this.onOpenFolder(f.name);
      }
    })
  }

  // ---------------------------------------------------------------- 页面

  build() {
    Column({ space: 12 }) {
      if (this.folder.length === 0) {
        // ① 我的订阅
        Column({ space: 0 }) {
          SettingsSectionTitle({ title: '我的订阅', accent: true, padTop: 10 })
          if (this.loaded && this.sources.length === 0) {
            Text('还没有订阅')
              .fontSize(uiFont(12)).fontColor('#9A9A9A').lineHeight(uiFont(18))
              .width('100%').padding({ left: 16, right: 16, top: 2, bottom: 8 })
          }
          ForEach(this.sources, (s: FeedSource) => {
            this.sourceRow(s)
            SettingsDivider()
          }, (s: FeedSource) => String(s.id))

          Row({ space: 8 }) {
            TextInput({ text: $$this.urlInput, placeholder: '粘贴 RSS 地址' })
              .layoutWeight(1).height(38).fontSize(uiFont(13))
              .fontFamily(this.interfaceFont).fontColor('#232323')
              .backgroundColor('#F7F9F8').borderRadius(10)
              .padding({ left: 12, right: 12 })
            Text(this.busy === 'add' ? '…' : '加入')
              .fontSize(uiFont(13)).fontColor('#059669').fontFamily(this.interfaceFont)
              .fontWeight(FontWeight.Medium)
              .height(38).padding({ left: 14, right: 14 })
              .backgroundColor('#ECFDF5').borderRadius(10)
              .onClick((): void => { this.addUrl(); })
          }
          .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 14 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        // ② 导入
        Column({ space: 0 }) {
          SettingRow({
            icon: 'file',
            title: '导入 OPML',
            subtitle: '清单里的源全收进「未分类」',
            onTap: (): void => {
              HapticService.tap();
              this.importOpml();
            }
          })
        }
        .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        if (this.hint.length > 0) {
          Text(this.hint).fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(16))
            .width('100%').padding({ left: 4 })
        }

        // ③ 文件夹分类
        Column({ space: 0 }) {
          SettingsSectionTitle({ title: '文件夹分类', accent: true, padTop: 10 })
          ForEach(this.folders, (f: LibFolder) => {
            this.folderRow(f)
            SettingsDivider()
          }, (f: LibFolder) => f.name + '_' + String(f.count) + '_' + String(f.added))
          Column().height(6)
        }
        .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
      } else {
        // 文件夹页
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            Text(String(this.rows.length) + ' 个源 · 已加 ' + String(this.addedHere()) + ' 个')
              .fontSize(uiFont(13)).fontColor('#333333').fontFamily(this.interfaceFont)
              .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.selecting ? '取消' : '多选')
              .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontFamily(this.interfaceFont)
              .fontColor(this.selecting ? '#8C8C8C' : '#059669')
              .height(32).padding({ left: 12, right: 12 })
              .backgroundColor(this.selecting ? '#F2F4F3' : '#ECFDF5').borderRadius(10)
              .onClick((): void => { this.toggleSelecting(); })
          }
          .width('100%').alignItems(VerticalAlign.Center)

          if (this.selecting) {
            Row({ space: 8 }) {
              Text(this.allPicked() ? '取消全选' : '全选')
                .fontSize(uiFont(12)).fontColor('#059669').fontFamily(this.interfaceFont)
                .height(32).padding({ left: 10, right: 10 })
                .backgroundColor('#ECFDF5').borderRadius(10)
                .onClick((): void => { this.toggleAll(); })
              Text('已选 ' + String(this.picked.length) + ' 个')
                .fontSize(uiFont(12)).fontColor('#8C8C8C').layoutWeight(1)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.busy === 'bulk'
                ? '加入中 ' + String(this.bulkDone) + '/' + String(this.bulkTotal)
                : '加入')
                .fontSize(uiFont(12)).fontWeight(FontWeight.Medium).fontFamily(this.interfaceFont)
                .fontColor(this.pickedUnadded() > 0 && this.busy.length === 0 ? '#FFFFFF' : '#B3B3B3')
                .height(32).padding({ left: 14, right: 14 })
                .backgroundColor(this.pickedUnadded() > 0 && this.busy.length === 0 ? '#059669' : '#F2F4F3')
                .borderRadius(10)
                .onClick((): void => { this.bulkAddPicked(); })
              Text('删除')
                .fontSize(uiFont(12)).fontWeight(FontWeight.Medium).fontFamily(this.interfaceFont)
                .fontColor(this.picked.length > 0 && this.busy.length === 0 ? '#C0584A' : '#B3B3B3')
                .height(32).padding({ left: 14, right: 14 })
                .backgroundColor(this.picked.length > 0 && this.busy.length === 0 ? '#FDF0EE' : '#F2F4F3')
                .borderRadius(10)
                .onClick((): void => { this.askBulkDelete(); })
            }
            .width('100%').alignItems(VerticalAlign.Center)
          }

          if (this.hint.length > 0) {
            Text(this.hint)
              .fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(16))
              .width('100%')
          }
        }
        .width('100%').padding({ left: 16, right: 16, top: 14, bottom: 14 })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        Column({ space: 0 }) {
          if (this.rows.length === 0) {
            Text('这个文件夹里还没有源。')
              .fontSize(uiFont(12)).fontColor('#B3B3B3')
              .width('100%').padding({ left: 16, right: 16, top: 16, bottom: 16 })
          }
          ForEach(this.rows, (e: LibSource) => {
            this.libRow(e)
            SettingsDivider()
          }, (e: LibSource) => String(e.id) + '_' + (this.alreadyAdded(e.url) ? '1' : '0'))
          Column().height(6)
        }
        .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        // 文件夹自身的操作：改名 / 删除（删除的规则在 Service 里，这里只负责说实话）
        if (this.renaming) {
          Column({ space: 8 }) {
            TextInput({ text: $$this.renameValue, placeholder: '新的分类名' })
              .width('100%').height(40).fontSize(uiFont(14))
              .fontFamily(this.interfaceFont).fontColor('#232323')
              .backgroundColor('#F7F9F8').borderRadius(10)
              .padding({ left: 12, right: 12 }).maxLength(12)
              .onSubmit((): void => { this.applyRename(); })
            Row({ space: 10 }) {
              Text('取消')
                .fontSize(uiFont(13)).fontColor('#8C8C8C').fontFamily(this.interfaceFont)
                .height(38).layoutWeight(1).textAlign(TextAlign.Center)
                .backgroundColor('#F2F4F3').borderRadius(12)
                .onClick((): void => { this.renaming = false; })
              Text('保存')
                .fontSize(uiFont(13)).fontColor('#059669').fontFamily(this.interfaceFont)
                .fontWeight(FontWeight.Medium)
                .height(38).layoutWeight(1).textAlign(TextAlign.Center)
                .backgroundColor('#ECFDF5').borderRadius(12)
                .onClick((): void => { this.applyRename(); })
            }
            .width('100%')
            Text('里面的源不会变，只是换个分类名。')
              .fontSize(uiFont(11)).fontColor('#9A9A9A').width('100%')
          }
          .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 })
          .backgroundColor('#FFFFFF').borderRadius(16)
          .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
        } else {
          Row({ space: 10 }) {
            Text('重命名')
              .fontSize(uiFont(13)).fontColor('#059669').fontFamily(this.interfaceFont)
              .height(38).layoutWeight(1).textAlign(TextAlign.Center)
              .backgroundColor('#ECFDF5').borderRadius(12)
              .onClick((): void => { this.openRename(); })
            Text('删除文件夹')
              .fontSize(uiFont(13)).fontColor('#C0584A').fontFamily(this.interfaceFont)
              .height(38).layoutWeight(1).textAlign(TextAlign.Center)
              .backgroundColor('#FDF0EE').borderRadius(12)
              .onClick((): void => { this.askDeleteFolder(); })
          }
          .width('100%').padding({ top: 2 })
        }
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }
}
