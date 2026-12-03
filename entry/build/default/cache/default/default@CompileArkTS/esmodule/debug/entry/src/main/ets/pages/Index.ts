if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface Index_Params {
    currentTab?: number;
    controller?: TabsController;
    interfaceFont?: string;
    navTab?: number;
}
import { ChatView } from "@normalized:N&&&entry/src/main/ets/components/ChatView&";
import { NotesView } from "@normalized:N&&&entry/src/main/ets/components/NotesView&";
import { SettingsView } from "@normalized:N&&&entry/src/main/ets/components/SettingsView&";
import { LineIcon } from "@normalized:N&&&entry/src/main/ets/components/LineIcon&";
import { backNav } from "@normalized:N&&&entry/src/main/ets/service/BackNavService&";
import { AppearanceService } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
class Index extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__currentTab = new ObservedPropertySimplePU(0, this, "currentTab");
        this.controller = new TabsController();
        this.__interfaceFont = this.createStorageLink('interfaceFont', '', "interfaceFont");
        this.__navTab = this.createStorageLink('navTab', -1, "navTab");
        this.setInitiallyProvidedValue(params);
        this.declareWatch("navTab", this.onNavTab);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: Index_Params) {
        if (params.currentTab !== undefined) {
            this.currentTab = params.currentTab;
        }
        if (params.controller !== undefined) {
            this.controller = params.controller;
        }
    }
    updateStateVars(params: Index_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__currentTab.purgeDependencyOnElmtId(rmElmtId);
        this.__interfaceFont.purgeDependencyOnElmtId(rmElmtId);
        this.__navTab.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__currentTab.aboutToBeDeleted();
        this.__interfaceFont.aboutToBeDeleted();
        this.__navTab.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __currentTab: ObservedPropertySimplePU<number>;
    get currentTab() {
        return this.__currentTab.get();
    }
    set currentTab(newValue: number) {
        this.__currentTab.set(newValue);
    }
    private controller: TabsController;
    private __interfaceFont: ObservedPropertyAbstractPU<string>;
    get interfaceFont() {
        return this.__interfaceFont.get();
    }
    set interfaceFont(newValue: string) {
        this.__interfaceFont.set(newValue);
    }
    /** 其它页面请求切 Tab（如对话空态点「去配置」）：写目标下标，这里消费后复位 */
    private __navTab: ObservedPropertyAbstractPU<number>;
    get navTab() {
        return this.__navTab.get();
    }
    set navTab(newValue: number) {
        this.__navTab.set(newValue);
    }
    aboutToAppear(): void {
        backNav.setActive('chat');
        // 恢复已导入的界面/正文字体，并应用显示模式与沉浸式状态栏
        AppearanceService.get().then((c): void => {
            AppStorage.setOrCreate('interfaceFont', c.interfaceFont);
            AppearanceService.applyDisplayMode(c.displayMode);
            AppearanceService.applyImmersive(c.immersiveStatus);
        });
        const uiContext = this.getUIContext();
        AppearanceService.restoreFonts((name: string, path: string): void => {
            uiContext.getFont().registerFont({ familyName: name, familySrc: 'file://' + path });
        });
    }
    /**
     * 返回键 / 左滑统一拦截：逐层弹掉应用内子页。
     * 无论是否有子页都返回 true —— 左滑/返回键绝不退出桌面，只有底部上滑（系统手势）才回桌面。
     */
    onBackPress(): boolean {
        backNav.pop();
        return true;
    }
    /** 外部请求切 Tab：消费后复位成 -1，避免下次进入时被重复触发 */
    onNavTab(): void {
        const target: number = this.navTab;
        this.navTab = -1;
        if (target >= 0 && target !== this.currentTab) {
            this.switchTab(target);
        }
    }
    private switchTab(index: number): void {
        this.currentTab = index;
        if (index === 0) {
            backNav.setActive('chat');
        }
        else if (index === 1) {
            backNav.setActive('notes');
        }
        else {
            backNav.setActive('settings');
            // Tabs 不会重新执行 aboutToAppear：进入「我的」时广播一次，让记忆条数/列表立即刷新
            AppStorage.setOrCreate('settingsEnter', Date.now());
        }
        this.controller.changeIndex(index);
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Stack.create({ alignContent: Alignment.Bottom });
            Stack.width('100%');
            Stack.height('100%');
            Stack.backgroundColor('#F5F6F8');
        }, Stack);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Tabs.create({ barPosition: BarPosition.End, index: this.currentTab, controller: this.controller });
            Tabs.width('100%');
            Tabs.height('100%');
            Tabs.barHeight(0);
            Tabs.onChange((index: number): void => { this.switchTab(index); });
        }, Tabs);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TabContent.create(() => {
                {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        if (isInitialRender) {
                            let componentCall = new ChatView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 69, col: 11 });
                            ViewPU.create(componentCall);
                            let paramsLambda = () => {
                                return {};
                            };
                            componentCall.paramsGenerator_ = paramsLambda;
                        }
                        else {
                            this.updateStateVarsOfChildByElmtId(elmtId, {});
                        }
                    }, { name: "ChatView" });
                }
            });
            TabContent.tabBar({ builder: () => {
                    this.placeholderTab.call(this);
                } });
        }, TabContent);
        TabContent.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TabContent.create(() => {
                {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        if (isInitialRender) {
                            let componentCall = new NotesView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 73, col: 11 });
                            ViewPU.create(componentCall);
                            let paramsLambda = () => {
                                return {};
                            };
                            componentCall.paramsGenerator_ = paramsLambda;
                        }
                        else {
                            this.updateStateVarsOfChildByElmtId(elmtId, {});
                        }
                    }, { name: "NotesView" });
                }
            });
            TabContent.tabBar({ builder: () => {
                    this.placeholderTab.call(this);
                } });
        }, TabContent);
        TabContent.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TabContent.create(() => {
                {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        if (isInitialRender) {
                            let componentCall = new SettingsView(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 77, col: 11 });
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
            });
            TabContent.tabBar({ builder: () => {
                    this.placeholderTab.call(this);
                } });
        }, TabContent);
        TabContent.pop();
        Tabs.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 悬浮胶囊导航：选中/未选中统一用线条图标，只靠颜色和浅绿底区分（实心黑块已去掉）
            Row.create({ space: 4 });
            // 悬浮胶囊导航：选中/未选中统一用线条图标，只靠颜色和浅绿底区分（实心黑块已去掉）
            Row.height(68);
            // 悬浮胶囊导航：选中/未选中统一用线条图标，只靠颜色和浅绿底区分（实心黑块已去掉）
            Row.padding({ left: 10, right: 10, top: 5, bottom: 5 });
            // 悬浮胶囊导航：选中/未选中统一用线条图标，只靠颜色和浅绿底区分（实心黑块已去掉）
            Row.margin({ bottom: 24, left: 24, right: 24 });
            // 悬浮胶囊导航：选中/未选中统一用线条图标，只靠颜色和浅绿底区分（实心黑块已去掉）
            Row.backgroundColor('#FFFFFF');
            // 悬浮胶囊导航：选中/未选中统一用线条图标，只靠颜色和浅绿底区分（实心黑块已去掉）
            Row.borderRadius(34);
            // 悬浮胶囊导航：选中/未选中统一用线条图标，只靠颜色和浅绿底区分（实心黑块已去掉）
            Row.shadow({ radius: 20, color: '#0A000000', offsetY: 6 });
            // 悬浮胶囊导航：选中/未选中统一用线条图标，只靠颜色和浅绿底区分（实心黑块已去掉）
            Row.justifyContent(FlexAlign.SpaceAround);
        }, Row);
        this.navItem.bind(this)(0, 'chat', '对话');
        this.navItem.bind(this)(1, 'note', '便签');
        this.navItem.bind(this)(2, 'person', '我的');
        // 悬浮胶囊导航：选中/未选中统一用线条图标，只靠颜色和浅绿底区分（实心黑块已去掉）
        Row.pop();
        Stack.pop();
    }
    placeholderTab(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width(0);
            Column.height(0);
        }, Column);
        Column.pop();
    }
    navItem(index: number, icon: string, name: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 图标 32vp（原 28vp 偏小），与文字间距 4vp，文字 11fp 保持不变
            Column.create({ space: 4 });
            // 图标 32vp（原 28vp 偏小），与文字间距 4vp，文字 11fp 保持不变
            Column.width(80);
            // 图标 32vp（原 28vp 偏小），与文字间距 4vp，文字 11fp 保持不变
            Column.height(58);
            // 图标 32vp（原 28vp 偏小），与文字间距 4vp，文字 11fp 保持不变
            Column.justifyContent(FlexAlign.Center);
            // 图标 32vp（原 28vp 偏小），与文字间距 4vp，文字 11fp 保持不变
            Column.backgroundColor(this.currentTab === index ? '#EDF3EF' : '#FFFFFF');
            // 图标 32vp（原 28vp 偏小），与文字间距 4vp，文字 11fp 保持不变
            Column.borderRadius(29);
            // 图标 32vp（原 28vp 偏小），与文字间距 4vp，文字 11fp 保持不变
            Column.onClick((): void => {
                this.switchTab(index);
            });
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new LineIcon(this, {
                        name: icon,
                        color: this.currentTab === index ? '#3E7153' : '#8C8C8C',
                        iconSize: 30,
                        filled: false
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/pages/Index.ets", line: 113, col: 7 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            name: icon,
                            color: this.currentTab === index ? '#3E7153' : '#8C8C8C',
                            iconSize: 30,
                            filled: false
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        name: icon,
                        color: this.currentTab === index ? '#3E7153' : '#8C8C8C',
                        iconSize: 30,
                        filled: false
                    });
                }
            }, { name: "LineIcon" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(name);
            Text.fontSize(11);
            Text.fontColor(this.currentTab === index ? '#3E7153' : '#8C8C8C');
            Text.fontWeight(this.currentTab === index ? FontWeight.Medium : FontWeight.Normal);
            Text.fontFamily(this.interfaceFont.length > 0 ? this.interfaceFont : 'HarmonyOS Sans SC');
        }, Text);
        Text.pop();
        // 图标 32vp（原 28vp 偏小），与文字间距 4vp，文字 11fp 保持不变
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
    static getEntryName(): string {
        return "Index";
    }
}
registerNamedRoute(() => new Index(undefined, {}), "", { bundleName: "com.workbuddy.memorymate", moduleName: "entry", pagePath: "pages/Index", pageFullPath: "entry/src/main/ets/pages/Index", integratedHsp: "false", moduleType: "followWithHap" });
