import { preferences } from '@kit.ArkData';
import { AppContext } from '../common/AppContext';

const STORE_NAME: string = 'memorymate_memory_switch';
const KEY_ENABLED: string = 'memoryEnabled';

/**
 * 记忆系统总开关（「我的 → AI 的记忆」顶部）。
 *
 * 关掉 = **不记也不用**，不是删掉：
 * - 每轮装配上下文时直接返回空，AI 看不到任何记忆与事件；
 * - 不再自动抽取事实、不再封存事件（对话本身照常进行）；
 * - 已有数据原样躺在库里，重新打开立刻恢复。
 *
 * 刻意不和「清空全部记忆」合成一个操作：一个是临时摘掉、随时能开回来，
 * 一个是销毁数据且不可恢复。两者放在一起，用户会不敢点。
 *
 * 命令（记住 / 查看 / 忘掉）在关闭时仍会解析，但会明确回一句「记忆已关闭」，
 * 而不是让「记住…」默默写进一个不生效的表 —— 那样用户会以为记上了。
 */
export class MemorySwitchService {
  /** 开关变化广播：设置页、记忆页监听它重绘 */
  static readonly EVENT: string = 'memorySwitchVersion';
  private static store: preferences.Preferences | undefined = undefined;
  /** 同步缓存：装配上下文是热路径，不能每轮 await 一次 preferences */
  private static cached: boolean = true;
  private static loaded: boolean = false;

  private static async getStore(): Promise<preferences.Preferences> {
    if (!MemorySwitchService.store) {
      MemorySwitchService.store = await preferences.getPreferences(AppContext.get(), STORE_NAME);
    }
    return MemorySwitchService.store;
  }

  /** 启动时读一次（EntryAbility.onCreate）；失败按「开启」处理，不能因为读不到配置就静默不记忆 */
  static async load(): Promise<void> {
    try {
      const s: preferences.Preferences = await MemorySwitchService.getStore();
      const v: boolean = await s.get(KEY_ENABLED, true) as boolean;
      MemorySwitchService.cached = v;
    } catch (e) {
      MemorySwitchService.cached = true;
    }
    MemorySwitchService.loaded = true;
    AppStorage.setOrCreate(MemorySwitchService.EVENT, Date.now());
  }

  /** 热路径用：没 load 过也返回 true（宁可多记，不要一启动就静默失忆） */
  static enabledSync(): boolean {
    return MemorySwitchService.cached;
  }

  static isLoaded(): boolean {
    return MemorySwitchService.loaded;
  }

  static async isEnabled(): Promise<boolean> {
    if (!MemorySwitchService.loaded) {
      await MemorySwitchService.load();
    }
    return MemorySwitchService.cached;
  }

  static async setEnabled(on: boolean): Promise<void> {
    MemorySwitchService.cached = on;
    MemorySwitchService.loaded = true;
    const s: preferences.Preferences = await MemorySwitchService.getStore();
    await s.put(KEY_ENABLED, on);
    await s.flush();
    AppStorage.setOrCreate(MemorySwitchService.EVENT, Date.now());
  }
}
