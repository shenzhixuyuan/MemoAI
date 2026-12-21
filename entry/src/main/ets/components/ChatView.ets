import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { ChatMessage, MemoryItem, Provider } from '../model/MemoryModel';
import { ChatDao } from '../data/ChatDao';
import { CHAT_LOCAL_MARK } from '../data/MemoryDb';
import { ProviderDao } from '../data/ProviderDao';
import {
  MemoryService, MemoryCommandKind, ContextBuildResult, MemoryCommandResult
} from '../service/MemoryService';
import { LlmService, StreamController, ChatHistoryItem } from '../service/LlmService';
import { SpeechService } from '../service/SpeechService';
import { AppearanceConfig, AppearanceService, TITLE_PAGE } from '../service/AppearanceService';
import { AvatarService } from '../service/AvatarService';
import { ChatContextService } from '../service/ChatContextService';
import { LineIcon } from './LineIcon';
import { MarkdownView } from './MarkdownView';
import { AppDialog } from './AppDialog';
import { Logger } from '../common/Logger';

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
/** 文字宽度兜底：粗体字比常规字宽一点点，留 2vp 防止半个字探出气泡（留太多气泡会明显比输入框窄） */
const TEXT_SLACK: number = 2;

/** 对话页：文字优先输入 -> 带记忆上下文的大模型 -> 文字回复 -> 用户按需点播放 */
@Component
export struct ChatView {
  @State messages: ChatMessage[] = [];
  @State inputText: string = '';
  @State status: string = '文字聊天优先：「记住…」直写记忆，「查看记忆」列出记忆；命令说明见「我的」';
  @State isListening: boolean = false;
  @State isThinking: boolean = false;
  @State showMemoryBar: boolean = false;
  @State lastMemories: MemoryItem[] = [];
  /**
   * 正在朗读的那条消息，用「消息 key」而不是列表下标。
   * 下标在删消息 / 流式回复落库后会整体错位，导致高亮跑到别的气泡上（和长按删错同一个根因）。
   */
  @State playingKey: number = -1;
  /**
   * 正在生成的那条回复单独用状态变量承载，不放进 ForEach 列表。
   * 原因：ForEach 只在 key 变化时重建条目，把「先空后长文」的气泡放进列表里，
   * 内容变了 key 没变，气泡就会永远空白 —— 这就是"只显示一个小圆圈"的根因。
   */
  @State streamText: string = '';
  @State isStreaming: boolean = false;
  /** 外观设置：字号/行距/段间距/宽度/字体，切换后立即生效 */
  @State appearance: AppearanceConfig = {
    displayMode: 'system', interfaceFont: '', listView: 'card', immersiveStatus: false,
    bodyFont: '', bodyFontSize: 17, lineHeight: 1.6, paragraphSpacing: 10, bodyWidth: 75
  };
  @StorageLink(AppearanceService.VERSION_KEY) @Watch('reloadAppearance') appearanceVersion: number = 0;
  @StorageLink(AvatarService.VERSION_KEY) @Watch('reloadAvatars') avatarVersion: number = 0;
  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 整库被恢复（本机或 WebDAV）后自增：内存里的消息列表必须整表重读 */
  @StorageLink('dataRestored') @Watch('onDataRestored') dataRestored: number = 0;
  @State myAvatar: string = '';
  @State aiAvatar: string = '';
  /** AI 昵称：标题栏居中显示，可在「头像设置」里改（默认「记忆伙伴」） */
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
        this.history.push({ role: m.role, content: m.content } as ChatHistoryItem);
        continue;
      }
      if (skipLocalReply) {
        skipLocalReply = false;
        continue;
      }
      this.history.push({ role: m.role, content: m.content } as ChatHistoryItem);
    }
  }

  private chatDao: ChatDao = new ChatDao();
  private providerDao: ProviderDao = new ProviderDao();
  private memoryService: MemoryService = new MemoryService();
  private llm: LlmService = new LlmService();
  private speech: SpeechService = new SpeechService();
  private scroller: Scroller = new Scroller();
  private history: ChatHistoryItem[] = [];
  private streamController: StreamController | undefined = undefined;
  /** 轮次序号：用来丢弃上一轮迟到的回调，避免把新一轮的气泡覆盖掉 */
  private turnSeq: number = 0;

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
      if (state.length === 0 && this.playingKey >= 0) {
        this.playingKey = -1; // 播报结束
      }
    };
    // 音色未下载 / 播报报错：用 Toast 告知，并恢复喇叭状态
    this.speech.onNotice = (text: string): void => {
      this.playingKey = -1;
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

  /**
   * 恢复备份后整库被替换：重读消息、按新边界重建 history。
   * 不处理的话，界面上还挂着恢复前的对话，用户接着发消息会把旧上下文带回模型 ——
   * 数据库里已经没有这些消息了，模型却还能"看见"，等于恢复没生效。
   */
  onDataRestored(): void {
    if (this.isThinking || this.isStreaming) {
      return; // 正在生成时不动，避免把流式气泡冲掉
    }
    this.chatDao.listRecent(40).then((list: ChatMessage[]): void => {
      this.messages = list;
      ChatContextService.startAt().then((since: number): void => {
        this.contextStart = since;
        this.rebuildHistory();
        this.lastMemories = [];
        this.showMemoryBar = false;
        this.isStreaming = false;
        this.streamText = '';
      });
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
    // 先判一次命令：命令消息只留在界面上做记录，不进 history —— 它的内容会以记忆的形式注进
    // system prompt，两边都发就是重复注入（详细原因见 rebuildHistory 的注释）。
    const command: MemoryCommandResult = this.memoryService.parseCommand(content);
    const isLocal: boolean = command.kind !== MemoryCommandKind.NONE;
    const userMsg: ChatMessage = {
      role: 'user', content: content, usedMemoryIds: isLocal ? CHAT_LOCAL_MARK : '',
      createdAt: Date.now()
    };
    const userId: number = await this.chatDao.insert(userMsg);
    userMsg.id = userId;
    Logger.info(TAG, '轮次 ' + turn + ' 用户消息入库 id=' + userId + (isLocal ? '（本地命令，不进上下文）' : ''));
    this.messages.push(userMsg);
    if (!isLocal) {
      this.history.push({ role: 'user', content: content } as ChatHistoryItem);
    }

    this.isThinking = true;
    this.status = '正在思考…';
    let finalText: string = '';
    try {
      // 1) 自然记忆命令：本地处理，不走大模型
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
            ? '已写入记忆，可到「我的 → 我的记忆」查看或删除' : '';
        } else if (command.kind === MemoryCommandKind.LIST) {
          localReply = await this.memoryService.listFactsText();
          this.status = '';
        } else {
          localReply = '已开启新话题：接下来的对话不会带上之前的聊天内容，已经记住的事仍然保留。';
          this.status = '新上下文已开始，记忆保留';
        }
        // 回执同样打上本地标记且不进 history：它只是「已记住：…」这类提示语，
        // 拼进上下文等于把记忆内容再说一遍。
        const localMsg: ChatMessage = {
          role: 'assistant', content: localReply, usedMemoryIds: CHAT_LOCAL_MARK, createdAt: Date.now()
        };
        localMsg.id = await this.chatDao.insert(localMsg);
        this.messages.push(localMsg);
        this.messages = this.messages.slice();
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
        this.streamController = this.llm.chatStream(
          content,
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
            this.streamText = this.streamText + delta;
            this.scroller.scrollTo({ xOffset: 0, yOffset: 99999, animation: false });
          },
          (full: string): void => { resolve(full); },
          (error: string): void => { resolve('[生成失败] ' + error); },
          (): void => {
            if (turn !== this.turnSeq) {
              resolve('');
              return;
            }
            resolve(this.streamText);
          },
          memorySection
        );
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
    } catch (e) {
      this.isStreaming = false;
      this.status = '出错了：' + (e as Error).message;
      this.getUIContext().getPromptAction().showToast({ message: '出错了：' + (e as Error).message, duration: 2000 });
    } finally {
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
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({
        message: '复制失败：' + (e as Error).message, duration: 1800
      });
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
      this.speech.stopSpeak();
      this.playingKey = -1;
      this.status = '';
      return;
    }
    this.playingKey = key;
    this.status = '正在播报…（再点一次可停止）';
    Logger.info(TAG, '开始播报 key=' + key);
    try {
      // 注意：speak() 立即返回（真正的播放靠引擎回调），这里绝不能随即把 playingKey 清掉，
      // 否则喇叭根本来不及变绿。结束态由 SpeechService.onState('') 统一回收（见 aboutToAppear）。
      await this.speech.speak(text);
    } catch (e) {
      this.status = '播报失败：' + (e as Error).message;
      Logger.warn(TAG, '播报失败：' + (e as Error).message);
      this.playingKey = -1;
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
    } catch (e) {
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

  /** 统一浅色确认弹窗（白卡 / 18vp 圆角 / 0.4 遮罩），不再用系统深色 AlertDialog */
  private deleteDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '删除这条消息',
      message: '只删除这一条对话，不影响记忆和其他消息',
      confirmText: '删除',
      danger: true,
      onConfirm: (): void => { this.deletePendingMessage(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  private clearDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '清空对话记录',
      message: '只清空聊天记录，不删除记忆和便签，确认清空吗？',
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

  /** 长按单条消息：记下它的身份（id / createdAt），确认后删的才是这一条 */
  private confirmDeleteMessage(msg: ChatMessage): void {
    this.pendingDeleteId = msg.id !== undefined ? msg.id : 0;
    this.pendingDeleteAt = msg.createdAt;
    this.deleteDialog.open();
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
   */
  private async deletePendingMessage(): Promise<void> {
    const index: number = this.indexOfMessage(this.pendingDeleteId, this.pendingDeleteAt);
    if (index < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '这条消息已经不在了', duration: 1400 });
      return;
    }
    const msg: ChatMessage = this.messages[index];
    if (msg.id !== undefined && msg.id > 0) {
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
  @Builder
  emptyTip(icon: string, title: string, sub: string, action: string) {
    Row({ space: 10 }) {
      Row() {
        // 统一用线性图标：实心 SVG 在这台机器上 colorFilter 不生效，会渲染成黑块
        LineIcon({ name: icon, color: '#059669', iconSize: 16, filled: false })
      }
      .width(30).height(30).borderRadius(9)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#ECFDF5')
      .flexShrink(0)
      .accessibilityLevel('no')

      Column({ space: 1 }) {
        Text(title).fontSize(13).fontWeight(FontWeight.Medium).fontColor('#232323')
          .lineHeight(18).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(sub).fontSize(11).fontColor('#8C8C8C')
          .lineHeight(16).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)
      .accessibilityLevel('no')

      if (action.length > 0) {
        Text(action).fontSize(11)
          .fontColor(action === '已配置' ? '#8C8C8C' : '#059669')
          .padding({ left: 9, right: 9, top: 3, bottom: 3 })
          .backgroundColor(action === '已配置' ? '#F2F4F3' : '#ECFDF5')
          .borderRadius(9)
          .flexShrink(0)
          .accessibilityLevel('no')
      }
    }
    .width('100%').padding({ left: 12, right: 12, top: 9, bottom: 9 })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityLevel('yes')
    .accessibilityText(title + '，' + sub + (action.length > 0 ? '，点击' + action : ''))
    .onClick((): void => {
      if (action === '去配置') {
        this.goConfigure();
      }
    })
  }

  build() {
    Column() {
      // 顶部栏：标题居中加粗，两侧等宽占位保证真正居中；底部 0.5vp 极细分割线
      Row() {
        // 左侧占位与右侧「清空」等宽，保证标题真正居中；清空按钮放到最右，和我方头像同列
        Row().width(44).height(44)

        Text(this.aiName.length > 0 ? this.aiName : '记忆伙伴')
          // 一级页面大标题：与「便签」「设置」同一基准，跟随外观里的正文字号实时缩放
          .fontSize(AppearanceService.titleSize(this.appearance, TITLE_PAGE))
          // 字重/颜色与「便签」「设置」两页大标题严格一致：同字号下 Bold 会显得比 Medium 更大更压，
          // 三处都取 Medium + #1A1A1A，视觉上才是同一个层级。
          .fontWeight(FontWeight.Medium).letterSpacing(0.6).fontColor('#1A1A1A')
          .fontFamily(this.interfaceFont.length > 0 ? this.interfaceFont : 'HarmonyOS Sans SC')
          // 占满中间剩余宽度并居中：两侧 44 占位等宽保证视觉居中。
          // 不能再用 Blank 夹住 + 百分比 maxWidth —— 百分比按扣除两侧固定位后的宽度算，
          // 22fp 下「~ 爱聊天的兔兔 ~」会被截成「~ 爱聊天的兔…」，末尾的 ~ 丢掉。
          .layoutWeight(1).textAlign(TextAlign.Center)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })

        Row() {
          Text('清空').fontSize(12).fontColor('#8C8C8C')
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('清空对话')
        .onClick((): void => { this.confirmClearChat(); })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8 + this.headerTop, bottom: 8 })
      .border({ width: { bottom: 0.5 }, color: '#E5E5E5' })
      .accessibilityLevel('no')

      // 消息列表：左右各留 16vp —— 长消息最宽就撑到这里，两侧各留一道呼吸白，不顶屏幕边
      List({ scroller: this.scroller }) {
        ForEach(this.messages, (msg: ChatMessage, index: number) => {
          ListItem() {
            // 用 visibility 而不是 if 切换两个气泡：ArkUI 的 if 分支在某些嵌套结构下
            // 只保留最后一个子节点，会把头像/时间吞掉；visibility 不会改结构。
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
                      Text(this.aiInitial()).fontSize(10).fontWeight(FontWeight.Bold)
                        .fontColor('#3E7153').maxLines(1)
                    }
                  }
                  .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR).borderRadius(BUBBLE_AVATAR / 2)
                  .backgroundColor('#E8F2EC').flexShrink(0)

                  Text(this.aiName.length > 0 ? this.aiName : '记忆伙伴')
                    .fontSize(11).fontColor('#8C8C8C').maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({
                      maxWidth: this.bubbleTextWidth() - BUBBLE_AVATAR - BUBBLE_AVATAR_GAP
                    })
                }
                .margin({ bottom: 6 })
                .accessibilityRole(AccessibilityRoleType.TEXT)
                .accessibilityLevel('no')

                MarkdownView({
                  content: msg.content,
                  fontSize: AppearanceService.bodySize(this.appearance),
                  fontFamily: AppearanceService.bodyFamily(this.appearance),
                  lineHeight: this.lineHeightValue(),
                  paragraphSpacing: this.paragraphSpacingValue(),
                  maxWidth: this.bubbleTextWidth()
                })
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
                      LineIcon({ name: 'person', color: '#3E7153', iconSize: 14, filled: true })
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

                Text(msg.content)
                  .fontSize(AppearanceService.bodySize(this.appearance))
                  .fontFamily(AppearanceService.bodyFamily(this.appearance))
                  .fontColor('#22332B')
                  .lineHeight(this.lineHeightValue())
                  .wordBreak(WordBreak.BREAK_WORD)
                  .constraintSize({ maxWidth: this.bubbleTextWidth() })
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

              // 朗读 / 复制：气泡下方一行，图标中心与气泡内文字左边缘对齐
              Row({ space: 2 }) {
                Row() {
                  LineIcon({
                    name: 'speaker',
                    color: this.playingKey === this.msgKey(msg) ? '#3E7153' : '#B3B3B3',
                    iconSize: 16
                  })
                }
                .width(34).height(30).justifyContent(FlexAlign.Center)
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .accessibilityText(this.playingKey === this.msgKey(msg) ? '停止朗读' : '朗读这条回复')
                .onClick((): void => { this.toggleSpeak(this.msgKey(msg), msg.content); })

                Row() {
                  LineIcon({ name: 'copy', color: '#B3B3B3', iconSize: 15 })
                }
                .width(34).height(30).justifyContent(FlexAlign.Center)
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .accessibilityText('复制这条回复')
                .onClick((): void => { this.copyMessage(msg.content); })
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
          }
          .gesture(LongPressGesture().onAction((): void => {
            // 传 msg 本体而不是 index：index 会被 ForEach 复用导致删错，见 confirmDeleteMessage 注释
            this.confirmDeleteMessage(msg);
          }))
        }, (msg: ChatMessage, index: number) => {
          // 用 id 做 key：内容变化才能触发重建；插入/删除时也不会错位复用旧节点
          const style: string = this.appearance.bodyFontSize + '_' + this.appearance.lineHeight + '_' +
            this.appearance.paragraphSpacing + '_' + this.appearance.bodyFont;
          return (msg.id !== undefined ? 'm' + msg.id : 't' + msg.createdAt + '_' + index) + '_' + style;
        })

        // 空态：不是一句干巴巴的「聊点什么」，而是把「怎么开始」直接摆出来
        if (this.messages.length === 0 && !this.isStreaming && this.historyLoaded) {
          ListItem() {
            Column({ space: 0 }) {
              Stack() {
                if (this.aiAvatar.length > 0) {
                  Image(AvatarService.displayUri(this.aiAvatar))
                    .width(52).height(52).borderRadius(26).objectFit(ImageFit.Cover)
                } else {
                  Text(this.aiInitial())
                    .fontSize(19).fontWeight(FontWeight.Medium).fontColor('#3E7153')
                }
              }
              .width(56).height(56).borderRadius(28).backgroundColor('#E8F2EC')
              .margin({ bottom: 12 })
              .accessibilityLevel('no')

              Text('和「' + this.aiName + '」聊点什么')
                .fontSize(16).fontColor('#232323').fontWeight(FontWeight.Medium)
              Text('说过的会记住，下次不用重复')
                .fontSize(12).fontColor('#8C8C8C').margin({ top: 4 })

              Column({ space: 2 }) {
                this.emptyTip('link', '配好 API Key 就能开始', '「我的 → 服务商管理」填 Key',
                  this.llmReady ? '已配置' : '去配置')
                this.emptyTip('mic', '长按话筒说话，松手结束', '也可以直接打字，点右侧发送', '')
                this.emptyTip('note', '性格和偏好写进记忆', '说「记住…」，便签也能「喂给AI」', '')
              }
              .width('100%').padding({ top: 8, bottom: 8 })
              .backgroundColor('#FFFFFF').borderRadius(16)
              .shadow({ radius: 14, color: '#0A000000', offsetY: 4 })
              .margin({ top: 20 })

              Text('对话、记忆与便签只存本机')
                .fontSize(11).fontColor('#B3B3B3').margin({ top: 14 })
            }
            .width('100%').padding({ top: 64, left: 24, right: 24 })
            .alignItems(HorizontalAlign.Center)
          }
        }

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
                      Text(this.aiInitial()).fontSize(10).fontWeight(FontWeight.Bold)
                        .fontColor('#3E7153').maxLines(1)
                    }
                  }
                  .width(BUBBLE_AVATAR).height(BUBBLE_AVATAR).borderRadius(BUBBLE_AVATAR / 2)
                  .backgroundColor('#E8F2EC').flexShrink(0)

                  Text(this.aiName.length > 0 ? this.aiName : '记忆伙伴')
                    .fontSize(11).fontColor('#8C8C8C').maxLines(1)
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
                    maxWidth: this.bubbleTextWidth()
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
          }
        }
      }
      .width('100%').layoutWeight(1)
      .accessibilityRole(AccessibilityRoleType.LIST)
      .padding({ left: BUBBLE_MARGIN, right: BUBBLE_MARGIN, top: 6, bottom: 8 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      // 输入区：浅灰胶囊 + 主题色纯图标（去掉高亮底色），保持 44vp 热区
      Row() {
        Row({ space: 4 }) {
          // 按住说话：按下开始识别，松手结束（不再点一下开、再点一下关）
          Stack() {
            LineIcon({ name: 'mic', color: this.isListening ? '#C0584A' : '#8C8C8C', iconSize: 22 })
          }
          .width(44).height(44)
          .backgroundColor(this.isListening ? '#FBE9E5' : Color.Transparent)
          .borderRadius(22)
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText('按住说话')
          .accessibilityDescription('按住开始录音，松手结束并发送')
          .accessibilityLevel('yes')
          .onTouch((event: TouchEvent): void => {
            if (event.type === TouchType.Down) {
              this.startHoldVoice();
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.finishHoldVoice();
            }
          })

          TextInput({ text: this.inputText, placeholder: '说点什么…' })
            .layoutWeight(1).height(44).fontSize(15).fontColor('#333333')
            .placeholderColor('#B3B3B3')
            .backgroundColor('#F0F0F0').borderRadius(22).border({ width: 0 })
            .padding({ left: 10, right: 8 })
            .accessibilityRole(AccessibilityRoleType.TEXT_INPUT)
            .accessibilityText('消息输入框')
            .accessibilityDescription('输入内容后点发送')
            .onChange((value: string) => { this.inputText = value; })
            .onSubmit(() => { this.send(this.inputText); })

          if (this.isThinking) {
            Row() {
              LineIcon({ name: 'stop', color: '#C0584A', iconSize: 16, filled: true })
            }
            .width(44).height(44).borderRadius(22)
            .justifyContent(FlexAlign.Center)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText('停止生成')
            .onClick((): void => { this.stopGeneration(); })
          } else {
            Row() {
              LineIcon({ name: 'send', color: '#3E7153', iconSize: 20 })
            }
            .width(44).height(44).borderRadius(22)
            .justifyContent(FlexAlign.Center)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText('发送')
            .onClick((): void => { this.send(this.inputText); })
          }
        }
        .width('100%').height(52).padding({ left: 6, right: 6 })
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
  }
}
