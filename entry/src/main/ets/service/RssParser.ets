import { convertxml } from '@kit.ArkTS';
import { ParsedFeed, ParsedItem } from '../model/FeedModel';

/**
 * RSS 2.0 / Atom / RSS 1.0(RDF) 解析器。
 *
 * 用系统自带的 convertxml（@kit.ArkTS）把 XML 直接转成对象树，而不是自己写状态机：
 * 手写解析最容易被 CDATA、命名空间前缀、实体和畸形闭合标签打穿，
 * 这几种情况在真实中文源里全都会遇到。convertxml 是系统实现，这几类它都吃。
 *
 * 代价是输出的形状不保证（纯文本节点可能是 string，也可能包在 #text 里；
 * 单条 item 可能是对象，多条才是数组），所以下面所有取值都走容错函数，
 * 不假设固定形状 —— 换一个源就不用改解析器。
 */
const MAX_ITEMS: number = 50;
const SUMMARY_MAX: number = 600;

export class RssParser {
  /**
   * 转换选项。
   * 注意：这套 key 名在 d.ts 里是**必填**（不是可选），漏一个就编译不过；
   * 值取系统默认的那一套，属性前缀保持 '@'，解析时按 '@href' 读。
   */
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

  /**
   * @param xml 响应体
   * @param feedUrl 源地址（只在缺标题时取域名兜底）
   */
  static parse(xml: string, feedUrl: string): ParsedFeed {
    const text: string = xml.trim();
    if (text.length === 0) {
      throw new Error('响应是空的');
    }
    let root: Record<string, Object>;
    try {
      root = new convertxml.ConvertXML().convertToJSObject(text, RssParser.OPTS) as Record<string, Object>;
    } catch (e) {
      throw new Error('不是合法的 XML（开头：' + RssParser.snippet(text) + '）');
    }

    const rss: Record<string, Object> | undefined = RssParser.rootOf(root, 'rss');
    const channel: Record<string, Object> | undefined = rss !== undefined ? RssParser.kid(rss, 'channel') : undefined;
    const atom: Record<string, Object> | undefined = RssParser.rootOf(root, 'feed');
    const rdf: Record<string, Object> | undefined =
      RssParser.rootOf(root, 'rdf:RDF') ?? RssParser.rootOf(root, 'RDF');

    let container: Record<string, Object> | undefined = undefined;
    let entries: Object[] = [];
    if (channel !== undefined) {
      container = channel;
      entries = RssParser.kids(channel, 'item');
    } else if (rdf !== undefined) {
      container = rdf;
      entries = RssParser.kids(rdf, 'item');
    } else if (atom !== undefined) {
      container = atom;
      entries = RssParser.kids(atom, 'entry');
    }

    if (container === undefined) {
      // 带上根节点形状：这一句是「加源失败」时唯一能定位问题的线索
      const keys: string[] = Object.keys(root);
      throw new Error('里面没有 rss / feed / RDF 节点（根节点：' + keys.join(',') +
        '；形状：' + RssParser.snippet(JSON.stringify(root)) + '）');
    }
    if (entries.length === 0) {
      throw new Error('一条内容都没有（可能需要登录或已停止更新）');
    }

    const title: string = RssParser.kidText(container, 'title');
    const site: string = RssParser.pickLink(RssParser.kids(container, 'link'));

    const items: ParsedItem[] = [];
    for (const raw of entries) {
      if (items.length >= MAX_ITEMS) {
        break;
      }
      const one: Record<string, Object> | undefined = RssParser.rec(raw);
      if (one === undefined) {
        continue;
      }
      const links: Object[] = RssParser.kids(one, 'link');
      const link: string = RssParser.pickLink(links) || RssParser.text(links[0]);
      const t: string = RssParser.clean(RssParser.kidText(one, 'title'));
      if (t.length === 0) {
        continue;
      }
      const summaryRaw: string = RssParser.kidText(one, 'description').length > 0
        ? RssParser.kidText(one, 'description')
        : (RssParser.kidText(one, 'summary').length > 0
          ? RssParser.kidText(one, 'summary')
          : (RssParser.kidText(one, 'content').length > 0
            ? RssParser.kidText(one, 'content')
            : RssParser.kidText(one, 'content:encoded')));
      let summary: string = RssParser.clean(summaryRaw);
      if (summary.length > SUMMARY_MAX) {
        summary = summary.substring(0, SUMMARY_MAX) + '…';
      }
      const guidRaw: string = RssParser.kidText(one, 'guid').length > 0
        ? RssParser.kidText(one, 'guid')
        : (RssParser.kidText(one, 'id').length > 0 ? RssParser.kidText(one, 'id') : link);
      const guid: string = guidRaw.length > 0 ? guidRaw : RssParser.hash(t + '|' + link);
      const dateRaw: string = RssParser.kidText(one, 'pubDate').length > 0
        ? RssParser.kidText(one, 'pubDate')
        : (RssParser.kidText(one, 'published').length > 0
          ? RssParser.kidText(one, 'published')
          : (RssParser.kidText(one, 'updated').length > 0
            ? RssParser.kidText(one, 'updated')
            : RssParser.kidText(one, 'dc:date')));
      items.push({
        guid: guid.substring(0, 200),
        title: t.substring(0, 200),
        link: link,
        summary: summary,
        publishedAt: RssParser.parseDate(dateRaw)
      } as ParsedItem);
    }

    if (items.length === 0) {
      const first: string = entries.length > 0 ? RssParser.shapeOf(entries[0]) : '空';
      throw new Error('条目里没有一条带标题的（首条形状：' + first + '）');
    }

    return {
      title: title.length > 0 ? t2(title) : RssParser.hostOf(feedUrl),
      site: site,
      items: items
    } as ParsedFeed;
  }

