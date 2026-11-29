if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface MarkdownView_Params {
    content?: string;
    fontSize?: number;
    fontFamily?: string;
    lineHeight?: number;
    paragraphSpacing?: number;
    maxWidth?: number;
    blocks?: MdBlock[];
}
import { MdBlockKind, MarkdownService } from "@normalized:N&&&entry/src/main/ets/service/MarkdownService&";
import type { MdBlock, MdSpan } from "@normalized:N&&&entry/src/main/ets/service/MarkdownService&";
export class MarkdownView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__content = new SynchedPropertySimpleOneWayPU(params.content, this, "content");
        this.__fontSize = new SynchedPropertySimpleOneWayPU(params.fontSize, this, "fontSize");
        this.__fontFamily = new SynchedPropertySimpleOneWayPU(params.fontFamily, this, "fontFamily");
        this.__lineHeight = new SynchedPropertySimpleOneWayPU(params.lineHeight, this, "lineHeight");
        this.__paragraphSpacing = new SynchedPropertySimpleOneWayPU(params.paragraphSpacing, this, "paragraphSpacing");
        this.__maxWidth = new SynchedPropertySimpleOneWayPU(params.maxWidth, this, "maxWidth");
        this.__blocks = new ObservedPropertyObjectPU([], this, "blocks");
        this.setInitiallyProvidedValue(params);
        this.declareWatch("content", this.onContentChange);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: MarkdownView_Params) {
        if (params.content === undefined) {
            this.__content.set('');
        }
        if (params.fontSize === undefined) {
            this.__fontSize.set(15);
        }
        if (params.fontFamily === undefined) {
            this.__fontFamily.set('');
        }
        if (params.lineHeight === undefined) {
            this.__lineHeight.set(0);
        }
        if (params.paragraphSpacing === undefined) {
            this.__paragraphSpacing.set(8);
        }
        if (params.maxWidth === undefined) {
            this.__maxWidth.set(233);
        }
        if (params.blocks !== undefined) {
            this.blocks = params.blocks;
        }
    }
    updateStateVars(params: MarkdownView_Params) {
        this.__content.reset(params.content);
        this.__fontSize.reset(params.fontSize);
        this.__fontFamily.reset(params.fontFamily);
        this.__lineHeight.reset(params.lineHeight);
        this.__paragraphSpacing.reset(params.paragraphSpacing);
        this.__maxWidth.reset(params.maxWidth);
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__content.purgeDependencyOnElmtId(rmElmtId);
        this.__fontSize.purgeDependencyOnElmtId(rmElmtId);
        this.__fontFamily.purgeDependencyOnElmtId(rmElmtId);
        this.__lineHeight.purgeDependencyOnElmtId(rmElmtId);
        this.__paragraphSpacing.purgeDependencyOnElmtId(rmElmtId);
        this.__maxWidth.purgeDependencyOnElmtId(rmElmtId);
        this.__blocks.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__content.aboutToBeDeleted();
        this.__fontSize.aboutToBeDeleted();
        this.__fontFamily.aboutToBeDeleted();
        this.__lineHeight.aboutToBeDeleted();
        this.__paragraphSpacing.aboutToBeDeleted();
        this.__maxWidth.aboutToBeDeleted();
        this.__blocks.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __content: SynchedPropertySimpleOneWayPU<string>;
    get content() {
        return this.__content.get();
    }
    set content(newValue: string) {
        this.__content.set(newValue);
    }
    private __fontSize: SynchedPropertySimpleOneWayPU<number>;
    get fontSize() {
        return this.__fontSize.get();
    }
    set fontSize(newValue: number) {
        this.__fontSize.set(newValue);
    }
    private __fontFamily: SynchedPropertySimpleOneWayPU<string>;
    get fontFamily() {
        return this.__fontFamily.get();
    }
    set fontFamily(newValue: string) {
        this.__fontFamily.set(newValue);
    }
    private __lineHeight: SynchedPropertySimpleOneWayPU<number>;
    get lineHeight() {
        return this.__lineHeight.get();
    }
    set lineHeight(newValue: number) {
        this.__lineHeight.set(newValue);
    }
    private __paragraphSpacing: SynchedPropertySimpleOneWayPU<number>;
    get paragraphSpacing() {
        return this.__paragraphSpacing.get();
    }
    set paragraphSpacing(newValue: number) {
        this.__paragraphSpacing.set(newValue);
    }
    /** 正文可用宽度（vp，已扣掉气泡左右 padding）。数值约束，不用百分比 */
    private __maxWidth: SynchedPropertySimpleOneWayPU<number>;
    get maxWidth() {
        return this.__maxWidth.get();
    }
    set maxWidth(newValue: number) {
        this.__maxWidth.set(newValue);
    }
    private __blocks: ObservedPropertyObjectPU<MdBlock[]>;
    get blocks() {
        return this.__blocks.get();
    }
    set blocks(newValue: MdBlock[]) {
        this.__blocks.set(newValue);
    }
    aboutToAppear(): void {
        this.blocks = MarkdownService.parse(this.content);
    }
    onContentChange(): void {
        this.blocks = MarkdownService.parse(this.content);
    }
    /** 标题字号：正文 + 层级加成（h1 最大） */
    private headingSize(level: number): number {
        return this.fontSize + (4 - level) * 2;
    }
    /**
     * 标题行高：行距调到 1.2 时「lh + 2」可能小于标题字号，会导致上下裁字，
     * 所以给标题一个下限（标题字号 + 6fp），既保留行距缩放又不会被切。
     */
    private headingLh(level: number): number {
        return Math.max(this.lh + 2, this.headingSize(level) + 6);
    }
    /** 单个片段的字体族（未导入自定义字体时返回系统默认） */
    private family(): string {
        return this.fontFamily.length > 0 ? this.fontFamily : 'HarmonyOS Sans SC';
    }
    spansView(spans: MdSpan[], baseSize: number, baseColor: string, lhValue: number, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const span = _item;
                this.observeComponentCreation2((elmtId, isInitialRender) => {
                    Span.create(span.text);
                    Span.fontSize(baseSize);
                    Span.fontColor(span.link.length > 0 ? '#059669' : baseColor);
                    Span.fontWeight(span.bold ? FontWeight.Bold : FontWeight.Normal);
                    Span.fontStyle(FontStyle.Normal);
                    Span.fontFamily(this.family());
                    Span.lineHeight(lhValue);
                    Span.decoration(span.link.length > 0
                        ? { type: TextDecorationType.Underline, color: '#059669' }
                        : { type: TextDecorationType.None, color: '#333333' });
                }, Span);
            };
            this.forEachUpdateFunction(elmtId, spans, forEachItemGenFunction, (span: MdSpan, index: number) => String(index) + '_' + span.text.length + '_' + span.bold, true, true);
        }, ForEach);
        ForEach.pop();
    }
    blockView(block: MdBlock, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (block.kind === MdBlockKind.HEADING) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create();
                        Text.fontWeight(FontWeight.Bold);
                        Text.lineHeight(this.headingLh(block.level));
                        Text.wordBreak(WordBreak.BREAK_WORD);
                        Text.constraintSize({ maxWidth: this.maxWidth });
                    }, Text);
                    this.spansView.bind(this)(block.spans, this.headingSize(block.level), '#333333', this.headingLh(block.level));
                    Text.pop();
                });
            }
            else if (block.kind === MdBlockKind.CODE) {
                this.ifElseBranchUpdateFunction(1, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.padding(12);
                        Column.backgroundColor('#F5F7F6');
                        Column.border({ width: 1, color: '#E5E5E5' });
                        Column.borderRadius(10);
                        Column.constraintSize({ maxWidth: this.maxWidth });
                    }, Column);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create();
                        Text.lineHeight(this.lh);
                        Text.wordBreak(WordBreak.BREAK_WORD);
                        Text.constraintSize({ maxWidth: Math.max(40, this.maxWidth - 24) });
                    }, Text);
                    this.spansView.bind(this)(block.spans, Math.max(this.fontSize - 1, 11), '#333333', this.lh);
                    Text.pop();
                    Column.pop();
                });
            }
            else if (block.kind === MdBlockKind.HR) {
                this.ifElseBranchUpdateFunction(2, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Divider.create();
                        Divider.color('#E5E5E5');
                    }, Divider);
                });
            }
            else if (block.kind === MdBlockKind.QUOTE) {
                this.ifElseBranchUpdateFunction(3, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create({ space: 8 });
                        Row.alignItems(VerticalAlign.Top);
                        Row.padding({ left: 8 });
                        Row.constraintSize({ maxWidth: this.maxWidth });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Column.create();
                        Column.width(3);
                        Column.height('100%');
                        Column.backgroundColor('#10B981');
                        Column.borderRadius(2);
                    }, Column);
                    Column.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create();
                        Text.lineHeight(this.lh);
                        Text.wordBreak(WordBreak.BREAK_WORD);
                        Text.constraintSize({ maxWidth: Math.max(40, this.maxWidth - 11) });
                    }, Text);
                    this.spansView.bind(this)(block.spans, this.fontSize, '#8C8C8C', this.lh);
                    Text.pop();
                    Row.pop();
                });
            }
            else if (block.kind === MdBlockKind.LIST) {
                this.ifElseBranchUpdateFunction(4, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        // 列表标记固定 24vp + 6vp 间距，所有 li 正文左边缘严格对齐，杜绝悬挂缩进参差
                        Row.create({ space: 6 });
                        // 列表标记固定 24vp + 6vp 间距，所有 li 正文左边缘严格对齐，杜绝悬挂缩进参差
                        Row.alignItems(VerticalAlign.Top);
                        // 列表标记固定 24vp + 6vp 间距，所有 li 正文左边缘严格对齐，杜绝悬挂缩进参差
                        Row.constraintSize({ maxWidth: this.maxWidth });
                    }, Row);
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(block.marker);
                        Text.fontSize(this.fontSize);
                        Text.fontColor('#059669');
                        Text.fontFamily(this.family());
                        Text.lineHeight(this.lh);
                        Text.width(24);
                        Text.textAlign(TextAlign.Start);
                        Text.flexShrink(0);
                    }, Text);
                    Text.pop();
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create();
                        Text.lineHeight(this.lh);
                        Text.wordBreak(WordBreak.BREAK_WORD);
                        Text.constraintSize({ maxWidth: Math.max(40, this.maxWidth - 30) });
                    }, Text);
                    this.spansView.bind(this)(block.spans, this.fontSize, '#333333', this.lh);
                    Text.pop();
                    // 列表标记固定 24vp + 6vp 间距，所有 li 正文左边缘严格对齐，杜绝悬挂缩进参差
                    Row.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(5, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create();
                        Text.lineHeight(this.lh);
                        Text.wordBreak(WordBreak.BREAK_WORD);
                        Text.constraintSize({ maxWidth: this.maxWidth });
                    }, Text);
                    this.spansView.bind(this)(block.spans, this.fontSize, '#333333', this.lh);
                    Text.pop();
                });
            }
        }, If);
        If.pop();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: this.paragraphSpacing });
            Column.alignItems(HorizontalAlign.Start);
            Column.constraintSize({ maxWidth: this.maxWidth });
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const block = _item;
                this.blockView.bind(this)(block);
            };
            this.forEachUpdateFunction(elmtId, this.blocks, forEachItemGenFunction, (block: MdBlock, index: number) => {
                // key 必须带上排版相关的全部参数：
                // ForEach 只在 key 变化时重建条目，只用 index+kind 做 key 时改字号/行距/宽度
                // 会「数据已变、界面不动」——用户反馈的「改了字号 AI 回复不立即生效」就是这个原因。
                return String(index) + '_' + block.kind + '_' + block.spans.length + '_' +
                    this.fontSize + '_' + this.lh + '_' + this.paragraphSpacing + '_' + this.maxWidth + '_' + this.fontFamily;
            }, true, true);
        }, ForEach);
        ForEach.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
