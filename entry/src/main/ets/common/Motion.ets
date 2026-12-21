/**
 * 全局动效规范（2026-12-05 与用户确认：P0 + P1，子页整页推入）。
 *
 * 三档时长：
 * - 微反馈 FAST 120ms EaseOut：按压、星标、图标变色
 * - 内容 BODY 220ms FastOutSlowIn：气泡、卡片、展开收起
 * - 页面 PAGE_IN 280ms / PAGE_OUT 240ms：Tab 切换、子页 push / pop
 *
 * 两条硬约束：
 * 1) 内容位移一律 ≤ SHIFT(10vp)，只有页面转场才整屏移动 —— 满屏小位移看不出，还会拖手感。
 * 2) 全部 ≤ 320ms，不用弹簧 / 3D / 共享元素：列表与流式刷新下会抢帧，看起来反而不流畅。
 *
 * 集中在这里还有一个实际好处：真机上如果某一档显得慢，只改常量，不用翻六个文件。
 */
export class Motion {
  static readonly FAST: number = 120;
  static readonly BODY: number = 220;
  static readonly PAGE_IN: number = 280;
  static readonly PAGE_OUT: number = 240;
  /** 内容类动效的位移距离（vp），再大就会显得「整块在飘」 */
  static readonly SHIFT: number = 10;

  /**
   * 子页转场：从右侧整屏推入，返回时向右整屏滑出。
   * 组合 OPACITY 是为了让下层首页在推进过程中透出一点点，形成层级；
   * 纯位移时整页不透明，视觉上就是硬切，白做。
   */
  static page(): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.move(TransitionEdge.END)
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: Motion.PAGE_IN, curve: Curve.FastOutSlowIn }),
      TransitionEffect.move(TransitionEdge.END)
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: Motion.PAGE_OUT, curve: Curve.EaseOut })
    );
  }

  /** 列表项 / 气泡入场：淡入 + 轻微上浮 */
  static rise(): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: Motion.SHIFT }))
      .animation({ duration: Motion.BODY, curve: Curve.FastOutSlowIn });
  }

  /** 纯淡入淡出：展开收起、搜索栏、记忆条 */
  static fade(duration: number = Motion.BODY): TransitionEffect {
    return TransitionEffect.OPACITY.animation({ duration: duration, curve: Curve.FastOutSlowIn });
  }

  /**
   * 空态照片 → 聊天列表的交接：照片这一侧。
   *
   * 照片不是「消失」，而是往景深里退半步：淡出 + 缩到 0.96 + 上移 6。
   * 它进入时反向播一遍 —— 清空对话回到空态，照片从内往外长回来。
   * 同一段声明读作「照片收起来 / 照片放回去」，不必写两套。
   */
  static stage(): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.96, y: 0.96, centerX: '50%', centerY: '50%' }))
      .combine(TransitionEffect.translate({ y: -6 }))
      .animation({ duration: 200, curve: Curve.FastOutSlowIn });
  }

  /**
   * 空态照片 → 聊天列表的交接：列表这一侧。
   *
   * 比照片晚 60ms 起来：等照片先退掉一半，两层才不会糊在一起。
   * 位移 16 略大于 SHIFT(10)：这次换的是整块内容，位移太小就说不清「谁上来了」。
   * 只用 translate 不用 scale —— 列表自身已经有果冻的 scaleY，两个形变叠在一起会拧。
   */
  static takeover(): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: 16 }))
      .animation({ duration: 260, curve: Curve.FastOutSlowIn, delay: 60 });
  }

  /**
   * 底部弹层：从下方向上推入，收起时原路退回。
   * 进出用同一方向（不像子页那样非对称）：它是一层「临时工具」，不是页面导航，
   * 反向做会把「点错了关掉」这个动作拖到 240ms，手感发黏。
   */
  static sheet(): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.move(TransitionEdge.BOTTOM))
      .animation({ duration: Motion.BODY, curve: Curve.FastOutSlowIn });
  }
}