  /** 只取 http 开头的那一段文本/属性值当链接（源里常带相对地址或空 link） */
  private static pickLink(v: Object | undefined): string {
    const arr: Object[] = RssParser.list(v);
    for (const one of arr) {
      if (typeof one === 'string') {
        const s: string = (one as string).trim();
        if (s.startsWith('http')) {
          return s;
        }
        continue;
      }
      const r: Record<string, Object> | undefined = RssParser.rec(one);
      if (r === undefined) {
        continue;
      }
      for (const k of Object.keys(r)) {
        if (k === '@href' || k === 'href' || k === '@_href') {
          const s: string = RssParser.text(r[k]).trim();
          if (s.startsWith('http')) {
            return s;
          }
        }
      }
    }
    return '';
  }

  /** 节点形状（折叠空白、截断）。只出现在出错消息里，用来定位解析器的形状假设哪里错了 */
  private static shapeOf(v: Object): string {
    let s: string = '';
    try {
      s = JSON.stringify(v);
    } catch (e) {
      s = String(v);
    }
    s = s.replace(/[\r\n\t]+/g, ' ');
    return s.length > 240 ? s.substring(0, 240) + '…' : s;
  }

  /** 失败诊断用：正文开头一小段，压成一行。只在出错消息里用，不参与解析 */
  private static snippet(text: string): string {
    const one: string = text.replace(/[\r\n\t]+/g, ' ').trim();
    return one.length > 60 ? one.substring(0, 60) + '…' : one;
  }

  /**
   * 取子元素。
   *
   * convertxml 的两种输出形状都要认（真机实测：设了 elementsKey 时子节点是
   * `{ '#name': 'item', element: [...] }` 数组，不是内联属性；不设时才是内联）。
   * 这里先试内联，再试 element 数组 —— 换一种写法也不会把整条链路打穿。
   */
  private static kids(node: Record<string, Object>, name: string): Object[] {
    const inline: Object[] = RssParser.list(node[name]);
    if (inline.length > 0) {
      return inline;
    }
    const arr: Object[] = RssParser.list(node['element']);
    const out: Object[] = [];
    for (const one of arr) {
      const r: Record<string, Object> | undefined = RssParser.rec(one);
      if (r === undefined) {
        continue;
      }
      const nm: Object | undefined = r['#name'];
      if (typeof nm === 'string' && (nm as string) === name) {
        out.push(one);
      }
    }
    return out;
  }

  /** 按名字取第一个子元素 */
  private static kid(node: Record<string, Object>, name: string): Record<string, Object> | undefined {
    const arr: Object[] = RssParser.kids(node, name);
    return arr.length > 0 ? RssParser.rec(arr[0]) : undefined;
  }

  /** 按名字取第一个子元素的文本 */
  private static kidText(node: Record<string, Object>, name: string): string {
    return RssParser.text(RssParser.kids(node, name)[0]);
  }

  /** 找根节点：root 上有同名 key / root 自己就是 / 在 root.element 里 */
  private static rootOf(root: Record<string, Object>, name: string): Record<string, Object> | undefined {
    const direct: Record<string, Object> | undefined = RssParser.rec(root[name]);
    if (direct !== undefined) {
      return direct;
    }
    const own: Object | undefined = root['#name'];
    if (typeof own === 'string' && (own as string) === name) {
      return root;
    }
    const arr: Object[] = RssParser.list(root['element']);
    for (const one of arr) {
      const r: Record<string, Object> | undefined = RssParser.rec(one);
      if (r === undefined) {
        continue;
      }
      const nm: Object | undefined = r['#name'];
      if (typeof nm === 'string' && (nm as string) === name) {
        return r;
      }
    }
    return undefined;
  }

