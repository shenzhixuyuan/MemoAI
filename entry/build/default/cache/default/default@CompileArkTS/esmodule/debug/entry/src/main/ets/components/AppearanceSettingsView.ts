if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface AppearanceSettingsView_Params {
    config?: AppearanceConfig;
}
interface SwitchRow_Params {
    label?: string;
    subtitle?: string;
    on?: boolean;
    onChange?: (value: boolean) => void;
}
interface StepperRow_Params {
    label?: string;
    value?: string;
    unit?: string;
    canMinus?: boolean;
    canPlus?: boolean;
    onMinus?: () => void;
    onPlus?: () => void;
}
interface StepperKey_Params {
    sign?: string;
    active?: boolean;
    onTap?: () => void;
}
interface FontValueRow_Params {
    label?: string;
    familyName?: string;
    kind?: string;
    onImport?: (kind: string) => void;
    onReset?: (kind: string) => void;
}
interface SwitchChip_Params {
    on?: boolean;
    onChange?: (value: boolean) => void;
}
import { AppearanceService, uiFont, FONT_SIZE_MIN, FONT_SIZE_MAX, LINE_HEIGHT_MIN, LINE_HEIGHT_MAX, PARA_MIN, PARA_MAX } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
import type { AppearanceConfig } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
import { OptionRow, SettingsDivider, SettingsSectionTitle } from "@normalized:N&&&entry/src/main/ets/components/SettingsKit&";
class SwitchChip extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__on = new SynchedPropertySimpleOneWayPU(params.on, this, "on");
        this.onChange = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: SwitchChip_Params) {
        if (params.on === undefined) {
            this.__on.set(false);
        }
        if (params.onChange !== undefined) {
            this.onChange = params.onChange;
        }
    }
    updateStateVars(params: SwitchChip_Params) {
        this.__on.reset(params.on);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__on.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__on.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __on: SynchedPropertySimpleOneWayPU<boolean>;
    get on() {
        return this.__on.get();
    }
    set on(newValue: boolean) {
        this.__on.set(newValue);
    }
    private onChange: (value: boolean) => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            globalThis.Context.animation({ duration: 180, curve: Curve.EaseOut });
            Row.width(44);
            Row.height(26);
            Row.padding(4);
            Row.borderRadius(13);
            Row.backgroundColor(this.on ? '#10B981' : '#E3E7E5');
            Row.justifyContent(this.on ? FlexAlign.End : FlexAlign.Start);
            globalThis.Context.animation(null);
            Row.onClick((): void => { this.onChange(!this.on); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width(18);
            Column.height(18);
            Column.borderRadius(9);
            Column.backgroundColor('#FFFFFF');
            Column.shadow({ radius: 2, color: '#1A000000', offsetY: 1 });
        }, Column);
        Column.pop();
        Row.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
class FontValueRow extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__label = new SynchedPropertySimpleOneWayPU(params.label, this, "label");
        this.__familyName = new SynchedPropertySimpleOneWayPU(params.familyName, this, "familyName");
        this.__kind = new SynchedPropertySimpleOneWayPU(params.kind, this, "kind");
        this.onImport = (): void => { };
        this.onReset = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: FontValueRow_Params) {
        if (params.label === undefined) {
            this.__label.set('');
        }
        if (params.familyName === undefined) {
            this.__familyName.set('');
        }
        if (params.kind === undefined) {
            this.__kind.set('body');
        }
        if (params.onImport !== undefined) {
            this.onImport = params.onImport;
        }
        if (params.onReset !== undefined) {
            this.onReset = params.onReset;
        }
    }
    updateStateVars(params: FontValueRow_Params) {
        this.__label.reset(params.label);
        this.__familyName.reset(params.familyName);
        this.__kind.reset(params.kind);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__label.purgeDependencyOnElmtId(rmElmtId);
        this.__familyName.purgeDependencyOnElmtId(rmElmtId);
        this.__kind.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__label.aboutToBeDeleted();
        this.__familyName.aboutToBeDeleted();
        this.__kind.aboutToBeDeleted();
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
    private __familyName: SynchedPropertySimpleOneWayPU<string>;
    get familyName() {
        return this.__familyName.get();
    }
    set familyName(newValue: string) {
        this.__familyName.set(newValue);
    }
    private __kind: SynchedPropertySimpleOneWayPU<string>;
    get kind() {
        return this.__kind.get();
    }
    set kind(newValue: string) {
        this.__kind.set(newValue);
    }
    private onImport: (kind: string) => void;
    private onReset: (kind: string) => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 4 });
            Row.width('100%');
            Row.constraintSize({ minHeight: 48 });
            Row.padding({ left: 16, right: 16, top: 2, bottom: 2 });
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.label);
            Text.fontSize(uiFont(14));
            Text.fontColor('#232323');
            Text.flexShrink(0);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.familyName.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.height(44);
                        Row.constraintSize({ minWidth: 44 });
                        Row.padding({ left: 6, right: 6 });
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
            Row.constraintSize({ minWidth: 56 });
            Row.padding({ left: 6, right: 6 });
            Row.justifyContent(FlexAlign.Center);
            Row.onClick((): void => { this.onImport(this.kind); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.familyName.length > 0 ? '更换' : (this.kind === 'body' ? '系统' : '跟随系统'));
            Text.fontSize(uiFont(12));
            Text.fontColor('#059669');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('›');
            Text.fontSize(uiFont(18));
            Text.fontColor('#C9C9C9');
            Text.width(12);
            Text.textAlign(TextAlign.Center);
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
class StepperKey extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__sign = new SynchedPropertySimpleOneWayPU(params.sign, this, "sign");
        this.__active = new SynchedPropertySimpleOneWayPU(params.active, this, "active");
        this.onTap = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: StepperKey_Params) {
        if (params.sign === undefined) {
            this.__sign.set('-');
        }
        if (params.active === undefined) {
            this.__active.set(true);
        }
        if (params.onTap !== undefined) {
            this.onTap = params.onTap;
        }
    }
    updateStateVars(params: StepperKey_Params) {
        this.__sign.reset(params.sign);
        this.__active.reset(params.active);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__sign.purgeDependencyOnElmtId(rmElmtId);
        this.__active.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__sign.aboutToBeDeleted();
        this.__active.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    // 属性名不能叫 enabled：与 CustomComponent 基类的 enabled() 冲突（10505001）
    private __sign: SynchedPropertySimpleOneWayPU<string>;
    get sign() {
        return this.__sign.get();
    }
    set sign(newValue: string) {
        this.__sign.set(newValue);
    }
    private __active: SynchedPropertySimpleOneWayPU<boolean>;
    get active() {
        return this.__active.get();
    }
    set active(newValue: boolean) {
        this.__active.set(newValue);
    }
    private onTap: () => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(34);
            Row.height(28);
            Row.justifyContent(FlexAlign.Center);
            Row.borderRadius(8);
            Row.backgroundColor(this.active ? '#F2F6F4' : '#FBFCFC');
            ViewStackProcessor.visualState("pressed");
            Row.backgroundColor(this.active ? '#E4EDE8' : '#FBFCFC');
            ViewStackProcessor.visualState();
            Row.onClick((): void => {
                if (this.active) {
                    this.onTap();
                }
            });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.sign);
            Text.fontSize(19);
            Text.fontColor(this.active ? '#2E5F43' : '#CFCFCF');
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
class StepperRow extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__label = new SynchedPropertySimpleOneWayPU(params.label, this, "label");
        this.__value = new SynchedPropertySimpleOneWayPU(params.value, this, "value");
        this.__unit = new SynchedPropertySimpleOneWayPU(params.unit, this, "unit");
        this.__canMinus = new SynchedPropertySimpleOneWayPU(params.canMinus, this, "canMinus");
        this.__canPlus = new SynchedPropertySimpleOneWayPU(params.canPlus, this, "canPlus");
        this.onMinus = (): void => { };
        this.onPlus = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: StepperRow_Params) {
        if (params.label === undefined) {
            this.__label.set('');
        }
        if (params.value === undefined) {
            this.__value.set('');
        }
        if (params.unit === undefined) {
            this.__unit.set('');
        }
        if (params.canMinus === undefined) {
            this.__canMinus.set(true);
        }
        if (params.canPlus === undefined) {
            this.__canPlus.set(true);
        }
        if (params.onMinus !== undefined) {
            this.onMinus = params.onMinus;
        }
        if (params.onPlus !== undefined) {
            this.onPlus = params.onPlus;
        }
    }
    updateStateVars(params: StepperRow_Params) {
        this.__label.reset(params.label);
        this.__value.reset(params.value);
        this.__unit.reset(params.unit);
        this.__canMinus.reset(params.canMinus);
        this.__canPlus.reset(params.canPlus);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__label.purgeDependencyOnElmtId(rmElmtId);
        this.__value.purgeDependencyOnElmtId(rmElmtId);
        this.__unit.purgeDependencyOnElmtId(rmElmtId);
        this.__canMinus.purgeDependencyOnElmtId(rmElmtId);
        this.__canPlus.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__label.aboutToBeDeleted();
        this.__value.aboutToBeDeleted();
        this.__unit.aboutToBeDeleted();
        this.__canMinus.aboutToBeDeleted();
        this.__canPlus.aboutToBeDeleted();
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
    private __value: SynchedPropertySimpleOneWayPU<string>;
    get value() {
        return this.__value.get();
    }
    set value(newValue: string) {
        this.__value.set(newValue);
    }
    private __unit: SynchedPropertySimpleOneWayPU<string>;
    get unit() {
        return this.__unit.get();
    }
    set unit(newValue: string) {
        this.__unit.set(newValue);
    }
    private __canMinus: SynchedPropertySimpleOneWayPU<boolean>;
    get canMinus() {
        return this.__canMinus.get();
    }
    set canMinus(newValue: boolean) {
        this.__canMinus.set(newValue);
    }
    private __canPlus: SynchedPropertySimpleOneWayPU<boolean>;
    get canPlus() {
        return this.__canPlus.get();
    }
    set canPlus(newValue: boolean) {
        this.__canPlus.set(newValue);
    }
    private onMinus: () => void;
    private onPlus: () => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 8 });
            Row.width('100%');
            Row.constraintSize({ minHeight: 46 });
            Row.padding({ left: 16, right: 16, top: 5, bottom: 5 });
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.label);
            Text.fontSize(uiFont(14));
            Text.fontColor('#232323');
            Text.layoutWeight(1);
            Text.maxLines(1);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 外框：与 SegmentedControl 同一套卡片式外壳
            Row.create({ space: 2 });
            // 外框：与 SegmentedControl 同一套卡片式外壳
            Row.alignItems(VerticalAlign.Center);
            // 外框：与 SegmentedControl 同一套卡片式外壳
            Row.flexShrink(0);
            // 外框：与 SegmentedControl 同一套卡片式外壳
            Row.height(36);
            // 外框：与 SegmentedControl 同一套卡片式外壳
            Row.padding(3);
            // 外框：与 SegmentedControl 同一套卡片式外壳
            Row.backgroundColor('#FFFFFF');
            // 外框：与 SegmentedControl 同一套卡片式外壳
            Row.borderRadius(10);
            // 外框：与 SegmentedControl 同一套卡片式外壳
            Row.border({ width: 1, color: '#E5E5E5' });
        }, Row);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new StepperKey(this, {
                        sign: '-', active: this.canMinus,
                        onTap: (): void => { this.onMinus(); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 113, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            sign: '-',
                            active: this.canMinus,
                            onTap: (): void => { this.onMinus(); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        sign: '-', active: this.canMinus
                    });
                }
            }, { name: "StepperKey" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 1 });
            Row.constraintSize({ minWidth: 56 });
            Row.height(28);
            Row.justifyContent(FlexAlign.Center);
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.value);
            Text.fontSize(uiFont(15));
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#232323');
            Text.textAlign(TextAlign.Center);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.unit.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.unit);
                        Text.fontSize(uiFont(10));
                        Text.fontColor('#9A9A9A');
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
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new StepperKey(this, {
                        sign: '+', active: this.canPlus,
                        onTap: (): void => { this.onPlus(); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 131, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            sign: '+',
                            active: this.canPlus,
                            onTap: (): void => { this.onPlus(); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        sign: '+', active: this.canPlus
                    });
                }
            }, { name: "StepperKey" });
        }
        // 外框：与 SegmentedControl 同一套卡片式外壳
        Row.pop();
        Row.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
