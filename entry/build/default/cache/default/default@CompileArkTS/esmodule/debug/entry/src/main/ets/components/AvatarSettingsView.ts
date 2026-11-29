if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface AvatarSettingsView_Params {
    mine?: string;
    ai?: string;
    myName?: string;
    aiName?: string;
    cropSrc?: string;
    cropKind?: 'mine' | 'ai';
    saveTimer?: number;
    memoryService?: MemoryService;
}
interface NicknameRow_Params {
    label?: string;
    hint?: string;
    value?: string;
    placeholder?: string;
    count?: number;
    onChanged?: (value: string) => void;
}
interface AvatarSettingRow_Params {
    path?: string;
    kind?: 'mine' | 'ai';
    title?: string;
    hint?: string;
    initial?: string;
    onImport?: (kind: 'mine' | 'ai') => void;
    onReset?: (kind: 'mine' | 'ai') => void;
}
import { AvatarService, NAME_MAX, DEFAULT_MY_NAME, DEFAULT_AI_NAME } from "@normalized:N&&&entry/src/main/ets/service/AvatarService&";
import type { AvatarConfig } from "@normalized:N&&&entry/src/main/ets/service/AvatarService&";
import { AvatarCropView } from "@normalized:N&&&entry/src/main/ets/components/AvatarCropView&";
import { LineIcon } from "@normalized:N&&&entry/src/main/ets/components/LineIcon&";
import { uiFont } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
import { MemoryService } from "@normalized:N&&&entry/src/main/ets/service/MemoryService&";
import type { MemoryItem } from '../model/MemoryModel';
class AvatarSettingRow extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__path = new SynchedPropertySimpleOneWayPU(params.path, this, "path");
        this.__kind = new SynchedPropertySimpleOneWayPU(params.kind, this, "kind");
        this.__title = new SynchedPropertySimpleOneWayPU(params.title, this, "title");
        this.__hint = new SynchedPropertySimpleOneWayPU(params.hint, this, "hint");
        this.__initial = new SynchedPropertySimpleOneWayPU(params.initial, this, "initial");
        this.onImport = (): void => { };
        this.onReset = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: AvatarSettingRow_Params) {
        if (params.path === undefined) {
            this.__path.set('');
        }
        if (params.kind === undefined) {
            this.__kind.set('mine');
        }
        if (params.title === undefined) {
            this.__title.set('');
        }
        if (params.hint === undefined) {
            this.__hint.set('');
        }
        if (params.initial === undefined) {
            this.__initial.set('AI');
        }
        if (params.onImport !== undefined) {
            this.onImport = params.onImport;
        }
        if (params.onReset !== undefined) {
            this.onReset = params.onReset;
        }
    }
    updateStateVars(params: AvatarSettingRow_Params) {
        this.__path.reset(params.path);
        this.__kind.reset(params.kind);
        this.__title.reset(params.title);
        this.__hint.reset(params.hint);
        this.__initial.reset(params.initial);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__path.purgeDependencyOnElmtId(rmElmtId);
        this.__kind.purgeDependencyOnElmtId(rmElmtId);
        this.__title.purgeDependencyOnElmtId(rmElmtId);
        this.__hint.purgeDependencyOnElmtId(rmElmtId);
        this.__initial.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__path.aboutToBeDeleted();
        this.__kind.aboutToBeDeleted();
        this.__title.aboutToBeDeleted();
        this.__hint.aboutToBeDeleted();
        this.__initial.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __path: SynchedPropertySimpleOneWayPU<string>;
    get path() {
        return this.__path.get();
    }
    set path(newValue: string) {
        this.__path.set(newValue);
    }
    private __kind: SynchedPropertySimpleOneWayPU<'mine' | 'ai'>;
    get kind() {
        return this.__kind.get();
    }
    set kind(newValue: 'mine' | 'ai') {
        this.__kind.set(newValue);
    }
    private __title: SynchedPropertySimpleOneWayPU<string>;
    get title() {
        return this.__title.get();
    }
    set title(newValue: string) {
        this.__title.set(newValue);
    }
    private __hint: SynchedPropertySimpleOneWayPU<string>;
    get hint() {
        return this.__hint.get();
    }
    set hint(newValue: string) {
        this.__hint.set(newValue);
    }
    private __initial: SynchedPropertySimpleOneWayPU<string>;
    get initial() {
        return this.__initial.get();
    }
    set initial(newValue: string) {
        this.__initial.set(newValue);
    }
    private onImport: (kind: 'mine' | 'ai') => void;
    private onReset: (kind: 'mine' | 'ai') => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 16 });
            Row.width('100%');
            Row.padding({ left: 16, right: 16, top: 10, bottom: 10 });
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Stack.create();
            Stack.width(48);
            Stack.height(48);
            Stack.borderRadius(24);
            Stack.backgroundColor('#ECFDF5');
            Stack.flexShrink(0);
            Stack.onClick((): void => { this.onImport(this.kind); });
        }, Stack);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.path.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Image.create(AvatarService.displayUri(this.path));
                        Image.width(48);
                        Image.height(48);
                        Image.borderRadius(24);
                        Image.objectFit(ImageFit.Cover);
                    }, Image);
                });
            }
            else if (this.kind === 'mine') {
                this.ifElseBranchUpdateFunction(1, () => {
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new LineIcon(this, { name: 'person', color: '#059669', iconSize: 24, filled: true }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AvatarSettingsView.ets", line: 30, col: 11 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {
                                        name: 'person',
                                        color: '#059669',
                                        iconSize: 24,
                                        filled: true
                                    };
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {
                                    name: 'person', color: '#059669', iconSize: 24, filled: true
                                });
                            }
                        }, { name: "LineIcon" });
                    }
                });
            }
            else {
                this.ifElseBranchUpdateFunction(2, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.initial);
                        Text.fontSize(uiFont(15));
                        Text.fontWeight(FontWeight.Bold);
                        Text.fontColor('#059669');
                        Text.maxLines(1);
                    }, Text);
                    Text.pop();
                });
            }
        }, If);
        If.pop();
        Stack.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 4 });
            Column.layoutWeight(1);
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.title);
            Text.fontSize(uiFont(15));
            Text.fontColor('#232323');
            Text.lineHeight(uiFont(21));
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.hint + (this.path.length > 0 ? ' · 本地图片' : ' · 默认'));
            Text.fontSize(uiFont(11));
            Text.fontColor('#8C8C8C');
            Text.lineHeight(uiFont(16));
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 右侧两个操作按钮包在一行里：整体垂直居中，间距 12vp
            Row.create({ space: 12 });
            // 右侧两个操作按钮包在一行里：整体垂直居中，间距 12vp
            Row.alignItems(VerticalAlign.Center);
            // 右侧两个操作按钮包在一行里：整体垂直居中，间距 12vp
            Row.flexShrink(0);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.path.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.height(44);
                        Row.constraintSize({ minWidth: 40 });
                        Row.justifyContent(FlexAlign.Center);
                        Row.onClick((): void => { this.onReset(this.kind); });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('恢复');
                        Text.fontSize(uiFont(12));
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
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.height(44);
            Row.constraintSize({ minWidth: 40 });
            Row.justifyContent(FlexAlign.Center);
            Row.onClick((): void => { this.onImport(this.kind); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.path.length > 0 ? '更换' : '导入');
            Text.fontSize(uiFont(13));
            Text.fontColor('#059669');
        }, Text);
        Text.pop();
        Row.pop();
        // 右侧两个操作按钮包在一行里：整体垂直居中，间距 12vp
        Row.pop();
        Row.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
