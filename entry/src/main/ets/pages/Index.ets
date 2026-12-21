import { ChatView, STAGE_PREVIEW_ID } from '../components/ChatView';
import { NotesView } from '../components/NotesView';
import { SettingsView } from '../components/SettingsView';
import { LineIcon } from '../components/LineIcon';
import { backNav } from '../service/BackNavService';
import { AppearanceService } from '../service/AppearanceService';
import { HapticService } from '../service/HapticService';
import { Motion } from '../common/Motion';
import { Events } from '../common/Events';
import { WidgetService } from '../service/WidgetService';

/** 主页面：三个 Tab —— 对话 / 便签 / 我的（记忆已收进“我的”） */
@Entry
@Component
struct Index {
  @State currentTab: number = 0;
  private controller: TabsController = new TabsController();

  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 其它页面请求切 Tab（如对话空态点「去配置」）：写目标下标，这里消费后复位 */
  @StorageLink('navTab') @Watch('onNavTab') navTab: number = -1;
  /**
   * 图片全屏预览的路径（空串 = 关闭）。
   * 放在 Index 而不是 ChatView：ChatView 在 TabContent 里，层级永远低于底部导航胶囊，
   * 任何压在那里的遮罩都会被导航条切开。根 Stack 的最后一个子节点才是真正的最顶层。
   */
  @StorageLink('previewPath') @Watch('syncPreview') previewPath: string = '';
  /**
   * 预览层是否在显示 + 当前要画的那张图。
   *
   * 不直接用 previewPath 做条件渲染：关闭时路径一清空、节点立刻消失，
   * 共享元素没有「目标」可以缩回去，只能硬切。所以路径清空后仍留着 previewSrc，
   * 等 showPreview 关掉、退场动画播完再淡出。
   */
  @State showPreview: boolean = false;
  @State previewSrc: string = '';

  /**
   * 桌面卡片的点击意图（EntryAbility 解析 want 后写进来的一小段 JSON）。
   * 统一在这里收口：先切 Tab，再请求打开设置里的那张卡 ——
   * 顺序只此一处，ChatView 不参与「要不要切页」的判断，只管发送。
   */
  @StorageLink('widgetIntent') @Watch('onWidgetIntent') widgetIntent: string = '';
  /** 便签 / 胶囊写入后把桌面卡片的快照推新一次（两张卡都在看同一份快照） */
  @StorageLink(Events.NOTES_CHANGED) @Watch('onWidgetDataChanged') noteVersion: number = 0;
  @StorageLink(Events.CHIPS_CHANGED) @Watch('onChipsChanged') chipVersion: number = 0;
  private lastWidgetIntent: string = '';

  aboutToAppear(): void {
    backNav.setActive('chat');
    // 冷启动时 AppStorage 里可能已经躺着一份意图（@Watch 只在变化时触发，等不到）
    this.onWidgetIntent();
    // 先按当前数据把快照刷新一次：卡片第一次拖到桌面时读到它就是对的
    WidgetService.sync();
    // 恢复已导入的界面/正文字体，并应用显示模式与沉浸式状态栏
    AppearanceService.get().then((c): void => {
      AppStorage.setOrCreate('interfaceFont', c.interfaceFont);
      AppearanceService.applyDisplayMode(c.displayMode);
      AppearanceService.applyImmersive(c.immersiveStatus);
    });
    const uiContext = this.getUIContext();
    AppearanceService.restoreFonts((name: string, path: string): void => {
      uiContext.getFont().registerFont({ familyName: name, familySrc: 'file://' + path });
    });
  }

  /**
   * previewPath 变化：有路径就上屏。
   *
   * 打开时不再自己开 animateTo —— 发起方（展台点击 / 气泡点图）已经在动画上下文里了，
   * 这里套一层反而会把共享元素打断成淡入。
   */
  syncPreview(): void {
    if (this.previewPath.length > 0) {
      this.previewSrc = this.previewPath;
      this.showPreview = true;
    } else if (this.showPreview) {
      // 不是走 closePreview 清空的（正常没有这种路径）：也要收掉，别留一层黑底盖住页面
      this.showPreview = false;
    }
  }