class SwitchRow extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__label = new SynchedPropertySimpleOneWayPU(params.label, this, "label");
        this.__subtitle = new SynchedPropertySimpleOneWayPU(params.subtitle, this, "subtitle");
        this.__on = new SynchedPropertySimpleOneWayPU(params.on, this, "on");
        this.onChange = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: SwitchRow_Params) {
        if (params.label === undefined) {
            this.__label.set('');
        }
        if (params.subtitle === undefined) {
            this.__subtitle.set('');
        }
        if (params.on === undefined) {
            this.__on.set(false);
        }
        if (params.onChange !== undefined) {
            this.onChange = params.onChange;
        }
    }
    updateStateVars(params: SwitchRow_Params) {
        this.__label.reset(params.label);
        this.__subtitle.reset(params.subtitle);
        this.__on.reset(params.on);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__label.purgeDependencyOnElmtId(rmElmtId);
        this.__subtitle.purgeDependencyOnElmtId(rmElmtId);
        this.__on.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__label.aboutToBeDeleted();
        this.__subtitle.aboutToBeDeleted();
        this.__on.aboutToBeDeleted();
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
    private __subtitle: SynchedPropertySimpleOneWayPU<string>;
    get subtitle() {
        return this.__subtitle.get();
    }
    set subtitle(newValue: string) {
        this.__subtitle.set(newValue);
    }
    private __on: SynchedPropertySimpleOneWayPU<boolean>;
    get on() {
        return this.__on.get();
    }
    set on(newValue: boolean) {
        this.__on.set(newValue);
    }
    private onChange: (value: boolean) => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 12 });
            Row.width('100%');
            Row.constraintSize({ minHeight: 54 });
            Row.padding({ left: 16, right: 16, top: 8, bottom: 10 });
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 3 });
            Column.layoutWeight(1);
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.label);
            Text.fontSize(uiFont(14));
            Text.fontColor('#232323');
            Text.lineHeight(uiFont(20));
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.subtitle);
            Text.fontSize(uiFont(11));
            Text.fontColor('#9A9A9A');
            Text.lineHeight(uiFont(16));
        }, Text);
        Text.pop();
        Column.pop();
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SwitchChip(this, { on: this.on, onChange: this.onChange }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 166, col: 7 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            on: this.on,
                            onChange: this.onChange
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        on: this.on
                    });
                }
            }, { name: "SwitchChip" });
        }
        Row.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
