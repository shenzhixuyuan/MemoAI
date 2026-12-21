/**
 * 记忆类型：
 * - profile  画像记忆（稳定事实：身份、偏好、禁忌）
 * - episodic 情景记忆（带时间的事件）
 * - preference 偏好倾向（喜欢/讨厌某类事物）
 */
export enum MemoryType {
  PROFILE = 'profile',
  EPISODIC = 'episodic',
  PREFERENCE = 'preference'
}

/** 记忆条目 */
export interface MemoryItem {
  id?: number;
  type: MemoryType | string;
  subject: string;      // 主体，通常是"我"
  predicate: string;    // 关系，如"喜欢""过敏"
  object: string;       // 值，如"简洁的回复""花生"
  content: string;      // 原始自然语言描述
  confidence: number;   // 置信度 0~1
  source: string;       // note / chat / manual
  sourceId: number;     // 来源记录 id
  tags: string;         // 逗号分隔，1.16 起追加 cat:<类型> 与 kw:<关键词>
  embedding: string;    // 向量（JSON 数组字符串，第一阶段可空）
  createdAt: number;
  updatedAt: number;
  accessCount: number;  // 召回命中次数
  /**
   * 被哪条记忆覆盖（1.16 的 supersede）。
   *   undefined / 0 = 有效；>0 = 已被该 id 的新说法取代，不再进上下文。
   * 不物理删除：用户可能想回头看，而且备份要能完整带走。
   */
  supersededBy?: number;
}

/**
 * 大模型服务商（OpenAI Chat Completions 兼容）
 * baseUrl 只填基础地址，如 https://api.deepseek.com；请求时自动拼 /v1/chat/completions
 */
export interface Provider {
  id?: number;
  name: string;         // 服务商名，如 DeepSeek
  baseUrl: string;      // 基础地址
  apiKey: string;       // 密钥（仅存本机）
  selectedModel: string;// 当前选用模型，如 deepseek-chat
  isEnabled: boolean;   // 是否启用（同一时刻只有一个启用）
  createdAt?: number;
  updatedAt?: number;
}

/** 便签 */
export interface NoteItem {
  id?: number;
  title: string;
  content: string;
  tags: string;
  memoryIds: string;    // 关联记忆 id，逗号分隔
  isSyncedToMemory: boolean; // 是否已手动"喂给AI"抽取过记忆
  folder: string;       // 文件夹分类，默认"默认"
  isStarred: boolean;   // 加星
  isPinned: boolean;    // 置顶：列表按置顶优先、再按更新时间排序
  deletedAt: number;    // 回收站：>0 表示已删除的时间戳，0 表示正常
  createdAt: number;
  updatedAt: number;
}

/**
 * 事件记忆（episode）：一段对话被"封存"成的一条叙事。
 *
 * 为什么要有它：memories 里的每条事实是「点」（我叫什么、我不吃什么），
 * 而「我们当时为什么这么定」是「线」。点能靠抽取得到，线只能靠事后总结，
 * 而原来的「近期话题摘要」每轮现算、不落库，聊过 40 条就再也想不起来 ——
 * 超长记忆真正的缺口就在这里。
 *
 * 一条 episode 覆盖一段连续的消息区间（fromMsgId..toMsgId），
 * 用 digest 写清发生了什么、结论是什么、什么还没定；entities/topics 供关键词召回。
 */
export interface EpisodeItem {
  id?: number;
  title: string;        // 10~16 字，列表与检索都用它
  digest: string;       // 3~6 句叙事，≤400 字
  entities: string;     // 涉及的人/项目/文件，逗号分隔
  topics: string;       // 话题标签，逗号分隔
  fromMsgId: number;    // 覆盖区间的起始消息 id（含）
  toMsgId: number;      // 结束消息 id（含）
  fromAt: number;       // 起始时间戳
  toAt: number;         // 结束时间戳
  turns: number;        // 覆盖了几轮用户发言
  factCount: number;    // 期间抽到几条事实（只用于展示）
  source: string;       // auto / sealed（换上下文时强制封存）
  edited: number;       // 用户改过 = 1，此后不再被自动覆盖
  mergedInto: number;   // 合并目标 id，0 = 有效
  createdAt: number;
  updatedAt: number;
}

