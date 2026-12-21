import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { AppContext } from '../common/AppContext';
import { Logger } from '../common/Logger';
import { ConfigService, LlmConfig } from './ConfigService';

const TAG: string = 'WebSearchService';
const STORE_NAME: string = 'memorymate_search';
/** 结果缓存时长：同一个问题反复追问（「那第二点呢」）不必再打一次搜索接口 */
const CACHE_TTL: number = 30 * 60 * 1000;
const CACHE_LIMIT: number = 20;
/** 每条摘要截断长度：官方 summary 本身就有 600~800 字，砍到 320 等于把最有用的一半扔了 */
const SNIPPET_MAX: number = 600;
/**
 * 候选池大小：多要一些再筛，不要直接只取要用的条数。
 * 1.062 之前请求多少条就返回多少条，没有挑选余地 —— 运气不好时 3 条全是工具文档。
 * 只有 DeepSeek 支持（count 最高 50），别的家仍按 count 要。
 */
const CANDIDATE_COUNT: number = 12;
/** 官方文档：rerank_score ≥ 1.5 才算优质结果 */
const GOOD_SCORE: number = 1.5;
/** 抓正文最多抓几条：Fetch 按次计费（$0.75/千次），且正文很吃 token */
const FETCH_COUNT: number = 2;
/** 单条正文截断：够提炼逻辑就行，再长只是把 token 烧掉 */
const BODY_MAX: number = 1800;
/** DeepSeek 对 query 的硬上限：1~128 个 Unicode 字符，超了直接 400 */
const QUERY_MAX: number = 128;

/** 三档策略：'+' 菜单与设置页共用同一组 id 和文案，避免两处写出不同的词 */
export const SEARCH_MODE_IDS: string[] = ['off', 'auto', 'always'];
export const SEARCH_MODE_LABELS: string[] = ['关闭', '自动', '每条'];

/**
 * 联网搜索配置。
 * enabled 是输入区那个「联网」开关的持久状态 —— 用户上次开着，下次进对话页还是开着，
 * 不然每轮都要重新点一次，等于这个开关白做。
 */
export interface SearchConfig {
  provider: string;  // bocha / tavily / serper / bing
  apiKey: string;
  count: number;     // 1~5，默认 3
  enabled: boolean;
}

/**
 * 一条检索结果（已归一化，界面与 prompt 都只认这个结构）。
 * date 是各家给的发布时间（可能是 RFC3339、也可能是「2026-12-07」），拿不到就留空。
 * body 是 Fetch 抓到的正文；抓不到就留空，资料块退回用 snippet。
 */
export interface SearchSource {
  title: string;
  url: string;
  site: string;
  snippet: string;
  date: string;
  body: string;
  score: number;
}

/**
 * 检索计划：把「给模型的话」和「给搜索引擎的词」分开。
 *
 * 1.062 之前是把用户那整句话（胶囊提示词动辄 100 字）直接当 query 丢给搜索引擎，
 * 于是「帮我看看…讲给我…注明来源和日期…提炼总结」这些祈使句被当成关键词，
 * 返回的全是恰好含这些词的抓取工具/技能文档页。
 *
 * 三个字段都是可选的：留空就退回「用户原话当 query」的旧行为，
 * 所以任何调用方不传 plan 都不会坏。
 */
export interface SearchPlan {
  /** 短检索词。留空则用用户原话 */
  keywords: string;
  /** 站点白名单（域名，不带 https://）。空数组 = 不限站点 */
  sites: string[];
  /** 只看最近几天。0 = 不限时间 */
  days: number;
  /** 是否对靠前的结果再抓一次正文（两段式） */
  deep: boolean;
}

/** 一次检索的结果：ok 为 false 时 block 为空，调用方按普通对话继续 */
export interface SearchOutcome {
  ok: boolean;
  sources: SearchSource[];
  block: string;
  error: string;
}

/** 服务商元信息：设置页列表直接按这个渲染，新增一家只要往数组里加一条 */
export interface SearchProviderInfo {
  id: string;
  name: string;
  note: string;     // 一句话说明（是否国内直连、计费方式）
  keyHint: string;  // Key 的获取位置
}

