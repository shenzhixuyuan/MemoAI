import { ConfigService } from "@normalized:N&&&entry/src/main/ets/service/ConfigService&";
import { ProviderDao } from "@normalized:N&&&entry/src/main/ets/data/ProviderDao&";
import type { Provider } from '../model/MemoryModel';
/**
 * 对话参数：温度（temperature）与「思考强度」档位。
 *
 * 为什么叫「思考强度」而不是直接叫温度：
 * 大多数人记不住 0.7 / 1.2 这些数字意味着什么，但「低 / 中 / 高 / Max」一看就懂。
 * 所以界面上给四档，每档明确标出它对应的温度值，改档位就等于把温度设成那个值；
 * 用户手动拖温度滑杆离开档位值，档位显示「自定义」。
 *
 * 温度只影响**对话**；记忆抽取固定 0.1（要稳定可解析的 JSON，不能发散），
 * 所以这里不给抽取用，也不做全局覆盖。
 */
export interface ThinkingLevel {
    name: string;
    temperature: number;
    summary: string;
}
/** 四档由低到高：温度越高越发散，越低越贴近事实 */
export const THINKING_LEVELS: ThinkingLevel[] = [
    { name: '低', temperature: 0.2, summary: '贴近事实，几乎不发挥' },
    { name: '中', temperature: 0.7, summary: '平衡，日常推荐' },
    { name: '高', temperature: 1.0, summary: '更敢联想，表达更活' },
    { name: 'Max', temperature: 1.4, summary: '最大发散，容易跑题' }
];
export const TEMP_MIN: number = 0;
export const TEMP_MAX: number = 2;
/** 抽取记忆固定用低温，界面上说明一句，避免用户以为全局都变了 */
export const EXTRACT_TEMPERATURE: number = 0.1;
/** 温度 → 人话（滑杆下方实时说明用） */
export function temperatureHint(t: number): string {
    if (t <= 0.35) {
        return '几乎不发挥：同一问题答案基本固定，适合查资料、要准确';
    }
    if (t <= 0.85) {
        return '平衡：稳定里带一点自然变化，日常聊天推荐';
    }
    if (t <= 1.25) {
        return '开始发散：用词和角度更活，偶尔会偏题';
    }
    return '最大发散：联想很野，创意场景好用，事实类问题容易说错';
}
/** 与某个档位对应的档位下标；不在档位值上返回 -1（自定义） */
export function levelIndexOf(temperature: number): number {
    for (let i = 0; i < THINKING_LEVELS.length; i++) {
        if (Math.abs(THINKING_LEVELS[i].temperature - temperature) < 0.001) {
            return i;
        }
    }
    return -1;
}
/** 把温度四舍五入到 0.1，滑杆与显示都用这个值，避免 0.7000000001 这种 */
export function roundTemp(temperature: number): number {
    const clamped: number = Math.max(TEMP_MIN, Math.min(TEMP_MAX, temperature));
    return Math.round(clamped * 10) / 10;
}
/**
 * 四档 → reasoning_effort（思考型模型用）。
 * 自定义温度（不在档位上）按同样的区间就近归档，保证「旋到某个位置」也有确定行为。
 * 注意 medium 在 DeepSeek 侧会被映射成 high，这里照文档原样发，不自己折算。
 */
export function effortFor(temperature: number): string {
    const index: number = levelIndexOf(temperature);
    if (index === 0) {
        return 'low';
    }
    if (index === 1) {
        return 'medium';
    }
    if (index === 2) {
        return 'high';
    }
    if (index === 3) {
        return 'max';
    }
    if (temperature <= 0.35) {
        return 'low';
    }
    if (temperature <= 0.85) {
        return 'medium';
    }
    if (temperature <= 1.25) {
        return 'high';
    }
    return 'max';
}
export class ChatParamService {
    /** 界面刷新广播：任何温度变更都自增，设置页 @StorageLink 监听 */
    static readonly VERSION_KEY: string = 'chatParamVersion';
    static async temperature(): Promise<number> {
        const config = await ConfigService.getLlmConfig();
        return roundTemp(config.temperature);
    }
    /**
     * 当前实际会用的模型名（和 LlmService.resolveActiveConfig 同一套取法：
     * 启用的服务商优先，没配服务商才回落到旧配置）。界面上要据此判断温度会不会生效。
     */
    static async activeModel(): Promise<string> {
        const config = await ConfigService.getLlmConfig();
        const dao: ProviderDao = new ProviderDao();
        await dao.ensureSeed();
        const provider: Provider | undefined = await dao.getEnabled();
        if (provider && provider.selectedModel.trim().length > 0) {
            return provider.selectedModel.trim();
        }
        return config.model.trim().length > 0 ? config.model.trim() : '未配置模型';
    }
    static async level(): Promise<number> {
        return levelIndexOf(await ChatParamService.temperature());
    }
    static async setTemperature(temperature: number): Promise<void> {
        const value: number = roundTemp(temperature);
        // 复用 ConfigService 的温度键：LlmService 读的就是它，改完立刻对下一次对话生效
        await ConfigService.setTemperature(value);
        AppStorage.setOrCreate(ChatParamService.VERSION_KEY, Date.now());
    }
    static async setLevel(index: number): Promise<void> {
        if (index < 0 || index >= THINKING_LEVELS.length) {
            return;
        }
        await ChatParamService.setTemperature(THINKING_LEVELS[index].temperature);
    }
}
