if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface CommandHelpView_Params {
}
import { SettingsDivider, SettingsSectionTitle } from "@normalized:N&&&entry/src/main/ets/components/SettingsKit&";
export class CommandHelpView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: CommandHelpView_Params) {
    }
    updateStateVars(params: CommandHelpView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
    }
    aboutToBeDeleted() {
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    /** 一条命令：命令原文（绿色）+ 用法说明（浅灰） */
    commandRow(cmd: string, desc: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 3 });
            Column.width('100%');
            Column.alignItems(HorizontalAlign.Start);
            Column.padding({ left: 16, right: 16, top: 12, bottom: 12 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(cmd);
            Text.fontSize(13);
            Text.fontColor('#059669');
            Text.fontWeight(FontWeight.Medium);
            Text.lineHeight(19);
            Text.width('100%');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(desc);
            Text.fontSize(11);
            Text.fontColor('#8C8C8C');
            Text.lineHeight(17);
            Text.width('100%');
        }, Text);
        Text.pop();
        Column.pop();
    }
    initialRender() {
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
                    let componentCall = new SettingsSectionTitle(this, { title: '在对话句首使用命令' }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/CommandHelpView.ets", line: 26, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            title: '在对话句首使用命令'
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        title: '在对话句首使用命令'
                    });
                }
            }, { name: "SettingsSectionTitle" });
        }
        this.commandRow.bind(this)('记住… / 记一下… / 记下来…', '例如「记住我喜欢简洁的回复」，会直接写进「我的记忆」，不用等 AI 回复。');
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/CommandHelpView.ets", line: 29, col: 9 });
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
        this.commandRow.bind(this)('查看记忆 / 你记住了什么 / 记忆列表 / /memory', '在对话里列出已记住的全部事实。');
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/CommandHelpView.ets", line: 32, col: 9 });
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
        this.commandRow.bind(this)('换个新上下文 / 新开一个会话 / 换个新会话', '以这一句为分界：之后的对话不再携带之前的聊天内容，已记住的事仍然保留。');
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new SettingsDivider(this, {}, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/CommandHelpView.ets", line: 35, col: 9 });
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
        this.commandRow.bind(this)('对话页右上角「清空对话」', '只清空聊天记录，不删除记忆和便签；需二次确认。要清空记忆请用设置里的「清空全部记忆」。');
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('命令要放在句首、直接发在输入框里；只有 /memory 需要加斜杠。');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
            Text.lineHeight(18);
            Text.width('100%');
            Text.padding({ left: 4, right: 4, top: 10 });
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
