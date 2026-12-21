import { textProcessing } from '@kit.NaturalLanguageKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppContext } from '../common/AppContext';
import { MemoryPolicy } from './MemoryPolicy';

const TAG: string = 'NlpKeywords';
const RESULT_FILE: string = '/nlp_probe.txt';

/** 一次分析最多取几个实词：再多，SQL 的 LIKE 条件就会比命中本身还长 */
const WORD_CAP: number = 12;
/** 查询缓存条数（同一句话在一轮里会被调两次：记忆召回 + 事件召回） */
const CACHE_MAX: number = 32;
/** 单次调用超时：端侧 NLP 是本地推理，正常几十毫秒；超过这个数就当它不可用 */
const CALL_TIMEOUT: number = 800;
/**
 * 热路径上的初始化等待上限。
 * 这个是发消息的必经之路，等太久用户会觉得"卡住了" —— 1.2 秒拿不到就先走 2-gram，
 * 探针那边会继续把模型加载完，下一次调用就能用上。
 */
const INIT_TIMEOUT: number = 1200;
/** 探针专用的初始化超时：后台跑，可以等久一点，只为拿到真实结论 */
const PROBE_TIMEOUT: number = 6000;

/**
 * 这些词切出来对召回毫无帮助：它们在任何一句话里都会出现，
 * 存成 kw: 标签只会让每条记忆都命中每一次查询。
 */
const STOP_WORDS: string[] = [
  '的', '了', '是', '在', '和', '我', '你', '他', '她', '它', '我们', '你们', '他们',
  '这', '那', '这个', '那个', '这些', '那些', '一个', '一些', '有', '没有', '不', '也',
  '都', '就', '很', '还', '又', '把', '被', '给', '让', '对', '从', '到', '为', '以',
  '及', '与', '或', '但', '但是', '而且', '因为', '所以', '如果', '虽然', '然后',
  '什么', '怎么', '为什么', '哪个', '哪些', '可以', '应该', '需要', '自己', '事情',
  '东西', '时候', '问题', '一下', '就是', '不是', '知道', '觉得', '这样', '那样',
  '今天', '明天', '昨天', '现在', '刚才', '之后', '之前', '还有', '以及',
  // 单字泛名词：「事、话、人」在任何一句话里都可能出现，存成 kw: 等于给每条记忆都发一张通行证
  '事', '话', '人', '年', '月', '日', '天', '次', '点', '样', '方面'
];

/**
 * 轻动词/泛动作词：语法上当动词，语义上不指向任何实体。
 * 实测这台机器会把「看看」切成 v、「改」切成 vd，这些进了 kw: 只会拉低召回精度。
 */
const LIGHT_VERBS: string[] = [
  '看看', '试试', '想想', '说说', '聊聊', '问问', '听听', '找找', '查查',
  '帮忙', '帮', '弄', '搞', '做', '用', '去', '来', '给', '让', '说', '看', '听',
  '找', '问', '告诉', '需要', '想要', '希望', '打算', '准备', '开始', '继续'
];

/** 查询缓存一项 */
interface KwCacheEntry {
  key: string;
  words: string[];
  at: number;
}

/**
 * 端侧关键词/实体抽取（P1 的「语义检索」替代品）。
 *
 * 这是一次探针式接入：`@kit.NaturalLanguageKit` 的 textProcessing 在部分机型上
 * 根本没有对应服务（返回 801/1011200002），所以这里的每一层都必须能静默降级：
 *
 *   分词成功 → 用实词（按词性过滤停用词）
 *   分词失败 / 超时 / 返回空 → 回退 MemoryPolicy.terms() 的 2-gram
 *   初始化失败 → 整个进程内不再尝试，直接走 2-gram
 *
 * 铁律：**任何异常都不许冒到调用方**。记忆召回是发消息前的热路径，
 * 端侧 NLP 挂了顶多召回质量差一点，绝不能因此发不出消息。
 */
export class KeywordExtractor {
  /** 0 = 还没探过；1 = 可用；-1 = 不可用（本进程内不再尝试） */
  private static state: number = 0;
  private static initing: Promise<boolean> | undefined = undefined;
  private static cache: KwCacheEntry[] = [];
  /** 失败只打一次日志，避免每轮对话刷屏 */
  private static complained: boolean = false;

