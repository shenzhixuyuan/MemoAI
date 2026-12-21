import { relationalStore } from '@kit.ArkData';
import { MemoryDb } from './MemoryDb';
import { EpisodeItem } from '../model/MemoryModel';
import { Events } from '../common/Events';

const COLS: string[] = [
  'id', 'title', 'digest', 'entities', 'topics', 'fromMsgId', 'toMsgId',
  'fromAt', 'toAt', 'turns', 'factCount', 'source', 'edited', 'mergedInto',
  'createdAt', 'updatedAt'
];

/** 一次检索最多用几个词元（与记忆召回一致：再多 OR 条件就没意义了） */
const TERM_CAP: number = 12;

/** 打分中间结构 */
interface ScoredEpisode {
  item: EpisodeItem;
  score: number;
}

/**
 * 事件记忆 DAO。
 *
 * 只有两种读法：按时间取最近几条（装配上下文用）、按关键词挑几条（检索用）。
 * 不用向量、不建 FTS —— 和 memories 一样走 2-gram LIKE，手机上够用且没有额外依赖。
 */
export class EpisodeDao {
  private db: MemoryDb = MemoryDb.getInstance();

  /** 新增一条，返回自增 id */
  async insert(item: EpisodeItem): Promise<number> {
    await this.db.ready();
    const now: number = Date.now();
    const bucket: relationalStore.ValuesBucket = {
      'title': item.title,
      'digest': item.digest,
      'entities': item.entities,
      'topics': item.topics,
      'fromMsgId': item.fromMsgId,
      'toMsgId': item.toMsgId,
      'fromAt': item.fromAt,
      'toAt': item.toAt,
      'turns': item.turns,
      'factCount': item.factCount,
      'source': item.source,
      'edited': item.edited,
      'mergedInto': item.mergedInto,
      'createdAt': item.createdAt > 0 ? item.createdAt : now,
      'updatedAt': now
    };
    const id: number = await this.db.getStore().insert('episodes', bucket);
    Events.notifyMemoryChanged();
    return id;
  }

