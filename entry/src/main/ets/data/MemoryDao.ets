import { relationalStore } from '@kit.ArkData';
import { MemoryDb } from './MemoryDb';
import { MemoryItem, MemoryType } from '../model/MemoryModel';
import { Logger } from '../common/Logger';
import { Events } from '../common/Events';

const TAG: string = 'MemoryDao';
const COLS: string[] = [
  'id', 'type', 'subject', 'predicate', 'object', 'content', 'confidence',
  'source', 'sourceId', 'tags', 'embedding', 'createdAt', 'updatedAt', 'accessCount', 'supersededBy'
];

/** 进 SQL 的词元上限：2-gram 后再多，OR 条件会膨胀得没意义 */
const RECALL_TERM_CAP: number = 12;
/** 批量自增的分片大小，避免一条 SQL 绑定参数过多 */
const BUMP_CHUNK: number = 100;

/** 召回结果：带命中分，交给 MemoryService 与权重一起排序 */
export interface ScoredMemoryItem {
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
      'accessCount': item.accessCount,
      'supersededBy': item.supersededBy ?? 0
    };
    const id: number = await this.db.getStore().insert('memories', bucket);
    Events.notifyMemoryChanged(); // 让「AI 的记忆」列表立即刷新，不用等重启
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
      'updatedAt': Date.now(),
      'supersededBy': item.supersededBy ?? 0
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
      'accessCount': item.accessCount,
      'supersededBy': item.supersededBy ?? 0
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

  /**
   * 清空 AI 自己攒下来的记忆，**保留用户主动写入的那批**（「AI 的记忆」页右上角「清空」用）。
   *
   * 判据必须和 MemoryService.isPinnedMemory 保持一致（source=manual / predicate=记住 /
   * tags 带 explicit），否则会出现「界面上还在主动记忆里，点清空却没了」的错位。
   * 同样是 SQL 直删：「NOT (三个条件任一成立)」用 RdbPredicates 拼容易写错。
   */
  async clearAuto(): Promise<void> {
    await this.db.ready();
    await this.db.exec(
      'DELETE FROM memories WHERE NOT (source = \'manual\' ' +
      'OR predicate = \'记住\' ' +
      'OR tags LIKE \'%explicit%\')');
    Events.notifyMemoryChanged();
  }

  /**
   * 清空全部记忆，但**保留昵称那两条**（昵称记忆保护开启时用）。
   *
   * 昵称记忆由 AvatarSettingsView 写入：source=manual + subject 用户/助手 + predicate 称呼/自称。
   * 这里用 SQL 直删而不是 RdbPredicates：要表达「NOT (这三个条件同时成立)」，
   * predicate 的 and/or 组合写出来的条件串容易写错，一条 SQL 反而看得清楚。
   */
  async clearAllExceptNames(): Promise<void> {
    await this.db.ready();
    await this.db.exec(
      'DELETE FROM memories WHERE NOT (source = \'manual\' ' +
      'AND (subject = \'用户\' OR subject = \'助手\') ' +
      'AND (predicate = \'称呼\' OR predicate = \'自称\'))');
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

  /**
   * 主动记忆候选（宽筛）：只按「手动添加 / predicate=记住 / tags 带 explicit」三条取超集，
   * 最终是否算主动记忆仍由 MemoryService.isPinnedMemory 判定 —— 分类规则只留一处。
   *
   * 为什么不直接用 listAll(500)：主动记忆的**条数不再有特殊待遇**（1.16 起和自动画像一起排队、
   * 最多 8 条进 prompt），但候选必须取全 —— 先取全、再排序、再截前 8，才排得出「哪 8 条最该带上」。
   * 拿 listAll(500) 当候选池会让最早交代的那条在池子里就被挤掉，根本没参与排序。
   */
  async listPinnedCandidates(limit: number = 100000): Promise<MemoryItem[]> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.equalTo('source', 'manual')
      .or().equalTo('predicate', '记住')
      .or().like('tags', '%explicit%');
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
   * 有效记忆（未被新说法覆盖），按更新时间倒序。
   * 装配上下文与「AI 的记忆」列表都该只看这批 —— superseded 的行留着备查，但不再参与任何判断。
   */
  async listActive(limit: number = 300): Promise<MemoryItem[]> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.equalTo('supersededBy', 0);
    predicates.orderByDesc('updatedAt').limitAs(limit);
    return await this.queryList(predicates);
  }

  /**
   * AI 自己抽出来的有效事实（排除用户主动写入的那批）。
   *
   * 用 SQL 直出而不是 listActive 再过滤：后台整理一次要扫全表，
   * 主动记忆可能有几千字的人设模板，不该每条都拖进内存做字符串判断。
   * 判据与 clearAuto / listPinnedCandidates 完全同一套。
   */
  async listAutoActive(limit: number = 200): Promise<MemoryItem[]> {
    await this.db.ready();
    const rs = await this.db.getStore().querySql(
      'SELECT ' + COLS.join(', ') + ' FROM memories WHERE supersededBy = 0 ' +
      'AND NOT (source = \'manual\' OR predicate = \'记住\' OR tags LIKE \'%explicit%\') ' +
      'ORDER BY updatedAt DESC LIMIT ?', [limit]);
    const result: MemoryItem[] = [];
    while (rs.goToNextRow()) {
      result.push(this.rowToItem(rs));
    }
    rs.close();
    return result;
  }

  /** 同一主体 + 同一关系的有效记忆（supersede 用） */
  async findActiveByKey(subject: string, predicate: string): Promise<MemoryItem[]> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.equalTo('subject', subject)
      .and().equalTo('predicate', predicate)
      .and().equalTo('supersededBy', 0);
    predicates.orderByDesc('updatedAt');
    return await this.queryList(predicates);
  }

  /** 记忆总条数（含已被覆盖的） */
  async count(): Promise<number> {
    return await this.countWhere(0);
  }

  /** 有效记忆条数：界面计数与「查看记忆」用这个，避免把已被覆盖的旧说法也算进去 */
  async countActive(): Promise<number> {
    return await this.countWhere(1);
  }

  private async countWhere(activeOnly: number): Promise<number> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('memories');
    if (activeOnly === 1) {
      predicates.equalTo('supersededBy', 0);
    } else {
      predicates.greaterThan('id', 0);
    }
    const rs = await this.db.getStore().query(predicates, ['id']);
    const rows: number = rs.rowCount;
    rs.close();
    return rows > 0 ? rows : 0;
  }

  /** 标记某条被某条覆盖（不删数据，只是不再进上下文） */
  async markSuperseded(id: number, byId: number): Promise<void> {
    if (id <= 0 || byId <= 0 || id === byId) {
      return;
    }
    await this.db.ready();
    await this.db.getStore().executeSql(
      'UPDATE memories SET supersededBy = ?, updatedAt = ? WHERE id = ? AND supersededBy = 0',
      [byId, Date.now(), id]);
    Events.notifyMemoryChanged();
  }

  /**
   * 合并：把 drop 的「用到次数」并给 keep，然后把 drop 标记为已被 keep 覆盖。
   * accessCount 相加是合并的核心 —— 同一件事说过三次，权重就该比只说一次高。
   */
  async mergeInto(keepId: number, dropId: number, dropAccess: number, keepTags: string): Promise<void> {
    if (keepId <= 0 || dropId <= 0 || keepId === dropId) {
      return;
    }
    await this.db.ready();
    const args: relationalStore.ValueType[] = [dropAccess, keepId];
    let sql: string = 'UPDATE memories SET accessCount = accessCount + ? WHERE id = ?';
    if (keepTags.length > 0) {
      sql = 'UPDATE memories SET accessCount = accessCount + ?, tags = ? WHERE id = ?';
      args.splice(1, 0, keepTags);
    }
    await this.db.getStore().executeSql(sql, args);
    await this.db.getStore().executeSql(
      'UPDATE memories SET supersededBy = ? WHERE id = ? AND supersededBy = 0', [keepId, dropId]);
    // 刻意不广播 MEMORY_CHANGED：整理一次最多合并几十条，逐条广播会让正在看的列表反复重载。
    // 需要刷新的界面（设置页）本来就在每次进入时重读，下一次写入也会广播。
  }

  /** 只改标签（后台补关键词用），不动 updatedAt —— 补标签不该让这条记忆"变新" */
  async setTags(id: number, tags: string): Promise<void> {
    if (id <= 0) {
      return;
    }
    await this.db.ready();
    await this.db.getStore().executeSql('UPDATE memories SET tags = ? WHERE id = ?', [tags, id]);
  }

  /** 单条自增（合并时给保留项加分用，不动 updatedAt） */
  async bumpAccess(id: number, delta: number): Promise<void> {
    if (id <= 0 || delta <= 0) {
      return;
    }
    await this.db.ready();
    await this.db.getStore().executeSql(
      'UPDATE memories SET accessCount = accessCount + ? WHERE id = ?', [delta, id]);
  }

  /**
   * 关键词召回：在 content / subject / object / tags 中模糊匹配，再按命中词数排序。
   *
   * 传进来的应该是 MemoryPolicy.terms() 分好的 2-gram 词元，不是整句。
   * 整句 LIKE 几乎必然 0 命中（中文长句不会原样出现在记忆里），
   * 这也是「命中次数永远是 0」的直接原因之一。
   *
   * 1.16 起额外接受 `keywords`（端侧分词/实体识别得到的实词）：
   * 这些词命中 `tags` 里的 kw: 标记说明「这条记忆讲的就是这件事」，权重更高；
   * 2-gram 只作为兜底，命中一个字的碎片不该和命中一个实词同分。
   *
   * 这里只读、不写计数：召回不等于被使用，谁真正进了 prompt 由 MemoryService 统一结算。
   */
  async recall(terms: string[], limit: number = 8, keywords: string[] = []): Promise<MemoryItem[]> {
    const scored: ScoredMemoryItem[] = await this.recallScored(terms, keywords, Math.max(limit * 6, 60));
    const picked: MemoryItem[] = [];
    for (const s of scored) {
      if (picked.length >= limit) {
        break;
      }
      picked.push(s.item);
    }
    return picked;
  }

  /** 召回 + 打分（不截断到 limit，交给上层按权重再排一次） */
  async recallScored(terms: string[], keywords: string[], wide: number): Promise<ScoredMemoryItem[]> {
    await this.db.ready();
    const use: string[] = [];
    for (const raw of terms) {
      const t: string = raw.trim().toLowerCase();
      if (t.length > 0 && use.indexOf(t) < 0 && use.length < RECALL_TERM_CAP) {
        use.push(t);
      }
    }
    const kw: string[] = [];
    for (const raw of keywords) {
      const t: string = raw.trim().toLowerCase();
      if (t.length > 0 && kw.indexOf(t) < 0 && kw.length < 8) {
        kw.push(t);
      }
    }
    if (use.length === 0 && kw.length === 0) {
      return [];
    }
    const predicates = new relationalStore.RdbPredicates('memories');
    predicates.equalTo('supersededBy', 0);
    predicates.beginWrap();
    let first: boolean = true;
    for (const t of use) {
      const like: string = '%' + t + '%';
      if (first) {
        predicates.like('content', like)
          .or().like('subject', like)
          .or().like('object', like)
          .or().like('tags', like);
        first = false;
      } else {
        predicates.or().like('content', like)
          .or().like('subject', like)
          .or().like('object', like)
          .or().like('tags', like);
      }
    }
    // 语义关键词只查 tags：正文里出现同一个词早被上面的 2-gram 覆盖了
    for (const t of kw) {
      const like: string = '%kw:' + t + '%';
      if (first) {
        predicates.like('tags', like);
        first = false;
      } else {
        predicates.or().like('tags', like);
      }
    }
    predicates.endWrap();
    // 先宽召回再在内存里打分：SQL 只负责粗筛，排序交给命中分
    predicates.limitAs(Math.max(wide, 60));
    const rows: MemoryItem[] = await this.queryList(predicates);

    const scored: ScoredMemoryItem[] = [];
    for (const item of rows) {
      const hay: string = (item.content + ' ' + item.subject + ' ' + item.object).toLowerCase();
      const tags: string = (item.tags ?? '').toLowerCase();
      let score: number = 0;
      for (const t of use) {
        if (hay.indexOf(t) >= 0) {
          score++;
        }
      }
      // 实词命中 > 2-gram 碎片：一个是"讲的就是这件事"，一个可能只是碰巧相邻的两个字
      for (const t of kw) {
        if (tags.indexOf('kw:' + t) >= 0) {
          score += 3;
        } else if (hay.indexOf(t) >= 0) {
          score += 2;
        }
      }
      // 词元多时要求至少命中两个，挡掉「的/一下」这类 2-gram 噪声带来的假命中
      const minScore: number = kw.length === 0 && use.length >= 3 ? 2 : 1;
      if (score >= minScore) {
        scored.push({ item: item, score: score } as ScoredMemoryItem);
      }
    }
    scored.sort((a: ScoredMemoryItem, b: ScoredMemoryItem): number => {
      if (b.score !== a.score) {
        return b.score - a.score;
      }
      if (b.item.confidence !== a.item.confidence) {
        return b.item.confidence - a.item.confidence;
      }
      return b.item.updatedAt - a.item.updatedAt;
    });
    return scored;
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
      accessCount: rs.getLong(rs.getColumnIndex('accessCount')),
      supersededBy: rs.getLong(rs.getColumnIndex('supersededBy'))
    };
  }
}
