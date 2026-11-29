if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface VoiceSettingsView_Params {
    config?: VoiceConfig;
    previewing?: boolean;
    maleStatus?: string;
    downloading?: boolean;
    downloadPercent?: number;
    voiceVersion?: number;
    speech?: SpeechService;
    previewTimer?: number;
}
import { VoiceService, VOICE_PERSON_FEMALE, VOICE_PERSON_MALE, VOICE_INSTALLED, VOICE_DOWNLOADABLE, VOICE_UNAVAILABLE, VOICE_UNKNOWN } from "@normalized:N&&&entry/src/main/ets/service/VoiceService&";
import type { VoiceConfig } from "@normalized:N&&&entry/src/main/ets/service/VoiceService&";
import { SpeechService } from "@normalized:N&&&entry/src/main/ets/service/SpeechService&";
import { OptionRow, SettingsDivider, SettingsSectionTitle } from "@normalized:N&&&entry/src/main/ets/components/SettingsKit&";
export class VoiceSettingsView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__config = new ObservedPropertyObjectPU({ person: VOICE_PERSON_FEMALE, speed: 1.0 }, this, "config");
        this.__previewing = new ObservedPropertySimplePU(false, this, "previewing");
        this.__maleStatus = new ObservedPropertySimplePU('', this, "maleStatus");
        this.__downloading = new ObservedPropertySimplePU(false, this, "downloading");
        this.__downloadPercent = new ObservedPropertySimplePU(0, this, "downloadPercent");
        this.__voiceVersion = this.createStorageLink(VoiceService.VERSION_KEY, 0, "voiceVersion");
        this.speech = new SpeechService();
        this.previewTimer = -1;
        this.setInitiallyProvidedValue(params);
        this.declareWatch("voiceVersion", this.reload);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: VoiceSettingsView_Params) {
        if (params.config !== undefined) {
            this.config = params.config;
        }
        if (params.previewing !== undefined) {
            this.previewing = params.previewing;
        }
        if (params.maleStatus !== undefined) {
            this.maleStatus = params.maleStatus;
        }
        if (params.downloading !== undefined) {
            this.downloading = params.downloading;
        }
        if (params.downloadPercent !== undefined) {
            this.downloadPercent = params.downloadPercent;
        }
        if (params.speech !== undefined) {
            this.speech = params.speech;
        }
        if (params.previewTimer !== undefined) {
            this.previewTimer = params.previewTimer;
        }
    }
    updateStateVars(params: VoiceSettingsView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__config.purgeDependencyOnElmtId(rmElmtId);
        this.__previewing.purgeDependencyOnElmtId(rmElmtId);
        this.__maleStatus.purgeDependencyOnElmtId(rmElmtId);
        this.__downloading.purgeDependencyOnElmtId(rmElmtId);
        this.__downloadPercent.purgeDependencyOnElmtId(rmElmtId);
        this.__voiceVersion.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__config.aboutToBeDeleted();
        this.__previewing.aboutToBeDeleted();
        this.__maleStatus.aboutToBeDeleted();
        this.__downloading.aboutToBeDeleted();
        this.__downloadPercent.aboutToBeDeleted();
        this.__voiceVersion.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __config: ObservedPropertyObjectPU<VoiceConfig>;
    get config() {
        return this.__config.get();
    }
    set config(newValue: VoiceConfig) {
        this.__config.set(newValue);
    }
    private __previewing: ObservedPropertySimplePU<boolean>;
    get previewing() {
        return this.__previewing.get();
    }
    set previewing(newValue: boolean) {
        this.__previewing.set(newValue);
    }
    /** 男声音色包状态：INSTALLED / GA（可下载）/ EOM（不支持）/ UNKNOWN（查不到） */
    private __maleStatus: ObservedPropertySimplePU<string>;
    get maleStatus() {
        return this.__maleStatus.get();
    }
    set maleStatus(newValue: string) {
        this.__maleStatus.set(newValue);
    }
    private __downloading: ObservedPropertySimplePU<boolean>;
    get downloading() {
        return this.__downloading.get();
    }
    set downloading(newValue: boolean) {
        this.__downloading.set(newValue);
    }
    private __downloadPercent: ObservedPropertySimplePU<number>;
    get downloadPercent() {
        return this.__downloadPercent.get();
    }
    set downloadPercent(newValue: number) {
        this.__downloadPercent.set(newValue);
    }
    private __voiceVersion: ObservedPropertyAbstractPU<number>;
    get voiceVersion() {
        return this.__voiceVersion.get();
    }
    set voiceVersion(newValue: number) {
        this.__voiceVersion.set(newValue);
    }
    private speech: SpeechService;
    /** 试听计时器：TTS 的 onComplete 是「合成完成」而不是「播放完毕」，只能按时长估算 */
    private previewTimer: number;
    aboutToAppear(): void {
        this.reload();
        this.checkMale();
        // 注意：不要用 onState('') 收尾 —— 合成完成回调远早于播放结束，按钮会瞬间弹回「试听」
        this.speech.onNotice = (text: string): void => {
            this.previewing = false;
            this.getUIContext().getPromptAction().showToast({ message: text, duration: 2200 });
        };
    }
    /** 查询男声音色包是否已下载：决定点「男声」时是直接切换还是先下载 */
    private async checkMale(): Promise<void> {
        const status: string = await VoiceService.statusOf(VOICE_PERSON_MALE);
        this.maleStatus = status;
    }
    aboutToDisappear(): void {
        this.clearTimer();
        this.speech.release();
    }
    private clearTimer(): void {
        if (this.previewTimer >= 0) {
            clearTimeout(this.previewTimer);
            this.previewTimer = -1;
        }
    }
    reload(): void {
        VoiceService.get().then((c: VoiceConfig): void => {
            this.config = c;
        });
    }
    private async save(next: VoiceConfig): Promise<void> {
        this.config = next;
        await VoiceService.save(next);
    }
    private setPerson(value: string): void {
        const person: number = Number(value) === VOICE_PERSON_MALE ? VOICE_PERSON_MALE : VOICE_PERSON_FEMALE;
        if (person === VOICE_PERSON_FEMALE) {
            this.stopPreview();
            this.save({ person: person, speed: this.config.speed });
            return;
        }
        this.pickMale();
    }
    /**
     * 选男声：已下载就切换；没下载就先下载音色包（系统级下载，进度显示在卡片里），
     * 下载成功再切换并提示试听。这样就不会出现"选了男声、一播放却提示没下载"的死结。
     */
    private async pickMale(): Promise<void> {
        if (this.downloading) {
            return;
        }
        this.stopPreview();
        if (this.maleStatus === VOICE_INSTALLED) {
            await this.save({ person: VOICE_PERSON_MALE, speed: this.config.speed });
            return;
        }
        if (this.maleStatus === VOICE_UNAVAILABLE) {
            this.toast('当前系统不支持男声，仅可使用女声');
            return;
        }
        if (this.maleStatus === VOICE_UNKNOWN) {
            // 查不到状态（系统旧版本/引擎忙）：不阻塞用户，先切过去，播放时若不可用会有明确提示
            await this.save({ person: VOICE_PERSON_MALE, speed: this.config.speed });
            return;
        }
        this.downloading = true;
        this.downloadPercent = 0;
        const ok: boolean = await VoiceService.ensure(VOICE_PERSON_MALE, (p: number): void => {
            if (p > this.downloadPercent) {
                this.downloadPercent = p;
            }
        });
        this.downloading = false;
        if (ok) {
            this.maleStatus = VOICE_INSTALLED;
            await this.save({ person: VOICE_PERSON_MALE, speed: this.config.speed });
            this.toast('男声已就绪，点「试听」听听看');
        }
        else {
            this.maleStatus = await VoiceService.statusOf(VOICE_PERSON_MALE);
            this.toast('男声下载失败，请检查网络后重试');
        }
    }
    private toast(text: string): void {
        this.getUIContext().getPromptAction().showToast({ message: text, duration: 2200 });
    }
    private stopPreview(): void {
        if (this.previewing) {
            this.speech.stopSpeak();
            this.clearTimer();
            this.previewing = false;
        }
    }
    /** 卡片下方的动态说明：把"男声要不要下载"直接说清楚 */
    private noteText(): string {
        if (this.downloading) {
            return '正在下载男声音色包，请保持网络连接，完成后会自动切换。';
        }
        if (this.maleStatus === VOICE_UNAVAILABLE) {
            return '当前系统不支持男声音色，只能使用女声。音色与语速只影响点「播放」时的朗读。';
        }
        if (this.maleStatus === VOICE_DOWNLOADABLE) {
            return '男声音色包还没下载：点「男声」会自动下载一次（需联网），之后即可离线使用。';
        }
        return '音色与语速只影响点「播放」时的朗读，不影响文字聊天。';
    }
    /** 语速档位用字符串 id 表示，避免 1.0/1 这种浮点转字符串后比不上的问题 */
    private speedId(): string {
        if (this.config.speed >= 1.1) {
            return 'fast';
        }
        if (this.config.speed <= 0.95) {
            return 'slow';
        }
        return 'normal';
    }
    private setSpeed(value: string): void {
        let speed: number = 1.0;
        if (value === 'slow') {
            speed = 0.9;
        }
        if (value === 'fast') {
            speed = 1.15;
        }
        this.save({ person: this.config.person, speed: speed });
    }
    /** 试听：用当前音色朗读一句示例，再点一次停止 */
    private async preview(): Promise<void> {
        if (this.downloading) {
            this.toast('音色包还在下载，稍等一下再试听');
            return;
        }
        if (this.previewing) {
            this.speech.stopSpeak();
            this.clearTimer();
            this.previewing = false;
            return;
        }
        const sample: string = '你好，我是你的 AI 助手。以后我会用这个声音，为你朗读回复。';
        this.previewing = true;
        this.clearTimer();
        // 按字数估算播放时长（中文约 5 字/秒），到点自动收起「停止」态
        this.previewTimer = setTimeout((): void => {
            this.previewing = false;
            this.previewTimer = -1;
        }, Math.min(20000, Math.max(2000, sample.length * 220)));
        try {
            await this.speech.speak(sample);
        }
        catch (e) {
            this.clearTimer();
            this.previewing = false;
            this.getUIContext().getPromptAction().showToast({
                message: '试听失败：' + (e as Error).message, duration: 2200
            });
        }
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.layoutWeight(1);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Scroll.create();
            Scroll.width('100%');
            Scroll.layoutWeight(1);
            Scroll.align(Alignment.Top);
            Scroll.scrollBar(BarState.Off);
        }, Scroll);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding({ left: 16, right: 16, top: 12, bottom: 104 });
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.padding({ bottom: 4 });
            Column.backgroundColor('#FFFFFF');
            Column.borderRadius(16);
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsSectionTitle(this, { title: '播放音色' }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/VoiceSettingsView.ets", line: 192, col: 11 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '播放音色'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '播放音色'
                    });
                }
            }, { name: "SettingsSectionTitle" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new OptionRow(this, {
                        label: '音色',
                        options: [String(VOICE_PERSON_FEMALE), String(VOICE_PERSON_MALE)],
                        labels: ['女声', '男声'],
                        selected: String(this.config.person),
                        onSelect: (v: string): void => { this.setPerson(v); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/VoiceSettingsView.ets", line: 193, col: 11 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '音色',
                            options: [String(VOICE_PERSON_FEMALE), String(VOICE_PERSON_MALE)],
                            labels: ['女声', '男声'],
                            selected: String(this.config.person),
                            onSelect: (v: string): void => { this.setPerson(v); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '音色',
                        options: [String(VOICE_PERSON_FEMALE), String(VOICE_PERSON_MALE)],
                        labels: ['女声', '男声'],
                        selected: String(this.config.person)
                    });
                }
            }, { name: "OptionRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/VoiceSettingsView.ets", line: 200, col: 11 });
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
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 下载进度：点「男声」时若音色包没下载，进度就地显示在音色行下方
            if (this.downloading) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create({ space: 10 });
                        Row.width('100%');
                        Row.padding({ left: 16, right: 16, bottom: 12 });
                        Row.alignItems(VerticalAlign.Center);
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Stack.create({ alignContent: Alignment.Start });
                        Stack.layoutWeight(1);
                        Stack.height(4);
                    }, Stack);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                        Row.height(4);
                        Row.borderRadius(2);
                        Row.backgroundColor('#EDEDED');
                    }, Row);
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width(this.downloadPercent + '%');
                        Row.height(4);
                        Row.borderRadius(2);
                        Row.backgroundColor('#10B981');
                    }, Row);
                    Row.pop();
                    Stack.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(this.downloadPercent + '%');
                        Text.fontSize(11);
                        Text.fontColor('#8C8C8C');
                        Text.width(36);
                        Text.textAlign(TextAlign.End);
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
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new OptionRow(this, {
                        label: '语速',
                        options: ['slow', 'normal', 'fast'],
                        labels: ['稍慢', '标准', '稍快'],
                        selected: this.speedId(),
                        onSelect: (v: string): void => { this.setSpeed(v); }
                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/VoiceSettingsView.ets", line: 217, col: 11 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            label: '语速',
                            options: ['slow', 'normal', 'fast'],
                            labels: ['稍慢', '标准', '稍快'],
                            selected: this.speedId(),
                            onSelect: (v: string): void => { this.setSpeed(v); }
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        label: '语速',
                        options: ['slow', 'normal', 'fast'],
                        labels: ['稍慢', '标准', '稍快'],
                        selected: this.speedId()
                    });
                }
            }, { name: "OptionRow" });
        }
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/VoiceSettingsView.ets", line: 224, col: 11 });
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
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 试听行：左侧说明，右侧绿色胶囊按钮，和卡片其它行同一套内边距
            Row.create({ space: 12 });
            // 试听行：左侧说明，右侧绿色胶囊按钮，和卡片其它行同一套内边距
            Row.width('100%');
            // 试听行：左侧说明，右侧绿色胶囊按钮，和卡片其它行同一套内边距
            Row.constraintSize({ minHeight: 54 });
            // 试听行：左侧说明，右侧绿色胶囊按钮，和卡片其它行同一套内边距
            Row.padding({ left: 16, right: 16, top: 8, bottom: 10 });
            // 试听行：左侧说明，右侧绿色胶囊按钮，和卡片其它行同一套内边距
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 3 });
            Column.layoutWeight(1);
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('试听');
            Text.fontSize(14);
            Text.fontColor('#232323');
            Text.lineHeight(20);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('用当前音色朗读一句示例');
            Text.fontSize(11);
            Text.fontColor('#9A9A9A');
            Text.lineHeight(16);
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 4 });
            Row.height(36);
            Row.constraintSize({ minWidth: 76 });
            Row.padding({ left: 14, right: 14 });
            Row.justifyContent(FlexAlign.Center);
            Row.backgroundColor(this.downloading ? '#F3F4F4' : (this.previewing ? '#FBEEEC' : '#ECFDF5'));
            Row.borderRadius(18);
            Row.onClick((): void => { this.preview(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.downloading ? '下载中' : (this.previewing ? '停止' : '试听'));
            Text.fontSize(13);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor(this.downloading ? '#B3B3B3' : (this.previewing ? '#C0584A' : '#2E5F43'));
        }, Text);
        Text.pop();
        Row.pop();
        // 试听行：左侧说明，右侧绿色胶囊按钮，和卡片其它行同一套内边距
        Row.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.noteText());
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
            Text.lineHeight(18);
            Text.width('100%');
            Text.padding({ left: 4, right: 4, top: 10 });
        }, Text);
        Text.pop();
        Column.pop();
        Scroll.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