export const SEARCH_PROVIDERS: SearchProviderInfo[] = [
  {
    id: 'deepseek', name: 'DeepSeek 官方搜索',
    note: '国内直连 · 搜索免费，只算 token · 可复用对话的 Key',
    keyHint: '同一把 DeepSeek Key（与对话共用，留空则自动取用）'
  },
  {
    id: 'bocha', name: '博查 Bocha',
    note: '国内直连 · 按次计费 · 结构清晰',
    keyHint: 'open.bochaai.com 控制台 → API KEY'
  },
  {
    id: 'zhipu', name: '智谱 Search',
    note: '国内直连 · search_std 10 元/千次',
    keyHint: 'open.bigmodel.cn → API Keys'
  },
  {
    id: 'metaso', name: '秘塔搜索',
    note: '国内直连 · 摘要质量好 · 按次计费',
    keyHint: 'metaso.cn 开放平台 → API Key'
  },
  {
    id: 'tavily', name: 'Tavily',
    note: '海外服务 · 有免费额度 · 需能访问外网',
    keyHint: 'app.tavily.com → API Keys'
  },
  {
    id: 'serper', name: 'Serper (Google)',
    note: '海外服务 · 按次计费 · 谷歌结果',
    keyHint: 'serper.dev → API Key'
  },
  {
    id: 'bing', name: 'Bing Search',
    note: '微软认知服务 · 需在 Azure 开通',
    keyHint: 'Azure 门户 → Bing Search → 密钥'
  }
];

const DEFAULT_CONFIG: SearchConfig = {
  provider: 'deepseek',
  apiKey: '',
  count: 3,
  enabled: false
};

/** 一次请求需要的东西：端点、方法、头、体 */
interface SearchRequestSpec {
  url: string;
  method: http.RequestMethod;
  header: Record<string, string>;
  body: string;
}

interface CacheEntry {
  at: number;
  outcome: SearchOutcome;
}

/**
 * 各家的返回结构。
 *
 * 所有字段都声明成 `| null`：DeepSeek 官方文档里 site_name / site_icon / date 明确是
 * nullable，别的家也会给空串或干脆不给。**判断时一律用 `WebSearchService.str()`，
 * 不要再写 `!== undefined`** —— null 能通过那个判断，接着 `.length` 就是
 * 「Cannot read property length of null」，整次检索直接作废（1.06 修的就是这个）。
 */
interface RawItem {
  name?: string | null;
  title?: string | null;
  url?: string | null;
  link?: string | null;
  snippet?: string | null;
  summary?: string | null;
  content?: string | null;
  siteName?: string | null;
  site_name?: string | null;
  site?: string | null;
  media?: string | null;
  publish_date?: string | null;
  date?: string | null;
  displayUrl?: string | null;
  /** DeepSeek 专属：0~3 的综合排序分，≥1.5 为优质结果 */
  rerank_score?: number | null;
  /** DeepSeek 专属：权威度 0~4，≥3 为高权威来源 */
  authority?: number | null;
}

/** Fetch API 的返回体：只有 title 与 markdown 正文 */
interface RawFetchResponse {
  title?: string | null;
  content?: string | null;
}
interface RawPageList {
  value?: RawItem[] | null;
}
interface RawData {
  webPages?: RawPageList | null;
}
interface RawResponse {
  code?: number | null;
  msg?: string | null;
  message?: string | null;
  data?: RawData | null;
  results?: RawItem[] | null;
  organic?: RawItem[] | null;
  webPages?: RawPageList | null;
  /** 智谱 web_search */
  search_result?: RawItem[] | null;
  /** 秘塔 */
  webpages?: RawItem[] | null;
}

export class WebSearchService {
  private static store: preferences.Preferences | undefined = undefined;
  private static cache: Map<string, CacheEntry> = new Map<string, CacheEntry>();
  /** 进程内配置版本：设置页保存后自增，对话页据此刷新开关可用态 */
  private static seq: number = 0;
  static readonly VERSION_KEY: string = 'searchVersion';

  static versionSeq(): number {
    return WebSearchService.seq;
  }

  private static async getStore(): Promise<preferences.Preferences> {
    if (!WebSearchService.store) {
      WebSearchService.store = await preferences.getPreferences(AppContext.get(), STORE_NAME);
    }
    return WebSearchService.store;
  }

  static async get(): Promise<SearchConfig> {
    const s: preferences.Preferences = await WebSearchService.getStore();
    // 全部过一遍 str()：preferences 里理论上都是字符串，但备份还原 / 旧版本数据
    // 可能留下 null，到这里再崩一次就太冤了。
    const provider: string = WebSearchService.str(await s.get('provider', DEFAULT_CONFIG.provider) as string | null);
    const apiKey: string = WebSearchService.str(await s.get('apiKey', DEFAULT_CONFIG.apiKey) as string | null);
    const count: number = Number(await s.get('count', DEFAULT_CONFIG.count));
    const enabled: boolean = await s.get('enabled', DEFAULT_CONFIG.enabled) as boolean;
    return {
      provider: provider.length > 0 ? provider : DEFAULT_CONFIG.provider,
      apiKey: apiKey,
      count: count >= 1 && count <= 5 ? count : DEFAULT_CONFIG.count,
      enabled: enabled
    };
  }

