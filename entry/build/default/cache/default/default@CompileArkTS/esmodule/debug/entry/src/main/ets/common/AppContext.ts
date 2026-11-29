import type common from "@ohos:app.ability.common";
/**
 * 全局 Context 持有者。
 * UIAbility 启动后写入，数据层 / 服务层在没有 UI 上下文时取用。
 */
export class AppContext {
    private static ctx: common.Context | undefined = undefined;
    static set(context: common.Context): void {
        AppContext.ctx = context;
    }
    static get(): common.Context {
        if (!AppContext.ctx) {
            throw new Error('AppContext 尚未初始化，请确认 EntryAbility.onCreate 已执行');
        }
        return AppContext.ctx;
    }
}
