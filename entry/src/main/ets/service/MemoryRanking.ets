import { MemoryItem, MemoryType } from '../model/MemoryModel';

/**
 * 常驻画像最多几条。
 *
 * 1.16 与用户确认的硬上限：**没有例外**，主动记忆也在这个 8 条里。
 * 之前主动记忆是「全文注入、不设上限」，一个 3000 字的人设模板每轮都在烧钱；
 * 用户要的是「把上下文压下来」，所以这里统一排队，只挑最该被记住的 8 条。
 */
export const PROFILE_SLOT_LIMIT: number = 8;

/** 常驻画像整段的估算 token 预算（8 条 × 单条上限 ≈ 这个数） */
export const PROFILE_TOKEN_BUDGET: number = 1200;

/** 单条主动记忆进 prompt 的上限：约 800 字，超出截断（UI 与文档都写明了） */
export const PINNED_ITEM_TOKEN_CAP: number = 400;

/** 单条自动事实进 prompt 的上限：一句话就说清楚，不要展开 */
export const AUTO_FACT_TOKEN_CAP: number = 80;

/** 权重衰减的半衰期（天） */
const HALF_LIFE_DAYS: number = 45;

/** 衰减下限：45 天减一半，再老也不会低于这个系数，避免「老记忆等于不存在」 */
const DECAY_FLOOR: number = 0.3;

/** 主动记忆的类型基权：不靠「被用到多少次」取胜，而是天然排在最前 */
const PINNED_BASE: number = 2.4;

/** 一条记忆的最终排序结果 */
export interface RankedMemory {
  item: MemoryItem;
  /** 综合权重：类型基权 × 时间衰减 × 使用增益 × 置信度 */
  weight: number;
  /** 是不是用户主动写入的（source=manual / predicate=记住 / tags 带 explicit） */
  pinned: boolean;
}

/**
 * 记忆权重（P1 的核心：不再「最近写入的排前面」）。
 *
 * 公式：类型基权 × 时间衰减 × (1 + ln(1+accessCount) × 0.6) × 置信度
 *
 * 为什么是这四项：
 *  - 类型：偏好/画像类比一次性事件更该常驻；
 *  - 时间：新说法压过旧说法，45 天减半；但设了下限，长期有效的事实不会因"旧"消失；
 *  - 使用：被真正注入过很多次的记忆，说明它一直在起作用，对数增长避免刷分；
 *  - 置信度：模型抽得含糊的（0.5）不该和用户明说的（1.0）同权。
 *
 * 不做向量、不调模型 —— 全是本地算术，每轮装配零额外开销。
 */
export class MemoryRanking {

  /** 类型基权：pinned > preference > profile > episodic */
  static baseOf(item: MemoryItem, pinned: boolean): number {
    if (pinned) {
      return PINNED_BASE;
    }
    if (item.type === MemoryType.PREFERENCE) {
      return 1.15;
    }
    if (item.type === MemoryType.EPISODIC) {
      return 0.8;
    }
    return 1.0;
  }

  /** 时间衰减：半衰期 45 天，下限 0.3；未来时间按 1 处理（时钟回拨时不至于把权重拉爆） */
  static decay(updatedAt: number, now: number): number {
    if (updatedAt <= 0) {
      return DECAY_FLOOR;
    }
    const days: number = (now - updatedAt) / 86400000;
    if (days <= 0) {
      return 1;
    }
    const value: number = Math.pow(0.5, days / HALF_LIFE_DAYS);
    return value < DECAY_FLOOR ? DECAY_FLOOR : value;
  }

  /** 使用增益：对数增长，1 次和 2 次有区别，100 次和 101 次几乎没区别 */
  static accessGain(accessCount: number): number {
    const n: number = accessCount > 0 ? accessCount : 0;
    return 1 + Math.log(1 + n) * 0.6;
  }

  /** 单条权重 */
  static weightOf(item: MemoryItem, pinned: boolean, now: number): number {
    const confidence: number = item.confidence > 0 ? item.confidence : 0.8;
    return MemoryRanking.baseOf(item, pinned) *
      MemoryRanking.decay(item.updatedAt, now) *
      MemoryRanking.accessGain(item.accessCount) *
      confidence;
  }

  /**
   * 批量排序。pinned 通过回调判定而不是在数据层再写一遍规则 ——
   * 「哪条算主动记忆」全项目只有 MemoryService.isPinnedMemory 一处定义。
   */
  static rank(items: MemoryItem[], isPinned: (m: MemoryItem) => boolean, now: number): RankedMemory[] {
    const out: RankedMemory[] = [];
    for (const item of items) {
      const pinned: boolean = isPinned(item);
      out.push({ item: item, weight: MemoryRanking.weightOf(item, pinned, now), pinned: pinned });
    }
    out.sort((a: RankedMemory, b: RankedMemory): number => {
      if (b.weight !== a.weight) {
        return b.weight - a.weight;
      }
      return b.item.updatedAt - a.item.updatedAt;
    });
    return out;
  }

  /**
   * 命中分与权重合成一个最终排序键。
   * 召回命中说明「跟当前这句话有关」，但它不该完全盖过权重 ——
   * 所以命中分按 0.35/分 加成，而不是直接排在权重前面。
   */
  static blended(weight: number, score: number): number {
    return weight * (1 + 0.35 * score);
  }
}
