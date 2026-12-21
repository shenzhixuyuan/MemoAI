import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { ChatMessage, MemoryItem, Provider, Attachment, SearchSourceLite, ChatQuote } from '../model/MemoryModel';
import { ChatDao } from '../data/ChatDao';
import { EpisodeDao } from '../data/EpisodeDao';
import { CHAT_LOCAL_MARK } from '../data/MemoryDb';
import { ProviderDao } from '../data/ProviderDao';
import {
  MemoryService, MemoryCommandKind, ContextBuildResult, MemoryCommandResult, CommandOutcome
} from '../service/MemoryService';
import { LlmService, StreamController, ChatHistoryItem } from '../service/LlmService';
import { TtsService, TtsConfig } from '../service/TtsService';
import { PlainTextService } from '../service/PlainTextService';
import { AttachService, AttachPickResult, MAX_FILES, MAX_IMAGES } from '../service/AttachService';
import { ProviderCapabilityService, EffectiveCapability } from '../service/ProviderCapabilityService';
import { ModelCapability } from '../service/ModelCapability';
import { WebSearchService, SearchConfig, SearchOutcome, SearchPlan } from '../service/WebSearchService';
import { SearchDecider, SearchDecision } from '../service/SearchDecider';
import { SearchModeTabs } from './SearchModeTabs';
import { QUICK_PROMPTS, QuickPrompt } from '../service/QuickPrompts';
import { ChipStore } from '../service/ChipStore';
import { ChipEditor } from './ChipEditor';
import { backNav } from '../service/BackNavService';
import { WeatherService } from '../service/WeatherService';
import { SpeechService } from '../service/SpeechService';
import { AppearanceConfig, AppearanceService, TITLE_PAGE } from '../service/AppearanceService';
import { AvatarService } from '../service/AvatarService';
import { ChatContextService } from '../service/ChatContextService';
import { ThumbBackfillService } from '../service/ThumbBackfillService';
import { EpisodeService } from '../service/EpisodeService';
import { MemorySwitchService } from '../service/MemorySwitchService';
import { HapticService } from '../service/HapticService';
import { LinkService } from '../service/LinkService';
import { LineIcon } from './LineIcon';
import { SendBurst, DissolveCloud } from './Sparks';
import { MarkdownView } from './MarkdownView';
import { MarkdownService } from '../service/MarkdownService';
import { AppDialog } from './AppDialog';
import { MessageMenuDialog, MENU_KEY_DELETE, MENU_KEY_REGEN, MENU_KEY_TOKENS, MENU_KEY_NOTE, MENU_KEY_SPEAKING, MENU_KEY_QUOTE } from './MessageMenuDialog';
import { Logger } from '../common/Logger';
import { Motion } from '../common/Motion';
import { Events } from '../common/Events';

const TAG: string = 'ChatView';

/** 空态展台里照片的落位尺寸（vp）：宽高成对算，避免两处判断不一致 */
interface BgBox {
  w: number;
  h: number;
}

/**
 * 「铺满」允许的最大放大倍数（相对「整张装下」）。
 * 1.3 以上就说明原图比例和展台差太远（横屏放进竖屏），硬铺会裁掉大半张脸，
 * 此时改成整张装下；竖屏图两个倍数几乎相等，照旧铺满。
 */
const COVER_MAX_ZOOM: number = 1.3;

/**
 * 朗读声波的节奏。数值来自对参考动画的逐帧实测（48.7fps 录屏，852×1918）：
 * 每根条是一整条连续的正弦起伏，一个周期约 76 帧 ≈ 1.56s；相邻条相位差 1/4 周期。
 * 之前是「每 220ms 在最低/最高之间整幅翻一次」，周期只有 0.44s，比语音节奏快三倍多，看着像抽搐。
 * 这里把一个周期切成 12 步、每步 130ms，条高按正弦取整 —— 线性插值后就是一条平滑曲线。
 */
const WAVE_STEPS: number = 12;
const WAVE_STEP_MS: number = 130;
/** 竖条高度的中位与振幅（vp）：实测参考动画在 10px~38px 之间，按 3 倍屏换算约 3~13vp */
const WAVE_MID: number = 8.5;
const WAVE_AMP: number = 5.5;

/**
 * 朗读时气泡边缘的呼吸周期。
 * 1.4 秒一次，比一句话的换气略快一点点 —— 太慢看不出来，太快会变成闪烁干扰读字。
 */
const BREATH_MS: number = 1400;

/**
 * 发完消息后「顶到底」的那一下回弹。
 *
 * 0.012 = 纵向拉伸 1.2%，肉眼几乎看不出形变，但松手弹回时手上有一下「到底了」的确认。
 * 再大就会让整块文字一起糊一下，反而显廉价。
 */
const JELLY_NUDGE: number = 0.012;

/** 删除时先淡出再摘掉：气泡自身的淡化时长（要和行上 .animation 的值一致） */
const DELETE_FADE_MS: number = 260;
/**
 * 删除整段消散的时长：行真正从列表里摘掉、下面的行补上来，是在这一刻。
 *
 * 比淡出（260）长一截，是为了让那簇粒子有时间散开并淡到 0 —— 粒子挂在被删的这一行上，
 * 行一摘，粒子跟着消失。这个值要和 DissolveCloud 的 lifetime 对齐（520 + 20 余量）。
 * 再长就拖手感了：删一条要等半秒才开始补位。
 */
const DELETE_DISSOLVE_MS: number = 540;

/**
 * 展台照片 ⇄ 全屏预览的共享元素 id。
 * 两侧（ChatView 的展台 Image、Index 的预览 Image）必须写同一个字符串。
 */
export const STAGE_PREVIEW_ID: string = 'stagePhoto';

/**
 * 气泡内头像直径（vp）。头像 + 昵称做成气泡的「头部行」，正文从下一行起吃满气泡宽度 ——
 * 头像不再独占一整列，气泡下半部分不会被挖掉一条空白。
 *
 * 24vp 太小，几乎认不出是谁；放大到 32vp（参考 QQ 聊天里头像的观感比例）。
 * 1.13 加白边相框时只改了空态的大头像，气泡里这一层保持正圆：
 * 它每天被扫几十次，是「这句话是谁说的」的署名，加了相纸留白与投影反而每行都在抢注意力。
 */
const BUBBLE_AVATAR: number = 32;
const BUBBLE_AVATAR_GAP: number = 8;
/** 气泡左右外边距：长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边 */
const BUBBLE_MARGIN: number = 16;
/** 气泡左右内边距 */
const BUBBLE_PAD_X: number = 14;
/** 文字宽度兜底：粗体字比常规字宽一点点，留 2vp 防止半个字探出气泡（留太多气泡会明显比输入框窄） */
const TEXT_SLACK: number = 2;
/**
 * 流式刷新间隔（ms）。模型通常每几十毫秒推一段 delta，逐段 setState 会让 Markdown
 * 每段重解析一次、布局每段重排一次，肉眼就是抽帧；攒到 60ms 刷一次 ≈16fps，接近逐字打出。
 */
const STREAM_FLUSH_MS: number = 60;
/** 手指纵向移动超过这个距离（vp）才判定为「用户想往回看」，避免轻点时误停跟随 */
const SCROLL_INTENT_DP: number = 8;
/**
 * 果冻回弹的两个参数。
 *
 * EdgeEffect.Spring 只让内容「滑出去再弹回来」，列表本身的形状不变，所以看上去是硬邦邦的
 * 撞墙。这里在越界的那一段额外给列表一个纵向拉伸：拉得越多、长得越慢（阻尼），
 * 松手后回到 1 —— 形变 + 回弹叠在一起才是 iOS 那种「果冻」手感。
 *
 * GAIN：每越界 1vp 换来多少形变；MAX：拉到头最多形变多少（再往上拉不动了）。
 */
const JELLY_GAIN: number = 0.0009;
const JELLY_MAX: number = 0.045;
/**
 * 输入框上方那一格的行高（vp）。
 *
 * 快捷胶囊和录音面板共用这一格：胶囊 34、面板 92。取较大者的高度占位，
 * 面板因此能完整盖住胶囊而不是把胶囊顶上去。面板高度 = 44（声波）+ 8 间距 +
 * 16（一行 12fp 文案）+ 24（上下 padding）≈ 92。
 */
const CHIP_ROW_H: number = 34;
const RECORD_PANEL_H: number = 92;
/**
 * 内存里最多留多少条消息。
 *
 * 列表是 ForEach（不是 LazyForEach），ArkUI 要为**每条**都建一份组件树；
 * 聊到几百轮时首帧和滚动都会越来越慢。超过上限就裁掉最老的，
 * 它们仍在库里（带 createdAt 索引），顶部「加载更早」能取回来。
 */
const MAX_IN_MEMORY: number = 120;
/** 向上翻页的条数 */
const PAGE_SIZE: number = 40;
/** 进模型的历史条数上限：加载更早只是回看，不该顺手把上下文也撑大、每轮多花钱 */
const HISTORY_MAX: number = 40;

/**
 * 引用条上最多留多少字。
 * 输入框上方只有一行的位置；同时这句话还会拼进发给模型的正文，
 * 留太长等于把上文整段再发一遍 —— 240 字足够看清「引的是哪一句」。
 */
const QUOTE_MAX: number = 240;

/**
 * 输入框上方的快捷提问（数据在 QuickPromptService，可增删、可排序）。
 * label 是胶囊上的短词，prompt 是真正填进输入框的内容 ——
 * 只填不发：点了先让用户看见自己要问什么，还能顺手改两个字，比直接发出去安全。
 * `kind = 'weather'` 的那只先定位拿到城市名，只把「地址 + 日期」填进去，天气数据交给模型去查。
 */

/** 对话页：文字优先输入 -> 带记忆上下文的大模型 -> 文字回复 -> 用户按需点播放 */
@Component
export struct ChatView {
  @State messages: ChatMessage[] = [];
  /** 库里还有更早的消息（启动时多取一条探出来；被裁掉的也会把它置 true） */
  @State hasOlder: boolean = false;
  @State loadingOlder: boolean = false;
  @State inputText: string = '';
  /**
   * 当前引用（undefined = 没在引用）。
   *
   * 长按任意一条气泡选「引用回复」，这段话就贴到输入框上方，直到发出去或点 × 取消。
   * 只存文本、不存被引用消息的 id：那条随时可能被删（长按删除 / 清空对话），
   * 存 id 的话引用条会变成一个指不到任何东西的空壳，而存原文永远读得懂。
   */
  @State quote: ChatQuote | undefined = undefined;
  /** 引用原文 → 解析结果。同一条引用只解析一次，见 quoteOf() */
  private quoteCache: Map<string, ChatQuote> = new Map<string, ChatQuote>();
  /**
   * 已经处理完、等待随下一条消息发出去的附件。
   * 只放「已压好、已落沙箱」的成品，处理中的那一张不进来 ——
   * 否则用户点发送时可能发出去一个空壳。
   */
  @State pendingAttachments: Attachment[] = [];
  /** + 菜单「图片/拍照」能不能点：由服务商能力三层判定得出，同步缓存供手势回调使用 */
  @State capVision: boolean = false;
  @State capAudio: boolean = false;
  /** + 菜单（自绘半模态，不用 bindSheet：与现有 Motion 转场同一套参数，行为可预期） */
  @State showAttachSheet: boolean = false;
  /** 正在压缩/解析附件，输入栏显示进度并禁用发送 */
  @State attaching: boolean = false;
  /** 点击气泡里的图片 → 全屏看（预览层在 Index，这里不持有状态） */
  @State status: string = '文字聊天优先：「记住…」直写记忆，「查看记忆」列出，「忘掉第 N 条」删除；命令说明见「我的」';
  @State isThinking: boolean = false;
  /**
   * 准备阶段：'search' 联网检索 / 'memory' 整理记忆 / 'attach' 读附件 / 'think' 等首字。
   * 发送后到第一个字回来之前，这段等待最容易被误判成卡死（搜索 + 记忆召回 + 图片转码
   * 叠加起来在真机上能到 2~4 秒），所以骨架气泡必须说清「在等什么」。
   */
  @State prepStage: string = '';
  /** 骨架条呼吸相位：0.55 ↔ 1 来回，配合 animation 就是"活着"的感觉 */
  @State skelAlpha: number = 0.55;
  /** 联网开关与可用态（配置持久化在 WebSearchService，这里是界面副本） */
  @State searchOn: boolean = false;
  /** 'off' 不搜 / 'auto' 按 SearchDecider 判断 / 'always' 每条都搜 */
  @State searchMode: string = 'off';
  @State searchReady: boolean = false;
  /** 本轮检索命中的来源条数：>0 时在状态栏里如实说明，用户才知道答案带没带网页 */
  @State searchHits: number = 0;
  private searchConfig: SearchConfig = { provider: 'bocha', apiKey: '', count: 3, enabled: false };
  /**
   * 最近一次点过的胶囊：只在「输入框内容与它的预设一字不差」时用来生成检索计划。
   * 不放进 @State —— 它不参与渲染，跟着 @State 反而会多触发一轮无关刷新。
   */
  private appliedPrompt: QuickPrompt | undefined = undefined;
  /**
   * 快捷胶囊列表：**持久化在 `ChipStore` 里**，不再是固定的常量表。
   *
   * 两个入口改同一份数据（对话页长按 / 系统设置 → 主页小胶囊），
   * 读的是同一张 preferences 表，写完广播 CHIPS_CHANGED，两边都重载 ——
   * 各存一份必然出现「设置里删了、回到对话页还在」。
   * 只有天气那只带 kind='weather'，点了先去定位取真实天气。
   */
  @State quickPrompts: QuickPrompt[] = QUICK_PROMPTS;
  /** 胶囊编辑界面是否展开（长按任意胶囊进入） */
  @State chipEditing: boolean = false;
  /** 胶囊被改（任一处入口）时重载，必须放在 @State 之外单独监听 */
  @StorageLink(Events.CHIPS_CHANGED) @Watch('reloadChips') chipVersion: number = 0;
  /** 正在定位/取天气：胶囊就地显示省略号，避免点了没反应 */
  @State weatherBusy: boolean = false;
  /** 语音输入（长按话筒识别）：已恢复，识别结果只填输入框、不自动发送 */
  @State isListening: boolean = false;
  /**
   * 自动播报开关：与 TtsService 共用 AppStorage 里的同一个值。
   * 之前是 @State + 每次 reload 从 preferences 异步回灌，任何一趟迟到的读取都会把
   * 刚打开的开关打回 false —— 表现就是「打开没反应，过一会儿自己关了」。
   */
  @StorageLink(TtsService.AUTO_SPEAK_KEY) autoSpeak: boolean = false;
  @State ttsReady: boolean = true;
  private ttsConfig: TtsConfig = {
    engine: 'system', autoSpeak: false, person: 13, speed: 1.0, voice: '13',
    appId: '', apiKey: '', baseUrl: '', model: ''
  };
  /** 骨架呼吸定时器 */
  private skelTimer: number = -1;
  @State showMemoryBar: boolean = false;
  @State lastMemories: MemoryItem[] = [];
  /**
   * 正在朗读的那条消息，用「消息 key」而不是列表下标。
   * 下标在删消息 / 流式回复落库后会整体错位，导致高亮跑到别的气泡上（和长按删错同一个根因）。
   */
  @State playingKey: number = -1;
  /**
   * 声波动画的相位（0~3 循环）。每 220ms 前进一格，四根竖条按各自节奏换高度。
   * 只在有朗读在跑时由 waveTimer 驱动，停播立刻归位 —— 不跑空转定时器。
   */
  @State wavePhase: number = 0;
  /** 声波动画定时器句柄（-1 表示没在跑） */
  private waveTimer: number = -1;
  /**
   * 刚刚复制成功的那条消息（消息 key，-1 表示没有）。
   * 复制图标会变成绿色对勾，1.6 秒后自动变回 —— 只靠 toast 的话，
   * 复制图标本身没有任何变化，用户会怀疑「到底复制上没有」。
   */
  @State copiedKey: number = -1;
  private copiedTimer: number = -1;
  /**
   * 正在淡出的那条消息（消息 key，-1 表示没有）。
   *
   * 删除不是「数据一改、格子瞬间消失」：先让这一条淡出缩小 130ms，再真正从列表里摘掉，
   * 剩下的行才有时间补上来。直接用 animateTo 包 splice 也能看到收拢，但被删的那条
   * 是硬消失的 —— 看起来像闪了一下，而不是「这条没了」。
   */
  @State deletingKey: number = -1;
  /**
   * 被删那一行的实际尺寸（vp），给消散粒子当发射范围。
   *
   * 为什么要提前量：粒子的发射矩形必须等于这一行的真实大小，用 100% 会在
   * 「Stack 尺寸由子节点撑开、子节点又要百分比」的循环里退化成整屏铺开。
   * 每行布局完就把自己的尺寸记进 rowBoxes（onAreaChange），删除时按 key 取。
   */
  @State delW: number = 200;
  @State delH: number = 80;
  private rowBoxes: Map<number, string> = new Map();
  /**
   * 正在「恢复」的那一条（key）。
   *
   * 目前没有撤销入口（用户 12-12 明确说那条「已删除一条消息 / 撤销」的横幅太傻，去掉了），
   * 但这段起始态留着：将来若把撤销挪到长按菜单或手势上，恢复时的淡入即刻可用。
   * 它现在恒为 -1，对渲染没有任何影响。
   */
  @State restoringKey: number = -1;
  /**
   * 朗读呼吸的相位：正在朗读的那条气泡边缘在「很淡的绿描边」与「稍亮一点」之间来回。
   *
   * 和声波分开两个节奏：声波 130ms（跟着字走），呼吸 1400ms（跟着一口气走）。
   * 用同一个相位的话，气泡会以每秒 7 次的频率抖，看着像报警而不是在说话。
   */
  @State breath: boolean = false;
  private breathTimer: number = -1;
  /**
   * 展台照片是否暂时让位给全屏预览。
   *
   * 共享元素转场要求同一个 id 同时只有一个节点在树上，否则系统不知道该从哪个几何开始插值。
   * 预览打开期间把展台那张藏起来，关闭时再放回来（预览是整屏黑底，藏了也看不出来）。
   */
  @State stageDim: boolean = false;
  /**
   * 点展台照片是否全屏预览（默认关闭，开关在「角色设置 → 对话照片」下面）。
   * 关着的时候点照片什么都不做 —— 照片是摆在那给人看的，不是入口。
   */
  @State stagePreviewOn: boolean = false;
  /**
   * 发送时的粒子迸发是否在场。
   *
   * 只是「挂上/摘下」这一个开关：粒子本身的生命周期由 Particle 组件自己管，
   * 挂上就开吐、摘下就整棵树消失。900ms 后摘 —— 粒子寿命 800ms，
   * 摘早了尾巴会被直接切掉，看着像被谁掐灭。
   */
  @State sendBurst: boolean = false;
  private burstTimer: number = -1;
  /** 预览层是否由展台打开（只有这种情况才需要恢复 stageDim，气泡里的图片不受影响） */
  private previewFromStage: boolean = false;
  @StorageLink('previewPath') @Watch('onPreviewPathChange') previewPath: string = '';
  /**
   * 录音音量（0~1）。端侧 ASR 引擎不吐音量，所以这个值是「模拟」出来的：
   * 检测到有人说话（vadBegin）时给一个带抖动的中高值，没人说话时回落到接近 0。
   */
  @State micLevel: number = 0;
  private micTimer: number = -1;
  /** 引擎是否报告「正在说话」。静音时圆环收缩，说话时跳动 */
  private micSpeaking: boolean = false;
  /**
   * 正在生成的那条回复单独用状态变量承载，不放进 ForEach 列表。
   * 原因：ForEach 只在 key 变化时重建条目，把「先空后长文」的气泡放进列表里，
   * 内容变了 key 没变，气泡就会永远空白 —— 这就是"只显示一个小圆圈"的根因。
   */
  @State streamText: string = '';
  @State isStreaming: boolean = false;
  /**
   * 生成时是否自动跟随到底部。
   * 用户手动往回翻看历史时置 false（停止跟随），滑回底部或重新提问时恢复 true。
   */
  @State autoFollow: boolean = true;
  /** 手指按在列表上：期间不做任何自动滚动，避免和用户的手势抢方向 */
  private userHolding: boolean = false;
  /**
   * 果冻形变量（纵向拉伸比例，0 = 未形变）。
   *
   * 只在越界（拉到最顶继续下拉 / 拉到最底继续上拉）时累加，松手或滚回正常区间就归零。
   * 必须走 animateTo 归零：直接赋值会让形变瞬间消失，那就成了「撞墙」而不是「回弹」。
   */
  @State jelly: number = 0;
  /** 按下时的纵坐标（vp），配合 SCROLL_INTENT_DP 判断拖动方向 */
  private touchStartY: number = 0;
  /** 上一帧手指的纵坐标（vp）：果冻形变要的是「这一帧比上一帧多拉了多少」，不是累计位移 */
  private lastTouchY: number = 0;
  /**
   * 正在「飞进发送按钮」的那段文字。
   *
   * 点发送后输入框必须立刻空出来（否则文字会既在框里又飘在空中，等于发了两遍），
   * 所以文字在点击那一刻就交给这份副本，由它负责飞完这 240ms。
   * 空串 = 没有在飞。
   */
  @State flyText: string = '';
  /**
   * 起飞进度 0 → 1。驱动两件事：那份文字向发送按钮收缩淡出，以及按钮自己放大上浮。
   * 用一个进度而不是两个布尔，是为了让两者严格同步 —— 分开写必然一快一慢。
   */
  @State flyProgress: number = 0;
  /** 节流缓冲：还没刷到界面上的流式增量 */
  private pendingText: string = '';
  /** 节流定时器句柄（-1 表示没有在跑的定时器） */
  private flushTimerId: number = -1;
  /** 外观设置：字号/行距/段间距/宽度/字体，切换后立即生效 */
  @State appearance: AppearanceConfig = {
    displayMode: 'system', interfaceFont: '', listView: 'card', immersiveStatus: false,
    bodyFont: '', bodyFace: 'system', bodyFontSize: 17, lineHeight: 1.6, paragraphSpacing: 10, bodyWidth: 75
  };
  @StorageLink(AppearanceService.VERSION_KEY) @Watch('reloadAppearance') appearanceVersion: number = 0;
  @StorageLink(AvatarService.VERSION_KEY) @Watch('reloadAvatars') avatarVersion: number = 0;
  /** 搜索配置在设置页改过之后，对话页这边要重新读一次（否则开关还是旧的可用态） */
  @StorageLink(WebSearchService.VERSION_KEY) @Watch('reloadSearch') searchVersion: number = 0;
  /** 语音配置改了（换引擎/音色/默认播报）：+ 菜单与自动朗读都要按新配置走 */
  @StorageLink(TtsService.VERSION_KEY) @Watch('reloadTts') ttsVersion: number = 0;
  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 整库被恢复（本机或 WebDAV）后自增：内存里的消息列表必须整表重读 */
  @StorageLink('dataRestored') @Watch('onDataRestored') dataRestored: number = 0;
  @State myAvatar: string = '';
  @State aiAvatar: string = '';
  /**
   * 对话空态的全屏背景照片（「我的 → 头像 → 对话背景」里换）。
   * 和 AI 头像分开存：换背景不动头像，换头像也不动背景。
   */
  @State bgImage: string = '';
  /** 那张照片落盘后的像素尺寸（0 = 老数据没记过），用来判断该铺满还是按原尺寸放 */
  @State bgW: number = 0;
  @State bgH: number = 0;
  /** 照片展示区实测尺寸（vp），由 onAreaChange 记下，不写死屏幕宽度 */
  @State stageW: number = 0;
  @State stageH: number = 0;
  /** AI 昵称：标题栏居中显示，可在「角色设置」里改（默认「记忆伙伴」） */
  @State aiName: string = '记忆伙伴';
  /** 「换个新上下文」的边界时间：早于它的消息不再进入 history / system prompt */
  private contextStart: number = 0;
  /** 沉浸式状态栏开启时，标题栏自己补状态栏高度 */
  @State headerTop: number = 0;
  /** 聊天列表的实测宽度（vp）：气泡宽度按它直接算，不再靠层层百分比换算 */
  @State listWidth: number = 0;
  /** API Key 是否已配好：空态里据此决定要不要给「去配置」入口 */
  @State llmReady: boolean = true;
  /** 历史消息是否已从库里读出来：没读完就渲染空态，冷启会先闪一下操作指引再跳出消息 */
  @State historyLoaded: boolean = false;
  /**
   * 切回对话页时重新确认一次配置状态。
   *
   * 以前这里监听的是 settingsEnter（进设置页时广播），方向正好反了：
   * 「进设置 → 改/删 Key → 回对话」这条最常见的路径上，广播发生在改动之前，
   * 回到对话页没有任何信号，llmReady 就一直是上一次的值 —— 表现为「明明清空了 Key 还显示已配置」。
   * 现在改成 Index 在切到对话 Tab 时广播 chatEnter，读的是「回到对话」这一刻的真实状态。
   */
  @StorageLink('chatEnter') @Watch('refreshReady') chatEnter: number = 0;
  /**
   * 桌面卡片点了某一颗胶囊。
   * Index 只管切 Tab，真正的「找到这只并发送」在这里 —— 它和用户手点胶囊是同一段逻辑，
   * 否则卡片会走出一条只有它自己才有的发送分支，直发开关、检索计划全对不上。
   */
  @StorageLink('widgetIntent') @Watch('onWidgetIntent') widgetIntent: string = '';
  private lastWidgetIntent: string = '';
  /** 进设置页也刷一次，改完 Key 还没离开设置页时气泡条不至于落后 */
  @StorageLink('settingsEnter') @Watch('refreshReady') settingsEnter: number = 0;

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
   * 空态：一条消息都没有（且不在生成中）时，中间那块整片让给照片。
   *
   * 一旦有消息就退回普通列表 —— 照片和气泡抢同一块地方，谁都不好看。
   */
  private photoMode(): boolean {
    return this.historyLoaded && this.messages.length === 0 && !this.isStreaming;
  }

