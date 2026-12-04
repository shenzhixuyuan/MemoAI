import { AppearanceService, uiFont } from '../service/AppearanceService';
import { LineIcon } from './LineIcon';

/**
 * 设置页公共控件。
 *
 * 这些控件必须是独立 @Component，不能写成 @Builder：
 * @Builder 参数按值传递，父组件状态变化后 ArkUI 不会重新执行 builder 子树，
 * 会出现「数据已写入、界面停在旧选中项」。@Prop 单向同步才能点击即刷新。
 */

/** 分段选择器：外观设置 / 播放音色共用 */
@Component
export struct SegmentedControl {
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
        .onClick((): void => { this.onSelect(opt); })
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
    .width('100%').constraintSize({ minHeight: 46 })
    .padding({ left: 16, right: 16, top: 5, bottom: 5 })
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
  @Prop title: string = '';
  @Prop accent: boolean = false;
  /** >0 时按「基准 13 × textScale」取字号；0 表示沿用设置页统一缩放 */
  @Prop textScale: number = 0;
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
      }
      .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 4 })
      .alignItems(VerticalAlign.Center)
      .accessibilityRole(AccessibilityRoleType.TEXT)
      .accessibilityText(this.title)
    } else {
      Text(this.title)
        .fontSize(Math.round(12 * this.effectiveScale())).fontColor('#8C8C8C')
        .width('100%').padding({ left: 16, right: 16, top: 14, bottom: 2 })
        .accessibilityRole(AccessibilityRoleType.TEXT)
    }
  }
}

/** 行间极细分割线（0.5vp 浅灰），纯装饰 */
@Component
export struct SettingsDivider {
  build() {
    Divider()
      .color('#F0F0F0')
      .strokeWidth(0.5)
      .margin({ left: 16, right: 16 })
      .accessibilityLevel('no')
  }
}

/** 设置入口行：图标砖 + 标题/副标题 + 箭头。独立组件，副标题（如「3 份 · 今天 00:30」）变化能实时刷新 */
@Component
export struct SettingRow {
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
    .width('100%').padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityLevel('yes')
    .accessibilityText(this.title + (this.subtitle.length > 0 ? '，' + this.subtitle : ''))
    .onClick((): void => { this.onTap(); })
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
