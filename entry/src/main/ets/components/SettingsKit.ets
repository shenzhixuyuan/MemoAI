import { AppearanceService, uiFont } from '../service/AppearanceService';
import { HapticService } from '../service/HapticService';
import { LineIcon } from './LineIcon';

/**
 * 设置页公共控件。
 *
 * 这些控件必须是独立 @Component，不能写成 @Builder：
 * @Builder 参数按值传递，父组件状态变化后 ArkUI 不会重新执行 builder 子树，
 * 会出现「数据已写入、界面停在旧选中项」。@Prop 单向同步才能点击即刷新。
 */

/**
 * 设置列表的统一留白（2026-12-12 用户反馈「分割之后列表项太紧凑，要统一距离」）。
 *
 * 之前每个页面各写各的：行内上下 2 / 5 / 8 / 10，卡片上下 0 / 2 / 6 / 10，
 * 加了分割线之后同一屏里有的行贴着线、有的行松 —— 看起来不是一套列表。
 * 现在只有一个来源：
 *
 * 2026-12-12 用户口径（按顺序落地，别再自行发挥）：
 *   1. 「我的」页那种行高就可以 → 行高 66 定死，不再往上加；
 *   2. 「界面太紧凑、毫无呼吸感」「我要加的就是这种间距」「比如 AI 的记忆页面」
 *      → 他说的是**列表项/卡片之间**的空隙，不是行高。卡片间距从 16 → 20 只差 4，
 *      肉眼几乎没变化，所以直接给到 32；
 *   3. 「有间距的地方就要统一」→ 同一层级的间距全站同值，不要再各页写散数。
 *
 * 现在只有三个值：
 * - `SETTING_GAP = 12`：行内上下（分割线两侧各 12，相邻两行 24）；
 * - `SETTING_CARD_GAP = 32`：卡片之间（AI 的记忆、系统设置这种一卡一项的列表）；
 * - `SETTING_SECTION_GAP = 24`：分组标题上方。
 * 行高 `SETTING_ROW_MIN_H = 66` = 12 + 42 + 12，与「我的」页入口行一致。
 *
 * 行左右一律 16（SettingRow 原来写 14，图标与标题和别的页面对不齐）。
 */
export const SETTING_GAP: number = 12;
export const SETTING_ROW_PAD_V: number = SETTING_GAP;
export const SETTING_ROW_MIN_H: number = 66;
export const SETTING_CARD_PAD_V: number = 4;
/**
 * 卡片与卡片之间。
 * 原来 8 / 12 / 14 混着写：同一屏里「系统设置」两卡 12、「关于」品牌头 12、
 * 「服务商管理」卡片 14，并排看就是在跳。现在与行内留白同值（20）。
 */
export const SETTING_CARD_GAP: number = 32;
/** 分组标题上方：比卡片间距略松一点，标题才不像上一组的尾巴 */
export const SETTING_SECTION_GAP: number = 24;

/** 分段选择器：外观设置 / 播放音色共用 */
@Component
export struct SegmentedControl {
  /** 「界面字体」：界面文字统一跟随它（副标题除外），换一次全站生效 */
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop options: string[] = [];
  @Prop labels: string[] = [];
  @Prop selected: string = '';
  /** >0 时按「基准 12 × textScale」取字号；0 表示保持固定 12（其它页面维持原样） */
  @Prop textScale: number = 0;
  onSelect: (value: string) => void = (): void => {};

  build() {
    Row({ space: 2 }) {
      ForEach(this.options, (opt: string, index: number) => {
        Row() {
          Text(index < this.labels.length ? this.labels[index] : opt)
            .fontSize(this.textScale > 0 ? Math.round(12 * this.textScale) : 12)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontWeight(this.selected === opt ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.selected === opt ? '#2E5F43' : '#8C8C8C')
            .fontFamily(this.interfaceFont)
            .width('100%')
            .textAlign(TextAlign.Center)
        }
        .height(30)
        .layoutWeight(1)
        .borderRadius(8)
        .backgroundColor(this.selected === opt ? '#ECFDF5' : '#FFFFFF')
        .accessibilityRole(AccessibilityRoleType.RADIO)
        .accessibilityText((index < this.labels.length ? this.labels[index] : opt) +
          (this.selected === opt ? '，已选中' : ''))
        .onClick((): void => {
          HapticService.tap();
          this.onSelect(opt);
        })
      }, (opt: string, index: number) => String(index) + '_' + opt)
    }
    .width('100%').height(36)
    .accessibilityLevel('no')
    .padding(3)
    .backgroundColor('#FFFFFF')
    .borderRadius(10)
    .border({ width: 1, color: '#E5E5E5' })
  }
}