  /**
   * 气泡正文可用宽度（vp）：气泡宽 − 左右内边距 − 兜底余量。
   * 这个数字只做「上限」用，气泡本身仍是随内容收缩的：短句窄、长句到上限后自动换行。
   */
  private bubbleTextWidth(): number {
    return Math.max(120, this.bubbleMaxWidth() - BUBBLE_PAD_X * 2 - TEXT_SLACK);
  }

  /** 清掉节流缓冲和定时器（新开一轮 / 停止 / 清空对话时必须调用，否则旧尾巴会漏到下一轮） */
  private resetStreamBuffer(): void {
    if (this.flushTimerId >= 0) {
      clearTimeout(this.flushTimerId);
      this.flushTimerId = -1;
    }
    this.pendingText = '';
  }

  /** 收尾：同步把缓冲补进 streamText（不走动画，保证落库内容与界面一致） */
  private flushTail(): void {
    if (this.flushTimerId >= 0) {
      clearTimeout(this.flushTimerId);
      this.flushTimerId = -1;
    }
    if (this.pendingText.length > 0) {
      this.streamText = this.streamText + this.pendingText;
      this.pendingText = '';
    }
  }

  /**
   * 一次刷新：把攒下的增量拼到气泡上，并做一次短过渡。
   * 过渡时长必须短于刷新间隔，否则动画会一直追着新内容跑、反而显钝。
   */
  private flushStream(): void {
    this.flushTimerId = -1;
    if (this.pendingText.length === 0) {
      return;
    }
    const chunk: string = this.pendingText;
    this.pendingText = '';
    // 文字换行把气泡撑高时，底边是滑下去的，而不是瞬间跳一整行
    this.getUIContext().animateTo({ duration: 56, curve: Curve.EaseOut }, (): void => {
      this.streamText = this.streamText + chunk;
    });
    this.scrollToBottom(false);
  }

  /**
   * 刷新间隔随正文长度自适应。
   * 每次上屏都要重建「正在长的那一段」Text（见 MarkdownView 的 key 说明），
   * 段落越长重建越贵。短文本用 60ms 保住逐字感，长文本放宽到 130ms 换取不掉帧。
   */
  private flushInterval(): number {
    const total: number = this.streamText.length + this.pendingText.length;
    if (total < 600) {
      return STREAM_FLUSH_MS;
    }
    return total < 1600 ? 90 : 130;
  }

  /** 收到一段流式增量：先攒着，够一个刷新周期再统一上屏 */
  private appendDelta(delta: string): void {
    this.pendingText = this.pendingText + delta;
    if (this.flushTimerId < 0) {
      this.flushTimerId = setTimeout((): void => { this.flushStream(); }, this.flushInterval());
    }
  }

  /** 跟随到底部：用户按住列表或已手动回翻时不打扰 */
  private scrollToBottom(animated: boolean): void {
    if (!this.autoFollow || this.userHolding) {
      return;
    }
    this.scroller.scrollTo({ xOffset: 0, yOffset: 99999, animation: animated });
  }

  /**
   * 刚发出/刚收到一条消息：把列表送到底，并轻轻顶一下。
   *
   * 为什么不能只在 push 之后调一次 scrollToBottom：
   * 那一刻新 item 还没测量出高度，滚到底只能滚到「旧的底」，
   * 等它真正长出来，人已经停在上面一屏了 —— 这就是「发出去之后列表不跟手」。
   * 所以分两拍：立刻滚一次（接住当前高度），160ms 后等布局落定再滚一次并回弹。
   *
   * 回弹是自己做的，不指望 EdgeEffect.Spring：那个只在手指拖越界时才触发，
   * 程序化 scrollTo 到底不会弹。
   */
  private followNewMessage(): void {
    this.autoFollow = true;
    this.userHolding = false;
    this.scrollToBottom(true);
    setTimeout((): void => {
      this.scrollToBottom(true);
      this.nudgeJelly();
    }, 160);
  }

  /** 到底的那一下：瞬间拉伸一点点，再用弹性曲线收回（只改列表自身的纵向比例，不碰排版） */
  private nudgeJelly(): void {
    if (!this.autoFollow || this.userHolding) {
      return;
    }
    // 手指正拉着（jelly 已经不小）就别叠加，否则会突然变长一块
    if (this.jelly > 0.004) {
      return;
    }
    this.jelly = JELLY_NUDGE;
    setTimeout((): void => { this.releaseJelly(); }, 40);
  }

  /** 是否已经贴到底部（List 太短、滚不动时也算贴底） */
  private atBottom(): boolean {
    try {
      return this.scroller.isAtEnd();
    } catch (e) {
      return true;
    }
  }

  /**
   * 越界检测：把「手指还想往哪拉」和「列表实际还能往哪走」对一下。
   *
   * 列表到顶后继续下拉、或到底后继续上拉，都说明手指已经越过边界 ——
   * 这段多余的位移就是果冻形变的来源。返回 true = 这次位移属于越界。
   *
   * 注意 Scroller 只有 isAtEnd()，没有 isAtStart()（API 12~26 都如此），
   * 「在最顶」要用 currentOffset().yOffset <= 0 自己判。
   */
  private overScrolled(offset: number): boolean {
    try {
      if (offset > 0 && this.scroller.currentOffset().yOffset <= 0) {
        return true; // 已在最顶，手指还在往下拉
      }
      if (offset < 0 && this.scroller.isAtEnd()) {
        return true; // 已在最底，手指还在往上推
      }
    } catch (e) {
      return false;
    }
    return false;
  }

  /** 形变归零：带弹性曲线收回去，这才是「果冻」而不是「撞墙」 */
  private releaseJelly(): void {
    if (this.jelly === 0) {
      return;
    }
    this.getUIContext().animateTo({ duration: 420, curve: Curve.Friction }, (): void => {
      this.jelly = 0;
    });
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
   *
   * 判断口径和 LlmService.resolveActiveConfig 完全一致（当前启用的服务商 + 有 Key + 有地址），
   * 不能用 ConfigService 里那套旧的单服务商字段 —— 多服务商之后它是空的，会误报「没配」。
   * 读库失败一律当「没配」：宁可让用户多点一次「去配置」，也不能在没 Key 时显示「已配置」。
   */
  async refreshReady(): Promise<void> {
    try {
      await this.providerDao.ensureSeed();
      const provider: Provider | undefined = await this.providerDao.getEnabled();
      const ready: boolean = provider !== undefined &&
        provider.apiKey.trim().length > 0 &&
        provider.baseUrl.trim().length > 0;
      this.llmReady = ready;
      // 能力判定随服务商一起刷新：换模型后 + 菜单要立刻知道能不能点图片
      if (provider !== undefined) {
        this.activeBaseUrl = provider.baseUrl;
        this.activeModel = provider.selectedModel.length > 0 ? provider.selectedModel : '';
        const cap: EffectiveCapability =
          await ProviderCapabilityService.load(provider.baseUrl, this.activeModel);
        this.capVision = cap.vision;
        this.capAudio = cap.audio;
      } else {
        this.capVision = false;
        this.capAudio = false;
      }
      Logger.info(TAG, '配置状态：' + (ready ? '已配置' : '未配置') +
        '（服务商=' + (provider !== undefined ? provider.name : '无') +
        '，key=' + (provider !== undefined && provider.apiKey.trim().length > 0 ? '有' : '空') + '）');
    } catch (e) {
      this.llmReady = false;
      Logger.warn(TAG, '读取配置状态失败，按未配置处理：' + (e as Error).message);
    }
  }

  /** 跳到「我的 → 服务商管理」：先写目标子页，再切 Tab，避免只落到设置首页 */
  private goConfigure(): void {
    AppStorage.setOrCreate('settingsPanel', 'providers');
    AppStorage.setOrCreate('navTab', 2);
  }

  /**
   * 空态那颗圆钮：换一张背景照片。
   *
   * 直接走 AvatarService.importBg（独立文件 + 独立键），不经过头像裁剪页 ——
   * 背景是 9:16 铺满，套 1:1 的裁剪框只会把两边切掉。
   */
  private async pickBackground(): Promise<void> {
    try {
      const path: string = await AvatarService.importBg();
      if (path.length === 0) {
        return; // 用户取消
      }
      this.bgImage = path;
      this.getUIContext().getPromptAction().showToast({ message: '背景已更新', duration: 1400 });
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({
        message: '导入失败：' + (e as Error).message, duration: 2400
      });
    }
  }

  /**
   * 点展台照片 → 全屏看。
   *
   * 走的是 Index 根 Stack 上的预览层（和气泡里点图片同一个入口），因为页面内任何层都压不过
   * 底部导航胶囊。区别只在：这里会先把展台那张收起来，让共享元素转场有唯一的源。
   *
   * 转场放在 animateTo 里发起：geometryTransition 本身不产生动画，它只是告诉系统
   * 「这两个是同一个人」，真正的插值要靠这一下动画上下文。
   */
  private openStagePreview(): void {
    if (this.bgImage.length === 0) {
      HapticService.tap();
      this.pickBackground();
      return;
    }
    // 开关关着（默认）：照片只是照片，点它不跳全屏。没照片时上面那条仍然可点，方便设置。
    if (!this.stagePreviewOn) {
      return;
    }
    HapticService.tap();
    this.previewFromStage = true;
    this.getUIContext().animateTo({ duration: Motion.PAGE_IN, curve: Curve.FastOutSlowIn }, (): void => {
      this.stageDim = true;
      AppStorage.setOrCreate('previewPath', this.bgImage);
    });
  }

  /**
   * 预览层关掉了（点黑底 / 返回手势都走这里）。
   * 只处理「由展台打开」的那一次 —— 气泡里的图片预览不该把展台弄没。
   */
  onPreviewPathChange(): void {
    if (this.previewPath.length > 0 || !this.previewFromStage) {
      return;
    }
    this.previewFromStage = false;
    // 这里不再开一层 animateTo：关闭动作由 Index.closePreview 发起、已经在动画上下文里，
    // 再套一层会把内层的属性变化挤成瞬间生效，展台照片就会「啪」地出现而不是缩回来。
    this.stageDim = false;
  }

  reloadAvatars(): void {
    AvatarService.get().then((c): void => {      this.myAvatar = c.mine;
      this.aiAvatar = c.ai;
      this.aiName = c.aiName.length > 0 ? c.aiName : '记忆伙伴';
      this.bgImage = c.bg;
      this.bgW = c.bgW;
      this.bgH = c.bgH;
    });
    AvatarService.getStagePreview().then((on: boolean): void => {
      this.stagePreviewOn = on;
    }).catch((): void => { this.stagePreviewOn = false; });
  }

  /**
   * 重载快捷胶囊。
   *
   * 两处入口共用 `ChipStore`，任一处改完都广播 CHIPS_CHANGED → 这里重新读一遍。
   * 挂 @Watch 而不是只在 aboutToAppear 读：ChatView 在 Tabs 里常驻不重建，
   * 只在设置页改完之后不重读的话，回到对话页还是旧顺序。
   */
  /** 桌面卡片点了一颗胶囊：按 id 找回那只可见胶囊，强制发送 */
  onWidgetIntent(): void {
    if (this.widgetIntent.length === 0 || this.widgetIntent === this.lastWidgetIntent) {
      return;
    }
    this.lastWidgetIntent = this.widgetIntent;
    let chipId: string = '';
    try {
      const obj = JSON.parse(this.widgetIntent) as Record<string, Object>;
      const kind = obj['kind'];
      const id = obj['id'];
      if (typeof kind === 'string' && kind === 'chip' && typeof id === 'string') {
        chipId = id;
      }
    } catch (e) {
      return;
    }
    if (chipId.length === 0) {
      return;
    }
    // 编辑层开着的话先关掉：卡片是从桌面点进来的，用户脑子里没有「我在编辑胶囊」这件事
    this.chipEditing = false;
    ChipStore.load().then((list: QuickPrompt[]): void => {
      for (const q of list) {
        if (q.id === chipId) {
          this.applyQuickPrompt(q, true);
          return;
        }
      }
    }).catch((): void => {});
  }

  reloadChips(): void {
    ChipStore.load().then((list: QuickPrompt[]): void => {
      this.quickPrompts = list;
    }).catch((e: Error): void => {
      Logger.warn(TAG, '读取快捷胶囊失败，沿用内置列表：' + e.message);
    });
  }

  /** 输入框上方那排胶囊此刻是否显示（录音时保持占位，见 build 里的 Stack） */
  private chipRowVisible(): boolean {
    return this.inputText.length === 0 && !this.isThinking && !this.isStreaming &&
      this.quickPrompts.length > 0;
  }

  /** AI 头像兜底：优先显示昵称首字（emoji / 特殊符号也能正常显示） */
  private aiInitial(): string {
    if (this.aiName.length === 0) {
      return 'AI';
    }
    return this.aiName.substring(0, 1);
  }

  /**
   * 标题栏昵称字号分档：昵称最多 36 字，固定大字号下只能看到前几个字，
   * 尾部全是省略号。按实际字符数（emoji 按 1 个）缩放，短名字保持原size，
   * 长名字缩到还能读全的档位；真放不下才走单行省略。
   */
  private titleNameSize(): number {
    const name: string = this.aiName.length > 0 ? this.aiName : '记忆伙伴';
    const count: number = AvatarService.charCount(name);
    const base: number = AppearanceService.titleSize(this.appearance, TITLE_PAGE);
    if (count > 24) {
      return Math.round(base * 0.62 * 10) / 10;
    }
    if (count > 12) {
      return Math.round(base * 0.78 * 10) / 10;
    }
    return base;
  }

  /**
   * 按上下文边界重建 history。
   * 「换个新上下文」之后，边界之前的消息不能再作为上下文发给模型（否则等于没换）。
   *
   * 同时挡掉两类消息：本地命令原文（记住… / 查看记忆 / 换个新上下文）和它们的一行回执。
   * 命令的内容已经变成记忆、并作为「用户画像」拼进 system prompt 了，
   * 再把原文当 history 发一遍，同一句话就是注两次；用户把记忆删掉之后，
   * 这条旧命令还会把内容重新"说"给模型听，等于删除不生效。
   */
  private rebuildHistory(): void {
    this.history = [];
    let skipLocalReply: boolean = false;
    for (const m of this.messages) {
      if (m.createdAt < this.contextStart) {
        continue;
      }
      if (m.usedMemoryIds === CHAT_LOCAL_MARK) {
        skipLocalReply = m.role === 'user';
        continue;
      }
      if (m.role === 'user') {
        if (this.memoryService.isLocalCommand(m.content)) {
          skipLocalReply = true;
          continue;
        }
        skipLocalReply = false;
        // 冷启重建历史时也要把引用带上：同一段对话，实时发出去的和从库里读回来的
        // 在模型眼里必须是同一个东西，否则重启一次应用它的理解就变了。
        let hist: string = m.content;
        const q: ChatQuote | undefined = this.quoteOf(m);
        if (q !== undefined) {
          hist = this.quotePrefix(q) + hist;
        }
        this.history.push({ role: m.role, content: hist } as ChatHistoryItem);
        continue;
      }
      if (skipLocalReply) {
        skipLocalReply = false;
        continue;
      }
      this.history.push({ role: m.role, content: m.content } as ChatHistoryItem);
    }
    // 上下文只取最近 HISTORY_MAX 条：向上翻页看老消息不该让每轮请求也跟着变长。
    // 截断后必须从 user 开头，否则第一句是 assistant 的"半截对话"，部分服务商会直接 400。
    if (this.history.length > HISTORY_MAX) {
      let start: number = this.history.length - HISTORY_MAX;
      if (this.history[start].role !== 'user') {
        start++;
      }
      this.history = this.history.slice(start);
    }
  }

  /**
   * 超过上限就裁掉最老的。
   * 裁掉不等于删掉 —— 库里还在，顶部「加载更早」能取回来；不裁则组件树会一直长。
   */
  private trimMemory(): void {
    if (this.messages.length > MAX_IN_MEMORY) {
      this.messages = this.messages.slice(this.messages.length - MAX_IN_MEMORY);
      this.hasOlder = true;
    }
  }

  /**
   * 入库前把附件正文截短：`attachments` 是整份 JSON 跟着消息存，
   * 一条 200KB 的文本会让冷启时把 40 条全读回来再 parse（最坏 8MB）。
   * 气泡只需要知道「读没读到文字」，正文本身留在沙箱的原件里。
   */
  private slimAttachments(list: Attachment[]): Attachment[] {
    return list.map((a: Attachment): Attachment => {
      const short: Attachment = {
        kind: a.kind, name: a.name, mime: a.mime, size: a.size, path: a.path,
        thumbPath: a.thumbPath, width: a.width, height: a.height, duration: a.duration,
        text: a.text.length > 300 ? a.text.substring(0, 300) : a.text
      };
      return short;
    });
  }

  /** 向上翻一页：插到头部并停在原来那条，别把人甩回几百条之前 */
  private async loadOlder(): Promise<void> {
    if (this.loadingOlder || !this.hasOlder || this.messages.length === 0) {
      return;
    }
    this.loadingOlder = true;
    try {
      const oldest: ChatMessage = this.messages[0];
      const older: ChatMessage[] = await this.chatDao.listOlder(oldest.createdAt, PAGE_SIZE);
      if (older.length === 0) {
        this.hasOlder = false;
        return;
      }
      const keepButton: boolean = older.length >= PAGE_SIZE;
      this.messages = older.concat(this.messages);
      this.hasOlder = keepButton;
      // 顶部「加载更早」本身也是一个 ListItem，算上它才是原第一条的新下标
      const anchor: number = older.length + (keepButton ? 1 : 0);
      setTimeout((): void => {
        try {
          this.scroller.scrollToIndex(anchor);
        } catch (e) {
          this.scroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
        }
      }, 40);
    } catch (e) {
      this.toast('加载更早的对话失败：' + (e as Error).message);
    } finally {
      this.loadingOlder = false;
    }
  }

  private chatDao: ChatDao = new ChatDao();
  private episodeDao: EpisodeDao = new EpisodeDao();
  private providerDao: ProviderDao = new ProviderDao();
  private memoryService: MemoryService = new MemoryService();
  private llm: LlmService = new LlmService();
  /** 朗读走 TtsService：内部按设置分发端侧 / 火山 / 阿里 / OpenAI 兼容 */
  private tts: TtsService = new TtsService();
  /** 语音输入走 SpeechService 的端侧识别（与朗读是两套，互不影响） */
  private speech: SpeechService = new SpeechService();
  private scroller: Scroller = new Scroller();
  private history: ChatHistoryItem[] = [];
  private streamController: StreamController | undefined = undefined;
  /** 轮次序号：用来丢弃上一轮迟到的回调，避免把新一轮的气泡覆盖掉 */
  private turnSeq: number = 0;
  /** 当前启用的服务商（能力判定与「运行时学习」都要用同一组地址+模型） */
  private activeBaseUrl: string = '';
  private activeModel: string = '';

  aboutToAppear(): void {
    this.reloadChips();
    // 冷启动时意图可能已经在 AppStorage 里了（@Watch 不会为初始值触发）
    this.onWidgetIntent();
    /**
     * 侧边右滑 / 返回键：胶囊编辑层是本页内部的一层覆盖，不进路由栈。
     * 不注册的话系统把它当成「首页右滑」——直接把应用退到桌面，编辑到一半心血全没了。
     * 只在这层真的开着时消费返回；平时一律返回 false，保留原来「对话页右滑退到桌面」的手感。
     */
    backNav.register('chat', (): boolean => {
      if (this.chipEditing) {
        this.chipEditing = false;
        return true;
      }
      return false;
    });
    AppearanceService.get().then((c: AppearanceConfig): void => {
      this.appearance = c;
      this.headerTop = c.immersiveStatus ? 28 : 0;
    });
    this.reloadAvatars();
    this.refreshReady();
    this.loadSearchConfig();
    this.loadTtsConfig();
    // 语音识别（ASR）：中间结果直接覆盖输入框（拼接会出现叠字），
    // 状态只影响状态栏，绝不碰 playingKey —— 那是朗读自己的状态
    this.speech.onState = (state: string): void => {
      this.status = state;
    };
    this.speech.onNotice = (text: string): void => {
      this.getUIContext().getPromptAction().showToast({ message: text, duration: 2200 });
    };
    this.speech.onResult = (text: string, isFinal: boolean): void => {
      this.inputText = text;
      if (isFinal && !this.isListening) {
        this.status = '语音已转成文字，确认后点「发送」';
      }
    };
    this.speech.onSpeechState = (speaking: boolean): void => {
      this.micSpeaking = speaking;
    };
    // 应用启动时恢复已导入的自定义字体
    const uiContext = this.getUIContext();
    AppearanceService.restoreFonts((name: string, path: string): void => {
      uiContext.getFont().registerFont({ familyName: name, familySrc: 'file://' + path });
    });
    this.tts.onState = (state: string): void => {
      this.status = state;
      if (state.length === 0 && this.playingKey >= 0) {
        this.playingKey = -1; // 播报结束
        this.stopWave();
      }
    };
    // 提示只负责告诉用户发生了什么，绝不能顺手把播放态收掉：
    // 「内容较长，先读前 N 字」「云端没配好，已用系统音色」「男声没下载，已改女声」都是**照常在播**的，
    // 只有 onState('') 才是真的播完。真正的失败路径（合成/播放报错）都会同时给出 onState('')。
    this.tts.onNotice = (text: string): void => {
      this.getUIContext().getPromptAction().showToast({ message: text, duration: 2200 });
    };
    // 多取一条只为判断「库里还有没有更早的」，判断完就丢掉这条，列表只放一页
    this.chatDao.listRecent(PAGE_SIZE + 1).then((raw: ChatMessage[]) => {
      this.hasOlder = raw.length > PAGE_SIZE;
      this.messages = raw.length > PAGE_SIZE ? raw.slice(raw.length - PAGE_SIZE) : raw;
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
      // 冷启后补一次历史图片的缩略图（升级前发的图没有 thumbPath，会按主图解码）。
      // 延迟 2.5s：首帧、滚动定位、上下文重建都做完了再动，别和它们抢 CPU。
      // 服务内部有单飞 + 一次会话只跑一次的闸，重复触发不会叠加。
      setTimeout((): void => {
        ThumbBackfillService.runIfNeeded();
      }, 2500);
    });
  }

  /**
   * 恢复备份后整库被替换：重读消息、按新边界重建 history。
   * 不处理的话，界面上还挂着恢复前的对话，用户接着发消息会把旧上下文带回模型 ——
   * 数据库里已经没有这些消息了，模型却还能"看见"，等于恢复没生效。
   */
  onDataRestored(): void {
    if (this.isThinking || this.isStreaming) {
      return; // 正在生成时不动，避免把流式气泡冲掉
    }
    this.chatDao.listRecent(PAGE_SIZE + 1).then((raw: ChatMessage[]): void => {
      this.hasOlder = raw.length > PAGE_SIZE;
      this.messages = raw.length > PAGE_SIZE ? raw.slice(raw.length - PAGE_SIZE) : raw;
      ChatContextService.startAt().then((since: number): void => {
        this.contextStart = since;
        this.rebuildHistory();
        this.lastMemories = [];
        this.showMemoryBar = false;
        this.isStreaming = false;
        this.resetStreamBuffer();
        this.streamText = '';
      });
    });
  }

  aboutToDisappear(): void {
    backNav.unregister('chat');
    this.resetStreamBuffer();
    this.stopSkeleton();
    this.stopWave();
    this.stopMicLevel();
    if (this.copiedTimer >= 0) {
      clearTimeout(this.copiedTimer);
      this.copiedTimer = -1;
    }
    if (this.streamController) {
      this.streamController.cancel();
      this.streamController = undefined;
    }
    this.speech.stopListening();
    this.speech.release();
    this.tts.release();
  }

  /**
   * 附件里的文字并进本轮正文。
   * 文件走这条路（本地抽文本，任何模型都能用）；图片不支持时补一句说明，
   * 免得模型对着「请看看这些图片」却一个字都看不到，答得牛头不对马嘴。
   */
  private composePromptText(text: string, list: Attachment[]): string {
    let out: string = text;
    let imageCount: number = 0;
    for (const a of list) {
      if (a.kind === 'image') {
        imageCount++;
        continue;
      }
      if (a.kind === 'file') {
        if (a.text.trim().length > 0) {
          out += '\n\n【附件：' + a.name + '】\n' + a.text;
        } else {
          out += '\n\n【附件：' + a.name + '，未能提取到文字内容（可能是扫描版或纯图片 PDF）】';
        }
      }
    }
    if (imageCount > 0 && !this.capVision) {
      out += '\n\n（我发了 ' + imageCount + ' 张图片，但当前模型看不了图，请忽略图片内容）';
    }
    return out;
  }

  /** 消息在引用条上的署名：自己说的「我」，AI 说的用当前昵称 */
  private quoteName(msg: ChatMessage): string {
    if (msg.role === 'user') {
      return '我';
    }
    return this.aiName.length > 0 ? this.aiName : '记忆伙伴';
  }

  /**
   * 长按气泡 → 引用回复：把这段话摘出来挂到输入框上方。
   * 走 forCopy 是因为引用条只有一行位置，`**加粗**`、`- 列表` 这类标记在条上只会占地方；
   * 真正发给模型的也是这份干净文本，两边看到的是同一句话。
   */
  private startQuote(msg: ChatMessage | undefined): void {
    if (msg === undefined) {
      return;
    }
    let text: string = PlainTextService.forCopy(msg.content).replace(/\s+/g, ' ').trim();
    if (text.length === 0) {
      // 纯附件消息没有文字可引：留一句说明，别让引用条变成一条空白
      text = msg.attachments.length > 0 ? '（图片 / 附件）' : '（这条没有文字）';
    }
    if (text.length > QUOTE_MAX) {
      text = text.substring(0, QUOTE_MAX) + '…';
    }
    HapticService.confirm();
    this.quote = { role: msg.role, name: this.quoteName(msg), text: text } as ChatQuote;
  }

  private clearQuote(): void {
    HapticService.tap();
    this.quote = undefined;
  }

  /** 某条消息自己带的引用（气泡里的那条灰底引用块）；没有引用返回 undefined */
  private quoteOf(msg: ChatMessage): ChatQuote | undefined {
    if (msg.quote === undefined || msg.quote.length === 0) {
      return undefined;
    }
    // 每次输入框改一个字，整个 build 都会重跑一遍；120 条消息逐个 JSON.parse 是白花的开销。
    // 按原文缓存（同一段引用只解析一次），引用条本身很少，缓存不会长。
    const hit: ChatQuote | undefined = this.quoteCache.get(msg.quote);
    if (hit !== undefined) {
      return hit;
    }
    try {
      const q: ChatQuote = JSON.parse(msg.quote) as ChatQuote;
      this.quoteCache.set(msg.quote, q);
      return q;
    } catch (e) {
      return undefined;
    }
  }

  /**
   * 引用前缀的唯一写法（本轮 prompt 与 history 都用它，两边一个字都不能差）。
   *
   * 为什么必须带名字与「原话」二字：模型看到一段没有出处的引文，很容易把它当成新指令；
   * 而只挂进 prompt、不进 history 的话，下一轮用户说「接着刚才引的那句」它就又不知道指哪了。
   */
  private quotePrefix(q: ChatQuote): string {
    return '【引用「' + q.name + '」的原话】' + q.text + '\n\n';
  }

  /** 把待发图片转成 base64 data URL。不支持视觉时返回空数组（绝不让它撞 400） */
  private async collectImageUrls(list: Attachment[]): Promise<string[]> {
    const urls: string[] = [];
    if (!this.capVision) {
      return urls;
    }
    for (const a of list) {
      if (a.kind !== 'image') {
        continue;
      }
      try {
        urls.push(await AttachService.toDataUrl(a));
      } catch (e) {
        Logger.warn(TAG, '图片转 base64 失败：' + (e as Error).message);
      }
    }
    return urls;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  /** 骨架条呼吸：620ms 一个来回，比旋转圈安静，也不会每帧重排 */
  private startSkeleton(): void {
    if (this.skelTimer >= 0) {
      return;
    }
    this.skelAlpha = 0.55;
    // 必须用 animateTo 包裹：隐式 .animation() 只作用于「本组件」的属性变化，
    // 骨架条的 opacity 挂在子 Row 上，父容器的 animation 管不到它们
    this.skelTimer = setInterval((): void => {
      this.getUIContext().animateTo({ duration: 620, curve: Curve.EaseInOut }, (): void => {
        this.skelAlpha = this.skelAlpha > 0.7 ? 0.5 : 1;
      });
    }, 620);
  }

  private stopSkeleton(): void {
    if (this.skelTimer >= 0) {
      clearInterval(this.skelTimer);
      this.skelTimer = -1;
    }
    this.skelAlpha = 1;
  }

  /** 骨架气泡上的文案：把「在等什么」直接写出来，比一个「正在思考…」有用得多 */
  private stageText(): string {
    if (this.prepStage === 'search') {
      return '正在联网查找资料…';
    }
    if (this.prepStage === 'memory') {
      return '正在整理相关记忆…';
    }
    if (this.prepStage === 'attach') {
      return '正在处理附件…';
    }
    return '正在思考…';
  }

  /** 读取联网配置：开关是否可用取决于有没有填 Key，这里同步给 + 菜单 */
  reloadSearch(): void {
    this.loadSearchConfig();
  }

  private async loadSearchConfig(): Promise<void> {
    try {
      this.searchConfig = await WebSearchService.get();
      // 可用态按回落后的真实 Key 算：DeepSeek 留空复用对话 Key 时也算「配好了」。
      this.searchReady = await WebSearchService.isReadyResolved(
        this.searchConfig.provider, this.searchConfig.apiKey);
      this.searchMode = await WebSearchService.getMode();
      this.searchOn = this.searchMode !== 'off' && this.searchReady;
    } catch (e) {
      Logger.warn(TAG, '读取联网配置失败：' + (e as Error).message);
      this.searchReady = false;
      this.searchOn = false;
      this.searchMode = 'off';
    }
  }

  /** 读取语音配置：+ 菜单里的「自动播报」开关与回复后的自动朗读共用这一份 */
  reloadTts(): void {
    this.loadTtsConfig();
  }

  private async loadTtsConfig(): Promise<void> {
    try {
      this.ttsConfig = await TtsService.get();
      // 开关本身走 AppStorage 同步源，不在这里用异步读回的值覆盖 —— 那是「自动关闭」的根因。
      this.ttsReady = TtsService.isReady(this.ttsConfig);
    } catch (e) {
      // 读配置失败只降级「能不能用」，绝不能把用户刚打开的开关打回关闭：
      // 之前这里无条件 autoSpeak = false，于是偶发一次读取失败就等于把开关关了。
      Logger.warn(TAG, '读取语音配置失败：' + (e as Error).message);
      this.ttsReady = false;
    }
  }

  /** + 菜单里切「联网搜索」：没配 Key 时开关本身是禁用的，行一点直接带去设置页 */
  private async setSearchMode(next: string): Promise<void> {
    // 先查 Key 再切档：没有 Key 时切成「自动」也只是摆着看，不如直接带去填
    if (next !== 'off' && !this.searchReady) {
      this.toast('还没填搜索 API Key：先去配置，配好后默认用「自动」');
      this.goSearchSettings();
      return;
    }
    this.searchMode = next;
    this.searchOn = next !== 'off' && this.searchReady;
    await WebSearchService.setMode(next);
    this.toast(next === 'off' ? '联网搜索已关：只靠模型自己的知识'
      : (next === 'auto' ? '联网搜索：自动模式，只查会变的事实，聊自己不查'
        : '联网搜索：每条消息都先查网页'));
  }

  private goSearchSettings(): void {
    this.showAttachSheet = false;
    AppStorage.setOrCreate('settingsPanel', 'search');
    AppStorage.setOrCreate('navTab', 2);
  }

  /**
   * + 菜单里的开关统一下发；联网那行已改成三态，不再走这里。
   *
   * **开关必须与「播放音色 → 默认播报」完全同一条路**：
   * 先落 UI、再落库，自检放到后台只提示。之前在这里 `await preflight()` 之后才赋值，
   * 云端 Key 一时抽风（或网络慢几秒）就永远走不到赋值那一步 ——
   * Toggle 会按 `this.autoSpeak` 重渲染，用户看到的就是「刚打开就自己弹回去、怎么开都没效果」；
   * 而设置页那个开关不做前置自检，所以那边一开就成。
   *
   * 为什么可以不做前置拦截：`TtsService.speak()` 在云端没配好 / 连续失败时会自动降级系统音色，
   * 开着的开关不会让用户「一条都听不到」，只会换来一句提示。拦在开关上反而更糟。
   *
   * 幂等仍然是必须的：Toggle 在面板重渲染时可能被重新灌值并再触发一次 onChange，
   * 那一趟带着旧值回来会把用户刚打开的开关写回 false。
   */
  private async onSheetSwitch(kind: string, value: boolean): Promise<void> {
    if (kind !== 'speaker' || value === this.autoSpeak) {
      return;
    }
    // 自动播报只对系统内置语音开放：云端音色按条计费，不该让它后台自动读。
    // 开关本身已置灰，这里再挡一次，防止重渲染吞掉 enabled 或被代码路径绕过。
    if (this.ttsConfig.engine !== 'system') {
      this.toast('自动播报只对系统内置语音开放；云端音色请点喇叭播放');
      return;
    }
    // 先把状态落到同步源：@StorageLink 会立刻重渲染到手指位置，不等网络、也不等异步读回。
    await TtsService.setAutoSpeak(value);
    // 3) 文案与设置页保持一致的语义
    if (value) {
      this.toast('已开启：每条回复生成后自动朗读');
    } else {
      this.toast('已关闭：改为手动点喇叭');
    }
  }

  /** 选择结果统一入暂存区：图片最多 9 张、文件最多 3 个，超出部分裁掉并说明 */
  private addPicked(result: AttachPickResult): void {
    if (result.error.length > 0) {
      this.toast(result.error);
    }
    if (result.items.length === 0) {
      return;
    }
    const images: Attachment[] = [];
    const files: Attachment[] = [];
    for (const a of this.pendingAttachments) {
      if (a.kind === 'image') {
        images.push(a);
      } else {
        files.push(a);
      }
    }
    for (const a of result.items) {
      if (a.kind === 'image') {
        if (images.length < MAX_IMAGES) {
          images.push(a);
        }
      } else if (files.length < MAX_FILES) {
        files.push(a);
      }
    }
    const merged: Attachment[] = [];
    for (const a of images) {
      merged.push(a);
    }
    for (const a of files) {
      merged.push(a);
    }
    this.pendingAttachments = merged;
  }

  private async pickFromAlbum(): Promise<void> {
    if (!this.capVision) {
      this.toast(ModelCapability.visionBlockReason(this.activeModel));
      return;
    }
    this.showAttachSheet = false;
    this.attaching = true;
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.addPicked(await AttachService.pickImages(ctx));
    } catch (e) {
      this.toast('打开相册失败：' + (e as Error).message);
    } finally {
      this.attaching = false;
    }
  }

  private async takePhotoNow(): Promise<void> {
    if (!this.capVision) {
      this.toast(ModelCapability.visionBlockReason(this.activeModel));
      return;
    }
    this.showAttachSheet = false;
    this.attaching = true;
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.addPicked(await AttachService.takePhoto(ctx));
    } catch (e) {
      this.toast('拍照失败：' + (e as Error).message);
    } finally {
      this.attaching = false;
    }
  }

