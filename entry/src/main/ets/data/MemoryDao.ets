import { relationalStore } from '@kit.ArkData';
import { MemoryDb } from './MemoryDb';
import { MemoryItem, MemoryType } from '../model/MemoryModel';
import { Logger } from '../common/Logger';
import { Events } from '../common/Events';

const TAG: string = 'MemoryDao';
const COLS: string[] = [
  'id', 'type', 'subject', 'predicate', 'object', 'content', 'confidence',
  'source', 'sourceId', 'tags', 'embedding', 'createdAt', 'updatedAt', 'accessCount'
];

/** 进 SQL 的词元上限：2-gram 后再多，OR 条件会膨胀得没意义 */
const RECALL_TERM_CAP: number = 12;
/** 批量自增的分片大小，避免一条 SQL 绑定参数过多 */
const BUMP_CHUNK: number = 100;

/** 召回打分中间结构 */
interface ScoredMemory {
  item: MemoryItem;
  score: number;
}

/** 记忆表 DAO：增删改查 + 关键词召回 */
export class MemoryDao {
  private db: MemoryDb = MemoryDb.getInstance();

  /** 新增一条记忆，返回自增 id */
  async insert(item: MemoryItem): Promise<number> {
    await this.db.ready();
    const now: number = Date.now();
    const bucket: relationalStore.ValuesBucket = {
      'type': item.type,
      'subject': item.subject,
      'predicate': item.predicate,
      'object': item.object,
      'content': item.content,
      'confidence': item.confidence,
      'source': item.source,
      'sourceId': item.sourceId,
      'tags': item.tags,
      'embedding': item.embedding ?? '',
      'createdAt': item.createdAt > 0 ? item.createdAt : now,
      'updatedAt': now,
      'accessCount': item.accessCount
    };
    const id: number = await this.db.getStore().insert('memories', bucket);
    Events.notifyMemoryChanged(); // 让「我的记忆」列表立即刷新，不用等重启
    return id;
  }

