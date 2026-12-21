import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { Logger } from '../common/Logger';

const TAG: string = 'ArticleReader';
/** 别带 App 名：不少中文站点见到非浏览器 UA 直接 403，伪装成手机 Chrome 最省事 */
const UA: string = 'Mozilla/5.0 (Linux; Android 13; HarmonyOS) AppleWebKit/537.36 (KHTML, like Gecko) ' +
  'Chrome/120.0.0.0 Mobile Safari/537.36';
const READ_TIMEOUT: number = 9000;
const CONNECT_TIMEOUT: number = 5000;
/** 最多跟几跳：早报把 www.zaobao.com.sg 302 到 www.zaobao.com，不跟就拿不到正文 */
const MAX_HOPS: number = 3;

/** 一次抓取的结果：ok=拿到 HTML；redirect=需要换地址再试 */
interface Fetched {
  kind: string;
  html: string;
  next: string;
}

/** 喂给模型的正文长度：800 字足够判断「这篇讲的是什么新事实」，再多是白烧 token */
export const BODY_MAX: number = 800;
/**
 * 摘要已经这么长就不抓网页：600 字的 description 基本就是全文 feed，
 * 再去抓一遍网页只是多花 1~3 秒，还容易被反爬挡住。
 */
export const SUMMARY_ENOUGH: number = 420;

const BLOCK_TAGS: string[] = ['script', 'style', 'noscript', 'svg', 'iframe', 'nav', 'header', 'footer', 'aside', 'form'];

/**
 * 抓原文正文（1.25，第四级漏斗的补丁）。
 *
 * 为什么必须有这一层：只喂标题 + 240 字摘要时，模型能做的事情上限就是
 * 「把摘要换个说法」，gist 必然退化成复述。有了正文，它才能说出
 * 「谁把什么改成了什么」「数字从 X 变成 Y」这种标题里没有的信息。
 *
 * 取舍：不引第三方正文提取库（体积 + 兼容风险），只做两件朴素的事 ——
 *  1. 按块级容器切段，取 <p> 段落（绝大多数新闻站正文就在 <p> 里）；
 *  2. 段落太少就退回全页纯文本，靠行级黑名单剔掉导航/版权/扫码。
 * 抓不到就返回空串，由上层退回摘要 —— 一篇抓不到绝不能让整轮失败。
 */
export class ArticleReader {
  static async read(url: string): Promise<string> {
    let target: string = url;
    for (let hop = 0; hop <= MAX_HOPS; hop++) {
      if (!target.startsWith('http')) {
        return '';
      }
      const r: Fetched = await ArticleReader.fetchOne(target);
      if (r.kind === 'ok') {
        return ArticleReader.extract(r.html);
      }
      if (r.kind !== 'redirect' || r.next.length === 0) {
        return '';
      }
      target = r.next;
    }
    return '';
  }

