/**
 * 轻量 Markdown 解析器：把 AI 回复解析成「块 + 行内片段」。
 * 只覆盖对话场景常见语法，不追求 CommonMark 全兼容，避免引入三方库。
 * 解析结果交给 MarkdownView 用 ArkUI 原生富文本（MutableStyledString）渲染。
 */

/** 块类型 */
export enum MdBlockKind {
  PARAGRAPH = 0,
  HEADING = 1,
  LIST = 2,
  QUOTE = 3,
  CODE = 4,
  HR = 5,
  TABLE = 6
}

/** 行内片段：一个片段内的粗体/斜体/代码状态一致 */
export interface MdSpan {
  text: string;
  bold: boolean;
  italic: boolean;
  code: boolean;
  link: string; // 非空表示这是链接文字
  /**
   * 引用角标的序号（0 = 不是角标）。
   *
   * 联网检索时提示词要求模型「在引用处用 [1][2] 标注来源」，正文里就会出现 `[2]`、`[4][5]`
   * 这种东西。它们不是 Markdown 语法，只是一串裸方括号数字 —— 渲染成正文大小、
   * 朗读时被念成「方括号二」，观感和听感都很蠢。解析阶段把它单独切成一个片段，
   * 渲染层就能画成小号上标并挂上点击跳转，纯文本层就能整个删掉。
   */
  cite: number;
}

/** 一个 Markdown 块 */
export interface MdBlock {
  kind: MdBlockKind;
  level: number;   // 标题级别 1~3；列表是缩进层级 0~2
  marker: string;  // 列表前缀："•" 或 "1."
  spans: MdSpan[];
  /**
   * 表格单元格（只有 TABLE 块有，第 0 行是表头）。
   * 单独放一份二维数组而不是塞进 spans：表格按行列排版，硬折成一行文字就退化成
   * 「一堆竖线」，这正是修复前 AI 回复里表格看不懂的原因。
   */
  cells?: string[][];
}

/** 表格：解析器不认 GFM 表格，先抽出来，由调用方分别渲染成纯文本或 HTML */
export interface MdTable {
  rowCount: number;
  colCount: number;
  cells: string[][];
}

export interface MdTablePull {
  body: string;
  tables: MdTable[];
}

/** 表格占位符：正文里留一行 \u0001N\u0001，渲染时再换回去 */
const TABLE_PH: string = '\u0001';
const SEP_CELL: RegExp = /^:?-{2,}:?$/;

export class MarkdownService {
  /** 解析整段文本 */
  static parse(md: string): MdBlock[] {
    const blocks: MdBlock[] = [];
    const lines: string[] = md.replace(/\r/g, '').split('\n');
    let i: number = 0;
    while (i < lines.length) {
      const trimmed: string = lines[i].trim();

      // 代码块 ```
      if (trimmed.startsWith('```')) {
        const codeLines: string[] = [];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          codeLines.push(lines[i]);
          i++;
        }
        i++; // 跳过收尾的 ```
        const codeSpan: MdSpan = {
          text: codeLines.join('\n'), bold: false, italic: false, code: true, link: '', cite: 0
        } as MdSpan;
        blocks.push({
          kind: MdBlockKind.CODE, level: 0, marker: '', spans: [codeSpan]
        } as MdBlock);
        continue;
      }

      // 空行
      if (trimmed.length === 0) {
        i++;
        continue;
      }

      // 表格：行首 | 且下一行是 |---|。判定必须排在段落前面，
      // 否则整张表会被当成「一堆竖线的普通段落」，一个字都读不出来。
      if (MarkdownService.isTableStart(lines, i)) {
        const raw: string[] = [];
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          raw.push(lines[i]);
          i++;
        }
        const table: MdTable = MarkdownService.readTable(raw);
        blocks.push({
          kind: MdBlockKind.TABLE, level: 0, marker: '', spans: [], cells: table.cells
        } as MdBlock);
        continue;
      }

      // 分隔线
      if (/^(-{3,}|\*{3,}|_{3,})$/.test(trimmed)) {
        blocks.push({ kind: MdBlockKind.HR, level: 0, marker: '', spans: [] } as MdBlock);
        i++;
        continue;
      }

