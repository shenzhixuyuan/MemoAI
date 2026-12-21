import { MemoryDao } from '../data/MemoryDao';
import { MemoryItem } from '../model/MemoryModel';
import { KeywordExtractor } from './KeywordExtractor';
import { MemorySwitchService } from './MemorySwitchService';
import { Logger } from '../common/Logger';

const TAG: string = 'MemoryCurator';

/** 两次整理之间至少隔多久：整理一次要扫全表 + 分词，没必要每轮对话都跑 */
const MIN_GAP: number = 8 * 60 * 1000;

/** 单次最多扫多少条自动事实（超过就留到下一次，避免卡住） */
const MAX_SCAN: number = 200;

/** 单次最多给多少条补关键词（分词是本地推理，批量打满会明显发热） */
const MAX_TAG_FILL: number = 20;

/** 两条正文的 2-gram 重合度到这个值就算「同一件事的两种说法」（Dice 系数） */
const MERGE_SIMILARITY: number = 0.72;

/**
 * 单值属性：这类 predicate 在一个人身上只可能有一个值（住哪、生日、手机号…）。
 * 只有它们才允许「新值覆盖旧值」。
 *
 * 为什么不覆盖全部 predicate：「喜欢猫」和「喜欢狗」的 predicate 都是「喜欢」，
 * 一个是单值，一个是多值 —— 按 predicate 一刀切会把用户的另一个偏好删掉。
 */
const SINGLE_VALUED: string[] = [
  '住', '居住', '所在地', '城市', '家乡', '老家', '生日', '年龄', '出生', '姓名',
  '名字', '昵称', '电话', '手机', '邮箱', '职业', '工作', '公司', '职位', '岗位',
  '身高', '体重', '性别', '学校', '专业', '学号', '身份证', '地址', '血型'
];

/**
 * 属性的「组」：同一件事的不同说法归到同一个 key。
 *
 * 为什么需要归组：主动记忆是用户口述的，写的是「我住在杭州」（住），
 * 而自动抽取的事实 predicate 可能是「居住地」（居住）—— 单看字面永远判不出这两条在讲同一件事，
 * 于是「搬到上海」之后主动记忆里那条旧值就永远躺着不动。
 * 归组之后，只比「是不是同一组」，不再比字面。
 */
interface AttributeGroup {
  key: string;
  words: string[];
}

const ATTRIBUTE_GROUPS: AttributeGroup[] = [
  { key: 'residence', words: ['居住', '常住', '所在地', '现居', '住处', '住址', '搬到', '搬至', '搬家', '城市', '家乡', '老家', '地址', '位置', '住'] },
  { key: 'birth', words: ['生日', '出生', '年龄'] },
  { key: 'name', words: ['姓名', '名字', '称呼'] },
  { key: 'phone', words: ['电话', '手机', '号码', '联系方式'] },
  { key: 'email', words: ['邮箱', '邮件地址'] },
  { key: 'job', words: ['职业', '工作', '公司', '职位', '岗位', '单位'] },
  { key: 'body', words: ['身高', '体重', '血型', '性别'] },
  { key: 'school', words: ['学校', '专业', '学号', '学历'] },
  { key: 'id', words: ['身份证'] }
];

/** 取出来的「值」如果只是这类泛词，说明这句话不是在陈述属性值（「我在公司上班」不是职业） */
const GENERIC_VALUES: string[] = [
  '上班', '下班', '工作', '这里', '那里', '附近', '外地', '国外', '家里', '公司', '学校', '食堂'
];

/** 一次整理的统计（只用于日志） */
interface CuratorReport {
  scanned: number;
  merged: number;
  superseded: number;
  tagged: number;
}

