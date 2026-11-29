import preferences from "@ohos:data.preferences";
import { AppContext } from "@normalized:N&&&entry/src/main/ets/common/AppContext&";
const STORE_NAME: string = 'memorymate_chat_context';
/** 上下文起点：早于这个时间的对话不再作为上下文发给大模型 */
const KEY_START: string = 'contextStartAt';
/**
 * 对话上下文边界（「换个新上下文 / 新开一个会话」命令）。
 *
 * 之前这个命令只回一句「好的，我们换个话题」，`history` 和 system prompt 里的
 * 「最近对话」仍然带着前面的内容 —— 等于什么都没换。现在把边界时间持久化：
 * - 之后的 history 只包含边界之后的消息；
 * - buildContextSection 的近期对话、检索结果也按边界过滤；
 * - 记忆（memories 表）不受影响，用户明确要求「记住的事仍然保留」。
 *
 * 放在 preferences 里而不是数据库：只是一个小时间戳，重启应用也要保持。
 */
export class ChatContextService {
    private static store: preferences.Preferences | undefined = undefined;
    private static cachedStart: number = -1;
    private static async getStore(): Promise<preferences.Preferences> {
        if (!ChatContextService.store) {
            ChatContextService.store = await preferences.getPreferences(AppContext.get(), STORE_NAME);
        }
        return ChatContextService.store;
    }
    /** 上下文起点（毫秒时间戳），0 表示从最开始算起 */
    static async startAt(): Promise<number> {
        if (ChatContextService.cachedStart >= 0) {
            return ChatContextService.cachedStart;
        }
        const s: preferences.Preferences = await ChatContextService.getStore();
        const v: number = await s.get(KEY_START, 0) as number;
        ChatContextService.cachedStart = v > 0 ? v : 0;
        return ChatContextService.cachedStart;
    }
    /** 开启新上下文：把起点设为给定时间（通常是分界那条回复的时间 + 1ms）；传 0 表示复位 */
    static async reset(at: number): Promise<void> {
        const value: number = at > 0 ? at : 0;
        const s: preferences.Preferences = await ChatContextService.getStore();
        await s.put(KEY_START, value);
        await s.flush();
        ChatContextService.cachedStart = value;
    }
    /** 清空对话记录时一并把边界归零 */
    static async clear(): Promise<void> {
        await ChatContextService.reset(0);
        ChatContextService.cachedStart = 0;
    }
}
