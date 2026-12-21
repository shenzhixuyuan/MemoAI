/**
 * 外部信息源（RSS / Atom）的数据模型。
 *
 * 定位（2026-12-13 与用户确认）：
 * 这不是一个阅读器，是一条「喂料管道」——用户永远看不到文章列表，
 * 只看到 AI 读完后的结论（gist）和「为什么和你有关」（why）。
 * 所以条目表里最重要的两列不是 title 而是 gist / why，落库时就必须写满。
 */

/** 一个订阅源 */
export interface FeedSource {
  id?: number;
  url: string;          // feed 地址（.xml / .rss / atom）
  title: string;        // 源名，取 feed 里的 channel.title
  site: string;         // 站点主页（可空）
  enabled: boolean;
  lastFetchAt: number;  // 上次抓取时间，0 = 没抓过
  lastItemAt: number;   // 该源最新一条的发布时间，用于判断「源是不是死了」
  failCount: number;    // 连续失败次数，≥3 时在界面上提示，但不自动删（用户可能想留着）
  lastError: string;    // 最近一次失败原因（一句话，给用户看）
  createdAt: number;
  updatedAt: number;
}

/**
 * 一条已抓到的条目。
 *
 * status：
 *  - 'kept'  AI 认为值得看，有 gist/why，会出现在卡片列表里
 *  - 'low'   AI 认为不相关，留档但不展示（保留是为了去重与后续负反馈）
 *  - 'new'   还没过 AI（抓到了但这一轮没排进 Top N）
 */
export interface FeedItem {
  id?: number;
  feedId: number;
  guid: string;         // 源内的唯一标识（guid / id / link），去重靠它
  title: string;
  link: string;         // 原文地址；空串的条目不生成卡片（防幻觉的硬约束之一）
  summary: string;      // 源给的摘要，已去 HTML，截断到 600 字
  content: string;      // 抓到的正文前 800 字（1.25）。空串 = 没抓，精读退回只用摘要
  publishedAt: number;
  fetchedAt: number;
  status: string;
  score: number;        // 本地分（0~1），AI 精读后会覆盖成 AI 分
  gist: string;         // AI 一句话结论，≤40 字
  why: string;          // AI 写的「为什么和你有关」，必须命中画像某条
  tags: string;
  readAt: number;       // 用户点开过原文的时间，0 = 没点
}

/** 解析 RSS/Atom 得到的中间结构（还没落库，没有 id） */
export interface ParsedFeed {
  title: string;
  site: string;
  items: ParsedItem[];
}

/**
 * 抓取解析成功的结果。
 *
 * url 是**真正能抓**的那个地址：模型和用户给的经常是站点首页（「36氪」首页），
 * 这时靠 FEED_PATHS 探测把真 feed 试出来，probed=true 表示地址是试出来的。
 */
export interface ResolvedFeed {
  url: string;
  parsed: ParsedFeed;
  probed: boolean;
}

export interface ParsedItem {
  guid: string;
  title: string;
  link: string;
  summary: string;
  publishedAt: number;
}

/**
 * AI 推荐的订阅源候选。
 * 模型给的 URL 必须**实测可抓**才算候选：LLM 编 RSS 地址是常见幻觉，
 * 直接让用户点「加入」等于把幻觉变成他的配置。
 */
export interface FeedCandidate {
  title: string;
  url: string;
  note: string;
  ok: boolean;          // 实测抓到了条目
  err: string;          // 失败原因（ok=false 时给用户看）
}

/**
 * 内置目录里的一条源（打包在 rawfile/feeds_catalog.json）。
 *
 * 为什么要有这个目录：模型给 feed 地址几乎全是站点首页或死链（2026-12-13 实测
 * 5 个候选 0 个可用）。用户自己有一份 204 条的订阅清单，逐条在电脑上验过活的
 * 才收进来 —— 冷启动靠它，AI 找源只当兜底。
 */
export interface CatalogEntry {
  group: string;   // 分类：新闻 / 科技 / 财经 …
  title: string;   // 源名
  url: string;     // 已验证能抓的 feed 地址
}

export interface CatalogGroup {
  name: string;
  feeds: CatalogEntry[];
}

/**
 * 源库里的一条源（1.24 起存在 feed_lib 表，不再是只读 json）。
 *
 * folder 就是分类本身：没有单独的文件夹表 —— 空文件夹没有意义，
 * 分类一旦没有源，这一栏自然从列表里消失。
 */
export interface LibSource {
  id?: number;
  folder: string;
  title: string;
  url: string;
  sort: number;
}

/** 源库的一个分类（总览页一行）：count = 里面有几条源，added = 其中已订阅几条 */
export interface LibFolder {
  name: string;
  count: number;
  added: number;
}

/**
 * 用户自己写的关注范围。两种：
 *  - kind='tag'  关注词（「AI」「财经资讯」）：≤16 字，本地打分与精读 prompt 都用；
 *  - kind='rule' 一句话订阅规则（「只保留 Android 开发、独立开发相关，过滤广告和招聘」）：
 *                只进精读 prompt 当硬约束，本地只从里面拆关键词做粗筛（1.34）。
 */
export interface InterestItem {
  id?: number;
  text: string;
  /** 模型展开的近义词，逗号分隔；空串 = 还没展开（1.26）。规则不展开 */
  aliases: string;
  /** 'tag'（默认）或 'rule'（1.34，老数据补默认 tag） */
  kind: string;
  createdAt: number;
}

/** OPML 里抽出来的一条订阅（导入源库用，还没落库） */
export interface OpmlEntry {
  title: string;
  url: string;
}

/** 导入 OPML 的回执 */
export interface OpmlImportResult {
  total: number;    // 文件里一共有几条带地址的订阅
  added: number;    // 新进源库几条
  skipped: number;  // 源库里已经有的（按地址判重）
}

/** 一键加入一个文件夹的回执 */
export interface BulkAddResult {
  total: number;    // 这个文件夹里还没订阅的条数
  added: number;
  failed: number;
}

/** AI 精读后对单条的打分与提炼（索引对应送进去的顺序） */export interface FeedPick {
  i: number;
  score: number;
  gist: string;
  why: string;
  tags: string;
}

/** 一次「现在读一次」的结果，用于界面回执 */
export interface FeedRunResult {
  ok: boolean;
  fetched: number;      // 这一轮新抓到的条目数
  considered: number;   // 本地剪枝后送去 AI 精读的条数
  picked: number;       // AI 给了分的条数（含低于门槛的）
  articles: number;     // 其中抓到了正文的条数（1.25）
  longFeeds: number;    // 摘要本身就够长（全文源），不再抓网页（1.25）
  merged: number;       // 被「跨源同题」并掉的条数（1.25）
  dropped: number;      // 因「同一来源扎堆」被压掉的成卡候选（1.25）
  skipped: number;      // 因连续失败退避而跳过的源数（1.26）
  kept: number;         // 成卡数
  error: string;
}