/** 一行设置：左标签 + 右分段控件。labelSize 由调用方决定是否跟随设置页字号缩放 */
@Component
export struct OptionRow {
  /** 「界面字体」：界面文字统一跟随它（副标题除外），换一次全站生效 */
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop label: string = '';
  @Prop labelSize: number = 14;
  @Prop textScale: number = 0;
  @Prop options: string[] = [];
  @Prop labels: string[] = [];
  @Prop selected: string = '';
  onSelect: (value: string) => void = (): void => {};

  build() {
    Row({ space: 10 }) {
      Text(this.label)
        .fontSize(this.labelSize).fontColor('#232323').maxLines(1)
        .fontFamily(this.interfaceFont)
        .flexShrink(0)
      Row() {
        SegmentedControl({
          options: this.options,
          labels: this.labels,
          selected: this.selected,
          textScale: this.textScale,
          onSelect: this.onSelect
        })
      }
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center)
      .accessibilityLevel('no')
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .accessibilityLevel('no')
  }
}

/**
 * 分组标题。
 * accent=true：绿色竖条 + 深色 13fp（外观设置页）；
 * accent=false：浅灰 12fp（音色 / 命令速查页）。
 */
@Component
export struct SettingsSectionTitle {
  /** 「界面字体」：界面文字统一跟随它（副标题除外），换一次全站生效 */
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop title: string = '';
  @Prop accent: boolean = false;
  /** >0 时按「基准 13 × textScale」取字号；0 表示沿用设置页统一缩放 */
  @Prop textScale: number = 0;
  /**
   * 标题自身的上留白。
   * 默认 SETTING_SECTION_GAP：页面的容器不带 space 时，靠它把标题和上一张卡分开。
   * 页面容器已经带 SETTING_CARD_GAP（32）时**必须传 0** —— 否则 32 + 24 = 56，
   * 就是「桌面卡片」标题上下各空一大块的那个 bug。
   */
  @Prop padTop: number = SETTING_SECTION_GAP;
  /** 标题到下面这张卡的距离。同一容器带 space 时，卡前还会再叠 space，所以这里只给小的 */
  @Prop padBottom: number = 4;
  /** 同 SettingRow：常驻标题也要响应外观变更 */
  @StorageLink(AppearanceService.VERSION_KEY) @Watch('syncTextScale') appearanceVersion: number = 0;
  @State ownScale: number = 1;

  aboutToAppear(): void {
    this.ownScale = AppearanceService.currentScale();
  }

  syncTextScale(): void {
    this.ownScale = AppearanceService.currentScale();
  }

  private effectiveScale(): number {
    return this.textScale > 0 ? this.textScale : this.ownScale;
  }

  build() {
    if (this.accent) {
      Row({ space: 8 }) {
        Column().width(3).height(15).backgroundColor('#10B981').borderRadius(2)
        Text(this.title)
          .fontSize(Math.round(13 * this.effectiveScale()))
          .fontWeight(FontWeight.Medium).fontColor('#232323')
          .fontFamily(this.interfaceFont)
      }
      .width('100%').padding({ left: 16, right: 16, top: this.padTop, bottom: this.padBottom })
      .alignItems(VerticalAlign.Center)
      .accessibilityRole(AccessibilityRoleType.TEXT)
      .accessibilityText(this.title)
    } else {
      Text(this.title)
        .fontSize(Math.round(12 * this.effectiveScale())).fontColor('#8C8C8C')
        .width('100%').padding({ left: 16, right: 16, top: this.padTop, bottom: this.padBottom })
        .accessibilityRole(AccessibilityRoleType.TEXT)
    }
  }
}

/**
 * 可折叠分组头（2026-12-13 新增）。
 *
 * 用在「一页里配置很长、结论只有几条」的页面（信息源页）：
 * 头行常驻 —— 标题 + 数量 + 一句说明 + 箭头，点一下展开内容，再点收起。
 * 展开态箭头朝下（从 › 转 90°），收起时朝右，和页面里其它 › 的含义一致：
 * 「朝右 = 还有东西没展开 / 还能进去」，不会让人误以为它是个跳转入口。
 *
 * 折叠状态由父页面持有（@State 数组），组件本身不存 ——
 * 这样父页面能在「还没有源」时默认展开目录、有源之后默认全收起。
 */
@Component
export struct SettingFoldHeader {
  /** 「界面字体」：界面文字统一跟随它 */
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop title: string = '';
  /** 左侧图标名（1.27）：空串不画；画法与 SettingRow 的图标块一致 */
  @Prop icon: string = '';
  /** 右侧小胶囊：数量 / 状态（空字符串不画） */
  @Prop badge: string = '';
  @Prop subtitle: string = '';
  @Prop expanded: boolean = false;
  onTap: () => void = (): void => {};

