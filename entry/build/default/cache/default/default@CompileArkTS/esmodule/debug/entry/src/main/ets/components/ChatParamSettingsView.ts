if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface ChatParamSettingsView_Params {
    temperature?: number;
    modelName?: string;
    tempSupported?: boolean;
    version?: number;
}
interface LevelRow_Params {
    name?: string;
    badge?: string;
    summary?: string;
    selected?: boolean;
    onTap?: () => void;
}
import { ChatParamService, THINKING_LEVELS, levelIndexOf, temperatureHint, roundTemp, effortFor, TEMP_MIN, TEMP_MAX, EXTRACT_TEMPERATURE } from "@normalized:N&&&entry/src/main/ets/service/ChatParamService&";
import type { ThinkingLevel } from "@normalized:N&&&entry/src/main/ets/service/ChatParamService&";
import { uiFont } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
import { ModelCapability } from "@normalized:N&&&entry/src/main/ets/service/ModelCapability&";
class LevelRow extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__name = new SynchedPropertySimpleOneWayPU(params.name, this, "name");
        this.__badge = new SynchedPropertySimpleOneWayPU(params.badge, this, "badge");
        this.__summary = new SynchedPropertySimpleOneWayPU(params.summary, this, "summary");
        this.__selected = new SynchedPropertySimpleOneWayPU(params.selected, this, "selected");
        this.onTap = (): void => { };
        this.setInitiallyProvidedValue(params);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: LevelRow_Params) {
        if (params.name === undefined) {
            this.__name.set('');
        }
        if (params.badge === undefined) {
            this.__badge.set('');
        }
        if (params.summary === undefined) {
            this.__summary.set('');
        }
        if (params.selected === undefined) {
            this.__selected.set(false);
        }
        if (params.onTap !== undefined) {
            this.onTap = params.onTap;
        }
    }
    updateStateVars(params: LevelRow_Params) {
        this.__name.reset(params.name);
        this.__badge.reset(params.badge);
        this.__summary.reset(params.summary);
        this.__selected.reset(params.selected);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__name.purgeDependencyOnElmtId(rmElmtId);
        this.__badge.purgeDependencyOnElmtId(rmElmtId);
        this.__summary.purgeDependencyOnElmtId(rmElmtId);
        this.__selected.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__name.aboutToBeDeleted();
        this.__badge.aboutToBeDeleted();
        this.__summary.aboutToBeDeleted();
        this.__selected.aboutToBeDeleted();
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
    private __badge: SynchedPropertySimpleOneWayPU<string>;
    get badge() {
        return this.__badge.get();
    }
    set badge(newValue: string) {
        this.__badge.set(newValue);
    }
    private __summary: SynchedPropertySimpleOneWayPU<string>;
    get summary() {
        return this.__summary.get();
    }
    set summary(newValue: string) {
        this.__summary.set(newValue);
    }
    private __selected: SynchedPropertySimpleOneWayPU<boolean>;
    get selected() {
        return this.__selected.get();
    }
    set selected(newValue: boolean) {
        this.__selected.set(newValue);
    }
    private onTap: () => void;
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 10 });
            Row.width('100%');
            Row.constraintSize({ minHeight: 44 });
            Row.padding({ left: 16, right: 16, top: 8, bottom: 8 });
            Row.alignItems(VerticalAlign.Center);
            Row.onClick((): void => { this.onTap(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 2 });
            Column.layoutWeight(1);
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 8 });
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.name);
            Text.fontSize(uiFont(14));
            Text.fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal);
            Text.fontColor(this.selected ? '#2E5F43' : '#232323');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.badge);
            Text.fontSize(uiFont(11));
            Text.fontColor(this.selected ? '#059669' : '#B3B3B3');
            Text.padding({ left: 6, right: 6, top: 1, bottom: 1 });
            Text.backgroundColor(this.selected ? '#ECFDF5' : '#F5F7F6');
            Text.borderRadius(6);
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.summary);
            Text.fontSize(uiFont(11));
            Text.fontColor('#8C8C8C');
            Text.lineHeight(uiFont(16));
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 勾选态用实心圆点，未选留空心圈：比文字「已选」更快扫读
            Stack.create();
            // 勾选态用实心圆点，未选留空心圈：比文字「已选」更快扫读
            Stack.width(20);
            // 勾选态用实心圆点，未选留空心圈：比文字「已选」更快扫读
            Stack.height(20);
            // 勾选态用实心圆点，未选留空心圈：比文字「已选」更快扫读
            Stack.borderRadius(10);
            // 勾选态用实心圆点，未选留空心圈：比文字「已选」更快扫读
            Stack.border({ width: 1.5, color: this.selected ? '#10B981' : '#D6DBD8' });
        }, Stack);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.selected) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width(10);
                        Column.height(10);
                        Column.borderRadius(5);
                        Column.backgroundColor('#10B981');
                    }, Column);
                    Column.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        // 勾选态用实心圆点，未选留空心圈：比文字「已选」更快扫读
        Stack.pop();
        Row.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
