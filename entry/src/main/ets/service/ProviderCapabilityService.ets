import { preferences } from '@kit.ArkData';
import { AppContext } from '../common/AppContext';
import { ModelCapability } from './ModelCapability';
import { Logger } from '../common/Logger';

const TAG: string = 'ProviderCap';

/** 用户在服务商设置里手动勾选的能力覆盖；known=false 表示从没设过 */
export interface CapabilityOverride {
  known: boolean;
  vision: boolean;
  audio: boolean;
}

/** 最终生效的能力（猜测 + 人工覆盖 + 运行时学习三者合并后） */
export interface EffectiveCapability {
  vision: boolean;
  audio: boolean;
  /** true = 来自人工覆盖 / 运行时学习；false = 纯按模型名猜的 */
  overridden: boolean;
}

/**
 * 模型能力的三层判定（第二、三层在这里落地）。
 *
 * 为什么不写在 providers 表里：
 *  - 覆盖是「按 地址+模型」而不是「按服务商」的 —— 同一个服务商换个模型，能力完全不同；
 *  - 存 preferences 不需要改表结构，也就没有一次数据库迁移的风险；
 *  - 冲突场景极少（用户手动改一行），不需要事务。
 *
 * 为什么最后要留一份同步缓存：
 * 点 + 菜单时要立刻判断「图片能不能点」，那是同步手势回调，拿不到 await。
 * 缓存由 aboutToAppear 时的 load() 预热，provider 改变时刷新。
 */
export class ProviderCapabilityService {
  private static store: preferences.Preferences | undefined = undefined;
  private static lastKey: string = '';
  private static lastValue: EffectiveCapability = { vision: false, audio: false, overridden: false };

  private static async getStore(): Promise<preferences.Preferences> {
    if (!ProviderCapabilityService.store) {
      ProviderCapabilityService.store = await preferences.getPreferences(AppContext.get(), 'memorymate_caps');
    }
    return ProviderCapabilityService.store;
  }

  /**
   * 地址+模型 → 稳定短 key（preferences 的 key 不宜过长，也不能带特殊字符）。
   *
   * 前缀从 cap_ 换成 cap2_：这个字段的语义从「音频输入」改成了「文件输入」，
   * 旧值里的 audio=false 是「模型不吃音频」的意思，继续沿用会把文件入口也一起关掉。
   * 换一代键，旧覆盖自然作废，没设过的人按新默认（文件开）走。
   */
  private static keyOf(baseUrl: string, model: string): string {
    const raw: string = baseUrl.trim().toLowerCase() + '|' + model.trim().toLowerCase();
    let hash: number = 5381;
    for (let i: number = 0; i < raw.length; i++) {
      hash = (((hash * 33) ^ raw.charCodeAt(i)) >>> 0);
    }
    return 'cap2_' + hash.toString(36);
  }

  /** 只读人工覆盖，不做猜测 */
  static async getOverride(baseUrl: string, model: string): Promise<CapabilityOverride> {
    const s: preferences.Preferences = await ProviderCapabilityService.getStore();
    const raw: string = await s.get(ProviderCapabilityService.keyOf(baseUrl, model), '') as string;
    if (raw.length > 0) {
      try {
        const o = JSON.parse(raw) as CapabilityOverride;
        return {
          known: o.known === true,
          vision: o.vision === true,
          audio: o.audio === true
        };
      } catch (e) {
        Logger.warn(TAG, '能力覆盖解析失败，按未设置处理');
      }
    }
    return { known: false, vision: false, audio: false };
  }

  /** 合并三层，写入同步缓存 */
  static async load(baseUrl: string, model: string): Promise<EffectiveCapability> {
    const override: CapabilityOverride = await ProviderCapabilityService.getOverride(baseUrl, model);
    const effective: EffectiveCapability = override.known
      ? { vision: override.vision, audio: override.audio, overridden: true }
      : {
        vision: ModelCapability.supportsVision(model),
        /**
         * 字段名仍叫 audio（改名字会让已存的覆盖 JSON 全部失效），语义已经是「文件输入」。
         * 文件在客户端就抽成纯文字再发，任何能对话的模型都读得了，所以默认 true；
         * 只有用户手动关掉才会隐藏 + 菜单里的「文件」入口。
         */
        audio: true,
        overridden: false
      };
    ProviderCapabilityService.lastKey = ProviderCapabilityService.keyOf(baseUrl, model);
    ProviderCapabilityService.lastValue = effective;
    return effective;
  }

  /** 同步读最近一次 load 的结果（+ 菜单手势里用） */
  static current(): EffectiveCapability {
    return ProviderCapabilityService.lastValue;
  }

  /** 人工覆盖；vision/audio 一起写，避免「改了一个把另一个清掉」 */
  static async setOverride(baseUrl: string, model: string, vision: boolean, audio: boolean): Promise<void> {
    const s: preferences.Preferences = await ProviderCapabilityService.getStore();
    const value: CapabilityOverride = { known: true, vision: vision, audio: audio };
    await s.put(ProviderCapabilityService.keyOf(baseUrl, model), JSON.stringify(value));
    await s.flush();
    await ProviderCapabilityService.load(baseUrl, model);
    Logger.info(TAG, '能力覆盖已保存：vision=' + String(vision) + ' audio=' + String(audio));
  }

  /**
   * 兜底：请求因「不支持图片」失败后，把这个组合标记成纯文本，
   * 下一次进 + 菜单就直接置灰，而不是让用户再撞一次 400。
   */
  static async learnNoVision(baseUrl: string, model: string): Promise<void> {
    const current: EffectiveCapability = await ProviderCapabilityService.load(baseUrl, model);
    await ProviderCapabilityService.setOverride(baseUrl, model, false, current.audio);
    Logger.info(TAG, '已记住该组合不支持图片：' + model);
  }
}
