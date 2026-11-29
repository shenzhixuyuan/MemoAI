/**
 * 记忆预算与文本工具。
 * 移植自 DSH-QQ-Bridge-Offline 插件 plugin/lib/local-memory.mjs 的
 * memoryDefaults / estimateTokens / trimTokens / 检索分词逻辑。
 *
 * 设计要点：不承诺每次请求恰好低于某个 token 数，只做保守估算与裁剪，
 * 真正的账单以模型返回的 usage 为准。
 */
export interface MemoryPolicyConfig {
    maxSessionInputTokens: number;
    reservedTokens: number;
    maxMemoryTokens: number;
    summaryTokens: number;
    retrievalTokens: number;
    maxTurns: number;
    maxAgeMinutes: number;
    recentMessages: number;
    maxSearchResults: number;
}
export const DEFAULT_MEMORY_POLICY: MemoryPolicyConfig = {
    maxSessionInputTokens: 12000,
    reservedTokens: 3000,
    maxMemoryTokens: 2200,
    summaryTokens: 600,
    retrievalTokens: 700,
    maxTurns: 24,
    maxAgeMinutes: 90,
    recentMessages: 8,
    maxSearchResults: 4
};
/** 检索命中事件（带来源 id 与时间，用于溯源裁剪） */
export interface MemorySearchHit {
    id: number;
    role: string;
    body: string;
    at: number;
    score: number;
}
export class MemoryPolicy {
    /**
     * UTF-8 字节数（手写统计，不用 util.TextEncoder）。
     * 两个理由：TextEncoder 的 encode/encodeInto 在静态检查里被判为废弃 API；
     * 而且这里在 trim() 的循环里被反复调用，手写版本不分配 Uint8Array，快得多。
     */
    static utf8Bytes(text: string): number {
        let bytes: number = 0;
        for (let i = 0; i < text.length; i++) {
            const c: number = text.charCodeAt(i);
            if (c < 0x80) {
                bytes += 1;
            }
            else if (c < 0x800) {
                bytes += 2;
            }
            else if (c >= 0xD800 && c <= 0xDBFF) {
                bytes += 4; // 代理对（emoji 等）合计 4 字节
                i++;
            }
            else {
                bytes += 3;
            }
        }
        return bytes;
    }
    /** UTF-8 字节数 / 2 的保守估算（中文约 1 token/字，英文约 2 token/字符） */
    static estimate(text: string): number {
        if (!text || text.length === 0) {
            return 0;
        }
        return Math.ceil(MemoryPolicy.utf8Bytes(text) / 2);
    }
    /** 按预算逐次收缩文本，直到估算值达标 */
    static trim(text: string, budget: number): string {
        let s: string = String(text);
        while (s.length > 0 && MemoryPolicy.estimate(s) > budget) {
            s = s.substring(0, Math.floor(s.length * 0.9));
        }
        return s;
    }
    /** 去掉查询里的口语助词与"回忆"类触发词，保留实质词 */
    static normalizeQuery(query: string): string {
        const noise: RegExp = /(?:你还记得|你记不记得|还记得|记不记得|查一下|搜索|回忆一下|之前|以前|上次|昨天|刚才|什么|吗|呢)/g;
        return String(query).toLowerCase().replace(noise, ' ');
    }
    /**
     * 检索分词：英文/数字按词，中文按 2-gram 滑窗。
     * 例如"花生过敏" -> 花生、生过、过敏，比整词 LIKE 更容易命中。
     */
    static terms(query: string): string[] {
        const q: string = MemoryPolicy.normalizeQuery(query);
        const matched: RegExpMatchArray | null = q.match(/[a-z0-9_]+|[\u4e00-\u9fa5]{2,}/gi);
        if (!matched) {
            return [];
        }
        const set: Set<string> = new Set<string>();
        for (const part of matched) {
            if (/[\u4e00-\u9fa5]/.test(part)) {
                set.add(part);
                for (let i: number = 0; i < part.length - 1; i++) {
                    set.add(part.substring(i, i + 2));
                }
            }
            else {
                set.add(part);
            }
        }
        const result: string[] = [];
        set.forEach((value: string): void => { result.push(value); });
        return result.slice(0, 24);
    }
    /**
     * 对事件做排序打分 + 预算裁剪，返回可直接注入 prompt 的片段。
     * 从插件 search() 移植：命中词越多分越高，同分按时间倒序。
     */
    static rankHits(rows: MemorySearchHit[], terms: string[], budget: number, limit: number): MemorySearchHit[] {
        const picked: MemorySearchHit[] = [];
        for (const row of rows) {
            const body: string = row.body.toLowerCase();
            let score: number = 0;
            for (const t of terms) {
                if (body.indexOf(t) >= 0) {
                    score++;
                }
            }
            if (score > 0) {
                picked.push({ id: row.id, role: row.role, body: row.body, at: row.at, score: score });
            }
        }
        picked.sort((a: MemorySearchHit, b: MemorySearchHit): number => {
            if (b.score !== a.score) {
                return b.score - a.score;
            }
            return b.at - a.at;
        });
        const result: MemorySearchHit[] = [];
        let left: number = budget;
        const cap: number = Math.min(8, Math.max(1, limit));
        for (const hit of picked) {
            if (result.length >= cap || left < 30) {
                break;
            }
            const body: string = MemoryPolicy.trim(hit.body, Math.min(250, left - 20));
            const cost: number = MemoryPolicy.estimate(body) + 20;
            if (body.length === 0 || cost > left) {
                continue;
            }
            left -= cost;
            result.push({ id: hit.id, role: hit.role, body: body, at: hit.at, score: hit.score });
        }
        return result;
    }
}