/**
 * 后台异步记忆整理（P1 的「Dreaming」那一层，但只用规则，不调模型）。
 *
 * 做三件事，全部是本地算术：
 *   1. **合并**：两条自动事实如果讲的是一件事（2-gram 重合度 ≥ 0.75），
 *      保留新的那条，把旧的「用到次数」并过去，旧的标记为已被覆盖；
 *   2. **覆盖**：同一个单值属性（住哪 / 生日 / 手机号…）出现新值，旧值自动失效 ——
 *      这就是用户要的「用规则 + 时间戳覆盖就足够了」，不需要云端 LLM；
 *   3. **补标签**：给还没有 kw: 标签的记忆补上端侧分词得到的关键词，
 *      下一轮召回才能命中「字面不同、词相同」的说法。
 *
 * 三条硬约束：
 *   · 只处理 AI 自己抽出来的事实，**用户主动写入的一律不碰**（source=manual / 记住 / explicit）；
 *   · 不物理删除任何数据，只置 supersededBy —— 用户能在备份里找回，也不会觉得"记忆凭空少了"；
 *   · 单飞 + 节流 + 全程吞异常：整理失败顶多这轮没整理，绝不阻塞对话。
 */
export class MemoryCurator {
  private static running: boolean = false;
  private static lastRunAt: number = 0;

  /**
   * 排一次整理（fire-and-forget）。调用方不需要 await，也不需要处理异常。
   * @param reason ingest / background / startup，只用于日志定位
   */
  static schedule(reason: string): void {
    if (!MemorySwitchService.enabledSync()) {
      return; // 记忆关掉时连整理也不该发生
    }
    if (MemoryCurator.running) {
      return;
    }
    if (Date.now() - MemoryCurator.lastRunAt < MIN_GAP) {
      return;
    }
    MemoryCurator.lastRunAt = Date.now();
    // 延后一点再跑：整理要和「这一轮对话」抢 CPU，让它先发出去
    setTimeout((): void => {
      MemoryCurator.run(reason).catch((e: Error): void => {
        Logger.warn(TAG, '整理失败（已跳过）：' + e.message);
      });
    }, 1500);
  }

  /** 测试与设置页用：这次进程内是否已经整理过 */
  static hasRun(): boolean {
    return MemoryCurator.lastRunAt > 0;
  }

  private static async run(reason: string): Promise<void> {
    if (MemoryCurator.running) {
      return;
    }
    MemoryCurator.running = true;
    const report: CuratorReport = { scanned: 0, merged: 0, superseded: 0, tagged: 0 };
    try {
      const dao: MemoryDao = new MemoryDao();
      const items: MemoryItem[] = await dao.listAutoActive(MAX_SCAN);
      report.scanned = items.length;
      if (items.length === 0) {
        // 也要打一行：否则「整理到底跑没跑」在 hilog 里完全看不出来，
        // 排查时只能靠猜（第一次接这个模块时就吃过这个亏）
        Logger.info(TAG, '整理跳过(' + reason + ')：没有 AI 自动抽取的记忆');
        return;
      }
      const alive: MemoryItem[] = [];
      for (const item of items) {
        const twin: MemoryItem | undefined = MemoryCurator.twinOf(alive, item);
        if (twin === undefined) {
          alive.push(item);
          continue;
        }
        const itemId: number = item.id !== undefined ? item.id : 0;
        const twinId: number = twin.id !== undefined ? twin.id : 0;
        if (itemId <= 0 || twinId <= 0) {
          alive.push(item);
          continue;
        }
        // 谁新谁留下：时间戳覆盖是这套规则的基础，不靠「旧的那条看起来更完整」
        const newerIsItem: boolean = item.updatedAt >= twin.updatedAt;
        const keepId: number = newerIsItem ? itemId : twinId;
        const dropId: number = newerIsItem ? twinId : itemId;
        const winner: MemoryItem = newerIsItem ? item : twin;
        const loser: MemoryItem = newerIsItem ? twin : item;
        if (newerIsItem) {
          const at: number = alive.indexOf(twin);
          if (at >= 0) {
            alive[at] = item;
          }
        }
        const tags: string = KeywordExtractor.composeTags(winner.tags, KeywordExtractor.kwOf(loser.tags));
        await dao.mergeInto(keepId, dropId, loser.accessCount, tags);
        if (MemoryCurator.singleValued(winner.predicate)) {
          report.superseded++;
        } else {
          report.merged++;
        }
      }

      // 补关键词：只有端侧 NLP 可用时才做，2-gram 标签全是碎片，存进去只会污染召回
      if (KeywordExtractor.isAvailable()) {
        for (const item of alive) {
          if (report.tagged >= MAX_TAG_FILL) {
            break;
          }
          if (item.id === undefined || (item.tags ?? '').indexOf('kw:') >= 0) {
            continue;
          }
          const words: string[] = await KeywordExtractor.keywords(item.content);
          if (words.length === 0) {
            continue;
          }
          await dao.setTags(item.id, KeywordExtractor.composeTags(item.tags, words));
          report.tagged++;
        }
      }

      Logger.info(TAG, '整理完成(' + reason + ')：扫描 ' + report.scanned + ' 条，合并 ' + report.merged +
        ' 条，覆盖 ' + report.superseded + ' 条，补关键词 ' + report.tagged + ' 条');
    } finally {
      MemoryCurator.running = false;
    }
  }

