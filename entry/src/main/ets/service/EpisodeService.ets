import { ChatDao } from '../data/ChatDao';
import { EpisodeDao } from '../data/EpisodeDao';
import { EpisodeItem, ChatMessage } from '../model/MemoryModel';
import { CHAT_LOCAL_MARK } from '../data/MemoryDb';
import { LlmService, EpisodeDigest } from './LlmService';
import { MemorySwitchService } from './MemorySwitchService';
import { MemoryPolicy } from './MemoryPolicy';
import { Logger } from '../common/Logger';

const TAG: string = 'EpisodeService';

/**
 * 攒够几轮就封存一条事件。
 *
 * 8 不是算出来的，是权衡：太小会把一件完整的事切成两半（"你刚才说的那个" 就断了），
 * 太大则一次要读的原文变长、结论也变糊。按一天聊 20 轮算，一天两三条，够用。
 */
const TARGET_TURNS: number = 8;

/** 退到后台时的兜底门槛：聊两句就走的人也该留一条，但一两个来回不值得单独存 */
const MIN_TURNS: number = 4;

/** 区间原文的兜底上限（条数）：20 轮 = 40 条，给到 60 已经宽裕 */
const MAX_MSGS: number = 60;

/** 喂给模型的原文预算（估算 token）：超了就从中间删，保留开头（起因）与结尾（结论） */
const INPUT_TOKEN_BUDGET: number = 3000;

/** 单条消息进原文时的截断长度：用户话全留（那是事实来源），助手长回复只留要点 */
const USER_CHARS: number = 400;
const ASSISTANT_CHARS: number = 200;

/**
 * 事件记忆（episode）的生成与读取。
 *
 * 与 MemoryService 的分工：
 *  - MemoryService.ingest 每轮抽「点」（静态事实）→ memories 表；
 *  - 这里每 8 轮封一条「线」（事件叙事）→ episodes 表。
 * 两者不互相写：事实仍由抽取产出，事件只写叙事，避免两套写入互相打架。
 *
 * 三条硬规矩：
 *  1. 单飞：正在生成时再进来的调用直接返回，避免同一区间被写两遍；
 *  2. 失败即跳过：解析失败/请求失败只记日志，不重试、不阻塞对话；
 *  3. 不阻塞发送：全部由 ChatView 以 fire-and-forget 方式调用，异常在内部吃掉。
 */
export class EpisodeService {
  private static dao: EpisodeDao = new EpisodeDao();
  private static chatDao: ChatDao = new ChatDao();
  private static llm: LlmService = new LlmService();
  /** 单飞标记：生成一次事件要一次网络请求，不该并发跑两遍同一个区间 */
  private static running: boolean = false;

  /**
   * 每轮回答结束后调用。攒够 TARGET_TURNS 轮才真的封存。
   * 注意：这里的 turns 是「距上次封存之后」的用户发言条数，不是总轮数。
   */
  static async afterTurn(): Promise<void> {
    // 记忆总开关关掉时不封存：事件是记忆的一部分，关掉就该连摘要一起停
    if (!MemorySwitchService.enabledSync()) {
      return;
    }
    try {
      await EpisodeService.maybeSeal(TARGET_TURNS, 'auto');
    } catch (e) {
      Logger.warn(TAG, '事件封存失败（已跳过）：' + (e as Error).message);
    }
  }

  /**
   * 「换个新上下文」时强制封存。
   * 这是最需要留档的一刻：边界一划，边界之前的对话就再也进不了上下文了。
   * 只要求 ≥1 轮，不套 TARGET_TURNS —— 哪怕刚聊两句，用户主动切走也该留下。
   *
   * 总开关关掉时同样不封存：之前这里漏了检查，导致关着开关点一次「换个新上下文」
   * 仍会把这一整段补封成一条事件（afterTurn / onAppBackground 都有检查，只有这里没有）。
   * 「换个新上下文」本身照常切上下文，只是不写事件。
   */
  static async sealNow(reason: string = 'sealed'): Promise<void> {
    // 记忆总开关关掉时不封存：事件是记忆的一部分，关掉就该连摘要一起停
    if (!MemorySwitchService.enabledSync()) {
      return;
    }
    try {
      await EpisodeService.maybeSeal(1, reason);
    } catch (e) {
      Logger.warn(TAG, '换上下文封存失败（已跳过）：' + (e as Error).message);
    }
  }

  /** App 退到后台的兜底：聊得不多但也不该白聊，够 MIN_TURNS 就封 */
  static async onAppBackground(): Promise<void> {
    if (!MemorySwitchService.enabledSync()) {
      return;
    }
    try {
      await EpisodeService.maybeSeal(MIN_TURNS, 'auto');
    } catch (e) {
      Logger.warn(TAG, '退后台封存失败（已跳过）：' + (e as Error).message);
    }
  }

  /** 装配上下文用：最近几条有效事件（时间正序） */
  static async recentForContext(limit: number = 3): Promise<EpisodeItem[]> {
    try {
      return await EpisodeService.dao.listRecent(limit);
    } catch (e) {
      Logger.warn(TAG, '读取事件失败，按无事件处理：' + (e as Error).message);
      return [];
    }
  }

  /**
   * 检索用：按用户问题召回相关事件（title/entities/topics/digest 匹配）。
   * keywords 是端侧分词得到的实词，命中 entities/topics 的事件优先（见 EpisodeDao.recall）。
   */
  static async searchForContext(userText: string, limit: number = 2, keywords: string[] = []): Promise<EpisodeItem[]> {
    try {
      const terms: string[] = MemoryPolicy.terms(userText);
      if (terms.length === 0 && keywords.length === 0) {
        return [];
      }
      return await EpisodeService.dao.recall(terms, limit, keywords);
    } catch (e) {
      Logger.warn(TAG, '检索事件失败，按无命中处理：' + (e as Error).message);
      return [];
    }
  }

