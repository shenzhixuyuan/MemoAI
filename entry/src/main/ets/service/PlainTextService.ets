/**
 * Markdown → 纯文本：朗读稿（forSpeech）与复制稿（forCopy）。
 *
 * 为什么复用 MarkdownService 而不是写一串正则清洗：
 * 渲染用的解析器已经把一条回复拆成「块 + 行内片段」，`**`、`` ` ``、`[文字](url)`
 * 这些标记在 spans 里只剩 `bold / code / link` 标记位和纯文字。基于它生成文本，
 * 不会被 `2*3=6`、`a_b_c`、代码里的 `#` 弄乱，也不会漏掉嵌套。正则只补解析器
 * 不覆盖的部分：表格、任务框、HTML 标签、emoji、裸 URL、公式、图片。
 *
 * 两个出口的差异只在该差异成立的地方：
 * - 代码块：朗读跳过（念「这里有一段代码」），复制保留正文（拿代码去别处跑是刚需）；
 * - 表格：朗读只报尺寸，复制转 tab 分隔（粘进 Excel 直接成型）；
 * - 裸链接：朗读删（念出来是噪音），复制保留（用户常要的就是这个地址）。
 */

import { MarkdownService, MdBlock, MdBlockKind, MdSpan, MdTable, MdTablePull } from './MarkdownService';

/** 表格占位符：解析器会把表格当普通段落，先抽出来换成占位行，渲染时再换回去 */
const PH: string = '\u0001';

/** 文本上限：与 TtsService.TEXT_MAX 对齐，清洗层不再设第二道不同口径的闸 */
const SPEECH_MAX: number = 3000;

/** 零宽字符：复制来的文本常带 U+2060，之前踩过它让命令匹配失败的坑 */
const ZERO_WIDTH: RegExp = /[\u200B-\u200D\u2060\uFEFF]/g;

/**
 * emoji 分段清理。全部用 BMP 内的显式范围或代理对，不用 \u{...}：
 * ArkTS 运行时对 u flag 的支持不如 V8 稳，显式范围在任何引擎上都一样。
 * U+1F000–U+1FAFF 整个区间都是图形符号（含国旗、肤色修饰、麻将），删了不会伤正文；
 * U+2600–U+27BF 是杂项符号与 dingbats（★☆✓☀），中文正文里几乎不出现。
 */
const EMOJI_PATTERNS: RegExp[] = [
  /[\uD83C-\uD83F][\uDC00-\uDFFF]/g,
  /[\u2600-\u27BF]/g,
  /[\u2B00-\u2BFF]/g,
  /[\uFE0E\uFE0F\u20E3]/g,
  /[\u00A9\u00AE\u203C\u2049\u2122\u2139\u24C2\u3030\u303D\u3297\u3299]/g
];

/** 裸链接：朗读要删，复制要留。结尾排除中英文标点，否则会把句号一起吃进去 */
const URL_PATTERN: RegExp = /(https?:\/\/|www\.)[^\s<>()（）\[\]、，。！？；：]+/gi;

/** 图片 ![alt](url)：解析器会把 `[alt](url)` 当链接、把 `!` 留在文字里，必须提前整体处理 */
const IMAGE_PATTERN: RegExp = /!\[([^\]]*)\]\([^)]*\)/g;

const CN_ORDINAL: string[] = [
  '一', '二', '三', '四', '五', '六', '七', '八', '九', '十',
  '十一', '十二', '十三', '十四', '十五', '十六', '十七', '十八', '十九', '二十'
];

/** 句末标点：朗读稿补停顿、截断找落点都用它 */
const SENTENCE_END: string = '。！？!?…；;：:、，,.';

export class PlainTextService {
  /** 朗读稿：可直接丢给任意一家 TTS */
  static forSpeech(md: string): string {
    return PlainTextService.convert(md, true);
  }

  /** 复制稿：保留代码与表格数据，去掉标记、emoji、装饰性符号 */
  static forCopy(md: string): string {
    return PlainTextService.convert(md, false);
  }

