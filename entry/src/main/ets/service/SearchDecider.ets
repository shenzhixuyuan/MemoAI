/**
 * 该不该联网：一个纯函数，判断「这句话是不是在问一件正在变化的事实」。
 *
 * 为什么要有它：开关一开就把每条消息都搜一遍，等于给「1+1 等于几」也付一次检索 +
 * 一段资料块进 prompt 的成本。省下来的主要是 token（资料块），顺带省一次网络往返。
 *
 * 规则全部是可解释的字符串命中，不做模型分类 —— 那要再发一次请求，
 * 省下的钱又花回去了。要加一条新场景，往下面的数组里加词即可。
 *
 * ---
 *
 * 【1.13 的重大修正：自动档曾经约等于「每条」】
 *
 * 1.12 及之前，「今天 / 现在 / 目前 / 最近 / 明天」这类词命中就返回 needed=true。
 * 写这个判断时脑子里想的是「今天天气怎么样」这种问句，但实际语料完全是另一回事：
 * 这是个陪聊 + 记事的应用，用户最常说的是「今天心情有点差」「我最近总是睡不好怎么办」
 * 「我现在有点迷茫」「目前的工作没什么意思」—— **句句带时间词，句句都不需要查网页**。
 * 实测 20 句日常话里 11 句被判成要联网，用户的主观感受自然就是「自动和全开没区别」。
 *
 * 根因是把「时间副词」当成了「时效信号」。两者的区别在于：
 *   - 「最新 / 实时 / 刚刚」是在要求**外部世界此刻的状态**，命中就该搜；
 *   - 「今天 / 最近 / 现在」多数时候只是在给自己的状态**标一个时间坐标**
 *     （我最近很累），它本身不指向任何外部事实。
 *
 * 所以这一版把时间词拆成强弱两档，弱档降级为**必要条件**：
 *   弱时间词 + 一个「问事实」的标记（什么/多少/怎么样/哪…）才搜。
 * 并且新增一道「在聊自己」的拦截（SELF_WORDS）：命中心情、迷茫、睡不着这类词，
 * 说明这段文字的主体是用户自己，外面没有可查的东西。
 *
 * 取舍仍然是**宁可漏搜**：漏了顶多答得保守，用户补一句「查一下」就补上（ASK_WORDS 直接放行）；
 * 滥搜的代价是每轮都慢几百毫秒、多烧几百 token，而且答案里塞一段与问题无关的网页摘录。
 */
export interface SearchDecision {
  needed: boolean;
  reason: string;
  /**
   * 这个问题是不是「只有最近几天的资料才有意义」。
   *
   * 为 true 时检索会带上时间窗（after: N 天前），把过期资料挡在外面 ——
   * 1.061 装机截图里抓回 2026-01~05 的老文档，就是因为完全没有时间约束。
   * 明确说「查一下」但没带时效信号的（fresh=false）不加，免得把历史资料也滤掉。
   */
  fresh: boolean;
}

/** 强时效：本身就指向「外部世界此刻的样子」，命中即搜 */
const STRONG_TIME_WORDS: string[] = [
  '最新', '实时', '刚刚', '此刻', '现任', '新任'
];
/**
 * 弱时间副词：只是给一句话标个时间坐标，不构成「要查外部资料」的理由。
 * 必须再配一个事实疑问标记（FACT_MARKERS）才放行。
 */
