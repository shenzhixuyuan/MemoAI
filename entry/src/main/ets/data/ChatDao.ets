import { relationalStore } from '@kit.ArkData';
import { MemoryDb, CHAT_LOCAL_MARK } from './MemoryDb';
import { ChatMessage } from '../model/MemoryModel';

const COLS: string[] = ['id', 'role', 'content', 'usedMemoryIds', 'createdAt'];

/** 对话记录 DAO */
export class ChatDao {
  private db: MemoryDb = MemoryDb.getInstance();

  async insert(msg: ChatMessage): Promise<number> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'role': msg.role,
      'content': msg.content,
      'usedMemoryIds': msg.usedMemoryIds,
      'createdAt': msg.createdAt > 0 ? msg.createdAt : Date.now()
    };
    return await this.db.getStore().insert('chat_messages', bucket);
  }

  /** 备份恢复专用：连 id 与时间一起写回，保证会话顺序和「来源#id」引用不变 */
  async restore(msg: ChatMessage): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'role': msg.role,
      'content': msg.content,
      'usedMemoryIds': msg.usedMemoryIds,
      'createdAt': msg.createdAt > 0 ? msg.createdAt : Date.now()
    };
    if (msg.id !== undefined && msg.id > 0) {
      bucket['id'] = msg.id;
    }
    await this.db.getStore().insert('chat_messages', bucket);
  }

  /** 取最近 N 条（返回顺序为时间正序，便于直接渲染） */
  async listRecent(limit: number = 40): Promise<ChatMessage[]> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('chat_messages');
    predicates.orderByDesc('createdAt').limitAs(limit);
    const rs = await this.db.getStore().query(predicates, COLS);
    const temp: ChatMessage[] = [];
    while (rs.goToNextRow()) {
      temp.push(this.rowToItem(rs));
    }
    rs.close();
    return temp.reverse();
  }

  /**
   * 取「当前上下文起点之后」的最近 N 条。
   * 用户说过「换个新上下文」后，边界之前的消息不能再进 history / 近期对话摘要。
   */
  async listRecentSince(limit: number, since: number): Promise<ChatMessage[]> {
    if (since <= 0) {
      return await this.listRecent(limit);
    }
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('chat_messages');
    predicates.greaterThanOrEqualTo('createdAt', since);
    predicates.orderByDesc('createdAt').limitAs(limit);
    const rs = await this.db.getStore().query(predicates, COLS);
    const temp: ChatMessage[] = [];
    while (rs.goToNextRow()) {
      temp.push(this.rowToItem(rs));
    }
    rs.close();
    return temp.reverse();
  }

  /**
   * 按关键词做并集粗筛（供记忆检索用）。
   * 真正的打分与预算裁剪在 MemoryPolicy.rankHits 里做，这里只负责捞出候选事件。
   */
  async searchByTerms(terms: string[], limit: number = 60, since: number = 0): Promise<ChatMessage[]> {
    await this.db.ready();
    if (terms.length === 0) {
      return [];
    }
    const predicates = new relationalStore.RdbPredicates('chat_messages');
    // 关键词这一组必须用括号包住：SQL 里 AND 的优先级高于 OR，
    // 不包成 (a OR b OR c) AND … 的话，后面的时间边界和「排除本地命令」都只会约束最后一个 like 条件，
    // 前几个关键词命中的消息可以绕过边界 —— 「换个新上下文」之后就等于没换。
    predicates.beginWrap();
    for (let i: number = 0; i < terms.length && i < 24; i++) {
      const kw: string = '%' + terms[i] + '%';
      if (i === 0) {
        predicates.like('content', kw);
      } else {
        predicates.or().like('content', kw);
      }
    }
    predicates.endWrap();
    if (since > 0) {
      predicates.and().greaterThanOrEqualTo('createdAt', since);
    }
    // 命令原文（记住…／查看记忆／换上下文）和它们的本地回执不进检索：
    // 内容已经落成记忆，再从「相关旧事」段漏回 prompt 就是同一句话注入两遍
    predicates.and().notEqualTo('usedMemoryIds', CHAT_LOCAL_MARK);
    predicates.orderByDesc('createdAt').limitAs(limit);
    return await this.queryList(predicates);
  }

  /** 取最近 N 条事件，供抽取式摘要使用（正序） */
  async recentEvents(limit: number = 40): Promise<ChatMessage[]> {
    return await this.listRecent(limit);
  }

  /** 删除单条对话（长按消息用）；流式未落库的消息 id 为 0，此时只删内存不报错 */
  async deleteById(id: number): Promise<void> {
    if (id <= 0) {
      return;
    }
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('chat_messages');
    predicates.equalTo('id', id);
    await this.db.getStore().delete(predicates);
  }

  /**
   * 清空全部对话。
   *
   * 用直接 SQL 而不是 delete(predicates)：这里是"一张表全清"，SQL 语句没有任何条件可写错，
   * 也不会因为谓词条件在版本间行为差异而漏删。恢复备份时的整表 DELETE 走的也是同一句。
   */
  async clear(): Promise<void> {
    await this.db.ready();
    await this.db.exec('DELETE FROM chat_messages');
  }

  private async queryList(predicates: relationalStore.RdbPredicates): Promise<ChatMessage[]> {
    const rs = await this.db.getStore().query(predicates, COLS);
    const result: ChatMessage[] = [];
    while (rs.goToNextRow()) {
      result.push(this.rowToItem(rs));
    }
    rs.close();
    return result;
  }

  private rowToItem(rs: relationalStore.ResultSet): ChatMessage {
    const role: string = rs.getString(rs.getColumnIndex('role'));
    return {
      id: rs.getLong(rs.getColumnIndex('id')),
      role: role === 'assistant' ? 'assistant' : 'user',
      content: rs.getString(rs.getColumnIndex('content')),
      usedMemoryIds: rs.getString(rs.getColumnIndex('usedMemoryIds')),
      createdAt: rs.getLong(rs.getColumnIndex('createdAt'))
    };
  }
}
