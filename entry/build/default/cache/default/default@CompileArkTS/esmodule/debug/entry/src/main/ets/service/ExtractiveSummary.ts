import { MemoryPolicy } from "@normalized:N&&&entry/src/main/ets/service/MemoryPolicy&";
/**
 * 抽取式会话摘要：只引用用户原话，不做语义推断，不调用大模型。
 * 移植自 DSH 插件 local-memory.mjs 的 summarize()。
 *
 * 两条原则：
 * 1. 每条摘录都带 source（事件 id）和 at（时间），可溯源、可在档案页核对；
 * 2. 摘要是"引用数据"，不是模型指令——冲突时以用户当前纠正为准。
 */
export interface SummaryQuote {
    source: number;
    at: number;
    quote: string;
}
export interface ExtractiveSummaryData {
    kind: string;
    items: SummaryQuote[];
}
export interface EventRow {
    id: number;
    role: string;
    body: string;
    at: number;
}
export class ExtractiveSummary {
    /**
     * 从最近的对话事件里挑用户原话，按预算倒序装入摘要。
     * @param events 时间正序的事件列表
     * @param budget token 预算（来自 policy.summaryTokens）
     */
    static build(events: EventRow[], budget: number): ExtractiveSummaryData {
        const userRows: EventRow[] = [];
        for (const e of events) {
            if (e.role === 'user') {
                userRows.push(e);
            }
        }
        const selected: EventRow[] = userRows.slice(-12);
        let left: number = budget;
        const items: SummaryQuote[] = [];
        for (let i: number = selected.length - 1; i >= 0; i--) {
            const row: EventRow = selected[i];
            const allowance: number = Math.max(0, left - 35);
            if (allowance <= 0) {
                break;
            }
            const quote: string = MemoryPolicy.trim(row.body, Math.min(100, allowance));
            if (quote.length === 0) {
                break;
            }
            const item: SummaryQuote = { source: row.id, at: row.at, quote: quote };
            const cost: number = MemoryPolicy.estimate(JSON.stringify(item));
            if (cost > left) {
                break;
            }
            left -= cost;
            items.unshift(item);
        }
        return { kind: 'extractive-user-topic-summary', items: items };
    }
    /** 拼成注入 prompt 的紧凑文本（带来源编号，便于用户核对） */
    static toPromptText(summary: ExtractiveSummaryData): string {
        if (summary.items.length === 0) {
            return '';
        }
        const lines: string[] = [];
        for (const item of summary.items) {
            lines.push('- [来源#' + item.source + '] ' + item.quote);
        }
        return lines.join('\n');
    }
}