  private static convert(md: string, speech: boolean): string {
    if (md.length === 0) {
      return '';
    }
    let text: string = md.replace(/\r\n?/g, '\n').replace(ZERO_WIDTH, '');
    text = PlainTextService.stripImages(text, speech);
    const pulled: MdTablePull = MarkdownService.extractTables(text);
    const blocks: MdBlock[] = MarkdownService.parse(pulled.body);
    const parts: string[] = [];
    let prevCode: boolean = false;

    for (let i: number = 0; i < blocks.length; i++) {
      const block: MdBlock = blocks[i];
      if (block.kind === MdBlockKind.CODE) {
        // 连续多个代码块只提示一次：否则「这里有一段代码」会连着念三遍
        if (speech) {
          if (!prevCode) {
            parts.push('（这里有一段代码）');
          }
        } else {
          const code: string = block.spans.length > 0 ? block.spans[0].text : '';
          if (code.trim().length > 0) {
            // 相邻代码块之间留一行：直接拼会粘成一个脚本，粘贴出去无法区分
            if (prevCode) {
              parts.push('');
            }
            parts.push(code.replace(/\s+$/, ''));
          }
        }
        prevCode = true;
        continue;
      }
      prevCode = false;

      if (block.kind === MdBlockKind.HR) {
        continue; // 分隔线纯装饰，两种出口都删
      }

      const raw: string = PlainTextService.renderSpans(block.spans, speech);
      const lines: string[] = raw.split('\n');
      const out: string[] = [];

      for (let j: number = 0; j < lines.length; j++) {
        const line: string = lines[j];
        // 表格占位行：整行就是一个 \u0001N\u0001
        const ph: RegExpExecArray | null = new RegExp('^' + PH + '(\\d+)' + PH + '$').exec(line.trim());
        if (ph !== null) {
          const idx: number = parseInt(ph[1], 10);
          if (idx >= 0 && idx < pulled.tables.length) {
            out.push(PlainTextService.renderTable(pulled.tables[idx], speech));
          }
          continue;
        }
        const cleaned: string = PlainTextService.cleanLine(line, speech);
        if (cleaned.length > 0) {
          out.push(cleaned);
        }
      }
      if (out.length === 0) {
        continue;
      }

      if (block.kind === MdBlockKind.HEADING) {
        // 标题独立成句：不补标点，TTS 会和下一段连着念，听着像没换行
        const head: string = out.join(' ');
        parts.push(speech ? PlainTextService.endSentence(head) : head);
        continue;
      }

      if (block.kind === MdBlockKind.LIST) {
        const prefix: string = PlainTextService.listPrefix(block.marker, speech);
        for (let k: number = 0; k < out.length; k++) {
          const item: string = speech ? PlainTextService.endSentence(out[k]) : out[k];
          parts.push(prefix + item);
        }
        continue;
      }

      // 引用与普通段落：内容直读，不加「引用」二字（听感上纯属噪音）
      for (let k: number = 0; k < out.length; k++) {
        parts.push(out[k]);
      }
    }

    let result: string = parts.join('\n');
    // 只压多余空格，绝不压 tab、也不碰行首缩进：
    // 表格靠 tab 分列，代码靠行首空格分块，被「顺手压缩」一下就全废了
    result = result.replace(/ {2,}/g, ' ').replace(/\n{3,}/g, '\n\n').trim();
    if (speech) {
      result = PlainTextService.clamp(result);
    }
    return result;
  }

  // ── 行内 ────────────────────────────────────────────────────────────────

  /**
   * spans → 文本。链接的 url 在解析阶段就已经被丢掉，这里只剩 link 标记位。
   *
   * 引用角标（span.cite > 0）两个出口都直接丢弃：它只是「这句话出自第几条网页」的编号，
   * 念出来是「方括号二」，粘出去是 `[2]`，两种都是纯噪音。角标真正有用的地方在界面上 ——
   * 渲染成小上标并且能点开对应网页（见 MarkdownView）。
   */
  private static renderSpans(spans: MdSpan[], speech: boolean): string {
    let out: string = '';
    for (let i: number = 0; i < spans.length; i++) {
      const span: MdSpan = spans[i];
      if (span.cite > 0) {
        continue;
      }
      if (span.code && speech) {
        out += PlainTextService.inlineCode(span.text);
        continue;
      }
      out += span.text;
    }
    return out;
  }

