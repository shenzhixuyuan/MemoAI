/**
 * 粒子：发送时的「迸发」与删除时的「消散」。
 *
 * 用的是 ArkUI 自带 `Particle` 组件（SystemCapability.ArkUI.ArkUI.Full，API 10 起），
 * 也就是华为官方「粒子动效」那一套：emitter 管「在哪、多快吐」，color / opacity / scale /
 * velocity / acceleration 各管一个维度的随时间演变。
 *
 * 为什么不用 ArkGraphics3D：3D 引擎要自己起渲染管线、自己算投影矩阵，为了几十个 1~2vp 的小点
 * 不值得；而且它和 ArkUI 是两套坐标系，塞进气泡里还得把 vp 换算成世界坐标。
 *
 * 共同的取舍：
 * - 粒子池压得很低（迸发 50 / 消散 46），`emitRate` 远低于 5000 的告警线；
 * - 全部用 POINT + 品牌/亮绿，不用图片粒子 —— 图片粒子每颗都要解码贴图，流式刷新时抢帧；
 * - 透明度曲线两端都收到 0：起手不「啪」地出现，寿命末端不「啪」地消失。
 *
 * 朗读时那条「声音碎屑」已按 12-12 的要求去掉：读长文时右下角一直有小点在动，
 * 眼睛会被不断拉过去；「正在说话」交给气泡的呼吸光就够了。
 */

/**
 * 迸发层的盒子高度（vp）。
 *
 * 为什么不是输入框那 44vp：`Particle` 只会画在自己的盒子范围内 —— 盒子外面即使
 * 「逻辑上」已经飞上去了也不会显示。第一版把盒子做成输入框高、粒子往上飞，
 * 结果只能看到贴着上沿的一排点，抛物线整段被裁掉。
 * 这里把盒子往上顶：盒子底边对齐输入框上沿，整条上升轨迹都在盒子里。
 */
const BURST_BOX: number = 200;
/** 输入框那一格的高度：盒子要往上挪「盒子高 − 它」这么多，底边才落在输入框上沿 */
const BURST_INPUT_H: number = 44;

/**
 * 发送时的一次迸发：从输入框里窜出一簇绿点，上抛后落回去。
 *
 * 用「加速度朝下」做出抛物线，而不是让粒子匀速飞出去 —— 匀速看起来是「一股气流」，
 * 有重力才像「东西被抛出来了」，这一下正好接在文字被吸进发送按钮之后。
 * 生命周期由调用方控制：挂上去 900ms 后摘掉（见 ChatView.triggerSendBurst），
 * 不常驻，所以静止时没有 emitter 在跑。
 */
@Component
export struct SendBurst {
  build() {
    Particle({
      particles: [
        {
          emitter: {
            particle: {
              type: ParticleType.POINT,
              config: { radius: 1.8 },
              count: 50,
              lifetime: 600
            },
            // 380/s × 0.6s ≈ 同时 23 颗：一簇看得出形状的迸发。
            // 第一版 260/s + 1.6vp 半径，真机上只有零星几点，看着像屏幕上落了灰
            emitRate: 380,
            shape: ParticleEmitterShape.RECTANGLE,
            // 发射线压在输入框上沿：粒子一出生就离开框体、往上方空白处飞，
            // 不留在框里和占位文字「说点什么…」叠在一起（第一版放在框内，像文字上撒了芝麻）
            position: [30, BURST_BOX - 2],
            size: [120, 3]
          },
          color: { range: ['#0010B981', '#FF10B981'] },
          opacity: {
            range: [0, 1],
            updater: {
              type: ParticleUpdater.CURVE,
              config: [
                { from: 0, to: 1, startMillis: 0, endMillis: 80 },
                // 前 200ms 保持满亮再收：整段一起淡出的话，飞到最高处就看不见了
                { from: 1, to: 1, startMillis: 80, endMillis: 200 },
                { from: 1, to: 0, startMillis: 200, endMillis: 600 }
              ]
            }
          },
          scale: { range: [0.5, 1.2] },
          // 50~110 + 向下的加速度：最高只飞到 10~40vp，正好在输入框与上方气泡之间的空白里
          // 抛一下再落回去。第一版 100~200 飞得太高，直接糊到正在流式的正文上了
          velocity: { speed: [50, 110], angle: [245, 295] },
          acceleration: {
            speed: { range: [140, 220] },
            angle: { range: [85, 95] }
          }
        }
      ]
    })
      .width('100%').height(BURST_BOX)
      // 往上挪，让盒子底边落在输入框上沿（见 BURST_BOX 注释）
      .offset({ y: -(BURST_BOX - BURST_INPUT_H) })
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }
}