const WEAK_TIME_WORDS: string[] = [
  '今天', '今日', '现在', '目前', '最近', '近期', '本周', '这周', '本月', '今年',
  '昨天', '明天', '当前', '这两天', '这几天', '目前为止'
];
/** 实时数值：价格、天气、比分这类只在「此刻」成立的数字 */
const FACT_WORDS: string[] = [
  '多少钱', '价格', '报价', '股价', '汇率', '油价', '金价', '房价', '票房', '比分', '赛程',
  '天气', '气温', '温度', '空气质量', '排名', '销量', '航班', '限行', '涨停', '市值'
];
/** 事件进展：新闻类问题的答案天然带日期 */
const NEWS_WORDS: string[] = [
  '新闻', '热点', '头条', '发布会', '上映', '开售', '上市', '财报', '裁员', '融资', '收购',
  '大选', '新规', '公告', '通报', '进展', '发生了什么', '资讯'
];
/** 用户已经明说要查 */
const ASK_WORDS: string[] = [
  '查一下', '查下', '查查', '搜一下', '搜搜', '搜一搜', '帮我查', '帮我搜', '联网',
  '官网', '网址', '来源', '引用'
];
/** 问时间点：产品啥时候发、政策啥时候生效，模型的知识截止日之外全是猜 */
const WHEN_WORDS: string[] = ['什么时候', '哪年', '哪一年', '几月', '几号', '哪天', '几时', '多久'];
/** 写作类：改的是手上这段文字，不需要外部资料 */
const WRITING_WORDS: string[] = [
  '翻译', '改写', '润色', '总结', '概括', '缩写', '扩写', '续写', '起名', '写诗', '写首', '写一首',
  '写一篇', '写一句', '写邮件', '写文案', '写一段', '写个', '起草'
];
/** 代码类：答案取决于报错和上下文，搜网页反而多是噪音 */
const CODE_WORDS: string[] = [
  '报错', '堆栈', 'traceback', 'exception', '空指针', '怎么实现', '如何实现', '算法',
  '正则', '编译', '性能优化', '接口文档'
];
/** 寒暄：短句命中就不用往下判了（"最近过得怎么样"这类带时间词的寒暄要单独拦） */
const CHAT_WORDS: string[] = [
  '你好', '谢谢', '在吗', '哈哈', '早安', '晚安', '辛苦了', '收到', '好的',
  '最近好吗', '最近过得', '最近咋样', '最近怎么样'
];
/**
 * 在聊自己：心情、状态、身体、关系、日常选择。
 *
 * 出现这些词，说明这句话的主体是用户本人的处境 —— 外面没有可查的东西，
 * 哪怕句子里带了「今天 / 最近 / 现在」。这是 1.13 新增的一道拦截，
 * 也是「自动和全开没区别」最主要的解药：陪聊场景里这类句子占比太高了。
 *
 * 「不知道」「觉得」「感觉」看着像泛词，但在语料里几乎只出现在自述里
 * （我最近有点迷茫 / 你觉得我该不该换工作），所以一并算作自述信号。
 */
const SELF_WORDS: string[] = [
  '心情', '情绪', '感觉', '觉得', '睡不好', '睡不着', '失眠', '焦虑', '迷茫', '压力',
  '好累', '很累', '心累', '难过', '孤独', '委屈', '崩溃', '纠结', '烦', '没意思',
  '没什么', '不知道', '怎么办', '咋办', '吃什么', '穿什么', '在干嘛', '干什么',
  '紧张', '吵架', '无聊', '不想'
];
/**
 * 「问事实」的标记：弱时间词必须配一个才放行。
 *
 * 刻意**不含**「呢 / 吗 / 怎么」：
 *   - 「你现在在干嘛呢」带「呢」，但它不是要查事实；
 *   - 「我最近总是睡不好怎么办」带「怎么」，是求建议不是求资料。
 * 宁可少搜。真需要资料时用户会说「查一下」，那条路在 ASK_WORDS 里是直接放行的。
 */
const FACT_MARKERS: string[] = [
  '什么', '多少', '怎么样', '怎么了', '什么情况', '哪', '谁', '为什么', '如何', '怎样', '咋样',
  '几号', '几点', '几个', '几月', '几年', '几时', '有没有', '是不是'
];

export class SearchDecider {
  private static hit(text: string, words: string[]): boolean {
    for (const w of words) {
      if (text.indexOf(w) >= 0) {
        return true;
      }
    }
    return false;
  }