  private static rec(v: Object | undefined): Record<string, Object> | undefined {    if (v === undefined || v === null || typeof v !== 'object' || Array.isArray(v)) {
      return undefined;
    }
    return v as Record<string, Object>;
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

  /** 取节点文本：兼容 string / #text 包装 / 数组（同名多节点取第一个非空） */
  private static text(v: Object | undefined): string {
    if (v === undefined || v === null) {
      return '';
    }
    if (typeof v === 'string') {
      return (v as string).trim();
    }
    if (typeof v === 'number' || typeof v === 'boolean') {
      return String(v);
    }
    if (Array.isArray(v)) {
      for (const one of v as Object[]) {
        const s: string = RssParser.text(one);
        if (s.length > 0) {
          return s;
        }
      }
      return '';
    }
    const r: Record<string, Object> = v as Record<string, Object>;
    const inner: Object | undefined = r['#text'];
    if (inner !== undefined) {
      return RssParser.text(inner);
    }
    // 个别实现把纯文本直接放空 key
    const empty: Object | undefined = r[''];
    if (empty !== undefined) {
      return RssParser.text(empty);
    }
    // CDATA：Solidot 这类源的标题整段包在 <![CDATA[…]]> 里，节点是
    // { '#type': 'cdata', '#cdata-section': '…' }，不认它就一条标题都取不到
    const cdata: Object | undefined = r['#cdata-section'];
    if (cdata !== undefined) {
      return RssParser.text(cdata);
    }
    // element 形状：正文在 `{ '#type': 'text', '#text': '…' }` 这样的叶子里，
    // 取第一个非空子节点（只对叶子调用，容器节点不会走到这里）
    const children: Object[] = RssParser.list(r['element']);
    for (const one of children) {
      const s: string = RssParser.text(one);
      if (s.length > 0) {
        return s;
      }
    }
    return '';
  }

  /** 去 HTML 标签与实体。摘要里全是 <p> / <img>，原样塞给模型既费 token 又干扰判断 */
  static clean(html: string): string {
    if (html.length === 0) {
      return '';
    }
    let s: string = html;
    s = s.replace(/<script[\s\S]*?<\/script>/gi, ' ');
    s = s.replace(/<style[\s\S]*?<\/style>/gi, ' ');
    s = s.replace(/<[^>]*>/g, ' ');
    s = RssParser.decode(s);
    s = s.replace(/[ \t\r\n\u00a0]+/g, ' ');
    return s.trim();
  }

  /** 实体解码：&amp; 放最后，否则 &amp;lt; 会被解两次成 '<' */
  private static decode(s: string): string {
    let out: string = s;
    out = out.split('&nbsp;').join(' ');
    out = out.split('&#160;').join(' ');
    out = out.split('&lt;').join('<');
    out = out.split('&gt;').join('>');
    out = out.split('&quot;').join('"');
    out = out.split('&#39;').join('\'');
    out = out.split('&apos;').join('\'');
    out = out.split('&middot;').join('·');
    out = out.split('&mdash;').join('—');
    out = out.split('&hellip;').join('…');
    out = out.split('&amp;').join('&');
    return out;
  }

  /** pubDate 格式五花八门：RFC822 / ISO / 带空格的「2026-12-12 10:00:00」都要认 */
  static parseDate(s: string): number {
    const t: string = s.trim();
    if (t.length === 0) {
      return 0;
    }
    let n: number = Date.parse(t);
    if (!isNaN(n) && n > 0) {
      return n;
    }
    n = Date.parse(t.replace(' ', 'T'));
    if (!isNaN(n) && n > 0) {
      return n;
    }
    return 0;
  }

  /** 缺 guid 时的兜底键 */
  static hash(s: string): string {
    let h: number = 2166136261;
    for (let i = 0; i < s.length; i++) {
      h = (h ^ s.charCodeAt(i)) >>> 0;
      h = (h * 16777619) >>> 0;
    }
    return 'h' + h.toString(16);
  }

  private static hostOf(url: string): string {
    const m: RegExpMatchArray | null = url.match(/^https?:\/\/([^/]+)/);
    if (m !== null && m.length > 1) {
      return m[1];
    }
    return '未命名源';
  }
}

/** 标题清洗：去掉首尾的站点名重复与多余空白 */
function t2(s: string): string {
  return s.replace(/\s+/g, ' ').trim().substring(0, 40);
}