  /** 常驻组件自己订阅外观变更（同 SettingRow：只靠父重绘不会重算字号） */
  @StorageLink(AppearanceService.VERSION_KEY) @Watch('syncTextScale') appearanceVersion: number = 0;
  @State ownScale: number = 1;

  aboutToAppear(): void {
    this.ownScale = AppearanceService.currentScale();
  }

  syncTextScale(): void {
    this.ownScale = AppearanceService.currentScale();
  }

  build() {
    Row({ space: 12 }) {
      if (this.icon.length > 0) {
        Row() {
          LineIcon({ name: this.icon, color: '#059669', iconSize: 19, filled: false })
        }
        .width(36).height(36).borderRadius(11).justifyContent(FlexAlign.Center)
        .backgroundColor('#ECFDF5').flexShrink(0)
        .accessibilityLevel('no')
      }

      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(this.title)
            .fontSize(uiFont(15)).fontWeight(FontWeight.Medium).lineHeight(uiFont(21))
            .fontColor('#232323').fontFamily(this.interfaceFont).maxLines(1)
          if (this.badge.length > 0) {
            Text(this.badge)
              .fontSize(uiFont(10)).fontColor('#8C8C8C')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor('#F2F4F3').borderRadius(6).flexShrink(0)
          }
        }
        .alignItems(VerticalAlign.Center)

        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(18))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      Text('›').fontSize(uiFont(20)).fontColor('#C9C9C9').flexShrink(0)
        .rotate({ angle: this.expanded ? 90 : 0 })
        .animation({ duration: 120, curve: Curve.FastOutSlowIn })
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(this.title + (this.badge.length > 0 ? '，' + this.badge : '') +
      (this.expanded ? '，已展开' : '，已收起'))
    .onClick((): void => {
      HapticService.tap();
      this.onTap();
    })
  }
}

/** 行间极细分割线（0.5vp 浅灰），纯装饰 */
@Component
export struct SettingsDivider {
  /**
   * 额外的上下留白。
   * 普通行间线给 0 —— 两侧的行各自带 12 的 padding，间距已经够了；
   * 同一张卡里「换一组内容」的分界（头像组 → 照片组、昵称组 → 写入记忆）给 4，让分组更明显。
   */
  @Prop spacing: number = 0;

  build() {
    Divider()
      .color('#F0F0F0')
      .strokeWidth(0.5)
      .margin({ left: 16, right: 16, top: this.spacing, bottom: this.spacing })
      .accessibilityLevel('no')
  }
}

/**
 * 设置页里的「动作按钮」（2026-12-12 新增）。
 *
 * 起因：角色设置页那两行「写入记忆 / 撤销写入记忆」看着像列表项，实际是按钮 ——
 * 一行左文字右注释、点整行，夹在真正的列表项中间，看不出哪个能点、哪个是说明。
 * 现在统一成胶囊按钮：`primary` 浅绿底深绿字、`danger` 浅红底红字，
 * 高度 / 圆角 / 字重与「对话照片」那两颗小按钮同一套，全站再有动作按钮就复用它。
 */
@Component
export struct SettingButton {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop label: string = '';
  /** primary：主操作（浅绿）；danger：破坏性操作（浅红） */
  @Prop tone: string = 'primary';
  /** 关掉时变灰且不响应点击（例如「撤销」在没写入时） */
  @Prop active: boolean = true;
  onTap: () => void = (): void => {};

  private textColor(): string {
    if (!this.active) {
      return '#B3B3B3';
    }
    return this.tone === 'danger' ? '#C0584A' : '#059669';
  }

  private bgColor(): string {
    if (!this.active) {
      return '#F2F4F3';
    }
    return this.tone === 'danger' ? '#FDF0EE' : '#ECFDF5';
  }

  build() {
    Row() {
      Text(this.label)
        .fontSize(uiFont(14)).fontColor(this.textColor()).fontFamily(this.interfaceFont)
        .fontWeight(FontWeight.Medium).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%').height(42)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.bgColor()).borderRadius(12)
    .opacity(this.active ? 1 : 0.75)
    .accessibilityText(this.label)
    .onClick((): void => {
      if (!this.active) {
        return;
      }
      HapticService.tap();
      this.onTap();
    })
  }
}

/** 设置入口行：图标砖 + 标题/副标题 + 箭头。独立组件，副标题（如「3 份 · 今天 00:30」）变化能实时刷新 */
@Component
export struct SettingRow {
  /** 「界面字体」：界面文字统一跟随它（副标题除外），换一次全站生效 */
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop icon: string = 'link';
  @Prop title: string = '';
  @Prop subtitle: string = '';
  onTap: () => void = (): void => {};

