if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface LineIcon_Params {
    name?: string;
    color?: string;
    iconSize?: number;
    filled?: boolean;
}
export class LineIcon extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__name = new SynchedPropertySimpleOneWayPU(params.name, this, "name");
        this.__color = new SynchedPropertySimpleOneWayPU(params.color, this, "color");
        this.__iconSize = new SynchedPropertySimpleOneWayPU(params.iconSize, this, "iconSize");
        this.__filled = new SynchedPropertySimpleOneWayPU(params.filled, this, "filled");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: LineIcon_Params) {
        if (params.name === undefined) {
            this.__name.set('chat');
        }
        if (params.color === undefined) {
            this.__color.set('#8C8C8C');
        }
        if (params.iconSize === undefined) {
            this.__iconSize.set(26);
        }
        if (params.filled === undefined) {
            this.__filled.set(false);
        }
    }
    updateStateVars(params: LineIcon_Params) {
        this.__name.reset(params.name);
        this.__color.reset(params.color);
        this.__iconSize.reset(params.iconSize);
        this.__filled.reset(params.filled);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__name.purgeDependencyOnElmtId(rmElmtId);
        this.__color.purgeDependencyOnElmtId(rmElmtId);
        this.__iconSize.purgeDependencyOnElmtId(rmElmtId);
        this.__filled.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__name.aboutToBeDeleted();
        this.__color.aboutToBeDeleted();
        this.__iconSize.aboutToBeDeleted();
        this.__filled.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __name: SynchedPropertySimpleOneWayPU<string>;
    get name() {
        return this.__name.get();
    }
    set name(newValue: string) {
        this.__name.set(newValue);
    }
    private __color: SynchedPropertySimpleOneWayPU<string>;
    get color() {
        return this.__color.get();
    }
    set color(newValue: string) {
        this.__color.set(newValue);
    }
    private __iconSize: SynchedPropertySimpleOneWayPU<number>;
    get iconSize() {
        return this.__iconSize.get();
    }
    set iconSize(newValue: number) {
        this.__iconSize.set(newValue);
    }
    private __filled: SynchedPropertySimpleOneWayPU<boolean>;
    get filled() {
        return this.__filled.get();
    }
    set filled(newValue: boolean) {
        this.__filled.set(newValue);
    }
    private hasFilled(): boolean {
        return this.name === 'chat' || this.name === 'note' || this.name === 'person' ||
            this.name === 'cloud' || this.name === 'database' || this.name === 'trash' ||
            this.name === 'stop';
    }
    private source(): Resource {
        const solid: boolean = this.filled && this.hasFilled();
        if (this.name === 'note') {
            return solid ? { "id": 16777236, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" } : { "id": 16777230, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'person') {
            return solid ? { "id": 16777237, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" } : { "id": 16777231, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'link') {
            return { "id": 16777228, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'cloud') {
            return solid ? { "id": 16777234, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" } : { "id": 16777226, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'database') {
            return solid ? { "id": 16777235, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" } : { "id": 16777227, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'trash') {
            return solid ? { "id": 16777241, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" } : { "id": 16777232, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'mic') {
            return { "id": 16777229, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'speaker') {
            return { "id": 16777239, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'copy') {
            return { "id": 16777242, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'search') {
            return { "id": 16777243, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'tune') {
            return { "id": 16777244, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'palette') {
            return { "id": 16777245, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'folder') {
            return { "id": 16777246, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'list') {
            return { "id": 16777247, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'star') {
            return { "id": 16777248, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'robot') {
            return { "id": 16777250, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'code') {
            return { "id": 16777249, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'send') {
            return { "id": 16777238, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        if (this.name === 'stop') {
            return { "id": 16777240, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
        }
        return solid ? { "id": 16777233, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" } : { "id": 16777225, "type": 20000, params: [], "bundleName": "com.workbuddy.memorymate", "moduleName": "entry" };
    }
    /** 把 #RRGGBB 染成目标色的 4x5 颜色矩阵（保留 alpha，纯色替换 RGB） */
    private tintMatrix(): number[] {
        let hex: string = this.color.replace('#', '');
        if (hex.length === 8) {
            hex = hex.substring(2); // #AARRGGBB → 取后 6 位
        }
        let r: number = 0.6;
        let g: number = 0.6;
        let b: number = 0.6;
        if (hex.length === 6) {
            r = parseInt(hex.substring(0, 2), 16) / 255;
            g = parseInt(hex.substring(2, 4), 16) / 255;
            b = parseInt(hex.substring(4, 6), 16) / 255;
        }
        // 注意：colorFilter 的偏移列是 0~1 归一化值，不是 0~255。
        // 写成 r*255 会被钳到 1.0，整张图变纯白（当时三个图标在白色底栏上直接"消失"）。
        return [
            0, 0, 0, 0, r,
            0, 0, 0, 0, g,
            0, 0, 0, 0, b,
            0, 0, 0, 1, 0
        ];
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Image.create(this.source());
            Image.width(this.iconSize);
            Image.height(this.iconSize);
            Image.objectFit(ImageFit.Contain);
            Image.colorFilter(this.tintMatrix());
            Image.draggable(false);
            Image.interpolation(ImageInterpolation.High);
        }, Image);
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