  /**
   * 冷启动探针（EntryAbility 调用）：只做一次，结果写 hilog + filesDir/nlp_probe.txt。
   * 和 AipProbe 一样，探针不改变任何记忆行为，只回答「这台机器到底行不行」。
   */
  static probeOnce(): void {
    setTimeout((): void => {
      KeywordExtractor.probe().catch((e: Error): void => {
        hilog.warn(0x0000, TAG, 'probe crashed: %{public}s', e.message);
      });
    }, 3000);
  }

  /**
   * 取一句查询里的实词。永不抛错，失败就是 2-gram。
   * 调用方（buildContextSection / 事件召回）直接 await 即可。
   */
  static async keywords(text: string): Promise<string[]> {
    const src: string = KeywordExtractor.clean(text);
    if (src.length === 0) {
      return [];
    }
    const hit: string[] | undefined = KeywordExtractor.cached(src);
    if (hit !== undefined) {
      return hit;
    }
    let words: string[] = [];
    try {
      if (await KeywordExtractor.ensure()) {
        const segs: Array<textProcessing.WordSegment> = await KeywordExtractor.withTimeout(
          textProcessing.getWordSegment(src), CALL_TIMEOUT);
        words = KeywordExtractor.pick(segs);
        // 实体补齐：分词会把地名/人名切碎（「西湖区」→「西湖」+「区」），
        // 实体接口给的是整块，补进来召回更准。它自己吞异常，失败就是没补上。
        for (const e of await KeywordExtractor.entities(src)) {
          if (words.length >= WORD_CAP) {
            break;
          }
          if (words.indexOf(e) < 0) {
            words.push(e);
          }
        }
      }
    } catch (e) {
      KeywordExtractor.warnOnce('分词失败，回退 2-gram：' + (e as Error).message);
    }
    if (words.length === 0) {
      // 回退不是「降级提示」，是设计的一部分：分词没结果时 2-gram 一样能召回
      words = MemoryPolicy.terms(src).slice(0, WORD_CAP);
    }
    KeywordExtractor.remember(src, words);
    return words;
  }

  /** 取实体（人名 / 地名 / 组织 / 时间…）。同样永不抛错，失败返回空数组 */
  static async entities(text: string): Promise<string[]> {
    const src: string = KeywordExtractor.clean(text);
    if (src.length === 0) {
      return [];
    }
    try {
      if (!await KeywordExtractor.ensure()) {
        return [];
      }
      const list: Array<textProcessing.Entity> = await KeywordExtractor.withTimeout(
        textProcessing.getEntity(src), CALL_TIMEOUT);
      const out: string[] = [];
      for (const one of list) {
        const word: string = String(one.text ?? '').trim();
        if (word.length >= 2 && out.indexOf(word) < 0 && out.length < 6) {
          out.push(word);
        }
      }
      return out;
    } catch (e) {
      KeywordExtractor.warnOnce('实体抽取失败，按无实体处理：' + (e as Error).message);
      return [];
    }
  }

  /** 本进程内 NLP 是否可用（只用于日志与设置页说明，不参与业务判断） */
  static isAvailable(): boolean {
    return KeywordExtractor.state === 1;
  }

  /**
   * 把关键词并进 tags（`kw:<词>`）。
   *
   * 存标签而不是每次临场算：召回发生在发消息前的热路径上，几万条记忆逐条分词是灾难；
   * 写一次、读一万次，代价只在写入侧的几十毫秒。
   * 老标签里的 kw: 先清掉再重建，避免关键词越攒越多、SQL 的 LIKE 越来越慢。
   */
  static composeTags(existing: string, words: string[]): string {
    const kept: string[] = [];
    const old: string[] = (existing ?? '').split(',');
    for (const token of old) {
      const t: string = token.trim();
      if (t.length === 0 || t.startsWith('kw:')) {
        continue;
      }
      if (kept.indexOf(t) < 0) {
        kept.push(t);
      }
    }
    let added: number = 0;
    for (const word of words) {
      const w: string = word.trim();
      if (w.length === 0 || w.length > 20 || added >= 8) {
        continue;
      }
      const token: string = 'kw:' + w;
      if (kept.indexOf(token) < 0) {
        kept.push(token);
        added++;
      }
    }
    return kept.join(',');
  }

