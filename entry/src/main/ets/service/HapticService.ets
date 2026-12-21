import { vibrator } from '@kit.SensorServiceKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppContext } from '../common/AppContext';
import { Logger } from '../common/Logger';

const TAG: string = 'Haptic';
const STORE_NAME: string = 'memorymate_haptic';
const KEY_ENABLED: string = 'enabled';
const KEY_LEVEL: string = 'level';

/** 每档的预设效果 id、强度（intensity 需 API 12+，不支持时系统按默认强度走）、兜底时长 */
interface LevelSpec {
  effectId: string;
  intensity: number;
  /** 预设不支持时的兜底时长（ms）；0 = 不兜底 */
  fallbackMs: number;
}

const LEVEL_SPECS: LevelSpec[] = [
  { effectId: '', intensity: 0, fallbackMs: 0 },
  { effectId: 'haptic.effect.soft', intensity: 70, fallbackMs: 12 },
  { effectId: 'haptic.effect.sharp', intensity: 100, fallbackMs: 20 },
  { effectId: 'haptic.effect.hard', intensity: 100, fallbackMs: 32 }
];

export const HAPTIC_LEVEL_NAMES: string[] = ['关闭', '轻柔', '标准', '强力'];
export const HAPTIC_LEVEL_HINTS: string[] = [
  '所有震动反馈都关掉',
  '很轻的一下，适合安静场合',
  '默认值：能清楚感觉到，但不会打断思路',
  '最明显的一档，安静环境下别人也可能察觉'
];

/**
 * 触觉反馈（手机马达）。
 *
 * 为什么有档位：最初只写死了一档 `haptic.effect.soft`，真机上几乎摸不出来 ——
 * 这类"极轻"预设是给系统键盘那种每秒十几下的场景设计的，单次触发时马达行程太短，
 * 手指根本感觉不到。现在默认给「标准」，并把档位做成可调 + 可试听。
 *
 * 三个必须知道的约束：
 * 1) 需要 ohos.permission.VIBRATE，缺了会抛 201；这里全部 try/catch 吞掉，
 *    震动只是加分项，绝不能因为它失败把正常操作带崩。
 * 2) 预设效果因机型而异，所以先 isSupportEffectSync 问一句；不支持就退到时长模式
 *    （time + duration），后者几乎所有机型都认，只是没有质感差异。
 * 3) 马达正在震时再调 startVibration 会被系统忽略/排队，连续点击不会叠成一次长震，
 *    这正是我们想要的「一次点击 = 一下」。
 */
export class HapticService {
  /** 配置变化广播：设置子页监听它重绘 */
  static readonly EVENT: string = 'hapticVersion';

  private static store: preferences.Preferences | undefined = undefined;
  /** 同步缓存：震动是热路径（每次点击都可能触发），不能每下都 await preferences */
  private static enabled: boolean = true;
  private static level: number = 2;
  private static loaded: boolean = false;

  /** 机型不支持的预设缓存：问过一次就不再问 */
  private static unsupported: Set<string> = new Set<string>();
  /** 同一类动作的最小间隔（ms）：防止列表滑动/连点时马达被刷成一片嗡嗡声 */
  private static lastAt: number = 0;
  private static readonly MIN_GAP: number = 60;

  private static async getStore(): Promise<preferences.Preferences> {
    if (!HapticService.store) {
      HapticService.store = await preferences.getPreferences(AppContext.get(), STORE_NAME);
    }
    return HapticService.store;
  }

  /** 启动时读一次（EntryAbility.onCreate）。失败按默认档走，不能因为读不到配置就静默不震 */
  static async load(): Promise<void> {
    try {
      const s: preferences.Preferences = await HapticService.getStore();
      HapticService.enabled = await s.get(KEY_ENABLED, true) as boolean;
      const lv: number = await s.get(KEY_LEVEL, 2) as number;
      HapticService.level = lv >= 0 && lv <= 3 ? lv : 2;
    } catch (e) {
      HapticService.enabled = true;
      HapticService.level = 2;
    }
    HapticService.loaded = true;
    AppStorage.setOrCreate(HapticService.EVENT, Date.now());
  }

  static isLoaded(): boolean {
    return HapticService.loaded;
  }

  /** 热路径用：总开关关着、或档位是「关闭」都算不震 */
  static enabledSync(): boolean {
    return HapticService.enabled && HapticService.level > 0;
  }

  static levelSync(): number {
    return HapticService.enabled ? HapticService.level : 0;
  }

  static async getEnabled(): Promise<boolean> {
    if (!HapticService.loaded) {
      await HapticService.load();
    }
    return HapticService.enabled;
  }

  static async getLevel(): Promise<number> {
    if (!HapticService.loaded) {
      await HapticService.load();
    }
    return HapticService.level;
  }

  static async setEnabled(on: boolean): Promise<void> {
    HapticService.enabled = on;
    HapticService.loaded = true;
    const s: preferences.Preferences = await HapticService.getStore();
    await s.put(KEY_ENABLED, on);
    await s.flush();
    AppStorage.setOrCreate(HapticService.EVENT, Date.now());
  }

  static async setLevel(level: number): Promise<void> {
    HapticService.level = level >= 0 && level <= 3 ? level : 2;
    HapticService.loaded = true;
    const s: preferences.Preferences = await HapticService.getStore();
    await s.put(KEY_LEVEL, HapticService.level);
    await s.flush();
    AppStorage.setOrCreate(HapticService.EVENT, Date.now());
  }

  private static fire(): void {
    if (!HapticService.enabledSync()) {
      return;
    }
    const now: number = Date.now();
    if (now - HapticService.lastAt < HapticService.MIN_GAP) {
      return;
    }
    HapticService.lastAt = now;
    HapticService.vibrate(HapticService.level);
  }

  /** 按档位震一下（预设不支持时退到时长模式） */
  private static vibrate(level: number): void {
    const spec: LevelSpec = LEVEL_SPECS[level >= 1 && level <= 3 ? level : 2];
    try {
      if (!HapticService.unsupported.has(spec.effectId) && vibrator.isSupportEffectSync(spec.effectId)) {
        vibrator.startVibration(
          { type: 'preset', effectId: spec.effectId, count: 1, intensity: spec.intensity },
          { id: 0, usage: 'touch' }
        ).catch((e: BusinessError): void => {
          // 201 = 没权限；14600101 = 设备忙/失败。都不该影响用户正在做的事
          Logger.debug(TAG, '震动未触发：' + e.code + ' ' + e.message);
        });
        return;
      }
      HapticService.unsupported.add(spec.effectId);
      vibrator.startVibration(
        { type: 'time', duration: spec.fallbackMs > 0 ? spec.fallbackMs : 20 },
        { id: 0, usage: 'touch' }
      ).catch((e: BusinessError): void => {
        Logger.debug(TAG, '时长震动未触发：' + e.code + ' ' + e.message);
      });
    } catch (e) {
      Logger.debug(TAG, '震动调用异常：' + (e as BusinessError).message);
    }
  }

  /** 点一下：按钮、开关、入口行、图标 */
  static tap(): void {
    HapticService.fire();
  }

  /** 确认一下：发送、存便签成功、重新生成 */
  static confirm(): void {
    HapticService.fire();
  }

  /**
   * 试听：无视「最小间隔」和总开关，直接按指定档位震一下。
   * 设置页的档位按钮用它做即时反馈 —— 用户调档就是为了"摸一下看多重"。
   */
  static preview(level: number): void {
    if (level <= 0) {
      return;
    }
    HapticService.vibrate(level);
  }
}