class NicknameRow extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__label = new SynchedPropertySimpleOneWayPU(params.label, this, "label");
        this.__hint = new SynchedPropertySimpleOneWayPU(params.hint, this, "hint");
        this.__value = new SynchedPropertySimpleOneWayPU(params.value, this, "value");
        this.__placeholder = new SynchedPropertySimpleOneWayPU(params.placeholder, this, "placeholder");
        this.__count = new SynchedPropertySimpleOneWayPU(params.count, this, "count");
        this.onChanged = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: NicknameRow_Params) {
        if (params.label === undefined) {
            this.__label.set('');
        }
        if (params.hint === undefined) {
            this.__hint.set('');
        }
        if (params.value === undefined) {
            this.__value.set('');
        }
        if (params.placeholder === undefined) {
            this.__placeholder.set('');
        }
        if (params.count === undefined) {
            this.__count.set(0);
        }
        if (params.onChanged !== undefined) {
            this.onChanged = params.onChanged;
        }
    }
    updateStateVars(params: NicknameRow_Params) {
        this.__label.reset(params.label);
        this.__hint.reset(params.hint);
        this.__value.reset(params.value);
        this.__placeholder.reset(params.placeholder);
        this.__count.reset(params.count);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__label.purgeDependencyOnElmtId(rmElmtId);
        this.__hint.purgeDependencyOnElmtId(rmElmtId);
        this.__value.purgeDependencyOnElmtId(rmElmtId);
        this.__placeholder.purgeDependencyOnElmtId(rmElmtId);
        this.__count.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__label.aboutToBeDeleted();
        this.__hint.aboutToBeDeleted();
        this.__value.aboutToBeDeleted();
        this.__placeholder.aboutToBeDeleted();
        this.__count.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __label: SynchedPropertySimpleOneWayPU<string>;
    get label() {
        return this.__label.get();
    }
    set label(newValue: string) {
        this.__label.set(newValue);
    }
    private __hint: SynchedPropertySimpleOneWayPU<string>;
    get hint() {
        return this.__hint.get();
    }
    set hint(newValue: string) {
        this.__hint.set(newValue);
    }
    private __value: SynchedPropertySimpleOneWayPU<string>;
    get value() {
        return this.__value.get();
    }
    set value(newValue: string) {
        this.__value.set(newValue);
    }
    private __placeholder: SynchedPropertySimpleOneWayPU<string>;
    get placeholder() {
        return this.__placeholder.get();
    }
    set placeholder(newValue: string) {
        this.__placeholder.set(newValue);
    }
    private __count: SynchedPropertySimpleOneWayPU<number>;
    get count() {
        return this.__count.get();
    }
    set count(newValue: number) {
        this.__count.set(newValue);
    }
    private onChanged: (value: string) => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 12 });
            Row.width('100%');
            Row.padding({ left: 16, right: 16, top: 8, bottom: 8 });
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 标签与说明竖排：单行写「我的昵称 · AI 怎么称呼你」会被挤成省略号
            Column.create({ space: 1 });
            // 标签与说明竖排：单行写「我的昵称 · AI 怎么称呼你」会被挤成省略号
            Column.constraintSize({ minWidth: 88 });
            // 标签与说明竖排：单行写「我的昵称 · AI 怎么称呼你」会被挤成省略号
            Column.alignItems(HorizontalAlign.Start);
            // 标签与说明竖排：单行写「我的昵称 · AI 怎么称呼你」会被挤成省略号
            Column.flexShrink(0);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.label);
            Text.fontSize(uiFont(14));
            Text.fontColor('#232323');
            Text.maxLines(1);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.hint);
            Text.fontSize(uiFont(10));
            Text.fontColor('#B3B3B3');
            Text.maxLines(1);
        }, Text);
        Text.pop();
        // 标签与说明竖排：单行写「我的昵称 · AI 怎么称呼你」会被挤成省略号
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.value, placeholder: this.placeholder });
            TextInput.layoutWeight(1);
            TextInput.height(40);
            TextInput.fontSize(uiFont(14));
            TextInput.fontColor('#232323');
            TextInput.placeholderColor('#B3B3B3');
            TextInput.backgroundColor('#F7F9F8');
            TextInput.borderRadius(10);
            TextInput.border({ width: 1, color: '#E8ECE9' });
            TextInput.padding({ left: 12, right: 10 });
            TextInput.maxLength(NAME_MAX * 2);
            TextInput.onChange((v: string): void => { this.onChanged(v); });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.count + '/' + NAME_MAX);
            Text.fontSize(uiFont(10));
            Text.fontColor(this.count >= NAME_MAX ? '#C0584A' : '#B3B3B3');
            Text.width(34);
            Text.textAlign(TextAlign.End);
            Text.flexShrink(0);
        }, Text);
        Text.pop();
        Row.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