  /** 最近一条有效事件（用于判断「距上次封存又聊了几轮」，也用于取封存起点） */
  async latest(): Promise<EpisodeItem | undefined> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('episodes');
    predicates.equalTo('mergedInto', 0);
    predicates.orderByDesc('fromAt').limitAs(1);
    const rs = await this.db.getStore().query(predicates, COLS);
    let item: EpisodeItem | undefined = undefined;
    if (rs.goToFirstRow()) {
      item = this.rowToItem(rs);
    }
    rs.close();
    return item;
  }

  /** 按时间正序取最近 N 条（装配上下文用：先按倒序取，再翻回来，保证读的是最新的几条） */
  async listRecent(limit: number = 3): Promise<EpisodeItem[]> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('episodes');
    predicates.equalTo('mergedInto', 0);
    predicates.orderByDesc('fromAt').limitAs(limit);
    const rs = await this.db.getStore().query(predicates, COLS);
    const temp: EpisodeItem[] = [];
    while (rs.goToNextRow()) {
      temp.push(this.rowToItem(rs));
    }
    rs.close();
    return temp.reverse();
  }

  /** 全量取（备份用），按时间正序 */
  async listAll(limit: number = 10000): Promise<EpisodeItem[]> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('episodes');
    predicates.greaterThanOrEqualTo('id', 1);
    predicates.orderByAsc('fromAt').limitAs(limit);
    const rs = await this.db.getStore().query(predicates, COLS);
    const temp: EpisodeItem[] = [];
    while (rs.goToNextRow()) {
      temp.push(this.rowToItem(rs));
    }
    rs.close();
    return temp;
  }

  /** 命中条数（日志与健康检查用） */
  async count(): Promise<number> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('episodes');
    predicates.greaterThanOrEqualTo('id', 1);
    const rs = await this.db.getStore().query(predicates, ['id']);
    const rows: number = rs.rowCount;
    rs.close();
    return rows > 0 ? rows : 0;
  }

  /**
   * 关键词召回：在 title / entities / topics / digest 里模糊匹配，按命中词数排序。
   *
   * 1.16 起 `keywords` 是端侧分词得到的实词：命中 entities/topics 说明「这段对话讲的就是这个人/项目/话题」，
   * 比 2-gram 碎片命中值钱得多，所以加权不同（见下方的分档）。
   *
   * 先宽召回再内存打分：SQL 只负责粗筛（LIMIT 放宽），排序交给命中词数，
   * 否则 SQL 的 LIMIT 会先砍掉真正相关的那条。
   */
  async recall(terms: string[], limit: number = 2, keywords: string[] = []): Promise<EpisodeItem[]> {
    await this.db.ready();
    const use: string[] = [];
    for (const raw of terms) {
      const t: string = raw.trim().toLowerCase();
      if (t.length > 0 && use.indexOf(t) < 0 && use.length < TERM_CAP) {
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
    const predicates = new relationalStore.RdbPredicates('episodes');
    predicates.equalTo('mergedInto', 0);
    predicates.beginWrap();
    let first: boolean = true;
    for (const t of use) {
      const like: string = '%' + t + '%';
      if (first) {
        predicates.like('title', like)
          .or().like('entities', like)
          .or().like('topics', like)
          .or().like('digest', like);
        first = false;
      } else {
        predicates.or().like('title', like)
          .or().like('entities', like)
          .or().like('topics', like)
          .or().like('digest', like);
      }
    }
    for (const t of kw) {
      const like: string = '%' + t + '%';
      if (first) {
        predicates.like('entities', like).or().like('topics', like);
        first = false;
      } else {
        predicates.or().like('entities', like).or().like('topics', like);
      }
    }
    predicates.endWrap();
    predicates.orderByDesc('fromAt').limitAs(Math.max(limit * 8, 24));
    const rs = await this.db.getStore().query(predicates, COLS);
    const rows: EpisodeItem[] = [];
    while (rs.goToNextRow()) {
      rows.push(this.rowToItem(rs));
    }
    rs.close();

    // 词元多时要求至少命中两个，挡掉「的/一下」这类 2-gram 噪声
    const minScore: number = kw.length === 0 && use.length >= 3 ? 2 : 1;
    const scored: ScoredEpisode[] = [];
    for (const item of rows) {
      const topicHay: string = (item.entities + ' ' + item.topics).toLowerCase();
      const hay: string = (item.title + ' ' + item.digest).toLowerCase();
      let score: number = 0;
      for (const t of use) {
        if (hay.indexOf(t) >= 0 || topicHay.indexOf(t) >= 0) {
          score++;
        }
      }
      for (const t of kw) {
        if (topicHay.indexOf(t) >= 0) {
          score += 3; // 实体/话题命中：这段讲的就是它
        } else if (hay.indexOf(t) >= 0) {
          score += 2;
        }
      }
      if (score >= minScore) {
        scored.push({ item: item, score: score } as ScoredEpisode);
      }
    }
    scored.sort((a: ScoredEpisode, b: ScoredEpisode): number => {
      if (b.score !== a.score) {
        return b.score - a.score;
      }
      return b.item.fromAt - a.item.fromAt;
    });

    const picked: EpisodeItem[] = [];
    for (const s of scored) {
      if (picked.length >= limit) {
        break;
      }
      picked.push(s.item);
    }
    return picked;
  }

  /** 备份恢复专用：连 id 与时间戳一起写回（调用方负责包事务） */
  async restore(item: EpisodeItem): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'id': item.id ?? 0,
      'title': item.title,
      'digest': item.digest,
      'entities': item.entities,
      'topics': item.topics,
      'fromMsgId': item.fromMsgId,
      'toMsgId': item.toMsgId,
      'fromAt': item.fromAt,
      'toAt': item.toAt,
      'turns': item.turns,
      'factCount': item.factCount,
      'source': item.source,
      'edited': item.edited,
      'mergedInto': item.mergedInto,
      'createdAt': item.createdAt,
      'updatedAt': item.updatedAt
    };
    await this.db.getStore().insert('episodes', bucket);
  }

  /**
   * 事件回顾列表：按发生时间倒序，最新的一条在最上面。
   *
   * 只读 `mergedInto = 0` 的有效事件 —— 被合并掉的那条不该再出现在「AI 的近期记忆」里，
   * 否则用户删了新的、旧的又冒出来，看起来像删不掉。
   */
  async listForView(limit: number = 200): Promise<EpisodeItem[]> {
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('episodes');
    predicates.equalTo('mergedInto', 0);
    predicates.orderByDesc('fromAt').limitAs(limit);
    const rs = await this.db.getStore().query(predicates, COLS);
    const temp: EpisodeItem[] = [];
    while (rs.goToNextRow()) {
      temp.push(this.rowToItem(rs));
    }
    rs.close();
    return temp;
  }

  /**
   * 把一段事件的叙事改成用户手订版。
   *
   * 1.06 曾撤掉改写入口（怕「造一份没出处的档案」）。1.13 按用户要求恢复，但换了一种更诚实的做法：
   * 改完就把来源消息 id / 时间区间清成 0、source 标成 manual、edited 置 1 —— 明确告诉模型和界面
   * 「这是用户手订的，不再对应某段原话」，而不是让它继续冒充 AI 从对话里总结出来的东西。
   *
   * keepToAt：封存游标必须保留原值，否则下次 maybeSeal 会把同一段旧对话重新总结一遍。
   * 它不写进给模型的出处文案（episodeLine 对 edited 的事件不显示时间区间）。
   */
  async updateEdited(id: number, digest: string, keepToAt: number): Promise<void> {
    if (id <= 0) {
      return;
    }
    await this.db.ready();
    // 标题取正文第一句（至多 16 字），保证列表里一眼能认出这段改成了什么
    const oneLine: string = digest.replace(/\s+/g, ' ').trim();
    const firstStop: number = oneLine.search(/[。！？!?]/);
    const rawTitle: string = firstStop > 0 ? oneLine.substring(0, firstStop) : oneLine;
    const title: string = rawTitle.length > 16 ? rawTitle.substring(0, 16) + '…' : rawTitle;
    const bucket: relationalStore.ValuesBucket = {
      'digest': digest,
      'title': title,
      'fromMsgId': 0,
      'toMsgId': 0,
      'fromAt': 0,
      'toAt': keepToAt,
      'source': 'manual',
      'edited': 1,
      'updatedAt': Date.now()
    };
    const predicates = new relationalStore.RdbPredicates('episodes');
    predicates.equalTo('id', id);
    await this.db.getStore().update(bucket, predicates);
    Events.notifyMemoryChanged();
  }

  /** 删除单条 */
  async deleteById(id: number): Promise<void> {
    if (id <= 0) {
      return;
    }
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('episodes');
    predicates.equalTo('id', id);
    await this.db.getStore().delete(predicates);
    Events.notifyMemoryChanged();
  }

  /** 按 id 取一条（详情页取消订正时要还原草稿，不能拿列表里的旧值） */
  async getById(id: number): Promise<EpisodeItem | undefined> {
    if (id <= 0) {
      return undefined;
    }
    await this.db.ready();
    const predicates = new relationalStore.RdbPredicates('episodes');
    predicates.equalTo('id', id);
    const rs = await this.db.getStore().query(predicates, COLS);
    let result: EpisodeItem | undefined = undefined;
    if (rs.goToFirstRow()) {
      result = this.rowToItem(rs);
    }
    rs.close();
    return result;
  }

  /**
   * 清空全部事件。
   *
   * 「清空对话记录」必须调用：事件是这些对话的**摘要**，原文删了摘要还留着，
   * AI 下一轮仍会把它注入上下文说「上次你提到…」——用户已经明确要这段消失了。
   * 摘要比原文更需要清：原文是一堆原话，摘要才是模型直接复述的结论。
   */
  async clearAll(): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql('DELETE FROM episodes');
    Events.notifyMemoryChanged();
  }

  private rowToItem(rs: relationalStore.ResultSet): EpisodeItem {
    const item: EpisodeItem = {
      id: rs.getLong(rs.getColumnIndex('id')),
      title: rs.getString(rs.getColumnIndex('title')),
      digest: rs.getString(rs.getColumnIndex('digest')),
      entities: rs.getString(rs.getColumnIndex('entities')),
      topics: rs.getString(rs.getColumnIndex('topics')),
      fromMsgId: rs.getLong(rs.getColumnIndex('fromMsgId')),
      toMsgId: rs.getLong(rs.getColumnIndex('toMsgId')),
      fromAt: rs.getLong(rs.getColumnIndex('fromAt')),
      toAt: rs.getLong(rs.getColumnIndex('toAt')),
      turns: rs.getLong(rs.getColumnIndex('turns')),
      factCount: rs.getLong(rs.getColumnIndex('factCount')),
      source: rs.getString(rs.getColumnIndex('source')),
      edited: rs.getLong(rs.getColumnIndex('edited')),
      mergedInto: rs.getLong(rs.getColumnIndex('mergedInto')),
      createdAt: rs.getLong(rs.getColumnIndex('createdAt')),
      updatedAt: rs.getLong(rs.getColumnIndex('updatedAt'))
    };
    return item;
  }
}
