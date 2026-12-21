import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Logger } from '../common/Logger';

const TAG: string = 'MemoryDb';
const DB_NAME: string = 'memory_mate.db';

/**
 * 「本地命令消息」在 chat_messages.usedMemoryIds 里的标记。
 *
 * 为什么要标：命令消息（记住…／查看记忆／换个新上下文）和它那一行本地回执，
 * 内容要么已经落成记忆、要么是本地拼出来的提示语。如果照常拼进 prompt，
 * 同一句话会在「用户画像」「原话摘要」「最近对话」「相关旧事」里出现三四次，
 * 既白烧 token，也会把已经删掉的记忆又"说"回给模型。带上这个标记就不再进上下文。
 *
 * 定义放在这里（而不是 MemoryService）是因为 ChatDao 也要在 SQL 层过滤它：
 * 检索旧对话时若漏掉这个条件，命令原文仍会从「相关旧事」段漏回 prompt。
 */
export const CHAT_LOCAL_MARK: string = '#local';

/** 建表 SQL —— 三张表：记忆 / 便签 / 对话 */
const CREATE_MEMORIES: string = `
CREATE TABLE IF NOT EXISTS memories (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type TEXT NOT NULL DEFAULT 'profile',
  subject TEXT NOT NULL DEFAULT '我',
  predicate TEXT NOT NULL DEFAULT '',
  object TEXT NOT NULL DEFAULT '',
  content TEXT NOT NULL,
  confidence REAL NOT NULL DEFAULT 0.8,
  source TEXT NOT NULL DEFAULT 'manual',
  sourceId INTEGER NOT NULL DEFAULT 0,
  tags TEXT NOT NULL DEFAULT '',
  embedding TEXT NOT NULL DEFAULT '',
  createdAt INTEGER NOT NULL,
  updatedAt INTEGER NOT NULL,
  accessCount INTEGER NOT NULL DEFAULT 0,
  supersededBy INTEGER NOT NULL DEFAULT 0
)`;

const CREATE_NOTES: string = `
CREATE TABLE IF NOT EXISTS notes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL DEFAULT '',
  content TEXT NOT NULL,
  tags TEXT NOT NULL DEFAULT '',
  memoryIds TEXT NOT NULL DEFAULT '',
  isSyncedToMemory INTEGER NOT NULL DEFAULT 0,
  folder TEXT NOT NULL DEFAULT '默认',
  isStarred INTEGER NOT NULL DEFAULT 0,
  isPinned INTEGER NOT NULL DEFAULT 0,
  deletedAt INTEGER NOT NULL DEFAULT 0,
  createdAt INTEGER NOT NULL,
  updatedAt INTEGER NOT NULL
)`;

const CREATE_CHAT: string = `
CREATE TABLE IF NOT EXISTS chat_messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  role TEXT NOT NULL,
  content TEXT NOT NULL,
  usedMemoryIds TEXT NOT NULL DEFAULT '',
  attachments TEXT NOT NULL DEFAULT '',
  tokens INTEGER NOT NULL DEFAULT 0,
  sources TEXT NOT NULL DEFAULT '',
  quote TEXT NOT NULL DEFAULT '',
  createdAt INTEGER NOT NULL
)`;

/**
 * 事件记忆表（1.04 episode 层）。
 *
 * 一句话：把「一段对话讲了什么」落库，而不是每轮临时从最近 40 条里挑原话。
 * 没有这张表时，"近期话题摘要"算完就扔，聊过 40 条后早期讨论再也回不来。
 *
 * mergedInto 现在恒为 0（不做自动合并），字段先留着：
 * 以后要合并两条事件时，删掉原记录会让引用悬空，改成标记更安全。
 */