export class AppearanceSettingsView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__config = new ObservedPropertyObjectPU({
            displayMode: 'system', interfaceFont: '', listView: 'card', immersiveStatus: false,
            bodyFont: '', bodyFontSize: 17, lineHeight: 1.6, paragraphSpacing: 10, bodyWidth: 75
        }, this, "config");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: AppearanceSettingsView_Params) {
        if (params.config !== undefined) {
            this.config = params.config;
        }
    }
    updateStateVars(params: AppearanceSettingsView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__config.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__config.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __config: ObservedPropertyObjectPU<AppearanceConfig>;
    get config() {
        return this.__config.get();
    }
    set config(newValue: AppearanceConfig) {
        this.__config.set(newValue);
    }
    aboutToAppear(): void {
        AppearanceService.get().then((c: AppearanceConfig): void => {
            this.config = c;
        });
    }
    /** 复制一份再改，保证 @State 拿到新引用，界面一定刷新 */
    private clone(): AppearanceConfig {
        const c: AppearanceConfig = this.config;
        return {
            displayMode: c.displayMode,
            interfaceFont: c.interfaceFont,
            listView: c.listView,
            immersiveStatus: c.immersiveStatus,
            bodyFont: c.bodyFont,
            bodyFontSize: c.bodyFontSize,
            lineHeight: c.lineHeight,
            paragraphSpacing: c.paragraphSpacing,
            bodyWidth: c.bodyWidth
        };
    }
    private async persist(): Promise<void> {
        await AppearanceService.save(this.config);
    }
    private async setDisplayMode(mode: string): Promise<void> {
        const next: AppearanceConfig = this.clone();
        next.displayMode = mode;
        this.config = next;
        AppearanceService.applyDisplayMode(mode);
        await this.persist();
    }
    private async setListView(mode: string): Promise<void> {
        const next: AppearanceConfig = this.clone();
        next.listView = mode;
        this.config = next;
        await this.persist();
    }
    private async setImmersive(on: boolean): Promise<void> {
        const next: AppearanceConfig = this.clone();
        next.immersiveStatus = on;
        this.config = next;
        await AppearanceService.applyImmersive(on);
        await this.persist();
    }
    /** 导入字体：正文字体 / 界面字体 */
    private async importFont(kind: 'body' | 'interface'): Promise<void> {
        try {
            const uiContext = this.getUIContext();
            const familyName: string = await AppearanceService.pickAndRegisterFont(kind, (name: string, path: string): void => {
                uiContext.getFont().registerFont({
                    familyName: name,
                    familySrc: 'file://' + path
                });
            });
            if (familyName.length === 0) {
                return; // 用户取消
            }
            const next: AppearanceConfig = this.clone();
            if (kind === 'body') {
                next.bodyFont = familyName;
            }
            else {
                next.interfaceFont = familyName;
            }
            this.config = next;
            await this.persist();
            this.getUIContext().getPromptAction().showToast({ message: '字体已导入', duration: 1500 });
        }
        catch (e) {
            this.getUIContext().getPromptAction().showToast({
                message: '导入失败：' + (e as Error).message, duration: 2000
            });
        }
    }
    private async resetFont(kind: 'body' | 'interface'): Promise<void> {
        const next: AppearanceConfig = this.clone();
        if (kind === 'body') {
            next.bodyFont = '';
        }
        else {
            next.interfaceFont = '';
        }
        this.config = next;
        await this.persist();
        this.getUIContext().getPromptAction().showToast({ message: '已恢复系统字体', duration: 1200 });
    }
    /** 字号 ±1：中间数值同步变化，到 13 / 30 时按钮置灰 */
    private async stepFontSize(delta: number): Promise<void> {
        const next: AppearanceConfig = this.clone();
        next.bodyFontSize = AppearanceService.clampFontSize(next.bodyFontSize + delta);
        this.config = next;
        await this.persist();
    }
    /** 行距 ±0.1 倍 */
    private async stepLineHeight(delta: number): Promise<void> {
        const next: AppearanceConfig = this.clone();
        next.lineHeight = AppearanceService.clampLineHeight(Math.round((next.lineHeight + delta) * 10) / 10);
        this.config = next;
        await this.persist();
    }
    /** 段间距 ±2vp */
    private async stepParagraph(delta: number): Promise<void> {
        const next: AppearanceConfig = this.clone();
        next.paragraphSpacing = AppearanceService.clampParagraph(next.paragraphSpacing + delta);
        this.config = next;
        await this.persist();
    }
    /** 分组标题：放在白卡内部，不飘在卡片外 */
    sectionTitle(title: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 8 });
            Row.width('100%');
            Row.padding({ left: 16, right: 16, top: 12, bottom: 4 });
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
            Text.create(title);
            Text.fontSize(uiFont(13));
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#232323');
        }, Text);
        Text.pop();
        Row.pop();
    }
    /** 行间极细分割线（0.5vp 浅灰） */
    sep(parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color('#F0F0F0');
            Divider.strokeWidth(0.5);
            Divider.margin({ left: 16, right: 16 });
        }, Divider);
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 外层 SettingsView 已提供 Scroll 与统一页边距（16 / 16 / 16 / 104），
            // 这里不再嵌套 Scroll、不再自带背景色和左右 padding。
            Column.create();
            // 外层 SettingsView 已提供 Scroll 与统一页边距（16 / 16 / 16 / 104），
            // 这里不再嵌套 Scroll、不再自带背景色和左右 padding。
            Column.width('100%');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding({ top: 2, bottom: 10 });
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsSectionTitle(this, { title: '界面', accent: true }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 335, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '界面',
                            accent: true
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '界面', accent: true
                    });
                }
            }, { name: "SettingsSectionTitle" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new OptionRow(this, {
                        label: '显示模式', labelSize: uiFont(14), options: ['system', 'light', 'dark'],
                        labels: ['跟随系统', '浅色', '深色'], selected: this.config.displayMode,
                        onSelect: (v: string): void => { this.setDisplayMode(v); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 336, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '显示模式',
                            labelSize: uiFont(14),
                            options: ['system', 'light', 'dark'],
                            labels: ['跟随系统', '浅色', '深色'],
                            selected: this.config.displayMode,
                            onSelect: (v: string): void => { this.setDisplayMode(v); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '显示模式', labelSize: uiFont(14), options: ['system', 'light', 'dark'],
                        labels: ['跟随系统', '浅色', '深色'], selected: this.config.displayMode
                    });
                }
            }, { name: "OptionRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 341, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {};
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {});
                }
            }, { name: "SettingsDivider" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new FontValueRow(this, {
                        label: '界面字体', familyName: this.config.interfaceFont, kind: 'interface',
                        onImport: (kind: string): void => { this.importFont(kind as 'interface' | 'body'); },
                        onReset: (kind: string): void => { this.resetFont(kind as 'interface' | 'body'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 342, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '界面字体',
                            familyName: this.config.interfaceFont,
                            kind: 'interface',
                            onImport: (kind: string): void => { this.importFont(kind as 'interface' | 'body'); },
                            onReset: (kind: string): void => { this.resetFont(kind as 'interface' | 'body'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '界面字体', familyName: this.config.interfaceFont, kind: 'interface'
                    });
                }
            }, { name: "FontValueRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 347, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {};
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {});
                }
            }, { name: "SettingsDivider" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new OptionRow(this, {
                        label: '列表视图', labelSize: uiFont(14), options: ['card', 'compact'],
                        labels: ['卡片', '紧凑列表'], selected: this.config.listView,
                        onSelect: (v: string): void => { this.setListView(v); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 348, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '列表视图',
                            labelSize: uiFont(14),
                            options: ['card', 'compact'],
                            labels: ['卡片', '紧凑列表'],
                            selected: this.config.listView,
                            onSelect: (v: string): void => { this.setListView(v); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '列表视图', labelSize: uiFont(14), options: ['card', 'compact'],
                        labels: ['卡片', '紧凑列表'], selected: this.config.listView
                    });
                }
            }, { name: "OptionRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 353, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {};
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {});
                }
            }, { name: "SettingsDivider" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SwitchRow(this, {
                        label: '沉浸式状态栏', subtitle: '隐藏系统状态栏，让页面内容延伸到屏幕顶部',
                        on: this.config.immersiveStatus,
                        onChange: (v: boolean): void => { this.setImmersive(v); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 354, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '沉浸式状态栏',
                            subtitle: '隐藏系统状态栏，让页面内容延伸到屏幕顶部',
                            on: this.config.immersiveStatus,
                            onChange: (v: boolean): void => { this.setImmersive(v); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '沉浸式状态栏', subtitle: '隐藏系统状态栏，让页面内容延伸到屏幕顶部',
                        on: this.config.immersiveStatus
                    });
                }
            }, { name: "SwitchRow" });
        }
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color('#F0F2F1');
            Divider.strokeWidth(0.5);
            Divider.margin({ left: 16, right: 16, top: 10, bottom: 6 });
        }, Divider);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsSectionTitle(this, { title: '对话排版', accent: true }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 362, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '对话排版',
                            accent: true
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '对话排版', accent: true
                    });
                }
            }, { name: "SettingsSectionTitle" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new FontValueRow(this, {
                        label: '正文字体', familyName: this.config.bodyFont, kind: 'body',
                        onImport: (kind: string): void => { this.importFont(kind as 'interface' | 'body'); },
                        onReset: (kind: string): void => { this.resetFont(kind as 'interface' | 'body'); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 363, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '正文字体',
                            familyName: this.config.bodyFont,
                            kind: 'body',
                            onImport: (kind: string): void => { this.importFont(kind as 'interface' | 'body'); },
                            onReset: (kind: string): void => { this.resetFont(kind as 'interface' | 'body'); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '正文字体', familyName: this.config.bodyFont, kind: 'body'
                    });
                }
            }, { name: "FontValueRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 368, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {};
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {});
                }
            }, { name: "SettingsDivider" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new StepperRow(this, {
                        label: '正文字号', value: String(this.config.bodyFontSize), unit: 'fp',
                        canMinus: this.config.bodyFontSize > FONT_SIZE_MIN,
                        canPlus: this.config.bodyFontSize < FONT_SIZE_MAX,
                        onMinus: (): void => { this.stepFontSize(-1); },
                        onPlus: (): void => { this.stepFontSize(1); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 369, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '正文字号',
                            value: String(this.config.bodyFontSize),
                            unit: 'fp',
                            canMinus: this.config.bodyFontSize > FONT_SIZE_MIN,
                            canPlus: this.config.bodyFontSize < FONT_SIZE_MAX,
                            onMinus: (): void => { this.stepFontSize(-1); },
                            onPlus: (): void => { this.stepFontSize(1); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '正文字号', value: String(this.config.bodyFontSize), unit: 'fp',
                        canMinus: this.config.bodyFontSize > FONT_SIZE_MIN,
                        canPlus: this.config.bodyFontSize < FONT_SIZE_MAX
                    });
                }
            }, { name: "StepperRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 376, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {};
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {});
                }
            }, { name: "SettingsDivider" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new StepperRow(this, {
                        label: '行距', value: this.config.lineHeight.toFixed(1), unit: '倍',
                        canMinus: this.config.lineHeight > LINE_HEIGHT_MIN + 0.001,
                        canPlus: this.config.lineHeight < LINE_HEIGHT_MAX - 0.001,
                        onMinus: (): void => { this.stepLineHeight(-0.1); },
                        onPlus: (): void => { this.stepLineHeight(0.1); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 377, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '行距',
                            value: this.config.lineHeight.toFixed(1),
                            unit: '倍',
                            canMinus: this.config.lineHeight > LINE_HEIGHT_MIN + 0.001,
                            canPlus: this.config.lineHeight < LINE_HEIGHT_MAX - 0.001,
                            onMinus: (): void => { this.stepLineHeight(-0.1); },
                            onPlus: (): void => { this.stepLineHeight(0.1); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '行距', value: this.config.lineHeight.toFixed(1), unit: '倍',
                        canMinus: this.config.lineHeight > LINE_HEIGHT_MIN + 0.001,
                        canPlus: this.config.lineHeight < LINE_HEIGHT_MAX - 0.001
                    });
                }
            }, { name: "StepperRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 384, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {};
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {});
                }
            }, { name: "SettingsDivider" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new StepperRow(this, {
                        label: '段间距', value: String(this.config.paragraphSpacing), unit: 'vp',
                        canMinus: this.config.paragraphSpacing > PARA_MIN,
                        canPlus: this.config.paragraphSpacing < PARA_MAX,
                        onMinus: (): void => { this.stepParagraph(-2); },
                        onPlus: (): void => { this.stepParagraph(2); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/AppearanceSettingsView.ets", line: 385, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '段间距',
                            value: String(this.config.paragraphSpacing),
                            unit: 'vp',
                            canMinus: this.config.paragraphSpacing > PARA_MIN,
                            canPlus: this.config.paragraphSpacing < PARA_MAX,
                            onMinus: (): void => { this.stepParagraph(-2); },
                            onPlus: (): void => { this.stepParagraph(2); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '段间距', value: String(this.config.paragraphSpacing), unit: 'vp',
                        canMinus: this.config.paragraphSpacing > PARA_MIN,
                        canPlus: this.config.paragraphSpacing < PARA_MAX
                    });
                }
            }, { name: "StepperRow" });
        }
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 页脚说明：左边缘与白卡对齐，字号 12、行高 1.5
            Text.create('字号 ' + FONT_SIZE_MIN + '-' + FONT_SIZE_MAX + 'fp，行距 ' + LINE_HEIGHT_MIN.toFixed(1) +
                '-' + LINE_HEIGHT_MAX.toFixed(1) + ' 倍，段间距 ' + PARA_MIN + '-' + PARA_MAX + 'vp。' +
                '气泡已固定为贴边满宽（头像在气泡内左侧，不占额外宽度），所以不再提供宽度档位。' +
                '字号 / 字体 / 行距同时作用于聊天气泡、便签正文和我的记忆，「我的」页界面文字跟随字号缩放。导入的字体仅保存在本机。');
            // 页脚说明：左边缘与白卡对齐，字号 12、行高 1.5
            Text.fontSize(uiFont(12));
            // 页脚说明：左边缘与白卡对齐，字号 12、行高 1.5
            Text.fontColor('#8C8C8C');
            // 页脚说明：左边缘与白卡对齐，字号 12、行高 1.5
            Text.lineHeight(uiFont(18));
            // 页脚说明：左边缘与白卡对齐，字号 12、行高 1.5
            Text.width('100%');
            // 页脚说明：左边缘与白卡对齐，字号 12、行高 1.5
            Text.padding({ top: 12 });
        }, Text);
        // 页脚说明：左边缘与白卡对齐，字号 12、行高 1.5
        Text.pop();
        // 外层 SettingsView 已提供 Scroll 与统一页边距（16 / 16 / 16 / 104），
        // 这里不再嵌套 Scroll、不再自带背景色和左右 padding。
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