  /** 从 tags 里取出已有的关键词（合并两条记忆的标签时用） */
  static kwOf(tags: string): string[] {
    const out: string[] = [];
    for (const token of (tags ?? '').split(',')) {
      const t: string = token.trim();
      if (t.startsWith('kw:') && t.length > 3) {
        out.push(t.substring(3));
      }
    }
    return out;
  }

  private static async probe(): Promise<void> {
    const lines: string[] = ['NLP probe @ ' + new Date().toISOString()];
    const t0: number = Date.now();
    let ok: boolean = false;
    try {
      ok = await KeywordExtractor.withTimeout(textProcessing.init(), PROBE_TIMEOUT);
      lines.push('[1] init ' + (ok ? 'OK' : 'FALSE') + ' ' + (Date.now() - t0) + ' ms');
    } catch (e) {
      const err = e as BusinessError;
      lines.push('[1] init FAIL code=' + err.code + ' msg=' + err.message);
    }
    KeywordExtractor.state = ok ? 1 : -1;
    if (!ok) {
      lines.push('[2] NLP 在本机不可用，关键词走 2-gram 回退');
      KeywordExtractor.dump(lines);
      return;
    }
    const samples: string[] = [
      '我养了一只叫团子的橘猫，它对花生过敏',
      '下周三要去杭州出差，顺便看看西湖',
      '帮我把备忘录里的项目预算改到 30 万'
    ];
    for (const s of samples) {
      const ts: number = Date.now();
      try {
        const segs: Array<textProcessing.WordSegment> = await KeywordExtractor.withTimeout(
          textProcessing.getWordSegment(s), CALL_TIMEOUT);
        const pairs: string[] = [];
        for (const seg of segs) {
          pairs.push(seg.word + '/' + seg.wordTag);
        }
        lines.push('[3] seg "' + s + '" ' + (Date.now() - ts) + ' ms -> ' + pairs.join(' '));
        lines.push('[3] pick -> ' + KeywordExtractor.pick(segs).join(','));
      } catch (e) {
        const err = e as BusinessError;
        lines.push('[3] seg FAIL "' + s + '" code=' + err.code + ' msg=' + err.message);
      }
      try {
        const ents: Array<textProcessing.Entity> = await KeywordExtractor.withTimeout(
          textProcessing.getEntity(s), CALL_TIMEOUT);
        const out: string[] = [];
        for (const one of ents) {
          out.push(one.text + '/' + one.type);
        }
        lines.push('[4] entity -> ' + out.join(' '));
      } catch (e) {
        const err = e as BusinessError;
        lines.push('[4] entity FAIL code=' + err.code + ' msg=' + err.message);
      }
    }
    KeywordExtractor.dump(lines);
  }

  /** 幂等初始化；不可用时立刻返回 false，不重复等 */
  private static async ensure(): Promise<boolean> {
    if (KeywordExtractor.state === 1) {
      return true;
    }
    if (KeywordExtractor.state === -1) {
      return false;
    }
    if (KeywordExtractor.initing === undefined) {
      KeywordExtractor.initing = (async (): Promise<boolean> => {
        try {
          const ok: boolean = await KeywordExtractor.withTimeout(textProcessing.init(), INIT_TIMEOUT);
          KeywordExtractor.state = ok ? 1 : -1;
          hilog.info(0x0000, TAG, 'textProcessing init %{public}s', ok ? 'ok' : 'false');
          return ok;
        } catch (e) {
          const err = e as BusinessError;
          const msg: string = err.message !== undefined ? err.message : '';
          if (msg.indexOf('timeout') >= 0) {
            // 只是慢，不是坏：把这次尝试作废，下次对话再试（探针那边会继续等它加载完）
            KeywordExtractor.initing = undefined;
            KeywordExtractor.warnOnce('初始化超时，本次先走 2-gram：' + msg);
            return false;
          }
          KeywordExtractor.state = -1;
          KeywordExtractor.warnOnce('textProcessing init 失败，本进程改用 2-gram：' +
            err.code + ' ' + msg);
          return false;
        }
      })();
    }
    const pending: Promise<boolean> | undefined = KeywordExtractor.initing;
    if (pending === undefined) {
      return false;
    }
    return await pending;
  }

