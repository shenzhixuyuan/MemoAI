if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface WebDavView_Params {
    serverUrl?: string;
    username?: string;
    password?: string;
    autoSync?: boolean;
    hint?: string;
    busy?: string;
    lastSyncAt?: number;
    service?: WebDavService;
}
import { ConfigService } from "@normalized:N&&&entry/src/main/ets/service/ConfigService&";
import type { WebDavConfig } from "@normalized:N&&&entry/src/main/ets/service/ConfigService&";
import { WebDavService } from "@normalized:N&&&entry/src/main/ets/service/WebDavService&";
export class WebDavView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__serverUrl = new ObservedPropertySimplePU('', this, "serverUrl");
        this.__username = new ObservedPropertySimplePU('', this, "username");
        this.__password = new ObservedPropertySimplePU('', this, "password");
        this.__autoSync = new ObservedPropertySimplePU(false, this, "autoSync");
        this.__hint = new ObservedPropertySimplePU('', this, "hint");
        this.__busy = new ObservedPropertySimplePU('', this, "busy");
        this.__lastSyncAt = new ObservedPropertySimplePU(0, this, "lastSyncAt");
        this.service = new WebDavService();
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: WebDavView_Params) {
        if (params.serverUrl !== undefined) {
            this.serverUrl = params.serverUrl;
        }
        if (params.username !== undefined) {
            this.username = params.username;
        }
        if (params.password !== undefined) {
            this.password = params.password;
        }
        if (params.autoSync !== undefined) {
            this.autoSync = params.autoSync;
        }
        if (params.hint !== undefined) {
            this.hint = params.hint;
        }
        if (params.busy !== undefined) {
            this.busy = params.busy;
        }
        if (params.lastSyncAt !== undefined) {
            this.lastSyncAt = params.lastSyncAt;
        }
        if (params.service !== undefined) {
            this.service = params.service;
        }
    }
    updateStateVars(params: WebDavView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__serverUrl.purgeDependencyOnElmtId(rmElmtId);
        this.__username.purgeDependencyOnElmtId(rmElmtId);
        this.__password.purgeDependencyOnElmtId(rmElmtId);
        this.__autoSync.purgeDependencyOnElmtId(rmElmtId);
        this.__hint.purgeDependencyOnElmtId(rmElmtId);
        this.__busy.purgeDependencyOnElmtId(rmElmtId);
        this.__lastSyncAt.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__serverUrl.aboutToBeDeleted();
        this.__username.aboutToBeDeleted();
        this.__password.aboutToBeDeleted();
        this.__autoSync.aboutToBeDeleted();
        this.__hint.aboutToBeDeleted();
        this.__busy.aboutToBeDeleted();
        this.__lastSyncAt.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __serverUrl: ObservedPropertySimplePU<string>;
    get serverUrl() {
        return this.__serverUrl.get();
    }
    set serverUrl(newValue: string) {
        this.__serverUrl.set(newValue);
    }
    private __username: ObservedPropertySimplePU<string>;
    get username() {
        return this.__username.get();
    }
    set username(newValue: string) {
        this.__username.set(newValue);
    }
    private __password: ObservedPropertySimplePU<string>;
    get password() {
        return this.__password.get();
    }
    set password(newValue: string) {
        this.__password.set(newValue);
    }
    private __autoSync: ObservedPropertySimplePU<boolean>;
    get autoSync() {
        return this.__autoSync.get();
    }
    set autoSync(newValue: boolean) {
        this.__autoSync.set(newValue);
    }
    private __hint: ObservedPropertySimplePU<string>;
    get hint() {
        return this.__hint.get();
    }
    set hint(newValue: string) {
        this.__hint.set(newValue);
    }
    private __busy: ObservedPropertySimplePU<string>;
    get busy() {
        return this.__busy.get();
    }
    set busy(newValue: string) {
        this.__busy.set(newValue);
    }
    private __lastSyncAt: ObservedPropertySimplePU<number>;
    get lastSyncAt() {
        return this.__lastSyncAt.get();
    }
    set lastSyncAt(newValue: number) {
        this.__lastSyncAt.set(newValue);
    }
    private service: WebDavService;
    aboutToAppear(): void {
        ConfigService.getWebDavConfig().then((config: WebDavConfig): void => {
            this.serverUrl = config.serverUrl;
            this.username = config.username;
            this.password = config.password;
            this.autoSync = config.autoSync;
            this.lastSyncAt = config.lastSyncAt;
        });
    }
    private async save(): Promise<void> {
        const config: WebDavConfig = {
            serverUrl: this.serverUrl.trim(),
            username: this.username.trim(),
            password: this.password,
            autoSync: this.autoSync,
            lastSyncAt: this.lastSyncAt
        };
        if (config.serverUrl.length === 0) {
            this.hint = '请填写服务器地址';
            return;
        }
        await ConfigService.setWebDavConfig(config);
        this.hint = '已保存（密码仅存本机）';
    }
    private async test(): Promise<void> {
        await this.save();
        this.busy = '正在测试连接…';
        this.hint = '';
        try {
            const config: WebDavConfig = await ConfigService.getWebDavConfig();
            this.hint = await this.service.testConnection(config);
        }
        catch (e) {
            this.hint = (e as Error).message;
        }
        finally {
            this.busy = '';
        }
    }
    private async upload(): Promise<void> {
        await this.save();
        this.busy = '正在上传快照…';
        this.hint = '';
        try {
            this.hint = await this.service.upload();
            this.lastSyncAt = Date.now();
        }
        catch (e) {
            this.hint = (e as Error).message;
        }
        finally {
            this.busy = '';
        }
    }
    private async download(): Promise<void> {
        await this.save();
        this.busy = '正在恢复快照…';
        this.hint = '';
        try {
            this.hint = await this.service.download();
            this.lastSyncAt = Date.now();
        }
        catch (e) {
            this.hint = (e as Error).message;
        }
        finally {
            this.busy = '';
        }
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 10 });
            Column.width('100%');
            Column.padding(16);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('服务器地址');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.serverUrl, placeholder: 'https://dav.example.com/dav/' });
            TextInput.height(40);
            TextInput.fontSize(14);
            TextInput.backgroundColor('#FFFFFF');
            TextInput.borderRadius(10);
            TextInput.border({ width: 1, color: '#E5E5E5' });
            TextInput.padding({ left: 12, right: 12 });
            TextInput.onChange((v: string): void => { this.serverUrl = v; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('用户名');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.username, placeholder: '账号邮箱' });
            TextInput.height(40);
            TextInput.fontSize(14);
            TextInput.backgroundColor('#FFFFFF');
            TextInput.borderRadius(10);
            TextInput.border({ width: 1, color: '#E5E5E5' });
            TextInput.padding({ left: 12, right: 12 });
            TextInput.onChange((v: string): void => { this.username = v; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('密码 / 应用密码');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.password, placeholder: '应用专用密码' });
            TextInput.type(InputType.Password);
            TextInput.height(40);
            TextInput.fontSize(14);
            TextInput.backgroundColor('#FFFFFF');
            TextInput.borderRadius(10);
            TextInput.border({ width: 1, color: '#E5E5E5' });
            TextInput.padding({ left: 12, right: 12 });
            TextInput.onChange((v: string): void => { this.password = v; });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width('100%');
            Row.padding(12);
            Row.backgroundColor('#FFFFFF');
            Row.borderRadius(16);
            Row.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
            Row.justifyContent(FlexAlign.SpaceBetween);
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 2 });
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('进入应用时自动上传');
            Text.fontSize(14);
            Text.fontColor('#333');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('仅本地数据变化时建议开启');
            Text.fontSize(11);
            Text.fontColor('#B3B3B3');
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Toggle.create({ type: ToggleType.Switch, isOn: this.autoSync });
            Toggle.onChange((v: boolean): void => { this.autoSync = v; this.save(); });
        }, Toggle);
        Toggle.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 10 });
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('测试连接');
            Button.layoutWeight(1);
            Button.height(36);
            Button.backgroundColor('#FFFFFF');
            Button.borderRadius(18);
            Button.fontColor('#059669');
            Button.onClick((): void => { this.test(); });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('保存设置');
            Button.layoutWeight(1);
            Button.height(36);
            Button.backgroundColor('#FFFFFF');
            Button.borderRadius(18);
            Button.fontColor('#059669');
            Button.onClick((): void => { this.save(); });
        }, Button);
        Button.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 10 });
            Row.width('100%');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('上传到云端');
            Button.layoutWeight(1);
            Button.height(38);
            Button.backgroundColor('#10B981');
            Button.borderRadius(19);
            Button.fontColor('#FFFFFF');
            Button.onClick((): void => { this.upload(); });
        }, Button);
        Button.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Button.createWithLabel('从云端恢复');
            Button.layoutWeight(1);
            Button.height(38);
            Button.backgroundColor('#FFFFFF');
            Button.borderRadius(19);
            Button.fontColor('#D9483B');
            Button.border({ width: 1, color: '#D9483B' });
            Button.onClick((): void => { this.download(); });
        }, Button);
        Button.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.lastSyncAt > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('最近同步：' + new Date(this.lastSyncAt).toLocaleString());
                        Text.fontSize(11);
                        Text.fontColor('#B3B3B3');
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
            If.create();
            if (this.busy.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.busy);
                        Text.fontSize(12);
                        Text.fontColor('#8C8C8C');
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
            If.create();
            if (this.hint.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.hint);
                        Text.fontSize(12);
                        Text.fontColor('#10B981');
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
            Text.create('采用云端快照模式：上传会把本机记忆/便签/对话打包成一个 JSON 文件覆盖云端；恢复会用云端快照覆盖本机数据。恢复前请先上传备份当前数据。');
            Text.fontSize(11);
            Text.fontColor('#B3B3B3');
            Text.margin({ top: 8 });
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