  static async save(config: SearchConfig): Promise<void> {
    const s: preferences.Preferences = await WebSearchService.getStore();
    await s.put('provider', config.provider);
    await s.put('apiKey', config.apiKey);
    await s.put('count', config.count);
    await s.put('enabled', config.enabled);
    await s.flush();
    WebSearchService.seq++;
    AppStorage.setOrCreate(WebSearchService.VERSION_KEY, Date.now());
  }

  /** 只切开关，不动其它字段（+ 菜单里点一下就调这个，避免整份配置读改写） */
  static async setMode(mode: string): Promise<void> {
    const s: preferences.Preferences = await WebSearchService.getStore();
    await s.put('mode', mode);
    await s.put('enabled', mode !== 'off');
    await s.flush();
    WebSearchService.seq++;
    AppStorage.setOrCreate(WebSearchService.VERSION_KEY, Date.now());
  }

  /**
   * 联网策略：'off' 不搜 / 'auto' 按 SearchDecider 判断 / 'always' 每条都搜。
   *
   * 单开一个 key 而不是塞进 SearchConfig：设置页那几处构造 SearchConfig 的地方
   * 都是 provider/apiKey/count 三件套，加字段会让它们全得改，而这里只是多一个策略位。
   * 老数据只有 `enabled`（布尔），迁移成开着的就用 'auto' —— 正是这次想要的省法。
   */
  static async getMode(): Promise<string> {
    const s: preferences.Preferences = await WebSearchService.getStore();
    const saved: string = await s.get('mode', '') as string;
    if (saved === 'off' || saved === 'auto' || saved === 'always') {
      return saved;
    }
    const enabled: boolean = await s.get('enabled', false) as boolean;
    return enabled ? 'auto' : 'off';
  }

  static isReady(config: SearchConfig): boolean {
    return config.apiKey.trim().length > 0;
  }

  /**
   * 「抓正文」开关：两段式的第二段要不要跑。
   *
   * 为什么不塞进 SearchConfig：那个接口在设置页、对话页、测试连接里被构造了六七处，
   * 加字段意味着漏改一处就是 undefined —— 而这正好是「改完搜不了」的典型死法。
   * 这里和 mode 一样单开一个 key，读取时 `!== false` 兜底，缺字段也按开处理。
   */
  static async getDeepFetch(): Promise<boolean> {
    const s: preferences.Preferences = await WebSearchService.getStore();
    const v: boolean | null | undefined = await s.get('deepFetch', true) as boolean | null;
    return v !== false;
  }

  static async setDeepFetch(on: boolean): Promise<void> {
    const s: preferences.Preferences = await WebSearchService.getStore();
    await s.put('deepFetch', on);
    await s.flush();
    WebSearchService.seq++;
    AppStorage.setOrCreate(WebSearchService.VERSION_KEY, Date.now());
  }

  /**
   * 实际可用的 Key：DeepSeek 留空时回落到「服务商管理」里那把对话 Key。
   *
   * 1.061 之前这个回落只写在设置页的 `resolveKey()` 里，于是「能不能用」有三套判断：
   * 设置页分段控件的 disabled、`pickMode()` 的守卫、对话页的 `searchReady` 都只看
   * **已保存的搜索 Key**。用户按 placeholder 留空（想复用对话 Key）时，三处全判「没配好」，
   * 必须先点一次「保存」把 Key 落库才解锁 —— UI 说「可留空」，实际却强制先保存。
   * 现在统一收进 service：凡是问「有没有 Key」的地方都走这里。
   */
  static async resolveKey(provider: string, typed: string): Promise<string> {
    const t: string = typed.trim();
    if (t.length > 0 || provider !== 'deepseek') {
      return t;
    }
    const llm: LlmConfig = await ConfigService.getLlmConfig();
    return llm.apiKey.trim();
  }

  /** 异步版「有没有 Key」：与 resolveKey 同一套回落规则，供各页面判断可用态 */
  static async isReadyResolved(provider: string, typed: string): Promise<boolean> {
    return (await WebSearchService.resolveKey(provider, typed)).length > 0;
  }

  /** 三档的中文名：设置页与 + 菜单都从这里取，改词只改一处 */
  static modeLabel(mode: string): string {
    if (mode === 'auto') {
      return '自动';
    }
    return mode === 'always' ? '每条' : '关闭';
  }

