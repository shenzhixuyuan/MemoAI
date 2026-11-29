import relationalStore from "@ohos:data.relationalStore";
import { MemoryDb } from "@normalized:N&&&entry/src/main/ets/data/MemoryDb&";
import type { ChatMessage } from '../model/MemoryModel';
const COLS: string[] = ['id', 'role', 'content', 'usedMemoryIds', 'createdAt'];
/** 对话记录 DAO */
export class ChatDao {
    private db: MemoryDb = MemoryDb.getInstance();
    async insert(msg: ChatMessage): Promise<number> {
        await this.db.ready();
        const bucket: relationalStore.ValuesBucket = {
            'role': msg.role,
            'content': msg.content,
            'usedMemoryIds': msg.usedMemoryIds,
            'createdAt': msg.createdAt > 0 ? msg.createdAt : Date.now()
        };
        return await this.db.getStore().insert('chat_messages', bucket);
    }
    /** 取最近 N 条（返回顺序为时间正序，便于直接渲染） */
    async listRecent(limit: number = 40): Promise<ChatMessage[]> {
        await this.db.ready();
        const predicates = new relationalStore.RdbPredicates('chat_messages');
        predicates.orderByDesc('createdAt').limitAs(limit);
        const rs = await this.db.getStore().query(predicates, COLS);
        const temp: ChatMessage[] = [];
        while (rs.goToNextRow()) {
            temp.push(this.rowToItem(rs));
        }
        rs.close();
        return temp.reverse();
    }
    /**
     * 取「当前上下文起点之后」的最近 N 条。
     * 用户说过「换个新上下文」后，边界之前的消息不能再进 history / 近期对话摘要。
     */
    async listRecentSince(limit: number, since: number): Promise<ChatMessage[]> {
        if (since <= 0) {
            return await this.listRecent(limit);
        }
        await this.db.ready();
        const predicates = new relationalStore.RdbPredicates('chat_messages');
        predicates.greaterThanOrEqualTo('createdAt', since);
        predicates.orderByDesc('createdAt').limitAs(limit);
        const rs = await this.db.getStore().query(predicates, COLS);
        const temp: ChatMessage[] = [];
        while (rs.goToNextRow()) {
            temp.push(this.rowToItem(rs));
        }
        rs.close();
        return temp.reverse();
    }
    /**
     * 按关键词做并集粗筛（供记忆检索用）。
     * 真正的打分与预算裁剪在 MemoryPolicy.rankHits 里做，这里只负责捞出候选事件。
     */
    async searchByTerms(terms: string[], limit: number = 60, since: number = 0): Promise<ChatMessage[]> {
        await this.db.ready();
        if (terms.length === 0) {
            return [];
        }
        const predicates = new relationalStore.RdbPredicates('chat_messages');
        for (let i: number = 0; i < terms.length && i < 24; i++) {
            const kw: string = '%' + terms[i] + '%';
            if (i === 0) {
                predicates.like('content', kw);
            }
            else {
                predicates.or().like('content', kw);
            }
        }
        if (since > 0) {
            predicates.and().greaterThanOrEqualTo('createdAt', since);
        }
        predicates.orderByDesc('createdAt').limitAs(limit);
        return await this.queryList(predicates);
    }
    /** 取最近 N 条事件，供抽取式摘要使用（正序） */
    async recentEvents(limit: number = 40): Promise<ChatMessage[]> {
        return await this.listRecent(limit);
    }
    /** 删除单条对话（长按消息用）；流式未落库的消息 id 为 0，此时只删内存不报错 */
    async deleteById(id: number): Promise<void> {
        if (id <= 0) {
            return;
        }
        await this.db.ready();
        const predicates = new relationalStore.RdbPredicates('chat_messages');
        predicates.equalTo('id', id);
        await this.db.getStore().delete(predicates);
    }
    async clear(): Promise<void> {
        await this.db.ready();
        const predicates = new relationalStore.RdbPredicates('chat_messages');
        predicates.greaterThan('id', 0);
        await this.db.getStore().delete(predicates);
    }
    private async queryList(predicates: relationalStore.RdbPredicates): Promise<ChatMessage[]> {
        const rs = await this.db.getStore().query(predicates, COLS);
        const result: ChatMessage[] = [];
        while (rs.goToNextRow()) {
            result.push(this.rowToItem(rs));
        }
        rs.close();
        return result;
    }
    private rowToItem(rs: relationalStore.ResultSet): ChatMessage {
        const role: string = rs.getString(rs.getColumnIndex('role'));
        return {
            id: rs.getLong(rs.getColumnIndex('id')),
            role: role === 'assistant' ? 'assistant' : 'user',
            content: rs.getString(rs.getColumnIndex('content')),
            usedMemoryIds: rs.getString(rs.getColumnIndex('usedMemoryIds')),
            createdAt: rs.getLong(rs.getColumnIndex('createdAt'))
        };
    }
}
