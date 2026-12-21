import { convertxml } from '@kit.ArkTS';
import { OpmlEntry } from '../model/FeedModel';

/**
 * OPML 解析器（1.24）。
 *
 * OPML 只是一棵 outline：`<outline text="分类"><outline text="源名" xmlUrl="…"/></outline>`。
 * 用系统 convertxml 转换，再自己走树 —— 与 RssParser 同一个理由：
 * 真实清单里大小写、实体内、属性顺序、嵌套深度都不可预期，手写状态机迟早被打穿。
 *
 * 但 convertxml 也吃过亏（子节点在 element 数组里、属性带 @ 前缀），
 * 所以这里**再留一条正则兜底**：真正的信息只有 xmlUrl / text / title 三个属性，
 * XML 解析失败时正则可以照样把清单挖出来。宁可漏一点排版，不能整份清单进不来。
 */
const MAX_ENTRIES: number = 800;

export class OpmlParser {
  private static readonly OPTS: convertxml.ConvertOptions = {
    trim: true,
    ignoreDeclaration: true,
    ignoreInstruction: true,
    ignoreComment: true,
    ignoreDoctype: true,
    declarationKey: '?xml',
    instructionKey: '?',
    attributesKey: '@',
    textKey: '#text',
    cdataKey: '#cdata-section',
    doctypeKey: '!doctype',
    commentKey: '#comment',
    parentKey: '..',
    typeKey: '#type',
    nameKey: '#name',
    elementsKey: 'element'
  };

  static parse(xml: string): OpmlEntry[] {
    const text: string = xml.trim();
    if (text.length === 0) {
      throw new Error('文件是空的');
    }
    let entries: OpmlEntry[] = [];
    try {
      const root: Record<string, Object> =
        new convertxml.ConvertXML().convertToJSObject(text, OpmlParser.OPTS) as Record<string, Object>;
      const body: Record<string, Object> | undefined = OpmlParser.findBody(root);
      if (body !== undefined) {
        entries = OpmlParser.walk(body, []);
      }
    } catch (e) {
      entries = [];
    }
    if (entries.length === 0) {
      // 兜底：正则直接抓带 xmlUrl 的 outline
      entries = OpmlParser.byRegex(text);
    }
    if (entries.length === 0) {
      throw new Error('这份文件里没有找到订阅源（需要带 xmlUrl 的 outline）');
    }
    return entries.slice(0, MAX_ENTRIES);
  }

  /** 找 body：可能内联、可能在 element 数组里、绕一层 opml */
  private static findBody(node: Record<string, Object>): Record<string, Object> | undefined {
    const direct: Object | undefined = node['body'];
    const d: Record<string, Object> | undefined = OpmlParser.rec(direct);
    if (d !== undefined) {
      return d;
    }
    const kids: Object[] = OpmlParser.kids(node);
    for (const one of kids) {
      const r: Record<string, Object> | undefined = OpmlParser.rec(one);
      if (r === undefined) {
        continue;
      }
      const nm: Object | undefined = r['#name'];
      if (typeof nm === 'string' && (nm as string) === 'body') {
        return r;
      }
      const deeper: Record<string, Object> | undefined = OpmlParser.findBody(r);
      if (deeper !== undefined) {
        return deeper;
      }
    }
    return undefined;
  }

  /**
   * 递归收集。folder 参数其实不用（导入统一进「未分类」），
   * 留着是因为分类信息在这儿，以后要按 OPML 原分类分组只改落库那一层。
   */
  private static walk(node: Record<string, Object>, folder: string[]): OpmlEntry[] {
    const out: OpmlEntry[] = [];
    const kids: Object[] = OpmlParser.kids(node);
    for (const one of kids) {
      if (out.length >= MAX_ENTRIES) {
        break;
      }
      const r: Record<string, Object> | undefined = OpmlParser.rec(one);
      if (r === undefined) {
        continue;
      }
      const nm: Object | undefined = r['#name'];
      const isOutline: boolean = typeof nm === 'string' && (nm as string) === 'outline';
      if (!isOutline) {
        // 结构外的其它节点（title / dateCreated 等）跳过，但它的子节点仍可能藏着 outline
        OpmlParser.merge(out, OpmlParser.walk(r, folder));
        continue;
      }
      const url: string = OpmlParser.attr(r, 'xmlUrl');
      const label: string = OpmlParser.attr(r, 'text').length > 0
        ? OpmlParser.attr(r, 'text')
        : OpmlParser.attr(r, 'title');
      if (url.startsWith('http')) {
        out.push({ title: label.length > 0 ? label : OpmlParser.hostOf(url), url: url } as OpmlEntry);
      } else if (label.length > 0) {
        // 分组节点：把名字带下去，子节点才是源
        folder.push(label);
      }
      OpmlParser.merge(out, OpmlParser.walk(r, folder));
    }
    return out;
  }

