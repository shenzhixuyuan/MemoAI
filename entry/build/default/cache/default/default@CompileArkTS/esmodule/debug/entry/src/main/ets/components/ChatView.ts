if (!("finalizeConstruction" in ViewPU.prototype)) {
    Reflect.set(ViewPU.prototype, "finalizeConstruction", () => { });
}
interface ChatView_Params {
    messages?: ChatMessage[];
    inputText?: string;
    status?: string;
    isListening?: boolean;
    isThinking?: boolean;
    showMemoryBar?: boolean;
    lastMemories?: MemoryItem[];
    playingIndex?: number;
    streamText?: string;
    isStreaming?: boolean;
    appearance?: AppearanceConfig;
    appearanceVersion?: number;
    avatarVersion?: number;
    interfaceFont?: string;
    myAvatar?: string;
    aiAvatar?: string;
    aiName?: string;
    contextStart?: number;
    headerTop?: number;
    listWidth?: number;
    llmReady?: boolean;
    historyLoaded?: boolean;
    settingsEnter?: number;
    chatDao?: ChatDao;
    providerDao?: ProviderDao;
    memoryService?: MemoryService;
    llm?: LlmService;
    speech?: SpeechService;
    scroller?: Scroller;
    history?: ChatHistoryItem[];
    streamController?: StreamController | undefined;
    turnSeq?: number;
    pendingDeleteIndex?: number;
    deleteDialog?: CustomDialogController;
    clearDialog?: CustomDialogController;
}
import type common from "@ohos:app.ability.common";
import pasteboard from "@ohos:pasteboard";
import type { ChatMessage, MemoryItem, Provider } from '../model/MemoryModel';
import { ChatDao } from "@normalized:N&&&entry/src/main/ets/data/ChatDao&";
import { ProviderDao } from "@normalized:N&&&entry/src/main/ets/data/ProviderDao&";
import { MemoryService, MemoryCommandKind } from "@normalized:N&&&entry/src/main/ets/service/MemoryService&";
import type { ContextBuildResult } from "@normalized:N&&&entry/src/main/ets/service/MemoryService&";
import { LlmService } from "@normalized:N&&&entry/src/main/ets/service/LlmService&";
import type { StreamController, ChatHistoryItem } from "@normalized:N&&&entry/src/main/ets/service/LlmService&";
import { SpeechService } from "@normalized:N&&&entry/src/main/ets/service/SpeechService&";
import { AppearanceService } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
import type { AppearanceConfig } from "@normalized:N&&&entry/src/main/ets/service/AppearanceService&";
import { AvatarService } from "@normalized:N&&&entry/src/main/ets/service/AvatarService&";
import { ChatContextService } from "@normalized:N&&&entry/src/main/ets/service/ChatContextService&";
import { LineIcon } from "@normalized:N&&&entry/src/main/ets/components/LineIcon&";
import { MarkdownView } from "@normalized:N&&&entry/src/main/ets/components/MarkdownView&";
import { AppDialog } from "@normalized:N&&&entry/src/main/ets/components/AppDialog&";
import { Logger } from "@normalized:N&&&entry/src/main/ets/common/Logger&";
const TAG: string = 'ChatView';
/**
 * 气泡内头像直径（vp）。头像 + 昵称做成气泡的「头部行」，正文从下一行起吃满气泡宽度 ——
 * 头像不再独占一整列，气泡下半部分不会被挖掉一条空白。
 */