  /** 抓一个地址的 HTML；跟着 Location 走（302 是中文站最常见的一堵墙） */
  private static async fetchOne(url: string): Promise<Fetched> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          'Accept-Language': 'zh-CN,zh;q=0.9',
          'User-Agent': UA
        },
        connectTimeout: CONNECT_TIMEOUT,
        readTimeout: READ_TIMEOUT,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      });
      const code: number = resp.responseCode;
      if (code === 301 || code === 302 || code === 303 || code === 307 || code === 308) {
        const loc: string = String(resp.header?.['location'] ?? resp.header?.['Location'] ?? '');
        return { kind: 'redirect', html: '', next: ArticleReader.absolute(url, loc) } as Fetched;
      }
      if (code !== 200) {
        return { kind: 'fail', html: '', next: '' } as Fetched;
      }
      const ctype: string = String(resp.header?.['content-type'] ?? '').toLowerCase();
      // 有的源 link 直接指向 json/pdf，转了也是一堆乱码
      if (ctype.length > 0 && ctype.indexOf('html') < 0 && ctype.indexOf('text') < 0) {
        return { kind: 'fail', html: '', next: '' } as Fetched;
      }
      const buf: ArrayBuffer = resp.result as ArrayBuffer;
      if (buf === undefined || buf.byteLength === 0) {
        return { kind: 'fail', html: '', next: '' } as Fetched;
      }
      return { kind: 'ok', html: ArticleReader.decode(buf), next: '' } as Fetched;
    } catch (e) {
      Logger.warn(TAG, '抓正文失败 ' + url + '：' + (e as Error).message);
      return { kind: 'fail', html: '', next: '' } as Fetched;
    } finally {
      req.destroy();
    }
  }

  /** Location 可能是相对路径（/news/xxx），补成绝对地址 */
  private static absolute(base: string, loc: string): string {
    const l: string = loc.trim();
    if (l.length === 0) {
      return '';
    }
    if (l.startsWith('http')) {
      return l;
    }
    const m: RegExpMatchArray | null = base.match(/^(https?:\/\/[^\/?#]+)/i);
    if (m === null || m.length < 2) {
      return '';
    }
    return l.startsWith('/') ? m[1] + l : m[1] + '/' + l;
  }

  /**
   * 解码。中文站点一半以上还是 gb2312/gbk，按 utf-8 读会整篇乱码，
   * 那种正文喂给模型比不给更糟（它会拿乱码硬编一个结论出来）。
   */
  private static decode(buf: ArrayBuffer): string {
    const bytes: Uint8Array = new Uint8Array(buf);
    const probe: string = ArticleReader.ascii(bytes, Math.min(bytes.length, 2048));
    let charset: string = 'utf-8';
    const m: RegExpMatchArray | null = probe.match(/charset\s*=\s*["']?([a-zA-Z0-9_\-]+)/i);
    if (m !== null && m.length > 1) {
      charset = m[1].toLowerCase();
    }
    if (charset.indexOf('gb') >= 0) {
      try {
        return util.TextDecoder.create('gbk').decodeToString(bytes);
      } catch (e) {
        Logger.warn(TAG, 'gbk 解码不可用，退回 utf-8');
      }
    }
    return util.TextDecoder.create('utf-8').decodeToString(bytes);
  }

  /** 只看 ASCII（读 meta 里的 charset 用，不需要真解码） */
  private static ascii(bytes: Uint8Array, len: number): string {
    let s: string = '';
    for (let i = 0; i < len; i++) {
      const b: number = bytes[i];
      s += b < 128 ? String.fromCharCode(b) : ' ';
    }
    return s;
  }

  /** HTML → 正文前 800 字 */
  private static extract(html: string): string {
    if (html.length === 0) {
      return '';
    }
    const body: string = ArticleReader.dropBlocks(html);
    const ps: string[] = ArticleReader.paragraphs(body);
    let text: string = ps.join('\n');
    // 段落聚合太短说明这个站不用 <p>（或正文在 div 里），退回整页纯文本
    if (text.length < 220) {
      text = ArticleReader.plain(body);
    }
    if (text.length === 0) {
      return '';
    }
    return ArticleReader.clip(text, BODY_MAX);
  }

  /** 去掉整块噪音：脚本、样式、导航、页头页脚、侧栏、表单、注释 */
  private static dropBlocks(html: string): string {
    let s: string = html;
    s = s.replace(/<!--[\s\S]*?-->/g, ' ');
    for (const tag of BLOCK_TAGS) {
      s = s.replace(new RegExp('<' + tag + '[\\s>][\\s\\S]*?<\\/' + tag + '>', 'gi'), ' ');
      s = s.replace(new RegExp('<' + tag + '[\\s\\S]*?\\/>', 'gi'), ' ');
    }
    return s;
  }

  /** 取 <p> 段落（正文最常见的容器） */
  private static paragraphs(html: string): string[] {
    const out: string[] = [];
    const re: RegExp = /<p[^>]*>([\s\S]*?)<\/p>/gi;
    let m: RegExpExecArray | null = re.exec(html);
    while (m !== null) {
      const one: string = m[1] !== undefined ? ArticleReader.plain(m[1]) : '';
      // 短段落多是「更多」「首页」「广告位」；没有句末标点的长段落多是导航条
      // （「中国早点社论东南亚专评 评论漫画 专题」这种），留着只会白占 800 字的额度
      if (one.length >= 24 && ArticleReader.sentenceLike(one) && !ArticleReader.boiler(one)) {
        out.push(one);
      }
      m = re.exec(html);
    }
    return out;
  }

  /** 去标签 + 解实体 + 压空白，并丢掉明显是模板的行 */
  private static plain(html: string): string {
    let s: string = html;
    s = s.replace(/<br\s*\/?>/gi, '\n');
    s = s.replace(/<\/(p|div|h[1-6]|li|section|tr)>/gi, '\n');
    s = s.replace(/<[^>]*>/g, ' ');
    s = ArticleReader.decodeEntities(s);
    s = s.replace(/[ \t\r\u00a0]+/g, ' ');
    const lines: string[] = s.split('\n');
    const keep: string[] = [];
    for (const raw of lines) {
      const line: string = raw.trim();
      if (line.length === 0 || ArticleReader.boiler(line)) {
        continue;
      }
      keep.push(line);
    }
    return keep.join('\n').trim();
  }

  /** 像不像「一句话」：有句末标点，或者足够长（正文段落通常两者都有） */
  private static sentenceLike(t: string): boolean {
    for (let i = 0; i < t.length; i++) {
      const c: number = t.charCodeAt(i);
      if (c === 0x3002 || c === 0xFF01 || c === 0xFF1F || c === 0x21 || c === 0x3F) {
        return true;
      }
    }
    return t.length >= 120;
  }

  /** 模板行：导航、版权、扫码、分享、纯链接、编辑署名 */
  private static boiler(line: string): boolean {
    if (line.length < 4) {
      return true;
    }
    if (/^https?:\/\//.test(line)) {
      return true;
    }
    const words: string[] = ['责任编辑', '免责声明', '版权所有', '扫码', '分享到', '关注我们', '点击查看', '阅读原文', '登录后', '注册后'];
    for (const w of words) {
      if (line.indexOf(w) >= 0 && line.length < 40) {
        return true;
      }
    }
    return false;
  }

  private static decodeEntities(s: string): string {
    let out: string = s;
    out = out.split('&nbsp;').join(' ');
    out = out.split('&#160;').join(' ');
    out = out.split('&lt;').join('<');
    out = out.split('&gt;').join('>');
    out = out.split('&quot;').join('"');
    out = out.split('&#39;').join('\'');
    out = out.split('&apos;').join('\'');
    out = out.split('&mdash;').join('—');
    out = out.split('&hellip;').join('…');
    out = out.split('&amp;').join('&');
    return out;
  }

  /** 截断优先落在句末，别把一句话砍成半句让模型理解偏 */
  private static clip(text: string, max: number): string {
    if (text.length <= max) {
      return text;
    }
    const head: string = text.substring(0, max);
    const a: number = head.lastIndexOf('。');
    const b: number = head.lastIndexOf('！');
    const c: number = head.lastIndexOf('？');
    const cut: number = Math.max(a, Math.max(b, c));
    return cut >= Math.floor(max * 0.6) ? head.substring(0, cut + 1) : head;
  }
}