/** 备份快照：整个数据库的可序列化结构（本地备份与 WebDAV 共用同一份格式） */
export interface BackupSnapshot {
  /** 2 = 含 folders；1 = 旧版 WebDAV 快照（无 folders），导入时按便签里的文件夹反推 */
  version: number;
  exportedAt: number;
  memories: MemoryItem[];
  notes: NoteItem[];
  chatMessages: ChatMessage[];
  /**
   * 文件夹清单（含没有便签的空文件夹）。
   * 只靠 notes.folder 恢复会丢掉空文件夹，用户会发现"备份完少了两个分类"。
   */
  folders?: string[];
  /**
   * 事件记忆。可选：v1/v2 的老快照没有这个字段，
   * 导入时按「没有事件」处理，不能因此判定快照损坏。
   */
  episodes?: EpisodeItem[];
}

/**
 * 对话附件。
 * kind 决定渲染方式与进请求的方式：
 *  - image → 沙箱里一张已压到长边 1568 的 JPEG，按 base64 进请求
 *  - file  → 沙箱里保留原文件，text 是客户端抽好的纯文本，拼进文字部分
 *  - audio → 沙箱里一段录音（当前版本语音只做转文字，此类型预留）
 */
export interface Attachment {
  kind: string;        // image / file / audio
  name: string;        // 原始文件名（气泡里显示）
  mime: string;        // image/jpeg、text/plain …
  size: number;        // 处理后字节数（用于展示与限额判断）
  path: string;        // 沙箱绝对路径；文件类为原始副本
  thumbPath?: string;  // 图片的 240 长边缩略图（老数据没有这个字段，渲染处要回落到 path）
  width: number;       // 图片像素宽（其它类型为 0）
  height: number;      // 图片像素高
  text: string;        // 文件抽出的正文；语音转写结果
  duration: number;    // 音频秒数
}

/** 对话消息 */
export interface ChatMessage {
  id?: number;
  role: 'user' | 'assistant';
  content: string;
  usedMemoryIds: string; // 本轮注入的记忆 id
  /**
   * 附件 JSON 数组（Attachment[]）。
   * 默认空串而不是 '[]'：老库里该列全是旧数据的默认值，
   * 空串与 '[]' 都当「没有附件」，解析处统一兜住。
   */
  attachments: string;
  /**
   * 本条回复消耗的 token 数（含输入+输出）。
   * 0 = 没有记录：老消息、服务商没返回 usage、或这条是本地命令回执。
   */
  tokens: number;
  /**
   * 本条回复引用的网页来源（SearchSourceLite[] 的 JSON 数组）。
   *
   * 为什么必须落库：模型按提示词在正文里标 `[1][2]`，这些角标本身没有 URL。
   * 不存来源的话，角标就只是一串没法点的数字 —— 用户看到的正是「[1] 是什么？能点吗？」
   * 存下来之后角标才能点击跳转，消息下方也才能列出「参考来源」。
   * 空串 = 没联网 / 老消息。
   */
  sources: string;
  /**
   * 引用回复：这条消息引用的是哪一段原话（ChatQuote 的 JSON，空串 = 没有引用）。
   *
   * 为什么存整段文本而不是只存被引用消息的 id：消息可以被删（长按删除 / 清空对话），
   * 只存 id 的话那条引用会变成一个指不到任何东西的空壳；存原文，被引用的那条没了也照样读得懂。
   */
  quote: string;
  createdAt: number;
}

/**
 * 引用回复的载荷。
 * role 用来在气泡里区分「引用我自己的」还是「引用 AI 的」——
 * 引用条上的名字在发送那一刻就定下来（AI 昵称之后改了，旧消息里仍是当时的名字，这才是真实的记录）。
 */
export interface ChatQuote {
  role: string;   // user / assistant
  name: string;   // 显示名：我 / AI 昵称
  text: string;   // 被引用的原文（长文在入参时已截断）
}

/**
 * 落库用的精简来源：只留展示与跳转要用的字段。
 * 完整的 SearchSource 带 snippet/body（正文可达 1800 字），几百条消息存下来会白白撑爆库。
 */
export interface SearchSourceLite {
  title: string;
  url: string;
  site: string;
  date: string;
}

/** LLM 抽取出的候选事实 */
export interface ExtractedFact {
  type: string;
  subject: string;
  predicate: string;
  object: string;
  content: string;
  confidence: number;
}
