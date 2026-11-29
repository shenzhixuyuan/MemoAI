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
    HR = 5
}
/** 行内片段：一个片段内的粗体/斜体/代码状态一致 */
export interface MdSpan {
    text: string;
    bold: boolean;
    italic: boolean;
    code: boolean;
    link: string; // 非空表示这是链接文字
}
/** 一个 Markdown 块 */
export interface MdBlock {
    kind: MdBlockKind;
    level: number; // 标题级别 1~3
    marker: string; // 列表前缀："•" 或 "1."
    spans: MdSpan[];
}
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
                    text: codeLines.join('\n'), bold: false, italic: false, code: true, link: ''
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
                    spans: MarkdownService.parseInline(quoteLines.join(' '))
                } as MdBlock);
                continue;
            }
            // 无序列表 - / * / +
            const um: RegExpExecArray | null = /^[-*+]\s+(.*)$/.exec(trimmed);
            if (um !== null) {
                blocks.push({
                    kind: MdBlockKind.LIST,
                    level: 0,
                    marker: '•',
                    spans: MarkdownService.parseInline(um[1])
                } as MdBlock);
                i++;
                continue;
            }
            // 有序列表 1.
            const om: RegExpExecArray | null = /^(\d+)\.\s+(.*)$/.exec(trimmed);
            if (om !== null) {
                blocks.push({
                    kind: MdBlockKind.LIST,
                    level: 0,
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
    /** 解析一行内的粗体 / 斜体 / 行内代码 / 链接 */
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
                    text: buffer, bold: bold, italic: italic, code: code, link: link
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
                }
                else {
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
            // 链接 [label](url)
            if (rest.startsWith('[')) {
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
            // 斜体 * / _
            if (rest.startsWith('*') || rest.startsWith('_')) {
                flush();
                italic = !italic;
                i++;
                continue;
            }
            buffer += text[i];
            i++;
        }
        flush();
        return spans;
    }
}
