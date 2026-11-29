/** 返回处理器：弹掉一层子页返回 true，已在主页返回 false */
export type BackHandler = () => boolean;
/**
 * 应用内返回导航服务。
 * 背景：所有子页都是同一个 @Entry 内的 Stack 覆盖，系统路由栈只有一个页面，
 * 左滑/返回键会被系统判定为「退出应用」。本服务让 Index.onBackPress() 拦截返回，
 * 按当前激活 Tab 逐层弹掉应用内子页，且一律返回 true（绝不把事件交还系统）。
 */
class BackNavService {
    private handlers: Map<string, BackHandler> = new Map<string, BackHandler>();
    private activeId: string = 'chat';
    /** 注册某个 Tab / 子页的返回处理器 */
    register(id: string, handler: BackHandler): void {
        this.handlers.set(id, handler);
    }
    unregister(id: string): void {
        this.handlers.delete(id);
    }
    /** 切换当前激活的 Tab（由 Index.onChange 调用） */
    setActive(id: string): void {
        this.activeId = id;
    }
    /** 弹出指定 id 的一层子页（用于嵌套子页委托，如设置里的服务商详情） */
    popFor(id: string): boolean {
        const h: BackHandler | undefined = this.handlers.get(id);
        if (h !== undefined) {
            return h();
        }
        return false;
    }
    /** 弹出当前激活 Tab 的一层子页 */
    pop(): boolean {
        return this.popFor(this.activeId);
    }
}
export const backNav: BackNavService = new BackNavService();