  /**
   * 行内代码：短标识符照念（useState、user.name），含代码符号的念「（代码）」。
   * 念 `console.log(a, b)` 会变成「console 点 log 括号 a 逗号 b 括号」，比不念更糟。
   */
  private static inlineCode(raw: string): string {
    const code: string = raw.trim();
    if (code.length === 0) {
      return '';
    }
    if (code.length <= 16 && !/[\/\\(){}<>=;|$"]/.test(code)) {
      return code;
    }
    return '（代码）';
  }

  /** 图片：朗读取 alt（没有就念「图片」），复制留「[图片] alt」 */
  private static stripImages(text: string, speech: boolean): string {
    let out: string = text;
    const matches: RegExpExecArray[] = [];
    IMAGE_PATTERN.lastIndex = 0;
    let m: RegExpExecArray | null = IMAGE_PATTERN.exec(text);
    while (m !== null) {
      matches.push(m);
      m = IMAGE_PATTERN.exec(text);
    }
    // 从后往前替换：前面的下标不会被后面的改动影响
    for (let k: number = matches.length - 1; k >= 0; k--) {
      const hit: RegExpExecArray = matches[k];
      const alt: string = hit.length > 1 && hit[1] !== undefined ? hit[1].trim() : '';
      const rep: string = speech
        ? (alt.length > 0 ? alt : '（图片）')
        : ('[图片]' + (alt.length > 0 ? ' ' + alt : ''));
      out = out.substring(0, hit.index) + rep + out.substring(hit.index + hit[0].length);
    }
    return out;
  }

  /** 单行清洗：HTML、转义、残留反引号、公式、裸链接、emoji、空白 */
  private static cleanLine(text: string, speech: boolean): string {
    let s: string = text;
    s = s.replace(/<br\s*\/?>/gi, '\n');
    // 只删已知 HTML 标签。不做「删所有 <...>」——那会把 List<String> 削成 List
    s = s.replace(/<\/?(p|div|span|strong|em|code|pre|a|ul|ol|li|table|tr|td|th|h[1-6]|blockquote|hr|img|font|sup|sub|details|summary|kbd|mark)(\s[^>]*)?>/gi, '');
    s = s.replace(/\\\*/g, '*').replace(/\\_/g, '_').replace(/\\`/g, '`').replace(/\\\|/g, '|');
    s = s.replace(/`+/g, ''); // 流式时未闭合的反引号
    s = s.replace(/~~/g, ''); // 删除线：解析器不认，留着会被念成「波浪波浪」
    s = s.replace(/^\[\s?[xX]?\s?\]\s*/, ''); // 任务列表的复选框

    if (speech) {
      // 公式：$$...$$ 跨行，$...$ 不跨行且首字符不能是数字 —— 否则「$5 到 $10」会被当公式
      s = s.replace(/\$\$[\s\S]*?\$\$/g, '（公式）');
      s = s.replace(/\$([^\d\s$][^$\n]{0,78}[^\s$]?)\$/g, '（公式）');
      s = s.replace(URL_PATTERN, '');
      s = s.replace(/[（(]\s*[)）]/g, ''); // 链接删掉后留下的空括号
      s = s.replace(/[＜<]\s*[>＞]/g, '');  // <https://…> 删完剩下 <>
    } else {
      // 复制侧：<https://…> 的尖括号是 Markdown 包裹语法，留 URL 去括号
      s = s.replace(/[＜<](https?:\/\/[^>＞\s]+)[>＞]/gi, '$1');
    }

    for (let i: number = 0; i < EMOJI_PATTERNS.length; i++) {
      s = s.replace(EMOJI_PATTERNS[i], '');
    }

    s = s.replace(/[\u00A0\u3000]/g, ' ');
    s = s.replace(/[ \t]{2,}/g, ' ');
    s = s.replace(/\s+([，。！？；：、）】」’])/g, '$1'); // 标点前不留空格
    s = s.replace(/([（【「‘])\s+/g, '$1');
    return s.trim();
  }

  private static endSentence(s: string): string {
    if (s.length === 0) {
      return s;
    }
    const last: string = s.charAt(s.length - 1);
    if (SENTENCE_END.indexOf(last) >= 0) {
      return s;
    }
    return s + '。';
  }

  /** 列表前缀：无序直接去掉（「•」念不出东西），有序转中文序数（「1.」会被念成「1点」） */
  private static listPrefix(marker: string, speech: boolean): string {
    if (marker.length === 0) {
      return '';
    }
    if (!speech) {
      return marker === '•' ? '- ' : marker + ' ';
    }
    if (marker === '•') {
      return '';
    }
    const n: number = parseInt(marker, 10);
    if (!isNaN(n) && n >= 1 && n <= 20) {
      return '第' + CN_ORDINAL[n - 1] + '，';
    }
    return marker + ' ';
  }

  // ── 表格 ────────────────────────────────────────────────────────────────

  private static renderTable(table: MdTable, speech: boolean): string {
    if (speech) {
      // 念单元格等于念一串没有上下文的数字，需要具体数据时看屏幕更快
      return '（这里有一张 ' + String(table.rowCount) + ' 行 ' + String(table.colCount) + ' 列的表格）';
    }
    const lines: string[] = [];
    for (let i: number = 0; i < table.cells.length; i++) {
      lines.push(table.cells[i].join('\t'));
    }
    return lines.join('\n');
  }

  // ── 截断 ────────────────────────────────────────────────────────────────

  /** 超长按最近的句末标点切，绝不切半个词；切了就说清楚，别让用户以为回复到这儿就完了 */
  private static clamp(s: string): string {
    if (s.length <= SPEECH_MAX) {
      return s;
    }
    let cut: number = -1;
    for (let i: number = SPEECH_MAX; i >= Math.floor(SPEECH_MAX * 0.6); i--) {
      if (SENTENCE_END.indexOf(s.charAt(i)) >= 0) {
        cut = i + 1;
        break;
      }
    }
    if (cut < 0) {
      cut = SPEECH_MAX;
    }
    return s.substring(0, cut) + '\n（内容较长，先读到这里）';
  }
}
