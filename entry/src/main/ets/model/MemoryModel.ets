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
  tags: string;         // 逗号分隔
  embedding: string;    // 向量（JSON 数组字符串，第一阶段可空）
  createdAt: number;
  updatedAt: number;
  accessCount: number;  // 召回命中次数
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
}

/** 对话消息 */
export interface ChatMessage {
  id?: number;
  role: 'user' | 'assistant';
  content: string;
  usedMemoryIds: string; // 本轮注入的记忆 id
  createdAt: number;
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