  /**
   * 一句话解释当前这档的行为，跟在标题下面。
   *
   * 「自动」那档原来写的是四类触发场景的长句，在真机上是一条四行灰字，没人会读完；
   * 用户真正需要的只有一条：想搜的时候怎么说。所以两处（设置页 / 「+」菜单）统一成
   * 「说『查一下』就能直接搜」。`compact` 参数保留，是为将来真的需要分宽度时说不同的话。
   */
  static modeHint(mode: string, compact: boolean = false): string {
    if (mode === 'auto') {
      // 那四类场景的长句在真机上是一条四行的灰字，没人读；用户在设置页也只想知道
      // 最短路的一条：「我想搜的时候怎么说」。所以两处统一成这一句。
      return '「查一下」命令可直接启用搜索功能';
    }
    return mode === 'always' ? '每次发消息都先查一遍网页' : '只靠模型自己的知识，不联网';
  }

  static providerName(id: string): string {
    for (const p of SEARCH_PROVIDERS) {
      if (p.id === id) {
        return p.name;
      }
    }
    return id;
  }

  /**
   * 检索并拼出给模型的资料块。
   *
   * 任何失败都不抛：联网是加分项，不是对话的前置条件。搜不到就按普通对话继续，
   * 由调用方 toast 告知「这次没联上」，绝不因为搜索失败把用户的问题也堵回去。
   *
   * @param query 用户这条消息的原文
   * @param plan  可选的检索计划（胶囊用短词 + 站点 + 时间窗）。不传就是旧行为。
   */
  static async search(query: string, config?: SearchConfig, plan?: SearchPlan): Promise<SearchOutcome> {
    const cfg: SearchConfig = config !== undefined ? config : await WebSearchService.get();
    // 用户原话：给 ori_question 帮助检索侧理解意图，也是不传 plan 时的兜底 query
    const question: string = WebSearchService.cleanQuery(query);
    const base: string = plan !== undefined && plan.keywords.trim().length > 0
      ? plan.keywords.trim() : question;
    if (base.length === 0) {
      return { ok: false, sources: [], block: '', error: '问题为空，无需检索' };
    }
    // Key 走回落：DeepSeek 留空时用对话那把。原来这里直接 isReady()，留空复用直接被判「没填 Key」。
    const key: string = await WebSearchService.resolveKey(cfg.provider, cfg.apiKey);
    if (key.length === 0) {
      return { ok: false, sources: [], block: '', error: '还没有填写搜索 API Key' };
    }
    const effective: SearchConfig = {
      provider: cfg.provider, apiKey: key, count: cfg.count, enabled: cfg.enabled
    };
    const sitesKey: string = plan !== undefined ? plan.sites.join(',') : '';
    const daysKey: string = plan !== undefined ? String(plan.days) : '0';
    const deepKey: string = plan !== undefined && plan.deep ? '1' : '0';
    const cacheKey: string = effective.provider + '|' + String(effective.count) + '|' +
      base + '|' + sitesKey + '|' + daysKey + '|' + deepKey;
    const hit: CacheEntry | undefined = WebSearchService.cache.get(cacheKey);
    if (hit !== undefined && Date.now() - hit.at < CACHE_TTL) {
      Logger.info(TAG, '命中搜索缓存：' + base);
      return hit.outcome;
    }

    const started: number = Date.now();
    try {
      const sources: SearchSource[] = await WebSearchService.searchWithFallback(effective, base, question, plan);
      if (sources.length === 0) {
        const empty: SearchOutcome = {
          ok: false, sources: [], block: '', error: '没有搜到相关结果'
        };
        return empty;
      }
      const used: SearchSource[] = sources.slice(0, effective.count);
      // 两段式第二段：只对靠前的几条抓正文，且必须用户没关掉这个开关。
      // 只有 DeepSeek 有 Fetch 接口；抓不到就静默留空，资料块退回用摘要。
      const deepOn: boolean = plan !== undefined && plan.deep &&
        effective.provider === 'deepseek' && await WebSearchService.getDeepFetch();
      if (deepOn) {
        await WebSearchService.enrich(used, key, FETCH_COUNT);
      }
      const outcome: SearchOutcome = {
        ok: true, sources: used, block: WebSearchService.composeBlock(used), error: ''
      };
      WebSearchService.putCache(cacheKey, outcome);
      Logger.info(TAG, '检索完成：' + cfg.provider + ' ' + used.length + ' 条，' +
        (Date.now() - started) + 'ms');
      return outcome;
    } catch (e) {
      const msg: string = (e as Error).message;
      Logger.warn(TAG, '检索失败：' + msg);
      return { ok: false, sources: [], block: '', error: msg };
    }
  }

