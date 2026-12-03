if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface ProviderSettingsView_Params {
    providers?: Provider[];
    showDetail?: boolean;
    editingId?: number;
    name?: string;
    baseUrl?: string;
    apiKey?: string;
    selectedModel?: string;
    hint?: string;
    dao?: ProviderDao;
    /** 详情页开合上报给外层标题栏：标题随「列表 / 新增 / 编辑」切换 */
    onDetailChange?: (open: boolean, editing: boolean) => void;
}
import type { Provider } from '../model/MemoryModel';
import { ProviderDao } from "@normalized:N&&&entry/src/main/ets/data/ProviderDao&";
import { backNav } from "@normalized:N&&&entry/src/main/ets/service/BackNavService&";
export class ProviderSettingsView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__providers = new ObservedPropertyObjectPU([], this, "providers");
        this.__showDetail = new ObservedPropertySimplePU(false, this, "showDetail");
        this.__editingId = new ObservedPropertySimplePU(0, this, "editingId");
        this.__name = new ObservedPropertySimplePU('', this, "name");
        this.__baseUrl = new ObservedPropertySimplePU('', this, "baseUrl");
        this.__apiKey = new ObservedPropertySimplePU('', this, "apiKey");
        this.__selectedModel = new ObservedPropertySimplePU('', this, "selectedModel");
        this.__hint = new ObservedPropertySimplePU('', this, "hint");
        this.dao = new ProviderDao();
        this.onDetailChange = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: ProviderSettingsView_Params) {
        if (params.providers !== undefined) {
            this.providers = params.providers;
        }
        if (params.showDetail !== undefined) {
            this.showDetail = params.showDetail;
        }
        if (params.editingId !== undefined) {
            this.editingId = params.editingId;
        }
        if (params.name !== undefined) {
            this.name = params.name;
        }
        if (params.baseUrl !== undefined) {
            this.baseUrl = params.baseUrl;
        }
        if (params.apiKey !== undefined) {
            this.apiKey = params.apiKey;
        }
        if (params.selectedModel !== undefined) {
            this.selectedModel = params.selectedModel;
        }
        if (params.hint !== undefined) {
            this.hint = params.hint;
        }
        if (params.dao !== undefined) {
            this.dao = params.dao;
        }
        if (params.onDetailChange !== undefined) {
            this.onDetailChange = params.onDetailChange;
        }
    }
    updateStateVars(params: ProviderSettingsView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__providers.purgeDependencyOnElmtId(rmElmtId);
        this.__showDetail.purgeDependencyOnElmtId(rmElmtId);
        this.__editingId.purgeDependencyOnElmtId(rmElmtId);
        this.__name.purgeDependencyOnElmtId(rmElmtId);
        this.__baseUrl.purgeDependencyOnElmtId(rmElmtId);
        this.__apiKey.purgeDependencyOnElmtId(rmElmtId);
        this.__selectedModel.purgeDependencyOnElmtId(rmElmtId);
        this.__hint.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__providers.aboutToBeDeleted();
        this.__showDetail.aboutToBeDeleted();
        this.__editingId.aboutToBeDeleted();
        this.__name.aboutToBeDeleted();
        this.__baseUrl.aboutToBeDeleted();
        this.__apiKey.aboutToBeDeleted();
        this.__selectedModel.aboutToBeDeleted();
        this.__hint.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __providers: ObservedPropertyObjectPU<Provider[]>;
    get providers() {
        return this.__providers.get();
    }
    set providers(newValue: Provider[]) {
        this.__providers.set(newValue);
    }
    private __showDetail: ObservedPropertySimplePU<boolean>;
    get showDetail() {
        return this.__showDetail.get();
    }
    set showDetail(newValue: boolean) {
        this.__showDetail.set(newValue);
    }
    private __editingId: ObservedPropertySimplePU<number>; // 0 = 新增，>0 = 编辑
    get editingId() {
        return this.__editingId.get();
    }
    set editingId(newValue: number) {
        this.__editingId.set(newValue);
    }
    private __name: ObservedPropertySimplePU<string>;
    get name() {
        return this.__name.get();
    }
    set name(newValue: string) {
        this.__name.set(newValue);
    }
    private __baseUrl: ObservedPropertySimplePU<string>;
    get baseUrl() {
        return this.__baseUrl.get();
    }
    set baseUrl(newValue: string) {
        this.__baseUrl.set(newValue);
    }
    private __apiKey: ObservedPropertySimplePU<string>;
    get apiKey() {
        return this.__apiKey.get();
    }
    set apiKey(newValue: string) {
        this.__apiKey.set(newValue);
    }
    private __selectedModel: ObservedPropertySimplePU<string>;
    get selectedModel() {
        return this.__selectedModel.get();
    }
    set selectedModel(newValue: string) {
        this.__selectedModel.set(newValue);
    }
    private __hint: ObservedPropertySimplePU<string>;
    get hint() {
        return this.__hint.get();
    }
    set hint(newValue: string) {
        this.__hint.set(newValue);
    }
    private dao: ProviderDao;
    /** 详情页开合上报给外层标题栏：标题随「列表 / 新增 / 编辑」切换 */
    private onDetailChange: (open: boolean, editing: boolean) => void;
    aboutToAppear(): void {
        this.refresh();
        // 服务商详情子页：返回键先关详情
        backNav.register('providerDetail', (): boolean => {
            if (this.showDetail) {
                this.setDetail(false, false);
                return true;
            }
            return false;
        });
    }
    aboutToDisappear(): void {
        backNav.unregister('providerDetail');
    }
    private setDetail(open: boolean, editing: boolean): void {
        this.showDetail = open;
        this.onDetailChange(open, editing);
    }
    private async refresh(): Promise<void> {
        await this.dao.ensureSeed();
        this.providers = await this.dao.listAll();
    }
    private openAdd(): void {
        this.editingId = 0;
        this.name = '';
        this.baseUrl = '';
        this.apiKey = '';
        this.selectedModel = '';
        this.hint = '';
        this.setDetail(true, false);
    }
    private openEdit(p: Provider): void {
        this.editingId = p.id ?? 0;
        this.name = p.name;
        this.baseUrl = p.baseUrl;
        this.apiKey = p.apiKey;
        this.selectedModel = p.selectedModel;
        this.hint = '';
        this.setDetail(true, true);
    }
    private async save(): Promise<void> {
        const n: string = this.name.trim();
        const url: string = this.baseUrl.trim();
        const key: string = this.apiKey.trim();
        const model: string = this.selectedModel.trim();
        if (n.length === 0 || url.length === 0 || key.length === 0 || model.length === 0) {
            this.hint = '名称、地址、Key、模型名都不能为空';
            return;
        }
        const active: Provider | undefined = await this.dao.getEnabled();
        // 第一个服务商自动启用；编辑当前启用的服务商时保持启用
        const shouldEnable: boolean = active === undefined ||
            (active !== undefined && active.id === this.editingId);
        const item: Provider = {
            name: n,
            baseUrl: url,
            apiKey: key,
            selectedModel: model,
            isEnabled: shouldEnable
        };
        if (this.editingId > 0) {
            item.id = this.editingId;
            await this.dao.update(item);
        }
        else {
            await this.dao.insert(item);
        }
        this.setDetail(false, false);
        await this.refresh();
        this.getUIContext().getPromptAction().showToast({ message: '已保存' });
    }
    private async toggle(p: Provider, on: boolean): Promise<void> {
        if (p.id !== undefined) {
            await this.dao.setEnabled(p.id, on);
            await this.refresh();
        }
    }
    private async remove(p: Provider): Promise<void> {
        if (p.id !== undefined) {
            await this.dao.remove(p.id);
            await this.refresh();
            this.getUIContext().getPromptAction().showToast({ message: '已删除服务商' });
        }
    }
    chip(text: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(text);
            Text.fontSize(11);
            Text.fontColor('#059669');
            Text.padding({ left: 10, right: 10, top: 4, bottom: 4 });
            Text.backgroundColor('#ECFDF5');
            Text.borderRadius(12);
        }, Text);
        Text.pop();
    }
    providerCard(p: Provider, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 12 });
            Row.width('100%');
            Row.padding(14);
            Row.backgroundColor('#FFFFFF');
            Row.borderRadius(16);
            Row.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(p.name.length > 0 ? p.name.substring(0, 1).toUpperCase() : '?');
            Text.fontSize(18);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor('#059669');
            Text.width(42);
            Text.height(42);
            Text.textAlign(TextAlign.Center);
            Text.backgroundColor('#ECFDF5');
            Text.borderRadius(21);
            Text.onClick((): void => { this.openEdit(p); });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 6 });
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
            Column.onClick((): void => { this.openEdit(p); });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(p.name);
            Text.fontSize(15);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#232323');
        }, Text);
        Text.pop();
        this.chip.bind(this)('OpenAI Chat 协议');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(p.selectedModel);
            Text.fontSize(11);
            Text.fontColor('#8C8C8C');
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 8 });
            Column.justifyContent(FlexAlign.Center);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Toggle.create({ type: ToggleType.Switch, isOn: p.isEnabled });
            Toggle.selectedColor('#10B981');
            Toggle.onChange((v: boolean): void => { this.toggle(p, v); });
        }, Toggle);
        Toggle.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('删除');
            Text.fontSize(11);
            Text.fontColor('#C0584A');
            Text.onClick((): void => { this.remove(p); });
        }, Text);
        Text.pop();
        Column.pop();
        Row.pop();
    }
    listPage(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 卡片间距 12 与其它设置子页一致（原来是 14，比全站松一档）
            Column.create({ space: 12 });
            // 卡片间距 12 与其它设置子页一致（原来是 14，比全站松一档）
            Column.width('100%');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const p = _item;
                this.providerCard.bind(this)(p);
            };
            this.forEachUpdateFunction(elmtId, this.providers, forEachItemGenFunction, (p: Provider, index: number) => String(p.id ?? index) + '_' + p.isEnabled + '_' + p.name + '_' + p.selectedModel + '_' + p.baseUrl, true, true);
        }, ForEach);
        ForEach.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.height(48);
            Row.justifyContent(FlexAlign.Center);
            Row.backgroundColor('#FFFFFF');
            Row.borderRadius(16);
            Row.border({ width: 1, style: BorderStyle.Dashed, color: '#A7E8C9' });
            Row.onClick((): void => { this.openAdd(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('+ 添加自定义服务商');
            Text.fontSize(14);
            Text.fontColor('#10B981');
            Text.fontWeight(FontWeight.Medium);
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('同一时间只有一个服务商生效；密钥仅保存在本机。');
            Text.fontSize(11);
            Text.fontColor('#B3B3B3');
            Text.width('100%');
            Text.textAlign(TextAlign.Center);
        }, Text);
        Text.pop();
        // 卡片间距 12 与其它设置子页一致（原来是 14，比全站松一档）
        Column.pop();
    }
    detailPage(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 12 });
            Column.width('100%');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 标题栏统一由外层提供（‹ 返回 + 编辑/添加服务商），这里不再叠第二层返回箭头：
            // 旧版「‹ 服务商管理 / ‹ 编辑服务商」两级标题压在一起，既占高度信息也重复。
            Text.create(this.editingId > 0
                ? '改完点保存即刻生效。密钥只存在本机，不会上传到别处。'
                : '填好名称、接口地址和 Key 就能开始对话。密钥只存在本机，不会上传到别处。');
            // 标题栏统一由外层提供（‹ 返回 + 编辑/添加服务商），这里不再叠第二层返回箭头：
            // 旧版「‹ 服务商管理 / ‹ 编辑服务商」两级标题压在一起，既占高度信息也重复。
            Text.fontSize(12);
            // 标题栏统一由外层提供（‹ 返回 + 编辑/添加服务商），这里不再叠第二层返回箭头：
            // 旧版「‹ 服务商管理 / ‹ 编辑服务商」两级标题压在一起，既占高度信息也重复。
            Text.fontColor('#8C8C8C');
            // 标题栏统一由外层提供（‹ 返回 + 编辑/添加服务商），这里不再叠第二层返回箭头：
            // 旧版「‹ 服务商管理 / ‹ 编辑服务商」两级标题压在一起，既占高度信息也重复。
            Text.lineHeight(18);
            // 标题栏统一由外层提供（‹ 返回 + 编辑/添加服务商），这里不再叠第二层返回箭头：
            // 旧版「‹ 服务商管理 / ‹ 编辑服务商」两级标题压在一起，既占高度信息也重复。
            Text.width('100%');
        }, Text);
        // 标题栏统一由外层提供（‹ 返回 + 编辑/添加服务商），这里不再叠第二层返回箭头：
        // 旧版「‹ 服务商管理 / ‹ 编辑服务商」两级标题压在一起，既占高度信息也重复。
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 14 });
            Column.width('100%');
            Column.padding(16);
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 6 });
            Column.width('100%');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('服务商名称');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.name, placeholder: '如 DeepSeek' });
            TextInput.height(40);
            TextInput.fontSize(13);
            TextInput.backgroundColor('#FFFFFF');
            TextInput.borderRadius(10);
            TextInput.border({ width: 1, color: '#E5E5E5' });
            TextInput.padding({ left: 12, right: 12 });
            TextInput.onChange((v: string): void => { this.name = v; });
        }, TextInput);
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 6 });
            Column.width('100%');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('基础地址 baseUrl');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.baseUrl, placeholder: 'https://api.deepseek.com' });
            TextInput.height(40);
            TextInput.fontSize(13);
            TextInput.backgroundColor('#FFFFFF');
            TextInput.borderRadius(10);
            TextInput.border({ width: 1, color: '#E5E5E5' });
            TextInput.padding({ left: 12, right: 12 });
            TextInput.onChange((v: string): void => { this.baseUrl = v; });
        }, TextInput);
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 6 });
            Column.width('100%');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('API Key');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.apiKey, placeholder: 'sk-...' });
            TextInput.type(InputType.Password);
            TextInput.height(40);
            TextInput.fontSize(13);
            TextInput.backgroundColor('#FFFFFF');
            TextInput.borderRadius(10);
            TextInput.border({ width: 1, color: '#E5E5E5' });
            TextInput.padding({ left: 12, right: 12 });
            TextInput.onChange((v: string): void => { this.apiKey = v; });
        }, TextInput);
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 6 });
            Column.width('100%');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('模型名');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.selectedModel, placeholder: 'deepseek-chat' });
            TextInput.height(40);
            TextInput.fontSize(13);
            TextInput.backgroundColor('#FFFFFF');
            TextInput.borderRadius(10);
            TextInput.border({ width: 1, color: '#E5E5E5' });
            TextInput.padding({ left: 12, right: 12 });
            TextInput.onChange((v: string): void => { this.selectedModel = v; });
        }, TextInput);
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.hint.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.hint);
                        Text.fontSize(12);
                        Text.fontColor('#C0584A');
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
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('保存');
            Button.width('100%');
            Button.height(38);
            Button.backgroundColor('#10B981');
            Button.borderRadius(19);
            Button.margin({ top: 4 });
            Button.onClick((): void => { this.save(); });
        }, Button);
        Button.pop();
        Column.pop();
        Column.pop();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.showDetail) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.detailPage.bind(this)();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                    this.listPage.bind(this)();
                });
            }
        }, If);
        If.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
