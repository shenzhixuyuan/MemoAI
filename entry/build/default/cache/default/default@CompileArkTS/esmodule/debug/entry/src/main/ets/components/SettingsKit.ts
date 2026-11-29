if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface SettingsDivider_Params {
}
interface SettingsSectionTitle_Params {
    title?: string;
    accent?: boolean;
}
interface OptionRow_Params {
    label?: string;
    labelSize?: number;
    options?: string[];
    labels?: string[];
    selected?: string;
    onSelect?: (value: string) => void;
}
interface SegmentedControl_Params {
    options?: string[];
    labels?: string[];
    selected?: string;
    onSelect?: (value: string) => void;
}
import { uiFont } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
export class SegmentedControl extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__options = new SynchedPropertyObjectOneWayPU(params.options, this, "options");
        this.__labels = new SynchedPropertyObjectOneWayPU(params.labels, this, "labels");
        this.__selected = new SynchedPropertySimpleOneWayPU(params.selected, this, "selected");
        this.onSelect = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: SegmentedControl_Params) {
        if (params.options === undefined) {
            this.__options.set([]);
        }
        if (params.labels === undefined) {
            this.__labels.set([]);
        }
        if (params.selected === undefined) {
            this.__selected.set('');
        }
        if (params.onSelect !== undefined) {
            this.onSelect = params.onSelect;
        }
    }
    updateStateVars(params: SegmentedControl_Params) {
        this.__options.reset(params.options);
        this.__labels.reset(params.labels);
        this.__selected.reset(params.selected);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__options.purgeDependencyOnElmtId(rmElmtId);
        this.__labels.purgeDependencyOnElmtId(rmElmtId);
        this.__selected.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__options.aboutToBeDeleted();
        this.__labels.aboutToBeDeleted();
        this.__selected.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __options: SynchedPropertySimpleOneWayPU<string[]>;
    get options() {
        return this.__options.get();
    }
    set options(newValue: string[]) {
        this.__options.set(newValue);
    }
    private __labels: SynchedPropertySimpleOneWayPU<string[]>;
    get labels() {
        return this.__labels.get();
    }
    set labels(newValue: string[]) {
        this.__labels.set(newValue);
    }
    private __selected: SynchedPropertySimpleOneWayPU<string>;
    get selected() {
        return this.__selected.get();
    }
    set selected(newValue: string) {
        this.__selected.set(newValue);
    }
    private onSelect: (value: string) => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 2 });
            Row.width('100%');
            Row.height(36);
            Row.accessibilityLevel('no');
            Row.padding(3);
            Row.backgroundColor('#FFFFFF');
            Row.borderRadius(10);
            Row.border({ width: 1, color: '#E5E5E5' });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const opt = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Row.create();
                    Row.height(30);
                    Row.layoutWeight(1);
                    Row.borderRadius(8);
                    Row.backgroundColor(this.selected === opt ? '#ECFDF5' : '#FFFFFF');
                    Row.accessibilityRole(AccessibilityRoleType.RADIO);
                    Row.accessibilityText((index < this.labels.length ? this.labels[index] : opt) +
                        (this.selected === opt ? '，已选中' : ''));
                    Row.onClick((): void => { this.onSelect(opt); });
                }, Row);
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Text.create(index < this.labels.length ? this.labels[index] : opt);
                    Text.fontSize(12);
                    Text.maxLines(1);
                    Text.textOverflow({ overflow: TextOverflow.Ellipsis });
                    Text.fontWeight(this.selected === opt ? FontWeight.Medium : FontWeight.Normal);
                    Text.fontColor(this.selected === opt ? '#2E5F43' : '#8C8C8C');
                    Text.width('100%');
                    Text.textAlign(TextAlign.Center);
                }, Text);
                Text.pop();
                Row.pop();
            };
            this.forEachUpdateFunction(elmtId, this.options, forEachItemGenFunction, (opt: string, index: number) => String(index) + '_' + opt, true, true);
        }, ForEach);
        ForEach.pop();
        Row.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
