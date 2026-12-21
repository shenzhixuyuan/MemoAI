import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { AppContext } from '../common/AppContext';
import { FeedDao, LEFTOVER_FOLDER } from '../data/FeedDao';
import { MemoryDao } from '../data/MemoryDao';
import { NoteItem } from '../model/MemoryModel';
import { MemoryService } from './MemoryService';
import { ArticleReader, SUMMARY_ENOUGH } from './ArticleReader';
import { KeywordExtractor } from './KeywordExtractor';
import { LlmService } from './LlmService';
import { OpmlParser } from './OpmlParser';
import { RssParser } from './RssParser';
import { Logger } from '../common/Logger';
import { Events } from '../common/Events';
import {
  BulkAddResult, CatalogEntry, FeedCandidate, FeedItem, FeedPick, FeedRunResult, FeedSource, InterestItem,
  LibFolder, LibSource, OpmlEntry, OpmlImportResult, ParsedFeed, ParsedItem, ResolvedFeed
} from '../model/FeedModel';

const TAG: string = 'FeedService';
/** 有些源会看 UA 决定给不给完整 feed（博客常见），给一个正常的手机 UA */
const UA: string = 'Mozilla/5.0 (Linux; HarmonyOS) AppleWebKit/537.36 MemoryMate/1.0';
const READ_TIMEOUT: number = 10000;
const CONNECT_TIMEOUT: number = 6000;
/** 一次最多送几条给 AI 精读：再多就是白烧 token，而且结论会互相稀释 */
const TOP_N: number = 12;
/** AI 分低于这个值就不成卡。宁可一天只有 1 张卡，也不要 5 条「好像有关」 */
const MIN_SCORE: number = 0.5;
/** 候选源最多给几个：候选太多用户反而挑不动 */
const CANDIDATE_COUNT: number = 4;
/** 画像最多取几条进 prompt：和常驻画像同量级，别把整库倒进去 */
const PROFILE_LINES: number = 8;

/**
 * 时间窗（1.25）：只读 7 天内发布的内容。
 *
 * 之前没有这道闸，新加一个源时它 feed 里的历史文章（常常几十条、几个月前）
 * 会跟今天的新闻一起排队，只要这个源当天没更新，出来的卡就全是旧闻。
 * 7 天是折中：日更源不受影响，周更的个人博客也还能留得住。
 */
const WINDOW_HOURS: number = 168;
/** 待打分的候选上限：多取一些给「每源配额」留余量 */
const PENDING_MAX: number = 160;
/**
 * 每源进精读的配额：第一遍每源最多 2 条，凑不满 12 条再放宽到 3 条。
 * 不加这一层的话，一个更新极勤的源（cnBeta 一天几十条）会把 12 个名额全占掉，
 * 另外几个源一条都进不去 —— 用户看到的结论就会全是一个站的口吻。
 */
const PER_SOURCE_SOFT: number = 2;
const PER_SOURCE_HARD: number = 3;
/** 最终成卡时同一来源最多几张：3 张卡全来自同一站，等于没做策展 */
const CARD_PER_SOURCE: number = 2;
/** 标题相似度到这个程度就当「同一件事」（中文标题 2-gram Jaccard） */
const DEDUP_SIM: number = 0.66;
/** 标题去重前先切掉站点后缀这类共有噪音 */
const TITLE_NOISE: RegExp = /[\s\u3000]+/g;

/**
 * 失败退避（1.26）。
 *
 * 之前失败的源每轮照抓：一个死链源每轮白等 6 秒连接超时，99 个源里坏几个就把整轮拖长。
 * 现在连续失败到 3 次才开始歇：3 次歇 1 天、4 次歇 2 天、5 次及以上封顶 3 天。
 * 用「上次尝试时间（updatedAt）+ 间隔」算，不额外加列 —— failCount 本身就在表里。
 *
 * 为什么不做「失败 3 次就永久停用」：站点会恢复（证书过期、临时 502 都是常见的），
 * 永久停用等于要用户自己发现并重配；退避则保证一周内一定会再试一次。
 */
const FAIL_SLEEP_STREAK: number = 3;
const FAIL_BACKOFF_HOURS: number = 24;
const FAIL_BACKOFF_MAX_HOURS: number = 72;

/**
 * 站点首页 → 真 feed 的探测路径。
 *
 * 为什么必须有这一层：模型给「36氪」「Solidot」这种名字时，地址几乎总是站点首页
 * （2026-12-13 实测两个话题共 5 个候选，全是首页或死链，0 个可用）。
 * 提示词改不掉这件事 —— 它记不住 /feed 还是 /index.rss，只能由程序去试。
 * 顺序按中文源的实际命中率排，命中即停。
 */
const FEED_PATHS: string[] = [
  '/feed', '/feed/', '/rss', '/rss.xml', '/atom.xml',
  '/feed.xml', '/index.rss', '/feeds/posts/default?alt=rss'
];

/** 这些错误说明「地址是活的但内容不是 feed」，值得换路径再试；超时/HTTP 错不试，省时间 */
function worthProbing(msg: string): boolean {
  return msg.indexOf('网页不是订阅源') >= 0 ||
    msg.indexOf('rss / feed / RDF') >= 0 ||
    msg.indexOf('不是合法的 XML') >= 0 ||
    msg.indexOf('响应是空的') >= 0;
}