      // 标题 # / ## / ###
      const hm: RegExpExecArray | null = /^(#{1,6})\s+(.*)$/.exec(trimmed);
      if (hm !== null) {
        const level: number = Math.min(hm[1].length, 3);
        blocks.push({
          kind: MdBlockKind.HEADING,
          level: level,
          marker: '',
          spans: MarkdownService.parseInline(hm[2])
        } as MdBlock);
        i++;
        continue;
      }

      // 引用 >
      if (trimmed.startsWith('>')) {
        const quoteLines: string[] = [];
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          quoteLines.push(lines[i].trim().replace(/^>\s?/, ''));
          i++;
        }
        blocks.push({
          kind: MdBlockKind.QUOTE,
          level: 0,
          marker: '',
          spans: MarkdownService.parseInline(MarkdownService.joinSoft(quoteLines))
        } as MdBlock);
        continue;
      }

      // 无序列表 - / * / +。缩进层级要保留：AI 回复里「1. 下面再挂 - 」很常见，
      // 一律 trim 成同一层会让层级关系消失，读起来像一堆并列项。
      const um: RegExpExecArray | null = /^[-*+]\s+(.*)$/.exec(trimmed);
      if (um !== null) {
        const lead: number = lines[i].length - lines[i].replace(/^\s+/, '').length;
        const level: number = Math.min(2, Math.floor(lead / 2));
        blocks.push({
          kind: MdBlockKind.LIST,
          level: level,
          marker: level === 0 ? '•' : (level === 1 ? '◦' : '▪'),
          spans: MarkdownService.parseInline(um[1])
        } as MdBlock);
        i++;
        continue;
      }

      // 有序列表 1.
      const om: RegExpExecArray | null = /^(\d+)\.\s+(.*)$/.exec(trimmed);
      if (om !== null) {
        const lead: number = lines[i].length - lines[i].replace(/^\s+/, '').length;
        const level: number = Math.min(2, Math.floor(lead / 2));
        blocks.push({
          kind: MdBlockKind.LIST,
          level: level,
          marker: om[1] + '.',
          spans: MarkdownService.parseInline(om[2])
        } as MdBlock);
        i++;
        continue;
      }