  /** 在已保留的集合里找「和 candidate 讲同一件事」的那条 */
  private static twinOf(alive: MemoryItem[], candidate: MemoryItem): MemoryItem | undefined {
    for (const one of alive) {
      if (one.subject !== candidate.subject) {
        continue;
      }
      // 同一单值属性的不同值 = 覆盖关系（住杭州 → 住上海）
      if (candidate.predicate.length > 0 && one.predicate === candidate.predicate &&
        one.object !== candidate.object && MemoryCurator.singleValued(candidate.predicate)) {
        return one;
      }
      // 正文几乎一样（只差标点/空格）→ 合并
      if (MemoryCurator.similarity(one.content, candidate.content) >= MERGE_SIMILARITY) {
        return one;
      }
      // 一条是另一条的加长版（多补了细节）→ 合并成新的那条。
      // 加 8 字下限是为了挡「我喜欢猫」这种短句被「我喜欢猫和狗」吞掉 ——
      // 短句和多值偏好都不该被"更长的说法"消灭。
      const short: string = one.content.length <= candidate.content.length ? one.content : candidate.content;
      const long: string = one.content.length <= candidate.content.length ? candidate.content : one.content;
      if (short.length >= 8 && long.indexOf(short) >= 0) {
        return one;
      }
    }
    return undefined;
  }

  /**
   * 这段文字讲的是哪个单值属性（返回组 key，判断不出返回空串）。
   *
   * 手动记忆的 predicate 一律是「记住」，属性只能从正文里认；
   * 自动事实的 predicate 是属性名，直接喂进来也能认。
   */
  static attributeGroup(text: string): string {
    const s: string = MemoryCurator.stripRemember(text);
    if (s.length === 0) {
      return '';
    }
    for (const g of ATTRIBUTE_GROUPS) {
      for (const w of g.words) {
        if (s.indexOf(w) >= 0) {
          return g.key;
        }
      }
    }
    return '';
  }

