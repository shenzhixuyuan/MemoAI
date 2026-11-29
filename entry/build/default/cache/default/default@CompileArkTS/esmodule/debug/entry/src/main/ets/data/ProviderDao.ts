import relationalStore from "@ohos:data.relationalStore";
import { MemoryDb } from "@normalized:N&&&entry/src/main/ets/data/MemoryDb&";
import type { Provider } from '../model/MemoryModel';
import { ConfigService } from "@normalized:N&&&entry/src/main/ets/service/ConfigService&";
import { Logger } from "@normalized:N&&&entry/src/main/ets/common/Logger&";
const TAG: string = 'ProviderDao';
const COLS: string[] = [
    'id', 'name', 'baseUrl', 'apiKey', 'selectedModel', 'isEnabled', 'createdAt', 'updatedAt'
];
/**
 * 服务商 DAO：多服务商增删改查 + 启用互斥 + 旧配置迁移。
 * 同一时刻最多一个 isEnabled=1 的 Provider。
 */
export class ProviderDao {
    private db: MemoryDb = MemoryDb.getInstance();
    /** 全部服务商，按创建时间顺序 */
    async listAll(): Promise<Provider[]> {
        await this.db.ready();
        const predicates = new relationalStore.RdbPredicates('providers');
        predicates.orderByAsc('id');
        const rs = await this.db.getStore().query(predicates, COLS);
        const list: Provider[] = [];
        while (rs.goToNextRow()) {
            list.push(this.rowToItem(rs));
        }
        rs.close();
        return list;
    }
    /** 当前启用的服务商；没有则返回 undefined */
    async getEnabled(): Promise<Provider | undefined> {
        await this.db.ready();
        const predicates = new relationalStore.RdbPredicates('providers');
        predicates.equalTo('isEnabled', 1).limitAs(1);
        const rs = await this.db.getStore().query(predicates, COLS);
        let result: Provider | undefined = undefined;
        if (rs.goToFirstRow()) {
            result = this.rowToItem(rs);
        }
        rs.close();
        return result;
    }
    /** 按 id 取一条 */
    async getById(id: number): Promise<Provider | undefined> {
        await this.db.ready();
        const predicates = new relationalStore.RdbPredicates('providers');
        predicates.equalTo('id', id);
        const rs = await this.db.getStore().query(predicates, COLS);
        let result: Provider | undefined = undefined;
        if (rs.goToFirstRow()) {
            result = this.rowToItem(rs);
        }
        rs.close();
        return result;
    }
    /** 新增服务商，返回自增 id */
    async insert(item: Provider): Promise<number> {
        await this.db.ready();
        const now: number = Date.now();
        const bucket: relationalStore.ValuesBucket = {
            'name': item.name,
            'baseUrl': item.baseUrl,
            'apiKey': item.apiKey,
            'selectedModel': item.selectedModel,
            'isEnabled': item.isEnabled ? 1 : 0,
            'createdAt': now,
            'updatedAt': now
        };
        if (item.isEnabled) {
            await this.disableAll();
        }
        return await this.db.getStore().insert('providers', bucket);
    }
    /** 更新服务商（含启用状态） */
    async update(item: Provider): Promise<void> {
        await this.db.ready();
        if (item.id === undefined) {
            return;
        }
        const bucket: relationalStore.ValuesBucket = {
            'name': item.name,
            'baseUrl': item.baseUrl,
            'apiKey': item.apiKey,
            'selectedModel': item.selectedModel,
            'isEnabled': item.isEnabled ? 1 : 0,
            'updatedAt': Date.now()
        };
        if (item.isEnabled) {
            await this.disableAll();
        }
        const predicates = new relationalStore.RdbPredicates('providers');
        predicates.equalTo('id', item.id);
        await this.db.getStore().update(bucket, predicates);
    }
    /** 设置启用状态；启用时互斥关闭其他服务商 */
    async setEnabled(id: number, enabled: boolean): Promise<void> {
        await this.db.ready();
        if (enabled) {
            await this.disableAll();
        }
        const bucket: relationalStore.ValuesBucket = {
            'isEnabled': enabled ? 1 : 0,
            'updatedAt': Date.now()
        };
        const predicates = new relationalStore.RdbPredicates('providers');
        predicates.equalTo('id', id);
        await this.db.getStore().update(bucket, predicates);
    }
    /** 删除服务商 */
    async remove(id: number): Promise<void> {
        await this.db.ready();
        const predicates = new relationalStore.RdbPredicates('providers');
        predicates.equalTo('id', id);
        await this.db.getStore().delete(predicates);
    }
    /**
     * 首次启动时迁移旧版单一 LLM 配置到服务商表。
     * 只在 providers 表为空且有旧配置时执行，避免覆盖用户后来的修改。
     */
    async ensureSeed(): Promise<void> {
        await this.db.ready();
        if (await ConfigService.isProvidersSeeded()) {
            return;
        }
        const existing: Provider[] = await this.listAll();
        if (existing.length > 0) {
            await ConfigService.markProvidersSeeded();
            return;
        }
        const legacy = await ConfigService.getLlmConfig();
        const baseUrl: string = ProviderDao.toBaseUrl(legacy.endpoint);
        const seed: Provider = {
            name: 'DeepSeek',
            baseUrl: baseUrl,
            apiKey: legacy.apiKey,
            selectedModel: legacy.model,
            isEnabled: true
        };
        await this.insert(seed);
        await ConfigService.markProvidersSeeded();
        Logger.info(TAG, '旧配置已迁移为默认服务商：' + seed.name);
    }
    /** 把用户填写的 baseUrl 智能拼成 Chat Completions 完整地址 */
    static resolveEndpoint(baseUrl: string): string {
        let url: string = baseUrl.trim().replace(/\/+$/, '');
        if (url.length === 0) {
            url = 'https://api.deepseek.com';
        }
        if (url.endsWith('/chat/completions')) {
            return url;
        }
        if (url.endsWith('/v1')) {
            return url + '/chat/completions';
        }
        return url + '/v1/chat/completions';
    }
    /** 从旧版完整 endpoint 反推 baseUrl（迁移用） */
    private static toBaseUrl(endpoint: string): string {
        let url: string = endpoint.trim().replace(/\/+$/, '');
        if (url.endsWith('/v1/chat/completions')) {
            url = url.substring(0, url.length - '/v1/chat/completions'.length);
        }
        else if (url.endsWith('/chat/completions')) {
            url = url.substring(0, url.length - '/chat/completions'.length);
        }
        else if (url.endsWith('/v1')) {
            url = url.substring(0, url.length - '/v1'.length);
        }
        return url.length > 0 ? url : 'https://api.deepseek.com';
    }
    private async disableAll(): Promise<void> {
        await this.db.getStore().executeSql('UPDATE providers SET isEnabled = 0');
    }
    private rowToItem(rs: relationalStore.ResultSet): Provider {
        return {
            id: rs.getLong(rs.getColumnIndex('id')),
            name: rs.getString(rs.getColumnIndex('name')),
            baseUrl: rs.getString(rs.getColumnIndex('baseUrl')),
            apiKey: rs.getString(rs.getColumnIndex('apiKey')),
            selectedModel: rs.getString(rs.getColumnIndex('selectedModel')),
            isEnabled: rs.getLong(rs.getColumnIndex('isEnabled')) === 1,
            createdAt: rs.getLong(rs.getColumnIndex('createdAt')),
            updatedAt: rs.getLong(rs.getColumnIndex('updatedAt'))
        };
    }
}