  /**
   * 逐级放宽地搜：严格条件 → 松站点 → 不限时间 → 纯关键词。
   *
   * 为什么必须降级：站点白名单 + 时间窗是我们自己加的约束，一旦站点名没被索引、
   * 或引擎的时间字段缺失，严格条件会直接返回空 —— 那就是「改完反而搜不到了」。
   * 所以只要某一级的结果被质量过滤清空，就往下降一级再试；
   * 全部降完还空，才把第一批没被过滤的原始结果交出去（宁可给低分结果，也不给空）。
   */
  private static async searchWithFallback(cfg: SearchConfig, base: string,
    question: string, plan?: SearchPlan): Promise<SearchSource[]> {
    const ops: boolean = cfg.provider === 'deepseek';
    const levels: string[] = [];
    if (ops && plan !== undefined) {
      levels.push(WebSearchService.buildQuery(base, plan.sites, plan.days));
      // 站点白名单最容易把结果掐死，第二级先松它，时间窗放宽到 4 倍
      levels.push(WebSearchService.buildQuery(base, [], plan.days > 0 ? plan.days * 4 : 0));
      levels.push(WebSearchService.buildQuery(base, [], 0));
    }
    levels.push(base); // 最朴素一级：不加任何运算符，等同于 1.061 的行为
    let fallback: SearchSource[] = [];
    for (const q of levels) {
      if (q.length === 0) {
        continue;
      }
      const raw: string = await WebSearchService.post(WebSearchService.buildRequest(cfg, q, question));
      const list: SearchSource[] = WebSearchService.parse(raw, cfg.provider);
      if (list.length === 0) {
        continue;
      }
      const ranked: SearchSource[] = WebSearchService.rank(list, cfg.provider);
      if (ranked.length > 0) {
        return ranked;
      }
      if (fallback.length === 0) {
        fallback = list;
      }
    }
    return fallback;
  }

  /**
   * 拼检索词：关键词 + 站点白名单 + 语言 + 时间窗。
   *
   * **运算符只对 DeepSeek 拼**。博查/智谱/秘塔/Tavily/Serper/Bing 都不认这套语法，
   * 把 `site:cls.cn after:2026-12-05` 原样丢过去只会被当成字面关键词 —— 搜不到还不报错，
   * 正是最容易把功能改死的做法。别的服务商走最朴素的 base。
   *
   * query 上限 128 个字符：超了就砍关键词，绝不砍运算符（砍掉 site:/after: 等于白加）。
   */
  private static buildQuery(keywords: string, sites: string[], days: number): string {
    const ops: string[] = [];
    const parts: string[] = [];
    for (const s of sites) {
      const host: string = s.trim().replace(/^https?:\/\//i, '').replace(/\/.*$/, '');
      if (host.length > 0) {
        parts.push('site:' + host);
      }
    }
    if (parts.length > 0) {
      ops.push(parts.join(' OR '));
    }
    ops.push('lang:zh');
    if (days > 0) {
      ops.push('after:' + WebSearchService.daysAgo(days));
    }
    const suffix: string = ops.join(' ');
    const room: number = QUERY_MAX - suffix.length - 1;
    if (room <= 0) {
      // 运算符自己就占满了（白名单给太多）：退回纯关键词，总比发一个超长请求被 400 拒掉强
      return keywords.length > QUERY_MAX ? keywords.substring(0, QUERY_MAX) : keywords;
    }
    const head: string = keywords.length > room ? keywords.substring(0, room) : keywords;
    return (head + ' ' + suffix).trim();
  }

  /** n 天前的日期（YYYY-MM-DD）。用代码算，不手写 —— 手写日期是改一次就过期一次的经典坑 */
  private static daysAgo(days: number): string {
    const d: Date = new Date(Date.now() - days * 24 * 60 * 60 * 1000);
    const pad = (n: number): string => (n < 10 ? '0' : '') + n;
    return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate());
  }

  /**
   * 候选筛选 + 排序：先扔掉低分结果，再把有日期的按最新在前。
   *
   * 只对 DeepSeek 生效（只有它给 rerank_score）。别的家原样返回，不做任何过滤 ——
   * 拿不到的字段不去猜，猜错就是「改完搜不到」。
   */
  private static rank(list: SearchSource[], provider: string): SearchSource[] {
    if (provider !== 'deepseek') {
      return list;
    }
    const good: SearchSource[] = list.filter((s: SearchSource): boolean => s.score >= GOOD_SCORE);
    const pool: SearchSource[] = good.length > 0 ? good : list;
    return pool.sort((a: SearchSource, b: SearchSource): number => {
      const da: string = a.date;
      const db: string = b.date;
      if (da.length > 0 && db.length > 0 && da !== db) {
        return db < da ? -1 : 1; // YYYY-MM-DD 直接按字符串比就是按时间比
      }
      if (da.length > 0 && db.length === 0) {
        return -1;
      }
      if (da.length === 0 && db.length > 0) {
        return 1;
      }
      return b.score - a.score;
    });
  }

