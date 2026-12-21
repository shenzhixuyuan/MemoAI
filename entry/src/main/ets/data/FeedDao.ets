import { relationalStore } from '@kit.ArkData';
import { MemoryDb } from './MemoryDb';
import { FeedItem, FeedSource, InterestItem, LibFolder, LibSource } from '../model/FeedModel';

/** 兜底分类：「未分类」永远存在（导入 OPML 落这里、单个源删文件夹时也退这里） */
export const LEFTOVER_FOLDER: string = '未分类';

/**
 * 外部信息源 DAO。
 *
 * 去重靠 (feedId, guid) 的唯一索引 + INSERT OR IGNORE：
 * 不靠「时间窗」去重 —— 源的 pubDate 经常乱写、或缺、或比抓取时间还新，
 * 拿时间判断「是不是新的」会漏抓也会重抓。guid 是源自己的承诺，最可靠。
 */
export class FeedDao {
  private db: MemoryDb = MemoryDb.getInstance();

  async listSources(): Promise<FeedSource[]> {
    await this.db.ready();
    const rs: relationalStore.ResultSet =
      await this.db.getStore().querySql('SELECT * FROM feeds ORDER BY createdAt ASC', []);
    const out: FeedSource[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push(this.rowToSource(rs));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  async findSource(url: string): Promise<FeedSource | undefined> {
    await this.db.ready();
    const rs: relationalStore.ResultSet =
      await this.db.getStore().querySql('SELECT * FROM feeds WHERE url = ? LIMIT 1', [url]);
    try {
      if (rs.goToNextRow()) {
        return this.rowToSource(rs);
      }
    } finally {
      rs.close();
    }
    return undefined;
  }

  async addSource(src: FeedSource): Promise<number> {
    await this.db.ready();
    const now: number = Date.now();
    const bucket: relationalStore.ValuesBucket = {
      'url': src.url,
      'title': src.title,
      'site': src.site,
      'enabled': src.enabled ? 1 : 0,
      'lastFetchAt': src.lastFetchAt,
      'lastItemAt': src.lastItemAt,
      'failCount': src.failCount,
      'lastError': src.lastError,
      'createdAt': now,
      'updatedAt': now
    };
    return await this.db.getStore().insert('feeds', bucket);
  }

  /** 删源同时删它抓过的条目：留着没有归属的条目只会在列表里变成幽灵卡 */
  async removeSource(id: number): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql('DELETE FROM feed_items WHERE feedId = ?', [id]);
    await this.db.getStore().executeSql('DELETE FROM feeds WHERE id = ?', [id]);
  }

  /** 抓取成功：清零失败计数，记下这次抓取时间与该源最新条目时间 */
  async markSourceOk(id: number, latestItemAt: number): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql(
      'UPDATE feeds SET lastFetchAt = ?, lastItemAt = ?, failCount = 0, lastError = ?, updatedAt = ? WHERE id = ?',
      [Date.now(), latestItemAt, '', Date.now(), id]);
  }

