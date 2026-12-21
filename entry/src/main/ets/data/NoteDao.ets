import { relationalStore } from '@kit.ArkData';
import { MemoryDb } from './MemoryDb';
import { NoteItem } from '../model/MemoryModel';

const COLS: string[] = [
  'id', 'title', 'content', 'tags', 'memoryIds', 'isSyncedToMemory',
  'folder', 'isStarred', 'isPinned', 'deletedAt', 'createdAt', 'updatedAt'
];

/** 便签表 DAO（支持文件夹、加星、回收站） */
export class NoteDao {
  private db: MemoryDb = MemoryDb.getInstance();

  private toBucket(item: NoteItem, withTime: boolean): relationalStore.ValuesBucket {
    const bucket: relationalStore.ValuesBucket = {
      'title': item.title,
      'content': item.content,
      'tags': item.tags,
      'memoryIds': item.memoryIds,
      'isSyncedToMemory': item.isSyncedToMemory ? 1 : 0,
      'folder': item.folder.length > 0 ? item.folder : '默认',
      'isStarred': item.isStarred ? 1 : 0,
      'isPinned': item.isPinned ? 1 : 0,
      'deletedAt': item.deletedAt
    };
    if (withTime) {
      bucket['createdAt'] = item.createdAt > 0 ? item.createdAt : Date.now();
    }
    bucket['updatedAt'] = Date.now();
    return bucket;
  }

  async insert(item: NoteItem): Promise<number> {
    await this.db.ready();
    return await this.db.getStore().insert('notes', this.toBucket(item, true));
  }

