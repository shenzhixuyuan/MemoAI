import { NoteItem, MemoryItem } from '../model/MemoryModel';
import { MemoryService } from '../service/MemoryService';
import { backNav } from '../service/BackNavService';
import { AppearanceConfig, AppearanceService, TITLE_PAGE, TITLE_SUB } from '../service/AppearanceService';
import { Events } from '../common/Events';
import { Motion } from '../common/Motion';
import { AppDialog } from './AppDialog';
import { LineIcon } from './LineIcon';
import { BackButton } from './SettingsKit';
import { WidgetService } from '../service/WidgetService';
import { HapticService } from '../service/HapticService';

/** 便签分类：all 全部 / starred 加星 / trash 回收站 / folder:xxx 自定义文件夹 */
const CAT_ALL: string = 'all';
const CAT_STARRED: string = 'starred';
const CAT_TRASH: string = 'trash';

/** 便签输入上限（字符数）：标题 120，正文 3 万字。改这里记得同步页脚说明 */
const NOTE_TITLE_MAX: number = 120;
const NOTE_BODY_MAX: number = 30000;

/** 分类弹层最大高度：文件夹多了以后内部滚动，不糊住整屏 */
const MENU_MAX_HEIGHT: number = 460;

/** 便签页：小记风格 —— 分类下拉 + 卡片列表 + 回收站 + 加星 + 文件夹管理 */
@Component
export struct NotesView {
  @State notes: NoteItem[] = [];
  @State folders: string[] = [];
  @State folderCounts: number[] = [];
  @State category: string = CAT_ALL;
  @State showFolderMenu: boolean = false;
  @State showCreateInMenu: boolean = false;
  @State newFolderInMenu: string = '';
  @State subPage: string = '';
  @State editingId: number = 0;
  @State title: string = '';
  @State content: string = '';
  @State currentFolder: string = '默认';
  @State hint: string = '';
  @State linkedMemories: MemoryItem[] = [];
  /** 关联记忆是"从未有过"还是"曾经有但现在取不到"，空态文案要分开说 */
  @State linkedHadIds: boolean = false;
  @State showSearch: boolean = false;
  @State searchText: string = '';
  // 文件夹选择器
  @State newFolderName: string = '';
  @State renamingFolder: string = '';
  @State renameText: string = '';
  /** 正在做星标弹跳的便签 id（0 表示没有）。绑到图标的 scale 上，必须 @State 才会重绘 */
  @State starPulseId: number = 0;
  /** 桌面便签卡当前固定的是哪一条便签（0 = 自动：置顶或最近一条） */
  @State cardPinnedId: number = 0;
  private starBusy: boolean = false;
  // 编辑页所需的当前便签状态（卡片底部操作已移入编辑页）
  @State editingSynced: boolean = false;
  @State editingMemoryIds: string = '';
  @State editingCreatedAt: number = 0;
  @State editingUpdatedAt: number = 0;
  /** 沉浸式状态栏开启时，分类栏自己补状态栏高度 */
  @State headerTop: number = 0;
  /**
   * 「对话排版」配置：字号 / 行距 / 字体同时作用于便签正文，读到和写到同一套观感。
   * 便签页自己的界面文字（标题栏、按钮）不跟随缩放，避免整页被撑变形。
   */
  @State appearance: AppearanceConfig = {
    displayMode: 'system', interfaceFont: '', listView: 'card', immersiveStatus: false,
    bodyFont: '', bodyFace: 'system', bodyFontSize: 15, lineHeight: 1.6, paragraphSpacing: 10, bodyWidth: 75
  };
  @StorageLink(AppearanceService.VERSION_KEY) @Watch('reloadHeaderTop') appearanceVersion: number = 0;
  /** 记忆表任何写操作都会广播：在「AI 的记忆」里删掉关联记忆后，这里的按钮要立刻恢复 */
  @StorageLink(Events.MEMORY_CHANGED) @Watch('onMemoryChanged') memoryVersion: number = 0;
  /** 对话里「一键存便签」写进了 notes 表：切过来之前就要刷新，否则看不到刚存的那条 */
  @StorageLink(Events.NOTES_CHANGED) @Watch('onMemoryChanged') noteVersion: number = 0;
  /**
   * 外部请求「新建一条便签」（长按底部导航的便签）。
   * 值是一个时间戳：消费后立刻复位成 0，避免下次进入便签页又被推一次编辑页。
   */
  @StorageLink('noteNewRequest') @Watch('onNewNoteRequest') noteNewRequest: number = 0;
  /**
   * 「外观设置 → 界面字体」选中的字体。
   * 一级大标题必须和对话页昵称用同一套字族，否则同一个字号下笔画粗细不同，
   * 并排看就是一深一浅（用户 2026-12-12 指出「全部便签更黑一些」）。
   */
  @StorageLink('interfaceFont') interfaceFont: string = '';

  private memoryService: MemoryService = new MemoryService();
  /** 待删除的文件夹名（确认弹窗读取） */
  private pendingFolder: string = '';