  /** 拼接（不用 spread：ArkTS 对展开运算符限制多，这里循环最稳） */
  private static merge(target: OpmlEntry[], more: OpmlEntry[]): void {
    for (const e of more) {
      if (target.length >= MAX_ENTRIES) {
        return;
      }
      target.push(e);
    }
  }

  /** 取属性：convertxml 给属性加 '@' 前缀，但不同版本 / 兜底路径也可能不带 */
  private static attr(node: Record<string, Object>, name: string): string {
    const withAt: Object | undefined = node['@' + name];
    if (withAt !== undefined) {
      return OpmlParser.text(withAt);
    }
    const bare: Object | undefined = node[name];
    if (bare !== undefined && typeof bare === 'string') {
      return (bare as string).trim();
    }
    return '';
  }

  /** 兜底：从原文里逐段抓 <outline …> 标签，取 xmlUrl / text / title */
  private static byRegex(xml: string): OpmlEntry[] {
    const out: OpmlEntry[] = [];
    const seen: Set<string> = new Set<string>();
    const re: RegExp = /<outline\b[^>]*>/gi;
    let m: RegExpExecArray | null = re.exec(xml);
    while (m !== null) {
      const tag: string = m[0];
      const url: string = OpmlParser.attrIn(tag, 'xmlUrl');
      if (url.startsWith('http') && !seen.has(url)) {
        seen.add(url);
        let title: string = OpmlParser.attrIn(tag, 'text');
        if (title.length === 0) {
          title = OpmlParser.attrIn(tag, 'title');
        }
        out.push({ title: title.length > 0 ? title : OpmlParser.hostOf(url), url: url } as OpmlEntry);
      }
      m = re.exec(xml);
      if (out.length >= MAX_ENTRIES) {
        break;
      }
    }
    return out;
  }

  /** 从一个标签串里读属性值（单双引号都认，顺手解实体） */
  private static attrIn(tag: string, name: string): string {
    const re: RegExp = new RegExp(name + '\\s*=\\s*("([^"]*)"|\'([^\']*)\')', 'i');
    const m: RegExpMatchArray | null = tag.match(re);
    if (m === null) {
      return '';
    }
    let v: string = m[2] !== undefined ? m[2] : (m[3] ?? '');
    v = v.split('&quot;').join('"').split('&#39;').join('\'').split('&apos;').join('\'');
    v = v.split('&lt;').join('<').split('&gt;').join('>').split('&amp;').join('&');
    return v.trim();
  }

  /** 子节点：内联 + element 数组两种形状 */
  private static kids(node: Record<string, Object>): Object[] {
    const arr: Object[] = [];
    const inline: Object[] = OpmlParser.list(node['outline']);
    for (const one of inline) {
      arr.push(one);
    }
    const boxed: Object[] = OpmlParser.list(node['element']);
    for (const one of boxed) {
      arr.push(one);
    }
    return arr;
  }

  private static list(v: Object | undefined): Object[] {
    if (v === undefined || v === null) {
      return [];
    }
    if (Array.isArray(v)) {
      return v as Object[];
    }
    return [v];
  }

  private static rec(v: Object | undefined): Record<string, Object> | undefined {
    if (v === undefined || v === null || typeof v !== 'object' || Array.isArray(v)) {
      if (Array.isArray(v) && (v as Object[]).length > 0) {
        return OpmlParser.rec((v as Object[])[0]);
      }
      return undefined;
    }
    return v as Record<string, Object>;
  }

  private static text(v: Object | undefined): string {
    if (v === undefined || v === null) {
      return '';
    }
    if (typeof v === 'string') {
      return (v as string).trim();
    }
    if (Array.isArray(v)) {
      for (const one of v as Object[]) {
        const s: string = OpmlParser.text(one);
        if (s.length > 0) {
          return s;
        }
      }
      return '';
    }
    const r: Record<string, Object> = v as Record<string, Object>;
    const inner: Object | undefined = r['#text'];
    if (inner !== undefined) {
      return OpmlParser.text(inner);
    }
    return '';
  }

  private static hostOf(url: string): string {
    const m: RegExpMatchArray | null = url.match(/^https?:\/\/([^\/]+)/);
    return m !== null && m.length > 1 ? m[1] : '未命名源';
  }
}