  /**
   * 备份恢复专用：连 id 和时间戳一起写回。
   * 时间戳不能刷新成"现在"，否则恢复后便签按更新时间排序会整体乱掉。
   * 调用方负责包事务（见 MemoryDb.transaction）。
   */
  async restoreFromSnapshot(item: NoteItem): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'title': item.title,
      'content': item.content,
      'tags': item.tags,
      'memoryIds': item.memoryIds,
      'isSyncedToMemory': item.isSyncedToMemory ? 1 : 0,
      'folder': item.folder.length > 0 ? item.folder : '默认',
      'isStarred': item.isStarred ? 1 : 0,
      'isPinned': item.isPinned ? 1 : 0,
      'deletedAt': item.deletedAt,
      'createdAt': item.createdAt > 0 ? item.createdAt : Date.now(),
      'updatedAt': item.updatedAt > 0 ? item.updatedAt : Date.now()
    };
    if (item.id !== undefined && item.id > 0) {
      bucket['id'] = item.id;
    }
    await this.db.getStore().insert('notes', bucket);
  }

  async update(item: NoteItem): Promise<void> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', item.id ?? 0);
    await this.db.getStore().update(this.toBucket(item, false), predicates);
  }

  /** 标记一条便签已喂给 AI，并记录抽取出的记忆 id */
  async markSynced(id: number, memoryIds: string): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'memoryIds': memoryIds,
      'isSyncedToMemory': 1,
      'updatedAt': Date.now()
    };
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', id);
    await this.db.getStore().update(bucket, predicates);
  }

  /**
   * 直接设置同步状态与关联记忆 id。
   * 用于关联记忆被删掉后收敛：剩余 0 条就复位成「未喂给 AI」，按钮才会变回「喂给 AI」。
   */
  async setSyncState(id: number, synced: boolean, memoryIds: string): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'memoryIds': memoryIds,
      'isSyncedToMemory': synced ? 1 : 0,
      'updatedAt': Date.now()
    };
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', id);
    await this.db.getStore().update(bucket, predicates);
  }

  /** 切换加星状态 */
  async setStarred(id: number, starred: boolean): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = { 'isStarred': starred ? 1 : 0 };
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', id);
    await this.db.getStore().update(bucket, predicates);
  }

  /** 切换置顶状态（置顶便签排在列表最前） */
  async setPinned(id: number, pinned: boolean): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'isPinned': pinned ? 1 : 0,
      'updatedAt': Date.now()
    };
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', id);
    await this.db.getStore().update(bucket, predicates);
  }

  /** 移动到指定文件夹 */
  async setFolder(id: number, folder: string): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = { 'folder': folder };
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', id);
    await this.db.getStore().update(bucket, predicates);
  }

  /** 移入回收站（软删除） */
  async moveToTrash(id: number): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'deletedAt': Date.now(),
      'updatedAt': Date.now()
    };
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', id);
    await this.db.getStore().update(bucket, predicates);
  }

  /** 从回收站恢复 */
  async restore(id: number): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'deletedAt': 0,
      'updatedAt': Date.now()
    };
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', id);
    await this.db.getStore().update(bucket, predicates);
  }

  /** 彻底删除 */
  async delete(id: number): Promise<void> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', id);
    await this.db.getStore().delete(predicates);
  }

  /** 清空全部便签（从云端恢复时用） */
  async clearAll(): Promise<void> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.greaterThan('id', 0);
    await this.db.getStore().delete(predicates);
  }

  /** 清空回收站 */
  async emptyTrash(): Promise<void> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.greaterThan('deletedAt', 0);
    await this.db.getStore().delete(predicates);
  }

  /** 一键清空记忆后，把所有便签的同步状态复位，允许重新喂给 AI */
  async resetAllSynced(): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'memoryIds': '',
      'isSyncedToMemory': 0
    };
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.greaterThan('id', 0);
    await this.db.getStore().update(bucket, predicates);
  }

  async getById(id: number): Promise<NoteItem | undefined> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', id);
    const rs = await this.db.getStore().query(predicates, COLS);
    let result: NoteItem | undefined = undefined;
    if (rs.goToFirstRow()) {
      result = this.rowToItem(rs);
    }
    rs.close();
    return result;
  }

  /** 正常便签（排除回收站） */
  async listAll(limit: number = 200): Promise<NoteItem[]> {
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('deletedAt', 0).orderByDesc('isPinned').orderByDesc('updatedAt').limitAs(limit);
    return await this.queryList(predicates);
  }

  /** 指定文件夹的正常便签 */
  async listByFolder(folder: string, limit: number = 200): Promise<NoteItem[]> {
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('deletedAt', 0).and().equalTo('folder', folder)
      .orderByDesc('isPinned').orderByDesc('updatedAt').limitAs(limit);
    return await this.queryList(predicates);
  }

  /** 加星便签 */
  async listStarred(limit: number = 200): Promise<NoteItem[]> {
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('deletedAt', 0).and().equalTo('isStarred', 1)
      .orderByDesc('isPinned').orderByDesc('updatedAt').limitAs(limit);
    return await this.queryList(predicates);
  }

  /** 回收站 */
  async listTrash(limit: number = 200): Promise<NoteItem[]> {
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.greaterThan('deletedAt', 0).orderByDesc('deletedAt').limitAs(limit);
    return await this.queryList(predicates);
  }

  /** 所有出现过的文件夹名（去重） */
  async listFolders(): Promise<string[]> {
    const items: NoteItem[] = await this.listAll(1000);
    const set: Set<string> = new Set<string>();
    for (const item of items) {
      set.add(item.folder.length > 0 ? item.folder : '默认');
    }
    return Array.from(set);
  }

  /** 搜索便签标题或正文（排除回收站） */
  async search(keyword: string, limit: number = 50): Promise<NoteItem[]> {
    const kw: string = '%' + keyword + '%';
    const predicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('deletedAt', 0).and().like('title', kw)
      .or().like('content', kw).orderByDesc('isPinned').orderByDesc('updatedAt').limitAs(limit);
    return await this.queryList(predicates);
  }

  private async queryList(predicates: relationalStore.RdbPredicates): Promise<NoteItem[]> {
    await this.db.ready();
    const rs = await this.db.getStore().query(predicates, COLS);
    const result: NoteItem[] = [];
    while (rs.goToNextRow()) {
      result.push(this.rowToItem(rs));
    }
    rs.close();
    return result;
  }

  private rowToItem(rs: relationalStore.ResultSet): NoteItem {
    return {
      id: rs.getLong(rs.getColumnIndex('id')),
      title: rs.getString(rs.getColumnIndex('title')),
      content: rs.getString(rs.getColumnIndex('content')),
      tags: rs.getString(rs.getColumnIndex('tags')),
      memoryIds: rs.getString(rs.getColumnIndex('memoryIds')),
      isSyncedToMemory: rs.getLong(rs.getColumnIndex('isSyncedToMemory')) === 1,
      folder: rs.getString(rs.getColumnIndex('folder')),
      isStarred: rs.getLong(rs.getColumnIndex('isStarred')) === 1,
      isPinned: rs.getLong(rs.getColumnIndex('isPinned')) === 1,
      deletedAt: rs.getLong(rs.getColumnIndex('deletedAt')),
      createdAt: rs.getLong(rs.getColumnIndex('createdAt')),
      updatedAt: rs.getLong(rs.getColumnIndex('updatedAt'))
    };
  }
}
