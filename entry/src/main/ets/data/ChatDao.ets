import { relationalStore } from '@kit.ArkData';
import { MemoryDb, CHAT_LOCAL_MARK } from './MemoryDb';
import { ChatMessage } from '../model/MemoryModel';

const COLS: string[] = [
  'id', 'role', 'content', 'usedMemoryIds', 'attachments', 'tokens', 'sources', 'quote', 'createdAt'
];

/** 对话记录 DAO */
export class ChatDao {
  private db: MemoryDb = MemoryDb.getInstance();

  async insert(msg: ChatMessage): Promise<number> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'role': msg.role,
      'content': msg.content,
      'usedMemoryIds': msg.usedMemoryIds,
      'attachments': msg.attachments,
      'tokens': msg.tokens > 0 ? msg.tokens : 0,
      'sources': msg.sources !== undefined && msg.sources.length > 0 ? msg.sources : '',
      'quote': msg.quote !== undefined && msg.quote.length > 0 ? msg.quote : '',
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
      'attachments': msg.attachments ?? '',
      'tokens': msg.tokens !== undefined && msg.tokens > 0 ? msg.tokens : 0,
      'sources': msg.sources !== undefined && msg.sources.length > 0 ? msg.sources : '',
      'quote': msg.quote !== undefined && msg.quote.length > 0 ? msg.quote : '',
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
   * 取「早于某条」的一段（向上翻页）。返回时间正序，便于直接插到列表头部。
   *
   * 用 createdAt 而不是 offset 分页：offset 在插入新消息后会整体错位，
   * 而「更早于这一条」是稳定的锚点（同一毫秒的极端情况会漏一条，可接受）。
   */
  async listOlder(beforeCreatedAt: number, limit: number = 40): Promise<ChatMessage[]> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('chat_messages');
    predicates.lessThan('createdAt', beforeCreatedAt);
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

  /**
   * 取某个时间点之后的全部消息，**按时间正序**。
   *
   * 与 listRecentSince 的区别：那个是「倒序取最近 N 条再翻回来」，取的是尾部；
   * 事件封存要的是「上次封存之后的一整段」，顺序必须是从头到尾，否则总结出来的
   * 叙事会把因果写反。limit 只作兜底（20 轮 = 40 条，给到 80 足够）。
   */
  async listSince(since: number, limit: number = 80): Promise<ChatMessage[]> {
    await this.db.ready();
    // since <= 0 表示「还没有任何事件」，这时要从**最近的** 80 条开始，
    // 不能从最老的开始：老库里可能有上千条，从头取等于把三年前的对话封成第一条事件。
    if (since <= 0) {
      return await this.listRecent(limit);
    }
    const predicates = new relationalStore.RdbPredicates('chat_messages');
    predicates.greaterThan('createdAt', since);
    predicates.orderByAsc('createdAt').limitAs(limit);
    return await this.queryList(predicates);
  }

  /**
   * 只改附件 JSON（历史图片补缩略图用）。
   *
   * 单独开一个方法而不是复用 insert/restore：那两条会把正文、时间、记忆 id 一起重写，
   * 补一张缩略图不该碰其它列 —— 万一别处正在写，这些字段就是旧值。
   */
  async updateAttachments(id: number, json: string): Promise<void> {
    if (id <= 0) {
      return;
    }
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'attachments': json
    };
    const predicates = new relationalStore.RdbPredicates('chat_messages');
    predicates.equalTo('id', id);
    await this.db.getStore().update(bucket, predicates);
  }

  /**
   * 只补写 token 数（生成结束后拿到服务商 usage 再回填）。
   *
   * 单独开一个方法而不是复用 insert：那会把正文、时间、记忆 id 一起重写，
   * 万一别处正在改这条消息，这些字段就成了旧值。
   */
  async updateTokens(id: number, tokens: number): Promise<void> {
    if (id <= 0 || tokens <= 0) {
      return;
    }
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = { 'tokens': tokens };
    const predicates = new relationalStore.RdbPredicates('chat_messages');
    predicates.equalTo('id', id);
    await this.db.getStore().update(bucket, predicates);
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
    // 老库补列后该单元格是空串（不是 null），getString 可直接取；个别实现会回 undefined，兜成 ''
    const attRaw: string = rs.getString(rs.getColumnIndex('attachments')) ?? '';
    const srcRaw: string = rs.getString(rs.getColumnIndex('sources')) ?? '';
    // quote 是 1.10 才加的列：老库补列后是空串，个别实现回 undefined，兜成 ''
    const quoteRaw: string = rs.getString(rs.getColumnIndex('quote')) ?? '';
    return {
      id: rs.getLong(rs.getColumnIndex('id')),
      role: role === 'assistant' ? 'assistant' : 'user',
      content: rs.getString(rs.getColumnIndex('content')),
      usedMemoryIds: rs.getString(rs.getColumnIndex('usedMemoryIds')),
      attachments: attRaw,
      tokens: rs.getLong(rs.getColumnIndex('tokens')),
      sources: srcRaw,
      quote: quoteRaw,
      createdAt: rs.getLong(rs.getColumnIndex('createdAt'))
    };
  }
}