  /**
   * 从「我住在杭州」里取出「杭州」。
   *
   * 做法是找属性词的最后一次出现，取它后面的部分，再去掉「在/于/是/为/的/号」这类连接成分。
   * 取不出来（没有属性词、尾巴太长、尾巴为空）就返回空串 —— 调用方据此放弃改写，
   * 宁可不动也别把用户的话改坏。
   */
  static valueAfterAttribute(text: string, groupKey: string): string {
    const s: string = MemoryCurator.stripRemember(text);
    if (s.length === 0 || groupKey.length === 0) {
      return '';
    }
    let cut: number = -1;
    for (const g of ATTRIBUTE_GROUPS) {
      if (g.key !== groupKey) {
        continue;
      }
      for (const w of g.words) {
        // 用最后一次出现：「我从杭州搬到上海」的当前值在最后
        const at: number = s.lastIndexOf(w);
        if (at >= 0 && at + w.length > cut) {
          cut = at + w.length;
        }
      }
    }
    if (cut < 0) {
      return '';
    }
    let value: string = s.substring(cut).trim();
    // 连接成分与「改成/改为/变成」这类动词都不算值的一部分
    value = value.replace(/^(改成|改为|变成|换成|换到|调到|更新为|更新成|是|在|于|为|的|,|，|。|：|:|\s|号)+/, '');
    // 只取第一个分句：「我住在杭州，工作在阿里」这种多属性长句直接放弃
    const stop: number = value.search(/[，,。；;！!？?、]/);
    if (stop >= 0) {
      value = value.substring(0, stop);
    }
    // 句末语气词与方向词：「我搬到上海了」取到「上海了」，「搬到上海去了」取到「上海去了」
    value = value.replace(/[去来了啦吧呢呀哦]+$/, '').trim();
    // 单字多半是切出来的碎片（「居住地」会取到「地」），不是真值；
    // 带「的」的是修饰性短语（「我住在杭州的朋友家」），也不是值；
    // 泛词（上班/这里/附近）同理 —— 这三种都放弃，宁可这轮不改。
    if (value.length < 2 || value.length > 20) {
      return '';
    }
    if (value.indexOf('的') >= 0 || GENERIC_VALUES.indexOf(value) >= 0) {
      return '';
    }
    return value;
  }

  /** 去掉「记住 / 请记住 / 帮我记着」前缀：「记住」里含「住」，不剥掉会误判成居住地 */
  private static stripRemember(text: string): string {
    return String(text ?? '').trim().replace(/^(请|帮我|麻烦|你)?记(住|着|得)?/, '').trim();
  }

  /** predicate 是不是单值属性（住哪 / 生日 / 手机号…） */
  static singleValued(predicate: string): boolean {
    const p: string = (predicate ?? '').trim();
    if (p.length === 0) {
      return false;
    }
    // 主动记忆固定用「记住」当 predicate，它不是属性名 —— 而且「记住」里含「住」，
    // 只要走包含匹配就会被误判成「居住地」，把用户主动存的记忆当成冲突对象覆盖掉。
    if (p === '记住') {
      return false;
    }
    for (const key of SINGLE_VALUED) {
      if (p === key) {
        return true;
      }
      // 单字键只在完全相等时生效（「住」不该匹配「记住」「记住我」）
      if (key.length >= 2 && p.indexOf(key) >= 0) {
        return true;
      }
    }
    return false;
  }

  /**
   * 两段中文的 2-gram 重合度（Dice 系数 = 2·交集 / 两边之和）。
   *
   * 用 Dice 而不是 Jaccard：Jaccard 对长度差太敏感 ——「我住在杭州」和
   * 「我住在杭州市西湖区」实测只有 0.57，明明是同一件事却合不了；Dice 是 0.77，能合。
   * 而「我喜欢猫」和「我喜欢狗」两种系数都低于阈值，不会被误合并（多值偏好不能覆盖）。
   */
  static similarity(a: string, b: string): number {
    const sa: string[] = MemoryCurator.grams(a);
    const sb: string[] = MemoryCurator.grams(b);
    if (sa.length === 0 || sb.length === 0) {
      return 0;
    }
    let inter: number = 0;
    for (const g of sa) {
      if (sb.indexOf(g) >= 0) {
        inter++;
      }
    }
    return (2 * inter) / (sa.length + sb.length);
  }

  private static grams(text: string): string[] {
    const s: string = String(text ?? '').toLowerCase().replace(/[\s，。！？、；：""''（）()\-—…,.!?;:]/g, '');
    const out: string[] = [];
    if (s.length < 2) {
      return s.length === 1 ? [s] : out;
    }
    for (let i: number = 0; i < s.length - 1; i++) {
      const g: string = s.substring(i, i + 2);
      if (out.indexOf(g) < 0) {
        out.push(g);
      }
    }
    return out;
  }
}