  private async pickFilesNow(): Promise<void> {
    this.showAttachSheet = false;
    this.attaching = true;
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.addPicked(await AttachService.pickFiles(ctx));
    } catch (e) {
      this.toast('选择文件失败：' + (e as Error).message);
    } finally {
      this.attaching = false;
    }
  }

  /** 移除暂存的附件，同时删掉沙箱里的文件（还没入库，留着就是垃圾） */
  private removeAttachment(index: number): void {
    if (index < 0 || index >= this.pendingAttachments.length) {
      return;
    }
    const target: Attachment = this.pendingAttachments[index];
    AttachService.removeAttachment(target);
    this.pendingAttachments = this.pendingAttachments.filter(
      (a: Attachment, i: number): boolean => i !== index);
  }

  /**
   * 发送前先让文字「飞」进发送按钮：输入框当场清空，文字交给一份副本，
   * 副本向右侧按钮方向收缩、淡出，同时按钮自己放大上浮，240ms 后才真正发出去。
   *
   * 为什么不让输入框自己渐隐：TextInput 的 text 是受控值，清空它的那一刻文字就没了，
   * 没有任何过渡可做。要有「被吸进去」的过程，就必须有一份独立于输入框的副本。
   */
  private flyAndSend(): void {
    if (this.flyProgress > 0) {
      return; // 上一段还在飞，别叠第二次
    }
    const text: string = this.inputText;
    if (!this.hasInput()) {
      this.send(text);
      return;
    }
    HapticService.confirm();
    this.flyText = text;
    this.inputText = '';
    this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseIn }, (): void => {
      this.flyProgress = 1;
    });
    setTimeout((): void => {
      this.flyText = '';
      this.flyProgress = 0;
      this.send(text);
    }, 240);
  }

  /**
   * 发送迸发：把粒子层挂上 900ms。
   *
   * 连发时重开窗口而不是累加：已经挂着的粒子层不需要再挂一次（那样会重建 emitter，
   * 上一簇刚飞起来就被清空），只把计时器往后推，让它把这一簇也吐完。
   */
  private triggerSendBurst(): void {
    this.sendBurst = true;
    if (this.burstTimer >= 0) {
      clearTimeout(this.burstTimer);
    }
    this.burstTimer = setTimeout((): void => {
      this.burstTimer = -1;
      this.sendBurst = false;
    }, 900);
  }

  /**
   * 发送一条消息。文字优先；回复只显示为文字，用户点「播放」才朗读。
   * "记住… / 查看记忆 / 换个新上下文"是本地命令，不调用大模型（移植自 DSH 插件）。
   */
  private async send(text: string, regen: boolean = false): Promise<void> {
    // 清洗不可见字符（复制来的多行文本常在行首带 U+2060，会让「记住」命令匹配失败）
    const content: string = this.memoryService.sanitizeInput(text);
    const attached: Attachment[] = this.pendingAttachments;
    // 有附件时允许正文为空 —— 「发一张图」本身就是一次提问
    if ((content.length === 0 && attached.length === 0) || this.isThinking) {
      return;
    }
    // 迸发在这里触发（而不是 flyAndSend）：重发/快捷胶囊/命令都走 send，
    // 只有 regen 例外 —— 重发是「再生成一条回复」，不是用户发出了什么东西。
    if (!regen) {
      this.triggerSendBurst();
    }
    // 上一轮若还有残留的流（用户中断后马上发下一条），先彻底停掉，避免两条流互相踩状态
    if (this.streamController) {
      this.streamController.cancel();
      this.streamController = undefined;
    }
    const turn: number = ++this.turnSeq;

    // 引用在发出去的这一刻就落定：后面的代码会清空输入区状态，先把引用取出来
    const quoted: ChatQuote | undefined = this.quote;
    this.quote = undefined;

    this.inputText = '';
    // 先判一次命令：命令消息只留在界面上做记录，不进 history —— 它的内容会以记忆的形式注进
    // system prompt，两边都发就是重复注入（详细原因见 rebuildHistory 的注释）。
    // 带附件时不可能是本地命令（「记住…」不会同时配一张图），直接按普通消息走。
    const command: MemoryCommandResult = this.memoryService.parseCommand(content);
    const isLocal: boolean = attached.length === 0 && command.kind !== MemoryCommandKind.NONE;
    const userMsg: ChatMessage = {
      role: 'user', content: content, usedMemoryIds: isLocal ? CHAT_LOCAL_MARK : '',
      attachments: attached.length > 0 ? JSON.stringify(this.slimAttachments(attached)) : '',
      tokens: 0, sources: '',
      quote: quoted !== undefined ? JSON.stringify(quoted) : '',
      createdAt: Date.now()
    };
    const userId: number = await this.chatDao.insert(userMsg);
    userMsg.id = userId;
    Logger.info(TAG, '轮次 ' + turn + ' 用户消息入库 id=' + userId +
      (isLocal ? '（本地命令，不进上下文）' : '') + (attached.length > 0 ? '，附件 ' + attached.length + ' 个' : ''));
    this.messages.push(userMsg);
    this.trimMemory();
    // 自己发的这条就是「我要看最新」：立刻贴底（列表可能被拉起来看历史了）
    this.followNewMessage();
    this.pendingAttachments = []; // 已经落进这条消息，输入区立刻清空，避免重复发
    if (!isLocal) {
      // 历史里只留一行占位：真实图片会在下一轮被重复上传（一次 400KB × 轮数），
      // token 和流量都按图计费，而模型靠这句话就知道上文有图。
      let histText: string = attached.length > 0
        ? (content.length > 0 ? content : '（发来附件）') + '〔本轮附有 ' + attached.length + ' 个附件，内容已在上文给出〕'
        : content;
      // 引用要一起进 history：只拼进本轮的 prompt 的话，下一轮模型就再也看不到
      // 「这句是在回哪段」，用户说「接着刚才引的那句」时它会重新猜一遍。
      if (quoted !== undefined) {
        histText = this.quotePrefix(quoted) + histText;
      }
      this.history.push({ role: 'user', content: histText } as ChatHistoryItem);
    }

    this.isThinking = true;
    this.prepStage = 'memory';
    this.searchHits = 0;
    this.startSkeleton();
    this.status = '正在思考…';
    let finalText: string = '';
    /**
     * 纯生成胶囊（笑话/故事/冷知识…）明确要求不抽记忆。
     * 声明在 try 外面：ingest 在 try 之后才调用，声明在 try 里就够不着了。
     */
    let chipNoMemory: boolean = false;
    try {
      // 1) 自然记忆命令：本地处理，不走大模型
      if (command.kind !== MemoryCommandKind.NONE) {
        let localReply: string = '';
        if (!MemorySwitchService.enabledSync() && command.kind !== MemoryCommandKind.NEW_TOPIC &&
          command.kind !== MemoryCommandKind.REMEMBER) {
          // 关掉之后还回「已记住」就是在骗人：表里写了但下一轮根本不注入。
          // 直接说清楚现在的状态，并指回设置里那个开关。
          // （「记住…」例外：主动记忆优先级最高，关着开关也照写照用，见 MemoryService.buildContextSection。）
          localReply = '记忆现在关着（「我的 → AI 的记忆」顶部那个开关）：AI 既不会记，也不会用。' +
            '打开开关后，之前的东西都还在。';
          this.status = '记忆已关闭';
        } else if (command.kind === MemoryCommandKind.REMEMBER) {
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
          } else if (saved.length === 1) {
            localReply = '已记住：' + saved[0].content.replace(/[。.]+$/, '') + '。';
          } else {
            const lines: string[] = ['已记住 ' + saved.length + ' 条：'];
            for (const m of saved) {
              lines.push('- ' + (m.content.length > 80 ? m.content.substring(0, 80) + '…' : m.content));
            }
            localReply = lines.join('\n');
          }
          this.status = saved.length > 0
            ? '已写入记忆，可到「我的 → AI 的记忆」查看或删除' : '';
        } else if (command.kind === MemoryCommandKind.LIST) {
          localReply = await this.memoryService.listFactsText();
          this.status = '';
        } else if (command.kind === MemoryCommandKind.LIST_EVENTS) {
          localReply = await this.memoryService.listEpisodesText();
          this.status = '';
        } else if (command.kind === MemoryCommandKind.FORGET) {
          // 「那次 / 那回 / 8月18日」指向事件，其余按事实处理
          const out: CommandOutcome = command.episode === true
            ? await this.memoryService.runForgetEpisode(command)
            : await this.memoryService.runForget(command);
          localReply = out.text;
          this.status = out.status;
        } else if (command.kind === MemoryCommandKind.UPDATE) {
          const out: CommandOutcome = await this.memoryService.runUpdate(command);
          localReply = out.text;
          this.status = out.status;
        } else if (command.kind === MemoryCommandKind.UNDO) {
          const out: CommandOutcome = await this.memoryService.runUndo();
          localReply = out.text;
          this.status = out.status;
        } else {
          localReply = '已开启新话题：接下来的对话不会带上之前的聊天内容，已经记住的事仍然保留。';
          this.status = '新上下文已开始，记忆保留';
        }
        // 回执同样打上本地标记且不进 history：它只是「已记住：…」这类提示语，
        // 拼进上下文等于把记忆内容再说一遍。
        const localMsg: ChatMessage = {
          role: 'assistant', content: localReply, usedMemoryIds: CHAT_LOCAL_MARK,
          attachments: '', tokens: 0, sources: '', quote: '', createdAt: Date.now()
        };
        localMsg.id = await this.chatDao.insert(localMsg);
        this.messages.push(localMsg);
        this.messages = this.messages.slice();
        if (command.kind === MemoryCommandKind.NEW_TOPIC) {
          // 编号表跟着旧上下文一起作废：新会话里「第 3 条」指不到上一段里那张表
          this.memoryService.clearListing();
          // 真正切开上下文：记下边界时间并清空 history。
          // 只回一句「换个话题」而 history 照旧，模型下一轮仍然看得见前面所有内容（之前的 bug）。
          const boundary: number = localMsg.createdAt + 1;
          // 边界一划，边界之前的对话就再也进不了上下文 —— 这正是最该留档的一刻，
          // 先让事件层把这一段封存掉（不 await：封存要一次网络请求，不该卡住界面）
          EpisodeService.sealNow('sealed').catch((e: Error): void => {
            Logger.warn(TAG, '换上下文封存事件失败：' + e.message);
          });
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

      // 2.5) 附件：文件抽出的文字并进正文，图片转 base64 走内容块
      this.prepStage = 'attach';
      // 引用拼在正文最前面：模型读到「引用…原话」再读问题，才不会把引用的内容当成新指令
      const composed: string = this.composePromptText(content, attached);
      const promptText: string = quoted !== undefined ? this.quotePrefix(quoted) + composed : composed;
      const imageUrls: string[] = await this.collectImageUrls(attached);

      // 2.6) 联网检索：结果作为资料块拼进用户消息。
      //      失败不算错误 —— 联网是加分项，不是对话的前置条件，搜不到就照常问。
      //      auto 模式先过一道本地判断：只有问到「会变的事实」才真的搜，省掉资料块那几百 token。
      let searchBlock: string = '';
      /** 本轮命中的来源（精简 JSON），随回复一起落库 —— 没有它，正文里的 [1][2] 角标点不动 */
      let sourcesJson: string = '';
      let wantSearch: boolean = false;
      let skipReason: string = '';
      let fresh: boolean = false;
      // 胶囊的检索计划：只有输入框一个字都没改过才采用；读过就清空，避免下一条消息误用。
      const applied: QuickPrompt | undefined = this.appliedPrompt;
      this.appliedPrompt = undefined;
      /** 胶囊命中的输出约束（拼进 system prompt 末尾）；没命中就是空串 */
      let outputRule: string = '';
      /** 胶囊明确要求不联网 / 不抽记忆（纯生成类：笑话、故事、冷知识…） */
      let chipNoSearch: boolean = false;
      let plan: SearchPlan | undefined = undefined;
      if (applied !== undefined && content.trim() === applied.prompt.trim()) {
        plan = {
          keywords: applied.keywords !== undefined ? applied.keywords : '',
          sites: applied.sites !== undefined ? applied.sites : [],
          days: applied.days !== undefined ? applied.days : 0,
          deep: applied.deep === true
        };
        outputRule = applied.outputRule !== undefined ? applied.outputRule : '';
        chipNoSearch = applied.noSearch === true;
        chipNoMemory = applied.noMemory === true;      }
      // 纯生成胶囊直接跳过联网：笑话/故事搜网页只会白花一次调用 + 塞一段无关资料块进 prompt。
      // 放在 searchMode 判断之前，「每条都搜」档也照挡。**不写状态**：讲个笑话还提示
      // 「这类请求不需要联网」是噪音，用户点了什么他自己清楚。
      if (chipNoSearch) {
        this.searchHits = 0;
      } else if (this.searchOn && this.searchReady && content.trim().length > 0) {
        if (this.searchMode === 'always') {
          wantSearch = true;
        } else {
          const decision: SearchDecision = SearchDecider.decide(content, attached.length > 0);
          wantSearch = decision.needed;
          skipReason = decision.reason;
          fresh = decision.fresh;
        }
      }
      // 手打的问题也吃时间窗：只对「明显问当下」的加，免得把历史资料一起滤掉。
      // 不抓正文 —— 那是胶囊才开的两段式，手打的问题犯不着为它多付一倍调用。
      if (wantSearch && plan === undefined && fresh) {
        plan = { keywords: '', sites: [], days: 7, deep: false };
      }
      if (wantSearch) {
        this.prepStage = 'search';
        this.status = '正在联网搜索…';
        const outcome: SearchOutcome = await WebSearchService.search(content, this.searchConfig, plan);
        if (turn !== this.turnSeq) {
          return; // 搜索期间用户已经取消 / 发了新一轮
        }
        if (outcome.ok) {
          searchBlock = outcome.block;
          sourcesJson = this.liteSources(outcome);
          this.searchHits = outcome.sources.length;
          // 抓到正文就说一声：用户有权知道这一轮为什么比平时慢、花了多少
          let withBody: number = 0;
          for (const s of outcome.sources) {
            if (s.body.length > 0) {
              withBody++;
            }
          }
          this.status = '找到 ' + String(outcome.sources.length) + ' 条网页资料' +
            (withBody > 0 ? '（其中 ' + String(withBody) + ' 条已读正文）' : '') + '，正在整理…';
        } else {
          this.searchHits = 0;
          this.toast('联网搜索没成功：' + outcome.error + '，已按普通对话继续');
          this.status = '联网搜索没成功，按普通对话继续';
        }
      } else if (!chipNoSearch && this.searchMode !== 'off' && !this.searchReady) {
        // 档位亮着但 Key 没了/没配好：必须说一声。
        // 1.061 之前这里什么都不显示 —— 用户看着「自动」以为在联网，其实一次都没搜过。
        // 纯生成胶囊本来就不联网，缺 Key 与它无关，别拿这条去打扰用户。
        this.searchHits = 0;
        this.status = '联网搜索没生效：还没配搜索 API Key（+ 菜单 → 联网搜索）';
      } else if (!chipNoSearch && this.searchOn && this.searchReady && skipReason.length > 0) {
        // 跳过要说一声：不然用户以为开了开关就一定查了网页
        this.searchHits = 0;
        this.status = '这次跳过联网（' + skipReason + '）';
      }
      this.prepStage = 'think';

      // 3) 打开流式气泡（单独状态渲染，保证内容能实时刷新）
      this.resetStreamBuffer();
      this.streamText = '';
      this.isStreaming = true;
      this.autoFollow = true; // 新一轮提问：无条件跟到底部

      // 4) 流式接收：每段 delta 追加到气泡上
      //    三种结束方式（完成 / 失败 / 用户停止）都只会回来一次，所以这里的 Promise 一定会落地
      let deltaCount: number = 0;
      /** 服务商回报的真实用量（0 = 没拿到，结束后按本地估算兜底） */
      let usageTotal: number = 0;
      let usagePrompt: number = 0;
      let usageCompletion: number = 0;
      // 边写边读：开了自动播报就在模型还在写的时候，把已经写完的句子送去朗读。
      // 首响从「整条回复生成完」提前到「第一句写完」，不用干等。
      // **只看开关本身，不再叠加 ttsReady**：云端没配好时 TtsService 会自己降级到系统音色，
      // 叠加这一层的结果是「开关明明开着，却一声都不出」——而且开关是在另一处打开的，
      // 用户完全看不出这两件事被绑在一起。
      const streamSpeak: boolean = this.autoSpeak;
      if (streamSpeak) {
        this.tts.startStream();
      }
      const reply: string = await new Promise<string>((resolve: (value: string) => void): void => {
        this.streamController = this.llm.chatStream(
          promptText,
          this.history.slice(0, -1),
          used,
          [],
          (delta: string): void => {
            deltaCount++;
            if (deltaCount === 1) {
              Logger.info(TAG, '轮次 ' + turn + ' 收到首段增量：' + delta);
            }
            if (turn !== this.turnSeq) {
              return;
            }
            this.appendDelta(delta);
            if (streamSpeak) {
              this.tts.feed(delta);
            }
          },
          (full: string): void => {
            this.flushTail();
            resolve(full.length > 0 ? full : this.streamText);
          },
          (error: string): void => { resolve('[生成失败] ' + error); },
          (): void => {
            if (turn !== this.turnSeq) {
              resolve('');
              return;
            }
            // 把没刷完的尾巴补上，否则最后几段会停在缓冲里、落库内容比看到的短
            this.flushTail();
            resolve(this.streamText);
          },
          memorySection,
          imageUrls,
          searchBlock,
          (promptTokens: number, completionTokens: number, totalTokens: number): void => {
            usagePrompt = promptTokens;
            usageCompletion = completionTokens;
            usageTotal = totalTokens;
          },
          // 胶囊的输出约束（没命中就是空串，LlmService 里按空串跳过）
          outputRule,
          // 昵称记忆是否还在：删掉后 system prompt 不再注入对应人称（1.31）
          ctx.myNameActive,
          ctx.aiNameActive
        );
      });
      this.streamController = undefined;
      Logger.info(TAG, '轮次 ' + turn + ' 流结束：' + deltaCount + ' 段，长度 ' + reply.length);

      if (turn !== this.turnSeq) {
        Logger.warn(TAG, '轮次 ' + turn + ' 已被新一轮接管，丢弃结果');
        if (streamSpeak) {
          this.tts.stop();
        }
        return; // 这一轮已被新一轮接管，不要再覆盖 UI 和数据库
      }

      // 流结束了：失败文案不读，直接掐掉；正常就收尾（尾巴也读出来）
      if (streamSpeak) {
        if (reply.indexOf('[生成失败]') >= 0) {
          this.tts.stop();
        } else {
          this.tts.finish();
        }
      }

      // 5) 完整文本一次性落库（空回复要给用户明确交代，不能留一个空气泡）
      finalText = reply;
      if (finalText.trim().length === 0) {
        finalText = '这次没有收到回复，请再问一次。';
        Logger.warn(TAG, '轮次 ' + turn + ' 回复为空，改用兜底文案');
        this.getUIContext().getPromptAction().showToast({ message: '没有收到回复，请重试', duration: 1500 });
      }
      // 用量：优先用服务商给的真实数字，拿不到就本地估一个（界面上会标「约」）
      let tokenTotal: number = usageTotal;
      if (tokenTotal <= 0 && finalText.indexOf('[生成失败]') < 0) {
        tokenTotal = LlmService.estimateTokens(memorySection + promptText + searchBlock) +
          LlmService.estimateTokens(finalText);
      }
      const finalMsg: ChatMessage = {
        role: 'assistant', content: finalText, usedMemoryIds: usedIds,
        attachments: '', tokens: tokenTotal, sources: sourcesJson, quote: '', createdAt: Date.now()
      };
      const aid: number = await this.chatDao.insert(finalMsg);
      finalMsg.id = aid;
      if (usageTotal > 0) {
        this.realUsageIds.add(aid);
      }
      Logger.info(TAG, '轮次 ' + turn + ' 助手消息入库 id=' + aid);
      // 先关准备态再关流态：顺序反了会有一帧「正式消息已出现、下面又冒出一个骨架」
      this.prepStage = '';
      this.isThinking = false;
      this.isStreaming = false;
      this.messages.push(finalMsg);
      this.messages = this.messages.slice();
      this.trimMemory();
      this.history.push({ role: 'assistant', content: finalText } as ChatHistoryItem);

      // 6) 先放开输入（记忆抽取在后台跑，不再卡住下一轮对话）
      this.isThinking = false;
      if (reply.indexOf('[生成失败]') >= 0) {
        this.status = '';
      } else if (this.searchHits > 0) {
        this.status = '已联网检索 ' + String(this.searchHits) + ' 条来源 · 点消息下方「播放」可朗读';
      } else {
        this.status = '回复已生成，点消息下方「播放」可朗读';
      }

      // 6.5) 自动播报：边写边读已经在流里读过了，这里只把声波挂到刚入库的这条消息上；
      //      没开边写边读（开关是后开的 / 引擎没就绪）才走整段朗读。
      // 系统音色偶发「一句都没起播」：可能是引擎刚创建还没就绪、也可能 feed 的句子全被清掉。
      // 这时整段兜底读一遍，别让开关明明开着却一声不吭。
      const needFallback: boolean = streamSpeak && !this.tts.streamDidSpeak() &&
        finalText.indexOf('[生成失败]') < 0 && finalText.trim().length > 0;
      if (streamSpeak && this.tts.isBusy() && !needFallback) {
        this.playingKey = aid;
        this.startWave();
      } else if (this.autoSpeak && finalText.indexOf('[生成失败]') < 0) {
        this.playingKey = aid;
        this.startWave();
        this.tts.speak(finalText).catch((e: Error): void => {
          Logger.warn(TAG, '自动播报失败：' + e.message);
          this.playingKey = -1;
          this.stopWave();
        });
      }
    } catch (e) {
      this.isStreaming = false;
      this.status = '出错了：' + (e as Error).message;
      this.getUIContext().getPromptAction().showToast({ message: '出错了：' + (e as Error).message, duration: 2000 });
    } finally {
      if (turn === this.turnSeq) {
        this.isThinking = false;
        this.streamController = undefined;
        this.prepStage = '';
        this.stopSkeleton();
      }
      // 生成结束顺滑归位；用户正在翻历史时 autoFollow 为 false，不要把他拽回来
      this.scrollToBottom(true);
    }

    // 重新生成走的是「同一句话再问一遍」：记忆抽取和事件封存都跳过，
    // 否则同一段对话会被抽两遍，记忆里出现重复条目。
    if (regen) {
      return;
    }

    // 纯生成胶囊（笑话/故事/冷知识/小诗/脑筋急转弯）直接跳过：这类请求没有任何值得
    // 长期记住的事实，为它额外发一次 extractFacts 纯属浪费，还可能存进
    // 「用户觉得无聊」这种垃圾事实（1.07 装机后实测就是这个副作用）。
    if (chipNoMemory) {
      Logger.info(TAG, '轮次 ' + turn + ' 是纯生成胶囊，跳过记忆抽取与事件封存');
      return;
    }

    // 7) 对话内容写回记忆：后台执行，流已经结束，不影响下一轮提问
    this.memoryService.ingest(content, 'chat', userId)
      .catch((e: Error): void => {
        this.status = '记忆抽取失败：' + e.message;
      });

    // 8) 事件层：攒够轮数就把这一段封存成一条叙事（内部自己判断轮数与单飞，
    //    失败只记日志）。放在 ingest 后面是因为它要读消息原文，与抽取互不依赖。
    EpisodeService.afterTurn().catch((e: Error): void => {
      Logger.warn(TAG, '事件封存失败：' + e.message);
    });
  }

  /**
   * 复制一条消息到系统剪贴板（喇叭下方的复制按钮）。
   * 返回 true = 真的写进剪贴板了，调用方据此把图标换成绿色对勾。
   */
  private async copyMessage(text: string, notice: string = '已复制纯文本'): Promise<boolean> {
    if (text.length === 0) {
      return false;
    }
    // 复制的是「读起来的样子」而不是原始 Markdown：星号井号反引号一律不带走，
    // 代码保留正文（拿代码去别处跑是刚需），表格转 tab 分隔（粘 Excel 直接成型）
    const plain: string = PlainTextService.forCopy(text);
    if (plain.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '这条消息没有可复制的文字', duration: 1600 });
      return false;
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, plain);
      await pasteboard.getSystemPasteboard().setData(data);
      this.getUIContext().getPromptAction().showToast({ message: notice, duration: 1400 });
      return true;
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({
        message: '复制失败：' + (e as Error).message, duration: 1800
      });
      return false;
    }
  }

  /** 复制成功：把这条消息的复制图标换成绿色对勾，1.6 秒后自动变回 */
  private markCopied(key: number): void {
    this.copiedKey = key;
    if (this.copiedTimer >= 0) {
      clearTimeout(this.copiedTimer);
    }
    this.copiedTimer = setTimeout((): void => {
      this.copiedTimer = -1;
      this.copiedKey = -1;
    }, 1600);
  }

  /** 复制为富文本：写一条 text/html 记录，再附一条纯文本兜底。返回是否成功 */
  private async copyMessageRich(text: string): Promise<boolean> {
    if (text.length === 0) {
      return false;
    }
    try {
      const html: string = MarkdownService.toHtml(text);
      const plain: string = PlainTextService.forCopy(text);
      if (plain.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: '这条消息没有可复制的文字', duration: 1600 });
        return false;
      }
      const data: pasteboard.PasteData = pasteboard.createHtmlData(html);
      // 只写 HTML 的话，接受纯文本的目标（输入框、搜索栏）会粘出空内容
      data.addRecord(pasteboard.createPlainTextRecord(plain));
      await pasteboard.getSystemPasteboard().setData(data);
      this.getUIContext().getPromptAction().showToast({ message: '已复制为富文本', duration: 1200 });
      return true;
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({
        message: '复制失败：' + (e as Error).message, duration: 1800
      });
      return false;
    }
  }

  /** 消息的稳定 key：优先数据库 id，老数据（没有 id）退回 createdAt */
  private msgKey(msg: ChatMessage): number {
    if (msg.id !== undefined && msg.id > 0) {
      return msg.id;
    }
    return msg.createdAt;
  }

  /** 按需朗读某条回复；再次点击同一条则停止 */
  private async toggleSpeak(key: number, text: string): Promise<void> {
    Logger.info(TAG, '点击喇叭 key=' + key + ' 当前播放=' + this.playingKey);
    if (this.playingKey === key) {
      this.tts.stop();
      this.playingKey = -1;
      this.stopWave();
      this.status = '';
      return;
    }
    this.playingKey = key;
    this.startWave();
    this.status = '正在播报…（再点一下图标停止）';
    Logger.info(TAG, '开始播报 key=' + key);
    try {
      // 注意：speak() 立即返回（真正的播放靠引擎回调），这里绝不能随即把 playingKey 清掉，
      // 否则喇叭根本来不及变绿。结束态由 SpeechService.onState('') 统一回收（见 aboutToAppear）。
      await this.tts.speak(text);
    } catch (e) {
      this.status = '播报失败：' + (e as Error).message;
      Logger.warn(TAG, '播报失败：' + (e as Error).message);
      this.playingKey = -1;
      this.stopWave();
    }
  }

  /** 用户主动停止生成 */
  private stopGeneration(): void {
    const hadStream: boolean = this.streamController !== undefined;
    if (this.streamController) {
      this.streamController.cancel();
      this.streamController = undefined;
    } else {
      // 还在准备阶段（搜索 / 转码）：没有 controller 可取消，直接把轮次作废，
      // 准备代码回来时看到 turn 已变就会自行退出，不会突然冒出一条回复
      this.turnSeq++;
      this.isStreaming = false;
    }
    this.isThinking = false;
    this.prepStage = '';
    this.stopSkeleton();
    this.status = '已停止生成';
    // 用户喊停：边写边读也要跟着停，不能把已经写出来的那半句接着念完
    this.tts.stop();
    this.playingKey = -1;
    this.stopWave();
    if (!hadStream) {
      this.resetStreamBuffer();
    }
  }

  private async clearChat(): Promise<void> {
    this.turnSeq++; // 让正在生成的那一轮的回调失效，避免清空后又冒出一条消息
    if (this.streamController) {
      this.streamController.cancel();
      this.streamController = undefined;
    }
    this.isThinking = false;
    this.isStreaming = false;
    this.resetStreamBuffer();
    this.streamText = '';
    await this.chatDao.clear();
    await ChatContextService.clear(); // 记录都没了，上下文边界一并归零
    // 事件必须跟着对话一起清：它是这些对话的摘要，原文没了摘要还在，
    // AI 下轮照样会注入上下文说「上次你提到…」，而用户已经要让这段消失了。
    await this.episodeDao.clearAll();
    this.memoryService.clearListing(); // 编号表指向的记录已经没了
    await AttachService.clearAll();   // 数据库清了但文件留着，等于白占空间
    this.contextStart = 0;
    this.messages = [];
    this.history = [];
  }

  /**
   * 待删除消息的标识：存 id（老数据没有 id 时用 createdAt 兜底），**不存下标**。
   *
   * 这里踩过一个很阴的坑：ForEach 的 key 用的是 msg.id，删掉一条之后剩下的节点 key 没变、
   * 不会重建，于是 LongPressGesture 闭包里捕获的 index 还是删除前的旧下标。
   * 表现就是「删了第 3 条，再长按第 5 条，删掉的却是第 6 条 / 或者干脆没反应」。
   * 改成按下标定位 → 确认前用 id 重新查一次，永远删眼前这一条。
   */
  private pendingDeleteId: number = 0;
  private pendingDeleteAt: number = 0;
  /** 长按菜单当前指向的消息：复制两份都读它的原文，删除要用它的身份 */
  private menuMsg: ChatMessage | undefined = undefined;
  /** 服务商真给过 usage 的消息 id：菜单里把「真实用量」和「本地估算」分开说 */
  private realUsageIds: Set<number> = new Set<number>();
  /** 点书签时指向的消息：确认弹窗回来后按它写便签 */
  private noteMsg: ChatMessage | undefined = undefined;

  /** 存便签确认弹窗 */
  private noteDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '存进便签',
      message: '只把这条回复的当前内容存进便签，不带提问。之后可以在便签里编辑、喂给 AI。',
      confirmText: '存入便签',
      danger: false,
      onConfirm: (): void => { this.savePendingNote(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  /**
   * 长按菜单：复制（纯文本 / 富文本）、重新生成、删除。
   *
   * 控制器**全局只建一个**，必须是成员初始化时创建 —— 在方法里 new 出来再赋值给成员，
   * 框架注入给弹窗的 controller 会和实际打开它的那个对不上，`close()` 静默失效，
   * 表现就是「点了复制/删除/取消，菜单纹丝不动，只能靠侧边右滑退出」。
   * 「这条回复消耗多少 token」「能不能重新生成」这类随消息变的参数，
   * 打开前写进 AppStorage，弹窗用 @StorageProp 读（见 MessageMenuDialog 顶部注释）。
   */
  private messageMenu: CustomDialogController = new CustomDialogController({
    builder: MessageMenuDialog({
      onCopyPlain: (): void => { this.copyMenuMessage(false); },
      onCopyRich: (): void => { this.copyMenuMessage(true); },
      onQuote: (): void => { this.startQuote(this.menuMsg); },
      onSaveNote: (): void => {
        const target: ChatMessage | undefined = this.menuMsg;
        if (target !== undefined) {
          this.openSaveNote(target);
        }
      },
      onSpeak: (): void => {
        const target: ChatMessage | undefined = this.menuMsg;
        if (target === undefined) {
          return;
        }
        this.toggleSpeak(this.msgKey(target), PlainTextService.forCopy(target.content));
      },
      onRegenerate: (): void => {
        const target: ChatMessage | undefined = this.menuMsg;
        if (target !== undefined) {
          this.regenerate(target);
        }
      },
      onDelete: (): void => {
        const target: ChatMessage | undefined = this.menuMsg;
        if (target === undefined) {
          return;
        }
        this.pendingDeleteId = target.id !== undefined ? target.id : 0;
        this.pendingDeleteAt = target.createdAt;
        // 菜单先关、确认框随即打开：两个 CustomDialog 是各自的窗口，不冲突。
        // 试过 setTimeout(220) 等关闭动画，结果 open() 在那个回调里不生效（弹窗根本不出现）
        this.deleteDialog.open();
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  /** 把「这条消息能不能重新生成 / 消耗多少 token」写进 AppStorage，然后开菜单 */
  private openMenuFor(msg: ChatMessage, withDelete: boolean): void {
    this.menuMsg = msg;
    AppStorage.setOrCreate(MENU_KEY_DELETE, withDelete);
    AppStorage.setOrCreate(MENU_KEY_REGEN, withDelete && this.canRegenerate(msg));
    AppStorage.setOrCreate(MENU_KEY_TOKENS, withDelete ? this.tokenNoteOf(msg) : '');
    // 存便签 / 朗读只对 AI 回复有意义：用户自己的提问没什么好存好念的
    AppStorage.setOrCreate(MENU_KEY_NOTE,
      withDelete && msg.role === 'assistant' && msg.usedMemoryIds !== CHAT_LOCAL_MARK);
    AppStorage.setOrCreate(MENU_KEY_SPEAKING, withDelete && this.playingKey === this.msgKey(msg));
    // 引用回复：长按才给（复制图标那一层是「把内容带走」，不是「接着这句聊」）。
    // 本地命令回执（「已记住…」）不在此列 —— 那是一句提示，引它去回复没有意义。
    AppStorage.setOrCreate(MENU_KEY_QUOTE,
      withDelete && msg.usedMemoryIds !== CHAT_LOCAL_MARK);
    this.messageMenu.open();
  }

  /** 只有「最新一条 AI 回复」能重新生成：重答中间某一条会把后面的对话顺序打乱 */
  private canRegenerate(msg: ChatMessage): boolean {
    if (msg.role !== 'assistant' || this.messages.length === 0) {
      return false;
    }
    if (msg.usedMemoryIds === CHAT_LOCAL_MARK) {
      return false; // 本地命令回执（「已记住…」）没有对应的模型调用，重跑没有意义
    }
    return this.msgKey(this.messages[this.messages.length - 1]) === this.msgKey(msg);
  }

  /** 菜单里那一行用量说明 */
  private tokenNoteOf(msg: ChatMessage): string {
    if (msg.role !== 'assistant' || msg.usedMemoryIds === CHAT_LOCAL_MARK) {
      return '';
    }
    if (msg.tokens <= 0) {
      return '这条回复没有记录用量（生成于用量统计之前）';
    }
    if (msg.id !== undefined && this.realUsageIds.has(msg.id)) {
      return '输入 + 输出共 ' + String(msg.tokens) + ' tokens（服务商返回）';
    }
    return '约 ' + String(msg.tokens) + ' tokens（本地估算）';
  }

  /** 统一浅色确认弹窗（白卡 / 18vp 圆角 / 0.4 遮罩），不再用系统深色 AlertDialog */
  private deleteDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '删除这条消息',
      message: '会影响记忆：AI 对这段对话的印象会跟着变。其他消息不受影响。',
      confirmText: '删除',
      danger: true,
      onConfirm: (): void => { this.deletePendingMessage(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  /** 点气泡下方的复制图标：同一套菜单，但不给「删除」（删除只走长按，避免误触） */
  private openCopyMenu(msg: ChatMessage): void {
    HapticService.tap();
    this.openMenuFor(msg, false);
  }

  /** 右上角「换个新上下文」：确认后按本地命令原样发送，不直接改聊天记录 */
  private newContextDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '换个新上下文',
      message: '发送后从这里切开上下文：之后的对话不再携带之前的聊天内容，已记住的事实和事件都保留。确认发送吗？',
      confirmText: '确认发送',
      danger: false,
      onConfirm: (): void => { this.send('换个新上下文'); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  private clearDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '清空对话记录',
      message: '会影响记忆：屏幕内的所有消息，以及 AI 为这段对话记下的摘要会一并删除。便签不受影响。',
      confirmText: '确认清空',
      danger: true,
      onConfirm: (): void => {
        this.clearChat();
        this.getUIContext().getPromptAction().showToast({ message: '已清空', duration: 1500 });
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  /** 长按单条消息：先给菜单（复制 / 重新生成 / 删除），删除再走确认框 */
  private openMessageMenu(msg: ChatMessage): void {
    HapticService.tap();
    this.openMenuFor(msg, true);
  }

  /**
   * 重新生成：删掉这条回复和它对应的那句提问，再按原话重问一遍。
   *
   * 为什么不「只删回复、复用原提问」：生成流程（记忆装配 / 联网 / 流式）整套都挂在
   * send() 上，拆出一个「只生成」的分支要动的地方太多，容易把上下文重建弄错。
   * 删两条再发一次，数据库、history、界面三者天然一致。
   * 代价是提问会重新入库（新的 id / 时间），以及必须跳过记忆抽取（否则同一段话抽两遍）。
   */
  private async regenerate(msg: ChatMessage): Promise<void> {
    if (this.isThinking || this.isStreaming) {
      this.toast('正在生成中，等这一条出来再试');
      return;
    }
    const index: number = this.indexOfMessage(msg.id !== undefined ? msg.id : 0, msg.createdAt);
    if (index < 0) {
      this.toast('这条消息已经不在了');
      return;
    }
    if (index !== this.messages.length - 1) {
      this.toast('只能重新生成最新一条回复');
      return;
    }
    let ui: number = index - 1;
    while (ui >= 0 && this.messages[ui].role !== 'user') {
      ui--;
    }
    if (ui < 0) {
      this.toast('找不到这条回复对应的提问');
      return;
    }
    const ask: ChatMessage = this.messages[ui];
    if (ask.attachments.length > 0) {
      // 附件正文入库时只留了 300 字摘要，重发会拿不到原文 —— 与其给个残缺答案，不如直接说不行
      this.toast('带附件的提问暂不支持重新生成');
      return;
    }
    const drop: ChatMessage[] = this.messages.slice(ui);
    for (const m of drop) {
      if (m.id !== undefined && m.id > 0) {
        await this.chatDao.deleteById(m.id);
      }
    }
    this.messages = this.messages.slice(0, ui);
    this.rebuildHistory();
    HapticService.confirm();
    this.status = '正在重新生成…';
    // 原提问带的引用要跟着重发：重问的若是「引用某段之后的那句话」，
    // 少了引用就等于换了个问题（send 会自己清掉这个状态）
    this.quote = this.quoteOf(ask);
    await this.send(ask.content, true);
  }

  /** 一键存便签：先弹窗确认，确认后把「这句提问 + 这条回复」写进便签 */
  private openSaveNote(msg: ChatMessage): void {
    this.noteMsg = msg;
    HapticService.tap();
    this.noteDialog.open();
  }

  private async savePendingNote(): Promise<void> {
    const msg: ChatMessage | undefined = this.noteMsg;
    if (msg === undefined) {
      return;
    }
    // 只存这条回复当前的内容：便签是拿来二次编辑、喂给 AI 的，
    // 塞进「问：… 答：…」这种包装反而要用户先删一遍才能用。
    const body: string = PlainTextService.forCopy(msg.content);
    if (body.length === 0) {
      this.toast('这条回复没有可存的文字');
      return;
    }
    const firstLine: string = body.split('\n')[0];
    const title: string = firstLine.length > 24 ? firstLine.substring(0, 24) + '…' : firstLine;
    try {
      await this.memoryService.saveNote(title, body, '');
      Events.notifyNotesChanged();
      HapticService.confirm();
      this.toast('已存进便签');
    } catch (e) {
      this.toast('存便签失败：' + (e as Error).message);
    }
  }

  /** 菜单里的两种复制：rich=false 走清洗后的纯文本，rich=true 写 HTML 记录 */
  private async copyMenuMessage(rich: boolean): Promise<void> {
    const msg: ChatMessage | undefined = this.menuMsg;
    if (msg === undefined) {
      return;
    }
    let ok: boolean = false;
    if (!rich) {
      ok = await this.copyMessage(msg.content);
    } else if (!MarkdownService.hasFormatting(msg.content)) {
      // 本来就没有格式的内容，写 HTML 记录和纯文本粘出来一模一样，
      // 用户会觉得「点了富文本怎么没反应」—— 直接降级成纯文本，并把原因说清楚
      ok = await this.copyMessage(msg.content, '这段内容没有格式，已按纯文本复制');
    } else {
      ok = await this.copyMessageRich(msg.content);
    }
    if (ok) {
      // 图标变绿色对勾：菜单已经关了，气泡上那一下变化才是「复制成功」的确认
      HapticService.tap();
      this.markCopied(this.msgKey(msg));
    }
  }

  /** 用 id 在当前列表里重新定位；老数据没有 id 时按创建时间兜底 */
  private indexOfMessage(id: number, createdAt: number): number {
    for (let i: number = 0; i < this.messages.length; i++) {
      const m: ChatMessage = this.messages[i];
      if (id > 0) {
        if (m.id === id) {
          return i;
        }
      } else if (m.createdAt === createdAt) {
        return i;
      }
    }
    return -1;
  }

  /**
   * 删除长按的那一条。
   * 确认弹窗可能停留几秒，期间列表可能变化（流式回复落库、另一条被删），
   * 所以按下标删是不安全的，必须按 id 重新定位。
   *
   * 分两拍：先把这条淡出（deletingKey），130ms 后再真正摘掉并让下面的行收拢上来。
   * 一步到位的话被删那条是硬消失的，看起来像闪了一下。
   */
  private async deletePendingMessage(): Promise<void> {
    const index: number = this.indexOfMessage(this.pendingDeleteId, this.pendingDeleteAt);
    if (index < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '这条消息已经不在了', duration: 1400 });
      return;
    }
    const msg: ChatMessage = this.messages[index];
    // 先把这一行的尺寸取出来：粒子层要按它铺，晚了行就没了
    const box: string | undefined = this.rowBoxes.get(this.msgKey(msg));
    if (box !== undefined) {
      const parts: string[] = box.split(',');
      const w: number = Number(parts[0]);
      const h: number = Number(parts[1]);
      if (w > 0 && h > 0) {
        this.delW = w;
        this.delH = h;
      }
    }
    this.deletingKey = this.msgKey(msg);
    // 等粒子散完再摘行（见 DELETE_DISSOLVE_MS）
    setTimeout((): void => { this.commitDelete(msg); }, DELETE_DISSOLVE_MS);
  }

  /**
   * 第二拍：真的从列表里摘掉。
   *
   * 再次按 id 定位而不是用外面传进来的下标 —— 淡出的这 130ms 里，
   * 可能刚好有一条流式回复落库（push 到末尾不影响下标，但保险起见仍按身份找）。
   */
  private commitDelete(msg: ChatMessage): void {
    const index: number = this.indexOfMessage(msg.id !== undefined ? msg.id : 0, msg.createdAt);
    this.deletingKey = -1;
    if (index < 0) {
      return;
    }
    // 收拢：被删的两侧在同一个 animateTo 里重新排版，下面的行是滑上来的，不是跳上来的。
    // 时长比通用 BODY(220) 长一点：这次要挪动的是整段对话，位移可能有几百 vp，
    // 220ms 走完会显得「弹」一下；300ms + EaseOut 才是一条顺的滑行。
    this.getUIContext().animateTo({ duration: 300, curve: Curve.EaseOut }, (): void => {
      this.messages.splice(index, 1);
      this.messages = this.messages.slice();
    });
    if (msg.id !== undefined && msg.id > 0) {
      this.chatDao.deleteById(msg.id).catch((e: Error): void => {
        Logger.warn(TAG, '删除消息落库失败：' + e.message);
      });
    }
    // 同步重建 history（仍遵守「换个新上下文」的边界），保证后续对话上下文与列表一致
    this.rebuildHistory();
    // 不再有「撤销窗口」：删就是删，附件文件当场清掉。
    // 之前为了「撤销能把图片一起带回来」把文件删延后 5 秒，现在撤销条没了，这个宽限期
    // 只会让沙箱里多留一堆没人引用的图片。
    for (const a of this.attachList(msg.attachments)) {
      AttachService.removeAttachment(a).catch((e: Error): void => {
        Logger.warn(TAG, '清理附件失败：' + e.message);
      });
    }
  }

  /** 右上角「换个新上下文」：先确认，再走和手动输入一样的发送路径 */
  private confirmNewContext(): void {
    HapticService.tap();
    this.newContextDialog.open();
  }

  /** 输入框里有没有真正可发的内容（纯空格不算） */
  private hasInput(): boolean {
    return this.inputText.trim().length > 0;
  }

  /** 清空对话：浅色确认弹窗 */
  private confirmClearChat(): void {
    this.clearDialog.open();
  }


  /**
   * 照片在展台里的落位尺寸（vp）。
   *
   * 三种落位，各管一段：
   * 1. 小图（两边都不超过展台）→ 原尺寸 1:1，不放大（放大就是糊）
   * 2. 大图且比例和展台接近 → 铺满裁边（Cover 的手感），多出来的边由外层 clip 裁掉
   * 3. 大图但比例差得远 → 整张装下（Huawei 图库那样：宽度占满、上下留白居中）
   *
   * 第 3 种是这一轮的修正。之前一律「铺满」，横屏图（4096×2560）放进竖屏展台，
   * 只能按高度放大 2 倍多 —— 左右被裁掉一大半，人脸只剩一张紧贴屏幕的侧脸，
   * 看着就像被拉变形了。裁多少算「差得远」用一个倍数卡住：铺满需要比装下多放大
   * 1.3 倍以上，就判定硬铺会把画面毁掉，改整张装下。竖屏图（2737×3650 这种）
   * 两个倍数几乎相等，仍然走铺满，观感不变。
   *
   * 为什么不交给 objectFit：ScaleDown / Cover 在真机上对「比容器小」的那一档处理得不一致
   * （小图会被撑满整块、纵向拉长）。这里自己按原始比例算宽高，宽高同源，横竖都不会变形。
   */
  private bgBoxSize(): BgBox {
    const w: number = this.bgW > 0 ? px2vp(this.bgW) : 0;
    const h: number = this.bgH > 0 ? px2vp(this.bgH) : 0;
    if (w <= 0 || h <= 0) {
      // 尺寸未知（老数据 / 首帧）：先铺满，读到尺寸后下一帧自会纠正
      return { w: this.stageW > 0 ? this.stageW : 0, h: this.stageH > 0 ? this.stageH : 0 };
    }
    if (this.stageW <= 0 || this.stageH <= 0) {
      return { w: w, h: h }; // 展台还没量到：先按原尺寸，量到后再纠正
    }
    if (w <= this.stageW + 1 && h <= this.stageH + 1) {
      return { w: w, h: h }; // 小图：不放大，原尺寸居中待着
    }
    const fitScale: number = Math.min(this.stageW / w, this.stageH / h);
    const coverScale: number = Math.max(this.stageW / w, this.stageH / h);
    const scale: number = coverScale <= fitScale * COVER_MAX_ZOOM ? coverScale : fitScale;
    return { w: w * scale, h: h * scale };
  }

  /** 照片是不是「铺满」那一档：决定外层框取整块展台，还是取照片自己的尺寸 */
  private bgFilled(): boolean {
    const box: BgBox = this.bgBoxSize();
    return this.stageW > 0 && this.stageH > 0 &&
      box.w >= this.stageW - 1 && box.h >= this.stageH - 1;
  }

  /** 照片外框的宽高等同「照片实际占的那块」：铺满时就是整块展台，别的时候贴着照片走 */
  private bgFrameW(): number {
    return this.bgFilled() ? this.stageW : this.bgBoxSize().w;
  }

  private bgFrameH(): number {
    return this.bgFilled() ? this.stageH : this.bgBoxSize().h;
  }

  /**
   * 空态的原图展台：照片占「昵称」与「输入胶囊」之间那一整块。
   *
   * 不铺成整屏背景 —— 那样中间那层遮罩会把照片压暗，用户看到的是一张「加了滤镜的图」。
   * 现在它就是照片本身：四周留 16 的同宽边距、上下各 6/8 的呼吸，与页面其它元素同节奏。
   *
   * 整块没有底色、没有留白框：照片要么铺满，要么小图按原尺寸待着，不额外描边。
   */
  @Builder
  photoStage() {
    Column({ space: 0 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.bgImage.length > 0) {
          // 照片和「换一张」装在同一层：外框尺寸 = 照片实际占的那块（见 bgFrameW/H）。
          // 这样横屏图整张装下时，按钮贴着照片右下角，而不是飘到照片下面的留白里；
          // 铺满时外框正好等于整块展台，位置与从前一样。
          Stack({ alignContent: Alignment.BottomEnd }) {
            // 内层只负责让照片居中：超出外框的部分由这一层裁掉，比例始终是原图的。
            Stack({ alignContent: Alignment.Center }) {
              Image(AvatarService.displayUri(this.bgImage))
                .width(this.bgBoxSize().w).height(this.bgBoxSize().h)
                .objectFit(ImageFit.Contain)
                .draggable(false)
                .accessibilityLevel('no')
                /**
                 * 共享元素：点开展台这张图时，由它自己长到全屏，而不是「小图消失、黑底上另起一张」。
                 * id 与 Index 里的预览层必须完全一致（STAGE_PREVIEW_ID）。
                 *
                 * visibility 跟着 stageDim 走：转场要求同一个 id 在树上只有一份，
                 * 预览打开期间把这张收掉（None 而不是 Hidden —— Hidden 仍占位，会留下一个空框）。
                 */
                .geometryTransition(STAGE_PREVIEW_ID)
                .visibility(this.stageDim ? Visibility.None : Visibility.Visible)
            }
            .width('100%').height('100%')
            .clip(true)
            // 展开看大图：只有「角色设置 → 点击照片全屏预览」打开时才生效（默认关，见 openStagePreview）。
            // 换图仍然只走右下角那颗圆钮，两个动作不抢手势。
            .onClick((): void => { this.openStagePreview(); })

            // 换照片：一颗轻量的玻璃圆钮，浮在照片右下角。
            // 只留图标、不带文字 —— 带字就成了「按钮」，一颗小圆才像照片上的一个小动作。
            // 底色 40% 白 + Thin 模糊：亮照片上几乎融进去，暗照片上才浮出来；
            // 图标用深灰而不是纯白，正是为了在浅色照片上也读得出来。
            Stack() {
              Stack() {
                LineIcon({ name: 'image', color: '#2E2E2E', iconSize: 16 })
              }
              .width(34).height(34).borderRadius(17)
              .backgroundColor('#66FFFFFF')
              .backgroundBlurStyle(BlurStyle.Thin)
              .border({ width: 0.6, color: '#B3FFFFFF' })
              .shadow({ radius: 10, color: '#1A000000', offsetY: 2 })
            }
            .width(44).height(44)
            .margin({ right: 6, bottom: 6 })
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText('更换对话照片')
            .onClick((): void => { HapticService.tap(); this.pickBackground(); })
          }
          .width(this.bgFrameW()).height(this.bgFrameH())
          .clip(true).borderRadius(16)
        } else {
          Column({ space: 8 }) {
            Stack() {
              LineIcon({ name: 'image', color: '#10B981', iconSize: 22 })
            }
            .width(50).height(50).borderRadius(25).backgroundColor('#E8F2EC')
            Text('点这里放一张照片')
              .fontSize(13).fontColor('#3E7153').fontWeight(FontWeight.Medium)
            Text('小图原尺寸 · 大图自动适配')
              .fontSize(11).fontColor('#9AA7A0')
          }
          .width('100%').height('100%')
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#F7FAF8').borderRadius(16)
          .border({ width: 1, color: '#D9E5DD', style: BorderStyle.Dashed })
          .accessibilityLevel('no')
        }
      }
      .width('100%').layoutWeight(1)
      .borderRadius(16)
      // 实测这块区域多大：手机不止一种宽度，写死屏幕宽会把判断算错
      .onAreaChange((_o: Area, area: Area): void => {
        const w: number = Number(area.width);
        const h: number = Number(area.height);
        if (Math.abs(w - this.stageW) > 1 || Math.abs(h - this.stageH) > 1) {
          this.stageW = w;
          this.stageH = h;
        }
      })
      // 没照片时整块都是入口；有照片时不在照片上做点击 —— 每次看照片都弹选择器更烦
      .onClick((): void => {
        if (this.bgImage.length === 0) {
          HapticService.tap();
          this.pickBackground();
        }
      })

      // 没配 Key 时照片下面留一行提示；配好就不渲染，照片能多占这一行的空间
      if (!this.llmReady) {
        Row() {
          Text('还没配置 API Key · 点此配置')
            .fontSize(11).fontColor('#059669')
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .backgroundColor('#ECFDF5').borderRadius(11)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .onClick((): void => { HapticService.tap(); this.goConfigure(); })
        }
        .width('100%').height(34).margin({ top: 2 })
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%').layoutWeight(1)
    .padding({ left: 16, right: 16, top: 6, bottom: 0 })
    // 发第一条消息时：照片淡出 + 轻轻后退半步，把这一整块让给聊天列表
    .transition(Motion.stage())
  }

  /**
   * 快捷提问：输入框上方一排浅色小胶囊，只有输入框为空时出现。
   * 一打字就收起 —— 正在打字的人不需要被一排按钮分散注意力。
   * 只填空不发送：用户还能顺手改两个字，误触也不会直接花掉一次请求。
   */
  @Builder
  quickChips() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.quickPrompts, (q: QuickPrompt) => {
          Row({ space: 4 }) {
            Text(this.isWeatherBusy(q) ? '定位中…' : q.label)
              .fontSize(12)
              .fontColor(this.isWeatherBusy(q) ? '#9AA7A0' : '#5F6E64')
            if (this.isWeatherBusy(q)) {
              LoadingProgress().width(12).height(12).color('#7E8C84')
            }
          }
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor('#F1F4F2').borderRadius(14)
          .border({ width: 0.5, color: '#E6EAE7' })
          .opacity(this.isWeatherBusy(q) ? 0.75 : 1)
          .accessibilityText('快捷提问：' + q.label + '，长按可管理')
          .onClick((): void => { HapticService.tap(); this.applyQuickPrompt(q); })
          /**
           * 长按进入胶囊编辑（排序 / 删除 / 自定义）。
           * 和 onClick 共存：短按填词、长按才编辑，不改变「点一下就填空」的肌肉记忆。
           * 录音时禁止：面板正盖在这排上面，点都点不到，别让一个误触把编辑界面顶出来。
           */
          .gesture(LongPressGesture().onAction((): void => {
            if (this.isListening) {
              return;
            }
            HapticService.confirm();
            this.chipEditing = true;
          }))
        }, (q: QuickPrompt) => ChipStore.rowKey(q))
      }
      .padding({ left: 12, right: 12 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%').height(34)
    .accessibilityDescription('长按任意胶囊可拖动排序、隐藏或设为直发')
  }

  /**
   * 正在朗读的图标：四根高低起伏的竖条（声波），播报期间持续动画。
   *
   * 之前是 `ic_stop_fill` 的实心方块 —— 一眼看过去像个占位符，既看不出「正在读」，
   * 也不像能点的东西。现在用声波形状表达「正在出声」，颜色用全应用的强调绿 #10B981
   * （与分段控件选中态、设置页选中态同一个绿），不引入蓝色这类应用里没有的颜色。
   * 绿色声波 = 正在读，点一下停止；灰色喇叭 = 没在读，点一下开始。
   *
   * 静态声波和「卡住的图标」长得一样，所以必须动起来：每根条按 wavePhase 换高度，
   * 相邻条相位错开，看起来才像声音在跳而不是四条固定柱子。
   */
  @Builder
  playingWave() {
    Row({ space: 2.5 }) {
      Column().width(2.5).height(this.waveHeight(0)).borderRadius(1.5).backgroundColor('#10B981')
        .animation({ duration: WAVE_STEP_MS, curve: Curve.Linear })
      Column().width(2.5).height(this.waveHeight(1)).borderRadius(1.5).backgroundColor('#10B981')
        .animation({ duration: WAVE_STEP_MS, curve: Curve.Linear })
      Column().width(2.5).height(this.waveHeight(2)).borderRadius(1.5).backgroundColor('#10B981')
        .animation({ duration: WAVE_STEP_MS, curve: Curve.Linear })
      Column().width(2.5).height(this.waveHeight(3)).borderRadius(1.5).backgroundColor('#10B981')
        .animation({ duration: WAVE_STEP_MS, curve: Curve.Linear })
    }
    .height(16)
    .alignItems(VerticalAlign.Center)
  }

  /** 发送迸发层：铺在输入框那格上，摘掉后整棵子树消失，不会留后台 emitter */
  @Builder
  sendBurstLayer() {
    SendBurst()
  }

  /** 删除消散：铺在被删的那一条上，尺寸取删除前量到的那一行（见 rowBoxes） */
  @Builder
  dissolveCloud() {
    DissolveCloud({ w: this.delW, h: this.delH })
  }

  /**
   * 录音面板：按住说话时浮在输入框**上方**。
   *
   * 为什么不在话筒按钮周围画圆环：长按说话时手指就压在话筒上，任何画在按钮周围或按钮上的
   * 反馈都会被整片挡住 —— 实测 40vp 的圆环按下去完全看不见。挪到输入框上方之后，
   * 面板在手指上面 60vp 处，整条都能看见。
   *
   * 21 根条铺满整宽，条高随「音量」（micLevel）起伏；中间最高、两端收窄，
   * 看起来是一道从中心向两边散开的声波，而不是一排等高的柱子在抖。
   *
   * 配色：声波用主题亮绿 `#10B981`（与朗读声波、复制对勾同一支色），
   * 面板底 `#FFFFFF`、描边 `#E5E5E5`。之前是砖红 `#C0584A` —— 那个颜色不在本应用色板里，
   * 和整页的绿灰体系并排时既不红也不紫，是「紫不紫蓝不蓝」的观感来源。
   */
  @Builder
  recordingPanel() {
    Column({ space: 8 }) {
      Row({ space: 3 }) {
        ForEach([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20], (i: number) => {
          Column()
            .width(3)
            .height(this.micBarHeight(i))
            .borderRadius(1.5)
            .backgroundColor('#10B981')
            .animation({ duration: 90, curve: Curve.Linear })
        }, (i: number) => 'micbar_' + String(i))
      }
      .height(44)
      .alignItems(VerticalAlign.Center)

      Text(this.micSpeaking ? '正在听…' : '在听…说点什么')
        .fontSize(12).fontColor('#8C8C8C')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor('#FFFFFF')
    .borderRadius(18)
    .border({ width: 0.5, color: '#E5E5E5' })
    .shadow({ radius: 16, color: '#14000000', offsetY: 4 })
    // 底边贴齐这一格的下沿（原来是 bottom:10，把面板整体抬高后胶囊下沿会露出 10vp 的一条边）。
    // 与输入框之间的 10vp 间距由输入区自己的 top padding 提供。
    .margin({ left: 16, right: 16 })
    .accessibilityLevel('no')
  }

  /**
   * 录音面板第 i 根条的高度。
   *
   * 端侧 ASR 引擎没有音量回调，micLevel 是按「有没有人说话」模拟的（见 startMicLevel）。
   * 每一根再叠一个固定的伪随机偏移，让相邻条不等高 —— 全部同高就成了一条整体缩放的色块，
   * 看不出是声波。
   */
  private micBarHeight(i: number): number {
    const center: number = 10;
    const falloff: number = 1 - Math.abs(i - center) / center * 0.55; // 越靠边越矮
    const jitter: number = 0.55 + ((i * 7) % 5) * 0.11;
    return Math.round(4 + 34 * this.micLevel * falloff * jitter);
  }

  /**
   * 第 index 根竖条在当前相位下的高度：一条正弦。
   *
   * 相邻条错开 1/4 周期（实测参考动画的峰值顺序是 2→1→0→3，即整道波从右往左推）。
   * 曲线用 Linear 而不是 EaseInOut：每 130ms 走一格，线性衔接才是一条连贯的波；
   * 用 EaseInOut 会在每一格都减速到 0，读起来就是一顿一顿的。
   */
  private waveHeight(index: number): number {
    const lead: number = (2 - index + 4) % 4; // 该条领先多少个 1/4 周期
    const angle: number = 2 * Math.PI * (this.wavePhase - lead * (WAVE_STEPS / 4)) / WAVE_STEPS;
    return Math.round(WAVE_MID + WAVE_AMP * Math.cos(angle));
  }

  /** 开始声波动画：只在真有朗读时跑，重复调用不会叠两个定时器 */
  private startWave(): void {
    if (this.waveTimer >= 0) {
      return;
    }
    this.wavePhase = 0;
    this.waveTimer = setInterval((): void => {
      this.wavePhase = (this.wavePhase + 1) % WAVE_STEPS;
    }, WAVE_STEP_MS);
    this.startBreath();
  }

  /** 停止声波动画并归位（播完 / 主动停 / 出错 / 页面销毁都要收） */
  private stopWave(): void {
    if (this.waveTimer >= 0) {
      clearInterval(this.waveTimer);
      this.waveTimer = -1;
    }
    this.wavePhase = 0;
    this.stopBreath();
  }

  /** 开始呼吸：气泡边缘跟着「一口气」的节奏亮一下，停读就收 */
  private startBreath(): void {
    if (this.breathTimer >= 0) {
      return;
    }
    this.breathTimer = setInterval((): void => {
      this.breath = !this.breath;
    }, BREATH_MS);
  }

  private stopBreath(): void {
    if (this.breathTimer >= 0) {
      clearInterval(this.breathTimer);
      this.breathTimer = -1;
    }
    this.breath = false;
  }

  /** 这条消息是不是正在朗读（订阅声波/呼吸的唯一判据） */
  private isPlaying(msg: ChatMessage): boolean {
    return this.playingKey >= 0 && this.playingKey === this.msgKey(msg);
  }

  private isWeatherBusy(q: QuickPrompt): boolean {
    return q.kind === 'weather' && this.weatherBusy;
  }

  /**
   * 点胶囊：普通胶囊直接把预设填进输入框；天气胶囊先定位拿城市名，只把地址和日期填进去。
   * 天气失败**不挡路** —— toast 说明原因后照样把默认提问填进去，用户能自己补一句城市名。
   */
  /**
   * 应用一只胶囊。
   * force = true 表示「不管直发开关，点了就发」：桌面卡片上点胶囊就是这个语义
   * （卡片上那一下就是要答案，没有「填好草稿再按发送」这一说）。
   */
  private async applyQuickPrompt(q: QuickPrompt, force: boolean = false): Promise<void> {
    // 先清掉上一只胶囊的残留计划（天气胶囊填的是定位后的地址，不是预设原文）
    this.appliedPrompt = undefined;
    if (q.kind !== 'weather') {
      this.inputText = q.prompt;
      // 记下这只胶囊的检索计划。发送时只有当输入框**一个字都没改**才采用它 ——
      // 用户改过就说明他问的是别的事，套用原来的检索词只会搜偏。
      this.appliedPrompt = q;
      // 直发开关打开时，填完立刻发；关着就停在这里等用户按发送（胶囊原本的语义）。
      if (force || ChipStore.isAutoSend(q.id)) {
        await this.send(q.prompt);
      }
      return;
    }
    if (this.weatherBusy) {
      return;
    }
    // 天气只填地址和日期，真正查天气的是模型 + 联网搜索；搜索没开就没法给答案，
    // 与其填一句注定被猜的提问，不如直接说清楚缺哪一步（输入框保持原样，不清空）
    if (!this.searchReady) {
      this.toast('天气需要联网搜索：先在「+」菜单里去配置搜索 API Key');
      return;
    }
    if (this.searchMode === 'off') {
      this.toast('天气需要联网搜索：先在「+」菜单里把「联网搜索」打开');
      return;
    }
    this.weatherBusy = true;
    this.status = '正在定位…';
    try {
      const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const text: string = await WeatherService.composePrompt(context);
      this.inputText = text;
      this.status = '已填好地址，确认后点「发送」';
      if (force || ChipStore.isAutoSend(q.id)) {
        this.appliedPrompt = q;
        await this.send(text);
      }
    } catch (e) {
      const msg: string = (e as Error).message;
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2600 });
      this.inputText = q.prompt;
      this.status = '';
    } finally {
      this.weatherBusy = false;
    }
  }

  /**
   * 按住说话：按下开始识别，松手结束。
   * 结果只填进输入框，用户确认后自己点发送 —— 识别错一个字不至于直接发出去。
   */
  /**
   * 录音圆环的「音量」。
   *
   * 端侧 ASR 引擎没有音量回调，所以这不是真实分贝，而是按「有没有人说话」模拟出来的：
   * 说话时在中高区间带抖动，安静时回落到接近 0 —— 观感上就是「声音大圆环大」。
   * 每 90ms 走一步并做指数平滑，避免看起来像随机闪烁。
   */
  private startMicLevel(): void {
    if (this.micTimer >= 0) {
      return;
    }
    this.micLevel = 0.15;
    this.micTimer = setInterval((): void => {
      const target: number = this.micSpeaking ? 0.45 + Math.random() * 0.55 : 0.05 + Math.random() * 0.06;
      this.micLevel = this.micLevel * 0.55 + target * 0.45;
    }, 90);
  }

  private stopMicLevel(): void {
    if (this.micTimer >= 0) {
      clearInterval(this.micTimer);
      this.micTimer = -1;
    }
    this.micSpeaking = false;
    this.micLevel = 0;
  }

  private async startHoldVoice(): Promise<void> {
    if (this.isListening || this.attaching) {
      return;
    }
    this.inputText = '';
    this.isListening = true;
    this.startMicLevel();
    HapticService.tap();
    this.status = '正在听…松开结束';
    try {
      const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const ok: boolean = await this.speech.startListening(context);
      if (!ok) {
        // 没给权限：把按下态收回去，否则话筒会一直红着等一个永远不来的识别结果
        this.isListening = false;
        this.stopMicLevel();
        this.getUIContext().getPromptAction().showToast({
          message: '需要麦克风权限才能语音输入，可在系统设置里开启', duration: 2600
        });
      }
    } catch (e) {
      this.isListening = false;
      this.stopMicLevel();
      this.status = '语音启动失败：' + (e as Error).message;
    }
  }

  private finishHoldVoice(): void {
    if (!this.isListening) {
      return;
    }
    this.isListening = false;
    this.stopMicLevel();
    this.speech.stopListening();
    this.status = '已松开，识别结果会填入输入框';
  }

  /** 长按话筒 → 按住说话；这里只保留按下/松开两个入口的方法 */

  /**
   * 输入框上方的引用条（形态对齐 QQ 那一款）：
   * 左边一道绿竖线 + 「昵称：」+ 一行原文（超长省略）+ 右侧 × 取消。
   *
   * 三件事是刻意的：
   * 1) **不加 @昵称**：引用已经交代了「在回谁」，再往输入框里塞一个 @ 只是多一个要删的字符；
   * 2) 正文只留一行：它是一条「这是哪一段」的索引，不是给人再读一遍的正文；
   * 3) 整条躺在输入胶囊里面（与输入行共用灰底），而不是浮在上面的一张卡 ——
   *    浮卡会让人以为它是个可以拖走的附件。
   */
  @Builder
  quoteBar() {
    Row({ space: 6 }) {
      Column().width(2.5).height(16).borderRadius(1.5)
        .backgroundColor('#10B981').flexShrink(0)

      Text(this.quote !== undefined ? this.quote.name + '：' : '')
        .fontSize(12).fontColor('#059669')
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 96 })
        .flexShrink(0)

      Text(this.quote !== undefined ? this.quote.text : '')
        .fontSize(12).fontColor('#8C8C8C')
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      Row() {
        LineIcon({ name: 'close', color: '#8C8C8C', iconSize: 11 })
      }
      .width(34).height(34).borderRadius(17)
      .justifyContent(FlexAlign.Center)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText('取消引用')
      .onClick((): void => { this.clearQuote(); })
    }
    .width('100%')
    .padding({ left: 10, right: 2, top: 8, bottom: 0 })
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText('正在引用：' + (this.quote !== undefined ? this.quote.text : ''))
    .transition(Motion.fade())
  }

  /** 附件暂存条：图片给缩略图，文件给扩展名 + 文件名，右上角小 × 移除 */
  @Builder
  attachStrip() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.pendingAttachments, (a: Attachment, i: number) => {
          this.attachItem(a, i)
        }, (a: Attachment, i: number) => a.path + '_' + String(i))
      }
      // 必须撑满并左对齐：Scroll 的内容宽度小于视口时会居中，附件就会被摆到屏幕中间
      .width('100%').justifyContent(FlexAlign.Start)
      .padding({ left: 16, right: 16 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .padding({ top: 6, bottom: 8 })
    .transition(Motion.fade(Motion.FAST))
  }

  @Builder
  attachItem(a: Attachment, i: number) {
    Stack({ alignContent: Alignment.TopEnd }) {
      if (a.kind === 'image') {
        Image(AttachService.thumbUri(a))
          .width(60).height(60).borderRadius(10).objectFit(ImageFit.Cover)
          .syncLoad(false)
          .draggable(false)
      } else {
        Row({ space: 7 }) {
          Text(AttachService.extensionLabel(a.name))
            .fontSize(10).fontWeight(FontWeight.Medium).fontColor('#3E7153')
            .padding({ left: 5, right: 5, top: 2, bottom: 2 })
            .backgroundColor('#EDF3EF').borderRadius(4)
          Column({ space: 2 }) {
            Text(a.name)
              .fontSize(12).fontColor('#333333').maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(AttachService.sizeLabel(a.size)).fontSize(10).fontColor('#8C8C8C')
          }
          .alignItems(HorizontalAlign.Start)
          .constraintSize({ maxWidth: 116 })
        }
        .height(60).padding({ left: 9, right: 9 })
        .backgroundColor('#FFFFFF').borderRadius(10)
        .border({ width: 0.5, color: '#E5E5E5' })
      }

      Row() {
        Text('×').fontSize(13).fontColor('#FFFFFF')
      }
      .width(20).height(20).borderRadius(10)
      .backgroundColor('#99000000')
      .justifyContent(FlexAlign.Center)
      .margin({ top: -6, right: -6 })
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText('移除这个附件')
      .onClick((): void => { HapticService.tap(); this.removeAttachment(i); })
    }
  }

  /** 弹层里的一项：按 kind 分发，避免把函数当 @Builder 参数传（那样编译不过） */
  private onSheetPick(kind: string): void {
    if (kind === 'album') {
      this.pickFromAlbum();
    } else if (kind === 'camera') {
      this.takePhotoNow();
    } else if (kind === 'file') {
      if (!this.capAudio) {
        this.showAttachSheet = false;
        this.toast('这个服务商关掉了文件输入，可到「我的 → 服务商管理」打开');
        return;
      }
      this.pickFilesNow();
    }
  }

  /**
   * + 菜单的卡片内容（遮罩与面板由系统 bindSheet 提供）。
   *
   * 为什么必须用系统半模态：自绘的弹层挂在 ChatView 里，层级永远低于 Index 的底部导航胶囊，
   * 结果面板被导航条压住、只露出半截。系统 sheet 是最顶层窗口，盖得住，还自带下滑关闭。
   */
  @Builder
  attachSheet() {
    Column() {
      Row() {
        this.sheetEntry('image', '相册', this.capVision, 'album')
        this.sheetEntry('camera', '拍照', this.capVision, 'camera')
        this.sheetEntry('file', '文件', this.capAudio, 'file')
      }
      .width('100%').justifyContent(FlexAlign.SpaceAround)
      .padding({ left: 6, right: 6, top: 22, bottom: 4 })

      Text(this.capVision
        ? '图片会先压到长边 1568、并去掉拍摄地点等 EXIF 信息再发出去'
        : '当前模型看不了图（相册/拍照已禁用）；文件仍可用，上限 10MB')
        .fontSize(11).fontColor('#8C8C8C')
        .width('100%').textAlign(TextAlign.Center)
        .padding({ left: 24, right: 24, top: 8 })

      Column() {
        Divider().color('#F0F0F0').strokeWidth(0.5)
        this.sheetSearchRow()
        Divider().color('#F0F0F0').strokeWidth(0.5).margin({ left: 16, right: 16 })
        this.sheetSwitch('speaker', '语音播报',
          this.ttsConfig.engine !== 'system'
            ? '仅系统内置语音支持自动播报'
            : (this.ttsReady
              ? (this.autoSpeak ? '已开：回复生成后自动朗读' : '关闭：手动点消息下方的喇叭')
              : '系统内置语音离线可用 · 不产生费用'),
          this.autoSpeak, this.ttsConfig.engine === 'system', 'speak')
      }
      .width('100%').margin({ top: 10 })

      Row() {
        Text('取消').fontSize(14).fontColor('#5F7A6B')
      }
      .width('100%').height(50).justifyContent(FlexAlign.Center)
      .margin({ top: 6 })
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText('关闭菜单')
      .onClick((): void => { HapticService.tap(); this.showAttachSheet = false; })
    }
    .width('100%')
    .padding({ bottom: 10 })
  }

  @Builder
  sheetEntry(icon: string, label: string, enabled: boolean, kind: string) {
    Column({ space: 9 }) {
      Stack() {
        LineIcon({ name: icon, color: enabled ? '#3E7153' : '#C4C8C6', iconSize: 22 })
      }
      .width(56).height(56).borderRadius(28)
      .backgroundColor(enabled ? '#EDF3EF' : '#F2F4F3')

      Text(label)
        .fontSize(12)
        .fontColor(enabled ? '#333333' : '#C4C8C6')
    }
    .width(74)
    .opacity(enabled ? 1 : 0.75)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(label + (enabled ? '' : '，当前模型不支持'))
    .onClick((): void => { HapticService.tap(); this.onSheetPick(kind); })
  }

  /**
   * 联网那一块：标题 + 当前档位说明 + 三档分段控件（关闭 / 自动 / 每条）。
   *
   * 三个选项直接摆出来，比「一个开关 + 一个说不清的自动」诚实：
   * 用户能看见自己此刻选的是哪一档，也知道还有「每条都搜」这种更贵的选择。
   */
  @Builder
  sheetSearchRow() {
    Column({ space: 9 }) {
      Row({ space: 10 }) {
        Row() {
          LineIcon({ name: 'search', color: this.searchReady ? '#3E7153' : '#B9BEBB', iconSize: 18 })
        }
        .width(32).height(32).borderRadius(16)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.searchReady ? '#EDF3EF' : '#F2F4F3')
        .flexShrink(0)

        Column({ space: 2 }) {
          Text('联网搜索')
            .fontSize(13).fontWeight(FontWeight.Medium)
            .fontColor(this.searchReady ? '#232323' : '#9A9A9A').maxLines(1)
          Text(this.searchReady ? WebSearchService.modeHint(this.searchMode, true)
            : '未配置搜索 API Key · 点这里去填')
            .fontSize(10).fontColor('#9A9A9A').maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1).alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText(this.searchReady ? '联网搜索设置' : '去配置搜索 API Key')
      .onClick((): void => {
        if (!this.searchReady) {
          HapticService.tap();
          this.goSearchSettings();
        }
      })

      SearchModeTabs({
        mode: this.searchMode,
        compact: true,
        disabled: !this.searchReady,
        onPick: (m: string): void => { this.setSearchMode(m); }
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
  }

  @Builder
  sheetSwitch(icon: string, title: string, sub: string, on: boolean, enabled: boolean, kind: string) {
    Row({ space: 10 }) {
      Row() {
        LineIcon({ name: icon, color: enabled ? '#3E7153' : '#B9BEBB', iconSize: 18 })
      }
      .width(32).height(32).borderRadius(16)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(enabled ? '#EDF3EF' : '#F2F4F3')
      .flexShrink(0)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(enabled ? '#232323' : '#9A9A9A').maxLines(1)
        Text(sub)
          .fontSize(10).fontColor('#9A9A9A').maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      // isOn 必须直接读状态，不能吃按值传进来的 `on`：
      // @Builder 按值传参不随状态刷新，面板一旦重渲染就会把构建时的旧快照（false）灌回 Toggle，
      // Toggle 还会因此再触发一次 onChange(false)，把用户刚打开的开关写回关闭。
      Toggle({
        type: ToggleType.Switch,
        isOn: kind === 'speaker' ? this.autoSpeak : on
      })
        .selectedColor('#10B981')
        .enabled(enabled)
        .onChange((v: boolean): void => { this.onSheetSwitch(kind, v); })
    }
    .width('100%').height(46).padding({ left: 16, right: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => {
      if (kind === 'search' && !enabled) {
        HapticService.tap();
        this.goSearchSettings();
      }
    })
  }

  /** 附件 JSON 解析：脏数据不能让整页崩，失败按「没有附件」处理 */
  private attachList(raw: string): Attachment[] {
    if (raw === undefined || raw === null || raw.length === 0) {
      return [];
    }
    try {
      const list = JSON.parse(raw) as Attachment[];
      return Array.isArray(list) ? list : [];
    } catch (e) {
      Logger.warn(TAG, '附件解析失败，按无附件处理');
      return [];
    }
  }

  /**
   * 本条回复引用的来源（落库的是精简 JSON）。
   * 脏数据一律按「没有来源」处理：来源只是加分项，绝不能因为它解析失败把整条消息渲染崩。
   */
  private sourceList(raw: string): SearchSourceLite[] {
    if (raw === undefined || raw === null || raw.length === 0) {
      return [];
    }
    try {
      const list = JSON.parse(raw) as SearchSourceLite[];
      return Array.isArray(list) ? list : [];
    } catch (e) {
      Logger.warn(TAG, '来源解析失败，按无来源处理');
      return [];
    }
  }

  /** 传给 MarkdownView 的 URL 数组：下标 0 对应角标 [1]，与检索结果顺序严格一致 */
  private sourceUrls(msg: ChatMessage): string[] {
    const out: string[] = [];
    const list: SearchSourceLite[] = this.sourceList(msg.sources);
    for (let i: number = 0; i < list.length; i++) {
      out.push(list[i].url !== undefined && list[i].url !== null ? list[i].url : '');
    }
    return out;
  }

  /** 检索结果压成落库用的精简结构：snippet/body 动辄上千字，不能跟着消息存 */
  private liteSources(outcome: SearchOutcome): string {
    const list: SearchSourceLite[] = [];
    for (const s of outcome.sources) {
      list.push({ title: s.title, url: s.url, site: s.site, date: s.date } as SearchSourceLite);
    }
    return JSON.stringify(list);
  }

  /**
   * 参考来源列表：一条一行，「序号 + 标题 + 站点 · 日期」，整行可点开原网页。
   *
   * 只放标题和站点，不放摘要：摘要动辄几百字，塞进气泡会把回复本身挤到看不见；
   * 想看细节点进去看原网页才是正解。
   */
  @Builder
  sourceBlock(msg: ChatMessage) {
    Column({ space: 2 }) {
      Text('参考来源')
        .fontSize(11).fontColor('#9A9A9A')
        .margin({ top: 8, bottom: 2 })
      ForEach(this.sourceList(msg.sources), (s: SearchSourceLite, i: number) => {
        Row({ space: 6 }) {
          Text(String(i + 1))
            .fontSize(10).fontColor('#059669').fontWeight(FontWeight.Medium)
            .width(16).height(16).textAlign(TextAlign.Center)
            .backgroundColor('#EDF3EF').borderRadius(8)
            .flexShrink(0)
          Text(s.title.length > 0 ? s.title : s.url)
            .fontSize(12).fontColor('#5F6E64').maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (s.site.length > 0) {
            Text(s.date.length > 0 ? s.site + ' · ' + s.date : s.site)
              .fontSize(10).fontColor('#B3B3B3').maxLines(1).flexShrink(0)
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: this.bubbleTextWidth() })
        .padding({ top: 4, bottom: 4 })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityLevel('yes')
        .accessibilityText('来源 ' + String(i + 1) + '：' + s.title + '，点击打开网页')
        .onClick((): void => {
          HapticService.tap();
          LinkService.open(s.url);
        })
      }, (s: SearchSourceLite, i: number) => 'src_' + String(i) + '_' + s.url)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .constraintSize({ maxWidth: this.bubbleTextWidth() })
    .accessibilityLevel('no')
  }

  /**
   * 气泡里的引用块：引用回复发出之后，被引用的那段话要跟着留在气泡里。
   *
   * 不放的话，「引用」就只在发送的那一瞬间存在 —— 过两天回头看这段对话，
   * 只看见一句没头没尾的「对，就这样」，完全想不起它在回什么。
   *
   * 两侧气泡共用一套：左侧一道深绿竖条 + 署名 + 两行原文。
   * 底色用 5% 黑而不是另一罐灰：AI 气泡是纯白、我的气泡是浅绿渐变，
   * 半透明压一层在两种底色上都成立，也不用为两边各配一个色值。
   */
  @Builder
  quoteBlock(msg: ChatMessage) {
    Column({ space: 2 }) {
      Text(this.quoteNameOf(msg))
        .fontSize(10).fontColor('#5F7A6B').maxLines(1)
      Text(this.quoteTextOf(msg))
        .fontSize(11).fontColor('#5F6E64').lineHeight(15)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    // 竖线用 border-left 画，不用另起一根 Column 撑高：
    // 引用原文可能是一行也可能是两行，固定的竖条高度永远对不上，border 跟着内容走。
    .border({ width: { left: 2.5 }, color: '#3E7153' })
    .borderRadius(8)
    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
    .backgroundColor('#0D000000')
    .constraintSize({ maxWidth: this.bubbleTextWidth() })
    .margin({ bottom: 8 })
    .accessibilityGroup(true)
    .accessibilityLevel('yes')
    .accessibilityText('引用' + this.quoteNameOf(msg) + '说：' + this.quoteTextOf(msg))
  }

  private quoteNameOf(msg: ChatMessage): string {
    const q: ChatQuote | undefined = this.quoteOf(msg);
    return q !== undefined ? q.name : '';
  }

  private quoteTextOf(msg: ChatMessage): string {
    const q: ChatQuote | undefined = this.quoteOf(msg);
    return q !== undefined ? q.text : '';
  }

  private bubbleImageWidth(): number {
    return Math.min(200, Math.max(120, this.bubbleTextWidth()));
  }
  /** 按真实宽高比留位，否则图片解码完会「跳」一下，长列表里很扎眼 */
  private bubbleImageHeight(a: Attachment): number {
    const w: number = a.width > 0 ? a.width : 4;
    const h: number = a.height > 0 ? a.height : 3;
    const raw: number = this.bubbleImageWidth() * (h / w);
    return Math.max(80, Math.min(raw, 220));
  }

  @Builder
  attachBlocks(raw: string) {
    ForEach(this.attachList(raw), (a: Attachment, i: number) => {
      this.attachBlock(a)
    }, (a: Attachment, i: number) => a.path + '_' + String(i))
  }

  @Builder
  attachBlock(a: Attachment) {
    if (a.kind === 'image') {
      Image(AttachService.thumbUri(a))
        .width(this.bubbleImageWidth()).height(this.bubbleImageHeight(a))
        .borderRadius(12).objectFit(ImageFit.Cover)
        .syncLoad(false).draggable(false)
        .margin({ bottom: 6 })
        .accessibilityText('图片：' + a.name + '，点击放大')
        .onClick((): void => {
          // 交给 Index 的根 Stack 去盖全屏：ChatView 内部的任何层都压不过底部导航胶囊
          HapticService.tap();
          AppStorage.setOrCreate('previewPath', a.path);
        })
    } else {
      Row({ space: 8 }) {
        Text(AttachService.extensionLabel(a.name))
          .fontSize(9).fontWeight(FontWeight.Medium).fontColor('#3E7153')
          .padding({ left: 5, right: 5, top: 2, bottom: 2 })
          .backgroundColor('#E3F0E9').borderRadius(4)
        Column({ space: 1 }) {
          Text(a.name)
            .fontSize(12).fontColor('#22332B').maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(a.text.length > 0 ? AttachService.sizeLabel(a.size) + ' · 已读取文字'
            : AttachService.sizeLabel(a.size) + ' · 无文字')
            .fontSize(10).fontColor('#5F7A6B')
        }
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ maxWidth: this.bubbleImageWidth() - 46 })
      }
      .padding({ left: 8, right: 10, top: 7, bottom: 7 })
      .backgroundColor('#FFFFFFCC').borderRadius(10)
      .margin({ bottom: 6 })
    }
  }

  /**
   * 准备阶段骨架。
   * 为什么不是转圈：转圈只说明"在忙"，说不出"在忙什么"；这里是三条占位文字条 + 一句阶段文案，
   * 形态和即将出现的回复一致，用户看到的是"内容正在长出来"，等待感会短很多。
   */
  @Builder
  thinkingSkeleton() {
    ListItem() {
    Column({ space: 2 }) {
      Column() {
        Row({ space: BUBBLE_AVATAR_GAP }) {
          Stack() {
            if (this.aiAvatar.length > 0) {
              Image(AvatarService.displayUri(this.aiAvatar))
                .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR)
                .borderRadius(BUBBLE_AVATAR / 2).objectFit(ImageFit.Cover)
            } else {
              Text(this.aiInitial()).fontSize(13).fontWeight(FontWeight.Bold)
                .fontColor('#3E7153').maxLines(1)
            }
          }
          .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR).borderRadius(BUBBLE_AVATAR / 2)
          .backgroundColor('#E8F2EC').flexShrink(0)

          Text(this.aiName.length > 0 ? this.aiName : '记忆伙伴')
            .fontSize(11).fontColor('#8C8C8C').maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .margin({ bottom: 8 })
        .accessibilityLevel('no')

        Column({ space: 8 }) {
          Row().width(Math.round(this.bubbleTextWidth() * 0.86)).height(11).borderRadius(6)
            .backgroundColor('#E7EAE8').opacity(this.skelAlpha)
          Row().width(Math.round(this.bubbleTextWidth() * 0.96)).height(11).borderRadius(6)
            .backgroundColor('#E7EAE8').opacity(this.skelAlpha)
          Row().width(Math.round(this.bubbleTextWidth() * 0.62)).height(11).borderRadius(6)
            .backgroundColor('#E7EAE8').opacity(this.skelAlpha)
        }
        .width(this.bubbleTextWidth()).alignItems(HorizontalAlign.Start)
        .animation({ duration: 620, curve: Curve.EaseInOut })

        Row({ space: 6 }) {
          LoadingProgress().width(13).height(13).color('#8FBFB0')
          Text(this.stageText()).fontSize(11).fontColor('#9A9A9A').maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .margin({ top: 10 })
        .accessibilityLevel('no')
      }
      .alignItems(HorizontalAlign.Start)
      .padding({ left: BUBBLE_PAD_X, right: BUBBLE_PAD_X, top: 10, bottom: 12 })
      .constraintSize({ maxWidth: this.bubbleMaxWidth() })
      .backgroundColor('#FFFFFF')
      .borderRadius(18)
      .shadow({ radius: 10, color: '#0A000000', offsetX: 0, offsetY: 2 })
      .accessibilityGroup(true)
      .accessibilityRole(AccessibilityRoleType.TEXT)
      .accessibilityLevel('yes')
      .accessibilityText((this.aiName.length > 0 ? this.aiName : '记忆伙伴') + '：' + this.stageText())
    }
    .width('100%').alignItems(HorizontalAlign.Start).padding({ top: 8, bottom: 8 })
    .transition(Motion.rise())
    }
  }

  /** 冷启骨架：和真实气泡同一套左右留白，读库完成时不会整页跳一下 */
  @Builder
  historySkeleton() {
    ListItem() {
      Column({ space: 0 }) {
        ForEach([0, 1, 2], (item: number) => {
          Column({ space: 2 }) {
            Column() {
              Row({ space: BUBBLE_AVATAR_GAP }) {
                Row().width(BUBBLE_AVATAR).height(BUBBLE_AVATAR).borderRadius(BUBBLE_AVATAR / 2)
                  .backgroundColor('#E8F2EC')
                Row().width(52).height(9).borderRadius(5).backgroundColor('#EDEFEE')
              }
              .margin({ bottom: 8 })

              Column({ space: 8 }) {
                Row().width(Math.round(this.bubbleTextWidth() * (0.9 - item * 0.12))).height(11)
                  .borderRadius(6).backgroundColor('#EDEFEE')
                Row().width(Math.round(this.bubbleTextWidth() * (0.7 - item * 0.1))).height(11)
                  .borderRadius(6).backgroundColor('#EDEFEE')
              }
              .alignItems(HorizontalAlign.Start)
            }
            .alignItems(HorizontalAlign.Start)
            .padding({ left: BUBBLE_PAD_X, right: BUBBLE_PAD_X, top: 10, bottom: 12 })
            .constraintSize({ maxWidth: this.bubbleMaxWidth() })
            .backgroundColor('#FFFFFF')
            .borderRadius(18)
          }
          .width('100%').alignItems(HorizontalAlign.Start).padding({ top: 8, bottom: 8 })
        }, (item: number) => 'skel_' + String(item))
      }
      .width('100%')
      .accessibilityLevel('no')
    }
  }

  build() {
    // 外面这层 Stack 只为挂 + 菜单：弹层要盖住整页（含底部导航），
    // 挂进 Column 里会被列表裁掉。alignContent Bottom 让弹层贴底。
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
      // 顶部栏：标题居中加粗，两侧等宽占位保证真正居中；底部 0.5vp 极细分割线
      Row() {
      Row() {
        // 两侧等宽占位保证标题真正居中；左侧是「清空」，右侧是「换个新上下文」
        // 常驻显示：之前「没有消息就不渲染」，导致空态（首屏就是照片展台）根本看不到这两个字。
        // 没消息时点它只提示一句，不弹确认框 —— 那时候也没什么可清的。
        Text('清空').fontSize(11).fontColor('#8C8C8C').maxLines(1)
      }
      // 往左贴齐页面边距：与右侧「换个新上下文」形成左右对称的两端，
      // 居中会让这两个弱操作离标题太近、离屏幕边太远，看着像两行漂浮的字
      .width(84).height(44).justifyContent(FlexAlign.Start)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText('清空对话')
      .onClick((): void => {
        if (this.messages.length === 0) {
          this.getUIContext().getPromptAction().showToast({ message: '还没有对话记录', duration: 1500 });
          return;
        }
        this.confirmClearChat();
      })

        Text(this.aiName.length > 0 ? this.aiName : '记忆伙伴')
          // 一级页面大标题：与「便签」「设置」同一基准；昵称过长时分档缩小，避免只剩开头几个字
          .fontSize(this.titleNameSize())
          // 字重 / 颜色 / 字距与便签页「全部便签」严格一致（Medium + #232323 + 0.6）。
          // 2026-12-12 用户：「我就是觉得这个全部便签更黑一些」。
          // 真机实测过两处：字面值原来昵称是 #1A1A1A（比便签的 #232323 更深 10 级），
          // 但笔画覆盖率每字少 6.5%（2605 vs 2447 墨点）—— 也就是昵称核心更深、笔画更细，
          // 整体观感反而偏淡。根因是昵称是全应用**唯一**强制 fontFamily 的标题，
          // 与便签页的系统字族不是同一套渲染。现在两处颜色、字族（见 NotesView）都对齐，
          // 谁也不会再显得更黑或更淡。
          // 沉浸式时改成白色 + 一层很轻的投影：照片上部常常是浅色（天空、白墙），
          // 纯白字会直接消失，一圈 8 的淡影就是它的「描边」。
          .fontWeight(FontWeight.Medium).letterSpacing(0.6).fontColor('#232323')
          // 「大标题字体」未设置时传空串 = 不指定字族，真正跟随系统当前字体。
          // 原来兜底写死 'HarmonyOS Sans SC'：系统层面换了字体主题，标题不会跟随，
          // 与设置项里「跟随系统」这句文案不符。
          .fontFamily(this.interfaceFont)
          // 占满中间剩余宽度并居中：两侧 44 占位等宽保证视觉居中。
          // 不能再用 Blank 夹住 + 百分比 maxWidth —— 百分比按扣除两侧固定位后的宽度算，
          // 22fp 下「~ 爱聊天的兔兔 ~」会被截成「~ 爱聊天的兔…」，末尾的 ~ 丢掉。
          .layoutWeight(1).textAlign(TextAlign.Center)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })

        Row() {
          Text('换个新上下文').fontSize(11).fontColor('#8C8C8C').maxLines(1)
        }
        .width(84).height(44).justifyContent(FlexAlign.End)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('换个新上下文')
        .onClick((): void => { this.confirmNewContext(); })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8 + this.headerTop, bottom: 8 })
      .border({ width: { bottom: 0.5 }, color: '#E5E5E5' })
      .accessibilityLevel('no')

      // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
      if (this.photoMode()) {
        this.photoStage()
      } else {
      List({ scroller: this.scroller }) {
        // 更早的消息仍在库里，只是不在内存里 —— 给一个明确的入口，而不是让人以为被删了
        if (this.hasOlder) {
          ListItem() {
            Row({ space: 6 }) {
              if (this.loadingOlder) {
                LoadingProgress().width(14).height(14).color('#7E8C84')
              }
              Text(this.loadingOlder ? '正在加载…' : '加载更早的对话')
                .fontSize(12).fontColor('#7C8A82')
            }
            .width('100%').height(40)
            .justifyContent(FlexAlign.Center)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityLevel('yes')
            .accessibilityText('加载更早的对话')
            .onClick((): void => { HapticService.tap(); this.loadOlder(); })
          }
        }
        ForEach(this.messages, (msg: ChatMessage, index: number) => {
          ListItem() {
            // 用 visibility 而不是 if 切换两个气泡：ArkUI 的 if 分支在某些嵌套结构下
            // 只保留最后一个子节点，会把头像/时间吞掉；visibility 不会改结构。
            // 外面这层 Stack 是为「删除消散」加的：粒子必须是气泡那一列的**兄弟节点**，
            // 做成子节点就会跟着 opacity → 0 一起透明掉（见下面 dissolveCloud 那段注释）。
            Stack({ alignContent: Alignment.Center }) {
            Column({ space: 2 }) {
              Text(this.timeLabel(msg.createdAt))
                .fontSize(12).fontColor('#999999')
                .width('100%').height(24).textAlign(TextAlign.Center)
                .margin({ top: 4, bottom: 2 })
                .visibility(this.shouldShowTime(index) ? Visibility.Visible : Visibility.None)

              // AI 气泡：第一行「头像 + 昵称」，正文从第二行起吃满气泡宽度。
              // 气泡随内容收缩（短句窄、长句撑到 bubbleMaxWidth() 后自动换行），不是固定满屏。
              Column() {
                Row({ space: BUBBLE_AVATAR_GAP }) {
                  Stack() {
                    if (this.aiAvatar.length > 0) {
                      Image(AvatarService.displayUri(this.aiAvatar))
                        .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR)
                        .borderRadius(BUBBLE_AVATAR / 2).objectFit(ImageFit.Cover)
                    } else {
                      Text(this.aiInitial()).fontSize(13).fontWeight(FontWeight.Bold)
                        .fontColor('#3E7153').maxLines(1)
                    }
                    // 朗读中：头像上盖一层跳动的频谱（逐字高亮拿不到 TTS 进度，按降级方案做）
                    if (this.playingKey === this.msgKey(msg)) {
                      Row({ space: 2 }) {
                        Column().width(2.5).height(this.waveHeight(0) * 0.85).borderRadius(1.5)
                          .backgroundColor('#FFFFFF').animation({ duration: WAVE_STEP_MS, curve: Curve.Linear })
                        Column().width(2.5).height(this.waveHeight(1) * 0.85).borderRadius(1.5)
                          .backgroundColor('#FFFFFF').animation({ duration: WAVE_STEP_MS, curve: Curve.Linear })
                        Column().width(2.5).height(this.waveHeight(2) * 0.85).borderRadius(1.5)
                          .backgroundColor('#FFFFFF').animation({ duration: WAVE_STEP_MS, curve: Curve.Linear })
                        Column().width(2.5).height(this.waveHeight(3) * 0.85).borderRadius(1.5)
                          .backgroundColor('#FFFFFF').animation({ duration: WAVE_STEP_MS, curve: Curve.Linear })
                      }
                      .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR)
                      .justifyContent(FlexAlign.Center)
                      .borderRadius(BUBBLE_AVATAR / 2)
                      .backgroundColor('#993E7153')
                      .accessibilityLevel('no')
                    }
                  }
                  .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR).borderRadius(BUBBLE_AVATAR / 2)
                  .backgroundColor('#E8F2EC').flexShrink(0)

                  Text(this.aiName.length > 0 ? this.aiName : '记忆伙伴')
                    .fontSize(11).fontColor('#8C8C8C')
                    // 昵称最长 36 字，单行只够十来个，长名字会被截成一串省略号；
                    // 这里给两行并把行距收紧，36 字基本能完整读完，气泡高度只多 15vp
                    .maxLines(2).lineHeight(15)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({
                      maxWidth: this.bubbleTextWidth() - BUBBLE_AVATAR - BUBBLE_AVATAR_GAP
                    })
                }
                .margin({ bottom: 6 })
                .accessibilityRole(AccessibilityRoleType.TEXT)
                .accessibilityLevel('no')

                // 引用块排在正文之前：先看「它在回哪一段」，再读这段回复
                if (this.quoteOf(msg) !== undefined) {
                  this.quoteBlock(msg)
                }

                MarkdownView({
                  content: msg.content,
                  fontSize: AppearanceService.bodySize(this.appearance),
                  fontFamily: AppearanceService.bodyFamily(this.appearance),
                  lineHeight: this.lineHeightValue(),
                  paragraphSpacing: this.paragraphSpacingValue(),
                  maxWidth: this.bubbleTextWidth(),
                  sourceUrls: this.sourceUrls(msg)
                })

                // 参考来源：角标 [1][2] 到底指向哪，答案必须摆在明面上。
                // 之前只有正文里一串点不动的方括号数字，用户既不知道它是什么、也没法核实。
                if (this.sourceList(msg.sources).length > 0) {
                  this.sourceBlock(msg)
                }
              }
              .alignItems(HorizontalAlign.Start)
              .padding({ left: BUBBLE_PAD_X, right: BUBBLE_PAD_X, top: 10, bottom: 12 })
              .constraintSize({ maxWidth: this.bubbleMaxWidth() })
              .backgroundColor('#FFFFFF')
              .borderRadius(18)
              /**
               * 朗读中的呼吸光：描边和投影在 1.4 秒里来回一次。
               *
               * 为什么用描边而不是放大气泡或加光晕：气泡在流式输出时高度一直在变，
               * 任何改变尺寸的效果都会跟着抖；描边画在边界上、不参与布局，最稳。
               *
               * 三版参数，前两版都不对：
               * v1 描边 1vp、8%↔24%、投影 6%↔15% —— 纸白底上等于没有，不盯着看看不出来。
               * v2 描边 2vp、30%↔75% 品牌深绿 —— 看得见了，但那是一条结实的深绿线，
               *    读起来像「气泡被框选中」，压住了正文。
               * v3（现在）拆开做：**线只负责勾一下边缘，光交给投影**。
               *    描边 1vp、22%↔52%（细到不构成「框」），
               *    投影换成更亮的绿 `#5FA97C`、半径 12↔22、透明度 10%↔30% ——
               *    亮度感来自晕开的投影，而不是深色描边的对比。
               *    再叠上右下角那簇碎屑（Sparks.ets），「在说话」由两个弱信号一起说清。
               */
              .border({
                width: this.isPlaying(msg) ? 1 : 0,
                color: this.isPlaying(msg)
                  ? (this.breath ? '#853E7153' : '#383E7153') : '#00000000'
              })
              .shadow({
                radius: this.isPlaying(msg) ? (this.breath ? 22 : 12) : 10,
                color: this.isPlaying(msg)
                  ? (this.breath ? '#4D5FA97C' : '#1A5FA97C') : '#0A000000',
                offsetX: 0, offsetY: 2
              })
              .animation({ duration: BREATH_MS, curve: Curve.EaseInOut })
              /**
               * 朗读时只在气泡边缘留一层呼吸光，不再放粒子碎屑。
               *
               * 12-12 用户明确去掉：右下角那簇小点在读长文时一直在动，眼睛会不断被拉过去，
               * 「正在说话」这个信息交给呼吸光已经够了。粒子只保留发送迸发与删除消散两处。
               */
              .accessibilityGroup(true)
              .accessibilityRole(AccessibilityRoleType.TEXT)
              .accessibilityLevel('yes')
              .accessibilityText((this.aiName.length > 0 ? this.aiName : '记忆伙伴') + '说：' + msg.content)
              .visibility(msg.role === 'assistant' ? Visibility.Visible : Visibility.None)

              // 我方气泡：同一套骨架（头部行 + 整宽正文），只换底色与文字色，
              // 靠颜色区分「谁说的」，不再靠左右站位 —— 左右站位会白白吃掉一列宽度。
              Column() {
                Row({ space: BUBBLE_AVATAR_GAP }) {
                  Stack() {
                    if (this.myAvatar.length > 0) {
                      Image(AvatarService.displayUri(this.myAvatar))
                        .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR)
                        .borderRadius(BUBBLE_AVATAR / 2).objectFit(ImageFit.Cover)
                    } else {
                      LineIcon({ name: 'person', color: '#3E7153', iconSize: 18, filled: true })
                    }
                  }
                  .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR).borderRadius(BUBBLE_AVATAR / 2)
                  .backgroundColor('#E8F2EC').flexShrink(0)

                  // 这里不能放 myName：myName 是「AI 对我的称呼」，可能是一长串中二名号，
                  // 当自己的标签又长又怪，直接写「我」
                  Text('我')
                    .fontSize(11).fontColor('#5F7A6B').maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({
                      maxWidth: this.bubbleTextWidth() - BUBBLE_AVATAR - BUBBLE_AVATAR_GAP
                    })
                }
                .margin({ bottom: 6 })
                .accessibilityRole(AccessibilityRoleType.TEXT)
                .accessibilityLevel('no')

                // 引用块排在最上面：这条消息是「接着那段话说的」，先交代引的是哪句
                if (this.quoteOf(msg) !== undefined) {
                  this.quoteBlock(msg)
                }

                // 附件在上、文字在下：图片本身就是主要内容，压在一行字下面会被忽略
                if (msg.attachments !== undefined && msg.attachments.length > 0) {
                  this.attachBlocks(msg.attachments)
                }

                if (msg.content.length > 0) {
                  Text(msg.content)
                    .fontSize(AppearanceService.bodySize(this.appearance))
                    .fontFamily(AppearanceService.bodyFamily(this.appearance))
                    .fontColor('#22332B')
                    .lineHeight(this.lineHeightValue())
                    .wordBreak(WordBreak.BREAK_WORD)
                    .constraintSize({ maxWidth: this.bubbleTextWidth() })
                }
              }
              .alignItems(HorizontalAlign.Start)
              .padding({ left: BUBBLE_PAD_X, right: BUBBLE_PAD_X, top: 10, bottom: 12 })
              .constraintSize({ maxWidth: this.bubbleMaxWidth() })
              .linearGradient({ angle: 135, colors: [['#CBE7D9', 0], ['#8FBFB0', 1]] })
              .borderRadius(18)
              .shadow({ radius: 10, color: '#0A000000', offsetX: 0, offsetY: 2 })
              .accessibilityGroup(true)
              .accessibilityRole(AccessibilityRoleType.TEXT)
              .accessibilityLevel('yes')
              .accessibilityText('我说：' + msg.content)
              .visibility(msg.role === 'user' ? Visibility.Visible : Visibility.None)

              // 朗读 / 复制 / 存便签：气泡下方一行，图标中心与气泡内文字左边缘对齐
              Row({ space: 2 }) {
                Row() {
                  if (this.playingKey === this.msgKey(msg)) {
                    this.playingWave()
                  } else {
                    LineIcon({ name: 'speaker', color: '#B3B3B3', iconSize: 16 })
                  }
                }
                .width(34).height(30).justifyContent(FlexAlign.Center)
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .accessibilityText(this.playingKey === this.msgKey(msg) ? '停止朗读' : '朗读这条回复')
                .onClick((): void => {
                  HapticService.tap();
                  this.toggleSpeak(this.msgKey(msg), msg.content);
                })

                Row() {
                  if (this.copiedKey === this.msgKey(msg)) {
                    // 复制成功：图标本身变成绿色对勾，1.6 秒后自动变回
                    LineIcon({ name: 'check', color: '#10B981', iconSize: 17 })
                  } else {
                    LineIcon({ name: 'copy', color: '#B3B3B3', iconSize: 15 })
                  }
                }
                .width(34).height(30).justifyContent(FlexAlign.Center)
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .accessibilityText(this.copiedKey === this.msgKey(msg) ? '已复制' : '复制这条回复')
                .onClick((): void => {
                  // 不再「点一下就默默复制纯文本」：两种格式摆出来让用户选
                  this.openCopyMenu(msg);
                })

                // 一键存便签：点了先弹确认框，确认后把这条回复写进便签
                Row() {
                  LineIcon({ name: 'bookmark', color: '#B3B3B3', iconSize: 15 })
                }
                .width(34).height(30).justifyContent(FlexAlign.Center)
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .accessibilityText('把这条回复存进便签')
                .onClick((): void => { this.openSaveNote(msg); })
              }
              .margin({ left: 6, top: 2 })
              .accessibilityLevel('no')
              .visibility(msg.role === 'assistant' && msg.content.length > 0
                ? Visibility.Visible : Visibility.None)
            }
            // 上下各 8vp：相邻气泡之间正好 16vp 间距
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ top: 8, bottom: 8 })
            // 只有「我说」的气泡做入场：AI 回复是从流式气泡原地变出来的，
            // 给正式气泡也加淡入的话，流式节点退场与正式节点入场会叠成一次重影闪烁。
            // 恢复中的那条例外：它由下面的 restoringKey 状态自己带淡入，再叠一层 transition 会拧。
            .transition(this.restoringKey === this.msgKey(msg)
              ? TransitionEffect.IDENTITY
              : (msg.role === 'user' ? Motion.rise() : TransitionEffect.IDENTITY))
            /**
             * 删除与恢复共用一套几何：透明 + 缩到 0.96。
             * 删是「缩一下再摘掉」，恢复是「从 0.96 长回来」，一进一出正好对称。
             * 时长分两种情况：删除 300ms（消散要时间，见 DELETE_FADE_MS），恢复 220ms。
             */
            .opacity(this.deletingKey === this.msgKey(msg) || this.restoringKey === this.msgKey(msg) ? 0 : 1)
            .scale({
              x: this.deletingKey === this.msgKey(msg) || this.restoringKey === this.msgKey(msg) ? 0.96 : 1,
              y: this.deletingKey === this.msgKey(msg) || this.restoringKey === this.msgKey(msg) ? 0.96 : 1
            })
            .animation({
              duration: this.deletingKey === this.msgKey(msg) ? DELETE_FADE_MS : Motion.BODY,
              curve: this.deletingKey === this.msgKey(msg) ? Curve.EaseOut : Curve.FastOutSlowIn
            })
            /**
             * 记下这一行的实际尺寸，给「删除消散」的粒子当发射范围（见 rowBoxes）。
             * 每次布局变化都会回调，写进普通 Map 不触发重绘，代价可以忽略。
             */
            .onAreaChange((oldArea: Area, newArea: Area): void => {
              this.rowBoxes.set(this.msgKey(msg),
                Number(newArea.width) + ',' + Number(newArea.height));
            })
            /**
             * 消散粒子不挂在这一层：这一列正在 opacity → 0，overlay 是它的子节点，
             * 会跟着一起透明掉（粒子刚吐出来就没了）。挂到外层 ListItem 上去，见下面。
             */
          }
          .gesture(LongPressGesture().onAction((): void => {
            // 传 msg 本体而不是 index：index 会被 ForEach 复用导致删错，见 pendingDeleteId 注释
            this.openMessageMenu(msg);
          }))
          /**
           * 消散粒子：铺在被删的这一整行上，气泡淡出的同时向四周散开。
           *
           * 三件事讲清楚：
           * 1) 是**兄弟节点**不是 overlay —— overlay 属于宿主节点的渲染子树，宿主的 opacity 会乘上去，
           *    粒子一吐出来就跟着透明，等于没有；
           * 2) 铺满整行而不是只盖气泡：行把上下 8vp 也包进来，粒子从这个范围里出生，
           *    边缘不会正好压在气泡描边上呈现出一条硬线；
           * 3) 只在 deletingKey 命中时挂，摘行时整棵子树一起消失，不留后台 emitter。
           */
          if (this.deletingKey === this.msgKey(msg)) {
            this.dissolveCloud()
          }
        }
        }, (msg: ChatMessage, index: number) => {
          // 用 id 做 key：内容变化才能触发重建；插入/删除时也不会错位复用旧节点
          const style: string = this.appearance.bodyFontSize + '_' + this.appearance.lineHeight + '_' +
            this.appearance.paragraphSpacing + '_' + this.appearance.bodyFont;
          return (msg.id !== undefined ? 'm' + msg.id : 't' + msg.createdAt + '_' + index) + '_' + style;
        })

        // 冷启骨架：库里还没读出来时先给三块占位，而不是先闪一遍空态再跳出消息
        if (!this.historyLoaded) {
          this.historySkeleton()
        }

        // 准备阶段骨架：发送后到第一个字回来之前，这里必须一直在动，否则用户以为没发出去
        if (this.isThinking && !this.isStreaming && this.prepStage.length > 0) {
          this.thinkingSkeleton()
        }

        // 空态不走列表：整块区域交给 photoStage() 放原图（见 build() 里的 if 分支）

        // 正在生成的回复：独立状态渲染，逐字增量能实时刷新（放进 ForEach 里会因为 key 不变而不刷新）
        if (this.isStreaming) {
          ListItem() {
            Column({ space: 2 }) {
              // 与正式消息同一套骨架：头部行 + 整宽正文，从「正在思考…」到说完宽度不跳变
              Column() {
                Row({ space: BUBBLE_AVATAR_GAP }) {
                  Stack() {
                    if (this.aiAvatar.length > 0) {
                      Image(AvatarService.displayUri(this.aiAvatar))
                        .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR)
                        .borderRadius(BUBBLE_AVATAR / 2).objectFit(ImageFit.Cover)
                    } else {
                      Text(this.aiInitial()).fontSize(13).fontWeight(FontWeight.Bold)
                        .fontColor('#3E7153').maxLines(1)
                    }
                  }
                  .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR).borderRadius(BUBBLE_AVATAR / 2)
                  .backgroundColor('#E8F2EC').flexShrink(0)

                  Text(this.aiName.length > 0 ? this.aiName : '记忆伙伴')
                    .fontSize(11).fontColor('#8C8C8C')
                    // 昵称最长 36 字，单行只够十来个，长名字会被截成一串省略号；
                    // 这里给两行并把行距收紧，36 字基本能完整读完，气泡高度只多 15vp
                    .maxLines(2).lineHeight(15)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({
                      maxWidth: this.bubbleTextWidth() - BUBBLE_AVATAR - BUBBLE_AVATAR_GAP
                    })
                }
                .margin({ bottom: 6 })
                .accessibilityRole(AccessibilityRoleType.TEXT)
                .accessibilityLevel('no')

                if (this.streamText.length > 0) {
                  MarkdownView({
                    content: this.streamText,
                    fontSize: AppearanceService.bodySize(this.appearance),
                    fontFamily: AppearanceService.bodyFamily(this.appearance),
                    lineHeight: this.lineHeightValue(),
                    paragraphSpacing: this.paragraphSpacingValue(),
                    maxWidth: this.bubbleTextWidth(),
                    // 流式中：末尾挂闪烁光标，让「还在输出」这件事一眼可见
                    streaming: true
                  })
                } else {
                  Text('正在思考…')
                    .fontSize(AppearanceService.bodySize(this.appearance)).fontColor('#B3B3B3')
                    .lineHeight(this.lineHeightValue())
                }
              }
              .alignItems(HorizontalAlign.Start)
              .padding({ left: BUBBLE_PAD_X, right: BUBBLE_PAD_X, top: 10, bottom: 12 })
              .constraintSize({ maxWidth: this.bubbleMaxWidth() })
              .backgroundColor('#FFFFFF')
              .borderRadius(18)
              .shadow({ radius: 10, color: '#0A000000', offsetX: 0, offsetY: 2 })
              .accessibilityGroup(true)
              .accessibilityRole(AccessibilityRoleType.TEXT)
              .accessibilityLevel('yes')
              .accessibilityText((this.aiName.length > 0 ? this.aiName : '记忆伙伴') + '说：' +
                (this.streamText.length > 0 ? this.streamText : '正在思考'))
            }
            .width('100%').alignItems(HorizontalAlign.Start).padding({ top: 8, bottom: 8 })
            // 只做入场：生成完这段节点会被正式消息原地替换，给它加退场动画反而会拖慢 220ms
            .transition(Motion.rise())
          }
        }
      }
      .width('100%').layoutWeight(1)
      .accessibilityRole(AccessibilityRoleType.LIST)
      .padding({ left: BUBBLE_MARGIN, right: BUBBLE_MARGIN, top: 6, bottom: 8 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      /**
       * 果冻形变：只改列表自身的纵向比例，不碰任何一行的排版。
       *
       * scaleY 拉伸时宽度不变，所以气泡不会横向抖；配合 Spring 的内容回弹，
       * 拉到头的手感就是「拉得动、但越拉越沉、松手弹回去」。
       * 横向同时反向收一点点（1 − jelly × 0.4），形变才有体积感，纯纵向拉伸看着像拉伸图片。
       */
      .scale({ x: 1 - this.jelly * 0.4, y: 1 + this.jelly })
      /**
       * 跟随的「可打断」：手指一按上列表就先停掉自动滚动（不做任何抢方向的事），
       * 手指往下拖（看更早的消息）就把 autoFollow 关掉；松手时若已经贴底则恢复跟随。
       * 只在手势里判断，不用 onScrollFrameBegin —— 程序化 scrollTo 也会触发那一类回调，
       * 会被自己的滚动误判成「用户在看历史」，跟随即刻失效。
       */
      .onTouch((event: TouchEvent): void => {
        if (event.type === TouchType.Down) {
          this.userHolding = true;
          this.touchStartY = event.touches.length > 0 ? event.touches[0].y : 0;
          this.lastTouchY = this.touchStartY;
        } else if (event.type === TouchType.Move) {
          if (event.touches.length > 0 &&
            event.touches[0].y - this.touchStartY > SCROLL_INTENT_DP) {
            this.autoFollow = false; // 手指下移 = 内容下沉 = 往回看历史
          }
          // 越界段累积形变：手指每多拉 1vp，列表按 JELLY_GAIN 长一点，到 JELLY_MAX 封顶
          if (event.touches.length > 0) {
            const y: number = event.touches[0].y;
            const dy: number = y - this.lastTouchY;
            this.lastTouchY = y;
            // 手指下移（dy>0）且已在最顶 = 越界；手指上移（dy<0）且已在最底 = 越界
            if (this.overScrolled(dy)) {
              this.jelly = Math.min(JELLY_MAX, this.jelly + Math.abs(dy) * JELLY_GAIN);
            } else if (this.jelly > 0) {
              // 手指往回走：形变跟着退，不等松手才收 —— 拖回去就该立刻变短
              this.jelly = Math.max(0, this.jelly - Math.abs(dy) * JELLY_GAIN);
            }
          }
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.userHolding = false;
          this.releaseJelly();
          if (this.atBottom()) {
            this.autoFollow = true; // 滑回底部：恢复跟随
          }
        }
      })
      .onScrollStop((): void => {
        this.releaseJelly();
        if (this.atBottom()) {
          this.autoFollow = true;
        }
      })
      .onReachEnd((): void => {
        this.autoFollow = true;
      })
      // 接手照片那块：晚 60ms 从下方升起，照片退到一半时它才露头。
      // 只有「确实有消息」才播这一下 —— 冷启动第一次构建若也播，屏幕会先空升一下再落定。
      .transition(this.messages.length > 0 ? Motion.takeover() : TransitionEffect.IDENTITY)
      }

      // 附件暂存条：选完先挂在这里，用户确认后再随消息一起发出
      if (this.pendingAttachments.length > 0) {
        this.attachStrip()
      }

      /**
       * 快捷胶囊与录音面板**共占同一格，面板直接盖在胶囊上**。
       *
       * 之前两者是 Column 里的兄弟节点：面板插在胶囊和输入框之间，一出声就把整排胶囊
       * 顶上去 60 多 vp（装机截图里的突兀跳动）。
       * 现在用 Stack + 底对齐：胶囊始终保持在这一格的下沿（紧贴输入框，位置不动），
       * 面板也从下沿往上长 —— 于是它只**盖住**胶囊，不会把胶囊推开。
       *
       * 高度取两者的较大值而不是固定 34：面板比一行胶囊高，写死 34 会把面板压扁裁剪。
       * 多出来的高度由上方列表让位（列表是 layoutWeight(1)），输入框本身纹丝不动。
       */
      Stack({ alignContent: Alignment.Bottom }) {
        if (this.inputText.length === 0 && !this.isThinking && !this.isStreaming &&
          this.quickPrompts.length > 0) {
          this.quickChips()
        }
        // 录音反馈：浮在输入区上方，不被按住话筒的手指挡住
        if (this.isListening) {
          this.recordingPanel()
        }
      }
      .width('100%')
      .height(this.isListening ? RECORD_PANEL_H : (this.chipRowVisible() ? CHIP_ROW_H : 0))

      // 输入区：浅灰胶囊 + 主题色纯图标（去掉高亮底色），保持 44vp 热区
      // 外面这层只负责页面边距；灰底圆角容器要在引用条出现时一起长高，
      // 所以真正的「胶囊」是里面那层 Column（引用条 + 输入行共用一个底）。
      Column() {
        Column({ space: 0 }) {
          // 引用回复：贴着输入行上方一条，和 QQ 里那条一个位置与形态
          if (this.quote !== undefined) {
            this.quoteBar()
          }
          Row({ space: 4 }) {
          // 按住说话：按下开始识别，松手结束（不点一下开、再点一下关）。
          // 恢复成输入区最左一格 —— 长按话筒是已经形成肌肉记忆的动作。
          Stack() {
            // 圆环放在这里会被按住的手指整片挡住（实测），所以录音反馈统一挪到输入框上方的面板里，
            // 这里只留主题绿按压态告诉用户「正在录」——与录音面板声波同一支色，不再用砖红
            LineIcon({ name: 'mic', color: this.isListening ? '#10B981' : '#8C8C8C', iconSize: 22 })
          }
          .width(40).height(44).borderRadius(22)
          .backgroundColor(this.isListening ? '#E8F2EC' : Color.Transparent)
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText('按住说话')
          .accessibilityDescription('按住开始录音，松手结束，识别结果会填进输入框')
          .accessibilityLevel('yes')
          .onTouch((event: TouchEvent): void => {
            if (event.type === TouchType.Down) {
              this.startHoldVoice();
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              // 松手也是一次明确的动作（录音结束）：震一下，闭着眼也知道已经停了
              if (this.isListening) {
                HapticService.tap();
              }
              this.finishHoldVoice();
            }
          })

          // + 号：附件入口，紧跟在话筒右侧。
          // 压缩/解析附件时这里换成进度圈，避免用户以为点了没反应又点一次。
          Row() {
            if (this.attaching) {
              LoadingProgress().width(18).height(18).color('#3E7153')
            } else {
              LineIcon({ name: 'plus', color: '#8C8C8C', iconSize: 20 })
            }
          }
          .width(40).height(44).borderRadius(22)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.showAttachSheet ? '#E4EAE6' : Color.Transparent)
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText('添加附件')
          .accessibilityDescription('可以发送图片、拍照或文件')
          .onClick((): void => { HapticService.tap(); this.showAttachSheet = !this.showAttachSheet; })

          // 输入框叠一层「起飞文字」：点击发送后输入框立刻清空，
          // 文字由这份副本向右收缩淡出，看起来就是被吸进了发送按钮
          Stack({ alignContent: Alignment.Start }) {
            TextInput({ text: this.inputText, placeholder: '说点什么…' })
              .width('100%').height(44).fontSize(15).fontColor('#333333')
              .placeholderColor('#B3B3B3')
              .backgroundColor('#F0F0F0').borderRadius(22).border({ width: 0 })
              .padding({ left: 10, right: 8 })
              .accessibilityRole(AccessibilityRoleType.TEXT_INPUT)
              .accessibilityText('消息输入框')
              .accessibilityDescription('输入内容后点发送')
              .onChange((value: string) => { this.inputText = value; })
              .onSubmit(() => { this.flyAndSend(); })

            if (this.flyText.length > 0) {
              Text(this.flyText)
                .fontSize(15).fontColor('#333333')
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                .padding({ left: 10, right: 8 })
                .constraintSize({ maxWidth: '100%' })
                // 向右平移 + 收缩 + 淡出：三者同进度，才是一条连贯的「被吸走」
                .translate({ x: this.flyProgress * 90 })
                .scale({ x: 1 - this.flyProgress * 0.7, y: 1 - this.flyProgress * 0.7 })
                .opacity(1 - this.flyProgress)
                .accessibilityLevel('no')
            }

            /**
             * 发送迸发：铺满输入框这一格，粒子从底部往上抛。
             *
             * 放在输入框的 Stack 里（这一格正好是输入框的宽高）：粒子的发射原点就是
             * 「输入框内部」，不是屏幕坐标，改布局时不用跟着改数值。
             * hitTest 设成 None —— 否则这一层会把点击吃掉，输入框点不进去选光标。
             */
            if (this.sendBurst) {
              this.sendBurstLayer()
            }
          }
          .layoutWeight(1).height(44)

          if (this.isThinking) {
            Row() {
              LineIcon({ name: 'stop', color: '#C0584A', iconSize: 16, filled: true })
            }
            .width(44).height(44).borderRadius(22)
            .justifyContent(FlexAlign.Center)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText('停止生成')
            .onClick((): void => { HapticService.tap(); this.stopGeneration(); })
          } else {
            Row() {
              LineIcon({ name: 'send', color: this.hasInput() ? '#10B981' : '#3E7153', iconSize: 20 })
            }
            .width(44).height(44).borderRadius(22)
            .justifyContent(FlexAlign.Center)
            // 有字可发时轻微上浮并放大一点：一眼能看出「现在按下去会发出去」；
            // 文字飞过来的那 240ms 再往上顶一截 —— 按钮先「接住」再回弹
            .translate({
              y: (this.hasInput() ? -3 : 0) - (this.flyProgress > 0
                ? Math.sin(this.flyProgress * Math.PI) * 7 : 0)
            })
            .scale({
              x: (this.hasInput() ? 1.08 : 1) + (this.flyProgress > 0
                ? Math.sin(this.flyProgress * Math.PI) * 0.22 : 0),
              y: (this.hasInput() ? 1.08 : 1) + (this.flyProgress > 0
                ? Math.sin(this.flyProgress * Math.PI) * 0.22 : 0)
            })
            .animation({ duration: 220, curve: Curve.EaseOut })
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText('发送')
            .onClick((): void => { this.flyAndSend(); })
          }
        }
        .width('100%').height(52).padding({ left: 6, right: 6 })
        .accessibilityLevel('no')
      }
      // 竖向也不留内边距：胶囊的上下沿与原来完全一致（52 高），
      // 引用条出现时才整体往上长，输入行自己一像素都不动
      .width('100%')
      .backgroundColor('#F0F0F0').borderRadius(24)
      .accessibilityLevel('no')
      }
      .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 20 })
      .accessibilityLevel('no')
    }
    .width('100%').height('100%')
    // 气泡宽度按「整页宽度 − 左右各 16」算，和底部输入胶囊完全同宽。
    // 这里必须量根容器（全宽）：List 自己带 16 的左右 padding，量它会返回内容宽，
    // 再减一次 32 就变成了「输入框 100%、气泡 91%」，这曾是气泡看着偏窄的根因。
    .onAreaChange((oldArea: Area, newArea: Area): void => {
      this.listWidth = Number(newArea.width);
    })
    // 底部安全区：Tab 栏 68vp + 栏下边距 18vp + Home Indicator 与 12vp 呼吸间距
    .padding({ bottom: 104 })
    .backgroundColor('#F5F6F8')

      /**
       * 胶囊编辑：整页覆盖（和便签编辑页同一层）。
       *
       * 不用 bindSheet：本组件已经挂了一个 + 菜单的 sheet，同一节点叠第二个会互相冲突。
       * 改动由 ChipEditor 直接落库 + 广播，点「完成」只是关这一层。
       */
      if (this.chipEditing) {
        Column() {
          Row() {
            Text('管理快捷胶囊').fontSize(16).fontWeight(FontWeight.Medium).fontColor('#1A1A1A')
            Blank()
            Row() {
              Text('完成').fontSize(14).fontColor('#059669')
            }
            .height(44).padding({ left: 10, right: 2 })
            .justifyContent(FlexAlign.Center)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText('完成编辑')
            .onClick((): void => {
              HapticService.confirm();
              this.chipEditing = false;
            })
          }
          .width('100%').alignItems(VerticalAlign.Center)
          .padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 8 })

          ChipEditor({
            onDone: (): void => {
              this.chipEditing = false;
            }
          })
            .width('100%').layoutWeight(1)
        }
        .width('100%').height('100%')
        // 底部要让出 Tab 栏：这层是 ChatView 内部的覆盖层，Tab 栏由父页面画在它上面，
        // 不让的话「完成」按钮正好躺在悬浮 Tab 胶囊底下（真机上几乎点不到）。
        // 104 与主内容区 `.padding({ bottom: 104 })` 同源，改一处要同步另一处。
        .padding({ bottom: 104 })
        .backgroundColor('#F5F7F6')
        .transition(Motion.rise())
      }
    }
    .width('100%').height('100%')
    .bindSheet($$this.showAttachSheet, this.attachSheet(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: false,
      // 系统自带的 × 会压在「语音」图标上，关掉用底部「取消」
      showClose: false,
      backgroundColor: '#FFFFFF',
      onDisappear: (): void => { this.showAttachSheet = false; }
    })
  }
}