  /**
   * 只留实词。
   * 词性按首字母粗筛：n*（名词）/ v*（动词）/ a*（形容词）/ i、j（成语、简称）、eng（英文）。
   * 不走白名单是因为各家分词器的 tag 集略有差异，粗筛不会漏掉整类词。
   */
  private static pick(segs: Array<textProcessing.WordSegment>): string[] {
    const out: string[] = [];
    for (const seg of segs) {
      const word: string = String(seg.word ?? '').trim();
      const tag: string = String(seg.wordTag ?? '').toLowerCase();
      if (word.length === 0 || STOP_WORDS.indexOf(word) >= 0) {
        continue;
      }
      if (LIGHT_VERBS.indexOf(word) >= 0) {
        continue;
      }
      if (/^[0-9.]+$/.test(word)) {
        continue;
      }
      const isVerb: boolean = tag.startsWith('v');
      // 重叠式动词（看看/试试/想想）：AA 形式都是「随便做一下」，不指向任何具体对象
      if (isVerb && word.length === 2 && word.charAt(0) === word.charAt(1)) {
        continue;
      }
      const keepable: boolean = tag.startsWith('n') || isVerb ||
        tag.startsWith('a') || tag.startsWith('i') || tag.startsWith('j') ||
        tag.startsWith('eng') || tag === 'x';
      if (!keepable) {
        continue;
      }
      // 单字只有名词才留（「猫」「车」有意义，「去」「很」没有）
      if (word.length === 1 && !tag.startsWith('n')) {
        continue;
      }
      if (out.indexOf(word) < 0 && out.length < WORD_CAP) {
        out.push(word);
      }
    }
    // 长词优先：同一句里出现「杭州」和「杭州西湖」时只留长的那个。
    // kw: 标签在召回时是按子串匹配的（LIKE %kw:杭州% 能命中 kw:杭州西湖），
    // 所以留长的不会丢召回，留短的反而更容易把无关内容也拉进来。
    const kept: string[] = [];
    for (const w of out) {
      let covered: boolean = false;
      for (const other of out) {
        if (other.length > w.length && other.indexOf(w) >= 0) {
          covered = true;
          break;
        }
      }
      if (!covered) {
        kept.push(w);
      }
    }
    return kept;
  }

  private static clean(text: string): string {
    const s: string = String(text ?? '').replace(/\s+/g, ' ').trim();
    // 太长的提问截断：分词是本地推理，没必要为一段三千字的输入付这份钱
    return s.length > 200 ? s.substring(0, 200) : s;
  }

  private static cached(key: string): string[] | undefined {
    for (const entry of KeywordExtractor.cache) {
      if (entry.key === key) {
        return entry.words;
      }
    }
    return undefined;
  }

  private static remember(key: string, words: string[]): void {
    KeywordExtractor.cache.unshift({ key: key, words: words, at: Date.now() } as KwCacheEntry);
    if (KeywordExtractor.cache.length > CACHE_MAX) {
      KeywordExtractor.cache.pop();
    }
  }

  private static warnOnce(msg: string): void {
    if (KeywordExtractor.complained) {
      return;
    }
    KeywordExtractor.complained = true;
    hilog.warn(0x0000, TAG, '%{public}s', msg);
  }

  /** 给 Promise 加超时：端侧服务卡住时不能把发消息一起拖死 */
  private static withTimeout<T>(task: Promise<T>, ms: number): Promise<T> {
    return new Promise<T>((resolve: (v: T) => void, reject: (e: Error) => void): void => {
      let done: boolean = false;
      const timer: number = setTimeout((): void => {
        if (!done) {
          done = true;
          reject(new Error('timeout ' + ms + 'ms'));
        }
      }, ms);
      task.then((value: T): void => {
        if (!done) {
          done = true;
          clearTimeout(timer);
          resolve(value);
        }
      }).catch((e: Error): void => {
        if (!done) {
          done = true;
          clearTimeout(timer);
          reject(e);
        }
      });
    });
  }

  private static dump(lines: string[]): void {
    for (const line of lines) {
      hilog.info(0x0000, TAG, '%{public}s', line);
    }
    try {
      const path: string = AppContext.get().filesDir + RESULT_FILE;
      const file = fileIo.openSync(path,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, lines.join('\n'));
      fileIo.closeSync(file);
    } catch (e) {
      hilog.error(0x0000, TAG, 'write probe failed: %{public}s', (e as Error).message);
    }
  }
}
