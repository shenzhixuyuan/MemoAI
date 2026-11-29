if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface NotesView_Params {
    notes?: NoteItem[];
    folders?: string[];
    folderCounts?: number[];
    category?: string;
    showFolderMenu?: boolean;
    showCreateInMenu?: boolean;
    newFolderInMenu?: string;
    subPage?: string;
    editingId?: number;
    title?: string;
    content?: string;
    currentFolder?: string;
    hint?: string;
    linkedMemories?: MemoryItem[];
    linkedHadIds?: boolean;
    showSearch?: boolean;
    searchText?: string;
    newFolderName?: string;
    renamingFolder?: string;
    renameText?: string;
    editingSynced?: boolean;
    editingMemoryIds?: string;
    editingCreatedAt?: number;
    editingUpdatedAt?: number;
    headerTop?: number;
    appearance?: AppearanceConfig;
    appearanceVersion?: number;
    memoryVersion?: number;
    memoryService?: MemoryService;
    pendingFolder?: string;
    folderDialog?: CustomDialogController;
}
import type { NoteItem, MemoryItem } from '../model/MemoryModel';
import { MemoryService } from "@normalized:N&&&entry/src/main/ets/service/MemoryService&";
import { backNav } from "@normalized:N&&&entry/src/main/ets/service/BackNavService&";
import { AppearanceService } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
import type { AppearanceConfig } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
import { Events } from "@normalized:N&&&entry/src/main/ets/common/Events&";
import { AppDialog } from "@normalized:N&&&entry/src/main/ets/components/AppDialog&";
import { LineIcon } from "@normalized:N&&&entry/src/main/ets/components/LineIcon&";
/** 便签分类：all 全部 / starred 加星 / trash 回收站 / folder:xxx 自定义文件夹 */
const CAT_ALL: string = 'all';
const CAT_STARRED: string = 'starred';
const CAT_TRASH: string = 'trash';
/** 便签输入上限（字符数）：标题 120，正文 3 万字。改这里记得同步页脚说明 */
const NOTE_TITLE_MAX: number = 120;
const NOTE_BODY_MAX: number = 30000;
/** 分类弹层最大高度：文件夹多了以后内部滚动，不糊住整屏 */
const MENU_MAX_HEIGHT: number = 460;
export class NotesView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__notes = new ObservedPropertyObjectPU([], this, "notes");
        this.__folders = new ObservedPropertyObjectPU([], this, "folders");
        this.__folderCounts = new ObservedPropertyObjectPU([], this, "folderCounts");
        this.__category = new ObservedPropertySimplePU(CAT_ALL, this, "category");
        this.__showFolderMenu = new ObservedPropertySimplePU(false, this, "showFolderMenu");
        this.__showCreateInMenu = new ObservedPropertySimplePU(false, this, "showCreateInMenu");
        this.__newFolderInMenu = new ObservedPropertySimplePU('', this, "newFolderInMenu");
        this.__subPage = new ObservedPropertySimplePU('', this, "subPage");
        this.__editingId = new ObservedPropertySimplePU(0, this, "editingId");
        this.__title = new ObservedPropertySimplePU('', this, "title");
        this.__content = new ObservedPropertySimplePU('', this, "content");
        this.__currentFolder = new ObservedPropertySimplePU('默认', this, "currentFolder");
        this.__hint = new ObservedPropertySimplePU('', this, "hint");
        this.__linkedMemories = new ObservedPropertyObjectPU([], this, "linkedMemories");
        this.__linkedHadIds = new ObservedPropertySimplePU(false, this, "linkedHadIds");
        this.__showSearch = new ObservedPropertySimplePU(false, this, "showSearch");
        this.__searchText = new ObservedPropertySimplePU('', this, "searchText");
        this.__newFolderName = new ObservedPropertySimplePU('', this, "newFolderName");
        this.__renamingFolder = new ObservedPropertySimplePU('', this, "renamingFolder");
        this.__renameText = new ObservedPropertySimplePU('', this, "renameText");
        this.__editingSynced = new ObservedPropertySimplePU(false, this, "editingSynced");
        this.__editingMemoryIds = new ObservedPropertySimplePU('', this, "editingMemoryIds");
        this.__editingCreatedAt = new ObservedPropertySimplePU(0, this, "editingCreatedAt");
        this.__editingUpdatedAt = new ObservedPropertySimplePU(0, this, "editingUpdatedAt");
        this.__headerTop = new ObservedPropertySimplePU(0, this, "headerTop");
        this.__appearance = new ObservedPropertyObjectPU({
            displayMode: 'system', interfaceFont: '', listView: 'card', immersiveStatus: false,
            bodyFont: '', bodyFontSize: 15, lineHeight: 1.6, paragraphSpacing: 10, bodyWidth: 75
        }, this, "appearance");
        this.__appearanceVersion = this.createStorageLink(AppearanceService.VERSION_KEY, 0, "appearanceVersion");
        this.__memoryVersion = this.createStorageLink(Events.MEMORY_CHANGED, 0, "memoryVersion");
        this.memoryService = new MemoryService();
        this.pendingFolder = '';
        this.folderDialog = new CustomDialogController({
            builder: () => {
                let jsDialog = new AppDialog(this, {
                    title: '删除文件夹',
                    message: '这个文件夹里的便签会移回「默认」文件夹，便签本身不会被删除。',
                    confirmText: '删除',
                    danger: true,
                    onConfirm: (): void => { this.deleteFolder(this.pendingFolder); }
                }, undefined, -1, () => { }, { page: "entry/src/main/ets/components/NotesView.ets", line: 71, col: 14 });
                jsDialog.setController(this.folderDialog);
                ViewPU.create(jsDialog);
                let paramsLambda = () => {
                    return {
                        title: '删除文件夹',
                        message: '这个文件夹里的便签会移回「默认」文件夹，便签本身不会被删除。',
                        confirmText: '删除',
                        danger: true,
                        onConfirm: (): void => { this.deleteFolder(this.pendingFolder); }
                    };
                };
                jsDialog.paramsGenerator_ = paramsLambda;
            },
            autoCancel: true,
            alignment: DialogAlignment.Center,
            customStyle: true,
            maskColor: 'rgba(0, 0, 0, 0.4)'
        }, this);
        this.setInitiallyProvidedValue(params);
        this.declareWatch("appearanceVersion", this.reloadHeaderTop);
        this.declareWatch("memoryVersion", this.onMemoryChanged);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: NotesView_Params) {
        if (params.notes !== undefined) {
            this.notes = params.notes;
        }
        if (params.folders !== undefined) {
            this.folders = params.folders;
        }
        if (params.folderCounts !== undefined) {
            this.folderCounts = params.folderCounts;
        }
        if (params.category !== undefined) {
            this.category = params.category;
        }
        if (params.showFolderMenu !== undefined) {
            this.showFolderMenu = params.showFolderMenu;
        }
        if (params.showCreateInMenu !== undefined) {
            this.showCreateInMenu = params.showCreateInMenu;
        }
        if (params.newFolderInMenu !== undefined) {
            this.newFolderInMenu = params.newFolderInMenu;
        }
        if (params.subPage !== undefined) {
            this.subPage = params.subPage;
        }
        if (params.editingId !== undefined) {
            this.editingId = params.editingId;
        }
        if (params.title !== undefined) {
            this.title = params.title;
        }
        if (params.content !== undefined) {
            this.content = params.content;
        }
        if (params.currentFolder !== undefined) {
            this.currentFolder = params.currentFolder;
        }
        if (params.hint !== undefined) {
            this.hint = params.hint;
        }
        if (params.linkedMemories !== undefined) {
            this.linkedMemories = params.linkedMemories;
        }
        if (params.linkedHadIds !== undefined) {
            this.linkedHadIds = params.linkedHadIds;
        }
        if (params.showSearch !== undefined) {
            this.showSearch = params.showSearch;
        }
        if (params.searchText !== undefined) {
            this.searchText = params.searchText;
        }
        if (params.newFolderName !== undefined) {
            this.newFolderName = params.newFolderName;
        }
        if (params.renamingFolder !== undefined) {
            this.renamingFolder = params.renamingFolder;
        }
        if (params.renameText !== undefined) {
            this.renameText = params.renameText;
        }
        if (params.editingSynced !== undefined) {
            this.editingSynced = params.editingSynced;
        }
        if (params.editingMemoryIds !== undefined) {
            this.editingMemoryIds = params.editingMemoryIds;
        }
        if (params.editingCreatedAt !== undefined) {
            this.editingCreatedAt = params.editingCreatedAt;
        }
        if (params.editingUpdatedAt !== undefined) {
            this.editingUpdatedAt = params.editingUpdatedAt;
        }
        if (params.headerTop !== undefined) {
            this.headerTop = params.headerTop;
        }
        if (params.appearance !== undefined) {
            this.appearance = params.appearance;
        }
        if (params.memoryService !== undefined) {
            this.memoryService = params.memoryService;
        }
        if (params.pendingFolder !== undefined) {
            this.pendingFolder = params.pendingFolder;
        }
        if (params.folderDialog !== undefined) {
            this.folderDialog = params.folderDialog;
        }
    }
    updateStateVars(params: NotesView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__notes.purgeDependencyOnElmtId(rmElmtId);
        this.__folders.purgeDependencyOnElmtId(rmElmtId);
        this.__folderCounts.purgeDependencyOnElmtId(rmElmtId);
        this.__category.purgeDependencyOnElmtId(rmElmtId);
        this.__showFolderMenu.purgeDependencyOnElmtId(rmElmtId);
        this.__showCreateInMenu.purgeDependencyOnElmtId(rmElmtId);
        this.__newFolderInMenu.purgeDependencyOnElmtId(rmElmtId);
        this.__subPage.purgeDependencyOnElmtId(rmElmtId);
        this.__editingId.purgeDependencyOnElmtId(rmElmtId);
        this.__title.purgeDependencyOnElmtId(rmElmtId);
        this.__content.purgeDependencyOnElmtId(rmElmtId);
        this.__currentFolder.purgeDependencyOnElmtId(rmElmtId);
        this.__hint.purgeDependencyOnElmtId(rmElmtId);
        this.__linkedMemories.purgeDependencyOnElmtId(rmElmtId);
        this.__linkedHadIds.purgeDependencyOnElmtId(rmElmtId);
        this.__showSearch.purgeDependencyOnElmtId(rmElmtId);
        this.__searchText.purgeDependencyOnElmtId(rmElmtId);
        this.__newFolderName.purgeDependencyOnElmtId(rmElmtId);
        this.__renamingFolder.purgeDependencyOnElmtId(rmElmtId);
        this.__renameText.purgeDependencyOnElmtId(rmElmtId);
        this.__editingSynced.purgeDependencyOnElmtId(rmElmtId);
        this.__editingMemoryIds.purgeDependencyOnElmtId(rmElmtId);
        this.__editingCreatedAt.purgeDependencyOnElmtId(rmElmtId);
        this.__editingUpdatedAt.purgeDependencyOnElmtId(rmElmtId);
        this.__headerTop.purgeDependencyOnElmtId(rmElmtId);
        this.__appearance.purgeDependencyOnElmtId(rmElmtId);
        this.__appearanceVersion.purgeDependencyOnElmtId(rmElmtId);
        this.__memoryVersion.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__notes.aboutToBeDeleted();
        this.__folders.aboutToBeDeleted();
        this.__folderCounts.aboutToBeDeleted();
        this.__category.aboutToBeDeleted();
        this.__showFolderMenu.aboutToBeDeleted();
        this.__showCreateInMenu.aboutToBeDeleted();
        this.__newFolderInMenu.aboutToBeDeleted();
        this.__subPage.aboutToBeDeleted();
        this.__editingId.aboutToBeDeleted();
        this.__title.aboutToBeDeleted();
        this.__content.aboutToBeDeleted();
        this.__currentFolder.aboutToBeDeleted();
        this.__hint.aboutToBeDeleted();
        this.__linkedMemories.aboutToBeDeleted();
        this.__linkedHadIds.aboutToBeDeleted();
        this.__showSearch.aboutToBeDeleted();
        this.__searchText.aboutToBeDeleted();
        this.__newFolderName.aboutToBeDeleted();
        this.__renamingFolder.aboutToBeDeleted();
        this.__renameText.aboutToBeDeleted();
        this.__editingSynced.aboutToBeDeleted();
        this.__editingMemoryIds.aboutToBeDeleted();
        this.__editingCreatedAt.aboutToBeDeleted();
        this.__editingUpdatedAt.aboutToBeDeleted();
        this.__headerTop.aboutToBeDeleted();
        this.__appearance.aboutToBeDeleted();
        this.__appearanceVersion.aboutToBeDeleted();
        this.__memoryVersion.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __notes: ObservedPropertyObjectPU<NoteItem[]>;
    get notes() {
        return this.__notes.get();
    }
    set notes(newValue: NoteItem[]) {
        this.__notes.set(newValue);
    }
    private __folders: ObservedPropertyObjectPU<string[]>;
    get folders() {
        return this.__folders.get();
    }
    set folders(newValue: string[]) {
        this.__folders.set(newValue);
    }
    private __folderCounts: ObservedPropertyObjectPU<number[]>;
    get folderCounts() {
        return this.__folderCounts.get();
    }
    set folderCounts(newValue: number[]) {
        this.__folderCounts.set(newValue);
    }
    private __category: ObservedPropertySimplePU<string>;
    get category() {
        return this.__category.get();
    }
    set category(newValue: string) {
        this.__category.set(newValue);
    }
    private __showFolderMenu: ObservedPropertySimplePU<boolean>;
    get showFolderMenu() {
        return this.__showFolderMenu.get();
    }
    set showFolderMenu(newValue: boolean) {
        this.__showFolderMenu.set(newValue);
    }
    private __showCreateInMenu: ObservedPropertySimplePU<boolean>;
    get showCreateInMenu() {
        return this.__showCreateInMenu.get();
    }
    set showCreateInMenu(newValue: boolean) {
        this.__showCreateInMenu.set(newValue);
    }
    private __newFolderInMenu: ObservedPropertySimplePU<string>;
    get newFolderInMenu() {
        return this.__newFolderInMenu.get();
    }
    set newFolderInMenu(newValue: string) {
        this.__newFolderInMenu.set(newValue);
    }
    private __subPage: ObservedPropertySimplePU<string>;
    get subPage() {
        return this.__subPage.get();
    }
    set subPage(newValue: string) {
        this.__subPage.set(newValue);
    }
    private __editingId: ObservedPropertySimplePU<number>;
    get editingId() {
        return this.__editingId.get();
    }
    set editingId(newValue: number) {
        this.__editingId.set(newValue);
    }
    private __title: ObservedPropertySimplePU<string>;
    get title() {
        return this.__title.get();
    }
    set title(newValue: string) {
        this.__title.set(newValue);
    }
    private __content: ObservedPropertySimplePU<string>;
    get content() {
        return this.__content.get();
    }
    set content(newValue: string) {
        this.__content.set(newValue);
    }
    private __currentFolder: ObservedPropertySimplePU<string>;
    get currentFolder() {
        return this.__currentFolder.get();
    }
    set currentFolder(newValue: string) {
        this.__currentFolder.set(newValue);
    }
    private __hint: ObservedPropertySimplePU<string>;
    get hint() {
        return this.__hint.get();
    }
    set hint(newValue: string) {
        this.__hint.set(newValue);
    }
    private __linkedMemories: ObservedPropertyObjectPU<MemoryItem[]>;
    get linkedMemories() {
        return this.__linkedMemories.get();
    }
    set linkedMemories(newValue: MemoryItem[]) {
        this.__linkedMemories.set(newValue);
    }
    /** 关联记忆是"从未有过"还是"曾经有但现在取不到"，空态文案要分开说 */
    private __linkedHadIds: ObservedPropertySimplePU<boolean>;
    get linkedHadIds() {
        return this.__linkedHadIds.get();
    }
    set linkedHadIds(newValue: boolean) {
        this.__linkedHadIds.set(newValue);
    }
    private __showSearch: ObservedPropertySimplePU<boolean>;
    get showSearch() {
        return this.__showSearch.get();
    }
    set showSearch(newValue: boolean) {
        this.__showSearch.set(newValue);
    }
    private __searchText: ObservedPropertySimplePU<string>;
    get searchText() {
        return this.__searchText.get();
    }
    set searchText(newValue: string) {
        this.__searchText.set(newValue);
    }
    // 文件夹选择器
    private __newFolderName: ObservedPropertySimplePU<string>;
    get newFolderName() {
        return this.__newFolderName.get();
    }
    set newFolderName(newValue: string) {
        this.__newFolderName.set(newValue);
    }
    private __renamingFolder: ObservedPropertySimplePU<string>;
    get renamingFolder() {
        return this.__renamingFolder.get();
    }
    set renamingFolder(newValue: string) {
        this.__renamingFolder.set(newValue);
    }
    private __renameText: ObservedPropertySimplePU<string>;
    get renameText() {
        return this.__renameText.get();
    }
    set renameText(newValue: string) {
        this.__renameText.set(newValue);
    }
    // 编辑页所需的当前便签状态（卡片底部操作已移入编辑页）
    private __editingSynced: ObservedPropertySimplePU<boolean>;
    get editingSynced() {
        return this.__editingSynced.get();
    }
    set editingSynced(newValue: boolean) {
        this.__editingSynced.set(newValue);
    }
    private __editingMemoryIds: ObservedPropertySimplePU<string>;
    get editingMemoryIds() {
        return this.__editingMemoryIds.get();
    }
    set editingMemoryIds(newValue: string) {
        this.__editingMemoryIds.set(newValue);
    }
    private __editingCreatedAt: ObservedPropertySimplePU<number>;
    get editingCreatedAt() {
        return this.__editingCreatedAt.get();
    }
    set editingCreatedAt(newValue: number) {
        this.__editingCreatedAt.set(newValue);
    }
    private __editingUpdatedAt: ObservedPropertySimplePU<number>;
    get editingUpdatedAt() {
        return this.__editingUpdatedAt.get();
    }
    set editingUpdatedAt(newValue: number) {
        this.__editingUpdatedAt.set(newValue);
    }
    /** 沉浸式状态栏开启时，分类栏自己补状态栏高度 */
    private __headerTop: ObservedPropertySimplePU<number>;
    get headerTop() {
        return this.__headerTop.get();
    }
    set headerTop(newValue: number) {
        this.__headerTop.set(newValue);
    }
    /**
     * 「对话排版」配置：字号 / 行距 / 字体同时作用于便签正文，读到和写到同一套观感。
     * 便签页自己的界面文字（标题栏、按钮）不跟随缩放，避免整页被撑变形。
     */
    private __appearance: ObservedPropertyObjectPU<AppearanceConfig>;
    get appearance() {
        return this.__appearance.get();
    }
    set appearance(newValue: AppearanceConfig) {
        this.__appearance.set(newValue);
    }
    private __appearanceVersion: ObservedPropertyAbstractPU<number>;
    get appearanceVersion() {
        return this.__appearanceVersion.get();
    }
    set appearanceVersion(newValue: number) {
        this.__appearanceVersion.set(newValue);
    }
    /** 记忆表任何写操作都会广播：在「我的记忆」里删掉关联记忆后，这里的按钮要立刻恢复 */
    private __memoryVersion: ObservedPropertyAbstractPU<number>;
    get memoryVersion() {
        return this.__memoryVersion.get();
    }
    set memoryVersion(newValue: number) {
        this.__memoryVersion.set(newValue);
    }
    private memoryService: MemoryService;
    /** 待删除的文件夹名（确认弹窗读取） */
    private pendingFolder: string;
    /** 删除文件夹：便签移回「默认」，不删便签本身 */
    private folderDialog: CustomDialogController;
    reloadHeaderTop(): void {
        AppearanceService.applyHeaderTop((top: number, c: AppearanceConfig): void => {
            this.headerTop = top;
            this.appearance = c;
        });
    }
    aboutToAppear(): void {
        this.refresh();
        this.reloadHeaderTop();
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
        }
        else if (cat === CAT_STARRED) {
            this.notes = await this.memoryService.note.listStarred(300);
        }
        else if (cat.indexOf('folder:') === 0) {
            this.notes = await this.memoryService.note.listByFolder(cat.substring(7), 300);
        }
        else if (this.showSearch && this.searchText.length > 0) {
            this.notes = await this.memoryService.note.search(this.searchText, 300);
        }
        else {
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
        if (this.category === CAT_STARRED) {
            return '加星便签';
        }
        if (this.category === CAT_TRASH) {
            return '回收站';
        }
        if (this.category.indexOf('folder:') === 0) {
            return this.category.substring(7);
        }
        return '全部便签';
    }
    private async chooseCategory(cat: string): Promise<void> {
        this.category = cat;
        this.showFolderMenu = false;
        this.showCreateInMenu = false;
        this.showSearch = false;
        this.searchText = '';
        await this.refresh();
    }
    private async cancelSearch(): Promise<void> {
        this.showSearch = false;
        this.searchText = '';
        await this.refresh();
    }
    /** 在分类下拉里新建文件夹 */
    private async createFolderFromMenu(): Promise<void> {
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
        if (note && note.id) {
            this.editingId = note.id;
            this.title = note.title;
            this.content = note.content;
            this.currentFolder = note.folder;
            this.editingSynced = note.isSyncedToMemory && note.memoryIds.length > 0;
            this.editingMemoryIds = note.memoryIds;
            this.editingCreatedAt = note.createdAt;
            this.editingUpdatedAt = note.updatedAt;
        }
        else {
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
        // 每次进编辑页都核对一遍关联记忆是否还在（可能刚在「我的记忆」里删掉）
        if (note && note.id) {
            this.verifySyncedState(note).catch((e: Error): void => {
                this.hint = '校验关联记忆失败：' + e.message;
            });
        }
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
                    // 正文改了，旧记忆就对不上了：复位同步状态，允许重新喂给 AI（旧记忆可在「我的记忆」里删）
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
        }
        else {
            await this.memoryService.saveNote(this.title.trim(), text, '', folderName);
            this.hint = '便签已保存（尚未喂给 AI）';
        }
        this.subPage = '';
        await this.refresh();
    }
    /** 打开文件夹选择器（编辑器内点击「文件夹」行） */
    private openFolderPicker(): void {
        this.newFolderName = '';
        this.renamingFolder = '';
        this.renameText = '';
        this.subPage = 'folderPicker';
    }
    /** 选择器内新建文件夹并选中 */
    private async createFolderInPicker(): Promise<void> {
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
        }
        else {
            this.hint = '文件夹已存在';
        }
        await this.refresh();
    }
    /** 提交重命名 */
    private async submitRename(): Promise<void> {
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
        }
        else {
            this.hint = '重命名失败：名称为空或已存在';
        }
        await this.refresh();
    }
    /** 删除文件夹（默认文件夹不可删）：其中的便签移回「默认」 */
    private async deleteFolder(name: string): Promise<void> {
        if (name.length === 0 || name === '默认') {
            return;
        }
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
        }
        else {
            this.hint = '默认文件夹不能删除';
        }
        await this.refresh();
    }
    private async trashNote(note: NoteItem): Promise<void> {
        if (note.id) {
            await this.memoryService.note.moveToTrash(note.id);
            await this.refresh();
        }
    }
    private async restoreNote(note: NoteItem): Promise<void> {
        if (note.id) {
            await this.memoryService.note.restore(note.id);
            await this.refresh();
        }
    }
    private async deleteForever(note: NoteItem): Promise<void> {
        if (note.id) {
            await this.memoryService.note.delete(note.id);
            await this.refresh();
        }
    }
    private async emptyTrash(): Promise<void> {
        await this.memoryService.note.emptyTrash();
        await this.refresh();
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
            await this.memoryService.note.setPinned(note.id, !note.isPinned);
            this.hint = note.isPinned ? '已取消置顶' : '已置顶，便签移到最前';
            await this.refresh();
        }
    }
    private async feedToAi(note: NoteItem): Promise<void> {
        if (!note.id) {
            return;
        }
        if (note.isSyncedToMemory && note.memoryIds.length > 0) {
            return;
        }
        this.hint = '正在抽取记忆…';
        try {
            const ids: number[] = await this.memoryService.syncNoteToMemory(note.id);
            this.hint = '已喂给 AI，写入 ' + ids.length + ' 条记忆，可到「我的记忆」查看';
        }
        catch (e) {
            this.hint = '抽取失败：' + (e as Error).message;
        }
        await this.refresh();
    }
    /** 编辑页内喂给 AI：从便签抽取记忆，成功后即时刷新编辑页状态 */
    private async feedCurrentToAi(): Promise<void> {
        if (this.editingId <= 0 || this.editingSynced) {
            return;
        }
        this.hint = '正在抽取记忆…';
        try {
            const ids: number[] = await this.memoryService.syncNoteToMemory(this.editingId);
            // 只有真的写进记忆才算「已记住」，否则按钮必须留在「喂给AI」，
            // 不然点进去看到空列表，用户会以为记忆被清掉了（本次修的 bug）。
            if (ids.length > 0) {
                this.editingSynced = true;
                this.editingMemoryIds = ids.join(',');
                this.hint = '已喂给 AI，写入 ' + ids.length + ' 条记忆';
            }
            else {
                this.editingSynced = false;
                this.editingMemoryIds = '';
                this.hint = '没有可记住的内容，未写入记忆';
            }
        }
        catch (e) {
            this.hint = '抽取失败：' + (e as Error).message;
        }
        await this.refresh();
    }
    /** 编辑页内删除便签：软删除到回收站，可恢复 */
    private async trashCurrentNote(): Promise<void> {
        if (this.editingId <= 0) {
            return;
        }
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
    noteCard(note: NoteItem, index: number, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding(16);
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(note.title.length > 0 ? note.title : '无标题');
            Text.fontSize(15);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#232323');
            Text.layoutWeight(1);
            Text.maxLines(1);
            Text.textOverflow({ overflow: TextOverflow.Ellipsis });
            Text.constraintSize({ minHeight: 44 });
            Text.onClick((): void => { if (this.category !== CAT_TRASH) {
                this.openEditor(note);
            } });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.category === CAT_TRASH) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.height(44);
                        Row.constraintSize({ minWidth: 44 });
                        Row.padding({ left: 10, right: 10 });
                        Row.justifyContent(FlexAlign.Center);
                        Row.onClick((): void => { this.restoreNote(note); });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('恢复');
                        Text.fontSize(12);
                        Text.fontColor('#059669');
                    }, Text);
                    Text.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.height(44);
                        Row.constraintSize({ minWidth: 44 });
                        Row.padding({ left: 10, right: 10 });
                        Row.justifyContent(FlexAlign.Center);
                        Row.margin({ left: 8 });
                        Row.onClick((): void => { this.deleteForever(note); });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('删除');
                        Text.fontSize(12);
                        Text.fontColor('#D9483B');
                    }, Text);
                    Text.pop();
                    Row.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        // 置顶：无背景浅灰小字，紧贴星标左侧；星标只留图标，不再套圆形底色
                        Row.create({ space: 2 });
                        // 置顶：无背景浅灰小字，紧贴星标左侧；星标只留图标，不再套圆形底色
                        Row.alignItems(VerticalAlign.Center);
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.height(40);
                        Row.padding({ left: 6, right: 2 });
                        Row.justifyContent(FlexAlign.Center);
                        Row.onClick((): void => { this.togglePin(note); });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(note.isPinned ? '已置顶' : '置顶');
                        Text.fontSize(11);
                        Text.fontColor(note.isPinned ? '#8C8C8C' : '#B3B3B3');
                    }, Text);
                    Text.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width(38);
                        Row.height(40);
                        Row.justifyContent(FlexAlign.Center);
                        Row.onClick((): void => { this.toggleStar(note); });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(note.isStarred ? '★' : '☆');
                        Text.fontSize(20);
                        Text.fontColor(note.isStarred ? '#E0A83C' : '#B3B3B3');
                    }, Text);
                    Text.pop();
                    Row.pop();
                    // 置顶：无背景浅灰小字，紧贴星标左侧；星标只留图标，不再套圆形底色
                    Row.pop();
                });
            }
        }, If);
        If.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 正文展示 + 同样可点进编辑。
            // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
            // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
            // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
            Text.create(note.content);
            // 正文展示 + 同样可点进编辑。
            // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
            // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
            // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
            Text.fontSize(AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)));
            // 正文展示 + 同样可点进编辑。
            // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
            // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
            // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
            Text.fontFamily(AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)));
            // 正文展示 + 同样可点进编辑。
            // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
            // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
            // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
            Text.fontColor('#666666');
            // 正文展示 + 同样可点进编辑。
            // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
            // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
            // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
            Text.width('100%');
            // 正文展示 + 同样可点进编辑。
            // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
            // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
            // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
            Text.maxLines(2);
            // 正文展示 + 同样可点进编辑。
            // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
            // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
            // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
            Text.textOverflow({ overflow: TextOverflow.Ellipsis });
            // 正文展示 + 同样可点进编辑。
            // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
            // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
            // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
            Text.lineHeight(AppearanceService.bodyLine(ObservedObject.GetRawObject(this.appearance)));
            // 正文展示 + 同样可点进编辑。
            // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
            // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
            // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
            Text.margin({ top: 8 });
            // 正文展示 + 同样可点进编辑。
            // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
            // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
            // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
            Text.onClick((): void => { if (this.category !== CAT_TRASH) {
                this.openEditor(note);
            } });
        }, Text);
        // 正文展示 + 同样可点进编辑。
        // 之前只把 onClick 绑在标题上，点正文没反应 —— 卡片最大的一块热区反而点不动。
        // 正文不设 minHeight（否则 44vp 会把卡片撑高），点击判定按文字自身范围即可。
        // 字号 / 字体 / 行距取「对话排版」，和聊天气泡、我的记忆保持同一观感。
        Text.pop();
        Column.pop();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Stack.create({ alignContent: Alignment.Top });
            Stack.width('100%');
            Stack.height('100%');
        }, Stack);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height('100%');
            Column.backgroundColor('#F5F7F6');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 6 });
            Row.width('100%');
            Row.padding({ left: 16, right: 16, top: 8 + this.headerTop, bottom: 4 });
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 分类下拉：去掉白底，只留标题文字 + 小箭头，降低顶部噪音
            Row.create({ space: 6 });
            // 分类下拉：去掉白底，只留标题文字 + 小箭头，降低顶部噪音
            Row.height(44);
            // 分类下拉：去掉白底，只留标题文字 + 小箭头，降低顶部噪音
            Row.padding({ right: 8 });
            // 分类下拉：去掉白底，只留标题文字 + 小箭头，降低顶部噪音
            Row.onClick((): void => {
                this.showFolderMenu = !this.showFolderMenu;
                this.showCreateInMenu = false;
            });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.categoryTitle());
            Text.fontSize(20);
            Text.fontWeight(FontWeight.Medium);
            Text.letterSpacing(0.6);
            Text.fontColor('#232323');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.showFolderMenu ? '▴' : '▾');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
        }, Text);
        Text.pop();
        // 分类下拉：去掉白底，只留标题文字 + 小箭头，降低顶部噪音
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (!this.showSearch) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.category !== CAT_TRASH) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Row.create();
                                    Row.height(40);
                                    Row.padding({ left: 14, right: 14 });
                                    Row.backgroundColor('#10B981');
                                    Row.borderRadius(20);
                                    Row.responseRegion({ x: 0, y: -2, width: '100%', height: 44 });
                                    Row.onClick((): void => { this.openEditor(); });
                                }, Row);
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('+ 新建');
                                    Text.fontSize(13);
                                    Text.fontColor('#FFFFFF');
                                    Text.fontWeight(FontWeight.Medium);
                                }, Text);
                                Text.pop();
                                Row.pop();
                            });
                        }
                        // 搜索：只留绿色放大镜，不再套白色圆形底
                        else {
                            this.ifElseBranchUpdateFunction(1, () => {
                            });
                        }
                    }, If);
                    If.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        // 搜索：只留绿色放大镜，不再套白色圆形底
                        Row.create();
                        // 搜索：只留绿色放大镜，不再套白色圆形底
                        Row.width(44);
                        // 搜索：只留绿色放大镜，不再套白色圆形底
                        Row.height(44);
                        // 搜索：只留绿色放大镜，不再套白色圆形底
                        Row.justifyContent(FlexAlign.Center);
                        // 搜索：只留绿色放大镜，不再套白色圆形底
                        Row.onClick((): void => {
                            this.showSearch = true;
                            this.showFolderMenu = false;
                        });
                    }, Row);
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new LineIcon(this, { name: 'search', color: '#059669', iconSize: 22 }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/NotesView.ets", line: 590, col: 15 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {
                                        name: 'search',
                                        color: '#059669',
                                        iconSize: 22
                                    };
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {
                                    name: 'search', color: '#059669', iconSize: 22
                                });
                            }
                        }, { name: "LineIcon" });
                    }
                    // 搜索：只留绿色放大镜，不再套白色圆形底
                    Row.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.showSearch) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create({ space: 8 });
                        Row.width('100%');
                        Row.padding({ left: 18, right: 18, bottom: 6 });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create({ space: 6 });
                        Row.layoutWeight(1);
                        Row.height(44);
                        Row.padding({ left: 6, right: 2 });
                        Row.backgroundColor('#F2F4F3');
                        Row.borderRadius(22);
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width(18);
                        Row.height(18);
                        Row.justifyContent(FlexAlign.Center);
                    }, Row);
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new LineIcon(this, { name: 'search', color: '#8C8C8C', iconSize: 16 }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/NotesView.ets", line: 606, col: 17 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {
                                        name: 'search',
                                        color: '#8C8C8C',
                                        iconSize: 16
                                    };
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {
                                    name: 'search', color: '#8C8C8C', iconSize: 16
                                });
                            }
                        }, { name: "LineIcon" });
                    }
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextInput.create({ text: this.searchText, placeholder: '搜索便签内容…' });
                        TextInput.layoutWeight(1);
                        TextInput.height(40);
                        TextInput.fontSize(14);
                        TextInput.backgroundColor('#FFFFFF');
                        TextInput.borderRadius(20);
                        TextInput.border({ width: 1, color: '#E5E5E5' });
                        TextInput.onChange((v: string): void => { this.searchText = v; this.refresh(); });
                    }, TextInput);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.searchText.length > 0) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Row.create();
                                    Row.width(44);
                                    Row.height(44);
                                    Row.justifyContent(FlexAlign.Center);
                                    Row.onClick((): void => { this.searchText = ''; this.refresh(); });
                                }, Row);
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('×');
                                    Text.fontSize(17);
                                    Text.fontColor('#8C8C8C');
                                }, Text);
                                Text.pop();
                                Row.pop();
                            });
                        }
                        else {
                            this.ifElseBranchUpdateFunction(1, () => {
                            });
                        }
                    }, If);
                    If.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.height(44);
                        Row.constraintSize({ minWidth: 44 });
                        Row.padding({ left: 8, right: 8 });
                        Row.justifyContent(FlexAlign.Center);
                        Row.onClick((): void => { this.cancelSearch(); });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('取消');
                        Text.fontSize(13);
                        Text.fontColor('#059669');
                    }, Text);
                    Text.pop();
                    Row.pop();
                    Row.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.category === CAT_TRASH && this.notes.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.padding({ left: 18, right: 18, bottom: 6 });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('清空回收站');
                        Text.fontSize(12);
                        Text.fontColor('#D9483B');
                        Text.onClick((): void => { this.emptyTrash(); });
                    }, Text);
                    Text.pop();
                    Row.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.hint.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.hint);
                        Text.fontSize(12);
                        Text.fontColor('#8C8C8C');
                        Text.width('100%');
                        Text.padding({ left: 18, right: 18, bottom: 4 });
                    }, Text);
                    Text.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.layoutWeight(1);
            Scroll.align(Alignment.Top);
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 12 });
            Column.width('100%');
            Column.padding({ left: 18, right: 18, bottom: 112, top: 6 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.notes.length === 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.category === CAT_TRASH ? '回收站是空的' : '还没有便签，点右上角「+ 新建」记下第一条想法');
                        Text.fontSize(13);
                        Text.fontColor('#B3B3B3');
                        Text.padding(40);
                    }, Text);
                    Text.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const note = _item;
                this.noteCard.bind(this)(note, index);
            };
            this.forEachUpdateFunction(elmtId, this.notes, forEachItemGenFunction, (note: NoteItem, index: number) => String(note.id ?? index) + '_' + note.isStarred + '_' + note.isPinned + '_' + note.isSyncedToMemory + '_' + note.updatedAt + '_' + note.deletedAt, true, true);
        }, ForEach);
        ForEach.pop();
        Column.pop();
        Scroll.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 分类弹层：遮罩 + 浮起卡片（原先内联在标题下面，把列表整体往下顶，也没有点击收起的区域）
            if (this.showFolderMenu) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.height('100%');
                        Column.backgroundColor('rgba(0,0,0,0.05)');
                        Column.onClick((): void => {
                            this.showFolderMenu = false;
                            this.showCreateInMenu = false;
                        });
                    }, Column);
                    Column.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        // 左右留白交给这层 Row：以前用 calc(100% - 36px) + position，
                        // 但 calc 里的 px 是物理像素（1260 屏上 36px≈12vp），卡片会超出屏幕右侧被裁掉。
                        Row.create();
                        // 左右留白交给这层 Row：以前用 calc(100% - 36px) + position，
                        // 但 calc 里的 px 是物理像素（1260 屏上 36px≈12vp），卡片会超出屏幕右侧被裁掉。
                        Row.width('100%');
                        // 左右留白交给这层 Row：以前用 calc(100% - 36px) + position，
                        // 但 calc 里的 px 是物理像素（1260 屏上 36px≈12vp），卡片会超出屏幕右侧被裁掉。
                        Row.padding({ left: 18, right: 18, top: this.headerTop + 62 });
                        // 左右留白交给这层 Row：以前用 calc(100% - 36px) + position，
                        // 但 calc 里的 px 是物理像素（1260 屏上 36px≈12vp），卡片会超出屏幕右侧被裁掉。
                        Row.alignItems(VerticalAlign.Top);
                    }, Row);
                    this.folderMenuCard.bind(this)();
                    // 左右留白交给这层 Row：以前用 calc(100% - 36px) + position，
                    // 但 calc 里的 px 是物理像素（1260 屏上 36px≈12vp），卡片会超出屏幕右侧被裁掉。
                    Row.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.subPage === 'editor') {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.editorPage.bind(this)();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.subPage === 'folderPicker') {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.folderPickerPage.bind(this)();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.subPage === 'linked') {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.linkedPage.bind(this)();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        Stack.pop();
    }
    /**
     * 分类弹层卡片：浮在遮罩之上，距标题约 6vp，四周重投影。
     * 文件夹多时内部滚动（maxHeight 460），不会拖出屏幕。
     */
    folderMenuCard(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding(8);
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 30, color: '#26000000', offsetY: 12 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.constraintSize({ maxHeight: MENU_MAX_HEIGHT });
            Scroll.scrollBar(BarState.Auto);
            Scroll.align(Alignment.Top);
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 2 });
            Column.width('100%');
        }, Column);
        this.menuRow.bind(this)('list', '全部便签', CAT_ALL, false);
        this.menuRow.bind(this)('star', '加星便签', CAT_STARRED, false);
        this.menuRow.bind(this)('trash', '回收站', CAT_TRASH, false);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 分隔线：把「固定分类」和「文件夹 / 新建」分成两组
            Divider.create();
            // 分隔线：把「固定分类」和「文件夹 / 新建」分成两组
            Divider.strokeWidth(0.5);
            // 分隔线：把「固定分类」和「文件夹 / 新建」分成两组
            Divider.color('#EBEFEC');
            // 分隔线：把「固定分类」和「文件夹 / 新建」分成两组
            Divider.margin({ top: 6, bottom: 6 });
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const folder = _item;
                this.menuRow.bind(this)('folder', folder, 'folder:' + folder, folder !== '默认');
            };
            this.forEachUpdateFunction(elmtId, this.folders, forEachItemGenFunction, (folder: string, index: number) => folder, true, true);
        }, ForEach);
        ForEach.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.strokeWidth(0.5);
            Divider.color('#EBEFEC');
            Divider.margin({ top: 6, bottom: 6 });
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 10 });
            Row.width('100%');
            Row.padding({ left: 10, right: 10 });
            Row.constraintSize({ minHeight: 44 });
            Row.backgroundColor('#FFFFFF');
            Row.borderRadius(8);
            Row.onClick((): void => { this.showCreateInMenu = !this.showCreateInMenu; });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(22);
            Row.height(22);
            Row.justifyContent(FlexAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('＋');
            Text.fontSize(15);
            Text.fontColor('#059669');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('新建文件夹');
            Text.fontSize(14);
            Text.fontColor('#059669');
            Text.layoutWeight(1);
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.showCreateInMenu) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create({ space: 8 });
                        Row.width('100%');
                        Row.padding({ left: 10, right: 10, top: 4, bottom: 4 });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        TextInput.create({ text: this.newFolderInMenu, placeholder: '输入文件夹名称' });
                        TextInput.layoutWeight(1);
                        TextInput.height(36);
                        TextInput.fontSize(13);
                        TextInput.backgroundColor('#FFFFFF');
                        TextInput.borderRadius(10);
                        TextInput.border({ width: 1, color: '#E5E5E5' });
                        TextInput.padding({ left: 12, right: 12 });
                        TextInput.onChange((v: string): void => { this.newFolderInMenu = v; });
                    }, TextInput);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('确定');
                        Text.fontSize(13);
                        Text.fontColor('#FFFFFF');
                        Text.padding({ left: 12, right: 12, top: 6, bottom: 6 });
                        Text.backgroundColor('#10B981');
                        Text.borderRadius(16);
                        Text.onClick((): void => { this.createFolderFromMenu(); });
                    }, Text);
                    Text.pop();
                    Row.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        Column.pop();
        Scroll.pop();
        Column.pop();
    }
    /**
     * 弹层里的一行：图标统一走 LineIcon（线性风格一致，不再混用 ▤ / ★ / ⌫ / □ 这几个字形）。
     * 行高 44 起步，手指好点；选中态保留浅绿底 + 右侧对勾，左侧图标始终置灰。
     */
    menuRow(icon: string, label: string, cat: string, deletable: boolean, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 10 });
            Row.width('100%');
            Row.padding({ left: 10, right: 6 });
            Row.constraintSize({ minHeight: 44 });
            Row.backgroundColor(this.category === cat ? '#ECFDF5' : '#FFFFFF');
            Row.borderRadius(8);
            Row.onClick((): void => { this.chooseCategory(cat); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(22);
            Row.height(22);
            Row.justifyContent(FlexAlign.Center);
        }, Row);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new LineIcon(this, { name: icon, color: '#8C8C8C', iconSize: 18 }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/NotesView.ets", line: 760, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            name: icon,
                            color: '#8C8C8C',
                            iconSize: 18
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        name: icon, color: '#8C8C8C', iconSize: 18
                    });
                }
            }, { name: "LineIcon" });
        }
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(label);
            Text.fontSize(14);
            Text.fontColor('#333');
            Text.layoutWeight(1);
            Text.maxLines(1);
            Text.textOverflow({ overflow: TextOverflow.Ellipsis });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.category === cat) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('✓');
                        Text.fontSize(14);
                        Text.fontColor('#059669');
                    }, Text);
                    Text.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (deletable) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width(40);
                        Row.height(40);
                        Row.justifyContent(FlexAlign.Center);
                        Row.onClick((): void => {
                            this.pendingFolder = label;
                            this.folderDialog.open();
                        });
                    }, Row);
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new LineIcon(this, { name: 'trash', color: '#C0584A', iconSize: 15 }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/NotesView.ets", line: 770, col: 11 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {
                                        name: 'trash',
                                        color: '#C0584A',
                                        iconSize: 15
                                    };
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {
                                    name: 'trash', color: '#C0584A', iconSize: 15
                                });
                            }
                        }, { name: "LineIcon" });
                    }
                    Row.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        Row.pop();
    }
    /** 便签编辑页：内容从顶部开始顺序排列 */
    editorPage(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height('100%');
            Column.backgroundColor('#F5F7F6');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 8 });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('‹');
            Text.fontSize(26);
            Text.fontColor('#059669');
            Text.width(24);
            Text.height(34);
            Text.textAlign(TextAlign.Center);
            Text.onClick((): void => { this.subPage = ''; });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.editingId > 0 ? '编辑便签' : '新便签');
            Text.fontSize(18);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#232323');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('保存');
            Text.fontSize(13);
            Text.fontColor('#FFFFFF');
            Text.padding({ left: 12, right: 12, top: 6, bottom: 6 });
            Text.backgroundColor('#10B981');
            Text.borderRadius(17);
            Text.onClick((): void => { this.saveNote(); });
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 不用外层 Scroll：正文输入框自己吃掉剩余高度，长文本在框内上下滑动，
            // 否则外层 Scroll 会抢走拖动手势，内容一多就没法滚动查看和定位光标。
            Column.create({ space: 10 });
            // 不用外层 Scroll：正文输入框自己吃掉剩余高度，长文本在框内上下滑动，
            // 否则外层 Scroll 会抢走拖动手势，内容一多就没法滚动查看和定位光标。
            Column.width('100%');
            // 不用外层 Scroll：正文输入框自己吃掉剩余高度，长文本在框内上下滑动，
            // 否则外层 Scroll 会抢走拖动手势，内容一多就没法滚动查看和定位光标。
            Column.layoutWeight(1);
            // 不用外层 Scroll：正文输入框自己吃掉剩余高度，长文本在框内上下滑动，
            // 否则外层 Scroll 会抢走拖动手势，内容一多就没法滚动查看和定位光标。
            Column.padding({ left: 16, right: 16, top: 8, bottom: 100 });
            // 不用外层 Scroll：正文输入框自己吃掉剩余高度，长文本在框内上下滑动，
            // 否则外层 Scroll 会抢走拖动手势，内容一多就没法滚动查看和定位光标。
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 8 });
            Row.width('100%');
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.title, placeholder: '标题（可选）' });
            TextInput.layoutWeight(1);
            TextInput.height(40);
            TextInput.fontSize(15);
            TextInput.backgroundColor('#FFFFFF');
            TextInput.borderRadius(10);
            TextInput.border({ width: 1, color: '#E5E5E5' });
            TextInput.padding({ left: 12, right: 12 });
            TextInput.maxLength(NOTE_TITLE_MAX);
            TextInput.onChange((v: string): void => { this.title = v; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.title.length + '/' + NOTE_TITLE_MAX);
            Text.fontSize(10);
            Text.fontColor('#B3B3B3');
            Text.width(46);
            Text.textAlign(TextAlign.End);
            Text.flexShrink(0);
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextArea.create({ text: this.content, placeholder: '记点什么…例如：我对花生过敏，下周要去上海出差' });
            TextArea.layoutWeight(1);
            TextArea.constraintSize({ minHeight: 150 });
            TextArea.fontSize(AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)));
            TextArea.fontFamily(AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)));
            TextArea.backgroundColor('#FFFFFF');
            TextArea.borderRadius(10);
            TextArea.border({ width: 1, color: '#E5E5E5' });
            TextArea.padding({ left: 12, right: 12, top: 10 });
            TextArea.maxLength(NOTE_BODY_MAX);
            TextArea.onChange((v: string): void => { this.content = v; });
        }, TextArea);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('正文 ' + this.content.length + ' / ' + NOTE_BODY_MAX + ' 字');
            Text.fontSize(10);
            Text.fontColor(this.content.length >= NOTE_BODY_MAX ? '#C0584A' : '#B3B3B3');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.content.length > 400) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('框内可上下滑动');
                        Text.fontSize(10);
                        Text.fontColor('#B3B3B3');
                    }, Text);
                    Text.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 8 });
            Row.width('100%');
            Row.height(42);
            Row.padding({ left: 12, right: 12 });
            Row.backgroundColor('#F2F4F3');
            Row.borderRadius(8);
            Row.onClick((): void => { this.openFolderPicker(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('文件夹：');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.currentFolder);
            Text.fontSize(13);
            Text.fontColor('#059669');
            Text.layoutWeight(1);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('选择 ›');
            Text.fontSize(12);
            Text.fontColor('#059669');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.editingId > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create({ space: 8 });
                        Column.width('100%');
                        Column.padding(12);
                        Column.backgroundColor('#FFFFFF');
                        Column.borderRadius(16);
                        Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.timeInfo());
                        Text.fontSize(11);
                        Text.fontColor('#8C8C8C');
                        Text.width('100%');
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create({ space: 10 });
                        Row.width('100%');
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.editingSynced) {
                            this.ifElseBranchUpdateFunction(0, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Row.create();
                                    Row.height(44);
                                    Row.constraintSize({ minWidth: 88 });
                                    Row.padding({ left: 12, right: 12 });
                                    Row.justifyContent(FlexAlign.Center);
                                    Row.backgroundColor('#E8F2EC');
                                    Row.borderRadius(22);
                                    Row.onClick((): void => { this.showMemoryIds(this.editingMemoryIds); });
                                }, Row);
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create(this.linkedLabel());
                                    Text.fontSize(12);
                                    Text.fontColor('#2E5F43');
                                }, Text);
                                Text.pop();
                                Row.pop();
                            });
                        }
                        else {
                            this.ifElseBranchUpdateFunction(1, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Row.create();
                                    Row.height(44);
                                    Row.constraintSize({ minWidth: 72 });
                                    Row.padding({ left: 12, right: 12 });
                                    Row.justifyContent(FlexAlign.Center);
                                    Row.backgroundColor('#5A9E72');
                                    Row.borderRadius(22);
                                    Row.onClick((): void => { this.feedCurrentToAi(); });
                                }, Row);
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Text.create('喂给AI');
                                    Text.fontSize(12);
                                    Text.fontColor('#FFFFFF');
                                }, Text);
                                Text.pop();
                                Row.pop();
                            });
                        }
                    }, If);
                    If.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.height(44);
                        Row.constraintSize({ minWidth: 72 });
                        Row.padding({ left: 12, right: 12 });
                        Row.justifyContent(FlexAlign.Center);
                        Row.backgroundColor('#FBE9E5');
                        Row.borderRadius(22);
                        Row.onClick((): void => { this.trashCurrentNote(); });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('删除便签');
                        Text.fontSize(12);
                        Text.fontColor('#D9483B');
                    }, Text);
                    Text.pop();
                    Row.pop();
                    Row.pop();
                    Column.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('便签先保存在本机；需要时点上方「喂给AI」才会抽取为记忆。');
            Text.fontSize(11);
            Text.fontColor('#B3B3B3');
        }, Text);
        Text.pop();
        // 不用外层 Scroll：正文输入框自己吃掉剩余高度，长文本在框内上下滑动，
        // 否则外层 Scroll 会抢走拖动手势，内容一多就没法滚动查看和定位光标。
        Column.pop();
        Column.pop();
    }
    /** 文件夹选择器：参考锤子便签「转移至其它文件夹」白色卡片 + 勾选 + 底部 + 新建 */
    folderPickerPage(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height('100%');
            Column.backgroundColor('#F5F7F6');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 12 });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('‹');
            Text.fontSize(26);
            Text.fontColor('#059669');
            Text.width(24);
            Text.height(34);
            Text.textAlign(TextAlign.Center);
            Text.onClick((): void => {
                if (this.renamingFolder.length > 0) {
                    this.renamingFolder = '';
                    this.renameText = '';
                }
                else {
                    this.subPage = 'editor';
                }
            });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('选择文件夹');
            Text.fontSize(18);
            Text.fontWeight(FontWeight.Medium);
            Text.letterSpacing(0.6);
            Text.fontColor('#232323');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.layoutWeight(1);
            Scroll.align(Alignment.Top);
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 10 });
            Column.width('100%');
            Column.padding({ left: 16, right: 16, top: 4, bottom: 100 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 4 });
            Column.width('100%');
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('选择文件夹');
            Text.fontSize(13);
            Text.fontColor('#8C8C8C');
            Text.width('100%');
            Text.padding({ left: 14, right: 14, top: 12, bottom: 4 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const folder = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Column.create({ space: 0 });
                }, Column);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Row.create({ space: 10 });
                    Row.width('100%');
                    Row.padding({ left: 14, right: 14, top: 11, bottom: 11 });
                    Row.backgroundColor(this.currentFolder === folder ? '#ECFDF5' : '#FFFFFF');
                    Row.onClick((): void => {
                        if (this.renamingFolder.length > 0) {
                            return;
                        }
                        this.currentFolder = folder;
                        this.subPage = 'editor';
                    });
                }, Row);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create('▤');
                    Text.fontSize(15);
                    Text.fontColor('#8C8C8C');
                    Text.width(20);
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(folder);
                    Text.fontSize(14);
                    Text.fontColor('#333');
                    Text.layoutWeight(1);
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    If.create();
                    if (folder !== '默认') {
                        this.ifElseBranchUpdateFunction(0, () => {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create();
                                Row.width(36);
                                Row.height(36);
                                Row.justifyContent(FlexAlign.Center);
                                Row.onClick((): void => {
                                    this.renamingFolder = folder;
                                    this.renameText = folder;
                                });
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('✎');
                                Text.fontSize(14);
                                Text.fontColor('#8C8C8C');
                            }, Text);
                            Text.pop();
                            Row.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create();
                                Row.width(36);
                                Row.height(36);
                                Row.justifyContent(FlexAlign.Center);
                                Row.onClick((): void => {
                                    this.pendingFolder = folder;
                                    this.folderDialog.open();
                                });
                            }, Row);
                            {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    if (isInitialRender) {
                                        let componentCall = new LineIcon(this, { name: 'trash', color: '#C0584A', iconSize: 15 }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/NotesView.ets", line: 936, col: 23 });
                                        ViewPU.create(componentCall);
                                        let paramsLambda = () => {
                                            return {
                                                name: 'trash',
                                                color: '#C0584A',
                                                iconSize: 15
                                            };
                                        };
                                        componentCall.paramsGenerator_ = paramsLambda;
                                    }
                                    else {
                                        this.updateStateVarsOfChildByElmtId(elmtId, {
                                            name: 'trash', color: '#C0584A', iconSize: 15
                                        });
                                    }
                                }, { name: "LineIcon" });
                            }
                            Row.pop();
                        });
                    }
                    else {
                        this.ifElseBranchUpdateFunction(1, () => {
                        });
                    }
                }, If);
                If.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(index < this.folderCounts.length ? String(this.folderCounts[index]) : '0');
                    Text.fontSize(12);
                    Text.fontColor('#B3B3B3');
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    If.create();
                    if (this.currentFolder === folder) {
                        this.ifElseBranchUpdateFunction(0, () => {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('✓');
                                Text.fontSize(15);
                                Text.fontColor('#059669');
                                Text.width(20);
                                Text.textAlign(TextAlign.Center);
                            }, Text);
                            Text.pop();
                        });
                    }
                    else {
                        this.ifElseBranchUpdateFunction(1, () => {
                        });
                    }
                }, If);
                If.pop();
                Row.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    If.create();
                    if (this.renamingFolder === folder) {
                        this.ifElseBranchUpdateFunction(0, () => {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create({ space: 8 });
                                Row.width('100%');
                                Row.padding({ left: 14, right: 14, top: 6, bottom: 10 });
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                TextInput.create({ text: this.renameText, placeholder: '新名称' });
                                TextInput.layoutWeight(1);
                                TextInput.height(36);
                                TextInput.fontSize(13);
                                TextInput.backgroundColor('#FFFFFF');
                                TextInput.borderRadius(10);
                                TextInput.border({ width: 1, color: '#E5E5E5' });
                                TextInput.padding({ left: 12, right: 12 });
                                TextInput.onChange((v: string): void => { this.renameText = v; });
                            }, TextInput);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('确定');
                                Text.fontSize(13);
                                Text.fontColor('#FFFFFF');
                                Text.padding({ left: 10, right: 10, top: 6, bottom: 6 });
                                Text.backgroundColor('#10B981');
                                Text.borderRadius(16);
                                Text.onClick((): void => { this.submitRename(); });
                            }, Text);
                            Text.pop();
                            Row.pop();
                        });
                    }
                    else {
                        this.ifElseBranchUpdateFunction(1, () => {
                        });
                    }
                }, If);
                If.pop();
                Column.pop();
            };
            this.forEachUpdateFunction(elmtId, this.folders, forEachItemGenFunction, (folder: string, index: number) => folder, true, true);
        }, ForEach);
        ForEach.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.height(8);
        }, Row);
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 10 });
            Row.width('100%');
            Row.padding({ left: 14, right: 14, top: 6, bottom: 14 });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('＋');
            Text.fontSize(16);
            Text.fontColor('#059669');
            Text.width(20);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.newFolderName, placeholder: '新建文件夹' });
            TextInput.layoutWeight(1);
            TextInput.height(36);
            TextInput.fontSize(13);
            TextInput.backgroundColor('#FFFFFF');
            TextInput.borderRadius(10);
            TextInput.border({ width: 1, color: '#E5E5E5' });
            TextInput.padding({ left: 12, right: 12 });
            TextInput.onChange((v: string): void => { this.newFolderName = v; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('创建');
            Text.fontSize(13);
            Text.fontColor('#FFFFFF');
            Text.padding({ left: 10, right: 10, top: 6, bottom: 6 });
            Text.backgroundColor('#10B981');
            Text.borderRadius(16);
            Text.onClick((): void => { this.createFolderInPicker(); });
        }, Text);
        Text.pop();
        Row.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('✎ 改名，垃圾桶图标删除文件夹（其中的便签会移回「默认」，不会被删除）');
            Text.fontSize(11);
            Text.fontColor('#B3B3B3');
            Text.lineHeight(17);
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.hint.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.hint);
                        Text.fontSize(12);
                        Text.fontColor('#8C8C8C');
                        Text.width('100%');
                    }, Text);
                    Text.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        Column.pop();
        Scroll.pop();
        Column.pop();
    }
    linkedPage(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height('100%');
            Column.backgroundColor('#F5F7F6');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 8 });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('‹');
            Text.fontSize(26);
            Text.fontColor('#059669');
            Text.width(24);
            Text.height(34);
            Text.textAlign(TextAlign.Center);
            Text.onClick((): void => { this.subPage = ''; });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('关联记忆');
            Text.fontSize(18);
            Text.fontWeight(FontWeight.Medium);
            Text.letterSpacing(0.6);
            Text.fontColor('#232323');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.layoutWeight(1);
            Scroll.align(Alignment.Top);
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 10 });
            Column.width('100%');
            Column.padding({ left: 16, right: 16, top: 4, bottom: 100 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const m = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Row.create();
                    Row.width('100%');
                    Row.padding(12);
                    Row.backgroundColor('#FFFFFF');
                    Row.borderRadius(16);
                }, Row);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create('[' + m.type + '] ' + m.content);
                    Text.fontSize(13);
                    Text.fontColor('#333');
                }, Text);
                Text.pop();
                Row.pop();
            };
            this.forEachUpdateFunction(elmtId, this.linkedMemories, forEachItemGenFunction, (m: MemoryItem, index: number) => String(m.id ?? index) + '_' + m.content.length, true, true);
        }, ForEach);
        ForEach.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.linkedMemories.length === 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.linkedHadIds
                            ? '这条便签关联的记忆已被删除（可在「我的 → 我的记忆」里重新查看其它记忆）；如需重建，点「喂给AI」会重新抽取。'
                            : '这条便签还没有关联记忆。点编辑页里的「喂给AI」，就会抽成记忆并出现在「我的记忆」里。');
                        Text.fontSize(13);
                        Text.fontColor('#B3B3B3');
                        Text.padding(24);
                    }, Text);
                    Text.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        Column.pop();
        Scroll.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
