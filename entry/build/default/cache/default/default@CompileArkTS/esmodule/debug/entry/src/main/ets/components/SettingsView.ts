if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface SettingsView_Params {
    interfaceFont?: string;
    panel?: string;
    hint?: string;
    memories?: MemoryItem[];
    newContent?: string;
    editId?: number;
    editContent?: string;
    editLabel?: string;
    headerTop?: number;
    appearance?: AppearanceConfig;
    appearanceVersion?: number;
    memoryVersion?: number;
    settingsEnter?: number;
    externalPanel?: string;
    versionName?: string;
    providerDetailOpen?: boolean;
    providerEditing?: boolean;
    licenseFrom?: string;
    memoryService?: MemoryService;
    clearDialog?: CustomDialogController;
}
interface SettingRow_Params {
    icon?: string;
    title?: string;
    subtitle?: string;
    onTap?: () => void;
}
import bundleManager from "@ohos:bundle.bundleManager";
import { MemoryService, MEMORY_CONTENT_MAX } from "@normalized:N&&&entry/src/main/ets/service/MemoryService&";
import type { MemoryItem } from '../model/MemoryModel';
import { WebDavView } from "@normalized:N&&&entry/src/main/ets/components/WebDavView&";
import { ProviderSettingsView } from "@normalized:N&&&entry/src/main/ets/components/ProviderSettingsView&";
import { AppearanceSettingsView } from "@normalized:N&&&entry/src/main/ets/components/AppearanceSettingsView&";
import { AvatarSettingsView } from "@normalized:N&&&entry/src/main/ets/components/AvatarSettingsView&";
import { VoiceSettingsView } from "@normalized:N&&&entry/src/main/ets/components/VoiceSettingsView&";
import { CommandHelpView } from "@normalized:N&&&entry/src/main/ets/components/CommandHelpView&";
import { ChatParamSettingsView } from "@normalized:N&&&entry/src/main/ets/components/ChatParamSettingsView&";
import { LicenseView } from "@normalized:N&&&entry/src/main/ets/components/LicenseView&";
import { AboutView } from "@normalized:N&&&entry/src/main/ets/components/AboutView&";
import { AppDialog } from "@normalized:N&&&entry/src/main/ets/components/AppDialog&";
import { LineIcon } from "@normalized:N&&&entry/src/main/ets/components/LineIcon&";
import { backNav } from "@normalized:N&&&entry/src/main/ets/service/BackNavService&";
import { AppearanceService, uiFont } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
import type { AppearanceConfig } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
import { Events } from "@normalized:N&&&entry/src/main/ets/common/Events&";
class SettingRow extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__icon = new SynchedPropertySimpleOneWayPU(params.icon, this, "icon");
        this.__title = new SynchedPropertySimpleOneWayPU(params.title, this, "title");
        this.__subtitle = new SynchedPropertySimpleOneWayPU(params.subtitle, this, "subtitle");
        this.onTap = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: SettingRow_Params) {
        if (params.icon === undefined) {
            this.__icon.set('link');
        }
        if (params.title === undefined) {
            this.__title.set('');
        }
        if (params.subtitle === undefined) {
            this.__subtitle.set('');
        }
        if (params.onTap !== undefined) {
            this.onTap = params.onTap;
        }
    }
    updateStateVars(params: SettingRow_Params) {
        this.__icon.reset(params.icon);
        this.__title.reset(params.title);
        this.__subtitle.reset(params.subtitle);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__icon.purgeDependencyOnElmtId(rmElmtId);
        this.__title.purgeDependencyOnElmtId(rmElmtId);
        this.__subtitle.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__icon.aboutToBeDeleted();
        this.__title.aboutToBeDeleted();
        this.__subtitle.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __icon: SynchedPropertySimpleOneWayPU<string>;
    get icon() {
        return this.__icon.get();
    }
    set icon(newValue: string) {
        this.__icon.set(newValue);
    }
    private __title: SynchedPropertySimpleOneWayPU<string>;
    get title() {
        return this.__title.get();
    }
    set title(newValue: string) {
        this.__title.set(newValue);
    }
    private __subtitle: SynchedPropertySimpleOneWayPU<string>;
    get subtitle() {
        return this.__subtitle.get();
    }
    set subtitle(newValue: string) {
        this.__subtitle.set(newValue);
    }
    private onTap: () => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 12 });
            Row.width('100%');
            Row.padding({ left: 14, right: 14, top: 10, bottom: 10 });
            Row.alignItems(VerticalAlign.Center);
            Row.accessibilityGroup(true);
            Row.accessibilityRole(AccessibilityRoleType.BUTTON);
            Row.accessibilityLevel('yes');
            Row.accessibilityText(this.title + (this.subtitle.length > 0 ? '，' + this.subtitle : ''));
            Row.onClick((): void => { this.onTap(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(36);
            Row.height(36);
            Row.borderRadius(11);
            Row.justifyContent(FlexAlign.Center);
            Row.backgroundColor('#ECFDF5');
            Row.accessibilityLevel('no');
        }, Row);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new 
                    // 统一线性图标：实心版（ic_*_fill）在真机上 colorFilter 不生效，会渲染成纯黑块，
                    // 与「外观设置 / 关于」的绿色线性图标并排时割裂。所有入口一律走线性版。
                    LineIcon(this, {
                        name: this.icon,
                        color: '#059669',
                        iconSize: 19,
                        filled: false
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 32, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            name: this.icon,
                            color: '#059669',
                            iconSize: 19,
                            filled: false
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        name: this.icon,
                        color: '#059669',
                        iconSize: 19,
                        filled: false
                    });
                }
            }, { name: "LineIcon" });
        }
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 3 });
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
            Column.accessibilityRole(AccessibilityRoleType.TEXT);
            Column.accessibilityLevel('no');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.title);
            Text.fontSize(uiFont(15));
            Text.fontWeight(FontWeight.Medium);
            Text.lineHeight(uiFont(21));
            Text.fontColor('#232323');
            Text.accessibilityRole(AccessibilityRoleType.TEXT);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 副标题一律单行：折成两行会把右侧箭头顶到整块的垂直中点，
            // 与标题不在同一视线上，看起来就是「箭头没对齐」。
            // 文案本身也控制在 ~10 字内（见各调用点），maxLines 只是兜底。
            Text.create(this.subtitle);
            // 副标题一律单行：折成两行会把右侧箭头顶到整块的垂直中点，
            // 与标题不在同一视线上，看起来就是「箭头没对齐」。
            // 文案本身也控制在 ~10 字内（见各调用点），maxLines 只是兜底。
            Text.fontSize(uiFont(12));
            // 副标题一律单行：折成两行会把右侧箭头顶到整块的垂直中点，
            // 与标题不在同一视线上，看起来就是「箭头没对齐」。
            // 文案本身也控制在 ~10 字内（见各调用点），maxLines 只是兜底。
            Text.fontColor('#8C8C8C');
            // 副标题一律单行：折成两行会把右侧箭头顶到整块的垂直中点，
            // 与标题不在同一视线上，看起来就是「箭头没对齐」。
            // 文案本身也控制在 ~10 字内（见各调用点），maxLines 只是兜底。
            Text.lineHeight(uiFont(18));
            // 副标题一律单行：折成两行会把右侧箭头顶到整块的垂直中点，
            // 与标题不在同一视线上，看起来就是「箭头没对齐」。
            // 文案本身也控制在 ~10 字内（见各调用点），maxLines 只是兜底。
            Text.maxLines(1);
            // 副标题一律单行：折成两行会把右侧箭头顶到整块的垂直中点，
            // 与标题不在同一视线上，看起来就是「箭头没对齐」。
            // 文案本身也控制在 ~10 字内（见各调用点），maxLines 只是兜底。
            Text.textOverflow({ overflow: TextOverflow.Ellipsis });
            // 副标题一律单行：折成两行会把右侧箭头顶到整块的垂直中点，
            // 与标题不在同一视线上，看起来就是「箭头没对齐」。
            // 文案本身也控制在 ~10 字内（见各调用点），maxLines 只是兜底。
            Text.accessibilityRole(AccessibilityRoleType.TEXT);
        }, Text);
        // 副标题一律单行：折成两行会把右侧箭头顶到整块的垂直中点，
        // 与标题不在同一视线上，看起来就是「箭头没对齐」。
        // 文案本身也控制在 ~10 字内（见各调用点），maxLines 只是兜底。
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('›');
            Text.fontSize(uiFont(20));
            Text.fontColor('#C9C9C9');
            Text.accessibilityRole(AccessibilityRoleType.TEXT);
            Text.accessibilityLevel('no');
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
export class SettingsView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__interfaceFont = this.createStorageLink('interfaceFont', '', "interfaceFont");
        this.__panel = new ObservedPropertySimplePU('', this, "panel");
        this.__hint = new ObservedPropertySimplePU('', this, "hint");
        this.__memories = new ObservedPropertyObjectPU([], this, "memories");
        this.__newContent = new ObservedPropertySimplePU('', this, "newContent");
        this.__editId = new ObservedPropertySimplePU(0, this, "editId");
        this.__editContent = new ObservedPropertySimplePU('', this, "editContent");
        this.__editLabel = new ObservedPropertySimplePU('', this, "editLabel");
        this.__headerTop = new ObservedPropertySimplePU(0, this, "headerTop");
        this.__appearance = new ObservedPropertyObjectPU({
            displayMode: 'system', interfaceFont: '', listView: 'card', immersiveStatus: false,
            bodyFont: '', bodyFontSize: 15, lineHeight: 1.6, paragraphSpacing: 10, bodyWidth: 75
        }, this, "appearance");
        this.__appearanceVersion = this.createStorageLink(AppearanceService.VERSION_KEY, 0, "appearanceVersion");
        this.__memoryVersion = this.createStorageLink(Events.MEMORY_CHANGED, 0, "memoryVersion");
        this.__settingsEnter = this.createStorageLink('settingsEnter', 0, "settingsEnter");
        this.__externalPanel = this.createStorageLink('settingsPanel', '', "externalPanel");
        this.__versionName = new ObservedPropertySimplePU('', this, "versionName");
        this.__providerDetailOpen = new ObservedPropertySimplePU(false, this, "providerDetailOpen");
        this.__providerEditing = new ObservedPropertySimplePU(false, this, "providerEditing");
        this.__licenseFrom = new ObservedPropertySimplePU('', this, "licenseFrom");
        this.memoryService = new MemoryService();
        this.clearDialog = new CustomDialogController({
            builder: () => {
                let jsDialog = new AppDialog(this, {
                    title: '清空全部记忆',
                    message: '将删除全部记忆和对话记录，便签会保留。此操作不可恢复，确认清空吗？',
                    confirmText: '确认清空',
                    danger: true,
                    onConfirm: (): void => { this.clearAll(); }
                }, undefined, -1, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 261, col: 14 });
                jsDialog.setController(this.clearDialog);
                ViewPU.create(jsDialog);
                let paramsLambda = () => {
                    return {
                        title: '清空全部记忆',
                        message: '将删除全部记忆和对话记录，便签会保留。此操作不可恢复，确认清空吗？',
                        confirmText: '确认清空',
                        danger: true,
                        onConfirm: (): void => { this.clearAll(); }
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
        this.declareWatch("settingsEnter", this.onMemoryChanged);
        this.declareWatch("externalPanel", this.onExternalPanel);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: SettingsView_Params) {
        if (params.panel !== undefined) {
            this.panel = params.panel;
        }
        if (params.hint !== undefined) {
            this.hint = params.hint;
        }
        if (params.memories !== undefined) {
            this.memories = params.memories;
        }
        if (params.newContent !== undefined) {
            this.newContent = params.newContent;
        }
        if (params.editId !== undefined) {
            this.editId = params.editId;
        }
        if (params.editContent !== undefined) {
            this.editContent = params.editContent;
        }
        if (params.editLabel !== undefined) {
            this.editLabel = params.editLabel;
        }
        if (params.headerTop !== undefined) {
            this.headerTop = params.headerTop;
        }
        if (params.appearance !== undefined) {
            this.appearance = params.appearance;
        }
        if (params.versionName !== undefined) {
            this.versionName = params.versionName;
        }
        if (params.providerDetailOpen !== undefined) {
            this.providerDetailOpen = params.providerDetailOpen;
        }
        if (params.providerEditing !== undefined) {
            this.providerEditing = params.providerEditing;
        }
        if (params.licenseFrom !== undefined) {
            this.licenseFrom = params.licenseFrom;
        }
        if (params.memoryService !== undefined) {
            this.memoryService = params.memoryService;
        }
        if (params.clearDialog !== undefined) {
            this.clearDialog = params.clearDialog;
        }
    }
    updateStateVars(params: SettingsView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__interfaceFont.purgeDependencyOnElmtId(rmElmtId);
        this.__panel.purgeDependencyOnElmtId(rmElmtId);
        this.__hint.purgeDependencyOnElmtId(rmElmtId);
        this.__memories.purgeDependencyOnElmtId(rmElmtId);
        this.__newContent.purgeDependencyOnElmtId(rmElmtId);
        this.__editId.purgeDependencyOnElmtId(rmElmtId);
        this.__editContent.purgeDependencyOnElmtId(rmElmtId);
        this.__editLabel.purgeDependencyOnElmtId(rmElmtId);
        this.__headerTop.purgeDependencyOnElmtId(rmElmtId);
        this.__appearance.purgeDependencyOnElmtId(rmElmtId);
        this.__appearanceVersion.purgeDependencyOnElmtId(rmElmtId);
        this.__memoryVersion.purgeDependencyOnElmtId(rmElmtId);
        this.__settingsEnter.purgeDependencyOnElmtId(rmElmtId);
        this.__externalPanel.purgeDependencyOnElmtId(rmElmtId);
        this.__versionName.purgeDependencyOnElmtId(rmElmtId);
        this.__providerDetailOpen.purgeDependencyOnElmtId(rmElmtId);
        this.__providerEditing.purgeDependencyOnElmtId(rmElmtId);
        this.__licenseFrom.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__interfaceFont.aboutToBeDeleted();
        this.__panel.aboutToBeDeleted();
        this.__hint.aboutToBeDeleted();
        this.__memories.aboutToBeDeleted();
        this.__newContent.aboutToBeDeleted();
        this.__editId.aboutToBeDeleted();
        this.__editContent.aboutToBeDeleted();
        this.__editLabel.aboutToBeDeleted();
        this.__headerTop.aboutToBeDeleted();
        this.__appearance.aboutToBeDeleted();
        this.__appearanceVersion.aboutToBeDeleted();
        this.__memoryVersion.aboutToBeDeleted();
        this.__settingsEnter.aboutToBeDeleted();
        this.__externalPanel.aboutToBeDeleted();
        this.__versionName.aboutToBeDeleted();
        this.__providerDetailOpen.aboutToBeDeleted();
        this.__providerEditing.aboutToBeDeleted();
        this.__licenseFrom.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __interfaceFont: ObservedPropertyAbstractPU<string>;
    get interfaceFont() {
        return this.__interfaceFont.get();
    }
    set interfaceFont(newValue: string) {
        this.__interfaceFont.set(newValue);
    }
    private __panel: ObservedPropertySimplePU<string>;
    get panel() {
        return this.__panel.get();
    }
    set panel(newValue: string) {
        this.__panel.set(newValue);
    }
    private __hint: ObservedPropertySimplePU<string>;
    get hint() {
        return this.__hint.get();
    }
    set hint(newValue: string) {
        this.__hint.set(newValue);
    }
    private __memories: ObservedPropertyObjectPU<MemoryItem[]>;
    get memories() {
        return this.__memories.get();
    }
    set memories(newValue: MemoryItem[]) {
        this.__memories.set(newValue);
    }
    private __newContent: ObservedPropertySimplePU<string>;
    get newContent() {
        return this.__newContent.get();
    }
    set newContent(newValue: string) {
        this.__newContent.set(newValue);
    }
    /** 正在编辑的记忆 id / 全文 / 类型标签（编辑子页用） */
    private __editId: ObservedPropertySimplePU<number>;
    get editId() {
        return this.__editId.get();
    }
    set editId(newValue: number) {
        this.__editId.set(newValue);
    }
    private __editContent: ObservedPropertySimplePU<string>;
    get editContent() {
        return this.__editContent.get();
    }
    set editContent(newValue: string) {
        this.__editContent.set(newValue);
    }
    private __editLabel: ObservedPropertySimplePU<string>;
    get editLabel() {
        return this.__editLabel.get();
    }
    set editLabel(newValue: string) {
        this.__editLabel.set(newValue);
    }
    /** 沉浸式状态栏开启时，标题栏自己补一段状态栏高度，避免和状态栏重叠 */
    private __headerTop: ObservedPropertySimplePU<number>;
    get headerTop() {
        return this.__headerTop.get();
    }
    set headerTop(newValue: number) {
        this.__headerTop.set(newValue);
    }
    /** 对话排版（字号 / 行距 / 字体）：我的记忆正文与编辑框都按这套渲染 */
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
    /** 记忆表任何写操作都会广播：对话里「记住…」后回到这里能立刻看到新记忆 */
    private __memoryVersion: ObservedPropertyAbstractPU<number>;
    get memoryVersion() {
        return this.__memoryVersion.get();
    }
    set memoryVersion(newValue: number) {
        this.__memoryVersion.set(newValue);
    }
    /** 每次切到「我的」Tab 都会自增，保证记忆条数与列表是最新的 */
    private __settingsEnter: ObservedPropertyAbstractPU<number>;
    get settingsEnter() {
        return this.__settingsEnter.get();
    }
    set settingsEnter(newValue: number) {
        this.__settingsEnter.set(newValue);
    }
    /** 其它页面（如对话空态）要求直接打开某个设置子页：写进来、这里消费掉 */
    private __externalPanel: ObservedPropertyAbstractPU<string>;
    get externalPanel() {
        return this.__externalPanel.get();
    }
    set externalPanel(newValue: string) {
        this.__externalPanel.set(newValue);
    }
    /** 当前包版本号，取自 package 里的 versionName（关于页展示） */
    private __versionName: ObservedPropertySimplePU<string>;
    get versionName() {
        return this.__versionName.get();
    }
    set versionName(newValue: string) {
        this.__versionName.set(newValue);
    }
    /** 服务商面板当前是否停在详情页 / 是编辑还是新增（由子组件回调，用于标题栏文案） */
    private __providerDetailOpen: ObservedPropertySimplePU<boolean>;
    get providerDetailOpen() {
        return this.__providerDetailOpen.get();
    }
    set providerDetailOpen(newValue: boolean) {
        this.__providerDetailOpen.set(newValue);
    }
    private __providerEditing: ObservedPropertySimplePU<boolean>;
    get providerEditing() {
        return this.__providerEditing.get();
    }
    set providerEditing(newValue: boolean) {
        this.__providerEditing.set(newValue);
    }
    /** 从「关于」进的开源许可，返回时应该退回「关于」而不是设置首页 */
    private __licenseFrom: ObservedPropertySimplePU<string>;
    get licenseFrom() {
        return this.__licenseFrom.get();
    }
    set licenseFrom(newValue: string) {
        this.__licenseFrom.set(newValue);
    }
    private memoryService: MemoryService;
    reloadHeaderTop(): void {
        AppearanceService.applyHeaderTop((top: number, c: AppearanceConfig): void => {
            this.headerTop = top;
            this.appearance = c;
        });
    }
    aboutToAppear(): void {
        this.refresh();
        this.reloadHeaderTop();
        this.loadVersion();
        // 返回层级：服务商详情(委托子页) → 面板 → 主页
        backNav.register('settings', (): boolean => {
            if (this.panel === 'providers') {
                // 先让服务商子页弹掉「详情」，返回 false 时才关掉整个面板
                if (backNav.popFor('providerDetail')) {
                    return true;
                }
            }
            if (this.panel === 'add') {
                this.panel = 'memory';
                return true;
            }
            if (this.panel === 'memoryEdit') {
                this.panel = 'memory';
                return true;
            }
            if (this.panel === 'license') {
                // 许可页可能是从「关于」进来的，按来源退回
                this.panel = this.licenseFrom;
                return true;
            }
            if (this.panel.length > 0) {
                this.panel = '';
                return true;
            }
            return false;
        });
    }
    aboutToDisappear(): void {
        backNav.unregister('settings');
    }
    private async refresh(): Promise<void> {
        this.memories = await this.memoryService.memory.listAll(300);
    }
    /**
     * 读本包的 versionName（app.json5 里的 versionName，发版改这里即可）。
     * getBundleInfoForSelfSync 为同步接口，不占 UI 首帧，失败也不抛给界面。
     */
    private loadVersion(): void {
        try {
            const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
            this.versionName = info.versionName.length > 0 ? info.versionName : '未知';
        }
        catch (e) {
            this.versionName = '未知';
        }
    }
    /** 记忆变更事件：Tabs 切换不会触发 aboutToAppear，只能靠广播刷新 */
    onMemoryChanged(): void {
        this.refresh();
    }
    /** 消费外部（对话空态「去配置」）发来的子页请求 */
    onExternalPanel(): void {
        const target: string = this.externalPanel;
        if (target.length === 0) {
            return;
        }
        this.externalPanel = '';
        this.hint = '';
        if (target === 'memory') {
            this.refresh();
        }
        this.panel = target;
    }
    /** 子页返回：编辑类回列表，许可回来源页，其余回设置首页 */
    private goBackPanel(): void {
        if (this.panel === 'add' || this.panel === 'memoryEdit') {
            this.panel = 'memory';
            return;
        }
        if (this.panel === 'license') {
            this.panel = this.licenseFrom;
            return;
        }
        // 服务商详情是面板内的二级页：标题栏的返回先关详情、退回列表，再点一次才退出面板
        if (this.panel === 'providers' && backNav.popFor('providerDetail')) {
            return;
        }
        this.panel = '';
    }
    private async addMemory(): Promise<void> {
        const text: string = this.newContent.trim();
        if (text.length === 0) {
            this.getUIContext().getPromptAction().showToast({ message: '请输入记忆内容', duration: 1200 });
            return;
        }
        try {
            // 手动添加：直接落库，不依赖大模型；"明天"等相对时间已自动换成具体日期
            await this.memoryService.addManualFromText(text);
            this.newContent = '';
            this.panel = 'memory';
            await this.refresh();
            this.getUIContext().getPromptAction().showToast({ message: '已添加记忆', duration: 1200 });
        }
        catch (e) {
            this.getUIContext().getPromptAction().showToast({ message: '添加失败：' + (e as Error).message, duration: 2000 });
        }
    }
    private async remove(id: number): Promise<void> {
        await this.memoryService.deleteMemory(id);
        await this.refresh();
    }
    /** 点记忆卡片：进编辑页看全文（列表里只显示 3 行）并可直接改 */
    private openMemoryEdit(m: MemoryItem): void {
        if (!m.id) {
            return;
        }
        this.editId = m.id;
        this.editContent = m.content;
        this.editLabel = this.labelOf(m.type);
        this.panel = 'memoryEdit';
    }
    private async saveMemoryEdit(): Promise<void> {
        try {
            await this.memoryService.updateMemory(this.editId, this.editContent);
            await this.refresh();
            this.panel = 'memory';
            this.getUIContext().getPromptAction().showToast({ message: '已保存', duration: 1200 });
        }
        catch (e) {
            this.getUIContext().getPromptAction().showToast({ message: '保存失败：' + (e as Error).message, duration: 2000 });
        }
    }
    private async deleteFromEdit(): Promise<void> {
        await this.memoryService.deleteMemory(this.editId);
        await this.refresh();
        this.panel = 'memory';
        this.getUIContext().getPromptAction().showToast({ message: '已删除', duration: 1200 });
    }
    /** 清空全部记忆：统一浅色确认弹窗（与清空对话一致） */
    private clearDialog: CustomDialogController;
    private confirmClearAll(): void {
        this.clearDialog.open();
    }
    private async clearAll(): Promise<void> {
        await this.memoryService.clearAllMemory();
        await this.refresh();
        this.getUIContext().getPromptAction().showToast({ message: '已清空', duration: 1500 });
    }
    private onRowClick(key: string): void {
        if (key === 'clear') {
            this.confirmClearAll();
            return;
        }
        this.hint = '';
        if (key === 'memory') {
            this.refresh(); // 打开时再取一次，避免事件与打开顺序造成空列表
        }
        this.licenseFrom = key === 'license' ? this.panel : '';
        this.panel = key;
    }
    private panelTitle(): string {
        if (this.panel === 'providers') {
            // 详情页是服务商面板内的二级页，标题跟着切换，避免和列表页共用「服务商管理」造成层级混乱
            if (this.providerDetailOpen) {
                return this.providerEditing ? '编辑服务商' : '添加服务商';
            }
            return '服务商管理';
        }
        if (this.panel === 'webdav') {
            return 'WebDAV 同步';
        }
        if (this.panel === 'memory') {
            return '我的记忆';
        }
        if (this.panel === 'memoryEdit') {
            return '编辑记忆';
        }
        if (this.panel === 'add') {
            return '添加记忆';
        }
        if (this.panel === 'appearance') {
            return '外观设置';
        }
        if (this.panel === 'avatars') {
            return '头像设置';
        }
        if (this.panel === 'voice') {
            return '播放音色';
        }
        if (this.panel === 'commands') {
            return '对话命令速查';
        }
        if (this.panel === 'conversation') {
            return '对话参数';
        }
        if (this.panel === 'about') {
            return '关于';
        }
        if (this.panel === 'license') {
            return '开源许可';
        }
        return '设置';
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
        return '记忆';
    }
    /**
     * 添加 / 编辑记忆：整页布局，输入框吃掉剩余高度并在框内滚动。
     * 之前嵌在外层 Scroll 里，内容一长拖动手势会被 Scroll 抢走，看不到后半段也定位不了光标。
     */
    memoryEditor(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 10 });
            Column.width('100%');
            Column.layoutWeight(1);
            Column.padding({ left: 16, right: 16, top: 8, bottom: 100 });
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.panel === 'add') {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('写一句话直接存为记忆；带时间的会自动换成具体日期');
                        Text.fontSize(uiFont(12));
                        Text.fontColor('#8C8C8C');
                        Text.width('100%');
                    }, Text);
                    Text.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create({ space: 8 });
                        Row.width('100%');
                        Row.alignItems(VerticalAlign.Center);
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('[' + this.editLabel + ']');
                        Text.fontSize(uiFont(12));
                        Text.fontColor('#059669');
                        Text.padding({ left: 8, right: 8, top: 3, bottom: 3 });
                        Text.backgroundColor('#ECFDF5');
                        Text.borderRadius(8);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('完整内容，可直接修改后保存');
                        Text.fontSize(uiFont(12));
                        Text.fontColor('#8C8C8C');
                    }, Text);
                    Text.pop();
                    Row.pop();
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextArea.create({
                text: this.panel === 'add' ? this.newContent : this.editContent,
                placeholder: '例如：明天下午3点开会，我对花生过敏'
            });
            TextArea.layoutWeight(1);
            TextArea.constraintSize({ minHeight: 160 });
            TextArea.fontSize(AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)));
            TextArea.fontFamily(AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)));
            TextArea.fontColor('#333333');
            TextArea.backgroundColor('#F7F9F8');
            TextArea.borderRadius(10);
            TextArea.border({ width: 1, color: '#E8ECE9' });
            TextArea.padding(12);
            TextArea.maxLength(MEMORY_CONTENT_MAX);
            TextArea.onChange((v: string): void => {
                if (this.panel === 'add') {
                    this.newContent = v;
                }
                else {
                    this.editContent = v;
                }
            });
        }, TextArea);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('已输入 ' + (this.panel === 'add' ? this.newContent.length : this.editContent.length) +
                ' / ' + MEMORY_CONTENT_MAX + ' 字');
            Text.fontSize(uiFont(10));
            Text.fontColor((this.panel === 'add' ? this.newContent.length : this.editContent.length) >= MEMORY_CONTENT_MAX
                ? '#C0584A' : '#B3B3B3');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('内容多可在框内上下滑动');
            Text.fontSize(uiFont(10));
            Text.fontColor('#B3B3B3');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('保存时会把「明天 / 下周三」这类相对时间换成具体日期。');
            Text.fontSize(uiFont(11));
            Text.fontColor('#B3B3B3');
            Text.lineHeight(uiFont(17));
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 10 });
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('保存');
            Button.layoutWeight(1);
            Button.height(40);
            Button.backgroundColor('#10B981');
            Button.borderRadius(20);
            Button.onClick((): void => {
                if (this.panel === 'add') {
                    this.addMemory();
                }
                else {
                    this.saveMemoryEdit();
                }
            });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.panel === 'memoryEdit') {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.height(40);
                        Row.constraintSize({ minWidth: 72 });
                        Row.padding({ left: 12, right: 12 });
                        Row.justifyContent(FlexAlign.Center);
                        Row.backgroundColor('#FBEDEB');
                        Row.borderRadius(20);
                        Row.onClick((): void => { this.deleteFromEdit(); });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('删除');
                        Text.fontSize(uiFont(13));
                        Text.fontColor('#C0584A');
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
        Column.pop();
    }
    /** 分组标题：浅灰小字 + 左侧留白，和卡片左边缘对齐 */
    groupLabel(title: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(title);
            Text.fontSize(uiFont(12));
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#8C8C8C');
            Text.letterSpacing(0.4);
            Text.width('100%');
            Text.padding({ left: 4, top: 6 });
        }, Text);
        Text.pop();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Stack.create({ alignContent: Alignment.Top });
            Stack.width('100%');
            Stack.height('100%');
        }, Stack);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 主页面
            Column.create();
            // 主页面
            Column.width('100%');
            // 主页面
            Column.height('100%');
            // 主页面
            Column.backgroundColor('#F5F7F6');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.padding({ left: 20, right: 20, top: 10 + this.headerTop, bottom: 6 });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('设置');
            Text.fontSize(uiFont(22));
            Text.fontWeight(FontWeight.Medium);
            Text.letterSpacing(0.8);
            Text.fontColor('#1A1A1A');
            Text.fontFamily(this.interfaceFont.length > 0 ? this.interfaceFont : 'HarmonyOS Sans SC');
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
            // 按功能分组：对话与模型 / 记忆与数据 / 个性化 / 危险操作。
            // 每组一个浅灰小节标题 + 一张白卡，找设置不用在一条长列表里逐行扫。
            Column.create({ space: 8 });
            // 按功能分组：对话与模型 / 记忆与数据 / 个性化 / 危险操作。
            // 每组一个浅灰小节标题 + 一张白卡，找设置不用在一条长列表里逐行扫。
            Column.width('100%');
            // 按功能分组：对话与模型 / 记忆与数据 / 个性化 / 危险操作。
            // 每组一个浅灰小节标题 + 一张白卡，找设置不用在一条长列表里逐行扫。
            Column.padding({ left: 16, right: 16, top: 4, bottom: 104 });
        }, Column);
        this.groupLabel.bind(this)('对话与模型');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 4 });
            Column.width('100%');
            Column.padding({ top: 6, bottom: 6 });
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingRow(this, {
                        icon: 'link', title: '服务商管理', subtitle: '多服务商切换',
                        onTap: (): void => { this.onRowClick('providers'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 434, col: 15 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            icon: 'link',
                            title: '服务商管理',
                            subtitle: '多服务商切换',
                            onTap: (): void => { this.onRowClick('providers'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        icon: 'link', title: '服务商管理', subtitle: '多服务商切换'
                    });
                }
            }, { name: "SettingRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingRow(this, {
                        icon: 'tune', title: '对话参数', subtitle: '思考强度 · 温度',
                        onTap: (): void => { this.onRowClick('conversation'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 438, col: 15 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            icon: 'tune',
                            title: '对话参数',
                            subtitle: '思考强度 · 温度',
                            onTap: (): void => { this.onRowClick('conversation'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        icon: 'tune', title: '对话参数', subtitle: '思考强度 · 温度'
                    });
                }
            }, { name: "SettingRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingRow(this, {
                        icon: 'speaker', title: '播放音色', subtitle: '音色 · 语速 · 试听',
                        onTap: (): void => { this.onRowClick('voice'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 442, col: 15 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            icon: 'speaker',
                            title: '播放音色',
                            subtitle: '音色 · 语速 · 试听',
                            onTap: (): void => { this.onRowClick('voice'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        icon: 'speaker', title: '播放音色', subtitle: '音色 · 语速 · 试听'
                    });
                }
            }, { name: "SettingRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingRow(this, {
                        icon: 'note', title: '对话命令速查', subtitle: '内置命令说明',
                        onTap: (): void => { this.onRowClick('commands'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 446, col: 15 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            icon: 'note',
                            title: '对话命令速查',
                            subtitle: '内置命令说明',
                            onTap: (): void => { this.onRowClick('commands'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        icon: 'note', title: '对话命令速查', subtitle: '内置命令说明'
                    });
                }
            }, { name: "SettingRow" });
        }
        Column.pop();
        this.groupLabel.bind(this)('记忆与数据');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 4 });
            Column.width('100%');
            Column.padding({ top: 6, bottom: 6 });
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingRow(this, {
                        icon: 'database', title: '我的记忆',
                        subtitle: '共 ' + this.memories.length + ' 条',
                        onTap: (): void => { this.onRowClick('memory'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 457, col: 15 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            icon: 'database',
                            title: '我的记忆',
                            subtitle: '共 ' + this.memories.length + ' 条',
                            onTap: (): void => { this.onRowClick('memory'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        icon: 'database', title: '我的记忆',
                        subtitle: '共 ' + this.memories.length + ' 条'
                    });
                }
            }, { name: "SettingRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingRow(this, {
                        icon: 'cloud', title: 'WebDAV 同步', subtitle: '云端备份与恢复',
                        onTap: (): void => { this.onRowClick('webdav'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 462, col: 15 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            icon: 'cloud',
                            title: 'WebDAV 同步',
                            subtitle: '云端备份与恢复',
                            onTap: (): void => { this.onRowClick('webdav'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        icon: 'cloud', title: 'WebDAV 同步', subtitle: '云端备份与恢复'
                    });
                }
            }, { name: "SettingRow" });
        }
        Column.pop();
        this.groupLabel.bind(this)('个性化');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 4 });
            Column.width('100%');
            Column.padding({ top: 6, bottom: 6 });
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingRow(this, {
                        icon: 'person', title: '头像设置', subtitle: '头像与昵称',
                        onTap: (): void => { this.onRowClick('avatars'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 473, col: 15 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            icon: 'person',
                            title: '头像设置',
                            subtitle: '头像与昵称',
                            onTap: (): void => { this.onRowClick('avatars'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        icon: 'person', title: '头像设置', subtitle: '头像与昵称'
                    });
                }
            }, { name: "SettingRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingRow(this, {
                        icon: 'palette', title: '外观设置', subtitle: '主题 · 字体 · 排版',
                        onTap: (): void => { this.onRowClick('appearance'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 477, col: 15 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            icon: 'palette',
                            title: '外观设置',
                            subtitle: '主题 · 字体 · 排版',
                            onTap: (): void => { this.onRowClick('appearance'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        icon: 'palette', title: '外观设置', subtitle: '主题 · 字体 · 排版'
                    });
                }
            }, { name: "SettingRow" });
        }
        Column.pop();
        this.groupLabel.bind(this)('关于');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 0 });
            Column.width('100%');
            Column.padding({ top: 6, bottom: 6 });
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingRow(this, {
                        icon: 'robot', title: '关于', subtitle: 'MemoAI',
                        onTap: (): void => { this.onRowClick('about'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 488, col: 15 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            icon: 'robot',
                            title: '关于',
                            subtitle: 'MemoAI',
                            onTap: (): void => { this.onRowClick('about'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        icon: 'robot', title: '关于', subtitle: 'MemoAI'
                    });
                }
            }, { name: "SettingRow" });
        }
        Column.pop();
        this.groupLabel.bind(this)('危险操作');
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 0 });
            Column.width('100%');
            Column.padding({ top: 6, bottom: 6 });
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingRow(this, {
                        icon: 'trash', title: '清空全部记忆', subtitle: '对话记录一并清除',
                        onTap: (): void => { this.onRowClick('clear'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 499, col: 15 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            icon: 'trash',
                            title: '清空全部记忆',
                            subtitle: '对话记录一并清除',
                            onTap: (): void => { this.onRowClick('clear'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        icon: 'trash', title: '清空全部记忆', subtitle: '对话记录一并清除'
                    });
                }
            }, { name: "SettingRow" });
        }
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.hint.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.hint);
                        Text.fontSize(uiFont(12));
                        Text.fontColor('#10B981');
                        Text.padding({ left: 4 });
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
            Text.create('MemoAI · 数据默认仅存本机');
            Text.fontSize(uiFont(11));
            Text.fontColor('#B3B3B3');
            Text.width('100%');
            Text.textAlign(TextAlign.Center);
            Text.padding({ top: 6 });
        }, Text);
        Text.pop();
        // 按功能分组：对话与模型 / 记忆与数据 / 个性化 / 危险操作。
        // 每组一个浅灰小节标题 + 一张白卡，找设置不用在一条长列表里逐行扫。
        Column.pop();
        Scroll.pop();
        // 主页面
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 子页面整页覆盖：同一组件叠多个 bindSheet 会冲突，点不进去
            if (this.panel.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width('100%');
                        Column.height('100%');
                        Column.backgroundColor('#F5F7F6');
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create({ space: 8 });
                        Row.width('100%');
                        Row.padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 8 });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('‹');
                        Text.fontSize(uiFont(26));
                        Text.fontColor('#059669');
                        Text.width(24);
                        Text.height(34);
                        Text.textAlign(TextAlign.Center);
                        Text.onClick((): void => { this.goBackPanel(); });
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.panelTitle());
                        Text.fontSize(uiFont(18));
                        Text.fontWeight(FontWeight.Medium);
                        Text.letterSpacing(0.6);
                        Text.fontColor('#232323');
                    }, Text);
                    Text.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        If.create();
                        if (this.panel === 'add' || this.panel === 'memoryEdit') {
                            this.ifElseBranchUpdateFunction(0, () => {
                                // 添加/编辑记忆：整页只剩一个输入区，框内自由滚动，不受外层 Scroll 抢手势
                                this.memoryEditor.bind(this)();
                            });
                        }
                        else {
                            this.ifElseBranchUpdateFunction(1, () => {
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    Scroll.create();
                                    Scroll.width('100%');
                                    Scroll.layoutWeight(1);
                                    Scroll.align(Alignment.Top);
                                }, Scroll);
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    // 设置子页的统一间距规范收口在这里，子组件内部不再自带左右/顶部内边距：
                                    // 页边距 16 · 标题栏到首张卡片 16 · 卡片之间 12 · 底部留 104 避开悬浮导航。
                                    Column.create();
                                    // 设置子页的统一间距规范收口在这里，子组件内部不再自带左右/顶部内边距：
                                    // 页边距 16 · 标题栏到首张卡片 16 · 卡片之间 12 · 底部留 104 避开悬浮导航。
                                    Column.width('100%');
                                    // 设置子页的统一间距规范收口在这里，子组件内部不再自带左右/顶部内边距：
                                    // 页边距 16 · 标题栏到首张卡片 16 · 卡片之间 12 · 底部留 104 避开悬浮导航。
                                    Column.padding({ left: 16, right: 16, top: 16, bottom: 104 });
                                }, Column);
                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                    If.create();
                                    if (this.panel === 'providers') {
                                        this.ifElseBranchUpdateFunction(0, () => {
                                            {
                                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                    if (isInitialRender) {
                                                        let componentCall = new ProviderSettingsView(this, {
                                                            onDetailChange: (open: boolean, editing: boolean): void => {
                                                                this.providerDetailOpen = open;
                                                                this.providerEditing = editing;
                                                            }
                                                        }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 541, col: 19 });
                                                        ViewPU.create(componentCall);
                                                        let paramsLambda = () => {
                                                            return {
                                                                onDetailChange: (open: boolean, editing: boolean): void => {
                                                                    this.providerDetailOpen = open;
                                                                    this.providerEditing = editing;
                                                                }
                                                            };
                                                        };
                                                        componentCall.paramsGenerator_ = paramsLambda;
                                                    }
                                                    else {
                                                        this.updateStateVarsOfChildByElmtId(elmtId, {});
                                                    }
                                                }, { name: "ProviderSettingsView" });
                                            }
                                        });
                                    }
                                    else if (this.panel === 'avatars') {
                                        this.ifElseBranchUpdateFunction(1, () => {
                                            {
                                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                    if (isInitialRender) {
                                                        let componentCall = new AvatarSettingsView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 548, col: 19 });
                                                        ViewPU.create(componentCall);
                                                        let paramsLambda = () => {
                                                            return {};
                                                        };
                                                        componentCall.paramsGenerator_ = paramsLambda;
                                                    }
                                                    else {
                                                        this.updateStateVarsOfChildByElmtId(elmtId, {});
                                                    }
                                                }, { name: "AvatarSettingsView" });
                                            }
                                        });
                                    }
                                    else if (this.panel === 'voice') {
                                        this.ifElseBranchUpdateFunction(2, () => {
                                            {
                                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                    if (isInitialRender) {
                                                        let componentCall = new VoiceSettingsView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 550, col: 19 });
                                                        ViewPU.create(componentCall);
                                                        let paramsLambda = () => {
                                                            return {};
                                                        };
                                                        componentCall.paramsGenerator_ = paramsLambda;
                                                    }
                                                    else {
                                                        this.updateStateVarsOfChildByElmtId(elmtId, {});
                                                    }
                                                }, { name: "VoiceSettingsView" });
                                            }
                                        });
                                    }
                                    else if (this.panel === 'appearance') {
                                        this.ifElseBranchUpdateFunction(3, () => {
                                            {
                                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                    if (isInitialRender) {
                                                        let componentCall = new AppearanceSettingsView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 552, col: 19 });
                                                        ViewPU.create(componentCall);
                                                        let paramsLambda = () => {
                                                            return {};
                                                        };
                                                        componentCall.paramsGenerator_ = paramsLambda;
                                                    }
                                                    else {
                                                        this.updateStateVarsOfChildByElmtId(elmtId, {});
                                                    }
                                                }, { name: "AppearanceSettingsView" });
                                            }
                                        });
                                    }
                                    else if (this.panel === 'commands') {
                                        this.ifElseBranchUpdateFunction(4, () => {
                                            {
                                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                    if (isInitialRender) {
                                                        let componentCall = new CommandHelpView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 554, col: 19 });
                                                        ViewPU.create(componentCall);
                                                        let paramsLambda = () => {
                                                            return {};
                                                        };
                                                        componentCall.paramsGenerator_ = paramsLambda;
                                                    }
                                                    else {
                                                        this.updateStateVarsOfChildByElmtId(elmtId, {});
                                                    }
                                                }, { name: "CommandHelpView" });
                                            }
                                        });
                                    }
                                    else if (this.panel === 'conversation') {
                                        this.ifElseBranchUpdateFunction(5, () => {
                                            {
                                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                    if (isInitialRender) {
                                                        let componentCall = new ChatParamSettingsView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 556, col: 19 });
                                                        ViewPU.create(componentCall);
                                                        let paramsLambda = () => {
                                                            return {};
                                                        };
                                                        componentCall.paramsGenerator_ = paramsLambda;
                                                    }
                                                    else {
                                                        this.updateStateVarsOfChildByElmtId(elmtId, {});
                                                    }
                                                }, { name: "ChatParamSettingsView" });
                                            }
                                        });
                                    }
                                    else if (this.panel === 'about') {
                                        this.ifElseBranchUpdateFunction(6, () => {
                                            {
                                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                    if (isInitialRender) {
                                                        let componentCall = new AboutView(this, {
                                                            versionName: this.versionName,
                                                            onOpenLicense: (): void => {
                                                                this.licenseFrom = 'about';
                                                                this.panel = 'license';
                                                            }
                                                        }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 558, col: 19 });
                                                        ViewPU.create(componentCall);
                                                        let paramsLambda = () => {
                                                            return {
                                                                versionName: this.versionName,
                                                                onOpenLicense: (): void => {
                                                                    this.licenseFrom = 'about';
                                                                    this.panel = 'license';
                                                                }
                                                            };
                                                        };
                                                        componentCall.paramsGenerator_ = paramsLambda;
                                                    }
                                                    else {
                                                        this.updateStateVarsOfChildByElmtId(elmtId, {
                                                            versionName: this.versionName
                                                        });
                                                    }
                                                }, { name: "AboutView" });
                                            }
                                        });
                                    }
                                    else if (this.panel === 'license') {
                                        this.ifElseBranchUpdateFunction(7, () => {
                                            {
                                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                    if (isInitialRender) {
                                                        let componentCall = new LicenseView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 566, col: 19 });
                                                        ViewPU.create(componentCall);
                                                        let paramsLambda = () => {
                                                            return {};
                                                        };
                                                        componentCall.paramsGenerator_ = paramsLambda;
                                                    }
                                                    else {
                                                        this.updateStateVarsOfChildByElmtId(elmtId, {});
                                                    }
                                                }, { name: "LicenseView" });
                                            }
                                        });
                                    }
                                    else if (this.panel === 'webdav') {
                                        this.ifElseBranchUpdateFunction(8, () => {
                                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                // 白卡的内边距由 WebDavView 自己给（16），这里只负责卡片外观，避免双层 padding
                                                Column.create();
                                                // 白卡的内边距由 WebDavView 自己给（16），这里只负责卡片外观，避免双层 padding
                                                Column.width('100%');
                                                // 白卡的内边距由 WebDavView 自己给（16），这里只负责卡片外观，避免双层 padding
                                                Column.backgroundColor('#FFFFFF');
                                                // 白卡的内边距由 WebDavView 自己给（16），这里只负责卡片外观，避免双层 padding
                                                Column.borderRadius(16);
                                                // 白卡的内边距由 WebDavView 自己给（16），这里只负责卡片外观，避免双层 padding
                                                Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
                                            }, Column);
                                            {
                                                this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                    if (isInitialRender) {
                                                        let componentCall = new WebDavView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsView.ets", line: 569, col: 30 });
                                                        ViewPU.create(componentCall);
                                                        let paramsLambda = () => {
                                                            return {};
                                                        };
                                                        componentCall.paramsGenerator_ = paramsLambda;
                                                    }
                                                    else {
                                                        this.updateStateVarsOfChildByElmtId(elmtId, {});
                                                    }
                                                }, { name: "WebDavView" });
                                            }
                                            // 白卡的内边距由 WebDavView 自己给（16），这里只负责卡片外观，避免双层 padding
                                            Column.pop();
                                        });
                                    }
                                    else if (this.panel === 'memory') {
                                        this.ifElseBranchUpdateFunction(9, () => {
                                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                Column.create({ space: 12 });
                                                Column.width('100%');
                                            }, Column);
                                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                Row.create();
                                                Row.width('100%');
                                                Row.padding({ left: 16, right: 10, top: 0, bottom: 0 });
                                                Row.height(52);
                                                Row.alignItems(VerticalAlign.Center);
                                                Row.backgroundColor('#FFFFFF');
                                                Row.borderRadius(16);
                                                Row.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
                                            }, Row);
                                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                Text.create('AI 依据这些记忆了解你');
                                                Text.fontSize(uiFont(12));
                                                Text.fontColor('#8C8C8C');
                                            }, Text);
                                            Text.pop();
                                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                Blank.create();
                                            }, Blank);
                                            Blank.pop();
                                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                Row.create();
                                                Row.height(44);
                                                Row.padding({ left: 12, right: 2 });
                                                Row.justifyContent(FlexAlign.Center);
                                                Row.onClick((): void => { this.panel = 'add'; });
                                            }, Row);
                                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                Text.create('+ 添加');
                                                Text.fontSize(uiFont(13));
                                                Text.fontColor('#059669');
                                            }, Text);
                                            Text.pop();
                                            Row.pop();
                                            Row.pop();
                                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                ForEach.create();
                                                const forEachItemGenFunction = (_item, index: number) => {
                                                    const m = _item;
                                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                        // 层级：标签 + 用到次数（左）｜ 编辑 / 删除（右，常态浅灰、按下染色）
                                                        // 「用到」= 这条记忆真的被写进对话请求的 system prompt 的次数；
                                                        // 计数在 MemoryService.buildContextSection 预算裁剪之后统一结算
                                                        // 正文 1.6 倍行高、#333，跟头部留 12vp
                                                        // 铁律：卡片根节点不绑 onClick，否则会吞掉按钮的点击。
                                                        Column.create();
                                                        // 层级：标签 + 用到次数（左）｜ 编辑 / 删除（右，常态浅灰、按下染色）
                                                        // 「用到」= 这条记忆真的被写进对话请求的 system prompt 的次数；
                                                        // 计数在 MemoryService.buildContextSection 预算裁剪之后统一结算
                                                        // 正文 1.6 倍行高、#333，跟头部留 12vp
                                                        // 铁律：卡片根节点不绑 onClick，否则会吞掉按钮的点击。
                                                        Column.width('100%');
                                                        // 层级：标签 + 用到次数（左）｜ 编辑 / 删除（右，常态浅灰、按下染色）
                                                        // 「用到」= 这条记忆真的被写进对话请求的 system prompt 的次数；
                                                        // 计数在 MemoryService.buildContextSection 预算裁剪之后统一结算
                                                        // 正文 1.6 倍行高、#333，跟头部留 12vp
                                                        // 铁律：卡片根节点不绑 onClick，否则会吞掉按钮的点击。
                                                        Column.padding(16);
                                                        // 层级：标签 + 用到次数（左）｜ 编辑 / 删除（右，常态浅灰、按下染色）
                                                        // 「用到」= 这条记忆真的被写进对话请求的 system prompt 的次数；
                                                        // 计数在 MemoryService.buildContextSection 预算裁剪之后统一结算
                                                        // 正文 1.6 倍行高、#333，跟头部留 12vp
                                                        // 铁律：卡片根节点不绑 onClick，否则会吞掉按钮的点击。
                                                        Column.backgroundColor('#FFFFFF');
                                                        // 层级：标签 + 用到次数（左）｜ 编辑 / 删除（右，常态浅灰、按下染色）
                                                        // 「用到」= 这条记忆真的被写进对话请求的 system prompt 的次数；
                                                        // 计数在 MemoryService.buildContextSection 预算裁剪之后统一结算
                                                        // 正文 1.6 倍行高、#333，跟头部留 12vp
                                                        // 铁律：卡片根节点不绑 onClick，否则会吞掉按钮的点击。
                                                        Column.borderRadius(16);
                                                        // 层级：标签 + 用到次数（左）｜ 编辑 / 删除（右，常态浅灰、按下染色）
                                                        // 「用到」= 这条记忆真的被写进对话请求的 system prompt 的次数；
                                                        // 计数在 MemoryService.buildContextSection 预算裁剪之后统一结算
                                                        // 正文 1.6 倍行高、#333，跟头部留 12vp
                                                        // 铁律：卡片根节点不绑 onClick，否则会吞掉按钮的点击。
                                                        Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
                                                    }, Column);
                                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                        Row.create();
                                                        Row.width('100%');
                                                        Row.alignItems(VerticalAlign.Center);
                                                    }, Row);
                                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                        Text.create('[' + this.labelOf(m.type) + ']');
                                                        Text.fontSize(uiFont(14));
                                                        Text.fontWeight(FontWeight.Medium);
                                                        Text.fontColor('#3E7153');
                                                        Text.maxLines(1);
                                                        Text.flexShrink(0);
                                                    }, Text);
                                                    Text.pop();
                                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                        Text.create(m.accessCount > 0 ? '用到 ' + m.accessCount + ' 次' : '还没用到');
                                                        Text.fontSize(uiFont(11));
                                                        Text.fontColor('#B3B3B3');
                                                        Text.maxLines(1);
                                                        Text.margin({ left: 8 });
                                                        Text.flexShrink(0);
                                                    }, Text);
                                                    Text.pop();
                                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                        Blank.create();
                                                    }, Blank);
                                                    Blank.pop();
                                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                        Text.create('编辑');
                                                        Text.fontSize(uiFont(12));
                                                        Text.fontColor('#888888');
                                                        Text.height(40);
                                                        Text.padding({ left: 10, right: 10 });
                                                        Text.textAlign(TextAlign.Center);
                                                        ViewStackProcessor.visualState("pressed");
                                                        Text.fontColor('#059669');
                                                        ViewStackProcessor.visualState();
                                                        Text.onClick((): void => { this.openMemoryEdit(m); });
                                                    }, Text);
                                                    Text.pop();
                                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                        Text.create('删除');
                                                        Text.fontSize(uiFont(12));
                                                        Text.fontColor('#888888');
                                                        Text.height(40);
                                                        Text.padding({ left: 10, right: 10 });
                                                        Text.margin({ left: 6 });
                                                        Text.textAlign(TextAlign.Center);
                                                        ViewStackProcessor.visualState("pressed");
                                                        Text.fontColor('#C0584A');
                                                        ViewStackProcessor.visualState();
                                                        Text.onClick((): void => { if (m.id) {
                                                            this.remove(m.id);
                                                        } });
                                                    }, Text);
                                                    Text.pop();
                                                    Row.pop();
                                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                        // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                        // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                        Text.create(m.content);
                                                        // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                        // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                        Text.fontSize(AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)));
                                                        // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                        // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                        Text.fontFamily(AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)));
                                                        // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                        // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                        Text.fontColor('#333333');
                                                        // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                        // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                        Text.width('100%');
                                                        // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                        // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                        Text.maxLines(2);
                                                        // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                        // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                        Text.textOverflow({ overflow: TextOverflow.Ellipsis });
                                                        // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                        // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                        Text.lineHeight(AppearanceService.bodyLine(ObservedObject.GetRawObject(this.appearance)));
                                                        // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                        // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                        Text.margin({ top: 12 });
                                                        // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                        // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                        Text.onClick((): void => { this.openMemoryEdit(m); });
                                                    }, Text);
                                                    // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                                                    // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                                                    Text.pop();
                                                    // 层级：标签 + 用到次数（左）｜ 编辑 / 删除（右，常态浅灰、按下染色）
                                                    // 「用到」= 这条记忆真的被写进对话请求的 system prompt 的次数；
                                                    // 计数在 MemoryService.buildContextSection 预算裁剪之后统一结算
                                                    // 正文 1.6 倍行高、#333，跟头部留 12vp
                                                    // 铁律：卡片根节点不绑 onClick，否则会吞掉按钮的点击。
                                                    Column.pop();
                                                };
                                                this.forEachUpdateFunction(elmtId, this.memories, forEachItemGenFunction, (m: MemoryItem, index: number) => String(m.id ?? index) + '_' + m.accessCount + '_' + m.content.length + '_' + m.content, true, true);
                                            }, ForEach);
                                            ForEach.pop();
                                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                If.create();
                                                if (this.memories.length === 0) {
                                                    this.ifElseBranchUpdateFunction(0, () => {
                                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                            Text.create('还没有记忆。可以在对话里说「记住…」，或点右上角添加。');
                                                            Text.fontSize(uiFont(12));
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
                                        });
                                    }
                                    else {
                                        this.ifElseBranchUpdateFunction(10, () => {
                                        });
                                    }
                                }, If);
                                If.pop();
                                // 设置子页的统一间距规范收口在这里，子组件内部不再自带左右/顶部内边距：
                                // 页边距 16 · 标题栏到首张卡片 16 · 卡片之间 12 · 底部留 104 避开悬浮导航。
                                Column.pop();
                                Scroll.pop();
                            });
                        }
                    }, If);
                    If.pop();
                    Column.pop();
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
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