/** 取协议 + 域名的部分：https://36kr.com/p/xxx → https://36kr.com */
function originOf(url: string): string {
  const m: RegExpMatchArray | null = url.match(/^(https?:\/\/[^\/?#]+)/i);
  return m !== null && m.length > 1 ? m[1] : '';
}

interface PicksResponse {
  picks?: FeedPick[];
}

interface CandidateRaw {
  title: string;
  url: string;
  note: string;
}

interface CandidatesResponse {
  feeds?: CandidateRaw[];
}

/** 单个源这一轮的抓取结果（先并行抓，再串行写库） */
interface SourceFetch {
  source: FeedSource;
  ok: boolean;
  items: ParsedItem[];
  error: string;
}

/** AI 认可的一条（成卡前还要过来源配额与同题去重） */
interface AcceptedPick {
  item: FeedItem;
  pick: FeedPick;
}

/** 抓正文的实情：拿到几篇、几篇本来就是全文源、几篇没抓到 */
interface BodyStats {
  got: number;
  longFeeds: number;
}

/**
 * 归一化标题：只留字和数字。
 *
 * 目的是让「华为发布Mate 80，售价5999元 - cnBeta.COM」和
 * 「华为发布 Mate80，售价 5999 元_36氪」能算成同一件事 —— 标点、空格、
 * 站点后缀全是噪音，不切掉的话相似度会被它们拉到阈值以下。
 */
function normTitle(t: string): string {
  let s: string = t.toLowerCase().replace(TITLE_NOISE, '');
  s = s.replace(/[【】\[\]（）()「」《》""''、，。,.!！?？:：;；·—\-–_|/\\*#"'+~`]/g, '');
  return s;
}

/** 中文按 2-gram 切（不做分词：标题短，2-gram 对「同题」这件事够用） */
function grams(s: string): Set<string> {
  const out: Set<string> = new Set<string>();
  if (s.length === 1) {
    out.add(s);
    return out;
  }
  for (let i = 0; i + 1 < s.length; i++) {
    out.add(s.substring(i, i + 2));
  }
  return out;
}

/** 两条标题是不是同一件事 */
function similarTitle(a: string, b: string): boolean {
  if (a.length === 0 || b.length === 0) {
    return false;
  }
  if (a === b) {
    return true;
  }
  // 一条完整包含另一条（「XX 发布 Y」vs「XX 发布 Y，售价 5999」）也算同题
  if (a.length >= 6 && b.length >= 6 && (a.indexOf(b) >= 0 || b.indexOf(a) >= 0)) {
    return true;
  }
  const ga: Set<string> = grams(a);
  const gb: Set<string> = grams(b);
  let inter: number = 0;
  gb.forEach((g: string): void => {
    if (ga.has(g)) {
      inter++;
    }
  });
  const union: number = ga.size + gb.size - inter;
  return union > 0 && inter / union >= DEDUP_SIM;
}

/**
 * 外部信息源服务（2026-12-13，P0）。
 *
 * 设计口径（用户明确）：
 *  - 不做阅读器。用户看到的只有 AI 的结论与「为什么和你有关」；
 *  - 后台读，前台只给精华；一天一份，不刷不推；
 *  - 只有最后一层调模型，前两层全是本地剪枝（否则一天几百条会把 token 烧穿）。
 *
 * 四级漏斗（与方案一致）：
 *  抓取解析 → 去重 / 时间窗 / 画像打分（本地）→ AI 批量精读 → 成卡落库
 */
/** 个人兴趣拆出来的三份（1.34）：关注词 / 一句话规则 / 规则粗筛词 */
interface InterestBundle {
  tags: string[];
  rules: string[];
  keep: string[];
  ban: string[];
}

export class FeedService {
  private static dao: FeedDao = new FeedDao();
  private static memoryDao: MemoryDao = new MemoryDao();
  private static llm: LlmService = new LlmService();
  /** 一轮跑着的时候不许再进来（连点「现在读一次」会跑两遍、烧两次 token） */
  private static running: boolean = false;

  /**
   * 抓一个源并解析。失败一律抛出一句人话 —— 这句会原样显示在源列表下面，
   * 所以不能是 "TypeError: undefined is not an object" 这种。
   */
  static async fetchFeed(url: string): Promise<ParsedFeed> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'Accept': 'application/rss+xml, application/atom+xml, application/xml, text/xml;q=0.9, */*;q=0.8',
          'User-Agent': UA
        },
        connectTimeout: CONNECT_TIMEOUT,
        readTimeout: READ_TIMEOUT,
        expectDataType: http.HttpDataType.STRING
      });
      if (resp.responseCode !== 200) {
        throw new Error('HTTP ' + resp.responseCode);
      }
      const body: string = String(resp.result ?? '');
      // 先看 Content-Type：比嗅正文可靠，很多站点首页开头是注释/脚本，'<html' 不在前 300 字里
      const ctype: string = String(resp.header?.['content-type'] ?? '').toLowerCase();
      if (ctype.indexOf('text/html') >= 0) {
        throw new Error('返回的是网页不是订阅源');
      }
      const head: string = body.substring(0, 800).toLowerCase();
      if (head.indexOf('<html') >= 0 || head.indexOf('<!doctype html') >= 0) {
        throw new Error('返回的是网页不是订阅源');
      }
      return RssParser.parse(body, url);
    } catch (e) {
      const msg: string = (e as Error).message ?? '抓取失败';
      Logger.warn(TAG, '抓取失败 ' + url + '：' + msg);
      throw new Error(msg);
    } finally {
      req.destroy();
    }
  }

  /** 规范化用户粘的地址：补协议、去掉首尾空白 */
  static normalizeUrl(input: string): string {
    let u: string = input.trim();
    if (u.length === 0) {
      return '';
    }
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'https://' + u;
    }
    return u;
  }

  /**
   * 抓一个地址，抓不到就**换个路径再试**。
   *
   * 这是「AI 找源」能用的前提：模型天生记不住 feed 路径，用户也经常直接粘首页。
   * 探测只在「内容不像 feed」时发生（首页/HTML/空响应），超时和 404 不探 ——
   * 那说明站点本身不通，换路径也是白等。
   */
  static async resolveFeed(input: string): Promise<ResolvedFeed> {
    const url: string = FeedService.normalizeUrl(input);
    if (url.length === 0) {
      throw new Error('地址是空的');
    }
    try {
      const parsed: ParsedFeed = await FeedService.fetchFeed(url);
      return { url: url, parsed: parsed, probed: false } as ResolvedFeed;
    } catch (e) {
      const msg: string = (e as Error).message ?? '抓取失败';
      const origin: string = originOf(url);
      if (!worthProbing(msg) || origin.length === 0) {
        throw new Error(msg);
      }
      // 并行试：串行遇到 8 个都超时会把「加入」按住一分钟
      const jobs: Promise<ParsedFeed>[] = [];
      for (const p of FEED_PATHS) {
        jobs.push(FeedService.fetchFeed(origin + p));
      }
      const done: PromiseSettledResult<ParsedFeed>[] = await Promise.allSettled(jobs);
      for (let i = 0; i < done.length; i++) {
        if (done[i].status === 'fulfilled') {
          const ok = done[i] as PromiseFulfilledResult<ParsedFeed>;
          return { url: origin + FEED_PATHS[i], parsed: ok.value, probed: true } as ResolvedFeed;
        }
      }
      throw new Error(msg);
    }
  }

  /** 添加源：先真抓一次才算数，抓不到就当没添加（避免列表里堆一堆死链） */
  static async addSource(input: string): Promise<FeedSource> {
    const resolved: ResolvedFeed = await FeedService.resolveFeed(input);
    const url: string = resolved.url;
    const existing: FeedSource | undefined = await FeedService.dao.findSource(url);
    if (existing !== undefined) {
      throw new Error('这个源已经在列表里了');
    }
    const parsed: ParsedFeed = resolved.parsed;
    let latest: number = 0;
    for (const it of parsed.items) {
      if (it.publishedAt > latest) {
        latest = it.publishedAt;
      }
    }
    const src: FeedSource = {
      url: url,
      title: parsed.title,
      site: parsed.site,
      enabled: true,
      lastFetchAt: Date.now(),
      lastItemAt: latest,
      failCount: 0,
      lastError: '',
      createdAt: Date.now(),
      updatedAt: Date.now()
    };
    const id: number = await FeedService.dao.addSource(src);
    src.id = id;
    // 加源顺手把这批条目收进来：用户点完「加入」立刻能跑，不用等下一次
    await FeedService.storeItems(id, parsed.items);
    return src;
  }

  static async removeSource(id: number): Promise<void> {
    await FeedService.dao.removeSource(id);
  }

  // ------------------------------------------------------------------ 源库（1.24）
  //
  // 用户口径：「源库改成文件夹分类，文件夹要能改名，源地址长按换文件夹，
  // 文件夹和源地址都能删，支持导入 OPML，再加一个每文件夹一键加入」。
  // 所以源库从只读 json 搬进了库，下面这些动作都直接改库。

  /**
   * 首次使用把内置目录铺进源库（只铺一次）。
   * 判据是「库是空的」而不是「版本变了」—— 用户可能把源全删了，
   * 那种情况下再铺一遍等于无视他的删除。
   */
  static async ensureLibrary(): Promise<void> {
    try {
      if (await FeedService.dao.libCount() > 0) {
        return;
      }
      const bytes: Uint8Array =
        await AppContext.get().resourceManager.getRawFileContent('feeds_catalog.json');
      const text: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
      const arr: CatalogEntry[] = JSON.parse(text) as CatalogEntry[];
      const entries: LibSource[] = [];
      for (const e of arr) {
        const url: string = (e.url ?? '').trim();
        if (!url.startsWith('http')) {
          continue;
        }
        entries.push({
          folder: e.group.length > 0 ? e.group : LEFTOVER_FOLDER,
          title: e.title,
          url: url,
          sort: entries.length
        } as LibSource);
      }
      const n: number = await FeedService.dao.addLib(entries);
      Logger.info(TAG, '源库铺底 ' + String(n) + ' 条');
    } catch (e) {
      Logger.warn(TAG, '源库铺底失败：' + (e as Error).message);
    }
  }

  /** 分类列表（带「已加几个」）：未分类永远排在最后，它是兜底而不是普通分类 */
  static async listFolders(): Promise<LibFolder[]> {
    const folders: LibFolder[] = await FeedService.dao.libFolders();
    const subs: FeedSource[] = await FeedService.dao.listSources();
    const have: Set<string> = new Set<string>();
    for (const s of subs) {
      have.add(s.url);
    }
    const out: LibFolder[] = [];
    let leftover: LibFolder | undefined = undefined;
    for (const f of folders) {
      const rows: LibSource[] = await FeedService.dao.listLib(f.name);
      let added: number = 0;
      for (const r of rows) {
        if (have.has(r.url)) {
          added++;
        }
      }
      f.added = added;
      if (f.name === LEFTOVER_FOLDER) {
        leftover = f;
      } else {
        out.push(f);
      }
    }
    if (leftover !== undefined) {
      out.push(leftover);
    }
    return out;
  }

  static async listFolderSources(folder: string): Promise<LibSource[]> {
    return await FeedService.dao.listLib(folder);
  }

  static async moveLibSource(id: number, folder: string): Promise<void> {
    const f: string = folder.trim();
    if (f.length === 0) {
      throw new Error('目标文件夹是空的');
    }
    await FeedService.dao.moveLib(id, f);
  }

  /** 文件夹改名：重名直接拒绝（不合并，免得用户以为丢了源） */
  static async renameFolder(from: string, to: string): Promise<boolean> {
    const name: string = to.trim();
    if (name.length === 0) {
      throw new Error('名字不能为空');
    }
    if (name === from) {
      return true;
    }
    if (from === LEFTOVER_FOLDER) {
      throw new Error('「未分类」是兜底文件夹，不能改名');
    }
    if (name.length > 12) {
      throw new Error('名字太长了，12 个字以内');
    }
    return await FeedService.dao.renameLibFolder(from, name);
  }

  /**
   * 删文件夹。规则是用户定的，照做：
   *  - ≥2 个源：不许删，先移走或删源（否则一次误触会带走一堆地址）；
   *  - 1 个源：可以删，那一条移到「未分类」（用户明确要求保留它）；
   *  - 未分类本身：不许删，它是兜底。
   */
  static async removeFolder(folder: string): Promise<string> {
    const f: string = folder.trim();
    if (f.length === 0) {
      throw new Error('文件夹名是空的');
    }
    if (f === LEFTOVER_FOLDER) {
      throw new Error('「未分类」是兜底文件夹，不能删');
    }
    const rows: LibSource[] = await FeedService.dao.listLib(f);
    if (rows.length >= 2) {
      throw new Error('里面有 ' + String(rows.length) + ' 个源，不能直接删。先把源删掉或移到别的文件夹');
    }
    if (rows.length === 1 && rows[0].id !== undefined) {
      await FeedService.dao.moveLib(rows[0].id, LEFTOVER_FOLDER);
      return '已删掉「' + f + '」，那 1 个源移到了「未分类」';
    }
    return '已删掉「' + f + '」';
  }

  /**
   * 导入 OPML。
   * 导入源一律进「未分类」：OPML 自带的分类名往往和库里已有的分类重名或叫「未命名组」，
   * 直接照搬会把分类列表弄乱；用户要分类自己拖一下更清楚。
   * @returns 回执；用户取消选择返回 undefined
   */
  static async importOpml(): Promise<OpmlImportResult | undefined> {
    const ctx: common.Context = AppContext.get();
    const p: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx as common.UIAbilityContext);
    const options: picker.DocumentSelectOptions = {
      maxSelectNumber: 1,
      fileSuffixFilters: ['.opml', '.xml']
    };
    const uris: string[] = await p.select(options);
    if (uris.length === 0) {
      return undefined;
    }
    const raw: string = await FeedService.readUri(uris[0]);
    const entries: OpmlEntry[] = OpmlParser.parse(raw);
    await FeedService.ensureLibrary();
    const rows: LibSource[] = [];
    for (const e of entries) {
      rows.push({ folder: LEFTOVER_FOLDER, title: e.title, url: e.url, sort: rows.length } as LibSource);
    }
    const added: number = await FeedService.dao.addLib(rows);
    Logger.info(TAG, '导入 OPML：共 ' + String(rows.length) + ' 条，新增 ' + String(added));
    return { total: rows.length, added: added, skipped: rows.length - added } as OpmlImportResult;
  }

  /**
   * 批量加入（1.27 用户改成多选）：传进来的是用户勾中的那批地址。
   *
   * 串行抓：同一个 RdbStore 并发写会锁；几十个源同时打出去，解析与内存压力也陡增。
   * 慢，但每条失败都能计入。
   */
  static async subscribeUrls(urls: string[], onProgress: (done: number, total: number) => void): Promise<BulkAddResult> {
    const subs: FeedSource[] = await FeedService.dao.listSources();
    const have: Set<string> = new Set<string>();
    for (const s of subs) {
      have.add(s.url);
    }
    const todo: string[] = [];
    for (const u of urls) {
      if (!have.has(u) && todo.indexOf(u) < 0) {
        todo.push(u);
      }
    }
    onProgress(0, todo.length);
    let added: number = 0;
    let failed: number = 0;
    for (let i = 0; i < todo.length; i++) {
      try {
        await FeedService.addSource(todo[i]);
        added++;
      } catch (e) {
        failed++;
        Logger.warn(TAG, '批量加入失败 ' + todo[i] + '：' + (e as Error).message);
      }
      onProgress(i + 1, todo.length);
    }
    return { total: todo.length, added: added, failed: failed } as BulkAddResult;
  }

  /** 批量从源库删除（多选后一键删除）。只动源库，不影响已订阅 */
  static async deleteLibSources(ids: number[]): Promise<number> {
    return await FeedService.dao.deleteLibMany(ids);
  }

  // ---------------------------------------------------------------- 个人兴趣（1.24）

  static async listInterests(): Promise<InterestItem[]> {
    const items: InterestItem[] = await FeedService.dao.listInterests();
    // 老数据（1.24 加的兴趣没有别名）进来时顺手回填：用户不用为此重加一遍。
    // 规则（kind='rule'）不展开近义词：整句展开成词表没意义，还白烧 token
    for (const it of items) {
      if (it.kind !== 'rule' && it.aliases.trim().length === 0) {
        FeedService.expandLater(it.id ?? 0, it.text);
      }
    }
    return items;
  }

  /**
   * 一句话规则还是关注词（1.34）：超过 16 字，或带筛选动词（只保留/过滤/排除/不要…）
   * 就按规则处理。不加这个判断的话，用户写的规则会被 16 字上限直接拒掉。
   */
  static looksLikeRule(text: string): boolean {
    if (text.length > 16) {
      return true;
    }
    return /(只保留|只要|只看|只推|只发|只收|只想|仅保留|仅看|仅要|过滤|屏蔽|排除|剔除|不要|拒绝|避开|去掉|不看|优先)/.test(text);
  }

  /**
   * 加一条兴趣（1.34 起两种）：
   *  - 关注词：≤16 字，进本地打分 + 精读 prompt，异步补近义词；
   *  - 一句话规则：≤120 字，不改写成词表，只进精读 prompt 当硬约束。
   */
  static async addInterest(input: string): Promise<boolean> {
    const text: string = input.trim().replace(/[,，、;；]+$/g, '');
    if (text.length === 0) {
      throw new Error('先写一个关心的话题');
    }
    const rule: boolean = FeedService.looksLikeRule(text);
    if (rule && text.length > 120) {
      throw new Error('一句话规则 120 字以内，再长就拆成两条');
    }
    const id: number = await FeedService.dao.addInterest(text, rule ? 'rule' : 'tag');
    if (id <= 0) {
      return false;
    }
    // 先把这条落库、让界面秒回，再异步补近义词 —— 展开要几秒，不该卡在「添加」上。
    // 规则不展开。
    if (!rule) {
      FeedService.expandLater(id, text);
    }
    return true;
  }

  static async removeInterest(id: number): Promise<void> {
    await FeedService.dao.removeInterest(id);
  }

  /**
   * 让模型给一个话题补 3~5 个「新闻标题里会用别的说法」的近义词（1.26）。
   *
   * 为什么必须有：本地打分是**字面子串匹配**，写「AI」命中不到「人工智能」「大模型」「AGI」，
   * 写「财经资讯」连「降息」「财报」都不算命中 —— 结果整类内容在第一层漏斗就被剪掉，
   * 用户还以为是「AI 没挑出来」。同义词表维护不动（中文新闻的词天天变），交给模型现扩最省事。
   */
  /**
   * 已经试过展开的词（成功或失败都记）。
   *
   * 必须有这层：`listInterests()` 每次进页面都会跑，别名回填是「空就展开」——
   * 不加去重的话，模型失败一次，用户每进一次页面就再烧一次 token。
   * 进程内有效即可：重启后最多再试一轮，也不是负担。
   */
  private static expandTried: Set<string> = new Set<string>();

  private static expandLater(id: number, text: string): void {
    if (id <= 0 || text.length === 0 || FeedService.expandTried.has(text)) {
      return;
    }
    FeedService.expandTried.add(text);
    FeedService.expandAliases(id, text).catch((e: Error): void => {
      Logger.warn(TAG, '近义词展开失败：' + e.message);
    });
  }

  private static async expandAliases(id: number, text: string): Promise<void> {
    const system: string = [
      '你给一个新闻筛选器补检索词。用户写了一个关注话题，',
      '你给出 3~5 个**同一件事在新闻标题里会用的别的说法**（近义、常见简称、上位词）。',
      '',
      '规则：',
      '- 每条 2~6 个字，只要词，不要句子，不要解释；',
      '- 不要重复用户原词本身；',
      '- 宁可少给，不要给泛词（「新闻」「资讯」「公司」这类一律不要）。',
      '',
      '严格输出 JSON：{"aliases":["人工智能","大模型","大语言模型"]}'
    ].join('\n');
    const user: string = '话题：' + text;
    const raw: string = await FeedService.llm.jsonChat(system, user, 0.3);
    let list: string[] = [];
    try {
      const box: Record<string, Object> = JSON.parse(raw) as Record<string, Object>;
      const arr: Object | undefined = box['aliases'];
      if (Array.isArray(arr)) {
        for (const one of arr as Object[]) {
          if (typeof one === 'string') {
            const w: string = (one as string).trim();
            // 原词、太长、太短的都丢掉：别让别名污染字面匹配
            if (w.length >= 2 && w.length <= 8 && w !== text && list.indexOf(w) < 0) {
              list.push(w);
            }
          }
        }
      }
    } catch (e) {
      return;
    }
    if (list.length === 0) {
      return;
    }
    await FeedService.dao.updateInterestAliases(id, list.slice(0, 5).join(','));
  }

  /**
   * 读兴趣并拆开（1.34）：
   *  - tags：关注词 + 模型展开的近义词（本地打分与「兴趣范围」共用）；
   *  - rules：一句话规则原文（只进精读 prompt 当硬约束）；
   *  - keep / ban：从规则里拆出的粗筛词（正向抬本地分、过滤词压本地分）——
   *    否则规则里写「只保留 Android 开发」，本地第一层照样会把它剪掉。
   */
  private static async interestBundle(): Promise<InterestBundle> {
    const tags: string[] = [];
    const rules: string[] = [];
    const keep: string[] = [];
    const ban: string[] = [];
    try {
      const items: InterestItem[] = await FeedService.dao.listInterests();
      for (const it of items) {
        if (it.kind === 'rule') {
          const r: string = it.text.trim();
          if (r.length > 0 && rules.indexOf(r) < 0) {
            rules.push(r);
            FeedService.ruleTerms(r, keep, ban);
          }
          continue;
        }
        if (it.text.length > 0 && tags.indexOf(it.text) < 0) {
          tags.push(it.text);
        }
        for (const a of it.aliases.split(',')) {
          const w: string = a.trim();
          if (w.length >= 2 && tags.indexOf(w) < 0) {
            tags.push(w);
          }
        }
      }
    } catch (e) {
      Logger.warn(TAG, '读取兴趣失败：' + (e as Error).message);
    }
    return { tags: tags, rules: rules, keep: keep, ban: ban } as InterestBundle;
  }

  /** 规则拆词：按标点分句，含「过滤/不要…」的句子进 ban，其余进 keep（去掉虚词，留 ≥2 字） */
  private static ruleTerms(rule: string, keep: string[], ban: string[]): void {
    const clauses: string[] = rule.split(/[，,。；;、\n]+/);
    for (const raw of clauses) {
      const c: string = raw.trim();
      if (c.length === 0) {
        continue;
      }
      const negative: boolean = /(过滤|屏蔽|排除|剔除|不要|拒绝|避开|去掉|不看)/.test(c);
      const cleaned: string = c.replace(
        /(只保留|只要|只看|只推|只发|只收|只想|仅保留|仅看|仅要|优先|过滤|屏蔽|排除|剔除|不要|拒绝|避开|去掉|不看|相关|内容|资讯|文章|信息|新闻|以及|或者|和|与|的|及)/g, ' ');
      const parts: string[] = cleaned.split(/[\s\/|]+/);
      for (const p of parts) {
        const t: string = p.trim();
        if (t.length < 2) {
          continue;
        }
        if (keep.indexOf(t) >= 0 || ban.indexOf(t) >= 0) {
          continue;
        }
        if (negative) {
          ban.push(t);
        } else {
          keep.push(t);
        }
      }
    }
  }

  /** picker 返回的是 uri，不能当普通路径用（同 LocalBackupService.readUri） */
  private static async readUri(uri: string): Promise<string> {
    let file: fs.File | undefined = undefined;
    try {
      file = await fs.open(uri, fs.OpenMode.READ_ONLY);
      const stat: fs.Stat = await fs.stat(file.fd);
      if (stat.size <= 0) {
        throw new Error('文件是空的');
      }
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
      const read: number = await fs.read(file.fd, buffer);
      return util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buffer.slice(0, read)));
    } catch (e) {
      throw new Error('读取文件失败：' + (e as Error).message);
    } finally {
      if (file !== undefined) {
        try {
          await fs.close(file);
        } catch (ignore) {
          // 关闭失败不影响已读到的内容
        }
      }
    }
  }

  /**
   * AI 推荐订阅源。
   *
   * 关键一步是**实测**：模型给 RSS 地址十有八九是编的（它记不住路径），
   * 所以每个候选都要真抓一次，抓不到的标出来而不是悄悄丢掉 ——
   * 用户看到「这个打不开」比看到「什么都没生成」更有信息量。
   */
  static async suggestSources(topic: string): Promise<FeedCandidate[]> {
    const t: string = topic.trim();
    if (t.length === 0) {
      throw new Error('先写一句你关心什么');
    }
    const system: string = [
      '你是 RSS 订阅源推荐器。用户会说他在关心什么，你给出最匹配的订阅源。',
      '只给**真实存在**的 RSS/Atom 地址，给整条 feed 地址，不要给站点首页。',
      '优先给长期稳定、更新频繁、有编辑把关的中文源；中文源不足时给英文源。',
      '不确定地址就不要给 —— 编一个地址比少给一个更糟。',
      '严格输出 JSON 对象，格式为 {"feeds":[{"title":"源名","url":"https://…","note":"一句话说明这个源能给用户什么"}]}，',
      '最多 ' + String(CANDIDATE_COUNT) + ' 个。不要输出 JSON 之外的任何文字。'
    ].join('\n');
    const user: string = '我关心：' + t;
    const raw: string = await FeedService.llm.jsonChat(system, user, 0.3);
    let parsed: CandidatesResponse;
    try {
      parsed = JSON.parse(raw) as CandidatesResponse;
    } catch (e) {
      throw new Error('模型没给出可解析的结果');
    }
    const list: CandidateRaw[] = parsed.feeds ?? [];
    if (list.length === 0) {
      throw new Error('没找到合适的源，换个说法再试');
    }

    const jobs: Promise<FeedCandidate>[] = [];
    for (const c of list.slice(0, CANDIDATE_COUNT)) {
      jobs.push(FeedService.validateCandidate(c));
    }
    return await Promise.all(jobs);
  }

  private static async validateCandidate(c: CandidateRaw): Promise<FeedCandidate> {
    const url: string = FeedService.normalizeUrl(c.url ?? '');
    if (url.length === 0) {
      return { title: c.title ?? '未命名', url: '', note: c.note ?? '', ok: false, err: '没有地址' } as FeedCandidate;
    }
    try {
      const r: ResolvedFeed = await FeedService.resolveFeed(url);
      return {
        title: r.parsed.title.length > 0 ? r.parsed.title : (c.title ?? '未命名'),
        // 存探测出来的真地址：用户点「加入」时不能再走一遍弯路
        url: r.url,
        note: r.probed ? '已自动定位到真 feed 地址' : (c.note ?? ''),
        ok: true,
        err: ''
      } as FeedCandidate;
    } catch (e) {
      return {
        title: c.title ?? url,
        url: url,
        note: c.note ?? '',
        ok: false,
        err: (e as Error).message
      } as FeedCandidate;
    }
  }

  /**
   * 「现在读一次」：抓全部源 → 本地剪枝 → 抓正文 → 一次 AI 精读 → 成卡。
   *
   * 只有一次模型调用，这是成本结构的硬要求：
   * 逐条调用会贵 10 倍以上，而且后台执行窗口里根本跑不完。
   *
   * 并发锁：连点两下会跑两遍 —— 抓两遍、写两遍分、烧两次 token，
   * 而且第二轮的结论会把第一轮的卡覆盖掉（score 被重写）。宁可回一句「正在读」。
   */
  static async runOnce(): Promise<FeedRunResult> {
    if (FeedService.running) {
      return {
        ok: false, fetched: 0, considered: 0, picked: 0, articles: 0, longFeeds: 0, merged: 0, dropped: 0, kept: 0,
        error: '上一轮还在读，等它跑完'
      } as FeedRunResult;
    }
    FeedService.running = true;
    try {
      return await FeedService.runPipeline();
    } finally {
      FeedService.running = false;
    }
  }

  private static async runPipeline(): Promise<FeedRunResult> {
    const sources: FeedSource[] = await FeedService.dao.listSources();
    if (sources.length === 0) {
      return FeedService.emptyResult(0, 0, '还没有订阅源');
    }

    // 1. 并行抓（网络是瓶颈，串行会 5 个源等 50 秒）
    const jobs: Promise<SourceFetch>[] = [];
    let skipped: number = 0;
    for (const s of sources) {
      if (!s.enabled) {
        continue;
      }
      // 连续失败的源按退避间隔歇着，别每轮都白等一次超时
      if (FeedService.isSleeping(s)) {
        skipped++;
        continue;
      }
      jobs.push(FeedService.fetchOne(s));
    }
    const fetchedAll: SourceFetch[] = await Promise.all(jobs);
    // 全都在退避里：得说清是「暂停」而不是「没有新内容」，否则用户以为源坏了
    if (fetchedAll.length === 0 && skipped > 0) {
      return FeedService.emptyResult(0, 0,
        String(skipped) + ' 个源连续失败在暂停中，等恢复后会自动再试', skipped);
    }

    // 2. 串行写库（同一个 RdbStore 并发写容易锁）
    let fetched: number = 0;
    let lastError: string = '';
    for (const r of fetchedAll) {
      const sid: number = r.source.id ?? 0;
      if (!r.ok) {
        lastError = r.error;
        await FeedService.dao.markSourceFail(sid, r.error);
        continue;
      }
      let latest: number = 0;
      for (const it of r.items) {
        if (it.publishedAt > latest) {
          latest = it.publishedAt;
        }
      }
      await FeedService.dao.markSourceOk(sid, latest);
      fetched += await FeedService.storeItems(sid, r.items);
    }

    // 3. 时间窗 + 本地剪枝
    const since: number = Date.now() - WINDOW_HOURS * 3600000;
    // 窗外的 new 一次性收掉：不收它们会永远躺在池子里，每轮白排一遍序
    await FeedService.dao.markStaleNew(since);
    const pending: FeedItem[] = await FeedService.dao.listByStatus('new', PENDING_MAX, since);
    if (pending.length === 0) {
      if (fetched > 0) {
        // 时间窗挡掉的情况必须说清：否则用户会以为「抓到了却没读」是坏了
        return FeedService.emptyResult(fetched, 0,
          '新抓到的 ' + String(fetched) + ' 条都是 ' + String(WINDOW_HOURS / 24) + ' 天前的旧文，跳过了', skipped);
      }
      return FeedService.emptyResult(0, 0, lastError.length > 0 ? lastError : '没有新内容', skipped);
    }
    const keywords: string[] = await FeedService.profileKeywords();
    // 用户自己写的关注词与一句话规则（1.34）：比画像更硬，本地打分也要吃到，否则
    // 「财经资讯」这种话题在画像里没有对应词时，相关条目会在第一层就被剪掉
    const bundle: InterestBundle = await FeedService.interestBundle();
    const scored: FeedItem[] = [];
    for (const it of pending) {
      const s: number = FeedService.localScore(it, keywords, bundle.tags, bundle.keep, bundle.ban);
      it.score = s;
      await FeedService.dao.updateScore(it.id ?? 0, s);
      scored.push(it);
    }
    scored.sort((a: FeedItem, b: FeedItem): number => b.score - a.score);

    // 跨源同题先并一遍：两三家报同一件事时，别占两个精读名额、别让模型分两次心
    const unique: FeedItem[] = FeedService.dropSameStory(scored);
    const mergedCandidates: number = scored.length - unique.length;
    // 每源配额：不然一个日更几十条的源会把 12 个名额全占掉
    const top: FeedItem[] = FeedService.pickTop(unique, TOP_N);

    // 4. 抓正文（只抓这十几条，失败的退回摘要 —— 一篇抓不到不能让整轮失败）
    const bodies: BodyStats = await FeedService.attachBodies(top);

    // 5. 一次 AI 精读
    let picks: FeedPick[] = [];
    try {
      picks = await FeedService.refine(top, bundle.tags, bundle.rules);
    } catch (e) {
      return FeedService.emptyResult(fetched, top.length, 'AI 精读失败：' + ((e as Error).message ?? '未知原因'));
    }

    // 6. 落结论：没有原文链接、没有 why 的一律不成卡（防幻觉的两道闸）
    const byIndex: Map<number, FeedPick> = new Map<number, FeedPick>();
    for (const p of picks) {
      byIndex.set(p.i, p);
    }
    const accepted: AcceptedPick[] = [];
    for (let i = 0; i < top.length; i++) {
      const it: FeedItem = top[i];
      const p: FeedPick | undefined = byIndex.get(i + 1);
      const okPick: boolean = p !== undefined && p.score >= MIN_SCORE &&
        p.gist.trim().length > 0 && p.why.trim().length > 0 && it.link.length > 0;
      if (okPick && p !== undefined) {
        accepted.push({ item: it, pick: p } as AcceptedPick);
      } else {
        await FeedService.dao.markLow([it.id ?? 0]);
      }
    }
    // 按 AI 分从高到低发卡：配额与去重砍人时，砍掉的该是次要的那条
    accepted.sort((a: AcceptedPick, b: AcceptedPick): number => b.pick.score - a.pick.score);

    // 已有的卡只跟「时间窗内」的比：上周说过的事今天有跟进，该再说一次
    const seen: string[] = [];
    const recent: FeedItem[] = await FeedService.dao.listCards(20);
    for (const c of recent) {
      const ts: number = c.publishedAt > 0 ? c.publishedAt : c.fetchedAt;
      if (ts >= since) {
        seen.push(normTitle(c.title));
      }
    }

    const perFeed: Map<number, number> = new Map<number, number>();
    let kept: number = 0;
    let mergedCards: number = 0;
    let dropped: number = 0;
    for (const a of accepted) {
      const nt: string = normTitle(a.item.title);
      let dup: boolean = false;
      for (const s of seen) {
        if (similarTitle(nt, s)) {
          dup = true;
          break;
        }
      }
      if (dup) {
        mergedCards++;
        await FeedService.dao.markLow([a.item.id ?? 0]);
        continue;
      }
      const n: number = perFeed.get(a.item.feedId) ?? 0;
      if (n >= CARD_PER_SOURCE) {
        dropped++;
        await FeedService.dao.markLow([a.item.id ?? 0]);
        continue;
      }
      await FeedService.dao.markKept(a.item.id ?? 0, a.pick.score, a.pick.gist.trim(), a.pick.why.trim(),
        a.pick.tags.trim());
      perFeed.set(a.item.feedId, n + 1);
      seen.push(nt);
      kept++;
    }

    return {
      ok: true, fetched: fetched, considered: top.length, picked: picks.length,
      articles: bodies.got, longFeeds: bodies.longFeeds,
      merged: mergedCandidates + mergedCards, dropped: dropped, skipped: skipped, kept: kept, error: ''
    } as FeedRunResult;
  }

  private static emptyResult(fetched: number, considered: number, error: string,
    skipped: number = 0): FeedRunResult {
    return {
      ok: error.length === 0, fetched: fetched, considered: considered, picked: 0,
      articles: 0, longFeeds: 0, merged: 0, dropped: 0, skipped: skipped, kept: 0, error: error
    } as FeedRunResult;
  }

  /** 连续失败后要歇多少毫秒：3 次起歇，每多失败一次翻倍，封顶 3 天 */
  private static backoffMs(failCount: number): number {
    if (failCount < FAIL_SLEEP_STREAK) {
      return 0;
    }
    const step: number = failCount - FAIL_SLEEP_STREAK;
    const hours: number = Math.min(FAIL_BACKOFF_MAX_HOURS, FAIL_BACKOFF_HOURS * Math.pow(2, step));
    return hours * 3600000;
  }

  /**
   * 这个源现在是否该跳过。
   *
   * 用 updatedAt 当「上次尝试时间」：markSourceFail 会更新它，成功时也会更新，
   * 所以成功过的源永远不会被这条挡住。
   */
  private static isSleeping(s: FeedSource): boolean {
    const wait: number = FeedService.backoffMs(s.failCount);
    if (wait <= 0) {
      return false;
    }
    return Date.now() < s.updatedAt + wait;
  }

  /** 源行上显示的退避说明（空串 = 正常） */
  static sleepLabel(s: FeedSource): string {
    const wait: number = FeedService.backoffMs(s.failCount);
    if (wait <= 0) {
      return '';
    }
    const until: number = s.updatedAt + wait;
    if (Date.now() >= until) {
      return '';
    }
    const d: Date = new Date(until);
    const md: string = String(d.getMonth() + 1) + '-' + String(d.getDate());
    return '连续失败 ' + String(s.failCount) + ' 次，' + md + ' 后再试';
  }

  /** 同一件事只留分最高的那条（其余仍留在 new 池里，等下一轮自己轮上） */
  private static dropSameStory(items: FeedItem[]): FeedItem[] {
    const keptTitles: string[] = [];
    const out: FeedItem[] = [];
    for (const it of items) {
      const nt: string = normTitle(it.title);
      let dup: boolean = false;
      for (const k of keptTitles) {
        if (similarTitle(nt, k)) {
          dup = true;
          break;
        }
      }
      if (dup) {
        continue;
      }
      keptTitles.push(nt);
      out.push(it);
    }
    return out;
  }

  /** 每源配额取 top：先每源 2 条，凑不满再放宽到 3 条 */
  private static pickTop(items: FeedItem[], limit: number): FeedItem[] {
    const out: FeedItem[] = [];
    const perFeed: Map<number, number> = new Map<number, number>();
    FeedService.takeWithCap(items, out, perFeed, limit, PER_SOURCE_SOFT);
    if (out.length < limit) {
      FeedService.takeWithCap(items, out, perFeed, limit, PER_SOURCE_HARD);
    }
    return out;
  }

  private static takeWithCap(items: FeedItem[], out: FeedItem[], perFeed: Map<number, number>,
    limit: number, cap: number): void {
    for (const it of items) {
      if (out.length >= limit) {
        return;
      }
      if (out.indexOf(it) >= 0) {
        continue;
      }
      const n: number = perFeed.get(it.feedId) ?? 0;
      if (n >= cap) {
        continue;
      }
      out.push(it);
      perFeed.set(it.feedId, n + 1);
    }
  }

  /**
   * 给待精读的条目补正文（并发 4，单篇失败只记账不抛）。
   *
   * 已经是全文 feed（摘要够长）的不抓：那是白等 1~3 秒换个一样的文本。
   * 抓到的写回库，下一轮同一条不必再抓。
   * @returns 真正拿到正文的条数（回执里给用户看，能解释「为什么这轮慢」）
   */
  private static async attachBodies(items: FeedItem[]): Promise<BodyStats> {
    let got: number = 0;
    let longFeeds: number = 0;
    let cursor: number = 0;
    const worker = async (): Promise<void> => {
      while (cursor < items.length) {
        const i: number = cursor;
        cursor++;
        const it: FeedItem = items[i];
        if (it.content.length > 0) {
          got++;
          continue;
        }
        if (it.summary.length >= SUMMARY_ENOUGH) {
          longFeeds++;
          continue;
        }
        const body: string = await ArticleReader.read(it.link);
        if (body.length > 0) {
          it.content = body;
          got++;
          await FeedService.dao.updateContent(it.id ?? 0, body);
        }
      }
    };
    const workers: Promise<void>[] = [];
    for (let w = 0; w < 4; w++) {
      workers.push(worker());
    }
    await Promise.all(workers);
    return { got: got, longFeeds: longFeeds } as BodyStats;
  }

  private static async fetchOne(s: FeedSource): Promise<SourceFetch> {
    try {
      const parsed: ParsedFeed = await FeedService.fetchFeed(s.url);
      return { source: s, ok: true, items: parsed.items, error: '' } as SourceFetch;
    } catch (e) {
      return { source: s, ok: false, items: [], error: (e as Error).message } as SourceFetch;
    }
  }

  /** 存这批条目，返回新插入的条数（guid 已在库里的直接跳过） */
  private static async storeItems(feedId: number, items: ParsedItem[]): Promise<number> {
    const guids: string[] = items.map((it: ParsedItem): string => it.guid);
    const exists: Set<string> = await FeedService.dao.existingGuids(feedId, guids);
    const now: number = Date.now();
    let added: number = 0;
    for (const it of items) {
      if (exists.has(it.guid)) {
        continue;
      }
      await FeedService.dao.insertItem({
        feedId: feedId,
        guid: it.guid,
        title: it.title,
        link: it.link,
        summary: it.summary,
        content: '',
        publishedAt: it.publishedAt,
        fetchedAt: now,
        status: 'new',
        score: 0,
        gist: '',
        why: '',
        tags: '',
        readAt: 0
      } as FeedItem);
      added++;
    }
    return added;
  }

  /**
   * 画像关键词：把记忆正文 + 已有的 kw: 标签拼起来分词。
   *
   * 不用向量：本机 AIP 向量模型加载失败（1.16 已实测 31300000），
   * 词重合虽然糙，但零依赖、毫秒级，在前置剪枝这一层够用了 ——
   * 真正的语义判断交给后面的模型。
   */
  private static async profileKeywords(): Promise<string[]> {
    try {
      const items = await FeedService.memoryDao.listActive(40);
      let text: string = '';
      const used: Set<string> = new Set<string>();
      for (const m of items) {
        if (used.size >= PROFILE_LINES) {
          break;
        }
        if (m.content.length === 0) {
          continue;
        }
        used.add(m.content);
        text += m.content + '。';
      }
      if (text.length === 0) {
        return [];
      }
      return await KeywordExtractor.keywords(text);
    } catch (e) {
      Logger.warn(TAG, '画像分词失败，退回只按时间排序：' + (e as Error).message);
      return [];
    }
  }

  /**
   * 本地分：相关度 55% + 新鲜度 45%；命中用户自己写的兴趣范围时直接抬到高分。
   * 一句话规则（1.34）：拆出的正向词抬到 0.85，过滤词压到 0.1（模型那边还会再拦一道）。
   */
  private static localScore(it: FeedItem, keywords: string[], interests: string[], keep: string[],
    ban: string[]): number {
    const hay: string = (it.title + ' ' + it.summary).toLowerCase();
    let relevance: number = 0.55; // 没有画像时给中性分，让时间决定排序
    if (keywords.length > 0) {
      let hit: number = 0;
      for (const k of keywords) {
        if (k.length >= 2 && hay.indexOf(k.toLowerCase()) >= 0) {
          hit++;
        }
      }
      relevance = Math.min(1, hit / 3);
    }
    for (const t of interests) {
      if (t.length >= 2 && hay.indexOf(t.toLowerCase()) >= 0) {
        relevance = Math.max(relevance, 0.9);
        break;
      }
    }
    if (relevance < 0.85) {
      for (const k of keep) {
        if (hay.indexOf(k.toLowerCase()) >= 0) {
          relevance = Math.max(relevance, 0.85);
          break;
        }
      }
    }
    for (const b of ban) {
      if (hay.indexOf(b.toLowerCase()) >= 0) {
        relevance = Math.min(relevance, 0.1);
        break;
      }
    }
    const ts: number = it.publishedAt > 0 ? it.publishedAt : it.fetchedAt;
    const hours: number = (Date.now() - ts) / 3600000;
    let recency: number = 0.15;
    if (hours <= 6) {
      recency = 1;
    } else if (hours <= 24) {
      recency = 0.85;
    } else if (hours <= 72) {
      recency = 0.6;
    } else if (hours <= 168) {
      recency = 0.35;
    }
    return Math.round((relevance * 0.55 + recency * 0.45) * 1000) / 1000;
  }

  /**
   * 批量精读。10~12 条一次请求。
   *
   * 提示词里三条硬约束，缺一条它就会退化成「新闻摘要机」：
   *  1. 不相关就不选（0 条是合法答案）；
   *  2. gist 必须能在标题/摘要里找到依据；
   *  3. why 必须点明命中画像哪一条 —— 写不出就是没关系。
   */
  private static async refine(items: FeedItem[], interests: string[], rules: string[]): Promise<FeedPick[]> {
    const profile: string[] = await FeedService.profileLines();
    const system: string = [
      '你是「信息策展人」，不是新闻编辑。用户订阅了一批信息源，你只做一件事：',
      '从条目里挑出**对他真的有影响**的几条，并写清为什么。',
      '',
      '判断标准，按优先级：',
      '1. 与用户画像直接相关：他在做的事、在意的领域、提过的人和公司；',
      '2. 有实质变化：新版本、政策变化、数据发布、结论被推翻。纯观点、广告、活动预告不算；',
      '3. 能改变他下一步的决定。看不出影响就不要选。',
      interests.length > 0
        ? '4. 用户写了「兴趣范围」：优先范围内的条目；范围外除非是重大变化，否则不要选。'
        : '',
      rules.length > 0
        ? '5. 用户写了「订阅规则」：这是用户一句话定下的硬标准，必须照它取舍 —— 规则说只保留哪类就只选哪类；' +
          '规则里明确要过滤/排除的内容一律不选，哪怕它和画像相关、分数看起来高。'
        : '',
      '',
      '条目可能带正文（最多 800 字），可能只有摘要。',
      '',
      'gist 的要求（最重要，也是最容易写砸的一条）：',
      '- 写**这件事本身的新信息**：谁做了什么、从什么变成了什么、数字是多少、结论是什么。',
      '- 禁止复述标题，禁止同义改写标题 —— 标题已经给用户看过了，换词再说一遍等于什么都没说。',
      '- 禁止写「本文介绍了」「文章讨论了」「作者认为」这类空话，直接说事。',
      '- 正文没提到的数字、时间、人名一律不许写，不许推测。',
      'why 的要求：',
      '- 写这条会改变用户什么判断/决定，像人说话，一句就到点子上。',
      '- 禁止写「命中 XX 兴趣」「与 XX 交叉」「与画像相关」这类机器话 —— 用户自己写的兴趣他自己知道，',
      '  告诉他「你的兴趣被命中了」等于没告诉他任何事。',
      '- 写不出具体后果就不要选这条。',
      '',
      '同一件事在条目里出现多次时只选信息最全的那一条。',
      '不要凑数。0 条是合法答案，比 5 条废话有价值。',
      '',
      '严格输出 JSON 对象：',
      '{"picks":[{"i":3,"score":0.82,"gist":"不超过40字：这件事的新事实，不能是标题的改写",',
      '"why":"不超过25字：它会改变用户的什么判断，别写「命中兴趣」这类空话","tags":"2到3个标签，中文逗号分隔"}]}',
      'score 低于 0.5 的不要出现在 picks 里。不要输出 JSON 之外的任何文字。'
    ].join('\n');

    let user: string = '';
    if (profile.length > 0) {
      user += '<画像>\n';
      for (const line of profile) {
        user += '- ' + line + '\n';
      }
      user += '</画像>\n\n';
    } else {
      user += '<画像>\n（用户还没填过自己的信息，只按「变化是否重要」挑）\n</画像>\n\n';
    }
    if (interests.length > 0) {
      // 用户亲手写的范围，必须原样进去：它比画像更接近「我现在想读什么」
      user += '<兴趣范围>\n' + interests.join('、') + '\n</兴趣范围>\n\n';
    }
    if (rules.length > 0) {
      // 规则整句原样给模型，不拆成词：否定语义（过滤广告和招聘）拆完就丢了
      user += '<订阅规则>\n';
      for (const r of rules) {
        user += '- ' + r + '\n';
      }
      user += '</订阅规则>\n\n';
    }
    user += '<条目>\n';
    for (let i = 0; i < items.length; i++) {
      const it: FeedItem = items[i];
      user += '[' + String(i + 1) + '] ' + it.title + '\n';
      if (it.content.length > 0) {
        user += '正文：' + it.content + '\n';
      } else if (it.summary.length > 0) {
        user += '摘要：' + it.summary.substring(0, 300) + '\n';
      }
      user += '\n';
    }
    user += '</条目>';

    const raw: string = await FeedService.llm.jsonChat(system, user, 0.2);
    const parsed: PicksResponse = JSON.parse(raw) as PicksResponse;
    return parsed.picks ?? [];
  }

  /** 画像片段：常驻画像那一套的简化版（P0 只要「他是谁、在做什么」） */
  private static async profileLines(): Promise<string[]> {
    const out: string[] = [];
    try {
      const items = await FeedService.memoryDao.listActive(40);
      for (const m of items) {
        if (out.length >= PROFILE_LINES) {
          break;
        }
        const c: string = m.content.trim();
        if (c.length > 0 && out.indexOf(c) < 0) {
          out.push(c.substring(0, 60));
        }
      }
    } catch (e) {
      Logger.warn(TAG, '读取画像失败：' + (e as Error).message);
    }
    return out;
  }

  static async countCards(): Promise<number> {
    return await FeedService.dao.countCards();
  }

  static async listCards(limit: number): Promise<FeedItem[]> {
    return await FeedService.dao.listCards(limit);
  }

  /**
   * 这批结论卡里哪些已经存过便签（按原文链接判定，1.33）。
   * 只认正常便签（不含回收站）：移进回收站后重新点「存便签」会再存一份。
   */
  static async savedCardLinks(cards: FeedItem[]): Promise<string[]> {
    const out: string[] = [];
    const links: string[] = [];
    for (const c of cards) {
      if (c.link.length > 0 && links.indexOf(c.link) < 0) {
        links.push(c.link);
      }
    }
    if (links.length === 0) {
      return out;
    }
    try {
      const notes: NoteItem[] = await new MemoryService().note.listAll(1000);
      for (const link of links) {
        for (const n of notes) {
          if ((n.content ?? '').indexOf(link) >= 0) {
            out.push(link);
            break;
          }
        }
      }
    } catch (e) {
      Logger.warn(TAG, '读取便签失败：' + (e as Error).message);
    }
    return out;
  }

  /**
   * 结论卡一键存便签（1.33）：AI 摘要当标题，why 写进正文，附来源、日期与原文链接，
   * 标签沿用 AI 抽的那 2~3 个。同一原文链接已经存过就返回 false，不重复建。
   */
  static async saveCardNote(it: FeedItem, sourceTitle: string, dateLabel: string): Promise<boolean> {
    if (it.link.length === 0) {
      throw new Error('这条没有原文地址，存不成便签');
    }
    const saved: string[] = await FeedService.savedCardLinks([it]);
    if (saved.length > 0) {
      return false;
    }
    const gist: string = it.gist.length > 0 ? it.gist.trim() : it.title.trim();
    const lines: string[] = [];
    if (it.why.length > 0) {
      lines.push(it.why.trim());
      lines.push('');
    }
    const tags: string = it.tags.trim();
    if (tags.length > 0) {
      lines.push('标签：' + tags);
    }
    lines.push('来源：' + sourceTitle + ' · ' + dateLabel);
    lines.push('原文：' + it.link);
    await new MemoryService().saveNote(gist, lines.join('\n'), tags, '默认');
    // 便签页常驻 Tab 不重建：不广播的话切过去还是旧列表，用户会以为没存上
    Events.notifyNotesChanged();
    return true;
  }

  static async listSources(): Promise<FeedSource[]> {
    return await FeedService.dao.listSources();
  }

  static async markRead(id: number): Promise<void> {
    await FeedService.dao.markRead(id);
  }

  /**
   * 删掉一张卡（2026-12-13）。
   * 不物理删除条目，改成 status='low'：「这条我看过了/不想看」要能长期生效 ——
   * 库里留着 guid，下一轮按 guid 去重就不会把它重新抓回来再推一次。
   */
  static async discardCard(id: number): Promise<void> {
    await FeedService.dao.discardCard(id);
  }

  /** 清空「它挑出来的」：同样是软删，避免下一轮又把同一批重新成卡 */
  static async clearCards(): Promise<number> {
    return await FeedService.dao.clearCards();
  }
}