const CREATE_EPISODES: string = `
CREATE TABLE IF NOT EXISTS episodes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL DEFAULT '',
  digest TEXT NOT NULL,
  entities TEXT NOT NULL DEFAULT '',
  topics TEXT NOT NULL DEFAULT '',
  fromMsgId INTEGER NOT NULL DEFAULT 0,
  toMsgId INTEGER NOT NULL DEFAULT 0,
  fromAt INTEGER NOT NULL,
  toAt INTEGER NOT NULL,
  turns INTEGER NOT NULL DEFAULT 0,
  factCount INTEGER NOT NULL DEFAULT 0,
  source TEXT NOT NULL DEFAULT 'auto',
  edited INTEGER NOT NULL DEFAULT 0,
  mergedInto INTEGER NOT NULL DEFAULT 0,
  createdAt INTEGER NOT NULL,
  updatedAt INTEGER NOT NULL
)`;

const IDX_EPISODE_TIME: string = 'CREATE INDEX IF NOT EXISTS idx_episode_time ON episodes(fromAt DESC)';

/** 服务商表：支持多服务商管理，同一时刻只有一个 isEnabled=1 */
const CREATE_PROVIDERS: string = `
CREATE TABLE IF NOT EXISTS providers (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  baseUrl TEXT NOT NULL DEFAULT '',
  apiKey TEXT NOT NULL DEFAULT '',
  selectedModel TEXT NOT NULL DEFAULT '',
  isEnabled INTEGER NOT NULL DEFAULT 0,
  createdAt INTEGER NOT NULL,
  updatedAt INTEGER NOT NULL
)`;

/** 文件夹表：便签文件夹独立存储，支持空文件夹与重命名 */
const CREATE_FOLDERS: string = `
CREATE TABLE IF NOT EXISTS folders (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  createdAt INTEGER NOT NULL
)`;

/**
 * 外部信息源（1.21 P0）。
 *
 * 为什么单独建表而不是塞进 notes：notes 是「我写的」，这些是「AI 替我读的」，
 * 两者的生命周期、检索资格、展示位置都不同；混在一张表里，备份、清空、检索
 * 三处都要靠 source 字段分叉，迟早漏一个分支。宁可多两张表。
 */
const CREATE_FEEDS: string = `
CREATE TABLE IF NOT EXISTS feeds (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  url TEXT NOT NULL UNIQUE,
  title TEXT NOT NULL DEFAULT '',
  site TEXT NOT NULL DEFAULT '',
  enabled INTEGER NOT NULL DEFAULT 1,
  lastFetchAt INTEGER NOT NULL DEFAULT 0,
  lastItemAt INTEGER NOT NULL DEFAULT 0,
  failCount INTEGER NOT NULL DEFAULT 0,
  lastError TEXT NOT NULL DEFAULT '',
  createdAt INTEGER NOT NULL,
  updatedAt INTEGER NOT NULL
)`;

/**
 * 抓到的条目。
 *
 * link 允许为空吗？允许落库，但**不会成卡**：没有原文可点就不许给结论，
 * 否则模型一句话就能造出一条「某公司发布了 X」，用户无从核对。
 * guid 加唯一索引：同一个源反复抓，靠它挡住重复插入（不靠时间去重）。
 */
const CREATE_FEED_ITEMS: string = `
CREATE TABLE IF NOT EXISTS feed_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  feedId INTEGER NOT NULL DEFAULT 0,
  guid TEXT NOT NULL DEFAULT '',
  title TEXT NOT NULL DEFAULT '',
  link TEXT NOT NULL DEFAULT '',
  summary TEXT NOT NULL DEFAULT '',
  content TEXT NOT NULL DEFAULT '',
  publishedAt INTEGER NOT NULL DEFAULT 0,
  fetchedAt INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'new',
  score REAL NOT NULL DEFAULT 0,
  gist TEXT NOT NULL DEFAULT '',
  why TEXT NOT NULL DEFAULT '',
  tags TEXT NOT NULL DEFAULT '',
  readAt INTEGER NOT NULL DEFAULT 0
)`;

/**
 * 源库（1.24）：用户可编辑的「候选源目录」。
 *
 * 1.21 时它是一份打包的 json（rawfile/feeds_catalog.json），只读 ——
 * 用户要改名、换分类、删源、导入 OPML 全都做不到。现在搬进库里：
 * 首次使用从 json 铺底，之后归用户所有。folders 没有单独的表，
 * 分类就是这一列的取值 —— 空文件夹没有意义，也不该在列表里留一个空壳。
 */
