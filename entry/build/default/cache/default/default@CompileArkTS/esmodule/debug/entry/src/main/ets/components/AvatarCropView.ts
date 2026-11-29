if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface AvatarCropView_Params {
    src?: string;
    kind?: 'mine' | 'ai';
    onDone?: (path: string) => void;
    onCancel?: () => void;
    previewSize?: number;
    overscan?: number;
    zoom?: number;
    offsetX?: number;
    offsetY?: number;
    baseW?: number;
    baseH?: number;
    busy?: boolean;
    photo?: image.PixelMap | undefined;
    startScale?: number;
    startX?: number;
    startY?: number;
    settings?: RenderingContextSettings;
    canvasContext?: CanvasRenderingContext2D;
}
import image from "@ohos:multimedia.image";
import { AvatarService } from "@normalized:N&&&entry/src/main/ets/service/AvatarService&";
export class AvatarCropView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__src = new SynchedPropertySimpleOneWayPU(params.src, this, "src");
        this.__kind = new SynchedPropertySimpleOneWayPU(params.kind, this, "kind");
        this.onDone = (): void => { };
        this.onCancel = (): void => { };
        this.previewSize = 280;
        this.overscan = 1.15;
        this.__zoom = new ObservedPropertySimplePU(1, this, "zoom");
        this.__offsetX = new ObservedPropertySimplePU(0, this, "offsetX");
        this.__offsetY = new ObservedPropertySimplePU(0, this, "offsetY");
        this.__baseW = new ObservedPropertySimplePU(0, this, "baseW");
        this.__baseH = new ObservedPropertySimplePU(0, this, "baseH");
        this.__busy = new ObservedPropertySimplePU(false, this, "busy");
        this.photo = undefined;
        this.startScale = 1;
        this.startX = 0;
        this.startY = 0;
        this.settings = new RenderingContextSettings(true);
        this.canvasContext = new CanvasRenderingContext2D(this.settings);
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: AvatarCropView_Params) {
        if (params.src === undefined) {
            this.__src.set('');
        }
        if (params.kind === undefined) {
            this.__kind.set('mine');
        }
        if (params.onDone !== undefined) {
            this.onDone = params.onDone;
        }
        if (params.onCancel !== undefined) {
            this.onCancel = params.onCancel;
        }
        if (params.previewSize !== undefined) {
            this.previewSize = params.previewSize;
        }
        if (params.overscan !== undefined) {
            this.overscan = params.overscan;
        }
        if (params.zoom !== undefined) {
            this.zoom = params.zoom;
        }
        if (params.offsetX !== undefined) {
            this.offsetX = params.offsetX;
        }
        if (params.offsetY !== undefined) {
            this.offsetY = params.offsetY;
        }
        if (params.baseW !== undefined) {
            this.baseW = params.baseW;
        }
        if (params.baseH !== undefined) {
            this.baseH = params.baseH;
        }
        if (params.busy !== undefined) {
            this.busy = params.busy;
        }
        if (params.photo !== undefined) {
            this.photo = params.photo;
        }
        if (params.startScale !== undefined) {
            this.startScale = params.startScale;
        }
        if (params.startX !== undefined) {
            this.startX = params.startX;
        }
        if (params.startY !== undefined) {
            this.startY = params.startY;
        }
        if (params.settings !== undefined) {
            this.settings = params.settings;
        }
        if (params.canvasContext !== undefined) {
            this.canvasContext = params.canvasContext;
        }
    }
    updateStateVars(params: AvatarCropView_Params) {
        this.__src.reset(params.src);
        this.__kind.reset(params.kind);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__src.purgeDependencyOnElmtId(rmElmtId);
        this.__kind.purgeDependencyOnElmtId(rmElmtId);
        this.__zoom.purgeDependencyOnElmtId(rmElmtId);
        this.__offsetX.purgeDependencyOnElmtId(rmElmtId);
        this.__offsetY.purgeDependencyOnElmtId(rmElmtId);
        this.__baseW.purgeDependencyOnElmtId(rmElmtId);
        this.__baseH.purgeDependencyOnElmtId(rmElmtId);
        this.__busy.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__src.aboutToBeDeleted();
        this.__kind.aboutToBeDeleted();
        this.__zoom.aboutToBeDeleted();
        this.__offsetX.aboutToBeDeleted();
        this.__offsetY.aboutToBeDeleted();
        this.__baseW.aboutToBeDeleted();
        this.__baseH.aboutToBeDeleted();
        this.__busy.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __src: SynchedPropertySimpleOneWayPU<string>;
    get src() {
        return this.__src.get();
    }
    set src(newValue: string) {
        this.__src.set(newValue);
    }
    private __kind: SynchedPropertySimpleOneWayPU<'mine' | 'ai'>;
    get kind() {
        return this.__kind.get();
    }
    set kind(newValue: 'mine' | 'ai') {
        this.__kind.set(newValue);
    }
    private onDone: (path: string) => void;
    private onCancel: () => void;
    private readonly previewSize: number; // vp，圆形裁剪框直径
    private readonly overscan: number; // cover 之外再放大 15%，留出左右/上下拖拽余量
    private __zoom: ObservedPropertySimplePU<number>;
    get zoom() {
        return this.__zoom.get();
    }
    set zoom(newValue: number) {
        this.__zoom.set(newValue);
    }
    private __offsetX: ObservedPropertySimplePU<number>;
    get offsetX() {
        return this.__offsetX.get();
    }
    set offsetX(newValue: number) {
        this.__offsetX.set(newValue);
    }
    private __offsetY: ObservedPropertySimplePU<number>;
    get offsetY() {
        return this.__offsetY.get();
    }
    set offsetY(newValue: number) {
        this.__offsetY.set(newValue);
    }
    private __baseW: ObservedPropertySimplePU<number>; // cover 填满裁剪方框后的宽（vp）
    get baseW() {
        return this.__baseW.get();
    }
    set baseW(newValue: number) {
        this.__baseW.set(newValue);
    }
    private __baseH: ObservedPropertySimplePU<number>;
    get baseH() {
        return this.__baseH.get();
    }
    set baseH(newValue: number) {
        this.__baseH.set(newValue);
    }
    private __busy: ObservedPropertySimplePU<boolean>;
    get busy() {
        return this.__busy.get();
    }
    set busy(newValue: boolean) {
        this.__busy.set(newValue);
    }
    private photo: image.PixelMap | undefined;
    private startScale: number;
    private startX: number;
    private startY: number;
    private settings: RenderingContextSettings;
    private canvasContext: CanvasRenderingContext2D;
    aboutToAppear(): void {
        if (this.src.length === 0) {
            return;
        }
        this.loadPhoto();
    }
    private async loadPhoto(): Promise<void> {
        try {
            const source: image.ImageSource = image.createImageSource(this.src);
            const info: image.ImageInfo = await source.getImageInfo();
            const cover: number = Math.max(this.previewSize / info.size.width, this.previewSize / info.size.height) * this.overscan;
            this.baseW = Math.round(info.size.width * cover);
            this.baseH = Math.round(info.size.height * cover);
            this.photo = await source.createPixelMap();
            this.draw();
        }
        catch (e) {
            this.toast('图片读取失败');
        }
    }
    private toast(message: string): void {
        this.getUIContext().getPromptAction().showToast({ message: message, duration: 1400 });
    }
    private clampOffsets(): void {
        const maxX: number = Math.max(0, (this.baseW * this.zoom - this.previewSize) / 2);
        const maxY: number = Math.max(0, (this.baseH * this.zoom - this.previewSize) / 2);
        this.offsetX = Math.max(-maxX, Math.min(maxX, this.offsetX));
        this.offsetY = Math.max(-maxY, Math.min(maxY, this.offsetY));
    }
    /** 画布单位是 vp：先画圆内图片，再用 evenodd 把圆外压暗，最后描一圈白边 */
    private draw(): void {
        const ctx: CanvasRenderingContext2D = this.canvasContext;
        const w: number = ctx.width;
        const h: number = ctx.height;
        if (w <= 0 || h <= 0) {
            return;
        }
        const cx: number = w / 2;
        const cy: number = h / 2;
        const radius: number = this.previewSize / 2;
        ctx.clearRect(0, 0, w, h);
        // 圆内图片
        if (this.photo !== undefined && this.baseW > 0) {
            const dw: number = this.baseW * this.zoom;
            const dh: number = this.baseH * this.zoom;
            ctx.save();
            ctx.beginPath();
            ctx.arc(cx, cy, radius, 0, Math.PI * 2);
            ctx.clip();
            ctx.drawImage(this.photo, cx - dw / 2 + this.offsetX, cy - dh / 2 + this.offsetY, dw, dh);
            ctx.restore();
        }
        // 圆外压暗：整块矩形 + 反向圆，evenodd 挖孔（不会擦掉圆内已经画好的图片）
        ctx.beginPath();
        ctx.rect(0, 0, w, h);
        ctx.arc(cx, cy, radius, 0, Math.PI * 2, true);
        ctx.fillStyle = 'rgba(0, 0, 0, 0.55)';
        ctx.fill('evenodd');
        // 白色圆环
        ctx.beginPath();
        ctx.arc(cx, cy, radius, 0, Math.PI * 2);
        ctx.strokeStyle = '#FFFFFF';
        ctx.lineWidth = 1.5;
        ctx.stroke();
    }
    private async finish(): Promise<void> {
        if (this.busy) {
            return;
        }
        this.busy = true;
        try {
            const path: string = await AvatarService.cropAndSave(this.kind, this.src, this.zoom, this.offsetX, this.offsetY, this.previewSize, this.overscan);
            this.onDone(path);
        }
        catch (e) {
            this.toast('保存失败：' + (e as Error).message);
        }
        finally {
            this.busy = false;
        }
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height('100%');
            Column.backgroundColor('#000000');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 顶部标题栏：左返回 / 居中标题 / 右完成
            Row.create();
            // 顶部标题栏：左返回 / 居中标题 / 右完成
            Row.width('100%');
            // 顶部标题栏：左返回 / 居中标题 / 右完成
            Row.height(56);
            // 顶部标题栏：左返回 / 居中标题 / 右完成
            Row.padding({ left: 12, right: 12 });
            // 顶部标题栏：左返回 / 居中标题 / 右完成
            Row.backgroundColor('#000000');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(44);
            Row.height(44);
            Row.justifyContent(FlexAlign.Center);
            Row.onClick((): void => { this.onCancel(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('‹');
            Text.fontSize(28);
            Text.fontColor('#FFFFFF');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('移动和缩放');
            Text.fontSize(17);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#FFFFFF');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(64);
            Row.height(36);
            Row.borderRadius(18);
            Row.backgroundColor('#10B981');
            Row.justifyContent(FlexAlign.Center);
            Row.onClick((): void => { this.finish(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.busy ? '保存中' : '完成');
            Text.fontSize(14);
            Text.fontColor('#FFFFFF');
        }, Text);
        Text.pop();
        Row.pop();
        // 顶部标题栏：左返回 / 居中标题 / 右完成
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 预览区：图片 + 圆形遮罩 + 圆环全部由一个 Canvas 画出来
            Canvas.create(this.canvasContext);
            // 预览区：图片 + 圆形遮罩 + 圆环全部由一个 Canvas 画出来
            Canvas.width('100%');
            // 预览区：图片 + 圆形遮罩 + 圆环全部由一个 Canvas 画出来
            Canvas.layoutWeight(1);
            // 预览区：图片 + 圆形遮罩 + 圆环全部由一个 Canvas 画出来
            Canvas.backgroundColor('#000000');
            // 预览区：图片 + 圆形遮罩 + 圆环全部由一个 Canvas 画出来
            Canvas.onReady((): void => { this.draw(); });
            // 预览区：图片 + 圆形遮罩 + 圆环全部由一个 Canvas 画出来
            Canvas.onAreaChange((oldArea: Area, newArea: Area): void => { this.draw(); });
            globalThis.Gesture.create(GesturePriority.Low);
            GestureGroup.create(GestureMode.Parallel);
            PanGesture.create({ distance: 1 });
            PanGesture.onActionStart((): void => {
                this.startX = this.offsetX;
                this.startY = this.offsetY;
            });
            PanGesture.onActionUpdate((event: PanGestureEvent): void => {
                this.offsetX = this.startX + event.offsetX;
                this.offsetY = this.startY + event.offsetY;
                this.clampOffsets();
                this.draw();
            });
            PanGesture.pop();
            PinchGesture.create();
            PinchGesture.onActionStart((): void => { this.startScale = this.zoom; });
            PinchGesture.onActionUpdate((event: PinchGestureEvent): void => {
                this.zoom = Math.max(1, Math.min(4, this.startScale * event.scale));
                this.clampOffsets();
                this.draw();
            });
            PinchGesture.pop();
            GestureGroup.pop();
            globalThis.Gesture.pop();
        }, Canvas);
        // 预览区：图片 + 圆形遮罩 + 圆环全部由一个 Canvas 画出来
        Canvas.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.height(52);
            Row.justifyContent(FlexAlign.Center);
            Row.backgroundColor('#000000');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('base ' + this.baseW + 'x' + this.baseH + ' canvas ' + Math.round(this.canvasContext.width) + 'x' + Math.round(this.canvasContext.height) + ' zoom ' + this.zoom.toFixed(2));
            Text.fontSize(12);
            Text.fontColor('#B3B3B3');
        }, Text);
        Text.pop();
        Row.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