const BUBBLE_AVATAR: number = 24;
const BUBBLE_AVATAR_GAP: number = 6;
/** 气泡左右外边距：长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边 */
const BUBBLE_MARGIN: number = 16;
/** 气泡左右内边距 */
const BUBBLE_PAD_X: number = 14;
/** 文字宽度兜底：粗体字比常规字宽一点点，留 6vp 保证没有半个字探出气泡 */
const TEXT_SLACK: number = 6;
export class ChatView extends ViewPU {
    constructor(parent, params, __localStorage, elmtId = -1, paramsLambda = undefined, extraInfo) {
        super(parent, __localStorage, elmtId, extraInfo);
        if (typeof paramsLambda === "function") {
            this.paramsGenerator_ = paramsLambda;
        }
        this.__messages = new ObservedPropertyObjectPU([], this, "messages");
        this.__inputText = new ObservedPropertySimplePU('', this, "inputText");
        this.__status = new ObservedPropertySimplePU('文字聊天优先：「记住…」直写记忆，「查看记忆」列出记忆；命令说明见「我的」', this, "status");
        this.__isListening = new ObservedPropertySimplePU(false, this, "isListening");
        this.__isThinking = new ObservedPropertySimplePU(false, this, "isThinking");
        this.__showMemoryBar = new ObservedPropertySimplePU(false, this, "showMemoryBar");
        this.__lastMemories = new ObservedPropertyObjectPU([], this, "lastMemories");
        this.__playingIndex = new ObservedPropertySimplePU(-1, this, "playingIndex");
        this.__streamText = new ObservedPropertySimplePU('', this, "streamText");
        this.__isStreaming = new ObservedPropertySimplePU(false, this, "isStreaming");
        this.__appearance = new ObservedPropertyObjectPU({
            displayMode: 'system', interfaceFont: '', listView: 'card', immersiveStatus: false,
            bodyFont: '', bodyFontSize: 17, lineHeight: 1.6, paragraphSpacing: 10, bodyWidth: 75
        }, this, "appearance");
        this.__appearanceVersion = this.createStorageLink(AppearanceService.VERSION_KEY, 0, "appearanceVersion");
        this.__avatarVersion = this.createStorageLink(AvatarService.VERSION_KEY, 0, "avatarVersion");
        this.__interfaceFont = this.createStorageLink('interfaceFont', '', "interfaceFont");
        this.__myAvatar = new ObservedPropertySimplePU('', this, "myAvatar");
        this.__aiAvatar = new ObservedPropertySimplePU('', this, "aiAvatar");
        this.__aiName = new ObservedPropertySimplePU('记忆伙伴', this, "aiName");
        this.contextStart = 0;
        this.__headerTop = new ObservedPropertySimplePU(0, this, "headerTop");
        this.__listWidth = new ObservedPropertySimplePU(0, this, "listWidth");
        this.__llmReady = new ObservedPropertySimplePU(true, this, "llmReady");
        this.__historyLoaded = new ObservedPropertySimplePU(false, this, "historyLoaded");
        this.__settingsEnter = this.createStorageLink('settingsEnter', 0, "settingsEnter");
        this.chatDao = new ChatDao();
        this.providerDao = new ProviderDao();
        this.memoryService = new MemoryService();
        this.llm = new LlmService();
        this.speech = new SpeechService();
        this.scroller = new Scroller();
        this.history = [];
        this.streamController = undefined;
        this.turnSeq = 0;
        this.pendingDeleteIndex = -1;
        this.deleteDialog = new CustomDialogController({
            builder: () => {
                let jsDialog = new AppDialog(this, {
                    title: '删除这条消息',
                    message: '只删除这一条对话，不影响记忆和其他消息',
                    confirmText: '删除',
                    danger: true,
                    onConfirm: (): void => { this.deleteMessageAt(this.pendingDeleteIndex); }
                }, undefined, -1, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 520, col: 14 });
                jsDialog.setController(this.deleteDialog);
                ViewPU.create(jsDialog);
                let paramsLambda = () => {
                    return {
                        title: '删除这条消息',
                        message: '只删除这一条对话，不影响记忆和其他消息',
                        confirmText: '删除',
                        danger: true,
                        onConfirm: (): void => { this.deleteMessageAt(this.pendingDeleteIndex); }
                    };
                };
                jsDialog.paramsGenerator_ = paramsLambda;
            },
            autoCancel: true,
            alignment: DialogAlignment.Center,
            customStyle: true,
            maskColor: 'rgba(0, 0, 0, 0.4)'
        }, this);
        this.clearDialog = new CustomDialogController({
            builder: () => {
                let jsDialog = new AppDialog(this, {
                    title: '清空对话记录',
                    message: '只清空聊天记录，不删除记忆和便签，确认清空吗？',
                    confirmText: '确认清空',
                    danger: true,
                    onConfirm: (): void => {
                        this.clearChat();
                        this.getUIContext().getPromptAction().showToast({ message: '已清空', duration: 1500 });
                    }
                }, undefined, -1, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 534, col: 14 });
                jsDialog.setController(this.clearDialog);
                ViewPU.create(jsDialog);
                let paramsLambda = () => {
                    return {
                        title: '清空对话记录',
                        message: '只清空聊天记录，不删除记忆和便签，确认清空吗？',
                        confirmText: '确认清空',
                        danger: true,
                        onConfirm: (): void => {
                            this.clearChat();
                            this.getUIContext().getPromptAction().showToast({ message: '已清空', duration: 1500 });
                        }
                    };
                };
                jsDialog.paramsGenerator_ = paramsLambda;
            },
            autoCancel: true,
            alignment: DialogAlignment.Center,
            customStyle: true,
            maskColor: 'rgba(0, 0, 0, 0.4)'
        }, this);
        this.setInitiallyProvidedValue(params);
        this.declareWatch("appearanceVersion", this.reloadAppearance);
        this.declareWatch("avatarVersion", this.reloadAvatars);
        this.declareWatch("settingsEnter", this.refreshReady);
        this.finalizeConstruction();
    }
    setInitiallyProvidedValue(params: ChatView_Params) {
        if (params.messages !== undefined) {
            this.messages = params.messages;
        }
        if (params.inputText !== undefined) {
            this.inputText = params.inputText;
        }
        if (params.status !== undefined) {
            this.status = params.status;
        }
        if (params.isListening !== undefined) {
            this.isListening = params.isListening;
        }
        if (params.isThinking !== undefined) {
            this.isThinking = params.isThinking;
        }
        if (params.showMemoryBar !== undefined) {
            this.showMemoryBar = params.showMemoryBar;
        }
        if (params.lastMemories !== undefined) {
            this.lastMemories = params.lastMemories;
        }
        if (params.playingIndex !== undefined) {
            this.playingIndex = params.playingIndex;
        }
        if (params.streamText !== undefined) {
            this.streamText = params.streamText;
        }
        if (params.isStreaming !== undefined) {
            this.isStreaming = params.isStreaming;
        }
        if (params.appearance !== undefined) {
            this.appearance = params.appearance;
        }
        if (params.myAvatar !== undefined) {
            this.myAvatar = params.myAvatar;
        }
        if (params.aiAvatar !== undefined) {
            this.aiAvatar = params.aiAvatar;
        }
        if (params.aiName !== undefined) {
            this.aiName = params.aiName;
        }
        if (params.contextStart !== undefined) {
            this.contextStart = params.contextStart;
        }
        if (params.headerTop !== undefined) {
            this.headerTop = params.headerTop;
        }
        if (params.listWidth !== undefined) {
            this.listWidth = params.listWidth;
        }
        if (params.llmReady !== undefined) {
            this.llmReady = params.llmReady;
        }
        if (params.historyLoaded !== undefined) {
            this.historyLoaded = params.historyLoaded;
        }
        if (params.chatDao !== undefined) {
            this.chatDao = params.chatDao;
        }
        if (params.providerDao !== undefined) {
            this.providerDao = params.providerDao;
        }
        if (params.memoryService !== undefined) {
            this.memoryService = params.memoryService;
        }
        if (params.llm !== undefined) {
            this.llm = params.llm;
        }
        if (params.speech !== undefined) {
            this.speech = params.speech;
        }
        if (params.scroller !== undefined) {
            this.scroller = params.scroller;
        }
        if (params.history !== undefined) {
            this.history = params.history;
        }
        if (params.streamController !== undefined) {
            this.streamController = params.streamController;
        }
        if (params.turnSeq !== undefined) {
            this.turnSeq = params.turnSeq;
        }
        if (params.pendingDeleteIndex !== undefined) {
            this.pendingDeleteIndex = params.pendingDeleteIndex;
        }
        if (params.deleteDialog !== undefined) {
            this.deleteDialog = params.deleteDialog;
        }
        if (params.clearDialog !== undefined) {
            this.clearDialog = params.clearDialog;
        }
    }
    updateStateVars(params: ChatView_Params) {
    }
    purgeVariableDependenciesOnElmtId(rmElmtId) {
        this.__messages.purgeDependencyOnElmtId(rmElmtId);
        this.__inputText.purgeDependencyOnElmtId(rmElmtId);
        this.__status.purgeDependencyOnElmtId(rmElmtId);
        this.__isListening.purgeDependencyOnElmtId(rmElmtId);
        this.__isThinking.purgeDependencyOnElmtId(rmElmtId);
        this.__showMemoryBar.purgeDependencyOnElmtId(rmElmtId);
        this.__lastMemories.purgeDependencyOnElmtId(rmElmtId);
        this.__playingIndex.purgeDependencyOnElmtId(rmElmtId);
        this.__streamText.purgeDependencyOnElmtId(rmElmtId);
        this.__isStreaming.purgeDependencyOnElmtId(rmElmtId);
        this.__appearance.purgeDependencyOnElmtId(rmElmtId);
        this.__appearanceVersion.purgeDependencyOnElmtId(rmElmtId);
        this.__avatarVersion.purgeDependencyOnElmtId(rmElmtId);
        this.__interfaceFont.purgeDependencyOnElmtId(rmElmtId);
        this.__myAvatar.purgeDependencyOnElmtId(rmElmtId);
        this.__aiAvatar.purgeDependencyOnElmtId(rmElmtId);
        this.__aiName.purgeDependencyOnElmtId(rmElmtId);
        this.__headerTop.purgeDependencyOnElmtId(rmElmtId);
        this.__listWidth.purgeDependencyOnElmtId(rmElmtId);
        this.__llmReady.purgeDependencyOnElmtId(rmElmtId);
        this.__historyLoaded.purgeDependencyOnElmtId(rmElmtId);
        this.__settingsEnter.purgeDependencyOnElmtId(rmElmtId);
    }
    aboutToBeDeleted() {
        this.__messages.aboutToBeDeleted();
        this.__inputText.aboutToBeDeleted();
        this.__status.aboutToBeDeleted();
        this.__isListening.aboutToBeDeleted();
        this.__isThinking.aboutToBeDeleted();
        this.__showMemoryBar.aboutToBeDeleted();
        this.__lastMemories.aboutToBeDeleted();
        this.__playingIndex.aboutToBeDeleted();
        this.__streamText.aboutToBeDeleted();
        this.__isStreaming.aboutToBeDeleted();
        this.__appearance.aboutToBeDeleted();
        this.__appearanceVersion.aboutToBeDeleted();
        this.__avatarVersion.aboutToBeDeleted();
        this.__interfaceFont.aboutToBeDeleted();
        this.__myAvatar.aboutToBeDeleted();
        this.__aiAvatar.aboutToBeDeleted();
        this.__aiName.aboutToBeDeleted();
        this.__headerTop.aboutToBeDeleted();
        this.__listWidth.aboutToBeDeleted();
        this.__llmReady.aboutToBeDeleted();
        this.__historyLoaded.aboutToBeDeleted();
        this.__settingsEnter.aboutToBeDeleted();
        SubscriberManager.Get().delete(this.id__());
        this.aboutToBeDeletedInternal();
    }
    private __messages: ObservedPropertyObjectPU<ChatMessage[]>;
    get messages() {
        return this.__messages.get();
    }
    set messages(newValue: ChatMessage[]) {
        this.__messages.set(newValue);
    }
    private __inputText: ObservedPropertySimplePU<string>;
    get inputText() {
        return this.__inputText.get();
    }
    set inputText(newValue: string) {
        this.__inputText.set(newValue);
    }
    private __status: ObservedPropertySimplePU<string>;
    get status() {
        return this.__status.get();
    }
    set status(newValue: string) {
        this.__status.set(newValue);
    }
    private __isListening: ObservedPropertySimplePU<boolean>;
    get isListening() {
        return this.__isListening.get();
    }
    set isListening(newValue: boolean) {
        this.__isListening.set(newValue);
    }
    private __isThinking: ObservedPropertySimplePU<boolean>;
    get isThinking() {
        return this.__isThinking.get();
    }
    set isThinking(newValue: boolean) {
        this.__isThinking.set(newValue);
    }
    private __showMemoryBar: ObservedPropertySimplePU<boolean>;
    get showMemoryBar() {
        return this.__showMemoryBar.get();
    }
    set showMemoryBar(newValue: boolean) {
        this.__showMemoryBar.set(newValue);
    }
    private __lastMemories: ObservedPropertyObjectPU<MemoryItem[]>;
    get lastMemories() {
        return this.__lastMemories.get();
    }
    set lastMemories(newValue: MemoryItem[]) {
        this.__lastMemories.set(newValue);
    }
    private __playingIndex: ObservedPropertySimplePU<number>;
    get playingIndex() {
        return this.__playingIndex.get();
    }
    set playingIndex(newValue: number) {
        this.__playingIndex.set(newValue);
    }
    /**
     * 正在生成的那条回复单独用状态变量承载，不放进 ForEach 列表。
     * 原因：ForEach 只在 key 变化时重建条目，把「先空后长文」的气泡放进列表里，
     * 内容变了 key 没变，气泡就会永远空白 —— 这就是"只显示一个小圆圈"的根因。
     */
    private __streamText: ObservedPropertySimplePU<string>;
    get streamText() {
        return this.__streamText.get();
    }
    set streamText(newValue: string) {
        this.__streamText.set(newValue);
    }
    private __isStreaming: ObservedPropertySimplePU<boolean>;
    get isStreaming() {
        return this.__isStreaming.get();
    }
    set isStreaming(newValue: boolean) {
        this.__isStreaming.set(newValue);
    }
    /** 外观设置：字号/行距/段间距/宽度/字体，切换后立即生效 */
    private __appearance: ObservedPropertyObjectPU<AppearanceConfig>;
    get appearance() {
        return this.__appearance.get();
    }
    set appearance(newValue: AppearanceConfig) {
        this.__appearance.set(newValue);
    }
    private __appearanceVersion: ObservedPropertyAbstractPU<number>;
    get appearanceVersion() {
        return this.__appearanceVersion.get();
    }
    set appearanceVersion(newValue: number) {
        this.__appearanceVersion.set(newValue);
    }
    private __avatarVersion: ObservedPropertyAbstractPU<number>;
    get avatarVersion() {
        return this.__avatarVersion.get();
    }
    set avatarVersion(newValue: number) {
        this.__avatarVersion.set(newValue);
    }
    private __interfaceFont: ObservedPropertyAbstractPU<string>;
    get interfaceFont() {
        return this.__interfaceFont.get();
    }
    set interfaceFont(newValue: string) {
        this.__interfaceFont.set(newValue);
    }
    private __myAvatar: ObservedPropertySimplePU<string>;
    get myAvatar() {
        return this.__myAvatar.get();
    }
    set myAvatar(newValue: string) {
        this.__myAvatar.set(newValue);
    }
    private __aiAvatar: ObservedPropertySimplePU<string>;
    get aiAvatar() {
        return this.__aiAvatar.get();
    }
    set aiAvatar(newValue: string) {
        this.__aiAvatar.set(newValue);
    }
    /** AI 昵称：标题栏居中显示，可在「头像设置」里改（默认「记忆伙伴」） */
    private __aiName: ObservedPropertySimplePU<string>;
    get aiName() {
        return this.__aiName.get();
    }
    set aiName(newValue: string) {
        this.__aiName.set(newValue);
    }
    /** 「换个新上下文」的边界时间：早于它的消息不再进入 history / system prompt */
    private contextStart: number;
    /** 沉浸式状态栏开启时，标题栏自己补状态栏高度 */
    private __headerTop: ObservedPropertySimplePU<number>;
    get headerTop() {
        return this.__headerTop.get();
    }
    set headerTop(newValue: number) {
        this.__headerTop.set(newValue);
    }
    /** 聊天列表的实测宽度（vp）：气泡宽度按它直接算，不再靠层层百分比换算 */
    private __listWidth: ObservedPropertySimplePU<number>;
    get listWidth() {
        return this.__listWidth.get();
    }
    set listWidth(newValue: number) {
        this.__listWidth.set(newValue);
    }
    /** API Key 是否已配好：空态里据此决定要不要给「去配置」入口 */
    private __llmReady: ObservedPropertySimplePU<boolean>;
    get llmReady() {
        return this.__llmReady.get();
    }
    set llmReady(newValue: boolean) {
        this.__llmReady.set(newValue);
    }
    /** 历史消息是否已从库里读出来：没读完就渲染空态，冷启会先闪一下操作指引再跳出消息 */
    private __historyLoaded: ObservedPropertySimplePU<boolean>;
    get historyLoaded() {
        return this.__historyLoaded.get();
    }
    set historyLoaded(newValue: boolean) {
        this.__historyLoaded.set(newValue);
    }
    /** 从「我的」页回来时重新确认一次配置状态（Tabs 不会重跑 aboutToAppear） */
    private __settingsEnter: ObservedPropertyAbstractPU<number>;
    get settingsEnter() {
        return this.__settingsEnter.get();
    }
    set settingsEnter(newValue: number) {
        this.__settingsEnter.set(newValue);
    }
    /** 行距换算成实际行高：字号 × 倍数（1.2~2.4），与便签、记忆正文共用同一套换算 */
    private lineHeightValue(): number {
        return AppearanceService.bodyLine(this.appearance);
    }
    private paragraphSpacingValue(): number {
        return this.appearance.paragraphSpacing;
    }
    /** 气泡最大外宽（vp）：列表宽 − 左右留白，长消息撑到这里就换行 */
    private bubbleMaxWidth(): number {
        const total: number = this.listWidth > 0 ? this.listWidth : 360;
        return Math.max(180, Math.round(total - BUBBLE_MARGIN * 2));
    }
    /**
     * 气泡正文可用宽度（vp）：气泡宽 − 左右内边距 − 兜底余量。
     * 这个数字只做「上限」用，气泡本身仍是随内容收缩的：短句窄、长句到上限后自动换行。
     */
    private bubbleTextWidth(): number {
        return Math.max(120, this.bubbleMaxWidth() - BUBBLE_PAD_X * 2 - TEXT_SLACK);
    }
    /** 外观设置变更：重新读取配置，字号 / 行距 / 段间距 / 字体立即生效 */
    reloadAppearance(): void {
        AppearanceService.get().then((c: AppearanceConfig): void => {
            this.appearance = c;
            this.headerTop = c.immersiveStatus ? 28 : 0;
        });
    }
    /** 单行短消息：头像与气泡垂直居中；长消息：顶部对齐 */
    private isShortMessage(text: string): boolean {
        return text.length <= 18 && text.indexOf('\n') < 0;
    }
    private twoDigits(n: number): string {
        return (n < 10 ? '0' : '') + n;
    }
    private timeLabel(createdAt: number): string {
        const d: Date = new Date(createdAt);
        return this.twoDigits(d.getHours()) + ':' + this.twoDigits(d.getMinutes());
    }
    /** 同一分钟内的连续消息只显示一次时间，避免刷屏 */
    private shouldShowTime(index: number): boolean {
        if (index <= 0 || index >= this.messages.length) {
            return true;
        }
        const cur: Date = new Date(this.messages[index].createdAt);
        const prev: Date = new Date(this.messages[index - 1].createdAt);
        return Math.floor(cur.getTime() / 60000) !== Math.floor(prev.getTime() / 60000);
    }
    /**
     * 空态用：Key 没配时不要再让用户猜为什么发不出去。
     * 判断依据必须是「当前启用的服务商」（和 LlmService.resolveActiveConfig 同一条路），
     * 不能用 ConfigService 里那套旧的单服务商字段 —— 多服务商之后它是空的，会误报「没配」。
     */
    async refreshReady(): Promise<void> {
        await this.providerDao.ensureSeed();
        const provider: Provider | undefined = await this.providerDao.getEnabled();
        this.llmReady = provider !== undefined && provider.apiKey.trim().length > 0;
    }
    /** 跳到「我的 → 服务商管理」：先写目标子页，再切 Tab，避免只落到设置首页 */
    private goConfigure(): void {
        AppStorage.setOrCreate('settingsPanel', 'providers');
        AppStorage.setOrCreate('navTab', 2);
    }
    reloadAvatars(): void {
        AvatarService.get().then((c): void => {
            this.myAvatar = c.mine;
            this.aiAvatar = c.ai;
            this.aiName = c.aiName.length > 0 ? c.aiName : '记忆伙伴';
        });
    }
    /** AI 头像兜底：优先显示昵称首字（emoji / 特殊符号也能正常显示） */
    private aiInitial(): string {
        if (this.aiName.length === 0) {
            return 'AI';
        }
        return this.aiName.substring(0, 1);
    }
    /**
     * 按上下文边界重建 history。
     * 「换个新上下文」之后，边界之前的消息不能再作为上下文发给模型（否则等于没换）。
     */
    private rebuildHistory(): void {
        this.history = [];
        for (const m of this.messages) {
            if (m.createdAt >= this.contextStart) {
                this.history.push({ role: m.role, content: m.content } as ChatHistoryItem);
            }
        }
    }
    private chatDao: ChatDao;
    private providerDao: ProviderDao;
    private memoryService: MemoryService;
    private llm: LlmService;
    private speech: SpeechService;
    private scroller: Scroller;
    private history: ChatHistoryItem[];
    private streamController: StreamController | undefined;
    /** 轮次序号：用来丢弃上一轮迟到的回调，避免把新一轮的气泡覆盖掉 */
    private turnSeq: number;
    aboutToAppear(): void {
        AppearanceService.get().then((c: AppearanceConfig): void => {
            this.appearance = c;
            this.headerTop = c.immersiveStatus ? 28 : 0;
        });
        this.reloadAvatars();
        this.refreshReady();
        // 应用启动时恢复已导入的自定义字体
        const uiContext = this.getUIContext();
        AppearanceService.restoreFonts((name: string, path: string): void => {
            uiContext.getFont().registerFont({ familyName: name, familySrc: 'file://' + path });
        });
        this.speech.onState = (state: string): void => {
            this.status = state;
            if (state.length === 0 && this.playingIndex >= 0) {
                this.playingIndex = -1; // 播报结束
            }
        };
        // 音色未下载 / 播报报错：用 Toast 告知，并恢复喇叭状态
        this.speech.onNotice = (text: string): void => {
            this.playingIndex = -1;
            this.getUIContext().getPromptAction().showToast({ message: text, duration: 2200 });
        };
        this.speech.onResult = (text: string, isFinal: boolean): void => {
            this.inputText = text; // 中间结果覆盖，不拼接
            if (isFinal && !this.isListening) {
                this.status = '语音已转成文字，确认后点「发送」';
            }
        };
        this.chatDao.listRecent(40).then((list: ChatMessage[]) => {
            this.messages = list;
            this.historyLoaded = true;
            // 先拿到上下文边界再重建 history，避免边界之前的内容被当成上下文发出去
            ChatContextService.startAt().then((since: number): void => {
                this.contextStart = since;
                this.rebuildHistory();
            });
            // 打开对话页直接停在最新一条，不要让用户以为新消息丢了
            setTimeout((): void => {
                this.scroller.scrollTo({ xOffset: 0, yOffset: 99999, animation: false });
            }, 120);
        });
    }
    aboutToDisappear(): void {
        if (this.streamController) {
            this.streamController.cancel();
            this.streamController = undefined;
        }
        this.speech.release();
    }
    /**
     * 发送一条消息。文字优先；回复只显示为文字，用户点「播放」才朗读。
     * "记住… / 查看记忆 / 换个新上下文"是本地命令，不调用大模型（移植自 DSH 插件）。
     */
    private async send(text: string): Promise<void> {
        // 清洗不可见字符（复制来的多行文本常在行首带 U+2060，会让「记住」命令匹配失败）
        const content: string = this.memoryService.sanitizeInput(text);
        if (content.length === 0 || this.isThinking) {
            return;
        }
        // 上一轮若还有残留的流（用户中断后马上发下一条），先彻底停掉，避免两条流互相踩状态
        if (this.streamController) {
            this.streamController.cancel();
            this.streamController = undefined;
        }
        const turn: number = ++this.turnSeq;
        this.inputText = '';
        const userMsg: ChatMessage = {
            role: 'user', content: content, usedMemoryIds: '', createdAt: Date.now()
        };
        const userId: number = await this.chatDao.insert(userMsg);
        userMsg.id = userId;
        Logger.info(TAG, '轮次 ' + turn + ' 用户消息入库 id=' + userId);
        this.messages.push(userMsg);
        this.history.push({ role: 'user', content: content } as ChatHistoryItem);
        this.isThinking = true;
        this.status = '正在思考…';
        let finalText: string = '';
        try {
            // 1) 自然记忆命令：本地处理，不走大模型
            const command = this.memoryService.parseCommand(content);
            if (command.kind !== MemoryCommandKind.NONE) {
                let localReply: string = '';
                if (command.kind === MemoryCommandKind.REMEMBER) {
                    // 长文会自动拆段：每段一条记忆，回复里如实列出存了什么
                    const ids: number[] = await this.memoryService.rememberExplicit(command.body, 'chat', userId);
                    const saved: MemoryItem[] = [];
                    for (const id of ids) {
                        const m: MemoryItem | undefined = await this.memoryService.memory.getById(id);
                        if (m) {
                            saved.push(m);
                        }
                    }
                    if (saved.length === 0) {
                        localReply = '没有写入新的记忆。';
                    }
                    else if (saved.length === 1) {
                        localReply = '已记住：' + saved[0].content.replace(/[。.]+$/, '') + '。';
                    }
                    else {
                        const lines: string[] = ['已记住 ' + saved.length + ' 条：'];
                        for (const m of saved) {
                            lines.push('- ' + (m.content.length > 80 ? m.content.substring(0, 80) + '…' : m.content));
                        }
                        localReply = lines.join('\n');
                    }
                    this.status = saved.length > 0
                        ? '已写入记忆，可到「我的 → 我的记忆」查看或删除' : '';
                }
                else if (command.kind === MemoryCommandKind.LIST) {
                    localReply = await this.memoryService.listFactsText();
                    this.status = '';
                }
                else {
                    localReply = '已开启新话题：接下来的对话不会带上之前的聊天内容，已经记住的事仍然保留。';
                    this.status = '新上下文已开始，记忆保留';
                }
                const localMsg: ChatMessage = {
                    role: 'assistant', content: localReply, usedMemoryIds: '', createdAt: Date.now()
                };
                localMsg.id = await this.chatDao.insert(localMsg);
                this.messages.push(localMsg);
                this.history.push({ role: 'assistant', content: localReply } as ChatHistoryItem);
                if (command.kind === MemoryCommandKind.NEW_TOPIC) {
                    // 真正切开上下文：记下边界时间并清空 history。
                    // 只回一句「换个话题」而 history 照旧，模型下一轮仍然看得见前面所有内容（之前的 bug）。
                    const boundary: number = localMsg.createdAt + 1;
                    await ChatContextService.reset(boundary);
                    this.contextStart = boundary;
                    this.rebuildHistory(); // 边界之后只有这条系统回复，history 实际为空
                    this.showMemoryBar = false;
                    this.lastMemories = [];
                }
                return;
            }
            // 2) 带 token 预算裁剪的记忆上下文（DSH 插件核心设计）；since 之后才是当前上下文
            //    ctx.used 是真正写进 prompt 的记忆：气泡条与设置页「用到 N 次」都以此为准，
            //    不再单独再跑一次关键词召回（那份结果以前既没进 prompt，又会被计入命中）
            const ctx: ContextBuildResult = await this.memoryService.buildContextSection(content, this.contextStart);
            const memorySection: string = ctx.text;
            const used: MemoryItem[] = ctx.used;
            this.lastMemories = used;
            this.showMemoryBar = used.length > 0;
            const usedIds: string = used.filter((m: MemoryItem) => m.id !== undefined)
                .map((m: MemoryItem) => String(m.id)).join(',');
            if (turn !== this.turnSeq) {
                return; // 准备上下文期间用户已经发了新一轮
            }
            // 3) 打开流式气泡（单独状态渲染，保证内容能实时刷新）
            this.streamText = '';
            this.isStreaming = true;
            // 4) 流式接收：每段 delta 追加到气泡上
            //    三种结束方式（完成 / 失败 / 用户停止）都只会回来一次，所以这里的 Promise 一定会落地
            let deltaCount: number = 0;
            const reply: string = await new Promise<string>((resolve: (value: string) => void): void => {
                this.streamController = this.llm.chatStream(content, this.history.slice(0, -1), used, [], (delta: string): void => {
                    deltaCount++;
                    if (deltaCount === 1) {
                        Logger.info(TAG, '轮次 ' + turn + ' 收到首段增量：' + delta);
                    }
                    if (turn !== this.turnSeq) {
                        return;
                    }
                    this.streamText = this.streamText + delta;
                    this.scroller.scrollTo({ xOffset: 0, yOffset: 99999, animation: false });
                }, (full: string): void => { resolve(full); }, (error: string): void => { resolve('[生成失败] ' + error); }, (): void => {
                    if (turn !== this.turnSeq) {
                        resolve('');
                        return;
                    }
                    resolve(this.streamText);
                }, memorySection);
            });
            this.streamController = undefined;
            Logger.info(TAG, '轮次 ' + turn + ' 流结束：' + deltaCount + ' 段，长度 ' + reply.length);
            if (turn !== this.turnSeq) {
                Logger.warn(TAG, '轮次 ' + turn + ' 已被新一轮接管，丢弃结果');
                return; // 这一轮已被新一轮接管，不要再覆盖 UI 和数据库
            }
            // 5) 完整文本一次性落库（空回复要给用户明确交代，不能留一个空气泡）
            finalText = reply;
            if (finalText.trim().length === 0) {
                finalText = '这次没有收到回复，请再问一次。';
                Logger.warn(TAG, '轮次 ' + turn + ' 回复为空，改用兜底文案');
                this.getUIContext().getPromptAction().showToast({ message: '没有收到回复，请重试', duration: 1500 });
            }
            const finalMsg: ChatMessage = {
                role: 'assistant', content: finalText, usedMemoryIds: usedIds, createdAt: Date.now()
            };
            const aid: number = await this.chatDao.insert(finalMsg);
            finalMsg.id = aid;
            Logger.info(TAG, '轮次 ' + turn + ' 助手消息入库 id=' + aid);
            this.isStreaming = false;
            this.messages.push(finalMsg);
            this.messages = this.messages.slice();
            this.history.push({ role: 'assistant', content: finalText } as ChatHistoryItem);
            // 6) 先放开输入（记忆抽取在后台跑，不再卡住下一轮对话）
            this.isThinking = false;
            this.status = reply.indexOf('[生成失败]') < 0 ? '回复已生成，点消息下方「播放」可朗读' : '';
        }
        catch (e) {
            this.isStreaming = false;
            this.status = '出错了：' + (e as Error).message;
            this.getUIContext().getPromptAction().showToast({ message: '出错了：' + (e as Error).message, duration: 2000 });
        }
        finally {
            if (turn === this.turnSeq) {
                this.isThinking = false;
                this.streamController = undefined;
            }
            this.scroller.scrollTo({ xOffset: 0, yOffset: 99999, animation: true });
        }
        // 7) 对话内容写回记忆：后台执行，流已经结束，不影响下一轮提问
        this.memoryService.ingest(content, 'chat', userId)
            .catch((e: Error): void => {
            this.status = '记忆抽取失败：' + e.message;
        });
    }
    /** 复制一条消息到系统剪贴板（喇叭下方的复制按钮） */
    private async copyMessage(text: string): Promise<void> {
        if (text.length === 0) {
            return;
        }
        try {
            const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
            await pasteboard.getSystemPasteboard().setData(data);
            this.getUIContext().getPromptAction().showToast({ message: '已复制', duration: 1200 });
        }
        catch (e) {
            this.getUIContext().getPromptAction().showToast({
                message: '复制失败：' + (e as Error).message, duration: 1800
            });
        }
    }
    /** 按需朗读某条回复；再次点击同一条则停止 */
    private async toggleSpeak(index: number, text: string): Promise<void> {
        Logger.info(TAG, '点击喇叭 index=' + index + ' 当前播放=' + this.playingIndex);
        if (this.playingIndex === index) {
            this.speech.stopSpeak();
            this.playingIndex = -1;
            this.status = '';
            return;
        }
        this.playingIndex = index;
        this.status = '正在播报…（再点一次可停止）';
        Logger.info(TAG, '开始播报 index=' + index);
        try {
            // 注意：speak() 立即返回（真正的播放靠引擎回调），这里绝不能随即把 playingIndex 清掉，
            // 否则喇叭根本来不及变绿。结束态由 SpeechService.onState('') 统一回收（见 aboutToAppear）。
            await this.speech.speak(text);
        }
        catch (e) {
            this.status = '播报失败：' + (e as Error).message;
            Logger.warn(TAG, '播报失败：' + (e as Error).message);
            this.playingIndex = -1;
        }
    }
    /** 用户主动停止生成 */
    private stopGeneration(): void {
        if (this.streamController) {
            this.streamController.cancel();
            this.streamController = undefined;
            this.isThinking = false;
            this.status = '已停止生成';
        }
    }
    /**
     * 语音输入：按下麦克风开始录音识别，松手结束（按住说话式）。
     * 识别结果写进输入框，用户确认后自己点发送 —— 不做自动发送。
     */
    private async startHoldVoice(): Promise<void> {
        if (this.isListening) {
            return;
        }
        this.inputText = '';
        this.isListening = true;
        this.status = '正在听…松开结束';
        try {
            await this.speech.startListening(this.getUIContext().getHostContext() as common.UIAbilityContext);
        }
        catch (e) {
            this.isListening = false;
            this.status = '语音启动失败：' + (e as Error).message;
        }
    }
    private finishHoldVoice(): void {
        if (!this.isListening) {
            return;
        }
        this.isListening = false;
        this.speech.stopListening();
        this.status = '已松开，识别结果会填入输入框';
    }
    private async clearChat(): Promise<void> {
        this.turnSeq++; // 让正在生成的那一轮的回调失效，避免清空后又冒出一条消息
        if (this.streamController) {
            this.streamController.cancel();
            this.streamController = undefined;
        }
        this.isThinking = false;
        this.isStreaming = false;
        this.streamText = '';
        await this.chatDao.clear();
        await ChatContextService.clear(); // 记录都没了，上下文边界一并归零
        this.contextStart = 0;
        this.messages = [];
        this.history = [];
    }
    /** 待删除消息下标：弹窗确认时读取 */
    private pendingDeleteIndex: number;
    /** 统一浅色确认弹窗（白卡 / 18vp 圆角 / 0.4 遮罩），不再用系统深色 AlertDialog */
    private deleteDialog: CustomDialogController;
    private clearDialog: CustomDialogController;
    /** 长按单条消息：确认后删除该条（用户 / AI / 系统提示通用） */
    private confirmDeleteMessage(index: number): void {
        if (index < 0 || index >= this.messages.length) {
            return;
        }
        this.pendingDeleteIndex = index;
        this.deleteDialog.open();
    }
    private async deleteMessageAt(index: number): Promise<void> {
        if (index < 0 || index >= this.messages.length) {
            return;
        }
        const msg: ChatMessage = this.messages[index];
        if (msg.id && msg.id > 0) {
            await this.chatDao.deleteById(msg.id);
        }
        this.messages.splice(index, 1);
        this.messages = this.messages.slice();
        // 同步重建 history（仍遵守「换个新上下文」的边界），保证后续对话上下文与列表一致
        this.rebuildHistory();
        this.getUIContext().getPromptAction().showToast({ message: '已删除', duration: 1200 });
    }
    /** 清空对话：浅色确认弹窗 */
    private confirmClearChat(): void {
        this.clearDialog.open();
    }
    /**
     * 空态的操作指引行：图标砖 + 主标题 + 一行补充说明。
     * action 非空时（仅「配好 API Key」这条、且确实没配）整行可点，直达服务商页。
     */
    emptyTip(icon: string, title: string, sub: string, action: string, parent = null) {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 10 });
            Row.width('100%');
            Row.padding({ left: 12, right: 12, top: 9, bottom: 9 });
            Row.accessibilityGroup(true);
            Row.accessibilityRole(AccessibilityRoleType.BUTTON);
            Row.accessibilityLevel('yes');
            Row.accessibilityText(title + '，' + sub + (action.length > 0 ? '，点击' + action : ''));
            Row.onClick((): void => {
                if (action === '去配置') {
                    this.goConfigure();
                }
            });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(30);
            Row.height(30);
            Row.borderRadius(9);
            Row.justifyContent(FlexAlign.Center);
            Row.backgroundColor('#ECFDF5');
            Row.flexShrink(0);
            Row.accessibilityLevel('no');
        }, Row);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new 
                    // 统一用线性图标：实心 SVG 在这台机器上 colorFilter 不生效，会渲染成黑块
                    LineIcon(this, { name: icon, color: '#059669', iconSize: 16, filled: false }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 588, col: 9 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            name: icon,
                            color: '#059669',
                            iconSize: 16,
                            filled: false
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        name: icon, color: '#059669', iconSize: 16, filled: false
                    });
                }
            }, { name: "LineIcon" });
        }
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create({ space: 1 });
            Column.alignItems(HorizontalAlign.Start);
            Column.layoutWeight(1);
            Column.accessibilityLevel('no');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(title);
            Text.fontSize(13);
            Text.fontWeight(FontWeight.Medium);
            Text.fontColor('#232323');
            Text.lineHeight(18);
            Text.maxLines(1);
            Text.textOverflow({ overflow: TextOverflow.Ellipsis });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(sub);
            Text.fontSize(11);
            Text.fontColor('#8C8C8C');
            Text.lineHeight(16);
            Text.maxLines(1);
            Text.textOverflow({ overflow: TextOverflow.Ellipsis });
        }, Text);
        Text.pop();
        Column.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (action.length > 0) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Text.create(action);
                        Text.fontSize(11);
                        Text.fontColor(action === '已配置' ? '#8C8C8C' : '#059669');
                        Text.padding({ left: 9, right: 9, top: 3, bottom: 3 });
                        Text.backgroundColor(action === '已配置' ? '#F2F4F3' : '#ECFDF5');
                        Text.borderRadius(9);
                        Text.flexShrink(0);
                        Text.accessibilityLevel('no');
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
        Row.pop();
    }
    initialRender() {
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Column.create();
            Column.width('100%');
            Column.height('100%');
            Column.padding({ bottom: 104 });
            Column.backgroundColor('#F5F6F8');
        }, Column);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 顶部栏：标题居中加粗，两侧等宽占位保证真正居中；底部 0.5vp 极细分割线
            Row.create();
            // 顶部栏：标题居中加粗，两侧等宽占位保证真正居中；底部 0.5vp 极细分割线
            Row.width('100%');
            // 顶部栏：标题居中加粗，两侧等宽占位保证真正居中；底部 0.5vp 极细分割线
            Row.padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 10 });
            // 顶部栏：标题居中加粗，两侧等宽占位保证真正居中；底部 0.5vp 极细分割线
            Row.border({ width: { bottom: 0.5 }, color: '#E5E5E5' });
            // 顶部栏：标题居中加粗，两侧等宽占位保证真正居中；底部 0.5vp 极细分割线
            Row.accessibilityLevel('no');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 左侧占位与右侧「清空」等宽，保证标题真正居中；清空按钮放到最右，和我方头像同列
            Row.create();
            // 左侧占位与右侧「清空」等宽，保证标题真正居中；清空按钮放到最右，和我方头像同列
            Row.width(44);
            // 左侧占位与右侧「清空」等宽，保证标题真正居中；清空按钮放到最右，和我方头像同列
            Row.height(44);
        }, Row);
        // 左侧占位与右侧「清空」等宽，保证标题真正居中；清空按钮放到最右，和我方头像同列
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create(this.aiName.length > 0 ? this.aiName : '记忆伙伴');
            Text.fontSize(18);
            Text.fontWeight(FontWeight.Bold);
            Text.letterSpacing(0.6);
            Text.fontColor('#333333');
            Text.fontFamily(this.interfaceFont.length > 0 ? this.interfaceFont : 'HarmonyOS Sans SC');
            Text.maxLines(1);
            Text.textOverflow({ overflow: TextOverflow.Ellipsis });
            Text.constraintSize({ maxWidth: '62%' });
        }, Text);
        Text.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Blank.create();
        }, Blank);
        Blank.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create();
            Row.width(44);
            Row.height(44);
            Row.justifyContent(FlexAlign.Center);
            Row.accessibilityRole(AccessibilityRoleType.BUTTON);
            Row.accessibilityText('清空对话');
            Row.onClick((): void => { this.confirmClearChat(); });
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Text.create('清空');
            Text.fontSize(12);
            Text.fontColor('#8C8C8C');
        }, Text);
        Text.pop();
        Row.pop();
        // 顶部栏：标题居中加粗，两侧等宽占位保证真正居中；底部 0.5vp 极细分割线
        Row.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
            List.create({ scroller: this.scroller });
            // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
            List.width('100%');
            // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
            List.layoutWeight(1);
            // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
            List.accessibilityRole(AccessibilityRoleType.LIST);
            // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
            List.padding({ left: BUBBLE_MARGIN, right: BUBBLE_MARGIN, top: 6, bottom: 8 });
            // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
            List.onAreaChange((oldArea: Area, newArea: Area): void => {
                this.listWidth = Number(newArea.width);
            });
            // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
            List.scrollBar(BarState.Off);
            // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
            List.edgeEffect(EdgeEffect.Spring);
        }, List);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            ForEach.create();
            const forEachItemGenFunction = (_item, index: number) => {
                const msg = _item;
                {
                    const itemCreation = (elmtId, isInitialRender) => {
                        ViewStackProcessor.StartGetAccessRecordingFor(elmtId);
                        ListItem.create(deepRenderFunction, true);
                        if (!isInitialRender) {
                            ListItem.pop();
                        }
                        ViewStackProcessor.StopGetAccessRecording();
                    };
                    const itemCreation2 = (elmtId, isInitialRender) => {
                        ListItem.create(deepRenderFunction, true);
                        globalThis.Gesture.create(GesturePriority.Low);
                        LongPressGesture.create();
                        LongPressGesture.onAction((): void => {
                            this.confirmDeleteMessage(index);
                        });
                        LongPressGesture.pop();
                        globalThis.Gesture.pop();
                    };
                    const deepRenderFunction = (elmtId, isInitialRender) => {
                        itemCreation(elmtId, isInitialRender);
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            // 用 visibility 而不是 if 切换两个气泡：ArkUI 的 if 分支在某些嵌套结构下
                            // 只保留最后一个子节点，会把头像/时间吞掉；visibility 不会改结构。
                            Column.create({ space: 2 });
                            // 用 visibility 而不是 if 切换两个气泡：ArkUI 的 if 分支在某些嵌套结构下
                            // 只保留最后一个子节点，会把头像/时间吞掉；visibility 不会改结构。
                            Column.width('100%');
                            // 用 visibility 而不是 if 切换两个气泡：ArkUI 的 if 分支在某些嵌套结构下
                            // 只保留最后一个子节点，会把头像/时间吞掉；visibility 不会改结构。
                            Column.alignItems(HorizontalAlign.Start);
                            // 用 visibility 而不是 if 切换两个气泡：ArkUI 的 if 分支在某些嵌套结构下
                            // 只保留最后一个子节点，会把头像/时间吞掉；visibility 不会改结构。
                            Column.padding({ top: 8, bottom: 8 });
                        }, Column);
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            Text.create(this.timeLabel(msg.createdAt));
                            Text.fontSize(12);
                            Text.fontColor('#999999');
                            Text.width('100%');
                            Text.height(24);
                            Text.textAlign(TextAlign.Center);
                            Text.margin({ top: 4, bottom: 2 });
                            Text.visibility(this.shouldShowTime(index) ? Visibility.Visible : Visibility.None);
                        }, Text);
                        Text.pop();
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.create();
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.alignItems(HorizontalAlign.Start);
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.padding({ left: BUBBLE_PAD_X, right: BUBBLE_PAD_X, top: 10, bottom: 12 });
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.constraintSize({ maxWidth: this.bubbleMaxWidth() });
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.backgroundColor('#FFFFFF');
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.borderRadius(18);
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.shadow({ radius: 10, color: '#0A000000', offsetX: 0, offsetY: 2 });
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.accessibilityGroup(true);
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.accessibilityRole(AccessibilityRoleType.TEXT);
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.accessibilityLevel('yes');
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.accessibilityText((this.aiName.length > 0 ? this.aiName : '记忆伙伴') + '说：' + msg.content);
                            // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                            // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                            Column.visibility(msg.role === 'assistant' ? Visibility.Visible : Visibility.None);
                        }, Column);
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            Row.create({ space: BUBBLE_AVATAR_GAP });
                            Row.margin({ bottom: 6 });
                            Row.accessibilityRole(AccessibilityRoleType.TEXT);
                            Row.accessibilityLevel('no');
                        }, Row);
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            Stack.create();
                            Stack.width(BUBBLE_AVATAR);
                            Stack.height(BUBBLE_AVATAR);
                            Stack.borderRadius(BUBBLE_AVATAR / 2);
                            Stack.backgroundColor('#E8F2EC');
                            Stack.flexShrink(0);
                        }, Stack);
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            If.create();
                            if (this.aiAvatar.length > 0) {
                                this.ifElseBranchUpdateFunction(0, () => {
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Image.create(AvatarService.displayUri(this.aiAvatar));
                                        Image.width(BUBBLE_AVATAR);
                                        Image.height(BUBBLE_AVATAR);
                                        Image.borderRadius(BUBBLE_AVATAR / 2);
                                        Image.objectFit(ImageFit.Cover);
                                    }, Image);
                                });
                            }
                            else {
                                this.ifElseBranchUpdateFunction(1, () => {
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Text.create(this.aiInitial());
                                        Text.fontSize(10);
                                        Text.fontWeight(FontWeight.Bold);
                                        Text.fontColor('#3E7153');
                                        Text.maxLines(1);
                                    }, Text);
                                    Text.pop();
                                });
                            }
                        }, If);
                        If.pop();
                        Stack.pop();
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            Text.create(this.aiName.length > 0 ? this.aiName : '记忆伙伴');
                            Text.fontSize(11);
                            Text.fontColor('#8C8C8C');
                            Text.maxLines(1);
                            Text.textOverflow({ overflow: TextOverflow.Ellipsis });
                            Text.constraintSize({
                                maxWidth: this.bubbleTextWidth() - BUBBLE_AVATAR - BUBBLE_AVATAR_GAP
                            });
                        }, Text);
                        Text.pop();
                        Row.pop();
                        {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                if (isInitialRender) {
                                    let componentCall = new MarkdownView(this, {
                                        content: msg.content,
                                        fontSize: AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)),
                                        fontFamily: AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)),
                                        lineHeight: this.lineHeightValue(),
                                        paragraphSpacing: this.paragraphSpacingValue(),
                                        maxWidth: this.bubbleTextWidth()
                                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 696, col: 17 });
                                    ViewPU.create(componentCall);
                                    let paramsLambda = () => {
                                        return {
                                            content: msg.content,
                                            fontSize: AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)),
                                            fontFamily: AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)),
                                            lineHeight: this.lineHeightValue(),
                                            paragraphSpacing: this.paragraphSpacingValue(),
                                            maxWidth: this.bubbleTextWidth()
                                        };
                                    };
                                    componentCall.paramsGenerator_ = paramsLambda;
                                }
                                else {
                                    this.updateStateVarsOfChildByElmtId(elmtId, {
                                        content: msg.content,
                                        fontSize: AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)),
                                        fontFamily: AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)),
                                        lineHeight: this.lineHeightValue(),
                                        paragraphSpacing: this.paragraphSpacingValue(),
                                        maxWidth: this.bubbleTextWidth()
                                    });
                                }
                            }, { name: "MarkdownView" });
                        }
                        // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
                        // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
                        Column.pop();
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.create();
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.alignItems(HorizontalAlign.Start);
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.padding({ left: BUBBLE_PAD_X, right: BUBBLE_PAD_X, top: 10, bottom: 12 });
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.constraintSize({ maxWidth: this.bubbleMaxWidth() });
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.linearGradient({ angle: 135, colors: [['#CBE7D9', 0], ['#8FBFB0', 1]] });
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.borderRadius(18);
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.shadow({ radius: 10, color: '#0A000000', offsetX: 0, offsetY: 2 });
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.accessibilityGroup(true);
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.accessibilityRole(AccessibilityRoleType.TEXT);
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.accessibilityLevel('yes');
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.accessibilityText('我说：' + msg.content);
                            // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                            // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                            Column.visibility(msg.role === 'user' ? Visibility.Visible : Visibility.None);
                        }, Column);
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            Row.create({ space: BUBBLE_AVATAR_GAP });
                            Row.margin({ bottom: 6 });
                            Row.accessibilityRole(AccessibilityRoleType.TEXT);
                            Row.accessibilityLevel('no');
                        }, Row);
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            Stack.create();
                            Stack.width(BUBBLE_AVATAR);
                            Stack.height(BUBBLE_AVATAR);
                            Stack.borderRadius(BUBBLE_AVATAR / 2);
                            Stack.backgroundColor('#E8F2EC');
                            Stack.flexShrink(0);
                        }, Stack);
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            If.create();
                            if (this.myAvatar.length > 0) {
                                this.ifElseBranchUpdateFunction(0, () => {
                                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                                        Image.create(AvatarService.displayUri(this.myAvatar));
                                        Image.width(BUBBLE_AVATAR);
                                        Image.height(BUBBLE_AVATAR);
                                        Image.borderRadius(BUBBLE_AVATAR / 2);
                                        Image.objectFit(ImageFit.Cover);
                                    }, Image);
                                });
                            }
                            else {
                                this.ifElseBranchUpdateFunction(1, () => {
                                    {
                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                            if (isInitialRender) {
                                                let componentCall = new LineIcon(this, { name: 'person', color: '#3E7153', iconSize: 14, filled: true }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 727, col: 23 });
                                                ViewPU.create(componentCall);
                                                let paramsLambda = () => {
                                                    return {
                                                        name: 'person',
                                                        color: '#3E7153',
                                                        iconSize: 14,
                                                        filled: true
                                                    };
                                                };
                                                componentCall.paramsGenerator_ = paramsLambda;
                                            }
                                            else {
                                                this.updateStateVarsOfChildByElmtId(elmtId, {
                                                    name: 'person', color: '#3E7153', iconSize: 14, filled: true
                                                });
                                            }
                                        }, { name: "LineIcon" });
                                    }
                                });
                            }
                        }, If);
                        If.pop();
                        Stack.pop();
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            // 这里不能放 myName：myName 是「AI 对我的称呼」，可能是一长串中二名号，
                            // 当自己的标签又长又怪，直接写「我」
                            Text.create('我');
                            // 这里不能放 myName：myName 是「AI 对我的称呼」，可能是一长串中二名号，
                            // 当自己的标签又长又怪，直接写「我」
                            Text.fontSize(11);
                            // 这里不能放 myName：myName 是「AI 对我的称呼」，可能是一长串中二名号，
                            // 当自己的标签又长又怪，直接写「我」
                            Text.fontColor('#5F7A6B');
                            // 这里不能放 myName：myName 是「AI 对我的称呼」，可能是一长串中二名号，
                            // 当自己的标签又长又怪，直接写「我」
                            Text.maxLines(1);
                            // 这里不能放 myName：myName 是「AI 对我的称呼」，可能是一长串中二名号，
                            // 当自己的标签又长又怪，直接写「我」
                            Text.textOverflow({ overflow: TextOverflow.Ellipsis });
                            // 这里不能放 myName：myName 是「AI 对我的称呼」，可能是一长串中二名号，
                            // 当自己的标签又长又怪，直接写「我」
                            Text.constraintSize({
                                maxWidth: this.bubbleTextWidth() - BUBBLE_AVATAR - BUBBLE_AVATAR_GAP
                            });
                        }, Text);
                        // 这里不能放 myName：myName 是「AI 对我的称呼」，可能是一长串中二名号，
                        // 当自己的标签又长又怪，直接写「我」
                        Text.pop();
                        Row.pop();
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            Text.create(msg.content);
                            Text.fontSize(AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)));
                            Text.fontFamily(AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)));
                            Text.fontColor('#22332B');
                            Text.lineHeight(this.lineHeightValue());
                            Text.wordBreak(WordBreak.BREAK_WORD);
                            Text.constraintSize({ maxWidth: this.bubbleTextWidth() });
                        }, Text);
                        Text.pop();
                        // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
                        // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
                        Column.pop();
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            // 朗读 / 复制：气泡下方一行，图标中心与气泡内文字左边缘对齐
                            Row.create({ space: 2 });
                            // 朗读 / 复制：气泡下方一行，图标中心与气泡内文字左边缘对齐
                            Row.margin({ left: 6, top: 2 });
                            // 朗读 / 复制：气泡下方一行，图标中心与气泡内文字左边缘对齐
                            Row.accessibilityLevel('no');
                            // 朗读 / 复制：气泡下方一行，图标中心与气泡内文字左边缘对齐
                            Row.visibility(msg.role === 'assistant' && msg.content.length > 0
                                ? Visibility.Visible : Visibility.None);
                        }, Row);
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            Row.create();
                            Row.width(34);
                            Row.height(30);
                            Row.justifyContent(FlexAlign.Center);
                            Row.accessibilityRole(AccessibilityRoleType.BUTTON);
                            Row.accessibilityText(this.playingIndex === index ? '停止朗读' : '朗读这条回复');
                            Row.onClick((): void => { this.toggleSpeak(index, msg.content); });
                        }, Row);
                        {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                if (isInitialRender) {
                                    let componentCall = new LineIcon(this, {
                                        name: 'speaker',
                                        color: this.playingIndex === index ? '#3E7153' : '#B3B3B3',
                                        iconSize: 16
                                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 769, col: 19 });
                                    ViewPU.create(componentCall);
                                    let paramsLambda = () => {
                                        return {
                                            name: 'speaker',
                                            color: this.playingIndex === index ? '#3E7153' : '#B3B3B3',
                                            iconSize: 16
                                        };
                                    };
                                    componentCall.paramsGenerator_ = paramsLambda;
                                }
                                else {
                                    this.updateStateVarsOfChildByElmtId(elmtId, {
                                        name: 'speaker',
                                        color: this.playingIndex === index ? '#3E7153' : '#B3B3B3',
                                        iconSize: 16
                                    });
                                }
                            }, { name: "LineIcon" });
                        }
                        Row.pop();
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            Row.create();
                            Row.width(34);
                            Row.height(30);
                            Row.justifyContent(FlexAlign.Center);
                            Row.accessibilityRole(AccessibilityRoleType.BUTTON);
                            Row.accessibilityText('复制这条回复');
                            Row.onClick((): void => { this.copyMessage(msg.content); });
                        }, Row);
                        {
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                if (isInitialRender) {
                                    let componentCall = new LineIcon(this, { name: 'copy', color: '#B3B3B3', iconSize: 15 }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 781, col: 19 });
                                    ViewPU.create(componentCall);
                                    let paramsLambda = () => {
                                        return {
                                            name: 'copy',
                                            color: '#B3B3B3',
                                            iconSize: 15
                                        };
                                    };
                                    componentCall.paramsGenerator_ = paramsLambda;
                                }
                                else {
                                    this.updateStateVarsOfChildByElmtId(elmtId, {
                                        name: 'copy', color: '#B3B3B3', iconSize: 15
                                    });
                                }
                            }, { name: "LineIcon" });
                        }
                        Row.pop();
                        // 朗读 / 复制：气泡下方一行，图标中心与气泡内文字左边缘对齐
                        Row.pop();
                        // 用 visibility 而不是 if 切换两个气泡：ArkUI 的 if 分支在某些嵌套结构下
                        // 只保留最后一个子节点，会把头像/时间吞掉；visibility 不会改结构。
                        Column.pop();
                        ListItem.pop();
                    };
                    this.observeComponentCreation2(itemCreation2, ListItem);
                    ListItem.pop();
                }
            };
            this.forEachUpdateFunction(elmtId, this.messages, forEachItemGenFunction, (msg: ChatMessage, index: number) => {
                // 用 id 做 key：内容变化才能触发重建；插入/删除时也不会错位复用旧节点
                const style: string = this.appearance.bodyFontSize + '_' + this.appearance.lineHeight + '_' +
                    this.appearance.paragraphSpacing + '_' + this.appearance.bodyFont;
                return (msg.id !== undefined ? 'm' + msg.id : 't' + msg.createdAt + '_' + index) + '_' + style;
            }, true, true);
        }, ForEach);
        ForEach.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 空态：不是一句干巴巴的「聊点什么」，而是把「怎么开始」直接摆出来
            if (this.messages.length === 0 && !this.isStreaming && this.historyLoaded) {
                this.ifElseBranchUpdateFunction(0, () => {
                    {
                        const itemCreation = (elmtId, isInitialRender) => {
                            ViewStackProcessor.StartGetAccessRecordingFor(elmtId);
                            ListItem.create(deepRenderFunction, true);
                            if (!isInitialRender) {
                                ListItem.pop();
                            }
                            ViewStackProcessor.StopGetAccessRecording();
                        };
                        const itemCreation2 = (elmtId, isInitialRender) => {
                            ListItem.create(deepRenderFunction, true);
                        };
                        const deepRenderFunction = (elmtId, isInitialRender) => {
                            itemCreation(elmtId, isInitialRender);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Column.create({ space: 0 });
                                Column.width('100%');
                                Column.padding({ top: 64, left: 24, right: 24 });
                                Column.alignItems(HorizontalAlign.Center);
                            }, Column);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Stack.create();
                                Stack.width(56);
                                Stack.height(56);
                                Stack.borderRadius(28);
                                Stack.backgroundColor('#E8F2EC');
                                Stack.margin({ bottom: 12 });
                                Stack.accessibilityLevel('no');
                            }, Stack);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                If.create();
                                if (this.aiAvatar.length > 0) {
                                    this.ifElseBranchUpdateFunction(0, () => {
                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                            Image.create(AvatarService.displayUri(this.aiAvatar));
                                            Image.width(52);
                                            Image.height(52);
                                            Image.borderRadius(26);
                                            Image.objectFit(ImageFit.Cover);
                                        }, Image);
                                    });
                                }
                                else {
                                    this.ifElseBranchUpdateFunction(1, () => {
                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                            Text.create(this.aiInitial());
                                            Text.fontSize(19);
                                            Text.fontWeight(FontWeight.Medium);
                                            Text.fontColor('#3E7153');
                                        }, Text);
                                        Text.pop();
                                    });
                                }
                            }, If);
                            If.pop();
                            Stack.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('和「' + this.aiName + '」聊点什么');
                                Text.fontSize(16);
                                Text.fontColor('#232323');
                                Text.fontWeight(FontWeight.Medium);
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('说过的会记住，下次不用重复');
                                Text.fontSize(12);
                                Text.fontColor('#8C8C8C');
                                Text.margin({ top: 4 });
                            }, Text);
                            Text.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Column.create({ space: 2 });
                                Column.width('100%');
                                Column.padding({ top: 8, bottom: 8 });
                                Column.backgroundColor('#FFFFFF');
                                Column.borderRadius(16);
                                Column.shadow({ radius: 14, color: '#0A000000', offsetY: 4 });
                                Column.margin({ top: 20 });
                            }, Column);
                            this.emptyTip.bind(this)('link', '配好 API Key 就能开始', '「我的 → 服务商管理」填 Key', this.llmReady ? '已配置' : '去配置');
                            this.emptyTip.bind(this)('mic', '长按话筒说话，松手结束', '也可以直接打字，点右侧发送', '');
                            this.emptyTip.bind(this)('note', '性格和偏好写进记忆', '说「记住…」，便签也能「喂给AI」', '');
                            Column.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create('对话、记忆与便签只存本机');
                                Text.fontSize(11);
                                Text.fontColor('#B3B3B3');
                                Text.margin({ top: 14 });
                            }, Text);
                            Text.pop();
                            Column.pop();
                            ListItem.pop();
                        };
                        this.observeComponentCreation2(itemCreation2, ListItem);
                        ListItem.pop();
                    }
                });
            }
            // 正在生成的回复：独立状态渲染，逐字增量能实时刷新（放进 ForEach 里会因为 key 不变而不刷新）
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            // 正在生成的回复：独立状态渲染，逐字增量能实时刷新（放进 ForEach 里会因为 key 不变而不刷新）
            if (this.isStreaming) {
                this.ifElseBranchUpdateFunction(0, () => {
                    {
                        const itemCreation = (elmtId, isInitialRender) => {
                            ViewStackProcessor.StartGetAccessRecordingFor(elmtId);
                            ListItem.create(deepRenderFunction, true);
                            if (!isInitialRender) {
                                ListItem.pop();
                            }
                            ViewStackProcessor.StopGetAccessRecording();
                        };
                        const itemCreation2 = (elmtId, isInitialRender) => {
                            ListItem.create(deepRenderFunction, true);
                        };
                        const deepRenderFunction = (elmtId, isInitialRender) => {
                            itemCreation(elmtId, isInitialRender);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Column.create({ space: 2 });
                                Column.width('100%');
                                Column.alignItems(HorizontalAlign.Start);
                                Column.padding({ top: 8, bottom: 8 });
                            }, Column);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.create();
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.alignItems(HorizontalAlign.Start);
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.padding({ left: BUBBLE_PAD_X, right: BUBBLE_PAD_X, top: 10, bottom: 12 });
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.constraintSize({ maxWidth: this.bubbleMaxWidth() });
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.backgroundColor('#FFFFFF');
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.borderRadius(18);
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.shadow({ radius: 10, color: '#0A000000', offsetX: 0, offsetY: 2 });
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.accessibilityGroup(true);
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.accessibilityRole(AccessibilityRoleType.TEXT);
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.accessibilityLevel('yes');
                                // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                                Column.accessibilityText((this.aiName.length > 0 ? this.aiName : '记忆伙伴') + '说：' +
                                    (this.streamText.length > 0 ? this.streamText : '正在思考'));
                            }, Column);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Row.create({ space: BUBBLE_AVATAR_GAP });
                                Row.margin({ bottom: 6 });
                                Row.accessibilityRole(AccessibilityRoleType.TEXT);
                                Row.accessibilityLevel('no');
                            }, Row);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Stack.create();
                                Stack.width(BUBBLE_AVATAR);
                                Stack.height(BUBBLE_AVATAR);
                                Stack.borderRadius(BUBBLE_AVATAR / 2);
                                Stack.backgroundColor('#E8F2EC');
                                Stack.flexShrink(0);
                            }, Stack);
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                If.create();
                                if (this.aiAvatar.length > 0) {
                                    this.ifElseBranchUpdateFunction(0, () => {
                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                            Image.create(AvatarService.displayUri(this.aiAvatar));
                                            Image.width(BUBBLE_AVATAR);
                                            Image.height(BUBBLE_AVATAR);
                                            Image.borderRadius(BUBBLE_AVATAR / 2);
                                            Image.objectFit(ImageFit.Cover);
                                        }, Image);
                                    });
                                }
                                else {
                                    this.ifElseBranchUpdateFunction(1, () => {
                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                            Text.create(this.aiInitial());
                                            Text.fontSize(10);
                                            Text.fontWeight(FontWeight.Bold);
                                            Text.fontColor('#3E7153');
                                            Text.maxLines(1);
                                        }, Text);
                                        Text.pop();
                                    });
                                }
                            }, If);
                            If.pop();
                            Stack.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                Text.create(this.aiName.length > 0 ? this.aiName : '记忆伙伴');
                                Text.fontSize(11);
                                Text.fontColor('#8C8C8C');
                                Text.maxLines(1);
                                Text.textOverflow({ overflow: TextOverflow.Ellipsis });
                                Text.constraintSize({
                                    maxWidth: this.bubbleTextWidth() - BUBBLE_AVATAR - BUBBLE_AVATAR_GAP
                                });
                            }, Text);
                            Text.pop();
                            Row.pop();
                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                If.create();
                                if (this.streamText.length > 0) {
                                    this.ifElseBranchUpdateFunction(0, () => {
                                        {
                                            this.observeComponentCreation2((elmtId, isInitialRender) => {
                                                if (isInitialRender) {
                                                    let componentCall = new MarkdownView(this, {
                                                        content: this.streamText,
                                                        fontSize: AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)),
                                                        fontFamily: AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)),
                                                        lineHeight: this.lineHeightValue(),
                                                        paragraphSpacing: this.paragraphSpacingValue(),
                                                        maxWidth: this.bubbleTextWidth()
                                                    }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 881, col: 19 });
                                                    ViewPU.create(componentCall);
                                                    let paramsLambda = () => {
                                                        return {
                                                            content: this.streamText,
                                                            fontSize: AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)),
                                                            fontFamily: AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)),
                                                            lineHeight: this.lineHeightValue(),
                                                            paragraphSpacing: this.paragraphSpacingValue(),
                                                            maxWidth: this.bubbleTextWidth()
                                                        };
                                                    };
                                                    componentCall.paramsGenerator_ = paramsLambda;
                                                }
                                                else {
                                                    this.updateStateVarsOfChildByElmtId(elmtId, {
                                                        content: this.streamText,
                                                        fontSize: AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)),
                                                        fontFamily: AppearanceService.bodyFamily(ObservedObject.GetRawObject(this.appearance)),
                                                        lineHeight: this.lineHeightValue(),
                                                        paragraphSpacing: this.paragraphSpacingValue(),
                                                        maxWidth: this.bubbleTextWidth()
                                                    });
                                                }
                                            }, { name: "MarkdownView" });
                                        }
                                    });
                                }
                                else {
                                    this.ifElseBranchUpdateFunction(1, () => {
                                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                                            Text.create('正在思考…');
                                            Text.fontSize(AppearanceService.bodySize(ObservedObject.GetRawObject(this.appearance)));
                                            Text.fontColor('#B3B3B3');
                                            Text.lineHeight(this.lineHeightValue());
                                        }, Text);
                                        Text.pop();
                                    });
                                }
                            }, If);
                            If.pop();
                            // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
                            Column.pop();
                            Column.pop();
                            ListItem.pop();
                        };
                        this.observeComponentCreation2(itemCreation2, ListItem);
                        ListItem.pop();
                    }
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                });
            }
        }, If);
        If.pop();
        // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
        List.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 输入区：浅灰胶囊 + 主题色纯图标（去掉高亮底色），保持 44vp 热区
            Row.create();
            // 输入区：浅灰胶囊 + 主题色纯图标（去掉高亮底色），保持 44vp 热区
            Row.width('100%');
            // 输入区：浅灰胶囊 + 主题色纯图标（去掉高亮底色），保持 44vp 热区
            Row.padding({ left: 16, right: 16, top: 10, bottom: 20 });
            // 输入区：浅灰胶囊 + 主题色纯图标（去掉高亮底色），保持 44vp 热区
            Row.accessibilityLevel('no');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            Row.create({ space: 4 });
            Row.width('100%');
            Row.height(52);
            Row.padding({ left: 6, right: 6 });
            Row.backgroundColor('#F0F0F0');
            Row.borderRadius(24);
            Row.accessibilityLevel('no');
        }, Row);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
            Stack.create();
            // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
            Stack.width(44);
            // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
            Stack.height(44);
            // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
            Stack.backgroundColor(this.isListening ? '#FBE9E5' : Color.Transparent);
            // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
            Stack.borderRadius(22);
            // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
            Stack.accessibilityRole(AccessibilityRoleType.BUTTON);
            // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
            Stack.accessibilityText('按住说话');
            // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
            Stack.accessibilityDescription('按住开始录音，松手结束并发送');
            // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
            Stack.accessibilityLevel('yes');
            // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
            Stack.onTouch((event: TouchEvent): void => {
                if (event.type === TouchType.Down) {
                    this.startHoldVoice();
                }
                else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                    this.finishHoldVoice();
                }
            });
        }, Stack);
        {
            this.observeComponentCreation2((elmtId, isInitialRender) => {
                if (isInitialRender) {
                    let componentCall = new LineIcon(this, { name: 'mic', color: this.isListening ? '#C0584A' : '#8C8C8C', iconSize: 22 }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 925, col: 13 });
                    ViewPU.create(componentCall);
                    let paramsLambda = () => {
                        return {
                            name: 'mic',
                            color: this.isListening ? '#C0584A' : '#8C8C8C',
                            iconSize: 22
                        };
                    };
                    componentCall.paramsGenerator_ = paramsLambda;
                }
                else {
                    this.updateStateVarsOfChildByElmtId(elmtId, {
                        name: 'mic', color: this.isListening ? '#C0584A' : '#8C8C8C', iconSize: 22
                    });
                }
            }, { name: "LineIcon" });
        }
        // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
        Stack.pop();
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            TextInput.create({ text: this.inputText, placeholder: '说点什么…' });
            TextInput.layoutWeight(1);
            TextInput.height(44);
            TextInput.fontSize(15);
            TextInput.fontColor('#333333');
            TextInput.placeholderColor('#B3B3B3');
            TextInput.backgroundColor('#F0F0F0');
            TextInput.borderRadius(22);
            TextInput.border({ width: 0 });
            TextInput.padding({ left: 10, right: 8 });
            TextInput.accessibilityRole(AccessibilityRoleType.TEXT_INPUT);
            TextInput.accessibilityText('消息输入框');
            TextInput.accessibilityDescription('输入内容后点发送');
            TextInput.onChange((value: string) => { this.inputText = value; });
            TextInput.onSubmit(() => { this.send(this.inputText); });
        }, TextInput);
        this.observeComponentCreation2((elmtId, isInitialRender) => {
            If.create();
            if (this.isThinking) {
                this.ifElseBranchUpdateFunction(0, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width(44);
                        Row.height(44);
                        Row.borderRadius(22);
                        Row.justifyContent(FlexAlign.Center);
                        Row.accessibilityRole(AccessibilityRoleType.BUTTON);
                        Row.accessibilityText('停止生成');
                        Row.onClick((): void => { this.stopGeneration(); });
                    }, Row);
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new LineIcon(this, { name: 'stop', color: '#C0584A', iconSize: 16, filled: true }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 955, col: 15 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {
                                        name: 'stop',
                                        color: '#C0584A',
                                        iconSize: 16,
                                        filled: true
                                    };
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {
                                    name: 'stop', color: '#C0584A', iconSize: 16, filled: true
                                });
                            }
                        }, { name: "LineIcon" });
                    }
                    Row.pop();
                });
            }
            else {
                this.ifElseBranchUpdateFunction(1, () => {
                    this.observeComponentCreation2((elmtId, isInitialRender) => {
                        Row.create();
                        Row.width(44);
                        Row.height(44);
                        Row.borderRadius(22);
                        Row.justifyContent(FlexAlign.Center);
                        Row.accessibilityRole(AccessibilityRoleType.BUTTON);
                        Row.accessibilityText('发送');
                        Row.onClick((): void => { this.send(this.inputText); });
                    }, Row);
                    {
                        this.observeComponentCreation2((elmtId, isInitialRender) => {
                            if (isInitialRender) {
                                let componentCall = new LineIcon(this, { name: 'send', color: '#3E7153', iconSize: 20 }, undefined, elmtId, () => { }, { page: "entry/src/main/ets/components/ChatView.ets", line: 964, col: 15 });
                                ViewPU.create(componentCall);
                                let paramsLambda = () => {
                                    return {
                                        name: 'send',
                                        color: '#3E7153',
                                        iconSize: 20
                                    };
                                };
                                componentCall.paramsGenerator_ = paramsLambda;
                            }
                            else {
                                this.updateStateVarsOfChildByElmtId(elmtId, {
                                    name: 'send', color: '#3E7153', iconSize: 20
                                });
                            }
                        }, { name: "LineIcon" });
                    }
                    Row.pop();
                });
            }
        }, If);
        If.pop();
        Row.pop();
        // 输入区：浅灰胶囊 + 主题色纯图标（去掉高亮底色），保持 44vp 热区
        Row.pop();
        Column.pop();
    }
    rerender() {
        this.updateDirtyElements();
    }
    public __resetStateVarsOnReuse__Internal(params: Object): void {
    }
}