const CREATE_FEED_LIB: string = `
CREATE TABLE IF NOT EXISTS feed_lib (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  folder TEXT NOT NULL DEFAULT '未分类',
  title TEXT NOT NULL DEFAULT '',
  url TEXT NOT NULL UNIQUE,
  sort INTEGER NOT NULL DEFAULT 0,
  createdAt INTEGER NOT NULL,
  updatedAt INTEGER NOT NULL
)`;

/**
 * 个人兴趣（1.24）：用户在「AI 的视野」里自己写的关注范围（如「AI」「财经资讯」）。
 *
 * 为什么不复用记忆里的偏好：记忆是 AI 自己抽的、会被覆盖、会衰减；
 * 这里是用户对「读什么」的直接指令，必须稳定、可见、可删 —— 两套生命周期不能混。
 */
const CREATE_FEED_INTERESTS: string = `
CREATE TABLE IF NOT EXISTS feed_interests (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  text TEXT NOT NULL UNIQUE,
  kind TEXT NOT NULL DEFAULT 'tag',
  createdAt INTEGER NOT NULL
)`;

const IDX_FEED_LIB_FOLDER: string = 'CREATE INDEX IF NOT EXISTS idx_feed_lib_folder ON feed_lib(folder)';
const IDX_MEM_TYPE: string = 'CREATE INDEX IF NOT EXISTS idx_mem_type ON memories(type)';
const IDX_MEM_UPDATED: string = 'CREATE INDEX IF NOT EXISTS idx_mem_updated ON memories(updatedAt DESC)';
const IDX_CHAT_TIME: string = 'CREATE INDEX IF NOT EXISTS idx_chat_time ON chat_messages(createdAt DESC)';
const IDX_FEED_GUID: string = 'CREATE UNIQUE INDEX IF NOT EXISTS idx_feed_guid ON feed_items(feedId, guid)';
const IDX_FEED_STATUS: string = 'CREATE INDEX IF NOT EXISTS idx_feed_status ON feed_items(status, publishedAt DESC)';

/**
 * 数据库单例：负责建库建表，对外暴露 RdbStore。
 */
export class MemoryDb {
  private static instance: MemoryDb = new MemoryDb();
  private store: relationalStore.RdbStore | undefined = undefined;
  private initPromise: Promise<void> | undefined = undefined;

  static getInstance(): MemoryDb {
    return MemoryDb.instance;
  }

  /** 幂等初始化：多处调用只建一次表 */
  init(context: common.Context): Promise<void> {
    if (this.initPromise) {
      return this.initPromise;
    }
    this.initPromise = this.doInit(context);
    return this.initPromise;
  }