  /** 更新已有记忆的事实字段与时间戳 */
  async update(item: MemoryItem): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'type': item.type,
      'subject': item.subject,
      'predicate': item.predicate,
      'object': item.object,
      'content': item.content,
      'confidence': item.confidence,
      'source': item.source,
      'sourceId': item.sourceId,
      'tags': item.tags,
      'embedding': item.embedding ?? '',
      'updatedAt': Date.now()
    };
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.equalTo('id', item.id ?? 0);
    await this.db.getStore().update(bucket, predicates);
    Events.notifyMemoryChanged();
  }

  /**
   * 备份恢复专用：连 id 一起写回。
   *
   * 普通 insert 不写 id，恢复时 id 会被重新分配；而 notes.memoryIds 里存的是**旧 id**，
   * 于是恢复完所有便签的「已记住 N 条」链接都会指向别的记忆（或直接悬空）。
   * 这里保留原 id / createdAt / updatedAt，恢复出来的库与备份时逐字段一致。
   * 调用方负责包事务（见 MemoryDb.transaction）。
   */
  async restore(item: MemoryItem): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'type': item.type,
      'subject': item.subject,
      'predicate': item.predicate,
      'object': item.object,
      'content': item.content,
      'confidence': item.confidence,
      'source': item.source,
      'sourceId': item.sourceId,
      'tags': item.tags,
      'embedding': item.embedding ?? '',
      'createdAt': item.createdAt > 0 ? item.createdAt : Date.now(),
      'updatedAt': item.updatedAt > 0 ? item.updatedAt : Date.now(),
      'accessCount': item.accessCount
    };
    if (item.id !== undefined && item.id > 0) {
      bucket['id'] = item.id;
    }
    await this.db.getStore().insert('memories', bucket);
  }

  /** 删除一条记忆 */
  async delete(id: number): Promise<void> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.equalTo('id', id);
    await this.db.getStore().delete(predicates);
    Events.notifyMemoryChanged();
  }

  /** 清空全部记忆（一键清空用） */
  async clearAll(): Promise<void> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.greaterThan('id', 0);
    await this.db.getStore().delete(predicates);
    Events.notifyMemoryChanged();
  }

  /** 精确查找同主体+关系+值的记忆（用于去重 / 冲突消解） */
  async findSame(subject: string, predicate: string, object: string): Promise<MemoryItem | undefined> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.equalTo('subject', subject).and().equalTo('predicate', predicate).and().equalTo('object', object);
    const rs = await this.db.getStore().query(predicates, COLS);
    let result: MemoryItem | undefined = undefined;
    if (rs.goToFirstRow()) {
      result = this.rowToItem(rs);
    }
    rs.close();
    return result;
  }

  /** 按正文精确查找（"记住XXX"快路径去重，避免存两条一模一样的） */
  async findByContent(content: string): Promise<MemoryItem | undefined> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.equalTo('content', content);
    const rs = await this.db.getStore().query(predicates, COLS);
    let result: MemoryItem | undefined = undefined;
    if (rs.goToFirstRow()) {
      result = this.rowToItem(rs);
    }
    rs.close();
    return result;
  }

  /** 按 id 取一条 */
  async getById(id: number): Promise<MemoryItem | undefined> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.equalTo('id', id);
    const rs = await this.db.getStore().query(predicates, COLS);
    let result: MemoryItem | undefined = undefined;
    if (rs.goToFirstRow()) {
      result = this.rowToItem(rs);
    }
    rs.close();
    return result;
  }

  /** 按 id 列表取（逗号分隔字符串） */
  async getByIds(idStr: string): Promise<MemoryItem[]> {
    const result: MemoryItem[] = [];
    if (!idStr || idStr.length === 0) {
      return result;
    }
    const ids: number[] = idStr.split(',').filter((s: string) => s.length > 0).map((s: string): number => Number(s));
    for (const id of ids) {
      const item = await this.getById(id);
      if (item) {
        result.push(item);
      }
    }
    return result;
  }

  /** 全部记忆，按更新时间倒序 */
  async listAll(limit: number = 200): Promise<MemoryItem[]> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.orderByDesc('updatedAt').limitAs(limit);
    return await this.queryList(predicates);
  }

  /** 按类型查询 */
  async listByType(type: MemoryType | string, limit: number = 100): Promise<MemoryItem[]> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.equalTo('type', type).orderByDesc('updatedAt').limitAs(limit);
    return await this.queryList(predicates);
  }

  /**
   * 记忆总条数。
   * 「查看记忆」要报「我目前记住了 N 条」，不能用列表长度冒充 —— 列表最多取 30 条。
   */
  async count(): Promise<number> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.greaterThan('id', 0);
    const rs = await this.db.getStore().query(predicates, ['id']);
    const rows: number = rs.rowCount;
    rs.close();
    return rows > 0 ? rows : 0;
  }

  /**
   * 关键词召回：在 content / subject / object / tags 中模糊匹配，再按命中词数排序。
   *
   * 传进来的应该是 MemoryPolicy.terms() 分好的 2-gram 词元，不是整句。
   * 整句 LIKE 几乎必然 0 命中（中文长句不会原样出现在记忆里），
   * 这也是「命中次数永远是 0」的直接原因之一。
   *
   * 这里只读、不写计数：召回不等于被使用，谁真正进了 prompt 由 MemoryService 统一结算。
   */
  async recall(terms: string[], limit: number = 8): Promise<MemoryItem[]> {
    await this.db.ready();
    const use: string[] = [];
    for (const raw of terms) {
      const t: string = raw.trim().toLowerCase();
      if (t.length > 0 && use.indexOf(t) < 0 && use.length < RECALL_TERM_CAP) {
        use.push(t);
      }
    }
    if (use.length === 0) {
      return [];
    }
    const predicates = new relationalStore.RdbPredicates('memories');
    for (let i: number = 0; i < use.length; i++) {
      const kw: string = '%' + use[i] + '%';
      if (i === 0) {
        predicates.like('content', kw)
          .or().like('subject', kw)
          .or().like('object', kw)
          .or().like('tags', kw);
      } else {
        predicates.or().like('content', kw)
          .or().like('subject', kw)
          .or().like('object', kw)
          .or().like('tags', kw);
      }
    }
    // 先宽召回再在内存里打分：SQL 只负责粗筛，排序交给命中词数
    predicates.limitAs(Math.max(limit * 6, 60));
    const rows: MemoryItem[] = await this.queryList(predicates);

    const scored: ScoredMemory[] = [];
    // 词元多时要求至少命中两个词，挡掉「的/一下」这类 2-gram 噪声带来的假命中
    const minScore: number = use.length >= 3 ? 2 : 1;
    for (const item of rows) {
      const hay: string = (item.content + ' ' + item.subject + ' ' + item.object + ' ' + item.tags).toLowerCase();
      let score: number = 0;
      for (const t of use) {
        if (hay.indexOf(t) >= 0) {
          score++;
        }
      }
      if (score >= minScore) {
        scored.push({ item: item, score: score } as ScoredMemory);
      }
    }
    scored.sort((a: ScoredMemory, b: ScoredMemory): number => {
      if (b.score !== a.score) {
        return b.score - a.score;
      }
      if (b.item.confidence !== a.item.confidence) {
        return b.item.confidence - a.item.confidence;
      }
      return b.item.updatedAt - a.item.updatedAt;
    });

    const picked: MemoryItem[] = [];
    for (const s of scored) {
      if (picked.length >= limit) {
        break;
      }
      picked.push(s.item);
    }
    return picked;
  }

  /** 取画像记忆（稳定事实），作为 system prompt 固定部分 */
  async listProfile(limit: number = 30): Promise<MemoryItem[]> {
    return await this.listByType(MemoryType.PROFILE, limit);
  }

  /**
   * 批量自增「用到次数」。
   *
   * 语义：这条记忆这一轮真的进了 system prompt，才 +1。
   * 由 MemoryService 在预算裁剪之后统一调用，保证数字和实际请求一致；
   * 单条一条 SQL 太费往返，这里按 BUMP_CHUNK 分片做 IN 批量。
   */
  async bumpAccessMany(ids: number[]): Promise<void> {
    if (ids.length === 0) {
      return;
    }
    await this.db.ready();
    for (let start: number = 0; start < ids.length; start += BUMP_CHUNK) {
      const slice: number[] = ids.slice(start, start + BUMP_CHUNK);
      const marks: string[] = [];
      const args: relationalStore.ValueType[] = [];
      for (const id of slice) {
        marks.push('?');
        args.push(id);
      }
      await this.db.getStore()
        .executeSql('UPDATE memories SET accessCount = accessCount + 1 WHERE id IN (' + marks.join(',') + ')', args);
    }
  }

  private async queryList(predicates: relationalStore.RdbPredicates): Promise<MemoryItem[]> {
    const rs = await this.db.getStore().query(predicates, COLS);
    const result: MemoryItem[] = [];
    while (rs.goToNextRow()) {
      result.push(this.rowToItem(rs));
    }
    rs.close();
    return result;
  }

  private rowToItem(rs: relationalStore.ResultSet): MemoryItem {
    return {
      id: rs.getLong(rs.getColumnIndex('id')),
      type: rs.getString(rs.getColumnIndex('type')),
      subject: rs.getString(rs.getColumnIndex('subject')),
      predicate: rs.getString(rs.getColumnIndex('predicate')),
      object: rs.getString(rs.getColumnIndex('object')),
      content: rs.getString(rs.getColumnIndex('content')),
      confidence: rs.getDouble(rs.getColumnIndex('confidence')),
      source: rs.getString(rs.getColumnIndex('source')),
      sourceId: rs.getLong(rs.getColumnIndex('sourceId')),
      tags: rs.getString(rs.getColumnIndex('tags')),
      embedding: rs.getString(rs.getColumnIndex('embedding')),
      createdAt: rs.getLong(rs.getColumnIndex('createdAt')),
      updatedAt: rs.getLong(rs.getColumnIndex('updatedAt')),
      accessCount: rs.getLong(rs.getColumnIndex('accessCount'))
    };
  }
}
