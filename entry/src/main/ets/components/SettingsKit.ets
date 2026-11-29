import { uiFont } from '../service/AppearanceService';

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
  onSelect: (value: string) => void = (): void => {};

  build() {
    Row({ space: 2 }) {
      ForEach(this.options, (opt: string, index: number) => {
        Row() {
          Text(index < this.labels.length ? this.labels[index] : opt)
            .fontSize(12)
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

  build() {
    if (this.accent) {
      Row({ space: 8 }) {
        Column().width(3).height(15).backgroundColor('#10B981').borderRadius(2)
        Text(this.title).fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323')
      }
      .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 4 })
      .alignItems(VerticalAlign.Center)
      .accessibilityRole(AccessibilityRoleType.TEXT)
      .accessibilityText(this.title)
    } else {
      Text(this.title)
        .fontSize(12).fontColor('#8C8C8C')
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