  /** 某条消息是否已经被某条事件覆盖（用于避免原文与事件重复注入） */
  static coveredBy(at: number, episodes: EpisodeItem[]): boolean {
    for (const ep of episodes) {
      if (at >= ep.fromAt && at <= ep.toAt) {
        return true;
      }
    }
    return false;
  }

  /** 事件条数（日志与健康检查用） */
  static async count(): Promise<number> {
    try {
      return await EpisodeService.dao.count();
    } catch (e) {
      return 0;
    }
  }

  /**
   * 真正干活的地方：算轮数 → 取区间原文 → 裁剪 → 让模型写 → 落库。
   * @param minTurns 至少几轮才封
   * @param source auto / sealed
   */
  private static async maybeSeal(minTurns: number, source: string): Promise<void> {
    if (EpisodeService.running) {
      return;
    }
    EpisodeService.running = true;
    try {
      const last: EpisodeItem | undefined = await EpisodeService.dao.latest();
      const since: number = last !== undefined ? last.toAt : 0;
      const msgs: ChatMessage[] = await EpisodeService.chatDao.listSince(since, MAX_MSGS);
      const real: ChatMessage[] = EpisodeService.speechOnly(msgs);
      const turns: number = EpisodeService.countUser(real);
      // 每次调用都留一行：不封存时也要能看出「为什么没封」，否则这块就是个黑盒
      Logger.info(TAG, '检查封存：区间 ' + msgs.length + ' 条（有效 ' + real.length +
        ' 条，用户 ' + turns + ' 轮），门槛 ' + minTurns + ' 轮');
      if (turns < minTurns) {
        return;
      }
      await EpisodeService.seal(real, turns, source);
    } finally {
      EpisodeService.running = false;
    }
  }

  /** 去掉本地命令消息（记住…／查看记忆／换上下文）和它们的回执：那是记忆，不是事件 */
  private static speechOnly(msgs: ChatMessage[]): ChatMessage[] {
    const out: ChatMessage[] = [];
    let skipLocalReply: boolean = false;
    for (const m of msgs) {
      if (m.usedMemoryIds === CHAT_LOCAL_MARK) {
        skipLocalReply = m.role === 'user';
        continue;
      }
      if (m.role === 'user') {
        skipLocalReply = false;
        out.push(m);
        continue;
      }
      if (skipLocalReply) {
        skipLocalReply = false;
        continue;
      }
      out.push(m);
    }
    return out;
  }

  private static countUser(msgs: ChatMessage[]): number {
    let n: number = 0;
    for (const m of msgs) {
      if (m.role === 'user') {
        n++;
      }
    }
    return n;
  }

  /** 拼原文 + 裁剪 + 调模型 + 入库 */
  private static async seal(msgs: ChatMessage[], turns: number, source: string): Promise<void> {
    if (msgs.length === 0) {
      return;
    }
    const lines: string[] = [];
    for (const m of msgs) {
      const who: string = m.role === 'user' ? '用户' : '助手';
      const cap: number = m.role === 'user' ? USER_CHARS : ASSISTANT_CHARS;
      const body: string = m.content.length > cap ? m.content.substring(0, cap) + '…' : m.content;
      lines.push('[' + EpisodeService.stamp(m.createdAt) + '] ' + who + '：' + body);
    }
    EpisodeService.fitBudget(lines);

    const text: string = lines.join('\n');
    if (MemoryPolicy.estimate(text) < 40) {
      Logger.info(TAG, '区间内容太少，不封存');
      return;
    }

    const digest: EpisodeDigest = await EpisodeService.llm.summarizeEpisode(text);
    const first: ChatMessage = msgs[0];
    const lastMsg: ChatMessage = msgs[msgs.length - 1];
    const item: EpisodeItem = {
      title: digest.title,
      digest: digest.digest,
      entities: digest.entities,
      topics: digest.topics,
      fromMsgId: first.id ?? 0,
      toMsgId: lastMsg.id ?? 0,
      fromAt: first.createdAt,
      toAt: lastMsg.createdAt,
      turns: turns,
      // 期间抽到几条事实要额外查一次库，只用于列表展示；第二步做 UI 时再补
      factCount: 0,
      source: source,
      edited: 0,
      mergedInto: 0,
      createdAt: Date.now(),
      updatedAt: Date.now()
    };
    const id: number = await EpisodeService.dao.insert(item);
    Logger.info(TAG, '已封存事件 #' + id + '「' + item.title + '」：' + turns + ' 轮，' +
      '估算 ' + MemoryPolicy.estimate(item.digest) + ' tokens，来源 ' + source);
  }

  /**
   * 超预算就从**中间**删：开头是起因、结尾是结论，两头都不能丢，
   * 中间才是可以牺牲的展开过程。删到预算内为止，至少留 4 行。
   */
  private static fitBudget(lines: string[]): void {
    let guard: number = 0;
    while (MemoryPolicy.estimate(lines.join('\n')) > INPUT_TOKEN_BUDGET && lines.length > 4 && guard < 200) {
      const mid: number = Math.floor(lines.length / 2);
      lines.splice(mid, 1);
      guard++;
    }
  }

  /** MM-DD HH:mm：给模型一个时间锚，它写"当时""第二天"才有依据 */
  private static stamp(ms: number): string {
    const d: Date = new Date(ms);
    const pad = (n: number): string => n < 10 ? '0' + String(n) : String(n);
    return pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + ' ' + pad(d.getHours()) + ':' + pad(d.getMinutes());
  }
}
