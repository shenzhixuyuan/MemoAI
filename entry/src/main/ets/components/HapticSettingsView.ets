import {
  HapticService, HAPTIC_LEVEL_NAMES, HAPTIC_LEVEL_HINTS
} from '../service/HapticService';
import { uiFont } from '../service/AppearanceService';
import { LineIcon } from './LineIcon';
import {
  SettingsDivider, SETTING_ROW_PAD_V, SETTING_ROW_MIN_H, SETTING_CARD_PAD_V, SETTING_CARD_GAP } from './SettingsKit';

/**
 * 一档震感。必须是独立 @Component：
 * @Builder 按值传参时父组件状态变化不会重绘，点档位会出现「数据变了但勾选没动」。
 */
@Component
struct HapticLevelRow {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop index: number = 0;
  @Prop name: string = '';
  @Prop hint: string = '';
  @Prop selected: boolean = false;
  onTap: () => void = (): void => {};

  build() {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        // 字号与 SettingRow 对齐（15 / 12）并按外观设置缩放：这一页原来写死 14 / 11，
        // 和上面那张「震动反馈」卡（SettingRow 的 15 / 12）差一号，同一屏里两种字号。
        Text(this.name)
          .fontSize(uiFont(15))
          .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.selected ? '#2E5F43' : '#232323')
        Text(this.hint).fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(18))
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      Stack() {
        if (this.selected) {
          Column().width(10).height(10).borderRadius(5).backgroundColor('#10B981')
        }
      }
      .width(20).height(20).borderRadius(10)
      .border({ width: 1.5, color: this.selected ? '#10B981' : '#D6DBD8' })
    }
    .width('100%')
    .constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => { this.onTap(); })
  }
}

/**
 * 震动反馈参数页。
 *
 * 核心是「点一下就震给你摸」：档位选中时立刻试听，否则用户只能靠猜 ——
 * 震动强弱这种主观量，看文字描述是选不准的。
 */
@Component
export struct HapticSettingsView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @State hapticOn: boolean = true;
  @State level: number = 2;
  @StorageLink(HapticService.EVENT) @Watch('reload') hapticVersion: number = 0;

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    HapticService.getEnabled().then((on: boolean): void => {
      this.hapticOn = on;
    }).catch((): void => {});
    HapticService.getLevel().then((lv: number): void => {
      this.level = lv;
    }).catch((): void => {});
  }

  private async toggle(on: boolean): Promise<void> {
    this.hapticOn = on;
    await HapticService.setEnabled(on);
    if (on) {
      HapticService.preview(this.level);
    }
  }

  private async pick(level: number): Promise<void> {
    this.level = level;
    await HapticService.setLevel(level);
    // 选中即试听：即使总开关是关的，也震一下让用户摸到这一档多重
    HapticService.preview(level);
  }

  build() {
    Column({ space: SETTING_CARD_GAP }) {
      // 总开关：关掉之后下面档位照旧保留，只是都不触发
      Row({ space: 10 }) {
        Row() {
          LineIcon({ name: 'tune', color: '#059669', iconSize: 19, filled: false })
        }
        .width(36).height(36).borderRadius(11).justifyContent(FlexAlign.Center)
        .backgroundColor('#ECFDF5').flexShrink(0)
        Column({ space: 3 }) {
          Text('震动反馈')
            .fontSize(uiFont(15)).fontWeight(FontWeight.Medium)
            .lineHeight(uiFont(21)).fontColor('#232323').fontFamily(this.interfaceFont)
          Text(this.hapticOn ? '点按钮、拨开关、长按说话、发送时会轻轻震一下'
            : '已关闭：所有操作都不再震动')
            .fontSize(uiFont(12)).lineHeight(uiFont(18)).fontColor('#8C8C8C')
        }
        .layoutWeight(1).alignItems(HorizontalAlign.Start)
        Toggle({ type: ToggleType.Switch, isOn: this.hapticOn })
          .selectedColor('#10B981')
          .onChange((on: boolean): void => { this.toggle(on); })
      }
      .width('100%').padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
      .alignItems(VerticalAlign.Center)

      // 档位：四选一，点哪档立刻震哪档
      Column() {
        ForEach([1, 2, 3], (lv: number) => {
          HapticLevelRow({
            index: lv,
            name: HAPTIC_LEVEL_NAMES[lv],
            hint: HAPTIC_LEVEL_HINTS[lv],
            selected: this.level === lv,
            onTap: (): void => { this.pick(lv); }
          })
          if (lv < 3) {
            SettingsDivider()
          }
        }, (lv: number) => 'haptic_lv_' + String(lv))
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
      .clip(true)
    }
    .width('100%')
  }
}