  /** 删除文件夹：便签移回「默认」，不删便签本身 */
  private folderDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '删除文件夹',
      message: '这个文件夹里的便签会移回「默认」文件夹，便签本身不会被删除。',
      confirmText: '删除',
      danger: true,
      onConfirm: (): void => { this.deleteFolder(this.pendingFolder); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  reloadHeaderTop(): void {
    AppearanceService.applyHeaderTop((top: number, c: AppearanceConfig): void => {
      this.headerTop = top;
      this.appearance = c;
    });
  }

  aboutToAppear(): void {
    this.refresh();
    this.reloadHeaderTop();
    // 首次构建时 @Watch 不会触发：如果进来之前就有人按了「长按便签新建」，这里补一次
    if (this.noteNewRequest > 0) {
      setTimeout((): void => { this.onNewNoteRequest(); }, 40);
    }
    // 注册返回层级：文件夹选择器 → 编辑页/关联记忆 → 下拉/搜索 → 主页
    backNav.register('notes', (): boolean => {
      if (this.subPage === 'folderPicker') {
        this.subPage = 'editor';
        return true;
      }
      if (this.subPage === 'editor' || this.subPage === 'linked') {
        this.subPage = '';
        return true;
      }
      if (this.showFolderMenu) {
        this.showFolderMenu = false;
        this.showCreateInMenu = false;
        return true;
      }
      if (this.showSearch) {
        this.cancelSearch();
        return true;
      }
      return false;
    });
  }

  aboutToDisappear(): void {
    backNav.unregister('notes');
  }

  private async refresh(): Promise<void> {
    const cat: string = this.category;
    if (cat === CAT_TRASH) {
      this.notes = await this.memoryService.note.listTrash(300);
    } else if (cat === CAT_STARRED) {
      this.notes = await this.memoryService.note.listStarred(300);
    } else if (cat.indexOf('folder:') === 0) {
      this.notes = await this.memoryService.note.listByFolder(cat.substring(7), 300);
    } else if (this.showSearch && this.searchText.length > 0) {
      this.notes = await this.memoryService.note.search(this.searchText, 300);
    } else {
      this.notes = await this.memoryService.note.listAll(300);
    }
    this.folders = await this.memoryService.folder.listAll();
    const counts: number[] = [];
    for (const f of this.folders) {
      counts.push(await this.memoryService.folder.countNotes(f));
    }
    this.folderCounts = counts;
  }

  private categoryTitle(): string {
    if (this.category === CAT_STARRED) { return '加星便签'; }
    if (this.category === CAT_TRASH) { return '回收站'; }
    if (this.category.indexOf('folder:') === 0) { return this.category.substring(7); }
    return '全部便签';
  }

  /**
   * 触觉反馈统一放在动作方法里，而不是散在各个 onClick 上。
   *
   * 便签页有 27 处点击，同一个动作（打开编辑、存便签、删到回收站）往往有两三个入口
   * —— 卡片本体、右侧图标、空态按钮。写在方法里就一次覆盖全部入口，也不会因为
   * 后来加了个新入口而漏掉震动。
   */
  private async chooseCategory(cat: string): Promise<void> {
    HapticService.tap();
    this.category = cat;
    this.showFolderMenu = false;
    this.showCreateInMenu = false;
    this.showSearch = false;
    this.searchText = '';
    await this.refresh();
  }

  private async cancelSearch(): Promise<void> {
    HapticService.tap();
    this.showSearch = false;
    this.searchText = '';
    await this.refresh();
  }

  /** 在分类下拉里新建文件夹 */
  private async createFolderFromMenu(): Promise<void> {
    HapticService.tap();
    const name: string = this.newFolderInMenu.trim();
    if (name.length === 0) {
      this.hint = '请输入文件夹名称';
      return;
    }
    const ok: boolean = await this.memoryService.folder.add(name);
    this.hint = ok ? '已新建文件夹「' + name + '」' : '文件夹已存在';
    if (ok) {
      this.newFolderInMenu = '';
      this.showCreateInMenu = false;
    }
    await this.refresh();
  }

  /** 新建或编辑便签 */
  private openEditor(note?: NoteItem): void {
    HapticService.tap();
    if (note && note.id) {
      this.editingId = note.id;
      this.title = note.title;
      this.content = note.content;
      this.currentFolder = note.folder;
      this.editingSynced = note.isSyncedToMemory && note.memoryIds.length > 0;
      this.editingMemoryIds = note.memoryIds;
      this.editingCreatedAt = note.createdAt;
      this.editingUpdatedAt = note.updatedAt;
    } else {
      this.editingId = 0;
      this.title = '';
      this.content = '';
      this.currentFolder = this.category.indexOf('folder:') === 0 ? this.category.substring(7) : '默认';
      this.editingSynced = false;
      this.editingMemoryIds = '';
      this.editingCreatedAt = 0;
      this.editingUpdatedAt = 0;
    }
    this.hint = '';
    this.subPage = 'editor';
    // 桌面便签卡固定的是哪一条：每次进编辑页都重读，在设置页换过也能对上
    WidgetService.getPinnedNoteId().then((id: number): void => {
      this.cardPinnedId = id;
    }).catch((): void => {});
    // 每次进编辑页都核对一遍关联记忆是否还在（可能刚在「AI 的记忆」里删掉）
    if (note && note.id) {
      this.verifySyncedState(note).catch((e: Error): void => {
        this.hint = '校验关联记忆失败：' + e.message;
      });
    }
  }

  /**
   * 响应「长按导航便签」发来的新建请求。
   * 已经在子页（编辑 / 文件夹选择 / 关联记忆）时直接忽略 —— 不能把用户正在写的东西冲掉。
   */
  onNewNoteRequest(): void {
    const stamp: number = this.noteNewRequest;
    if (stamp <= 0) {
      return;
    }
    this.noteNewRequest = 0; // 消费掉，再来一次才需要新的时间戳
    if (this.subPage.length > 0) {
      return;
    }
    this.showFolderMenu = false;
    this.showCreateInMenu = false;
    this.showSearch = false;
    this.openEditor();
  }

  /** 记忆变更广播：刷新列表；编辑页开着就同步核对按钮状态 */
  onMemoryChanged(): void {
    this.refresh();
    if (this.subPage === 'editor' && this.editingId > 0) {
      this.memoryService.note.getById(this.editingId).then((n: NoteItem | undefined) => {
        if (n) {
          this.verifySyncedState(n).catch((e: Error): void => {
            this.hint = '校验关联记忆失败：' + e.message;
          });
        }
      });
    }
  }

  /**
   * 核对便签记录的关联记忆是否还存在。
   * 关联记忆全被删掉 → 复位成「未喂给 AI」并写回数据库，按钮才会恢复；
   * 只删了一部分 → 收敛 memoryIds，按钮继续显示剩余条数。
   */
  private async verifySyncedState(note: NoteItem): Promise<void> {
    if (!note.id || !note.isSyncedToMemory || note.memoryIds.length === 0) {
      return;
    }
    const alive: MemoryItem[] = await this.memoryService.memory.getByIds(note.memoryIds);
    if (alive.length === 0) {
      this.editingSynced = false;
      this.editingMemoryIds = '';
      this.linkedHadIds = false;
      this.linkedMemories = [];
      await this.memoryService.note.setSyncState(note.id, false, '');
      this.hint = '关联记忆已被删除，可重新喂给 AI';
      await this.refresh();
      return;
    }
    const ids: string = alive.filter((m: MemoryItem) => m.id !== undefined)
      .map((m: MemoryItem) => String(m.id)).join(',');
    this.editingMemoryIds = ids;
    this.editingSynced = true;
  }

  private async saveNote(): Promise<void> {
    HapticService.confirm();
    const text: string = this.content.trim();
    if (text.length === 0) {
      this.hint = '内容不能为空';
      return;
    }
    const folderName: string = this.currentFolder.length > 0 ? this.currentFolder : '默认';
    if (this.editingId > 0) {
      const old: NoteItem | undefined = await this.memoryService.note.getById(this.editingId);
      if (old) {
        const contentChanged: boolean = old.content !== text;
        old.title = this.title.trim();
        old.content = text;
        old.folder = folderName;
        if (contentChanged) {
          // 正文改了，旧记忆就对不上了：复位同步状态，允许重新喂给 AI（旧记忆可在「AI 的记忆」里删）
          old.isSyncedToMemory = false;
          old.memoryIds = '';
        }
        await this.memoryService.note.update(old);
        if (contentChanged) {
          this.editingSynced = false;
          this.editingMemoryIds = '';
          this.hint = '便签已更新，内容有改动，可重新喂给 AI';
        }
      }
      if (this.hint.length === 0) {
        this.hint = '便签已更新';
      }
    } else {
      await this.memoryService.saveNote(this.title.trim(), text, '', folderName);
      this.hint = '便签已保存（尚未喂给 AI）';
    }
    this.subPage = '';
    await this.refresh();
  }

  /** 打开文件夹选择器（编辑器内点击「文件夹」行） */
  private openFolderPicker(): void {
    HapticService.tap();
    this.newFolderName = '';
    this.renamingFolder = '';
    this.renameText = '';
    this.subPage = 'folderPicker';
  }

  /** 选择器内新建文件夹并选中 */
  private async createFolderInPicker(): Promise<void> {
    HapticService.tap();
    const name: string = this.newFolderName.trim();
    if (name.length === 0) {
      this.hint = '请输入文件夹名称';
      return;
    }
    const ok: boolean = await this.memoryService.folder.add(name);
    if (ok) {
      this.currentFolder = name;
      this.newFolderName = '';
      this.hint = '已新建并选中「' + name + '」';
    } else {
      this.hint = '文件夹已存在';
    }
    await this.refresh();
  }

  /** 提交重命名 */
  private async submitRename(): Promise<void> {
    HapticService.tap();
    const name: string = this.renameText.trim();
    if (name.length === 0) {
      this.hint = '请输入新名称';
      return;
    }
    const ok: boolean = await this.memoryService.folder.rename(this.renamingFolder, name);
    if (ok) {
      if (this.currentFolder === this.renamingFolder) {
        this.currentFolder = name;
      }
      if (this.category === 'folder:' + this.renamingFolder) {
        this.category = 'folder:' + name;
      }
      this.hint = '已重命名为「' + name + '」';
      this.renamingFolder = '';
      this.renameText = '';
    } else {
      this.hint = '重命名失败：名称为空或已存在';
    }
    await this.refresh();
  }

  /** 删除文件夹（默认文件夹不可删）：其中的便签移回「默认」 */
  private async deleteFolder(name: string): Promise<void> {
    if (name.length === 0 || name === '默认') {
      return;
    }
    HapticService.confirm();
    const ok: boolean = await this.memoryService.folder.remove(name);
    if (ok) {
      if (this.currentFolder === name) {
        this.currentFolder = '默认';
      }
      if (this.category === 'folder:' + name) {
        this.category = CAT_ALL;
      }
      if (this.renamingFolder === name) {
        this.renamingFolder = '';
        this.renameText = '';
      }
      this.hint = '已删除文件夹「' + name + '」，其中的便签已移回「默认」';
    } else {
      this.hint = '默认文件夹不能删除';
    }
    await this.refresh();
  }

  private async trashNote(note: NoteItem): Promise<void> {
    if (note.id) {
      HapticService.tap();
      await this.memoryService.note.moveToTrash(note.id);
      await this.refresh();
    }
  }

  private async restoreNote(note: NoteItem): Promise<void> {
    if (note.id) {
      HapticService.tap();
      await this.memoryService.note.restore(note.id);
      await this.refresh();
    }
  }

  private async deleteForever(note: NoteItem): Promise<void> {
    if (note.id) {
      HapticService.confirm();
      await this.memoryService.note.delete(note.id);
      await this.refresh();
    }
  }

  private async emptyTrash(): Promise<void> {
    HapticService.confirm();
    await this.memoryService.note.emptyTrash();
    await this.refresh();
  }

  /**
   * 星标：先弹一下再落库。
   * 不能「点了直接 toggleStar」——refresh 会立刻重建卡片，scale 动画还没开始就被替换掉了。
   * 两段各 120ms：放大 → 回落，之后才写库刷新，肉眼看就是「按下去弹了一下、变成实心」。
   * starBusy 防连点：快速双击会在同一个旧状态上算两次反，结果又变回原样。
   */
  private starPulse(note: NoteItem): void {
    const id: number = note.id ?? 0;
    if (this.starBusy || id === 0) {
      return;
    }
    HapticService.tap();
    this.starBusy = true;
    this.starPulseId = id;
    setTimeout((): void => {
      this.starPulseId = 0;
      setTimeout((): void => {
        this.starBusy = false;
        this.toggleStar(note);
      }, 120);
    }, 120);
  }

  private async toggleStar(note: NoteItem): Promise<void> {
    if (note.id) {
      await this.memoryService.note.setStarred(note.id, !note.isStarred);
      await this.refresh();
    }
  }

  /** 置顶 / 取消置顶：置顶便签始终在最前，内部按更新时间排 */
  private async togglePin(note: NoteItem): Promise<void> {
    if (note.id) {
      HapticService.tap();
      await this.memoryService.note.setPinned(note.id, !note.isPinned);
      this.hint = note.isPinned ? '已取消置顶' : '已置顶，便签移到最前';
      await this.refresh();
    }
  }

  /** 当前这条便签是不是正在桌面便签卡上显示 */
  private isOnCard(): boolean {
    return this.editingId > 0 && this.cardPinnedId === this.editingId;
  }

  /**
   * 「加入桌面便签卡」/「取消」。
   * 桌面便签卡默认显示置顶或最近一条，但用户常常想让某一条长期留在桌面 ——
   * 所以这里给一个明确的选择入口：指定了就一直显示它，取消就回到自动。
   */
  private async toggleCardPin(): Promise<void> {
    if (this.editingId <= 0) {
      return;
    }
    HapticService.confirm();
    if (this.isOnCard()) {
      await WidgetService.setPinnedNoteId(0);
      this.cardPinnedId = 0;
      this.hint = '已从桌面便签卡移除，桌面改回显示置顶或最近一条';
    } else {
      await WidgetService.setPinnedNoteId(this.editingId);
      this.cardPinnedId = this.editingId;
      this.hint = '已加入桌面便签卡，桌面上就显示这一条';
    }
  }

  private async feedToAi(note: NoteItem): Promise<void> {
    if (!note.id) {
      return;
    }
    if (note.isSyncedToMemory && note.memoryIds.length > 0) {
      return;
    }
    HapticService.confirm();
    this.hint = '正在抽取记忆…';
    try {
      const ids: number[] = await this.memoryService.syncNoteToMemory(note.id);
      this.hint = '已喂给 AI，写入 ' + ids.length + ' 条记忆，可到「AI 的记忆」查看';
    } catch (e) {
      this.hint = '抽取失败：' + (e as Error).message;
    }
    await this.refresh();
  }

  /** 编辑页内喂给 AI：从便签抽取记忆，成功后即时刷新编辑页状态 */
  private async feedCurrentToAi(): Promise<void> {
    if (this.editingId <= 0 || this.editingSynced) {
      return;
    }
    HapticService.confirm();
    this.hint = '正在抽取记忆…';
    try {
      const ids: number[] = await this.memoryService.syncNoteToMemory(this.editingId);
      // 只有真的写进记忆才算「已记住」，否则按钮必须留在「喂给AI」，
      // 不然点进去看到空列表，用户会以为记忆被清掉了（本次修的 bug）。
      if (ids.length > 0) {
        this.editingSynced = true;
        this.editingMemoryIds = ids.join(',');
        this.hint = '已喂给 AI，写入 ' + ids.length + ' 条记忆';
      } else {
        this.editingSynced = false;
        this.editingMemoryIds = '';
        this.hint = '没有可记住的内容，未写入记忆';
      }
    } catch (e) {
      this.hint = '抽取失败：' + (e as Error).message;
    }
    await this.refresh();
  }

  /** 编辑页内删除便签：软删除到回收站，可恢复 */
  private async trashCurrentNote(): Promise<void> {
    if (this.editingId <= 0) {
      return;
    }
    HapticService.tap();
    await this.memoryService.note.moveToTrash(this.editingId);
    this.subPage = '';
    this.hint = '已移到回收站';
    await this.refresh();
  }

  /** 编辑页显示的时间信息（原卡片底部那行移到这里） */
  private timeInfo(): string {
    return '添加时间：' + new Date(this.editingCreatedAt).toLocaleString() +
      '　更新：' + new Date(this.editingUpdatedAt).toLocaleString();
  }

  /** 关联记忆数量（编辑页按钮文案用） */
  private linkedCount(): number {
    if (this.editingMemoryIds.length === 0) {
      return 0;
    }
    return this.editingMemoryIds.split(',').filter((s: string) => s.length > 0).length;
  }

  private linkedLabel(): string {
    const n: number = this.linkedCount();
    return n > 0 ? '已记住 ' + n + ' 条 · 查看' : '已记住 · 查看';
  }

  private async showMemoryIds(ids: string): Promise<void> {
    HapticService.tap();
    this.linkedHadIds = ids.length > 0;
    const alive: MemoryItem[] = ids.length > 0 ? await this.memoryService.memory.getByIds(ids) : [];
    this.linkedMemories = alive;
    // 点「查看」时记忆已被删光：顺手复位，别让按钮继续停在「已记住 · 查看」
    if (ids.length > 0 && alive.length === 0 && this.editingId > 0) {
      await this.memoryService.note.setSyncState(this.editingId, false, '');
      this.editingSynced = false;
      this.editingMemoryIds = '';
      this.hint = '关联记忆已被删除，可重新喂给 AI';
      await this.refresh();
    }
    this.subPage = 'linked';
  }

  /**
   * 单条便签卡片。
   * 铁律：卡片根组件禁止绑整卡 onClick —— 它会吞掉内部按钮的点击（实测点星标会打开编辑页）。
   * 打开编辑只绑在标题 / 正文上；所有操作按钮用独立容器承载 onClick，热区 ≥44vp。
   */
  @Builder
  noteCard(note: NoteItem, index: number) {
    Column() {
      Row() {
        Text(note.title.length > 0 ? note.title : '无标题')
          .fontSize(15).fontWeight(FontWeight.Medium).fontColor('#232323')
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ minHeight: 44 })
          .onClick((): void => { if (this.category !== CAT_TRASH) { this.openEditor(note); } })
        if (this.category === CAT_TRASH) {
          Row() {
            Text('恢复').fontSize(12).fontColor('#059669')
          }
          .height(44).constraintSize({ minWidth: 44 }).padding({ left: 10, right: 10 })
          .justifyContent(FlexAlign.Center)
          .onClick((): void => { this.restoreNote(note); })
          Row() {
            Text('删除').fontSize(12).fontColor('#D9483B')
          }
          .height(44).constraintSize({ minWidth: 44 }).padding({ left: 10, right: 10 })
          .justifyContent(FlexAlign.Center).margin({ left: 8 })
          .onClick((): void => { this.deleteForever(note); })
        } else {
          // 置顶：无背景浅灰小字，紧贴星标左侧；星标只留图标，不再套圆形底色
          Row({ space: 2 }) {
            Row() {
              Text(note.isPinned ? '已置顶' : '置顶')
                .fontSize(11).fontColor(note.isPinned ? '#8C8C8C' : '#B3B3B3')
            }
            .height(40).padding({ left: 6, right: 2 })
            .justifyContent(FlexAlign.Center)
            .onClick((): void => { this.togglePin(note); })

            Row() {
              Text(note.isStarred ? '★' : '☆').fontSize(20)
                .fontColor(note.isStarred ? '#E0A83C' : '#B3B3B3')
                .scale({
                  x: this.starPulseId === note.id ? 1.3 : 1,
                  y: this.starPulseId === note.id ? 1.3 : 1
                })
                .animation({ duration: 120, curve: Curve.EaseOut })
            }
            .width(38).height(40)
            .justifyContent(FlexAlign.Center)
            .onClick((): void => { this.starPulse(note); })
          }
          .alignItems(VerticalAlign.Center)
        }
      }.width('100%').alignItems(VerticalAlign.Center)

      // 正文展示 + 同样可点进编辑。
      // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
      // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
      // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、AI 的记忆保持同一观感。
      Text(note.content)
        .fontSize(AppearanceService.bodySize(this.appearance))
        .fontFamily(AppearanceService.bodyFamily(this.appearance))
        .fontColor('#666666').width('100%')
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        .lineHeight(AppearanceService.bodyLine(this.appearance)).margin({ top: 8 })
        .onClick((): void => { if (this.category !== CAT_TRASH) { this.openEditor(note); } })

      // 文件夹 / 时间 / 喂给AI / 删除 已移入编辑页，卡片只保留标题、正文与置顶/星标
    }
    .width('100%').padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        Row({ space: 6 }) {
          // 分类下拉：去掉白底，只留标题文字 + 小箭头，降低顶部噪音
          Row({ space: 6 }) {
            Text(this.categoryTitle())
              .fontSize(AppearanceService.titleSize(this.appearance, TITLE_PAGE))
              .fontWeight(FontWeight.Medium)
              .letterSpacing(0.6).fontColor('#232323')
              // 与对话页昵称同一套字族（含「大标题字体」设置）；未设置时空串 = 跟随系统
              .fontFamily(this.interfaceFont)
              // 文件夹名是用户自定内容：限宽 + 单行省略，字号放大后也不会把右侧按钮挤出屏幕
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: '56%' })
            Text(this.showFolderMenu ? '▴' : '▾').fontSize(12).fontColor('#8C8C8C')
          }
          .height(44).padding({ right: 8 })
          .onClick((): void => {
            HapticService.tap();
            this.showFolderMenu = !this.showFolderMenu;
            this.showCreateInMenu = false;
          })

          Blank()
          if (!this.showSearch) {
            if (this.category !== CAT_TRASH) {
              Row() {
                Text('+ 新建').fontSize(13).fontColor('#FFFFFF').fontWeight(FontWeight.Medium)
              }
              .height(40).padding({ left: 14, right: 14 })
              .backgroundColor('#10B981').borderRadius(20)
              .responseRegion({ x: 0, y: -2, width: '100%', height: 44 })
              .onClick((): void => { this.openEditor(); })
            }
            // 搜索：只留绿色放大镜，不再套白色圆形底
            Row() {
              LineIcon({ name: 'search', color: '#059669', iconSize: 22 })
            }
            .width(44).height(44).justifyContent(FlexAlign.Center)
            .onClick((): void => {
              HapticService.tap();
              this.showSearch = true;
              this.showFolderMenu = false;
            })
          }
        }
        .width('100%').padding({ left: 16, right: 16, top: 8 + this.headerTop, bottom: 8 })
        .alignItems(VerticalAlign.Center)

      // 搜索栏：原来用 if 直接插进布局树，展开/收起时列表会瞬间被顶下去。
      // 改成常驻节点 + 高度/透明度过渡，列表跟着滑动；收起时高度 0 + clip，输入框不可见也不可点。
      Column() {
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            Row() {
              LineIcon({ name: 'search', color: '#8C8C8C', iconSize: 16 })
            }
            .width(18).height(18).justifyContent(FlexAlign.Center)
            TextInput({ text: this.searchText, placeholder: '搜索便签内容…' })
              .layoutWeight(1).height(40).fontSize(14)
              .backgroundColor('#FFFFFF').borderRadius(20).border({ width: 1, color: '#E5E5E5' })
              .onChange((v: string): void => { this.searchText = v; this.refresh(); })
            if (this.searchText.length > 0) {
              Row() {
                Text('×').fontSize(17).fontColor('#8C8C8C')
              }
              .width(44).height(44).justifyContent(FlexAlign.Center)
              .onClick((): void => { HapticService.tap(); this.searchText = ''; this.refresh(); })
            }
          }
          .layoutWeight(1).height(44).padding({ left: 6, right: 2 })
          .backgroundColor('#F2F4F3').borderRadius(22)

          Row() {
            Text('取消').fontSize(13).fontColor('#059669')
          }
          .height(44).constraintSize({ minWidth: 44 }).padding({ left: 8, right: 8 })
          .justifyContent(FlexAlign.Center)
          .onClick((): void => { this.cancelSearch(); })
        }
        .width('100%').padding({ left: 16, right: 16, top: 0, bottom: 6 })
      }
      .width('100%')
      .height(this.showSearch ? 50 : 0)
      .opacity(this.showSearch ? 1 : 0)
      .clip(true)
      .animation({ duration: Motion.BODY, curve: Curve.FastOutSlowIn })

        if (this.category === CAT_TRASH && this.notes.length > 0) {
          Row() {
            Blank()
            Text('清空回收站').fontSize(12).fontColor('#D9483B')
              .onClick((): void => { this.emptyTrash(); })
          }.width('100%').padding({ left: 16, right: 16, bottom: 6 })
        }

        if (this.hint.length > 0) {
          Text(this.hint).fontSize(12).fontColor('#8C8C8C')
            .width('100%').padding({ left: 16, right: 16, bottom: 4 })
        }

        Scroll() {
          Column({ space: 12 }) {
            if (this.notes.length === 0) {
              Text(this.category === CAT_TRASH ? '回收站是空的' : '还没有便签，点右上角「+ 新建」记下第一条想法')
                .fontSize(13).fontColor('#B3B3B3').padding(40)
            }
            ForEach(this.notes, (note: NoteItem, index: number) => {
              this.noteCard(note, index)
            }, (note: NoteItem, index: number) => String(note.id ?? index) + '_' + note.isStarred + '_' + note.isPinned + '_' + note.isSyncedToMemory + '_' + note.updatedAt + '_' + note.deletedAt)
          }
          .width('100%').padding({ left: 16, right: 16, bottom: 112, top: 6 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
      }
      .width('100%').height('100%').backgroundColor('#F5F7F6')
      // 与「我的」一致：子页推入时首页左让 10vp，配合子页淡入形成层次
      .translate({ x: this.subPage.length > 0 ? -Motion.SHIFT : 0 })
      .animation({ duration: Motion.PAGE_IN, curve: Curve.FastOutSlowIn })

      // 分类弹层：遮罩 + 浮起卡片（原先内联在标题下面，把列表整体往下顶，也没有点击收起的区域）
      if (this.showFolderMenu) {
        Column()
          .width('100%').height('100%')
          .backgroundColor('rgba(0,0,0,0.05)')
          .onClick((): void => {
            this.showFolderMenu = false;
            this.showCreateInMenu = false;
          })
        // 左右留白交给这层 Row：以前用 calc(100% - 36px) + position，
        // 但 calc 里的 px 是物理像素（1260 屏上 36px≈12vp），卡片会超出屏幕右侧被裁掉。
        Row() {
          this.folderMenuCard()
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: this.headerTop + 62 })
        .alignItems(VerticalAlign.Top)
      }

      // 三个子页共用一套 push/pop。外面包一层 Stack 是因为 transition 必须挂在
      // if 直接包裹的节点上；子页 builder 的根节点是 Column，包一层不改变任何布局。
      if (this.subPage === 'editor') {
        Stack({ alignContent: Alignment.Top }) {
          this.editorPage()
        }
        .width('100%').height('100%')
        .transition(Motion.page())
      }
      if (this.subPage === 'folderPicker') {
        Stack({ alignContent: Alignment.Top }) {
          this.folderPickerPage()
        }
        .width('100%').height('100%')
        .transition(Motion.page())
      }
      if (this.subPage === 'linked') {
        Stack({ alignContent: Alignment.Top }) {
          this.linkedPage()
        }
        .width('100%').height('100%')
        .transition(Motion.page())
      }
    }
    .width('100%').height('100%')
  }

  /**
   * 分类弹层卡片：浮在遮罩之上，距标题约 6vp，四周重投影。
   * 文件夹多时内部滚动（maxHeight 460），不会拖出屏幕。
   */
  @Builder
  folderMenuCard() {
    Column() {
      Scroll() {
        Column({ space: 2 }) {
          this.menuRow('list', '全部便签', CAT_ALL, false)
          this.menuRow('star', '加星便签', CAT_STARRED, false)
          this.menuRow('trash', '回收站', CAT_TRASH, false)
          // 分隔线：把「固定分类」和「文件夹 / 新建」分成两组
          Divider().strokeWidth(0.5).color('#EBEFEC').margin({ top: 6, bottom: 6 })
          ForEach(this.folders, (folder: string, index: number) => {
            this.menuRow('folder', folder, 'folder:' + folder, folder !== '默认')
          }, (folder: string, index: number) => folder)
          Divider().strokeWidth(0.5).color('#EBEFEC').margin({ top: 6, bottom: 6 })
          Row({ space: 10 }) {
            Row() {
              Text('＋').fontSize(15).fontColor('#059669')
            }
            .width(22).height(22).justifyContent(FlexAlign.Center)
            Text('新建文件夹').fontSize(14).fontColor('#059669').layoutWeight(1)
          }
          .width('100%').padding({ left: 10, right: 10 })
          .constraintSize({ minHeight: 44 })
          .backgroundColor('#FFFFFF').borderRadius(8)
          .onClick((): void => { HapticService.tap(); this.showCreateInMenu = !this.showCreateInMenu; })
          if (this.showCreateInMenu) {
            Row({ space: 8 }) {
              TextInput({ text: this.newFolderInMenu, placeholder: '输入文件夹名称' })
                .layoutWeight(1).height(36).fontSize(13)
                .backgroundColor('#FFFFFF').borderRadius(10).border({ width: 1, color: '#E5E5E5' })
                .padding({ left: 12, right: 12 })
                .onChange((v: string): void => { this.newFolderInMenu = v; })
              Text('确定').fontSize(13).fontColor('#FFFFFF')
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .backgroundColor('#10B981').borderRadius(16)
                .onClick((): void => { this.createFolderFromMenu(); })
            }
            .width('100%').padding({ left: 10, right: 10, top: 4, bottom: 4 })
          }
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: MENU_MAX_HEIGHT })
      .scrollBar(BarState.Auto)
      .align(Alignment.Top)
    }
    .width('100%')
    .padding(8)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .shadow({ radius: 30, color: '#26000000', offsetY: 12 })
  }

  /**
   * 弹层里的一行：图标统一走 LineIcon（线性风格一致，不再混用 ▤ / ★ / ⌫ / □ 这几个字形）。
   * 行高 44 起步，手指好点；选中态保留浅绿底 + 右侧对勾，左侧图标始终置灰。
   */
  @Builder
  menuRow(icon: string, label: string, cat: string, deletable: boolean) {
    Row({ space: 10 }) {
      Row() {
        LineIcon({ name: icon, color: '#8C8C8C', iconSize: 18 })
      }
      .width(22).height(22).justifyContent(FlexAlign.Center)
      Text(label).fontSize(14).fontColor('#333').layoutWeight(1)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.category === cat) {
        Text('✓').fontSize(14).fontColor('#059669')
      }
      if (deletable) {
        Row() {
          LineIcon({ name: 'trash', color: '#C0584A', iconSize: 15 })
        }
        .width(40).height(40).justifyContent(FlexAlign.Center)
        .onClick((): void => {
          HapticService.tap();
          this.pendingFolder = label;
          this.folderDialog.open();
        })
      }
    }
    .width('100%').padding({ left: 10, right: 6 })
    .constraintSize({ minHeight: 44 })
    .backgroundColor(this.category === cat ? '#ECFDF5' : '#FFFFFF')
    .borderRadius(8)
    .onClick((): void => { this.chooseCategory(cat); })
  }

  /** 便签编辑页：内容从顶部开始顺序排列 */
  @Builder
  editorPage() {
    Column() {
      Row() {
        BackButton({ iconSize: AppearanceService.titleSize(this.appearance, 26), onTap: (): void => { this.subPage = ''; } })
        Text(this.editingId > 0 ? '编辑便签' : '新便签')
          .fontSize(AppearanceService.titleSize(this.appearance, TITLE_SUB)).fontWeight(FontWeight.Medium).fontColor('#232323')
        Blank()
        Text('保存').fontSize(13).fontColor('#FFFFFF')
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor('#10B981').borderRadius(17)
          .onClick((): void => { this.saveNote(); })
      }
      .width('100%').padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 8 })
      .alignItems(VerticalAlign.Center)

      // 不用外层 Scroll：正文输入框自己吃掉剩余高度，长文本在框内上下滑动，
      // 否则外层 Scroll 会抢走拖动手势，内容一多就没法滚动查看和定位光标。
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          TextInput({ text: this.title, placeholder: '标题（可选）' })
            .layoutWeight(1).height(40).fontSize(15)
            .backgroundColor('#FFFFFF').borderRadius(10).border({ width: 1, color: '#E5E5E5' })
            .padding({ left: 12, right: 12 })
            .maxLength(NOTE_TITLE_MAX)
            .onChange((v: string): void => { this.title = v; })
          Text(this.title.length + '/' + NOTE_TITLE_MAX)
            .fontSize(10).fontColor('#B3B3B3').width(46).textAlign(TextAlign.End).flexShrink(0)
        }
        .width('100%').alignItems(VerticalAlign.Center)

        TextArea({ text: this.content, placeholder: '记点什么…例如：我对花生过敏，下周要去上海出差' })
          .layoutWeight(1).constraintSize({ minHeight: 150 })
          .fontSize(AppearanceService.bodySize(this.appearance))
          .fontFamily(AppearanceService.bodyFamily(this.appearance))
          .backgroundColor('#FFFFFF').borderRadius(10).border({ width: 1, color: '#E5E5E5' })
          .padding({ left: 12, right: 12, top: 10 })
          .maxLength(NOTE_BODY_MAX)
          .onChange((v: string): void => { this.content = v; })

        Row() {
          Text('正文 ' + this.content.length + ' / ' + NOTE_BODY_MAX + ' 字')
            .fontSize(10).fontColor(this.content.length >= NOTE_BODY_MAX ? '#C0584A' : '#B3B3B3')
          Blank()
          if (this.content.length > 400) {
            Text('框内可上下滑动').fontSize(10).fontColor('#B3B3B3')
          }
        }
        .width('100%')

        Row({ space: 8 }) {
          Text('文件夹：').fontSize(12).fontColor('#8C8C8C')
          Text(this.currentFolder).fontSize(13).fontColor('#059669').layoutWeight(1)
          Text('选择 ›').fontSize(12).fontColor('#059669')
        }
        .width('100%').height(42).padding({ left: 12, right: 12 })
        .backgroundColor('#F2F4F3').borderRadius(8)
        .onClick((): void => { this.openFolderPicker(); })

        if (this.editingId > 0) {
          Column({ space: 8 }) {
            Text(this.timeInfo()).fontSize(11).fontColor('#8C8C8C').width('100%')

            // 加入桌面便签卡：便签页里唯一一处「往桌面送东西」的入口。
            // 放在时间下方、动作按钮上方 —— 它不是内容操作，是「这条要不要留在桌面上」。
            Row({ space: 10 }) {
              LineIcon({
                name: 'note',
                color: this.isOnCard() ? '#3E7153' : '#9A9A9A',
                iconSize: 18
              })
              Column({ space: 2 }) {
                Text('桌面便签卡').fontSize(12).fontColor('#232323')
                Text(this.isOnCard() ? '桌上正显示这一条' : '把这一条固定到桌面，抬眼就能看见')
                  .fontSize(10).fontColor('#8C8C8C')
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text(this.isOnCard() ? '已加入' : '加入桌面便签卡')
                .fontSize(11)
                .fontColor(this.isOnCard() ? '#2E5F43' : '#FFFFFF')
                .padding({ left: 11, right: 11, top: 5, bottom: 5 })
                .backgroundColor(this.isOnCard() ? '#E8F2EC' : '#5A9E72')
                .borderRadius(14)
            }
            .width('100%').padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .backgroundColor('#F7F9F8').borderRadius(10)
            .alignItems(VerticalAlign.Center)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText(this.isOnCard() ? '从桌面便签卡移除' : '加入桌面便签卡')
            .onClick((): void => { this.toggleCardPin(); })

            // 两个按钮分列左右：左边是主动作「喂给AI / 已记住」，右边是破坏性「删除便签」。
            // 之前都挤在左侧、只隔 10vp，误触概率高；现在用 SpaceBetween 拉开到整行两端，
            // 删除离拇指默认落点最远，视觉上也明确分成"主操作 / 危险操作"两组。
            Row({ space: 10 }) {
              if (this.editingSynced) {
                Row() {
                  Text(this.linkedLabel()).fontSize(12).fontColor('#2E5F43')
                }
                .height(44).constraintSize({ minWidth: 88 }).padding({ left: 12, right: 12 })
                .justifyContent(FlexAlign.Center)
                .backgroundColor('#E8F2EC').borderRadius(22)
                .onClick((): void => { this.showMemoryIds(this.editingMemoryIds); })
              } else {
                Row() {
                  Text('喂给AI').fontSize(12).fontColor('#FFFFFF')
                }
                .height(44).constraintSize({ minWidth: 72 }).padding({ left: 12, right: 12 })
                .justifyContent(FlexAlign.Center)
                .backgroundColor('#5A9E72').borderRadius(22)
                .onClick((): void => { this.feedCurrentToAi(); })
              }
              Row() {
                Text('删除便签').fontSize(12).fontColor('#D9483B')
              }
              .height(44).constraintSize({ minWidth: 72 }).padding({ left: 12, right: 12 })
              .justifyContent(FlexAlign.Center)
              .backgroundColor('#FBE9E5').borderRadius(22)
              .onClick((): void => { this.trashCurrentNote(); })
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)
          }
          .width('100%').padding(12)
          .backgroundColor('#FFFFFF').borderRadius(16)
          .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
        }

        Text('便签先保存在本机；需要时点上方「喂给AI」才会抽取为记忆。')
          .fontSize(11).fontColor('#B3B3B3')
      }
      // bottom 100：底部悬浮导航（高 68 + 下边距 24）盖在整页之上，
      // 不留这段空白，输入框和操作按钮会被导航胶囊压住
      .width('100%').layoutWeight(1).padding({ left: 16, right: 16, top: 8, bottom: 100 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%').height('100%').backgroundColor('#F5F7F6')
  }

  /** 文件夹选择器：参考锤子便签「转移至其它文件夹」白色卡片 + 勾选 + 底部 + 新建 */
  @Builder
  folderPickerPage() {
    Column() {
      Row() {
        BackButton({ iconSize: AppearanceService.titleSize(this.appearance, 26), onTap: (): void => {
          if (this.renamingFolder.length > 0) {
            this.renamingFolder = '';
            this.renameText = '';
          } else {
            this.subPage = 'editor';
          }
        } })
        Text('选择文件夹').fontSize(AppearanceService.titleSize(this.appearance, TITLE_SUB)).fontWeight(FontWeight.Medium)
          .letterSpacing(0.6).fontColor('#232323')
      }
      .width('100%').padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 12 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 10 }) {
          Column({ space: 4 }) {
            Text('选择文件夹').fontSize(13).fontColor('#8C8C8C')
              .width('100%').padding({ left: 14, right: 14, top: 12, bottom: 4 })

            ForEach(this.folders, (folder: string, index: number) => {
              Column({ space: 0 }) {
                Row({ space: 10 }) {
                  Text('▤').fontSize(15).fontColor('#8C8C8C').width(20)
                  Text(folder).fontSize(14).fontColor('#333').layoutWeight(1)
                  if (folder !== '默认') {
                    Row() {
                      Text('✎').fontSize(14).fontColor('#8C8C8C')
                    }
                    .width(36).height(36).justifyContent(FlexAlign.Center)
                    .onClick((): void => {
                      this.renamingFolder = folder;
                      this.renameText = folder;
                    })
                    Row() {
                      LineIcon({ name: 'trash', color: '#C0584A', iconSize: 15 })
                    }
                    .width(36).height(36).justifyContent(FlexAlign.Center)
                    .onClick((): void => {
                      this.pendingFolder = folder;
                      this.folderDialog.open();
                    })
                  }
                  Text(index < this.folderCounts.length ? String(this.folderCounts[index]) : '0')
                    .fontSize(12).fontColor('#B3B3B3')
                  if (this.currentFolder === folder) {
                    Text('✓').fontSize(15).fontColor('#059669').width(20).textAlign(TextAlign.Center)
                  }
                }
                .width('100%').padding({ left: 14, right: 14, top: 11, bottom: 11 })
                .backgroundColor(this.currentFolder === folder ? '#ECFDF5' : '#FFFFFF')
                .onClick((): void => {
                  if (this.renamingFolder.length > 0) {
                    return;
                  }
                  this.currentFolder = folder;
                  this.subPage = 'editor';
                })

                if (this.renamingFolder === folder) {
                  Row({ space: 8 }) {
                    TextInput({ text: this.renameText, placeholder: '新名称' })
                      .layoutWeight(1).height(36).fontSize(13)
                      .backgroundColor('#FFFFFF').borderRadius(10).border({ width: 1, color: '#E5E5E5' })
                      .padding({ left: 12, right: 12 })
                      .onChange((v: string): void => { this.renameText = v; })
                    Text('确定').fontSize(13).fontColor('#FFFFFF')
                      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                      .backgroundColor('#10B981').borderRadius(16)
                      .onClick((): void => { this.submitRename(); })
                  }
                  .width('100%').padding({ left: 14, right: 14, top: 6, bottom: 10 })
                }
              }
            }, (folder: string, index: number) => folder)

            Row().width('100%').height(8)
            Row({ space: 10 }) {
              Text('＋').fontSize(16).fontColor('#059669').width(20)
              TextInput({ text: this.newFolderName, placeholder: '新建文件夹' })
                .layoutWeight(1).height(36).fontSize(13)
                .backgroundColor('#FFFFFF').borderRadius(10).border({ width: 1, color: '#E5E5E5' })
                .padding({ left: 12, right: 12 })
                .onChange((v: string): void => { this.newFolderName = v; })
              Text('创建').fontSize(13).fontColor('#FFFFFF')
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor('#10B981').borderRadius(16)
                .onClick((): void => { this.createFolderInPicker(); })
            }
            .width('100%').padding({ left: 14, right: 14, top: 6, bottom: 14 })
          }
          .width('100%').backgroundColor('#FFFFFF').borderRadius(16)
          .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

          Text('✎ 改名，垃圾桶图标删除文件夹（其中的便签会移回「默认」，不会被删除）')
            .fontSize(11).fontColor('#B3B3B3').lineHeight(17).width('100%')

          if (this.hint.length > 0) {
            Text(this.hint).fontSize(12).fontColor('#8C8C8C').width('100%')
          }
        }
        .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 100 })
      }.width('100%').layoutWeight(1).align(Alignment.Top)
    }
    .width('100%').height('100%').backgroundColor('#F5F7F6')
  }

  @Builder
  linkedPage() {
    Column() {
      Row() {
        BackButton({ iconSize: AppearanceService.titleSize(this.appearance, 26), onTap: (): void => { this.subPage = ''; } })
        Text('关联记忆').fontSize(AppearanceService.titleSize(this.appearance, TITLE_SUB)).fontWeight(FontWeight.Medium)
          .letterSpacing(0.6).fontColor('#232323')
      }
      .width('100%').padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 8 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 10 }) {
          ForEach(this.linkedMemories, (m: MemoryItem, index: number) => {
            Row() {
              Text('[' + m.type + '] ' + m.content).fontSize(13).fontColor('#333')
            }
            .width('100%').padding(12).backgroundColor('#FFFFFF').borderRadius(16)
          }, (m: MemoryItem, index: number) => String(m.id ?? index) + '_' + m.content.length)
          if (this.linkedMemories.length === 0) {
            Text(this.linkedHadIds
              ? '这条便签关联的记忆已被删除（可在「我的 → AI 的记忆」里重新查看其它记忆）；如需重建，点「喂给AI」会重新抽取。'
              : '这条便签还没有关联记忆。点编辑页里的「喂给AI」，就会抽成记忆并出现在「AI 的记忆」里。')
              .fontSize(13).fontColor('#B3B3B3').padding(24)
          }
        }
        .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 100 })
      }.width('100%').layoutWeight(1).align(Alignment.Top)
    }
    .width('100%').height('100%').backgroundColor('#F5F7F6')
  }
}