export class AvatarSettingsView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__mine = new ObservedPropertySimplePU('', this, "mine");
        this.__ai = new ObservedPropertySimplePU('', this, "ai");
        this.__myName = new ObservedPropertySimplePU(DEFAULT_MY_NAME, this, "myName");
        this.__aiName = new ObservedPropertySimplePU(DEFAULT_AI_NAME, this, "aiName");
        this.__cropSrc = new ObservedPropertySimplePU('', this, "cropSrc");
        this.__cropKind = new ObservedPropertySimplePU('mine', this, "cropKind");
        this.saveTimer = -1;
        this.memoryService = new MemoryService();
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: AvatarSettingsView_Params) {
        if (params.mine !== undefined) {
            this.mine = params.mine;
        }
        if (params.ai !== undefined) {
            this.ai = params.ai;
        }
        if (params.myName !== undefined) {
            this.myName = params.myName;
        }
        if (params.aiName !== undefined) {
            this.aiName = params.aiName;
        }
        if (params.cropSrc !== undefined) {
            this.cropSrc = params.cropSrc;
        }
        if (params.cropKind !== undefined) {
            this.cropKind = params.cropKind;
        }
        if (params.saveTimer !== undefined) {
            this.saveTimer = params.saveTimer;
        }
        if (params.memoryService !== undefined) {
            this.memoryService = params.memoryService;
        }
    }
    updateStateVars(params: AvatarSettingsView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__mine.purgeDependencyOnElmtId(rmElmtId);
        this.__ai.purgeDependencyOnElmtId(rmElmtId);
        this.__myName.purgeDependencyOnElmtId(rmElmtId);
        this.__aiName.purgeDependencyOnElmtId(rmElmtId);
        this.__cropSrc.purgeDependencyOnElmtId(rmElmtId);
        this.__cropKind.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__mine.aboutToBeDeleted();
        this.__ai.aboutToBeDeleted();
        this.__myName.aboutToBeDeleted();
        this.__aiName.aboutToBeDeleted();
        this.__cropSrc.aboutToBeDeleted();
        this.__cropKind.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __mine: ObservedPropertySimplePU<string>;
    get mine() {
        return this.__mine.get();
    }
    set mine(newValue: string) {
        this.__mine.set(newValue);
    }
    private __ai: ObservedPropertySimplePU<string>;
    get ai() {
        return this.__ai.get();
    }
    set ai(newValue: string) {
        this.__ai.set(newValue);
    }
    private __myName: ObservedPropertySimplePU<string>;
    get myName() {
        return this.__myName.get();
    }
    set myName(newValue: string) {
        this.__myName.set(newValue);
    }
    private __aiName: ObservedPropertySimplePU<string>;
    get aiName() {
        return this.__aiName.get();
    }
    set aiName(newValue: string) {
        this.__aiName.set(newValue);
    }
    private __cropSrc: ObservedPropertySimplePU<string>;
    get cropSrc() {
        return this.__cropSrc.get();
    }
    set cropSrc(newValue: string) {
        this.__cropSrc.set(newValue);
    }
    private __cropKind: ObservedPropertySimplePU<'mine' | 'ai'>;
    get cropKind() {
        return this.__cropKind.get();
    }
    set cropKind(newValue: 'mine' | 'ai') {
        this.__cropKind.set(newValue);
    }
    /** 昵称输入防抖：连续输入时只在停手后写一次 */
    private saveTimer: number;
    private memoryService: MemoryService;
    aboutToAppear(): void {
        AvatarService.get().then((c: AvatarConfig): void => {
            this.mine = c.mine;
            this.ai = c.ai;
            this.myName = c.myName;
            this.aiName = c.aiName;
        });
    }
    aboutToDisappear(): void {
        if (this.saveTimer >= 0) {
            clearTimeout(this.saveTimer);
            this.saveTimer = -1;
            AvatarService.setNames(this.myName, this.aiName);
        }
    }
    private toast(message: string): void {
        this.getUIContext().getPromptAction().showToast({ message: message, duration: 1400 });
    }
    private async importAvatar(kind: 'mine' | 'ai'): Promise<void> {
        try {
            const path: string = await AvatarService.pick(kind);
            if (path.length === 0) {
                return; // 用户取消
            }
            // 先进入移动/缩放裁剪页，点「完成」才真正写入头像配置
            this.cropKind = kind;
            this.cropSrc = path;
        }
        catch (e) {
            this.toast('导入失败：' + (e as Error).message);
        }
    }
    private async resetAvatar(kind: 'mine' | 'ai'): Promise<void> {
        await AvatarService.reset(kind);
        if (kind === 'mine') {
            this.mine = '';
        }
        else {
            this.ai = '';
        }
        this.toast('已恢复默认头像');
    }
    private changeName(kind: 'mine' | 'ai', value: string): void {
        // 超长即时按字符截断（emoji 不会被切一半）；不在这里做「空的就回退默认」，
        // 否则用户清空输入框准备重输时，500ms 后又被填回默认昵称，光标也跟着乱跳。
        const clean: string = AvatarService.truncateChars(value, NAME_MAX);
        if (kind === 'mine') {
            this.myName = clean;
        }
        else {
            this.aiName = clean;
        }
        if (this.saveTimer >= 0) {
            clearTimeout(this.saveTimer);
        }
        this.saveTimer = setTimeout((): void => {
            this.saveTimer = -1;
            AvatarService.setNames(this.myName, this.aiName); // 空值在存储层回退为默认昵称
        }, 500);
    }
    /** AI 头像兜底首字 */
    private aiInitial(): string {
        return this.aiName.length > 0 ? this.aiName.substring(0, 1) : DEFAULT_AI_NAME;
    }
    /**
     * 把两个称呼写进「我的记忆」。
     * 语义：我的昵称 = AI 怎么称呼我；AI 昵称 = 它怎么自称。
     * 先清掉上一版的称呼记忆（只清 source=manual 且 subject 是「用户 / 助手」的），
     * 否则改一次昵称就多两条，越攒越乱。
     */
    private async writeNamesToMemory(): Promise<void> {
        try {
            // 防抖可能还没触发，这里先落一次库，保证写的是输入框里当前的值
            await AvatarService.setNames(this.myName, this.aiName);
            const my: string = AvatarService.cachedNames.myName;
            const ai: string = AvatarService.cachedNames.aiName;
            const existing: MemoryItem[] = await this.memoryService.memory.listAll(1000);
            for (const m of existing) {
                const isNameMemory: boolean = m.source === 'manual' &&
                    (m.predicate === '称呼' || m.predicate === '自称') &&
                    (m.subject === '用户' || m.subject === '助手');
                if (isNameMemory && m.id) {
                    await this.memoryService.deleteMemory(m.id);
                }
            }
            await this.memoryService.addManual('profile', '用户', '称呼', my, 'AI 助手称呼我为「' + my + '」');
            await this.memoryService.addManual('profile', '助手', '自称', ai, '这个 AI 助手自称「' + ai + '」');
            this.toast('已写入「我的记忆」');
        }
        catch (e) {
            this.toast('写入失败：' + (e as Error).message);
        }
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 顶部对齐：Stack 默认居中会让白色卡片浮在页面中间，上下留白过大
            Stack.create({ alignContent: Alignment.Top });
            // 顶部对齐：Stack 默认居中会让白色卡片浮在页面中间，上下留白过大
            Stack.width('100%');
            // 顶部对齐：Stack 默认居中会让白色卡片浮在页面中间，上下留白过大
            Stack.height('100%');
        }, Stack);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding({ left: 16, right: 16, top: 4, bottom: 16 });
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 0 });
            Column.width('100%');
            Column.padding({ top: 4, bottom: 6 });
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new AvatarSettingRow(this, {
                        path: this.mine, kind: 'mine', title: '我的头像', hint: '右侧消息旁',
                        initial: '我',
                        onImport: (kind: 'mine' | 'ai'): void => { this.importAvatar(kind); },
                        onReset: (kind: 'mine' | 'ai'): void => { this.resetAvatar(kind); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AvatarSettingsView.ets", line: 230, col: 11 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            path: this.mine,
                            kind: 'mine',
                            title: '我的头像',
                            hint: '右侧消息旁',
                            initial: '我',
                            onImport: (kind: 'mine' | 'ai'): void => { this.importAvatar(kind); },
                            onReset: (kind: 'mine' | 'ai'): void => { this.resetAvatar(kind); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        path: this.mine, kind: 'mine', title: '我的头像', hint: '右侧消息旁',
                        initial: '我'
                    });
                }
            }, { name: "AvatarSettingRow" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color('#F2F2F2');
            Divider.strokeWidth(0.5);
            Divider.margin({ left: 16, right: 16 });
        }, Divider);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new AvatarSettingRow(this, {
                        path: this.ai, kind: 'ai', title: 'AI 头像', hint: '左侧回复旁',
                        initial: this.aiInitial(),
                        onImport: (kind: 'mine' | 'ai'): void => { this.importAvatar(kind); },
                        onReset: (kind: 'mine' | 'ai'): void => { this.resetAvatar(kind); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AvatarSettingsView.ets", line: 237, col: 11 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            path: this.ai,
                            kind: 'ai',
                            title: 'AI 头像',
                            hint: '左侧回复旁',
                            initial: this.aiInitial(),
                            onImport: (kind: 'mine' | 'ai'): void => { this.importAvatar(kind); },
                            onReset: (kind: 'mine' | 'ai'): void => { this.resetAvatar(kind); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        path: this.ai, kind: 'ai', title: 'AI 头像', hint: '左侧回复旁',
                        initial: this.aiInitial()
                    });
                }
            }, { name: "AvatarSettingRow" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color('#F0F2F1');
            Divider.strokeWidth(0.5);
            Divider.margin({ left: 16, right: 16, top: 8, bottom: 6 });
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 8 });
            Row.width('100%');
            Row.padding({ left: 16, right: 16, top: 2, bottom: 4 });
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width(3);
            Column.height(15);
            Column.backgroundColor('#10B981');
            Column.borderRadius(2);
        }, Column);
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('昵称');
            Text.fontSize(uiFont(13));
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#232323');
        }, Text);
        Text.pop();
        Row.pop();
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new NicknameRow(this, {
                        label: '我的昵称', hint: 'AI 怎么称呼你', value: this.myName, placeholder: DEFAULT_MY_NAME,
                        count: AvatarService.charCount(this.myName),
                        onChanged: (v: string): void => { this.changeName('mine', v); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AvatarSettingsView.ets", line: 253, col: 11 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '我的昵称',
                            hint: 'AI 怎么称呼你',
                            value: this.myName,
                            placeholder: DEFAULT_MY_NAME,
                            count: AvatarService.charCount(this.myName),
                            onChanged: (v: string): void => { this.changeName('mine', v); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '我的昵称', hint: 'AI 怎么称呼你', value: this.myName, placeholder: DEFAULT_MY_NAME,
                        count: AvatarService.charCount(this.myName)
                    });
                }
            }, { name: "NicknameRow" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color('#F2F2F2');
            Divider.strokeWidth(0.5);
            Divider.margin({ left: 16, right: 16 });
        }, Divider);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new NicknameRow(this, {
                        label: 'AI 昵称', hint: '它怎么自称', value: this.aiName, placeholder: DEFAULT_AI_NAME,
                        count: AvatarService.charCount(this.aiName),
                        onChanged: (v: string): void => { this.changeName('ai', v); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AvatarSettingsView.ets", line: 259, col: 11 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: 'AI 昵称',
                            hint: '它怎么自称',
                            value: this.aiName,
                            placeholder: DEFAULT_AI_NAME,
                            count: AvatarService.charCount(this.aiName),
                            onChanged: (v: string): void => { this.changeName('ai', v); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: 'AI 昵称', hint: '它怎么自称', value: this.aiName, placeholder: DEFAULT_AI_NAME,
                        count: AvatarService.charCount(this.aiName)
                    });
                }
            }, { name: "NicknameRow" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color('#F0F2F1');
            Divider.strokeWidth(0.5);
            Divider.margin({ left: 16, right: 16, top: 6, bottom: 2 });
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 写入记忆：让这两个称呼进「我的记忆」，用户自己看得见、改得动，也会随快照备份
            Row.create({ space: 8 });
            // 写入记忆：让这两个称呼进「我的记忆」，用户自己看得见、改得动，也会随快照备份
            Row.width('100%');
            // 写入记忆：让这两个称呼进「我的记忆」，用户自己看得见、改得动，也会随快照备份
            Row.height(48);
            // 写入记忆：让这两个称呼进「我的记忆」，用户自己看得见、改得动，也会随快照备份
            Row.padding({ left: 16, right: 16 });
            // 写入记忆：让这两个称呼进「我的记忆」，用户自己看得见、改得动，也会随快照备份
            Row.alignItems(VerticalAlign.Center);
            // 写入记忆：让这两个称呼进「我的记忆」，用户自己看得见、改得动，也会随快照备份
            Row.onClick((): void => { this.writeNamesToMemory(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('写入记忆');
            Text.fontSize(uiFont(13));
            Text.fontColor('#059669');
            Text.fontWeight(FontWeight.Medium);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('存进「我的记忆」');
            Text.fontSize(uiFont(11));
            Text.fontColor('#8C8C8C');
        }, Text);
        Text.pop();
        // 写入记忆：让这两个称呼进「我的记忆」，用户自己看得见、改得动，也会随快照备份
        Row.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 页脚与卡片左边缘对齐（不再额外 padding-left），行高 1.5
            Text.create('「我的昵称」是 AI 对你的称呼，「AI 昵称」是它对自己的称呼：前者用于对话里怎么叫你，' +
                '后者是对话标题栏与它自称的名字。两个称呼改完立刻对下一句对话生效；' +
                '点「写入记忆」会另存进「我的记忆」，方便你查看、修改或删除，也会随快照一起备份。\n' +
                '头像从本机图片导入，可拖动和缩放后裁剪；昵称最多 ' + NAME_MAX +
                ' 个字符，支持 emoji 与所有符号。以上内容仅保存在此设备。');
            // 页脚与卡片左边缘对齐（不再额外 padding-left），行高 1.5
            Text.fontSize(uiFont(12));
            // 页脚与卡片左边缘对齐（不再额外 padding-left），行高 1.5
            Text.fontColor('#8C8C8C');
            // 页脚与卡片左边缘对齐（不再额外 padding-left），行高 1.5
            Text.lineHeight(uiFont(18));
            // 页脚与卡片左边缘对齐（不再额外 padding-left），行高 1.5
            Text.width('100%');
            // 页脚与卡片左边缘对齐（不再额外 padding-left），行高 1.5
            Text.padding({ top: 12 });
        }, Text);
        // 页脚与卡片左边缘对齐（不再额外 padding-left），行高 1.5
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 移动/缩放裁剪页整页覆盖；取消不改动头像，完成才落库
            if (this.cropSrc.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        __Common__.create();
                        __Common__.width('100%');
                        __Common__.height('100%');
                    }, __Common__);
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new AvatarCropView(this, {
                                    src: this.cropSrc,
                                    kind: this.cropKind,
                                    onDone: (path: string): void => {
                                        if (this.cropKind === 'mine') {
                                            this.mine = path;
                                        }
                                        else {
                                            this.ai = path;
                                        }
                                        this.cropSrc = '';
                                        this.toast('头像已更新');
                                    },
                                    onCancel: (): void => {
                                        this.cropSrc = '';
                                    }
                                }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AvatarSettingsView.ets", line: 296, col: 9 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {
                                        src: this.cropSrc,
                                        kind: this.cropKind,
                                        onDone: (path: string): void => {
                                            if (this.cropKind === 'mine') {
                                                this.mine = path;
                                            }
                                            else {
                                                this.ai = path;
                                            }
                                            this.cropSrc = '';
                                            this.toast('头像已更新');
                                        },
                                        onCancel: (): void => {
                                            this.cropSrc = '';
                                        }
                                    };
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {
                                    src: this.cropSrc,
                                    kind: this.cropKind
                                });
                            }
                        }, { name: "AvatarCropView" });
                    }
                    __Common__.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        // 顶部对齐：Stack 默认居中会让白色卡片浮在页面中间，上下留白过大
        Stack.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
