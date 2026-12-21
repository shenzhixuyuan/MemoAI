/**
 * 联网搜索三档选择器（关闭 / 自动 / 每条）。
 *
 * 为什么单独抽成组件：「+」菜单和设置页「联网搜索」都要放同一组选项，
 * 而且要联动 —— 两边都只读写 WebSearchService 里的 mode 与 VERSION_KEY，
 * 自己不发状态。文案也从 service 里取，避免两处写出「自动」「智能」两套叫法。
 *
 * 选中块用白底而不是绿底：这个控件生长在浅灰面板上，白块最像系统分段控件，
 * 也不会和下面那个深绿色的「保存」按钮抢注意力。
 */
import { WebSearchService, SEARCH_MODE_IDS } from '../service/WebSearchService';
import { HapticService } from '../service/HapticService';

@Component
export struct SearchModeTabs {
  @Prop mode: string = 'off';
  @Prop compact: boolean = false;
  @Prop disabled: boolean = false;
  onPick: (mode: string) => void = (): void => {};

  build() {
    Row({ space: 2 }) {
      ForEach(SEARCH_MODE_IDS, (id: string) => {
        Text(WebSearchService.modeLabel(id))
          .fontSize(this.compact ? 12 : 13)
          .fontWeight(this.mode === id ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.mode === id ? '#2E5F43' : '#7C8A82')
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .height(this.compact ? 30 : 34)
          .borderRadius(8)
          .backgroundColor(this.mode === id ? '#FFFFFF' : '#00000000')
          .shadow(this.mode === id
            ? { radius: 4, color: '#0F000000', offsetX: 0, offsetY: 1 }
            : { radius: 0, color: '#00000000', offsetX: 0, offsetY: 0 })
          .accessibilityRole(AccessibilityRoleType.RADIO)
          .accessibilityText('联网搜索：' + WebSearchService.modeLabel(id) +
            (this.mode === id ? '，已选中' : ''))
          .onClick((): void => {
            if (!this.disabled && this.mode !== id) {
              HapticService.tap();
              this.onPick(id);
            }
          })
      }, (id: string) => id + '_' + (this.mode === id ? '1' : '0') + (this.compact ? 'c' : 'n'))
    }
    .width('100%')
    .padding(2)
    .borderRadius(10)
    .backgroundColor('#F1F4F2')
    .border({ width: 0.5, color: '#E6EAE7' })
    .opacity(this.disabled ? 0.45 : 1)
  }
}