  /**
   * 两段式第二段：对靠前的几条调 Fetch 拿正文。
   *
   * 串行执行：Fetch 有每域名 QPS 限制，并发打同一家媒体很容易 429。
   * 单条失败一律静默跳过 —— 抓不到正文只是退回摘要，绝不能因此让整次搜索失败。
   */
  private static async enrich(sources: SearchSource[], key: string, limit: number): Promise<void> {
    const n: number = Math.min(limit, sources.length);
    for (let i: number = 0; i < n; i++) {
      const body: string = await WebSearchService.fetchPage(sources[i].url, key);
      if (body.length > 0) {
        sources[i].body = body;
      }
    }
  }

  /** 抓一个页面的 Markdown 正文；任何失败都返回空串，调用方退回用摘要 */
  private static async fetchPage(url: string, key: string): Promise<string> {
    if (url.length === 0 || url.length > 8192) {
      return '';
    }
    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request('https://api.deepseek.com/v1/tools/fetch', {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + key },
        extraData: JSON.stringify({ url: url }),
        connectTimeout: 8000,
        readTimeout: 15000,
        expectDataType: http.HttpDataType.STRING
      });
      if (resp.responseCode !== 200) {
        // 404（站点不给抓）/ 403（安全策略）/ 429（限流）都不重试：重试只会更慢更贵
        Logger.warn(TAG, '抓正文失败 HTTP ' + resp.responseCode + '：' + url);
        return '';
      }
      const parsed: RawFetchResponse = JSON.parse(String(resp.result)) as RawFetchResponse;
      let text: string = WebSearchService.str(parsed.content).replace(/\r/g, '').trim();
      if (text.length > BODY_MAX) {
        text = text.substring(0, BODY_MAX) + '…';
      }
      return text;
    } catch (e) {
      Logger.warn(TAG, '抓正文异常：' + (e as Error).message);
      return '';
    } finally {
      req.destroy();
    }
  }

  /**
   * 关键词清洗：只取第一行前 100 字。
   * 带附件的消息正文里会拼上整篇文件内容，直接拿去搜等于把一篇文章当关键词，
   * 既搜不到东西，还可能把私密内容发给搜索服务商。
   */
  private static cleanQuery(text: string): string {
    let q: string = text.replace(/\r/g, ' ').replace(/\n/g, ' ').trim();
    // 去掉附件块（【附件：xxx】之后的正文不进搜索词）
    const mark: number = q.indexOf('【附件：');
    if (mark > 0) {
      q = q.substring(0, mark).trim();
    }
    if (q.length > 100) {
      q = q.substring(0, 100);
    }
    return q;
  }

  private static buildRequest(cfg: SearchConfig, q: string, oriQuestion: string): SearchRequestSpec {
    const key: string = cfg.apiKey.trim();
    if (cfg.provider === 'deepseek') {
      // 官方 Search API（2026-10 开放）：与对话同一把 Key，返回 title/url/summary
      // count 要候选池大小而不是最终条数 —— 多了才能挑，count 不影响单次计费。
      // ori_question 把用户原话带上：检索词是我们改写过的短词，原话能帮它理解意图。
      return {
        url: 'https://api.deepseek.com/v1/tools/search',
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + key },
        body: JSON.stringify({
          query: q.length > QUERY_MAX ? q.substring(0, QUERY_MAX) : q,
          count: CANDIDATE_COUNT,
          need_content: false,
          ori_question: oriQuestion.length > QUERY_MAX ? oriQuestion.substring(0, QUERY_MAX) : oriQuestion
        })
      };
    }
    if (cfg.provider === 'zhipu') {
      // search_std 是最便宜的一档；条数由引擎决定，拿到后按 cfg.count 截
      return {
        url: 'https://open.bigmodel.cn/api/paas/v4/web_search',
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + key },
        body: JSON.stringify({ search_engine: 'search_std', search_query: q })
      };
    }
    if (cfg.provider === 'metaso') {
      return {
        url: 'https://metaso.cn/api/v1/search',
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + key },
        body: JSON.stringify({
          q: q,
          scope: 'webpage',
          includeSummary: true,
          size: cfg.count
        })
      };
    }
    if (cfg.provider === 'tavily') {
      return {
        url: 'https://api.tavily.com/search',
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          api_key: key,
          query: q,
          max_results: cfg.count,
          search_depth: 'basic',
          include_answer: false,
          include_raw_content: false
        })
      };
    }
    if (cfg.provider === 'serper') {
      return {
        url: 'https://google.serper.dev/search',
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json', 'X-API-KEY': key },
        body: JSON.stringify({ q: q, num: cfg.count, hl: 'zh-cn' })
      };
    }
    if (cfg.provider === 'bing') {
      const url: string = 'https://api.bing.microsoft.com/v7.0/search?q=' +
        encodeURIComponent(q) + '&count=' + String(cfg.count) + '&mkt=zh-CN';
      return {
        url: url,
        method: http.RequestMethod.GET,
        header: { 'Ocp-Apim-Subscription-Key': key },
        body: ''
      };
    }
    // 默认博查：国内可直连，summary=true 会返回每条网页的摘要，正好当资料用
    return {
      url: 'https://api.bochaai.com/v1/web-search',
      method: http.RequestMethod.POST,
      header: { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + key },
      body: JSON.stringify({
        query: q,
        summary: true,
        count: cfg.count,
        freshness: 'noLimit'
      })
    };
  }

  private static async post(spec: SearchRequestSpec): Promise<string> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request(spec.url, {
        method: spec.method,
        header: spec.header,
        extraData: spec.body.length > 0 ? spec.body : undefined,
        connectTimeout: 8000,
        readTimeout: 15000,
        expectDataType: http.HttpDataType.STRING
      });
      const text: string = String(resp.result);
      if (resp.responseCode !== 200) {
        // 各家错误体不一样，但把响应体带出来才能知道是「Key 无效」还是「额度用尽」
        throw new Error('HTTP ' + resp.responseCode + '：' + (text.length > 200 ? text.substring(0, 200) : text));
      }
      return text;
    } catch (e) {
      throw new Error((e as Error).message);
    } finally {
      req.destroy();
    }
  }

  /**
   * null 安全的字符串取值：undefined / null / 空串 / 非字符串一律归一成 ''。
   *
   * 1.06 之前这里到处是 `x !== undefined && x.length > 0`，而搜索接口真的会返回
   * `"site_name": null`（DeepSeek 文档写明 nullable），null 通过 !== undefined 之后
   * 立刻在 `.length` 上抛 TypeError，一次检索整批作废。现在统一走这一个入口。
   */
  private static str(v: string | null | undefined): string {
    if (v === undefined || v === null) {
      return '';
    }
    return typeof v === 'string' ? v : String(v);
  }

  /** null 安全的数组取值：拿到 null / 非数组就当空数组，绝不让 for...of 抛 */
  private static arr(v: RawItem[] | null | undefined): RawItem[] {
    if (v === undefined || v === null || !Array.isArray(v)) {
      return [];
    }
    return v;
  }

  private static parse(raw: string, provider: string): SearchSource[] {
    const out: SearchSource[] = [];
    let parsed: RawResponse;
    try {
      parsed = JSON.parse(raw) as RawResponse;
    } catch (e) {
      Logger.warn(TAG, '搜索响应不是合法 JSON');
      return out;
    }
    if (parsed === undefined || parsed === null || typeof parsed !== 'object') {
      // 极少数情况会返回字面量 null，此时 parsed.code 本身就会抛
      Logger.warn(TAG, '搜索响应不是对象');
      return out;
    }
    // 博查的业务错误码不体现在 HTTP 状态上，必须自己看 code；
    // 智谱一系用 code=0 表示成功，所以 0 也要放过
    const code: number | null | undefined = parsed.code;
    if (code !== undefined && code !== null && code !== 200 && code !== 0) {
      const reason: string = WebSearchService.str(parsed.msg).length > 0 ? WebSearchService.str(parsed.msg) :
        (WebSearchService.str(parsed.message).length > 0 ? WebSearchService.str(parsed.message) : String(code));
      throw new Error('搜索服务返回错误：' + reason);
    }
    let list: RawItem[] = [];
    if (provider === 'tavily' || provider === 'deepseek') {
      list = WebSearchService.arr(parsed.results);
    } else if (provider === 'serper') {
      list = WebSearchService.arr(parsed.organic);
    } else if (provider === 'bing') {
      list = parsed.webPages !== undefined && parsed.webPages !== null
        ? WebSearchService.arr(parsed.webPages.value) : [];
    } else if (provider === 'zhipu') {
      list = WebSearchService.arr(parsed.search_result);
    } else if (provider === 'metaso') {
      list = WebSearchService.arr(parsed.webpages);
    } else {
      list = parsed.data !== undefined && parsed.data !== null && parsed.data.webPages !== undefined &&
        parsed.data.webPages !== null ? WebSearchService.arr(parsed.data.webPages.value) : [];
    }
    for (const item of list) {
      if (item === undefined || item === null) {
        continue;
      }
      const url: string = WebSearchService.str(item.url).length > 0
        ? WebSearchService.str(item.url) : WebSearchService.str(item.link);
      if (url.length === 0) {
        continue;
      }
      const name: string = WebSearchService.str(item.name);
      const title: string = name.length > 0 ? name
        : (WebSearchService.str(item.title).length > 0 ? WebSearchService.str(item.title) : url);
      const summary: string = WebSearchService.str(item.summary);
      let snippet: string = summary.length > 0 ? summary
        : (WebSearchService.str(item.snippet).length > 0 ? WebSearchService.str(item.snippet)
          : WebSearchService.str(item.content));
      snippet = snippet.replace(/\s+/g, ' ').trim();
      if (snippet.length > SNIPPET_MAX) {
        snippet = snippet.substring(0, SNIPPET_MAX) + '…';
      }
      const site: string = WebSearchService.siteOf(item, url);
      const score: number = typeof item.rerank_score === 'number' ? item.rerank_score : 0;
      out.push({
        title: title.length > 100 ? title.substring(0, 100) : title,
        url: url,
        site: site,
        snippet: snippet,
        date: WebSearchService.dateOf(item),
        body: '',
        score: score
      });
      if (out.length >= 20) {
        break;
      }
    }
    return out;
  }

  /**
   * 发布时间：各家字段名不同（date / publish_date），格式也不统一（RFC3339 / 纯日期）。
   * 只取到「年-月-日」这一层 —— 资料块里给模型看的是「这条多新」，精确到秒没有意义。
   */
  private static dateOf(item: RawItem): string {
    const raw: string = WebSearchService.str(item.date).length > 0
      ? WebSearchService.str(item.date) : WebSearchService.str(item.publish_date);
    if (raw.length === 0) {
      return '';
    }
    const m: RegExpMatchArray | null = raw.match(/(\d{4})[-/](\d{1,2})[-/](\d{1,2})/);
    if (m !== null && m.length > 3) {
      const pad = (n: string): string => (n.length < 2 ? '0' + n : n);
      return m[1] + '-' + pad(m[2]) + '-' + pad(m[3]);
    }
    return '';
  }

  /**
   * 站点名：各家字段名都不一样（siteName / site_name / site / media），
   * 全都没有才退回域名 —— 直接显示一串 api.xxx.com 对用户没有信息量。
   */
  private static siteOf(item: RawItem, url: string): string {
    const candidates: string[] = [
      WebSearchService.str(item.siteName),
      WebSearchService.str(item.site_name),
      WebSearchService.str(item.site),
      WebSearchService.str(item.media)
    ];
    for (const c of candidates) {
      if (c.length > 0) {
        return c;
      }
    }
    return WebSearchService.hostOf(url);
  }

  private static hostOf(url: string): string {
    const m: RegExpMatchArray | null = url.match(/^https?:\/\/([^\/]+)/i);
    if (m !== null && m.length > 1) {
      return m[1];
    }
    return url;
  }

  /**
   * 组装资料块。
   * 拼在用户消息里而不是 system prompt：system 是固定前缀，改它会把服务商的
   * 上下文缓存整个打掉（DeepSeek 命中缓存的部分便宜一个数量级）。
   */
  private static composeBlock(sources: SearchSource[]): string {
    const d: Date = new Date();
    const pad = (n: number): string => (n < 10 ? '0' : '') + n;
    const stamp: string = pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + ' ' +
      pad(d.getHours()) + ':' + pad(d.getMinutes());
    const lines: string[] = [];
    lines.push('【联网检索结果 · ' + stamp + '】');
    lines.push('以下是刚从公开网页检索到的资料，可能不完整或已过时。请结合资料回答，' +
      '在引用处用 [1][2] 标注来源；资料与问题无关就直接说没搜到有用信息，不要编造。');
    for (let i: number = 0; i < sources.length; i++) {
      const s: SearchSource = sources[i];
      // 日期拿得到就写上：新闻类问题用户明确要求「注明来源和日期」，
      // 拿不到就只给站点名，不写「未知」去占位置。
      const meta: string = s.date.length > 0 ? s.site + ' · ' + s.date : s.site;
      lines.push('[' + String(i + 1) + '] ' + s.title + '（' + meta + '）');
      lines.push(s.url);
      // 抓到正文就用正文（两段式生效），否则退回摘要 —— 正文比摘要能提炼出真东西
      if (s.body.length > 0) {
        lines.push('【正文】' + s.body);
      } else if (s.snippet.length > 0) {
        lines.push(s.snippet);
      }
    }
    return lines.join('\n');
  }

  private static putCache(key: string, outcome: SearchOutcome): void {
    if (WebSearchService.cache.size >= CACHE_LIMIT) {
      WebSearchService.cache.clear();
    }
    WebSearchService.cache.set(key, { at: Date.now(), outcome: outcome });
  }
}