  /** 抓取失败：只累计，不删。源临时抽风很常见，删掉等于让用户重配一遍 */
  async markSourceFail(id: number, error: string): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql(
      'UPDATE feeds SET failCount = failCount + 1, lastError = ?, updatedAt = ? WHERE id = ?',
      [error.substring(0, 120), Date.now(), id]);
  }

  /** 这批 guid 里哪些已经在库里（一次查询，避免逐条 exists） */
  async existingGuids(feedId: number, guids: string[]): Promise<Set<string>> {
    const out: Set<string> = new Set<string>();
    if (guids.length === 0) {
      return out;
    }
    await this.db.ready();
    const holders: string = guids.map((): string => '?').join(',');
    const args: relationalStore.ValueType[] = [feedId];
    for (const g of guids) {
      args.push(g);
    }
    const rs: relationalStore.ResultSet = await this.db.getStore().querySql(
      'SELECT guid FROM feed_items WHERE feedId = ? AND guid IN (' + holders + ')', args);
    try {
      while (rs.goToNextRow()) {
        out.add(rs.getString(rs.getColumnIndex('guid')));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  /** 插入一条；guid 撞了直接忽略（唯一索引兜底） */
  async insertItem(item: FeedItem): Promise<void> {
    await this.db.ready();
    const bucket: relationalStore.ValuesBucket = {
      'feedId': item.feedId,
      'guid': item.guid,
      'title': item.title,
      'link': item.link,
      'summary': item.summary,
      'content': item.content,
      'publishedAt': item.publishedAt,
      'fetchedAt': item.fetchedAt,
      'status': item.status,
      'score': item.score,
      'gist': item.gist,
      'why': item.why,
      'tags': item.tags,
      'readAt': item.readAt
    };
    try {
      await this.db.getStore().insert('feed_items', bucket);
    } catch (e) {
      // 唯一索引冲突 = 已经抓过，属于正常路径，不打日志
    }
  }

  /**
   * 待精读的条目：本地分最高的前 N 条，**且必须落在时间窗内**（1.25）。
   *
   * 时间窗为什么是硬条件：新加一个源时，它的 feed 里常常一次带回几十条几个月前的老文。
   * 之前只靠「新鲜度」在打分里压着，可一旦这个源当天没有新内容，老文照样排进前 12、
   * 照样让 AI 精读、照样成卡 —— 用户看到的就是「全是旧闻」。
   * publishedAt 缺失（0）的条目用抓取时间判断：它在源里出现得晚，当新内容处理。
   */
  async listByStatus(status: string, limit: number, sinceTs: number): Promise<FeedItem[]> {
    await this.db.ready();
    const rs: relationalStore.ResultSet = await this.db.getStore().querySql(
      'SELECT * FROM feed_items WHERE status = ? AND (CASE WHEN publishedAt > 0 THEN publishedAt ELSE fetchedAt END) >= ? ' +
        'ORDER BY score DESC, publishedAt DESC LIMIT ?',
      [status, sinceTs, limit]);
    const out: FeedItem[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push(this.rowToItem(rs));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  /**
   * 把时间窗外的 new 一次性收成 low。
   * 不收的话它们会永远躺在 new 池里，每轮参与排序、每轮被时间窗挡掉，白扫一遍。
   */
  async markStaleNew(sinceTs: number): Promise<number> {
    await this.db.ready();
    const rs: relationalStore.ResultSet = await this.db.getStore().querySql(
      'SELECT COUNT(*) AS n FROM feed_items WHERE status = ? AND (CASE WHEN publishedAt > 0 THEN publishedAt ELSE fetchedAt END) < ?',
      ['new', sinceTs]);
    let n: number = 0;
    try {
      if (rs.goToNextRow()) {
        n = rs.getLong(rs.getColumnIndex('n'));
      }
    } finally {
      rs.close();
    }
    if (n > 0) {
      await this.db.getStore().executeSql(
        'UPDATE feed_items SET status = ? WHERE status = ? AND (CASE WHEN publishedAt > 0 THEN publishedAt ELSE fetchedAt END) < ?',
        ['low', 'new', sinceTs]);
    }
    return n;
  }

  /** 存抓到的正文（缓存住，下一轮同一篇不用再抓一遍） */
  async updateContent(id: number, content: string): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql('UPDATE feed_items SET content = ? WHERE id = ?', [content, id]);
  }

  /** 写本地分（L2 打分结果），决定谁有资格进 AI 精读 */
  async updateScore(id: number, score: number): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql('UPDATE feed_items SET score = ? WHERE id = ?', [score, id]);
  }

  /** AI 认为不相关：留档（去重还要用），但不出卡 */
  async markLow(ids: number[]): Promise<void> {
    if (ids.length === 0) {
      return;
    }
    await this.db.ready();
    for (const id of ids) {
      await this.db.getStore().executeSql('UPDATE feed_items SET status = ? WHERE id = ?', ['low', id]);
    }
  }

  /** AI 认可：写结论、理由、标签，成为一张卡 */
  async markKept(id: number, score: number, gist: string, why: string, tags: string): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql(
      'UPDATE feed_items SET status = ?, score = ?, gist = ?, why = ?, tags = ? WHERE id = ?',
      ['kept', score, gist, why, tags, id]);
  }

  /** 卡片列表：分数优先，同分看时间（用户要的是「最值得看的」，不是「最新的」） */
  async listCards(limit: number): Promise<FeedItem[]> {
    await this.db.ready();
    const rs: relationalStore.ResultSet = await this.db.getStore().querySql(
      'SELECT * FROM feed_items WHERE status = ? ORDER BY score DESC, publishedAt DESC LIMIT ?',
      ['kept', limit]);
    const out: FeedItem[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push(this.rowToItem(rs));
      }
    } finally {
      rs.close();
    }
    return out;
  }

  async countCards(): Promise<number> {
    await this.db.ready();
    const rs: relationalStore.ResultSet =
      await this.db.getStore().querySql('SELECT COUNT(*) AS n FROM feed_items WHERE status = ?', ['kept']);
    try {
      if (rs.goToNextRow()) {
        return rs.getLong(rs.getColumnIndex('n'));
      }
    } finally {
      rs.close();
    }
    return 0;
  }

  /** 标记已读（用户点开原文时）——用于以后把「看过的」降权，现在只记录 */
  async markRead(id: number): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql('UPDATE feed_items SET readAt = ? WHERE id = ?', [Date.now(), id]);
  }

  /**
   * 用户删了这张卡：软删成 'low'，不物理删。
   * 留着这行是因为去重要靠 (feedId, guid) —— 删干净了，下一轮抓取会把它当新条目重新抓、
   * 再让 AI 精读一遍、又推给用户同一条内容。
   */
  async discardCard(id: number): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql(
      'UPDATE feed_items SET status = ? WHERE id = ?', ['low', id]);
  }

  /** 清空结论列表（同上，软删）：返回受影响条数，用在回执里 */
  async clearCards(): Promise<number> {
    await this.db.ready();
    const rs: relationalStore.ResultSet =
      await this.db.getStore().querySql('SELECT COUNT(*) AS n FROM feed_items WHERE status = ?', ['kept']);
    let n: number = 0;
    try {
      if (rs.goToNextRow()) {
        n = rs.getLong(rs.getColumnIndex('n'));
      }
    } finally {
      rs.close();
    }
    if (n > 0) {
      await this.db.getStore().executeSql(
        'UPDATE feed_items SET status = ? WHERE status = ?', ['low', 'kept']);
    }
    return n;
  }

  // ------------------------------------------------------------ 源库（1.24）
  //
  // 源库和「我的订阅」是两回事：源库是候选池（可改名、可换分类、可删），
  // 订阅是真正会去抓的那几条。所以两张表、两套动作，不共用一行数据。

  async libCount(): Promise<number> {
    await this.db.ready();
    const rs: relationalStore.ResultSet =
      await this.db.getStore().querySql('SELECT COUNT(*) AS n FROM feed_lib', []);
    try {
      if (rs.goToNextRow()) {
        return rs.getLong(rs.getColumnIndex('n'));
      }
    } finally {
      rs.close();
    }
    return 0;
  }

  /** 分类列表（只返回有源的分类；顺序按名字，未分类由 Service 挪到末尾） */
  async libFolders(): Promise<LibFolder[]> {
    await this.db.ready();
    const rs: relationalStore.ResultSet = await this.db.getStore().querySql(
      'SELECT folder, COUNT(*) AS n FROM feed_lib GROUP BY folder ORDER BY folder ASC', []);
    const out: LibFolder[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push({
          name: rs.getString(rs.getColumnIndex('folder')),
          count: rs.getLong(rs.getColumnIndex('n')),
          added: 0
        } as LibFolder);
      }
    } finally {
      rs.close();
    }
    return out;
  }

  async listLib(folder: string): Promise<LibSource[]> {
    await this.db.ready();
    const rs: relationalStore.ResultSet = await this.db.getStore().querySql(
      'SELECT * FROM feed_lib WHERE folder = ? ORDER BY sort ASC, id ASC', [folder]);
    const out: LibSource[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push({
          id: rs.getLong(rs.getColumnIndex('id')),
          folder: rs.getString(rs.getColumnIndex('folder')),
          title: rs.getString(rs.getColumnIndex('title')),
          url: rs.getString(rs.getColumnIndex('url')),
          sort: rs.getLong(rs.getColumnIndex('sort'))
        } as LibSource);
      }
    } finally {
      rs.close();
    }
    return out;
  }

  /** 批量入库（首次铺底、导入 OPML）。地址唯一索引挡重复，返回真正新增的条数 */
  async addLib(entries: LibSource[]): Promise<number> {
    if (entries.length === 0) {
      return 0;
    }
    await this.db.ready();
    const now: number = Date.now();
    let added: number = 0;
    for (let i = 0; i < entries.length; i++) {
      const e: LibSource = entries[i];
      const bucket: relationalStore.ValuesBucket = {
        'folder': e.folder,
        'title': e.title,
        'url': e.url,
        'sort': i,
        'createdAt': now,
        'updatedAt': now
      };
      try {
        await this.db.getStore().insert('feed_lib', bucket);
        added++;
      } catch (err) {
        // 地址已存在：导入时这就是「跳过」，不是错误
      }
    }
    return added;
  }

  async moveLib(id: number, folder: string): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql(
      'UPDATE feed_lib SET folder = ?, updatedAt = ? WHERE id = ?', [folder, Date.now(), id]);
  }

  /** 多选删除：一条 SQL 删一批，返回删掉的条数（1.27） */
  async deleteLibMany(ids: number[]): Promise<number> {
    if (ids.length === 0) {
      return 0;
    }
    await this.db.ready();
    const marks: string = ids.map((): string => '?').join(',');
    const args: relationalStore.ValueType[] = [];
    for (const id of ids) {
      args.push(id);
    }
    await this.db.getStore().executeSql('DELETE FROM feed_lib WHERE id IN (' + marks + ')', args);
    return ids.length;
  }

  /** 文件夹改名：目标名已被占用时返回 false（不合并，免得用户以为自己删了东西） */
  async renameLibFolder(from: string, to: string): Promise<boolean> {
    await this.db.ready();
    const rs: relationalStore.ResultSet = await this.db.getStore().querySql(
      'SELECT COUNT(*) AS n FROM feed_lib WHERE folder = ?', [to]);
    let exists: number = 0;
    try {
      if (rs.goToNextRow()) {
        exists = rs.getLong(rs.getColumnIndex('n'));
      }
    } finally {
      rs.close();
    }
    if (exists > 0) {
      return false;
    }
    await this.db.getStore().executeSql(
      'UPDATE feed_lib SET folder = ?, updatedAt = ? WHERE folder = ?', [to, Date.now(), from]);
    return true;
  }

  /** 整类搬走（删文件夹时把剩下的源挪到未分类） */
  async moveLibFolder(from: string, to: string): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql(
      'UPDATE feed_lib SET folder = ?, updatedAt = ? WHERE folder = ?', [to, Date.now(), from]);
  }

  // ------------------------------------------------------------ 个人兴趣（1.24）

  async listInterests(): Promise<InterestItem[]> {
    await this.db.ready();
    const rs: relationalStore.ResultSet =
      await this.db.getStore().querySql('SELECT * FROM feed_interests ORDER BY createdAt ASC', []);
    const out: InterestItem[] = [];
    try {
      while (rs.goToNextRow()) {
        out.push({
          id: rs.getLong(rs.getColumnIndex('id')),
          text: rs.getString(rs.getColumnIndex('text')),
          aliases: rs.getString(rs.getColumnIndex('aliases')),
          kind: rs.getString(rs.getColumnIndex('kind')),
          createdAt: rs.getLong(rs.getColumnIndex('createdAt'))
        } as InterestItem);
      }
    } finally {
      rs.close();
    }
    return out;
  }

  /** 加一条兴趣（kind='tag' 关注词 / 'rule' 一句话规则）；重复（唯一索引撞上）返回 0，让界面提示而不是静默 */
  async addInterest(text: string, kind: string = 'tag'): Promise<number> {
    await this.db.ready();
    try {
      return await this.db.getStore().insert('feed_interests', {
        'text': text,
        'aliases': '',
        'kind': kind,
        'createdAt': Date.now()
      });
    } catch (e) {
      return 0;
    }
  }

  /** 回填模型展开的近义词（1.26）。失败不影响这条兴趣本身，只是打分少一层命中 */
  async updateInterestAliases(id: number, aliases: string): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql(
      'UPDATE feed_interests SET aliases = ? WHERE id = ?', [aliases, id]);
  }

  async removeInterest(id: number): Promise<void> {
    await this.db.ready();
    await this.db.getStore().executeSql('DELETE FROM feed_interests WHERE id = ?', [id]);
  }

  private rowToSource(rs: relationalStore.ResultSet): FeedSource {
    return {
      id: rs.getLong(rs.getColumnIndex('id')),
      url: rs.getString(rs.getColumnIndex('url')),
      title: rs.getString(rs.getColumnIndex('title')),
      site: rs.getString(rs.getColumnIndex('site')),
      enabled: rs.getLong(rs.getColumnIndex('enabled')) === 1,
      lastFetchAt: rs.getLong(rs.getColumnIndex('lastFetchAt')),
      lastItemAt: rs.getLong(rs.getColumnIndex('lastItemAt')),
      failCount: rs.getLong(rs.getColumnIndex('failCount')),
      lastError: rs.getString(rs.getColumnIndex('lastError')),
      createdAt: rs.getLong(rs.getColumnIndex('createdAt')),
      updatedAt: rs.getLong(rs.getColumnIndex('updatedAt'))
    };
  }

  private rowToItem(rs: relationalStore.ResultSet): FeedItem {
    return {
      id: rs.getLong(rs.getColumnIndex('id')),
      feedId: rs.getLong(rs.getColumnIndex('feedId')),
      guid: rs.getString(rs.getColumnIndex('guid')),
      title: rs.getString(rs.getColumnIndex('title')),
      link: rs.getString(rs.getColumnIndex('link')),
      summary: rs.getString(rs.getColumnIndex('summary')),
      content: rs.getString(rs.getColumnIndex('content')),
      publishedAt: rs.getLong(rs.getColumnIndex('publishedAt')),
      fetchedAt: rs.getLong(rs.getColumnIndex('fetchedAt')),
      status: rs.getString(rs.getColumnIndex('status')),
      score: rs.getDouble(rs.getColumnIndex('score')),
      gist: rs.getString(rs.getColumnIndex('gist')),
      why: rs.getString(rs.getColumnIndex('why')),
      tags: rs.getString(rs.getColumnIndex('tags')),
      readAt: rs.getLong(rs.getColumnIndex('readAt'))
    };
  }
}
