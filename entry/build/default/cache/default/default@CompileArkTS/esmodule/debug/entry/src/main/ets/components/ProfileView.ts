if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface ProfileView_Params {
    memories?: MemoryItem[];
    filter?: string;
    showAdd?: boolean;
    showSettings?: boolean;
    newContent?: string;
    newType?: string;
    confirmClear?: boolean;
    memoryService?: MemoryService;
}
import { MemoryType } from "@normalized:N&&&entry/src/main/ets/model/MemoryModel&";
import type { MemoryItem } from "@normalized:N&&&entry/src/main/ets/model/MemoryModel&";
import { MemoryService } from "@normalized:N&&&entry/src/main/ets/service/MemoryService&";
import { SettingsView } from "@normalized:N&&&entry/src/main/ets/components/SettingsView&";
export class ProfileView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__memories = new ObservedPropertyObjectPU([], this, "memories");
        this.__filter = new ObservedPropertySimplePU('all', this, "filter");
        this.__showAdd = new ObservedPropertySimplePU(false, this, "showAdd");
        this.__showSettings = new ObservedPropertySimplePU(false, this, "showSettings");
        this.__newContent = new ObservedPropertySimplePU('', this, "newContent");
        this.__newType = new ObservedPropertySimplePU(MemoryType.PROFILE, this, "newType");
        this.__confirmClear = new ObservedPropertySimplePU(false, this, "confirmClear");
        this.memoryService = new MemoryService();
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: ProfileView_Params) {
        if (params.memories !== undefined) {
            this.memories = params.memories;
        }
        if (params.filter !== undefined) {
            this.filter = params.filter;
        }
        if (params.showAdd !== undefined) {
            this.showAdd = params.showAdd;
        }
        if (params.showSettings !== undefined) {
            this.showSettings = params.showSettings;
        }
        if (params.newContent !== undefined) {
            this.newContent = params.newContent;
        }
        if (params.newType !== undefined) {
            this.newType = params.newType;
        }
        if (params.confirmClear !== undefined) {
            this.confirmClear = params.confirmClear;
        }
        if (params.memoryService !== undefined) {
            this.memoryService = params.memoryService;
        }
    }
    updateStateVars(params: ProfileView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__memories.purgeDependencyOnElmtId(rmElmtId);
        this.__filter.purgeDependencyOnElmtId(rmElmtId);
        this.__showAdd.purgeDependencyOnElmtId(rmElmtId);
        this.__showSettings.purgeDependencyOnElmtId(rmElmtId);
        this.__newContent.purgeDependencyOnElmtId(rmElmtId);
        this.__newType.purgeDependencyOnElmtId(rmElmtId);
        this.__confirmClear.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__memories.aboutToBeDeleted();
        this.__filter.aboutToBeDeleted();
        this.__showAdd.aboutToBeDeleted();
        this.__showSettings.aboutToBeDeleted();
        this.__newContent.aboutToBeDeleted();
        this.__newType.aboutToBeDeleted();
        this.__confirmClear.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __memories: ObservedPropertyObjectPU<MemoryItem[]>;
    get memories() {
        return this.__memories.get();
    }
    set memories(newValue: MemoryItem[]) {
        this.__memories.set(newValue);
    }
    private __filter: ObservedPropertySimplePU<string>;
    get filter() {
        return this.__filter.get();
    }
    set filter(newValue: string) {
        this.__filter.set(newValue);
    }
    private __showAdd: ObservedPropertySimplePU<boolean>;
    get showAdd() {
        return this.__showAdd.get();
    }
    set showAdd(newValue: boolean) {
        this.__showAdd.set(newValue);
    }
    private __showSettings: ObservedPropertySimplePU<boolean>;
    get showSettings() {
        return this.__showSettings.get();
    }
    set showSettings(newValue: boolean) {
        this.__showSettings.set(newValue);
    }
    private __newContent: ObservedPropertySimplePU<string>;
    get newContent() {
        return this.__newContent.get();
    }
    set newContent(newValue: string) {
        this.__newContent.set(newValue);
    }
    private __newType: ObservedPropertySimplePU<string>;
    get newType() {
        return this.__newType.get();
    }
    set newType(newValue: string) {
        this.__newType.set(newValue);
    }
    private __confirmClear: ObservedPropertySimplePU<boolean>;
    get confirmClear() {
        return this.__confirmClear.get();
    }
    set confirmClear(newValue: boolean) {
        this.__confirmClear.set(newValue);
    }
    private memoryService: MemoryService;
    aboutToAppear(): void {
        this.refresh();
    }
    private async refresh(): Promise<void> {
        this.memories = await this.memoryService.memory.listAll(300);
    }
    private filtered(): MemoryItem[] {
        if (this.filter === 'all') {
            return this.memories;
        }
        return this.memories.filter((m: MemoryItem) => m.type === this.filter);
    }
    private async addMemory(): Promise<void> {
        const text: string = this.newContent.trim();
        if (text.length === 0) {
            return;
        }
        // 用户直接写自然语言，交给 LLM 结构化抽取
        await this.memoryService.ingest(text, 'manual', 0);
        this.newContent = '';
        this.showAdd = false;
        await this.refresh();
    }
    private async remove(id: number): Promise<void> {
        await this.memoryService.deleteMemory(id);
        await this.refresh();
    }
    /** 一键清空全部记忆 + 对话记录（含二次确认，由 confirmClear 状态驱动） */
    private async clearAllMemory(): Promise<void> {
        await this.memoryService.clearAllMemory();
        this.confirmClear = false;
        await this.refresh();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height('100%');
            Column.backgroundColor('#F7F8F5');
            Column.bindSheet(this.showAdd, { builder: () => {
                    this.addSheet.call(this);
                } }, { height: SheetSize.MEDIUM });
            Column.bindSheet(this.showSettings, { builder: () => {
                    this.settingsSheet.call(this);
                } }, { height: SheetSize.LARGE });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.padding({ left: 20, right: 20, top: 14, bottom: 8 });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('我的记忆');
            Text.fontSize(20);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor('#1A1A1A');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('清空');
            Text.fontSize(14);
            Text.fontColor('#C0584A');
            Text.margin({ right: 14 });
            Text.onClick(() => { this.confirmClear = !this.confirmClear; });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('设置');
            Text.fontSize(14);
            Text.fontColor('#4A7C59');
            Text.onClick(() => { this.showSettings = true; });
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.confirmClear) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create({ space: 10 });
                        Row.width('calc(100% - 32px)');
                        Row.padding(10);
                        Row.margin({ left: 16, right: 16, bottom: 8 });
                        Row.backgroundColor('#FBE9E5');
                        Row.borderRadius(8);
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('清空全部记忆和对话？便签会保留。');
                        Text.fontSize(12);
                        Text.fontColor('#C0584A');
                        Text.layoutWeight(1);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('取消');
                        Text.fontSize(12);
                        Text.fontColor('#888');
                        Text.onClick(() => { this.confirmClear = false; });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('确认清空');
                        Text.fontSize(12);
                        Text.fontColor('#C0584A');
                        Text.onClick(() => { this.clearAllMemory(); });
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
            Text.create('AI 依据这些记忆了解你 · 共 ' + this.memories.length + ' 条');
            Text.fontSize(12);
            Text.fontColor('#8A8A8A');
            Text.width('100%');
            Text.padding({ left: 20, bottom: 10 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 筛选
            Row.create({ space: 8 });
            // 筛选
            Row.width('100%');
            // 筛选
            Row.padding({ left: 16, right: 16, bottom: 10 });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = _item => {
                const f = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(this.labelOf(f));
                    Text.fontSize(12);
                    Text.fontColor(this.filter === f ? '#FFFFFF' : '#666');
                    Text.padding({ left: 12, right: 12, top: 6, bottom: 6 });
                    Text.backgroundColor(this.filter === f ? '#4A7C59' : '#FFFFFF');
                    Text.borderRadius(16);
                    Text.onClick(() => { this.filter = f; });
                }, Text);
                Text.pop();
            };
            this.forEachUpdateFunction(elmtId, ['all', 'profile', 'preference', 'episodic'], forEachItemGenFunction, (f: string) => f, false, false);
        }, ForEach);
        ForEach.pop();
        // 筛选
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.layoutWeight(1);
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 8 });
            Column.width('100%');
            Column.padding({ left: 16, right: 16, bottom: 90 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.filtered().length === 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('暂无记忆。写便签、聊天或直接添加，AI 会逐渐了解你');
                        Text.fontSize(13);
                        Text.fontColor('#AAA');
                        Text.padding(30);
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
            const forEachItemGenFunction = _item => {
                const m = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Row.create({ space: 8 });
                    Row.width('100%');
                    Row.padding(12);
                    Row.backgroundColor('#FFFFFF');
                    Row.borderRadius(10);
                    Row.alignItems(VerticalAlign.Top);
                }, Row);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Column.create({ space: 4 });
                    Column.layoutWeight(1);
                    Column.alignItems(HorizontalAlign.Start);
                }, Column);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(m.content);
                    Text.fontSize(14);
                    Text.fontColor('#333');
                    Text.width('100%');
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Row.create();
                }, Row);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create('[' + this.labelOf(m.type) + ']');
                    Text.fontSize(11);
                    Text.fontColor('#8A9A7A');
                }, Text);
                Text.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create('置信度 ' + m.confidence.toFixed(2) + ' · 命中 ' + m.accessCount + ' 次');
                    Text.fontSize(11);
                    Text.fontColor('#AAA');
                    Text.margin({ left: 8 });
                }, Text);
                Text.pop();
                Row.pop();
                Column.pop();
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create('删除');
                    Text.fontSize(11);
                    Text.fontColor('#C0584A');
                    Text.onClick(() => {
                        if (m.id) {
                            this.remove(m.id);
                        }
                    });
                }, Text);
                Text.pop();
                Row.pop();
            };
            this.forEachUpdateFunction(elmtId, this.filtered(), forEachItemGenFunction, (m: MemoryItem, index: number) => String(m.id ?? index), false, true);
        }, ForEach);
        ForEach.pop();
        Column.pop();
        Scroll.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('+ 添加记忆');
            Button.width('calc(100% - 32px)');
            Button.height(44);
            Button.backgroundColor('#4A7C59');
            Button.margin({ bottom: 20 });
            Button.onClick(() => { this.showAdd = true; });
        }, Button);
        Button.pop();
        Column.pop();
    }
    private labelOf(type: string): string {
        if (type === 'profile') {
            return '画像';
        }
        if (type === 'preference') {
            return '偏好';
        }
        if (type === 'episodic') {
            return '情景';
        }
        return '全部';
    }
    addSheet(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 12 });
            Column.width('100%');
            Column.padding(16);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('直接用一句话描述，AI 会自动结构化并存入记忆');
            Text.fontSize(12);
            Text.fontColor('#888');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextArea.create({ text: this.newContent, placeholder: '例如：我习惯早上 7 点起床，对花生过敏' });
            TextArea.height(100);
            TextArea.fontSize(14);
            TextArea.backgroundColor('#F7F8F5');
            TextArea.borderRadius(8);
            TextArea.onChange((v: string) => { this.newContent = v; });
        }, TextArea);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('保存');
            Button.width('100%');
            Button.height(42);
            Button.backgroundColor('#4A7C59');
            Button.onClick(() => { this.addMemory(); });
        }, Button);
        Button.pop();
        Column.pop();
    }
    settingsSheet(parent = null) {
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ProfileView.ets", line: 155, col: 5 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {};
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {});
                }
            }, { name: "SettingsView" });
        }
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