  private async doInit(context: common.Context): Promise<void> {
    const config: relationalStore.StoreConfig = {
      name: DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S2,
      encrypt: true
    };
    this.store = await relationalStore.getRdbStore(context, config);
    const sqls: string[] = [
      CREATE_MEMORIES,
      CREATE_NOTES,
      CREATE_CHAT,
      CREATE_EPISODES,
      CREATE_PROVIDERS,
      CREATE_FOLDERS,
      CREATE_FEEDS,
      CREATE_FEED_ITEMS,
      CREATE_FEED_LIB,
      CREATE_FEED_INTERESTS,
      IDX_MEM_TYPE,
      IDX_MEM_UPDATED,
      IDX_CHAT_TIME,
      IDX_EPISODE_TIME,
      IDX_FEED_GUID,
      IDX_FEED_STATUS,
      IDX_FEED_LIB_FOLDER
    ];
    for (const sql of sqls) {
      await this.store.executeSql(sql);
    }
    // 版本迁移：老库缺列时平滑补上；新库已含该列时 ALTER 会报重复，忽略即可。
    const migrations: string[] = [
      'ALTER TABLE notes ADD COLUMN isSyncedToMemory INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE notes ADD COLUMN folder TEXT NOT NULL DEFAULT \'默认\'',
      'ALTER TABLE notes ADD COLUMN isStarred INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE notes ADD COLUMN deletedAt INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE notes ADD COLUMN isPinned INTEGER NOT NULL DEFAULT 0',
      // 1.04：对话附件。默认空串 = 无附件，与 '[]' 等价处理
      'ALTER TABLE chat_messages ADD COLUMN attachments TEXT NOT NULL DEFAULT \'\'',
      // 1.08：本条回复消耗的 token 数。0 = 没记录（老消息 / 服务商没给 usage / 本地命令回执）
      'ALTER TABLE chat_messages ADD COLUMN tokens INTEGER NOT NULL DEFAULT 0',
      // 1.09：本条回复引用的网页来源 JSON。没有它，正文里的 [1][2] 角标就只是一串点不动的数字
      'ALTER TABLE chat_messages ADD COLUMN sources TEXT NOT NULL DEFAULT \'\'',
      // 1.10：引用回复的原文 JSON。空串 = 没有引用（老消息全是空串）
      'ALTER TABLE chat_messages ADD COLUMN quote TEXT NOT NULL DEFAULT \'\'',
      // 1.16：被哪条新说法覆盖（0 = 有效）。老库补 0 即「全部有效」，行为不变
      'ALTER TABLE memories ADD COLUMN supersededBy INTEGER NOT NULL DEFAULT 0',
      // 1.25：抓到的正文前 800 字（喂精读用）。空串 = 没抓（摘要够长或抓取失败）
      'ALTER TABLE feed_items ADD COLUMN content TEXT NOT NULL DEFAULT \'\'',
      // 1.26：兴趣的近义词（逗号分隔，模型展开）。空串 = 还没展开 / 展开失败
      // 本地打分是字面子串匹配，写「AI」命中不到「人工智能」「大模型」，这一列补的就是这个
      'ALTER TABLE feed_interests ADD COLUMN aliases TEXT NOT NULL DEFAULT \'\'',
      // 1.34：兴趣类型 tag（关注词）/ rule（一句话订阅规则）。老数据默认 tag
      'ALTER TABLE feed_interests ADD COLUMN kind TEXT NOT NULL DEFAULT \'tag\''
    ];
    for (const sql of migrations) {
      try {
        await this.store.executeSql(sql);
      } catch (e) {
        Logger.info(TAG, '字段已存在，跳过迁移');
      }
    }
    // 确保默认文件夹存在
    try {
      await this.store.executeSql("INSERT OR IGNORE INTO folders(name, createdAt) VALUES('默认', ?)", [Date.now()]);
    } catch (e) {
      Logger.info(TAG, '默认文件夹已存在');
    }
    Logger.info(TAG, '数据库初始化完成：memories / notes / chat_messages / episodes / providers / folders / feeds / feed_items / feed_lib / feed_interests');
  }

  /** 获取 store；若尚未初始化则抛错（正常启动流程下不会触发） */
  getStore(): relationalStore.RdbStore {
    if (!this.store) {
      throw new Error('数据库未初始化');
    }
    return this.store;
  }

  /**
   * 等待初始化完成。直接返回同一个 Promise，不包 async/await：
   * 包一层 await 在静态检查里会被判成「await 非 Promise」，而且多一次微任务。
   */
  ready(): Promise<void> {
    const pending: Promise<void> | undefined = this.initPromise;
    return pending !== undefined ? pending : Promise.resolve();
  }

  /** 执行一条不返回结果集的 SQL（恢复备份时清表用，避免逐表走 DAO 反复广播刷新事件） */
  async exec(sql: string): Promise<void> {
    await this.ready();
    await this.getStore().executeSql(sql);
  }

  /**
   * 事务包装：任何一步抛错都整体回滚。
   *
   * 恢复备份是「先清空再逐条写回」，之前没有事务，中途失败会留下一个半空的库 ——
   * 原数据已经被删掉，快照文件还在但用户已经以为数据丢了。有事务至少能退回恢复前的状态。
   */
  async transaction(work: () => Promise<void>): Promise<void> {
    await this.ready();
    const store: relationalStore.RdbStore = this.getStore();
    store.beginTransaction();
    try {
      await work();
      store.commit();
    } catch (e) {
      store.rollBack();
      throw e as Error;
    }
  }
}
