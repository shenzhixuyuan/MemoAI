import preferences from "@ohos:data.preferences";
import { AppContext } from "@normalized:N&&&entry/src/main/ets/common/AppContext&";
const TAG: string = 'ConfigService';
const STORE_NAME: string = 'memorymate_config';
/** 大模型配置（OpenAI 兼容接口） */
export interface LlmConfig {
    endpoint: string;
    apiKey: string;
    model: string;
    temperature: number;
}
const DEFAULT_CONFIG: LlmConfig = {
    endpoint: 'https://api.deepseek.com/v1/chat/completions',
    apiKey: '',
    model: 'deepseek-chat',
    temperature: 0.7
};
/** WebDAV 同步配置 */
export interface WebDavConfig {
    serverUrl: string; // 如 https://dav.jianguoyun.com/dav/
    username: string;
    password: string;
    autoSync: boolean;
    lastSyncAt: number;
}
const DEFAULT_WEBDAV: WebDavConfig = {
    serverUrl: '',
    username: '',
    password: '',
    autoSync: false,
    lastSyncAt: 0
};
/** 配置持久化：API Key / 接口地址 / 模型名存在本地偏好里 */
export class ConfigService {
    private static store: preferences.Preferences | undefined = undefined;
    private static async getStore(): Promise<preferences.Preferences> {
        if (!ConfigService.store) {
            ConfigService.store = await preferences.getPreferences(AppContext.get(), STORE_NAME);
        }
        return ConfigService.store;
    }
    static async getLlmConfig(): Promise<LlmConfig> {
        const store = await ConfigService.getStore();
        const endpoint = await store.get('endpoint', DEFAULT_CONFIG.endpoint) as string;
        const apiKey = await store.get('apiKey', DEFAULT_CONFIG.apiKey) as string;
        const model = await store.get('model', DEFAULT_CONFIG.model) as string;
        const temperature = await store.get('temperature', DEFAULT_CONFIG.temperature) as number;
        return { endpoint, apiKey, model, temperature };
    }
    static async setLlmConfig(config: LlmConfig): Promise<void> {
        const store = await ConfigService.getStore();
        await store.put('endpoint', config.endpoint);
        await store.put('apiKey', config.apiKey);
        await store.put('model', config.model);
        await store.put('temperature', config.temperature);
        await store.flush();
    }
    /** 只改温度（「对话参数」页用）：不动地址/Key/模型名 */
    static async setTemperature(temperature: number): Promise<void> {
        const store = await ConfigService.getStore();
        await store.put('temperature', temperature);
        await store.flush();
    }
    static async isConfigured(): Promise<boolean> {
        const config = await ConfigService.getLlmConfig();
        return config.apiKey.trim().length > 0 && config.endpoint.trim().length > 0;
    }
    /** 旧配置迁移是否已执行过（防止删空服务商后被重新播种） */
    static async isProvidersSeeded(): Promise<boolean> {
        const store = await ConfigService.getStore();
        return await store.get('providersSeeded', false) as boolean;
    }
    static async markProvidersSeeded(): Promise<void> {
        const store = await ConfigService.getStore();
        await store.put('providersSeeded', true);
        await store.flush();
    }
    static async getWebDavConfig(): Promise<WebDavConfig> {
        const store = await ConfigService.getStore();
        const serverUrl = await store.get('davUrl', DEFAULT_WEBDAV.serverUrl) as string;
        const username = await store.get('davUser', DEFAULT_WEBDAV.username) as string;
        const password = await store.get('davPass', DEFAULT_WEBDAV.password) as string;
        const autoSync = await store.get('davAuto', DEFAULT_WEBDAV.autoSync) as boolean;
        const lastSyncAt = await store.get('davLastSync', DEFAULT_WEBDAV.lastSyncAt) as number;
        return { serverUrl, username, password, autoSync, lastSyncAt };
    }
    static async setWebDavConfig(config: WebDavConfig): Promise<void> {
        const store = await ConfigService.getStore();
        await store.put('davUrl', config.serverUrl);
        await store.put('davUser', config.username);
        await store.put('davPass', config.password);
        await store.put('davAuto', config.autoSync);
        await store.put('davLastSync', config.lastSyncAt);
        await store.flush();
    }
    /** 只更新最近同步时间 */
    static async touchWebDavSync(at: number): Promise<void> {
        const store = await ConfigService.getStore();
        await store.put('davLastSync', at);
        await store.flush();
    }
}