  /**
   * 常驻组件必须自己订阅外观变更。
   * 只靠父组件重绘不够：本组件的 @Prop（标题/副标）没变时不会重建，
   * build 里的 uiFont() 也不会重新执行 —— 调完正文字号回到设置首页，这一行仍是旧字号。
   */
  @StorageLink(AppearanceService.VERSION_KEY) @Watch('syncTextScale') appearanceVersion: number = 0;
  @State textScale: number = 1;
  /**
   * 按压态自己管，不用 stateStyles。
   * 实测：点一行进入子页（整页覆盖）再返回，stateStyles 的 pressed 停在按下色不复位，
   * 那两行会一直带着浅灰底，看着像「选中」了。手动在 Down/Up/Cancel 与 onClick 里复位才可靠。
   */
  @State pressed: boolean = false;

  aboutToAppear(): void {
    this.textScale = AppearanceService.currentScale();
  }

  syncTextScale(): void {
    this.textScale = AppearanceService.currentScale();
  }

  private f(n: number): number {
    return Math.round(n * this.textScale);
  }

  build() {
    Row({ space: 12 }) {
      Row() {
        // 统一线性图标：实心版（ic_*_fill）在真机上 colorFilter 不生效，会渲染成纯黑块，
        // 与「外观设置 / 关于」的绿色线性图标并排时割裂。所有入口一律走线性版。
        LineIcon({
          name: this.icon,
          color: '#059669',
          iconSize: 19,
          filled: false
        })
      }
      .width(36).height(36).borderRadius(11)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#ECFDF5')
      .accessibilityLevel('no')

      Column({ space: 3 }) {
        Text(this.title).fontSize(this.f(15)).fontWeight(FontWeight.Medium).lineHeight(this.f(21))
          .fontColor('#232323')
          .fontFamily(this.interfaceFont)
          .accessibilityRole(AccessibilityRoleType.TEXT)
        // 副标题一律单行：折成两行会把右侧箭头顶到整块的垂直中点，
        // 与标题不在同一视线上，看起来就是「箭头没对齐」。
        Text(this.subtitle).fontSize(this.f(12)).fontColor('#8C8C8C').lineHeight(this.f(18))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .accessibilityRole(AccessibilityRoleType.TEXT)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      .accessibilityRole(AccessibilityRoleType.TEXT)
      .accessibilityLevel('no')

      Text('›').fontSize(this.f(20)).fontColor('#C9C9C9')
        .accessibilityRole(AccessibilityRoleType.TEXT).accessibilityLevel('no')
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    // 按下反馈：整行压一层极浅的绿灰。原来点下去毫无回应，
    // 加上子页转场后如果按下无反馈，会有「点了没反应、过一会儿才跳页」的错觉。
    .backgroundColor(this.pressed ? '#F4F7F5' : Color.Transparent)
    .onTouch((event: TouchEvent): void => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityLevel('yes')
    .accessibilityText(this.title + (this.subtitle.length > 0 ? '，' + this.subtitle : ''))
    .onClick((): void => {
      this.pressed = false;
      HapticService.tap();
      this.onTap();
    })
  }
}

/**
 * 子页返回按钮。
 *
 * 2026-12-04 用户反馈：「‹ 和标题挤在一起，看着像一个整体文本，点返回有误触的压迫感」。
 * 三处一起改，缺一个都不成立：
 *
 * 1) **间距**：图标盒右侧留 `gap`（默认 14vp）。原来只靠父 Row 的 `space: 8`，
 *    而 `‹` 字形本身有 6~8vp 的左右边距，视觉上只剩 10vp 出头，缩放后更挤。
 * 2) **垂直居中**：图标盒固定 44 高 + 父 Row 显式 `alignItems(VerticalAlign.Center)`，
 *    标题字号随外观变化时，两者的中线始终重合。
 * 3) **热区**：图标本体 28×44，用 `responseRegion` 把可点范围扩到 48×48。
 *    不能直接把盒子做成 48 宽 —— 那会把标题整体右移 24vp，顶部左对齐全乱；
 *    responseRegion 只扩点击范围，不参与布局。
 */
@Component
export struct BackButton {
  /** 图标字号，由父组件按当前外观字号现算传入（各页面 scaling 来源不同） */
  @Prop iconSize: number = 26;
  /** 图标盒与右侧标题的水平间距 */
  @Prop gap: number = 14;
  onTap: () => void = (): void => {};

  build() {
    Row() {
      Text('‹').fontSize(this.iconSize).fontColor('#059669')
    }
    .width(28).height(44)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .margin({ right: this.gap })
    // 热区 48×48：向左多盖 10vp 吃掉页边距，上下各外扩 2vp，视觉尺寸不变
    .responseRegion({ x: -10, y: -2, width: 48, height: 48 })
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText('返回')
    .onClick((): void => { this.onTap(); })
  }
}