      // 普通段落：合并连续的普通行
      const para: string[] = [];
      while (i < lines.length) {
        const t: string = lines[i].trim();
        if (t.length === 0) {
          break;
        }
        if (t.startsWith('```') || t.startsWith('>') ||
            /^(#{1,6})\s/.test(t) || /^[-*+]\s/.test(t) ||
            /^\d+\.\s/.test(t) || /^(-{3,}|\*{3,}|_{3,})$/.test(t)) {
          break;
        }
        para.push(t);
        i++;
      }
      blocks.push({
        kind: MdBlockKind.PARAGRAPH,
        level: 0,
        marker: '',
        spans: MarkdownService.parseInline(para.join('\n'))
      } as MdBlock);
    }
    return blocks;
  }

  /**
   * 把表格从正文里抽出来，正文留一行占位符。
   * 代码块内的竖线是代码不是表格（有人就让 AI 写一个 markdown 表格示例当例子），
   * 所以这里必须跟踪围栏状态，否则会把代码内容当表格吃掉。
   */
  static extractTables(md: string): MdTablePull {
    const lines: string[] = md.split('\n');
    const body: string[] = [];
    const tables: MdTable[] = [];
    let i: number = 0;
    let inCode: boolean = false;

    while (i < lines.length) {
      const trimmed: string = lines[i].trim();
      if (trimmed.startsWith('```')) {
        inCode = !inCode;
        body.push(lines[i]);
        i++;
        continue;
      }
      if (!inCode && MarkdownService.isTableStart(lines, i)) {
        const raw: string[] = [];
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          raw.push(lines[i]);
          i++;
        }
        tables.push(MarkdownService.readTable(raw));
        body.push(TABLE_PH + String(tables.length - 1) + TABLE_PH);
        continue;
      }
      body.push(lines[i]);
      i++;
    }
    return { body: body.join('\n'), tables: tables } as MdTablePull;
  }

  /**
   * 把引用里连续的几行合成一段。
   *
   * 不能一律用空格连：中文换行是排版折行，不是词间空格，连出来就是
   * 「市场状 况：先给结论」，中间凭空多一个空格。两侧都是中文（或中文标点）时直接接上，
   * 只有两侧都是西文时才补空格 —— 英文句子折行后缺空格才是错的。
   */
  private static joinSoft(lines: string[]): string {
    const cjk: RegExp = /[\u4e00-\u9fa5\u3400-\u4dbf，。；：、？！（）《》“”‘’…—]/;
    let out: string = '';
    for (let i: number = 0; i < lines.length; i++) {
      if (i === 0) {
        out = lines[i];
        continue;
      }
      const prev: string = out.length > 0 ? out.charAt(out.length - 1) : '';
      const next: string = lines[i].length > 0 ? lines[i].charAt(0) : '';
      const glue: string = (cjk.test(prev) || cjk.test(next)) ? '' : ' ';
      out += glue + lines[i];
    }
    return out;
  }

  /** 行首是 | 且下一行是 |---|---| 才算表格；两者缺一都是正文里的竖线 */
  private static isTableStart(lines: string[], i: number): boolean {
    if (!lines[i].trim().startsWith('|')) {
      return false;
    }
    if (i + 1 >= lines.length) {
      return false;
    }
    const sep: string = lines[i + 1].trim();
    if (!sep.startsWith('|')) {
      return false;
    }
    const cells: string[] = MarkdownService.splitCells(sep);
    if (cells.length === 0) {
      return false;
    }
    for (let k: number = 0; k < cells.length; k++) {
      if (!SEP_CELL.test(cells[k])) {
        return false;
      }
    }
    return true;
  }

  private static splitCells(line: string): string[] {
    let t: string = line.trim();
    if (t.startsWith('|')) {
      t = t.substring(1);
    }
    if (t.endsWith('|')) {
      t = t.substring(0, t.length - 1);
    }
    const raw: string[] = t.split('|');
    const cells: string[] = [];
    for (let i: number = 0; i < raw.length; i++) {
      cells.push(raw[i].trim());
    }
    return cells;
  }

  private static readTable(raw: string[]): MdTable {
    const rows: string[][] = [];
    let col: number = 0;
    for (let i: number = 0; i < raw.length; i++) {
      if (i === 1) {
        continue; // 分隔行
      }
      const cells: string[] = MarkdownService.splitCells(raw[i]);
      if (cells.length > col) {
        col = cells.length;
      }
      rows.push(cells);
    }
    return { rowCount: rows.length, colCount: col, cells: rows } as MdTable;
  }

  /**
   * Markdown → HTML：给「复制为富文本」用。
   * 样式全部写成行内 style —— 粘贴目标里 <style> 基本不生效，语义标签（strong/em/code）
   * 才是各家都认的部分；行内 style 只是让微信、备忘录里看起来接近本来的排版。
   */
  static toHtml(md: string): string {
    const pulled: MdTablePull = MarkdownService.extractTables(md.replace(/\r\n?/g, '\n'));
    const blocks: MdBlock[] = MarkdownService.parse(pulled.body);
    const out: string[] = [];
    let listKind: number = -1; // 0 无序 / 1 有序
    let items: string[] = [];

    const flushList = (): void => {
      if (items.length === 0) {
        return;
      }
      const tag: string = listKind === 1 ? 'ol' : 'ul';
      out.push('<' + tag + ' style="margin:0 0 10px;padding-left:22px">' + items.join('') + '</' + tag + '>');
      items = [];
      listKind = -1;
    };

    for (let i: number = 0; i < blocks.length; i++) {
      const block: MdBlock = blocks[i];

      if (block.kind === MdBlockKind.LIST) {
        const kind: number = block.marker === '•' ? 0 : 1;
        if (listKind !== kind) {
          flushList();
          listKind = kind;
        }
        let item: string = MarkdownService.inlineToHtml(block.spans);
        // 任务列表的复选框：纯文本侧已经去掉，富文本侧也去掉，两边看到的内容才一致
        item = item.replace(/^\[\s?[xX]?\s?\]\s*/, '');
        items.push('<li style="margin:4px 0">' + item + '</li>');
        continue;
      }
      flushList();

      if (block.kind === MdBlockKind.CODE) {
        const code: string = block.spans.length > 0 ? block.spans[0].text : '';
        out.push('<pre style="margin:0 0 10px;padding:10px 12px;background:#F5F7F6;border-radius:8px;' +
          'font-size:13px;line-height:1.45;overflow-x:auto"><code>' +
          MarkdownService.escapeHtml(code) + '</code></pre>');
        continue;
      }
      if (block.kind === MdBlockKind.HR) {
        out.push('<hr style="border:none;border-top:1px solid #E5E5EA;margin:14px 0">');
        continue;
      }

      const inline: string = MarkdownService.inlineToHtml(block.spans);

      if (block.kind === MdBlockKind.HEADING) {
        const level: number = Math.min(Math.max(block.level, 1), 3);
        const size: number = level === 1 ? 19 : (level === 2 ? 17 : 16);
        out.push('<h' + String(level) + ' style="margin:14px 0 8px;font-size:' + String(size) +
          'px;font-weight:600;line-height:1.35">' + inline + '</h' + String(level) + '>');
        continue;
      }
      if (block.kind === MdBlockKind.QUOTE) {
        out.push('<blockquote style="margin:0 0 10px;padding:2px 0 2px 12px;border-left:3px solid #CBE7D9;' +
          'color:#555">' + inline + '</blockquote>');
        continue;
      }

      // 段落：表格占位行要单独成块，塞进 <p> 里会被浏览器移出段落、粘贴后位置错乱
      const lines: string[] = inline.split('\n');
      let para: string[] = [];
      const flushPara = (): void => {
        if (para.length === 0) {
          return;
        }
        out.push('<p style="margin:0 0 10px">' + para.join('<br>') + '</p>');
        para = [];
      };
      for (let k: number = 0; k < lines.length; k++) {
        const line: string = lines[k].trim();
        if (line.length === 0) {
          continue;
        }
        const hit: RegExpExecArray | null =
          new RegExp('^' + TABLE_PH + '(\\d+)' + TABLE_PH + '$').exec(line);
        if (hit !== null) {
          flushPara();
          const idx: number = parseInt(hit[1], 10);
          if (idx >= 0 && idx < pulled.tables.length) {
            out.push(MarkdownService.tableHtml(pulled.tables[idx]));
          }
          continue;
        }
        para.push(line);
      }
      flushPara();
    }
    flushList();

    return '<div style="font-family:-apple-system,BlinkMacSystemFont,\'PingFang SC\',sans-serif;' +
      'font-size:15px;line-height:1.6;color:#222222">' + out.join('') + '</div>';
  }

  private static inlineToHtml(spans: MdSpan[]): string {
    let out: string = '';
    for (let i: number = 0; i < spans.length; i++) {
      const span: MdSpan = spans[i];
      let t: string = MarkdownService.escapeHtml(span.text);
      if (span.code) {
        t = '<code style="padding:1px 4px;background:#F2F5F3;border-radius:4px;' +
          'font-family:Consolas,monospace;font-size:14px">' + t + '</code>';
      }
      if (span.link.length > 0) {
        t = '<a href="' + MarkdownService.escapeHtml(span.link) +
          '" style="color:#059669;text-decoration:none">' + t + '</a>';
      }
      if (span.bold) {
        t = '<strong>' + t + '</strong>';
      }
      if (span.italic) {
        t = '<em>' + t + '</em>';
      }
      out += t;
    }
    return out;
  }

  private static tableHtml(table: MdTable): string {
    const cellStyle: string = 'border:1px solid #E5E5EA;padding:6px 10px';
    const rows: string[] = [];
    for (let r: number = 0; r < table.cells.length; r++) {
      const cells: string[] = table.cells[r];
      const td: string[] = [];
      for (let c: number = 0; c < cells.length; c++) {
        const style: string = r === 0 ? cellStyle + ';background:#F6F8F7;font-weight:600' : cellStyle;
        td.push('<td style="' + style + '">' + MarkdownService.escapeHtml(cells[c]) + '</td>');
      }
      rows.push('<tr>' + td.join('') + '</tr>');
    }
    return '<table style="margin:0 0 10px;border-collapse:collapse;font-size:14px">' +
      rows.join('') + '</table>';
  }

  private static escapeHtml(s: string): string {
    return s.replace(/&/g, '&amp;').replace(/</g, '&lt;')
      .replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  }

  /**
   * 这段内容里是否有「富文本能表达、纯文本表达不了」的结构。
   *
   * 给「复制为富文本」做前置判断用：一条本来就没什么格式的回复，包成 <div><p> 粘出去
   * 和纯文本一模一样，用户只会觉得「点了富文本怎么没反应」。这种情况直接按纯文本复制，
   * 并明确告知，比写一条无意义的 HTML 记录更诚实。
   *
   * 判定宁宽勿严：多写一次 HTML 没有代价，漏判才会让有格式的内容退化成纯文本。
   */
  static hasFormatting(md: string): boolean {
    if (md.length === 0) {
      return false;
    }
    // 块级：代码块 / 标题 / 引用 / 列表 / 分隔线
    if (/^[ \t]*(```|#{1,6}\s|>|[-*+]\s|\d+\.\s)/m.test(md)) {
      return true;
    }
    if (/^(-{3,}|\*{3,}|_{3,})$/m.test(md)) {
      return true;
    }
    // 表格：有一行 | … |，且存在 |---|---| 分隔行
    if (/^[ \t]*\|.*\|[ \t]*$/m.test(md) && /^[ \t]*\|[\s:|-]+\|[ \t]*$/m.test(md)) {
      return true;
    }
    // 行内：粗体 / 删除线 / 行内代码 / 链接 / 图片 / 斜体
    if (/\*\*|__|~~/.test(md)) {
      return true;
    }
    if (/`[^`\n]+`/.test(md)) {
      return true;
    }
    if (/!?\[[^\]]*\]\([^)\s]+\)/.test(md)) {
      return true;
    }
    if (/\*[^*\s][^*\n]*\*/m.test(md) || /_[^_\s][^_\n]*_/m.test(md)) {
      return true;
    }
    return false;
  }

  /**
   * 解析一行内的粗体 / 斜体 / 行内代码 / 链接 / 引用角标。
   *
   * 角标 `[n]` 的判定必须**排在链接前面**：链接是 `[label](url)`，label 里完全可能是纯数字
   * （`[1](https://…)`），先判角标就会把它误当成引用、吞掉后面的 URL。
   * 所以角标只认「`[` + 1~2 位数字 + `]` + 后面不是 `(`」这一种形态。
   */
  static parseInline(text: string): MdSpan[] {
    const spans: MdSpan[] = [];
    let buffer: string = '';
    let bold: boolean = false;
    let italic: boolean = false;
    let code: boolean = false;
    let link: string = '';
    let i: number = 0;

    const flush = (): void => {
      if (buffer.length > 0) {
        spans.push({
          text: buffer, bold: bold, italic: italic, code: code, link: link, cite: 0
        } as MdSpan);
        buffer = '';
      }
    };

    while (i < text.length) {
      const rest: string = text.substring(i);

      // 行内代码优先级最高，代码内不解析其他标记
      if (code) {
        if (rest.startsWith('`')) {
          flush();
          code = false;
          i++;
        } else {
          buffer += text[i];
          i++;
        }
        continue;
      }
      if (rest.startsWith('`')) {
        flush();
        code = true;
        i++;
        continue;
      }

      // 粗体 ** / __
      if (rest.startsWith('**') || rest.startsWith('__')) {
        flush();
        bold = !bold;
        i += 2;
        continue;
      }

      if (rest.startsWith('[')) {
        // 引用角标 [1] / [12]：后面紧跟 ( 就是链接，交给下面的链接分支
        const cm: RegExpExecArray | null = /^\[(\d{1,2})\](?!\()/.exec(rest);
        if (cm !== null) {
          flush();
          spans.push({
            text: cm[1], bold: false, italic: false, code: false, link: '', cite: parseInt(cm[1], 10)
          } as MdSpan);
          i += cm[0].length;
          continue;
        }

        // 链接 [label](url)
        const close: number = text.indexOf('](', i);
        if (close > i) {
          const end: number = text.indexOf(')', close + 2);
          if (end > close) {
            const label: string = text.substring(i + 1, close);
            const url: string = text.substring(close + 2, end);
            flush();
            link = url;
            buffer = label;
            flush(); // 用绿色样式单独输出链接文字
            link = '';
            i = end + 1;
            continue;
          }
        }
      }

      /**
       * 单个 * / _ **不当斜体标记，按原字符输出**。
       *
       * 渲染层本来就关掉了斜体（fontStyle 恒为 Normal），解析时却还把这对符号吞掉，
       * 于是正文里的 `3*4*5` 变成「345」、`user_id` 变成「userid」——
       * 为了一个根本不会显示成斜体的语法，把用户的内容改掉了，这是纯亏。
       * 粗体走 ** / __（上面已单独处理），这里一律当普通字符。
       */
      buffer += text[i];
      i++;
    }
    flush();
    return spans;
  }
}