export class OptionRow extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__label = new SynchedPropertySimpleOneWayPU(params.label, this, "label");
        this.__labelSize = new SynchedPropertySimpleOneWayPU(params.labelSize, this, "labelSize");
        this.__options = new SynchedPropertyObjectOneWayPU(params.options, this, "options");
        this.__labels = new SynchedPropertyObjectOneWayPU(params.labels, this, "labels");
        this.__selected = new SynchedPropertySimpleOneWayPU(params.selected, this, "selected");
        this.onSelect = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: OptionRow_Params) {
        if (params.label === undefined) {
            this.__label.set('');
        }
        if (params.labelSize === undefined) {
            this.__labelSize.set(14);
        }
        if (params.options === undefined) {
            this.__options.set([]);
        }
        if (params.labels === undefined) {
            this.__labels.set([]);
        }
        if (params.selected === undefined) {
            this.__selected.set('');
        }
        if (params.onSelect !== undefined) {
            this.onSelect = params.onSelect;
        }
    }
    updateStateVars(params: OptionRow_Params) {
        this.__label.reset(params.label);
        this.__labelSize.reset(params.labelSize);
        this.__options.reset(params.options);
        this.__labels.reset(params.labels);
        this.__selected.reset(params.selected);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__label.purgeDependencyOnElmtId(rmElmtId);
        this.__labelSize.purgeDependencyOnElmtId(rmElmtId);
        this.__options.purgeDependencyOnElmtId(rmElmtId);
        this.__labels.purgeDependencyOnElmtId(rmElmtId);
        this.__selected.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__label.aboutToBeDeleted();
        this.__labelSize.aboutToBeDeleted();
        this.__options.aboutToBeDeleted();
        this.__labels.aboutToBeDeleted();
        this.__selected.aboutToBeDeleted();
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
    private __labelSize: SynchedPropertySimpleOneWayPU<number>;
    get labelSize() {
        return this.__labelSize.get();
    }
    set labelSize(newValue: number) {
        this.__labelSize.set(newValue);
    }
    private __options: SynchedPropertySimpleOneWayPU<string[]>;
    get options() {
        return this.__options.get();
    }
    set options(newValue: string[]) {
        this.__options.set(newValue);
    }
    private __labels: SynchedPropertySimpleOneWayPU<string[]>;
    get labels() {
        return this.__labels.get();
    }
    set labels(newValue: string[]) {
        this.__labels.set(newValue);
    }
    private __selected: SynchedPropertySimpleOneWayPU<string>;
    get selected() {
        return this.__selected.get();
    }
    set selected(newValue: string) {
        this.__selected.set(newValue);
    }
    private onSelect: (value: string) => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 10 });
            Row.width('100%');
            Row.constraintSize({ minHeight: 46 });
            Row.padding({ left: 16, right: 16, top: 5, bottom: 5 });
            Row.alignItems(VerticalAlign.Center);
            Row.accessibilityLevel('no');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.label);
            Text.fontSize(this.labelSize);
            Text.fontColor('#232323');
            Text.maxLines(1);
            Text.flexShrink(0);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.layoutWeight(1);
            Row.alignItems(VerticalAlign.Center);
            Row.accessibilityLevel('no');
        }, Row);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SegmentedControl(this, {
                        options: this.options,
                        labels: this.labels,
                        selected: this.selected,
                        onSelect: this.onSelect
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/SettingsKit.ets", line: 67, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            options: this.options,
                            labels: this.labels,
                            selected: this.selected,
                            onSelect: this.onSelect
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        options: this.options,
                        labels: this.labels,
                        selected: this.selected
                    });
                }
            }, { name: "SegmentedControl" });
        }
        Row.pop();
        Row.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
export class SettingsSectionTitle extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__title = new SynchedPropertySimpleOneWayPU(params.title, this, "title");
        this.__accent = new SynchedPropertySimpleOneWayPU(params.accent, this, "accent");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: SettingsSectionTitle_Params) {
        if (params.title === undefined) {
            this.__title.set('');
        }
        if (params.accent === undefined) {
            this.__accent.set(false);
        }
    }
    updateStateVars(params: SettingsSectionTitle_Params) {
        this.__title.reset(params.title);
        this.__accent.reset(params.accent);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__title.purgeDependencyOnElmtId(rmElmtId);
        this.__accent.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__title.aboutToBeDeleted();
        this.__accent.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __title: SynchedPropertySimpleOneWayPU<string>;
    get title() {
        return this.__title.get();
    }
    set title(newValue: string) {
        this.__title.set(newValue);
    }
    private __accent: SynchedPropertySimpleOneWayPU<boolean>;
    get accent() {
        return this.__accent.get();
    }
    set accent(newValue: boolean) {
        this.__accent.set(newValue);
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.accent) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create({ space: 8 });
                        Row.width('100%');
                        Row.padding({ left: 16, right: 16, top: 12, bottom: 4 });
                        Row.alignItems(VerticalAlign.Center);
                        Row.accessibilityRole(AccessibilityRoleType.TEXT);
                        Row.accessibilityText(this.title);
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
                        Text.create(this.title);
                        Text.fontSize(uiFont(13));
                        Text.fontWeight(FontWeight.Medium);
                        Text.fontColor('#232323');
                    }, Text);
                    Text.pop();
                    Row.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.title);
                        Text.fontSize(12);
                        Text.fontColor('#8C8C8C');
                        Text.width('100%');
                        Text.padding({ left: 16, right: 16, top: 14, bottom: 2 });
                        Text.accessibilityRole(AccessibilityRoleType.TEXT);
                    }, Text);
                    Text.pop();
                });
            }
        }, If);
        If.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
export class SettingsDivider extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: SettingsDivider_Params) {
    }
    updateStateVars(params: SettingsDivider_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
    }
    aboutToBeDeleted() {
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.color('#F0F0F0');
            Divider.strokeWidth(0.5);
            Divider.margin({ left: 16, right: 16 });
            Divider.accessibilityLevel('no');
        }, Divider);
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