  /**
   * @param text       用户这条消息的正文（已去掉附件块）
   * @param hasAttach  这条消息是否带附件
   */
  static decide(text: string, hasAttach: boolean): SearchDecision {
    const t: string = text.trim().toLowerCase();
    if (t.length === 0) {
      return { needed: false, reason: '空消息', fresh: false };
    }
    // 附件里的内容已经是我们自己抽好的文字，模型手上就有材料，再搜反而引入无关网页
    if (hasAttach) {
      return { needed: false, reason: '附件里已有材料', fresh: false };
    }
    if (t.length <= 4) {
      return { needed: false, reason: '太短', fresh: false };
    }
    if (t.length <= 10 && SearchDecider.hit(t, CHAT_WORDS)) {
      return { needed: false, reason: '只是寒暄', fresh: false };
    }
    if (t.indexOf('http://') >= 0 || t.indexOf('https://') >= 0) {
      // 客户端读不了网页正文，把链接丢给搜索接口也只会搜回同一批链接
      return { needed: false, reason: '链接本身没法抓取', fresh: false };
    }

    const newsy: boolean = SearchDecider.hit(t, NEWS_WORDS) || SearchDecider.hit(t, ASK_WORDS);

    // 1) 用户明说要查：最高优先级，任何其它词都不该压过它
    if (SearchDecider.hit(t, ASK_WORDS)) {
      return { needed: true, reason: '你明确要求查', fresh: SearchDecider.hit(t, STRONG_TIME_WORDS) };
    }

    // 2) 在聊自己的状态：比「什么时候 / 今天」这些信号更该优先判。
    //    「我最近总是睡不好怎么办」「不知道什么时候才能好」都属这一类。新闻类不吃这条。
    if (!newsy && SearchDecider.hit(t, SELF_WORDS)) {
      return { needed: false, reason: '在聊自己的事，不需要外部资料', fresh: false };
    }

    // 3) 问的是时间点：这类问题问的必然是模型知识截止日之外的事实
    if (SearchDecider.hit(t, WHEN_WORDS)) {
      return { needed: true, reason: '问的是时间点', fresh: true };
    }

    // 4) 写作/代码类先拦一道。「帮我把今天的天气翻译成英文」里虽然有"天气"，
    //    但那只是要翻译的内容，不是要查的事实。
    //    这一步放在时间词**之前**：1.12 把时间词放在前面，导致内置胶囊
    //    「写一首关于今天的小诗」被判成要联网（当时是拿它去救"财经资讯"那条的，
    //    现在靠下面的 newsy 判断就够了）。
    const writing: boolean = SearchDecider.hit(t, WRITING_WORDS) || SearchDecider.hit(t, CODE_WORDS);
    if (writing && !newsy) {
      return { needed: false, reason: '写作/代码类，手上材料就够', fresh: false };
    }

    // 5) 实时数值 / 新闻事件：不管有没有时间词，这些词本身就在要外部资料
    if (SearchDecider.hit(t, FACT_WORDS)) {
      return { needed: true, reason: '问的是实时数值', fresh: true };
    }
    if (SearchDecider.hit(t, NEWS_WORDS)) {
      return { needed: true, reason: '新闻事件类', fresh: true };
    }

    // 6) 强时效词：「最新有什么…」「刚刚发生了什么」
    if (SearchDecider.hit(t, STRONG_TIME_WORDS)) {
      return { needed: true, reason: '问的是最新情况', fresh: true };
    }

    // 7) 弱时间词必须配一个问事实的标记才放行。
    //    「今天心情有点差」→ 时间词有、标记没有 → 不搜（1.12 在这里翻了车）
    //    「最近有什么好看的书」→ 有「什么」→ 搜
    if (SearchDecider.hit(t, WEAK_TIME_WORDS) && SearchDecider.hit(t, FACT_MARKERS)) {
      return { needed: true, reason: '问到当下的情况', fresh: true };
    }

    if (writing) {
      // 走到这里说明只有写作词：确实是手上材料就够
      return { needed: false, reason: '写作/代码类，手上材料就够', fresh: false };
    }
    return { needed: false, reason: '没问当下的事实', fresh: false };
  }
}