/**
 * 删除一条消息时的「化开」：整块区域化成粒子向四周散掉。
 *
 * 说明白它能做到什么：**不是**真的把字形切碎（那要把文本渲染结果读成像素、按亮部分布取样，
 * ArkUI 没有这条通路，只能自己上 Canvas 逐帧算，流式列表里根本跑不动）。这里做的是
 * 「这块区域的代表性粒子化」—— 气泡本体同步淡出缩小，粒子从它的整个面积里出生、朝各个方向
 * 飘散并收没，眼睛看到的是「这条消息散掉了」，而不是「它突然没了」。
 *
 * 粒子分两簇，模拟不同的材质：
 * - 深灰绿（接近正文字色 `#22332B`）：主视觉，像被吹散的墨点；
 * - 亮绿 `#10B981`：少量点缀，把它和全应用的强调色绑在一起。
 * 两簇角度都是 0~360 全向，速度 10~55vp/s —— 快过 80 就变成爆炸，慢过 10 变成悬浮。
 */
@Component
export struct DissolveCloud {
  /**
   * 被删那一行的宽高（vp），由 ChatView 在删除前量好传进来。
   *
   * 不能用 `100%`：这一层是 Stack 的子节点，Stack 的尺寸又由子节点撑出来，
   * 百分比在这种「互相依赖」的结构里会退化成「铺满可用空间」—— 实测粒子散到整屏，
   * 像整个页面在下灰色的雪。给死尺寸才是可控的。
   */
  @Prop w: number = 200;
  @Prop h: number = 80;

  build() {
    Particle({
      particles: [
        {
          emitter: {
            particle: {
              type: ParticleType.POINT,
              config: { radius: 1.8 },
              count: 120,
              lifetime: 520
            },
            emitRate: 2600,
            shape: ParticleEmitterShape.RECTANGLE,
            // 收进气泡本体：行还有上下 8vp 留白、时间行与操作行，粒子只从「字所在的那块」散出来，
            // 否则整行都在冒灰点，看着像屏幕落灰而不是「这条消息化开了」
            position: [16, 34],
            size: [this.w - 32, this.h - 62]
          },
          color: { range: ['#0022332B', '#B322332B'] },
          opacity: {
            range: [0, 1],
            updater: {
              type: ParticleUpdater.CURVE,
              config: [
                { from: 0, to: 1, startMillis: 0, endMillis: 60 },
                { from: 1, to: 1, startMillis: 60, endMillis: 200 },
                { from: 1, to: 0, startMillis: 200, endMillis: 520 }
              ]
            }
          },
          scale: { range: [0.4, 1] },
          velocity: { speed: [10, 55], angle: [0, 360] }
        },
        {
          emitter: {
            particle: {
              type: ParticleType.POINT,
              config: { radius: 1.4 },
              count: 40,
              lifetime: 480
            },
            emitRate: 900,
            shape: ParticleEmitterShape.RECTANGLE,
            // 收进气泡本体：行还有上下 8vp 留白、时间行与操作行，粒子只从「字所在的那块」散出来，
            // 否则整行都在冒灰点，看着像屏幕落灰而不是「这条消息化开了」
            position: [16, 34],
            size: [this.w - 32, this.h - 62]
          },
          color: { range: ['#0010B981', '#B310B981'] },
          opacity: {
            range: [0, 1],
            updater: {
              type: ParticleUpdater.CURVE,
              config: [
                { from: 0, to: 1, startMillis: 0, endMillis: 60 },
                { from: 1, to: 0, startMillis: 60, endMillis: 480 }
              ]
            }
          },
          scale: { range: [0.4, 1.1] },
          velocity: { speed: [16, 70], angle: [0, 360] }
        }
      ]
    })
      .width(this.w).height(this.h)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }
}