  /**
   * 关闭预览。
   *
   * 两件事必须在同一个动画上下文里同时发生，否则共享元素没有插值的两端：
   * 预览节点退出、展台那张重新出现（由 ChatView 监听 previewPath 归零后复原）。
   */
  closePreview(): void {
    this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseOut }, (): void => {
      this.showPreview = false;
      AppStorage.setOrCreate('previewPath', '');
    });
  }

  /**
   * 返回键 / 侧边右滑：先逐层弹掉应用内子页，都弹完了就交还系统 —— 退出应用回到桌面。
   *
   * 1.06 之前这里无条件 `return true`，等于把系统的返回行为整个吃掉：
   * 三个 Tab 停在主页时右滑没有任何反应，用户只能靠底部上滑回桌面。
   * 现在只在自己确实消费了这次返回（关了预览 / 弹了子页）时才返回 true，
   * 其余情况返回 false，让系统执行默认行为 —— 路由栈只有 Index 一页，就是退到桌面。
   */
  onBackPress(): boolean {
    // 图片全屏预览是根 Stack 最顶层的遮罩：先关它，别一滑就把整个应用退掉。
    if (this.previewPath.length > 0) {
      this.closePreview();
      HapticService.tap();
      return true;
    }
    // 子页由各 Tab 注册的 handler 逐层弹；返回 true 说明这一下被消费了。
    // 三个 Tab 都停在主页时 handler 一律返回 false（对话页没注册，同样是 false），
    // 于是这里也返回 false —— 侧边右滑 / 返回键退出应用回到桌面。
    const consumed: boolean = backNav.pop();
    // 侧边右滑 / 返回键也是一个动作：弹掉子页时震一下，用户才知道这一下滑掉的是哪一层。
    // 主页右滑（consumed=false）交给系统退到桌面，那一下由系统自己负责，不归我们震。
    if (consumed) {
      HapticService.tap();
    }
    return consumed;
  }

  /**
   * 桌面卡片点击。
   * 卡片上的胶囊：切回对话页，剩下的交给 ChatView（它监听同一个 key，负责真正发送）。
   * 卡片空白处：切到「我的」并请 SettingsView 打开对应的卡片说明页。
   */
  onWidgetIntent(): void {
    if (this.widgetIntent.length === 0 || this.widgetIntent === this.lastWidgetIntent) {
      return;
    }
    this.lastWidgetIntent = this.widgetIntent;
    try {
      const obj = JSON.parse(this.widgetIntent) as Record<string, Object>;
      const kind = obj['kind'];
      const id = obj['id'];
      if (typeof kind !== 'string' || typeof id !== 'string') {
        return;
      }
      if (kind === 'chip') {
        this.switchTab(0);
        return;
      }
      // 卡片说明页在「我的 → 设置」里：先切过去，再让 SettingsView 打开那一页
      this.switchTab(2);
      /*
       * cardId 单独放一个 key，而不是拼进 panel 字符串：
       * panel 是「哪一页」的单一真源，混进 formId 会让 SettingsView 的判定变成字符串前缀匹配，
       * 一旦 formId 里出现冒号之类字符就会误判。
       */
      const cardId = obj['cardId'];
      AppStorage.setOrCreate('widgetCardId', typeof cardId === 'string' ? cardId : '');
      AppStorage.setOrCreate('settingsPanel', 'widget:' + id);
    } catch (e) {
      // 意图串坏了就当没点过，不能让首页崩在解析上
    }
  }

  /** 便签变了：整份快照重推（要查库，慢一点但只在便签页写入时触发） */
  onWidgetDataChanged(): void {
    WidgetService.sync();
  }

  /**
   * 胶囊变了：走不碰数据库的快速通道。
   *
   * 之前和便签共用一个 sync()，而 sync() 第一件事是 `await MemoryDb.init` + 查便签 ——
   * 用户在设置里改完胶囊、立刻上滑回桌面时，那一次推送很可能还没发出（或正卡在建库），
   * 桌面上就还是旧的四只，看着像「根本不刷新」。这条路径只读偏好，改完即推。
   */
  onChipsChanged(): void {
    WidgetService.syncChips();
  }

  /** 外部请求切 Tab：消费后复位成 -1，避免下次进入时被重复触发 */
  onNavTab(): void {
    const target: number = this.navTab;
    this.navTab = -1;
    if (target >= 0 && target !== this.currentTab) {
      this.switchTab(target);
    }
  }

  private switchTab(index: number): void {
    // 切换的唯一驱动源是 TabsController：点击导航、手指左右滑、外部请求都汇到这里。
    // 开头这道守卫很关键 —— 点击时本方法先被调用一次，changeIndex 又会回触发 onChange，
    // 没有它的话「我的」页的 settingsEnter 每次切页都会广播两遍（记忆列表白查一次库）。
    if (index === this.currentTab) {
      return;
    }
    // 换 Tab 是一次明确的操作：震一下。放在守卫之后，避免同一动作震两次。
    HapticService.tap();
    this.currentTab = index;
    if (index === 0) {
      backNav.setActive('chat');
      // 回到对话页要重新确认一次「Key 是否配好」：用户很可能刚在设置里删过 Key。
      // 以前只在进入设置页时广播，方向反了，导致清空 Key 后仍显示「已配置」。
      AppStorage.setOrCreate('chatEnter', Date.now());
    } else if (index === 1) {
      backNav.setActive('notes');
    } else {
      backNav.setActive('settings');
      // Tabs 不会重新执行 aboutToAppear：进入「我的」时广播一次，让记忆条数/列表立即刷新
      AppStorage.setOrCreate('settingsEnter', Date.now());
    }
    this.controller.changeIndex(index);
    // 兜底：切页时顺手把桌面卡片刷一次。便签的置顶 / 加星这类操作没有统一的广播出口，
    // 靠这一下兜住；成本只是读一次库 + 写一次 preferences，切页频率低，不心疼。
    WidgetService.sync();
  }

  /**
   * 长按导航「便签」= 直接新建一条。
   * 已在便签页就立刻推入编辑页；从别的页过来先等 Tab 切换动画走完再推 ——
   * 两层位移叠在一起（整屏横移 + 子页推入）会糊成一片，看不出是「新建」。
   */
  private openNewNote(): void {
    if (this.currentTab === 1) {
      AppStorage.setOrCreate('noteNewRequest', Date.now());
      return;
    }
    this.switchTab(1);
    setTimeout((): void => {
      AppStorage.setOrCreate('noteNewRequest', Date.now());
    }, Motion.PAGE_IN + 40);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // index 不再绑定 currentTab：属性的写入会立即重建内容区（瞬切），
      // 把切换动画直接吃掉；只留 controller.changeIndex 一个驱动源，
      // 动画时长交给 animationDuration，手指左右滑仍是原生跟手。
      Tabs({ barPosition: BarPosition.End, controller: this.controller }) {
        TabContent() {
          ChatView()
        }.tabBar(this.placeholderTab())

        TabContent() {
          NotesView()
        }.tabBar(this.placeholderTab())

        TabContent() {
          SettingsView()
        }.tabBar(this.placeholderTab())
      }
      .width('100%')
      .height('100%')
      .barHeight(0) // 隐藏默认 tabBar，用自定义悬浮胶囊
      .animationDuration(Motion.PAGE_IN)
      .onChange((index: number): void => { this.switchTab(index); })

      // 悬浮胶囊导航：选中态从「色块硬切」改成一块会滑动的浅绿指示块，
      // 三个盒子等宽（80）+ 间距 4，指示块按 currentTab 在 84 的栅格上平移。
      Stack({ alignContent: Alignment.Center }) {
        // 指示块先画，条目后画，保证图标文字压在它上面
        Row()
          .width(80).height(58).borderRadius(29)
          .backgroundColor('#EDF3EF')
          .translate({ x: this.indicatorX() })
          .animation({ duration: Motion.BODY, curve: Curve.FastOutSlowIn })
          .accessibilityLevel('no')

        Row({ space: 4 }) {
          this.navItem(0, 'chat', '对话')
          this.navItem(1, 'note', '便签')
          this.navItem(2, 'person', '我的')
        }
        .width('100%').height(58)
        .justifyContent(FlexAlign.SpaceAround)
      }
      // 268 = 3×80（盒子）+ 2×4（间距）+ 2×10（左右内边距）；
      // 这里必须给死宽度：宽度不定时指示块的平移基准会随内容浮动，滑到位会差几 vp。
      .width(268)
      .height(68)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .margin({ bottom: 24, left: 24, right: 24 })
      .backgroundColor('#FFFFFF')
      .borderRadius(34)
      .shadow({ radius: 20, color: '#0A000000', offsetY: 6 })

      // 图片全屏预览：根 Stack 的最后一个子节点，压在内容与导航之上
      if (this.showPreview) {
        Column() {
          Image(this.previewSrc.startsWith('file://') ? this.previewSrc : 'file://' + this.previewSrc)
            .width('100%').objectFit(ImageFit.Contain)
            .draggable(false)
            /**
             * 共享元素：和展台那张图同一个 id。
             * 两边都在同一棵页面树上时，点开/关闭会是「这张照片自己在放大/缩回」；
             * 如果系统不支持跨 TabContent 取源，这里会自然退化成下面的淡入淡出，不会坏。
             */
            .geometryTransition(STAGE_PREVIEW_ID)
        }
        .width('100%').height('100%')
        .backgroundColor('#000000')
        .justifyContent(FlexAlign.Center)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('关闭图片预览')
        .onClick((): void => { HapticService.tap(); this.closePreview(); })
        .transition(Motion.fade(Motion.FAST))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F5F6F8')
  }

  /**
   * 指示块相对胶囊中心的水平偏移。
   * 三个盒子 80 宽、间距 4：相邻中心距 84，中间那个（下标 1）正好在 0，
   * 下标 0/2 分别落在 ∓84，所以不用测量运行时的实际宽度。
   */
  private indicatorX(): number {
    const itemW: number = 80;
    const gap: number = 4;
    const count: number = 3;
    const total: number = itemW * count + gap * (count - 1);
    return this.currentTab * (itemW + gap) - (total - itemW) / 2;
  }

  @Builder
  placeholderTab() {
    Column().width(0).height(0)
  }

  @Builder
  navItem(index: number, icon: string, name: string) {
    // 图标 32vp（原 28vp 偏小），与文字间距 4vp，文字 11fp 保持不变
    Column({ space: 4 }) {
      LineIcon({
        name: icon,
        color: this.currentTab === index ? '#3E7153' : '#8C8C8C',
        iconSize: 30,
        filled: false
      })
      Text(name)
        .fontSize(11)
        .fontColor(this.currentTab === index ? '#3E7153' : '#8C8C8C')
        .animation({ duration: 180, curve: Curve.EaseOut })
        .fontWeight(this.currentTab === index ? FontWeight.Medium : FontWeight.Normal)
        // 未设置「大标题字体」时空串 = 跟随系统当前字体
        .fontFamily(this.interfaceFont)
    }
    .width(80)
    .height(58)
    .justifyContent(FlexAlign.Center)
    // 底色交给底下那块滑动的指示块，这里只保留选中时的轻微放大：
    // 1.04 再大就会和相邻盒子在视觉上挤到一起（间距只有 4vp）
    .scale({ x: this.currentTab === index ? 1.04 : 1, y: this.currentTab === index ? 1.04 : 1 })
    .animation({ duration: Motion.FAST, curve: Curve.EaseOut })
    .borderRadius(29)
    .onClick((): void => {
      this.switchTab(index);
    })
    // 长按「便签」= 新建一条：列表页最常用的一步（点开→再点右上角 + 新建）压缩成一次长按。
    // 其它两个 Tab 的长按不赋予动作，免得出现「按了没反应」的困惑。
    .gesture(LongPressGesture().onAction((): void => {
      if (index === 1) {
        HapticService.confirm();
        this.openNewNote();
      }
    }))
  }
}