export class ChatParamSettingsView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__temperature = new ObservedPropertySimplePU(0.7, this, "temperature");
        this.__modelName = new ObservedPropertySimplePU('', this, "modelName");
        this.__tempSupported = new ObservedPropertySimplePU(true, this, "tempSupported");
        this.__version = this.createStorageLink(ChatParamService.VERSION_KEY, 0, "version");
        this.setInitiallyProvidedValue(params);
        this.declareWatch("version", this.reload);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: ChatParamSettingsView_Params) {
        if (params.temperature !== undefined) {
            this.temperature = params.temperature;
        }
        if (params.modelName !== undefined) {
            this.modelName = params.modelName;
        }
        if (params.tempSupported !== undefined) {
            this.tempSupported = params.tempSupported;
        }
    }
    updateStateVars(params: ChatParamSettingsView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__temperature.purgeDependencyOnElmtId(rmElmtId);
        this.__modelName.purgeDependencyOnElmtId(rmElmtId);
        this.__tempSupported.purgeDependencyOnElmtId(rmElmtId);
        this.__version.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__temperature.aboutToBeDeleted();
        this.__modelName.aboutToBeDeleted();
        this.__tempSupported.aboutToBeDeleted();
        this.__version.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __temperature: ObservedPropertySimplePU<number>;
    get temperature() {
        return this.__temperature.get();
    }
    set temperature(newValue: number) {
        this.__temperature.set(newValue);
    }
    /** 当前模型名 + 它到底吃不吃 temperature：换成推理模型要让用户看见「这档不生效」 */
    private __modelName: ObservedPropertySimplePU<string>;
    get modelName() {
        return this.__modelName.get();
    }
    set modelName(newValue: string) {
        this.__modelName.set(newValue);
    }
    private __tempSupported: ObservedPropertySimplePU<boolean>;
    get tempSupported() {
        return this.__tempSupported.get();
    }
    set tempSupported(newValue: boolean) {
        this.__tempSupported.set(newValue);
    }
    private __version: ObservedPropertyAbstractPU<number>;
    get version() {
        return this.__version.get();
    }
    set version(newValue: number) {
        this.__version.set(newValue);
    }
    aboutToAppear(): void {
        this.reload();
    }
    async reload(): Promise<void> {
        this.temperature = await ChatParamService.temperature();
        this.modelName = await ChatParamService.activeModel();
        this.tempSupported = ModelCapability.supportsTemperature(this.modelName);
    }
    private async pickLevel(index: number): Promise<void> {
        await ChatParamService.setLevel(index);
        await this.reload();
    }
    private async moveTemperature(value: number): Promise<void> {
        const next: number = roundTemp(value);
        if (next === this.temperature) {
            return; // 拖动时同一档位会重复回调，不重复写库
        }
        this.temperature = next;
        await ChatParamService.setTemperature(next);
    }
    private levelName(): string {
        const i: number = levelIndexOf(this.temperature);
        return i >= 0 ? THINKING_LEVELS[i].name : '自定义';
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Stack.create({ alignContent: Alignment.Top });
            Stack.width('100%');
        }, Stack);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 12 });
            Column.width('100%');
            Column.padding({ left: 16, right: 16, top: 4, bottom: 16 });
            Column.alignItems(HorizontalAlign.Start);
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // ---------- 思考强度 ----------
            Column.create({ space: 0 });
            // ---------- 思考强度 ----------
            Column.width('100%');
            // ---------- 思考强度 ----------
            Column.padding({ bottom: 6 });
            // ---------- 思考强度 ----------
            Column.backgroundColor('#FFFFFF');
            // ---------- 思考强度 ----------
            Column.borderRadius(16);
            // ---------- 思考强度 ----------
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 6 });
            Row.width('100%');
            Row.padding({ left: 16, right: 16, top: 12, bottom: 2 });
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('思考强度');
            Text.fontSize(uiFont(13));
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#232323');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.tempSupported ? '温度档位' : '推理档位');
            Text.fontSize(uiFont(11));
            Text.fontColor('#8C8C8C');
            Text.padding({ left: 6, right: 6, top: 1, bottom: 1 });
            Text.backgroundColor('#F2F4F3');
            Text.borderRadius(6);
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('当前：' + this.levelName());
            Text.fontSize(uiFont(11));
            Text.fontColor('#8C8C8C');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.tempSupported
                ? '这四档就是四个常用温度值，不是推理模型的 reasoning effort。越高越发散、越敢联想；' +
                    '越低越稳、越贴事实。选档位 = 把下面的温度设为它的值。'
                : '这四档是推理强度（reasoning_effort），不是温度。越高想得越久、越敢联想；' +
                    '越低越快、越贴事实。选档位 = 设定下方那个参数。');
            Text.fontSize(uiFont(11));
            Text.fontColor('#8C8C8C');
            Text.lineHeight(uiFont(17));
            Text.width('100%');
            Text.padding({ left: 16, right: 16, bottom: 6 });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const level = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Column.create();
                    Column.width('100%');
                }, Column);
                {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        if (isInitialRender) {
                            let componentCall = new LevelRow(this, {
                                name: level.name,
                                badge: this.tempSupported ? '温度 ' + level.temperature.toFixed(1) : '推理 ' + effortFor(level.temperature),
                                summary: level.summary,
                                selected: levelIndexOf(this.temperature) === index,
                                onTap: (): void => { this.pickLevel(index); }
                            }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ChatParamSettingsView.ets", line: 124, col: 15 });
                            ViewPU.create(componentCall);
                            let paramsLambda = () => {
                                return {
                                    name: level.name,
                                    badge: this.tempSupported ? '温度 ' + level.temperature.toFixed(1) : '推理 ' + effortFor(level.temperature),
                                    summary: level.summary,
                                    selected: levelIndexOf(this.temperature) === index,
                                    onTap: (): void => { this.pickLevel(index); }
                                };
                            };
                            componentCall.paramsGenerator_ = paramsLambda;
                        }
                        else {
                            this.updateStateVarsOfChildByElmtId(elmtId, {
                                name: level.name,
                                badge: this.tempSupported ? '温度 ' + level.temperature.toFixed(1) : '推理 ' + effortFor(level.temperature),
                                summary: level.summary,
                                selected: levelIndexOf(this.temperature) === index
                            });
                        }
                    }, { name: "LevelRow" });
                }
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    If.create();
                    if (index < THINKING_LEVELS.length - 1) {
                        this.ifElseBranchUpdateFunction(0, () => {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Divider.create();
                                Divider.color('#F2F4F3');
                                Divider.strokeWidth(0.5);
                                Divider.margin({ left: 16, right: 16 });
                            }, Divider);
                        });
                    }
                    else {
                        this.ifElseBranchUpdateFunction(1, () => {
                        });
                    }
                }, If);
                If.pop();
                Column.pop();
            };
            this.forEachUpdateFunction(elmtId, THINKING_LEVELS, forEachItemGenFunction, (level: ThinkingLevel, index: number) => level.name + '_' + String(levelIndexOf(this.temperature) === index), true, true);
        }, ForEach);
        ForEach.pop();
        // ---------- 思考强度 ----------
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // ---------- 温度 / 推理强度 ----------
            // 思考型模型不读 temperature：这时把滑杆整块换掉，不留一个拖了没反应的死控件
            Column.create({ space: 10 });
            // ---------- 温度 / 推理强度 ----------
            // 思考型模型不读 temperature：这时把滑杆整块换掉，不留一个拖了没反应的死控件
            Column.width('100%');
            // ---------- 温度 / 推理强度 ----------
            // 思考型模型不读 temperature：这时把滑杆整块换掉，不留一个拖了没反应的死控件
            Column.padding(16);
            // ---------- 温度 / 推理强度 ----------
            // 思考型模型不读 temperature：这时把滑杆整块换掉，不留一个拖了没反应的死控件
            Column.backgroundColor('#FFFFFF');
            // ---------- 温度 / 推理强度 ----------
            // 思考型模型不读 temperature：这时把滑杆整块换掉，不留一个拖了没反应的死控件
            Column.borderRadius(16);
            // ---------- 温度 / 推理强度 ----------
            // 思考型模型不读 temperature：这时把滑杆整块换掉，不留一个拖了没反应的死控件
            Column.shadow({ radius: 16, color: '#0A000000', offsetY: 4 });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 8 });
            Row.width('100%');
            Row.alignItems(VerticalAlign.Center);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.tempSupported ? '温度 temperature' : '推理强度 reasoning_effort');
            Text.fontSize(uiFont(13));
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#232323');
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.tempSupported ? this.temperature.toFixed(1) : effortFor(this.temperature));
            Text.fontSize(uiFont(15));
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#059669');
        }, Text);
        Text.pop();
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.tempSupported) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Slider.create({
                            value: this.temperature,
                            min: TEMP_MIN,
                            max: TEMP_MAX,
                            step: 0.1,
                            style: SliderStyle.OutSet
                        });
                        Slider.width('100%');
                        Slider.blockColor('#FFFFFF');
                        Slider.trackColor('#E8ECE9');
                        Slider.selectedColor('#10B981');
                        Slider.onChange((value: number): void => { this.moveTemperature(value); });
                    }, Slider);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width('100%');
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('0 · 固定');
                        Text.fontSize(uiFont(10));
                        Text.fontColor('#B3B3B3');
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('1 · 灵活');
                        Text.fontSize(uiFont(10));
                        Text.fontColor('#B3B3B3');
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Blank.create();
                    }, Blank);
                    Blank.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('2 · 发散');
                        Text.fontSize(uiFont(10));
                        Text.fontColor('#B3B3B3');
                    }, Text);
                    Text.pop();
                    Row.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        // 实时人话解释：不用用户自己去猜数字含义
                        Column.create({ space: 3 });
                        // 实时人话解释：不用用户自己去猜数字含义
                        Column.width('100%');
                        // 实时人话解释：不用用户自己去猜数字含义
                        Column.padding(10);
                        // 实时人话解释：不用用户自己去猜数字含义
                        Column.backgroundColor('#F7F9F8');
                        // 实时人话解释：不用用户自己去猜数字含义
                        Column.borderRadius(10);
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('现在这档：' + temperatureHint(this.temperature));
                        Text.fontSize(uiFont(12));
                        Text.fontColor('#333333');
                        Text.lineHeight(uiFont(18));
                        Text.width('100%');
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('低（0.2）几乎每次答案一致；中（0.7）稳定里带点变化；高（1.0）用词更活；' +
                            'Max（1.4）联想很野，创意场景好用但事实题容易说错。');
                        Text.fontSize(uiFont(11));
                        Text.fontColor('#8C8C8C');
                        Text.lineHeight(uiFont(17));
                        Text.width('100%');
                    }, Text);
                    Text.pop();
                    // 实时人话解释：不用用户自己去猜数字含义
                    Column.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create({ space: 4 });
                        Column.width('100%');
                        Column.padding(10);
                        Column.backgroundColor('#F7F9F8');
                        Column.borderRadius(10);
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('这个模型不读温度，档位直接映射为推理强度：低 = low、中 = medium、高 = high、Max = max。' +
                            '档位越高，模型思考越久、也越费 token。');
                        Text.fontSize(uiFont(12));
                        Text.fontColor('#333333');
                        Text.lineHeight(uiFont(18));
                        Text.width('100%');
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create('想按 0~2 精确调温度，把服务商换回 deepseek-chat 这类普通对话模型。');
                        Text.fontSize(uiFont(11));
                        Text.fontColor('#8C8C8C');
                        Text.lineHeight(uiFont(17));
                        Text.width('100%');
                    }, Text);
                    Text.pop();
                    Column.pop();
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 生效状态：换成推理模型时参数语义会变，这里必须说清楚到底发了什么
            Row.create({ space: 6 });
            // 生效状态：换成推理模型时参数语义会变，这里必须说清楚到底发了什么
            Row.width('100%');
            // 生效状态：换成推理模型时参数语义会变，这里必须说清楚到底发了什么
            Row.alignItems(VerticalAlign.Top);
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width(6);
            Column.height(6);
            Column.borderRadius(3);
            Column.flexShrink(0);
            Column.backgroundColor(this.tempSupported ? '#10B981' : '#D9A05B');
            Column.margin({ top: 6 });
        }, Column);
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(ModelCapability.temperatureNote(this.modelName));
            Text.fontSize(uiFont(11));
            Text.lineHeight(uiFont(17));
            Text.layoutWeight(1);
            Text.fontColor(this.tempSupported ? '#8C8C8C' : '#A9764F');
        }, Text);
        Text.pop();
        // 生效状态：换成推理模型时参数语义会变，这里必须说清楚到底发了什么
        Row.pop();
        // ---------- 温度 / 推理强度 ----------
        // 思考型模型不读 temperature：这时把滑杆整块换掉，不留一个拖了没反应的死控件
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.tempSupported
                ? '温度只影响对话回答。从便签或「记住…」抽取记忆时固定用 ' + EXTRACT_TEMPERATURE.toFixed(1) +
                    '，保证抽出来的是稳定事实，不受这里影响。改完立刻对下一句对话生效，无需重启。'
                : '档位只影响对话回答。抽取记忆固定走最低档（reasoning_effort=low），保证抽出来的是稳定事实。' +
                    '改完立刻对下一句对话生效，无需重启。');
            Text.fontSize(uiFont(11));
            Text.fontColor('#B3B3B3');
            Text.lineHeight(uiFont(17));
            Text.width('100%');
            Text.padding({ top: 2, left: 4, right: 4 });
        }, Text);
        Text.pop();
        Column.pop();
        Stack.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
