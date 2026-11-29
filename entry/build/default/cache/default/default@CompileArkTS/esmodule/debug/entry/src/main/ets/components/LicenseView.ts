if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface LicenseView_Params {
    content?: string;
    failed?: boolean;
}
import util from "@ohos:util";
export class LicenseView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__content = new ObservedPropertySimplePU('', this, "content");
        this.__failed = new ObservedPropertySimplePU(false, this, "failed");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: LicenseView_Params) {
        if (params.content !== undefined) {
            this.content = params.content;
        }
        if (params.failed !== undefined) {
            this.failed = params.failed;
        }
    }
    updateStateVars(params: LicenseView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__content.purgeDependencyOnElmtId(rmElmtId);
        this.__failed.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__content.aboutToBeDeleted();
        this.__failed.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __content: ObservedPropertySimplePU<string>;
    get content() {
        return this.__content.get();
    }
    set content(newValue: string) {
        this.__content.set(newValue);
    }
    private __failed: ObservedPropertySimplePU<boolean>;
    get failed() {
        return this.__failed.get();
    }
    set failed(newValue: boolean) {
        this.__failed.set(newValue);
    }
    aboutToAppear(): void {
        this.load();
    }
    private async load(): Promise<void> {
        try {
            const bytes: Uint8Array = await getContext(this).resourceManager
                .getRawFileContent('THIRD_PARTY_LICENSES.md');
            this.content = util.TextDecoder.create('utf-8').decodeToString(bytes);
        }
        catch (e) {
            this.failed = true;
            this.content = '许可证文件读取失败：' + (e as Error).message;
        }
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 10 });
            Column.width('100%');
            Column.padding(16);
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 8 });
            Row.width('100%');
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width(3);
            Column.height(16);
            Column.backgroundColor('#10B981');
            Column.borderRadius(2);
        }, Column);
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('第三方代码与许可');
            Text.fontSize(13);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#232323');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.content.length > 0 ? this.content : '正在读取…');
            Text.fontSize(12);
            Text.lineHeight(19);
            Text.fontColor('#333333');
            Text.fontFamily('HarmonyOS Sans SC');
            Text.width('100%');
            Text.wordBreak(WordBreak.BREAK_WORD);
            Text.copyOption(CopyOptions.LocalDevice);
            Text.padding({ bottom: 8 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.failed) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('可重新进入本页重试；若仍失败，请检查安装包是否包含 rawfile/THIRD_PARTY_LICENSES.md');
                        Text.fontSize(11);
                        Text.fontColor('#C0584A');
                        Text.lineHeight(17);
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
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
