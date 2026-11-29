if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface LlmSettingsView_Params {
    endpoint?: string;
    apiKey?: string;
    model?: string;
    temperature?: number;
    hint?: string;
}
import { ConfigService } from "@normalized:N&&&entry/src/main/ets/service/ConfigService&";
import type { LlmConfig } from "@normalized:N&&&entry/src/main/ets/service/ConfigService&";
import type common from "@ohos:app.ability.common";
import type Want from "@ohos:app.ability.Want";
export class LlmSettingsView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__endpoint = new ObservedPropertySimplePU('https://api.deepseek.com/v1/chat/completions', this, "endpoint");
        this.__apiKey = new ObservedPropertySimplePU('', this, "apiKey");
        this.__model = new ObservedPropertySimplePU('deepseek-chat', this, "model");
        this.__temperature = new ObservedPropertySimplePU(0.7, this, "temperature");
        this.__hint = new ObservedPropertySimplePU('', this, "hint");
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: LlmSettingsView_Params) {
        if (params.endpoint !== undefined) {
            this.endpoint = params.endpoint;
        }
        if (params.apiKey !== undefined) {
            this.apiKey = params.apiKey;
        }
        if (params.model !== undefined) {
            this.model = params.model;
        }
        if (params.temperature !== undefined) {
            this.temperature = params.temperature;
        }
        if (params.hint !== undefined) {
            this.hint = params.hint;
        }
    }
    updateStateVars(params: LlmSettingsView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__endpoint.purgeDependencyOnElmtId(rmElmtId);
        this.__apiKey.purgeDependencyOnElmtId(rmElmtId);
        this.__model.purgeDependencyOnElmtId(rmElmtId);
        this.__temperature.purgeDependencyOnElmtId(rmElmtId);
        this.__hint.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__endpoint.aboutToBeDeleted();
        this.__apiKey.aboutToBeDeleted();
        this.__model.aboutToBeDeleted();
        this.__temperature.aboutToBeDeleted();
        this.__hint.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __endpoint: ObservedPropertySimplePU<string>;
    get endpoint() {
        return this.__endpoint.get();
    }
    set endpoint(newValue: string) {
        this.__endpoint.set(newValue);
    }
    private __apiKey: ObservedPropertySimplePU<string>;
    get apiKey() {
        return this.__apiKey.get();
    }
    set apiKey(newValue: string) {
        this.__apiKey.set(newValue);
    }
    private __model: ObservedPropertySimplePU<string>;
    get model() {
        return this.__model.get();
    }
    set model(newValue: string) {
        this.__model.set(newValue);
    }
    private __temperature: ObservedPropertySimplePU<number>;
    get temperature() {
        return this.__temperature.get();
    }
    set temperature(newValue: number) {
        this.__temperature.set(newValue);
    }
    private __hint: ObservedPropertySimplePU<string>;
    get hint() {
        return this.__hint.get();
    }
    set hint(newValue: string) {
        this.__hint.set(newValue);
    }
    aboutToAppear(): void {
        ConfigService.getLlmConfig().then((config: LlmConfig): void => {
            this.endpoint = config.endpoint;
            this.apiKey = config.apiKey;
            this.model = config.model;
            this.temperature = config.temperature;
        });
    }
    /** DeepSeek 无公开余额 API，直接拉起浏览器打开控制台 */
    private async openBalancePage(): Promise<void> {
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
        const want: Want = { uri: 'https://platform.deepseek.com/api_keys' };
        await context.startAbility(want);
    }
    private async save(): Promise<void> {
        const config: LlmConfig = {
            endpoint: this.endpoint.trim(),
            apiKey: this.apiKey.trim(),
            model: this.model.trim(),
            temperature: this.temperature
        };
        if (config.endpoint.length === 0 || config.apiKey.length === 0) {
            this.hint = '接口地址和 API Key 不能为空';
            return;
        }
        await ConfigService.setLlmConfig(config);
        this.hint = '已保存（密钥仅存本机）';
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 10 });
            Column.width('100%');
            Column.padding(16);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('接口地址');
            Text.fontSize(12);
            Text.fontColor('#888');
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.endpoint, placeholder: 'OpenAI 兼容 Chat Completions 地址' });
            TextInput.height(40);
            TextInput.fontSize(13);
            TextInput.backgroundColor('#F2F4F3');
            TextInput.borderRadius(8);
            TextInput.border({ width: 0 });
            TextInput.onChange((v: string): void => { this.endpoint = v; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('API Key');
            Text.fontSize(12);
            Text.fontColor('#888');
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.apiKey, placeholder: 'sk-...' });
            TextInput.type(InputType.Password);
            TextInput.height(40);
            TextInput.fontSize(13);
            TextInput.backgroundColor('#F2F4F3');
            TextInput.borderRadius(8);
            TextInput.border({ width: 0 });
            TextInput.onChange((v: string): void => { this.apiKey = v; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('点击查看 API 余额');
            Text.fontSize(12);
            Text.fontColor('#2E5F43');
            Text.margin({ top: -2 });
            Text.onClick((): void => { this.openBalancePage(); });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('模型名');
            Text.fontSize(12);
            Text.fontColor('#888');
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.model, placeholder: 'deepseek-chat' });
            TextInput.height(40);
            TextInput.fontSize(13);
            TextInput.backgroundColor('#F2F4F3');
            TextInput.borderRadius(8);
            TextInput.border({ width: 0 });
            TextInput.onChange((v: string): void => { this.model = v; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('创造性 temperature：' + this.temperature.toFixed(1));
            Text.fontSize(12);
            Text.fontColor('#666');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Slider.create({ value: this.temperature, min: 0, max: 1, step: 0.1 });
            Slider.layoutWeight(1);
            Slider.selectedColor('#4A7C59');
            Slider.trackColor('#E1E8E2');
            Slider.onChange((v: number): void => { this.temperature = v; });
        }, Slider);
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.hint.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.hint);
                        Text.fontSize(12);
                        Text.fontColor('#6A7A5A');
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
            Button.createWithLabel('保存设置');
            Button.width('100%');
            Button.height(36);
            Button.backgroundColor('#5A9E72');
            Button.borderRadius(18);
            Button.margin({ top: 8 });
            Button.onClick((): void => { this.save(); });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('支持 DeepSeek / 通义 / 豆包 等 OpenAI 兼容接口。密钥仅保存在本机，不会上传。');
            Text.fontSize(11);
            Text.fontColor('#AAA');
            Text.margin({ top: 6 });
        }, Text);
        Text.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
