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
  accessCount INTEGER NOT NULL DEFAULT 0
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
  createdAt INTEGER NOT NULL
)`;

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

const IDX_MEM_TYPE: string = 'CREATE INDEX IF NOT EXISTS idx_mem_type ON memories(type)';
const IDX_MEM_UPDATED: string = 'CREATE INDEX IF NOT EXISTS idx_mem_updated ON memories(updatedAt DESC)';
const IDX_CHAT_TIME: string = 'CREATE INDEX IF NOT EXISTS idx_chat_time ON chat_messages(createdAt DESC)';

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
      CREATE_PROVIDERS,
      CREATE_FOLDERS,
      IDX_MEM_TYPE,
      IDX_MEM_UPDATED,
      IDX_CHAT_TIME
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
      'ALTER TABLE notes ADD COLUMN isPinned INTEGER NOT NULL DEFAULT 0'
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
    Logger.info(TAG, '数据库初始化完成：memories / notes / chat_messages / providers / folders');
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
