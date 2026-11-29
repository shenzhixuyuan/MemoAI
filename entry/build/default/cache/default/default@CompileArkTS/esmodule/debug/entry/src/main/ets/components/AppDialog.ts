if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface AppDialog_Params {
    controller?: CustomDialogController;
    title?: string;
    message?: string;
    cancelText?: string;
    confirmText?: string;
    /** true = 确认按钮用系统红；false = 用主题绿 */
    danger?: boolean;
    onConfirm?: () => void;
}
export class AppDialog extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.controller = undefined;
        this.title = '';
        this.message = '';
        this.cancelText = '取消';
        this.confirmText = '确认';
        this.danger = true;
        this.onConfirm = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: AppDialog_Params) {
        if (params.controller !== undefined) {
            this.controller = params.controller;
        }
        if (params.title !== undefined) {
            this.title = params.title;
        }
        if (params.message !== undefined) {
            this.message = params.message;
        }
        if (params.cancelText !== undefined) {
            this.cancelText = params.cancelText;
        }
        if (params.confirmText !== undefined) {
            this.confirmText = params.confirmText;
        }
        if (params.danger !== undefined) {
            this.danger = params.danger;
        }
        if (params.onConfirm !== undefined) {
            this.onConfirm = params.onConfirm;
        }
    }
    updateStateVars(params: AppDialog_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
    }
    aboutToBeDeleted() {
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private controller?: CustomDialogController;
    setController(ctr: CustomDialogController) {
        this.controller = ctr;
    }
    private title: string;
    private message: string;
    private cancelText: string;
    private confirmText: string;
    /** true = 确认按钮用系统红；false = 用主题绿 */
    private danger: boolean;
    private onConfirm: () => void;
    private close(): void {
        this.controller?.close();
    }
    private confirm(): void {
        this.close();
        this.onConfirm();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width(320);
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(18);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 文案区：标题与正文之间 12vp，整体左右 20vp、上 24vp
            Column.create();
            // 文案区：标题与正文之间 12vp，整体左右 20vp、上 24vp
            Column.width('100%');
            // 文案区：标题与正文之间 12vp，整体左右 20vp、上 24vp
            Column.padding({ left: 20, right: 20, top: 24, bottom: 22 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.title);
            Text.fontSize(17);
            Text.fontWeight(FontWeight.Bold);
            Text.fontColor('#333333');
            Text.lineHeight(24);
            Text.width('100%');
            Text.textAlign(TextAlign.Center);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.message);
            Text.fontSize(14);
            Text.fontColor('#666666');
            Text.lineHeight(21);
            Text.width('100%');
            Text.textAlign(TextAlign.Center);
            Text.margin({ top: 12 });
        }, Text);
        Text.pop();
        // 文案区：标题与正文之间 12vp，整体左右 20vp、上 24vp
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 极细的贯穿分割线（0.5vp = 1px 级别）
            Divider.create();
            // 极细的贯穿分割线（0.5vp = 1px 级别）
            Divider.color('#E5E5EA');
            // 极细的贯穿分割线（0.5vp = 1px 级别）
            Divider.strokeWidth(0.5);
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 按钮区：整体高 50vp，两枚按钮各占一半，中间一根短竖线
            Row.create();
            // 按钮区：整体高 50vp，两枚按钮各占一半，中间一根短竖线
            Row.width('100%');
            // 按钮区：整体高 50vp，两枚按钮各占一半，中间一根短竖线
            Row.height(50);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.layoutWeight(1);
            Row.height(50);
            Row.justifyContent(FlexAlign.Center);
            Row.accessibilityRole(AccessibilityRoleType.BUTTON);
            Row.accessibilityLevel('yes');
            Row.onClick((): void => { this.close(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.cancelText);
            Text.fontSize(16);
            Text.fontColor('#333333');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Divider.create();
            Divider.vertical(true);
            Divider.height(22);
            Divider.strokeWidth(0.5);
            Divider.color('#E5E5EA');
        }, Divider);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.layoutWeight(1);
            Row.height(50);
            Row.justifyContent(FlexAlign.Center);
            Row.accessibilityRole(AccessibilityRoleType.BUTTON);
            Row.accessibilityLevel('yes');
            Row.onClick((): void => { this.confirm(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.confirmText);
            Text.fontSize(16);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(this.danger ? '#FF3B30' : '#059669');
        }, Text);
        Text.pop();
        Row.pop();
        // 按钮区：整体高 50vp，两枚按钮各占一半，中间一根短竖线
        Row.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
}
