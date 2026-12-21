import { HapticService } from '../service/HapticService';
import { SettingRow, SettingsSectionTitle, SettingsDivider, SETTING_CARD_PAD_V, SETTING_CARD_GAP } from './SettingsKit';
import { ChipStore } from '../service/ChipStore';
import { QuickPrompt } from '../service/QuickPrompts';
import { Events } from '../common/Events';
import { WidgetService } from '../service/WidgetService';

/**
 * 「我的 → 个性化 → 系统设置」：与系统/设备能力相关的开关统一收在这里。
 *
 * 震动反馈、主页小胶囊、桌面卡片都在这页：前两个是手机能力与输入区快捷入口，
 * 后两个是「不打开应用也能用」的桌面入口 —— 都是改操作方式，不是外观。
 */
@Component
export struct SystemSettingsView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 点「震动反馈」进参数页；由 SettingsView 切换 panel */
  onOpenHaptic: () => void = (): void => {};
  /** 点「主页小胶囊」进编辑页；由 SettingsView 切换 panel */
  onOpenChips: () => void = (): void => {};
  /** 点某张桌面卡片进说明页；kind = 'note' | 'chip' */
  onOpenWidget: (kind: string) => void = (kind: string): void => {};
  /** 入口行副标题要显示当前档位，父组件或本页任一改动后都要刷新 */
  @StorageLink(HapticService.EVENT) @Watch('reload') hapticVersion: number = 0;
  /** 对话页长按改了胶囊（或本页删了），副标题的条数要跟着变 */
  @StorageLink(Events.CHIPS_CHANGED) @Watch('reloadChips') chipVersion: number = 0;
  /** 从桌面卡片点进来 / 加了一张卡片，回来时「已放桌面 N 张」要更新 */
  @StorageLink('settingsEnter') @Watch('reloadWidgets') settingsEnter: number = 0;
  @State hapticEnabled: boolean = true;
  @State hapticLevel: number = 2;
  @State chipCount: number = 0;
  @State formCount: number = 0;

  aboutToAppear(): void {
    this.reload();
    this.reloadChips();
    this.reloadWidgets();
  }

  reload(): void {
    HapticService.getEnabled().then((on: boolean): void => {
      this.hapticEnabled = on;
    }).catch((): void => {});
    HapticService.getLevel().then((lv: number): void => {
      this.hapticLevel = lv;
    }).catch((): void => {});
  }

  reloadChips(): void {
    ChipStore.load().then((list: QuickPrompt[]): void => {
      this.chipCount = list.length;
    }).catch((): void => {});
  }

  reloadWidgets(): void {
    WidgetService.countForms().then((n: number): void => {
      this.formCount = n;
    }).catch((): void => {});
  }

  private hapticSubtitle(): string {
    if (!this.hapticEnabled || this.hapticLevel <= 0) {
      return '已关闭';
    }
    const names: string[] = ['关闭', '轻柔', '标准', '强力'];
    return names[this.hapticLevel] + ' · 点进去调强弱';
  }

  private chipSubtitle(): string {
    if (this.chipCount === 0) {
      return '当前没有胶囊 · 点进去恢复或添加';
    }
    return this.chipCount + ' 只 · 拖动排序 · 直发 · 自定义';
  }

  private widgetSubtitle(size: string, what: string): string {
    if (this.formCount > 0) {
      return size + ' · ' + what + ' · 已放桌面 ' + String(this.formCount) + ' 张';
    }
    return size + ' · ' + what;
  }

  build() {
    // 不用 32 的 space：标题是 sibling 时，32 会同时叠在标题上方和下方，
    // 结果是「桌面卡片」上下各空一大块。间距改由标题自己的 padTop/padBottom 给（24 / 8）。
    Column({ space: 0 }) {
      Column({ space: 0 }) {
        SettingRow({
          icon: 'tune', title: '震动反馈', subtitle: this.hapticSubtitle(),
          onTap: (): void => { this.onOpenHaptic(); }
        })
        SettingsDivider()
        SettingRow({
          icon: 'note', title: '主页小胶囊', subtitle: this.chipSubtitle(),
          onTap: (): void => { this.onOpenChips(); }
        })
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
      .clip(true)

      // 分组标题其它子页一律走 SettingsSectionTitle（13 + 绿色竖条）。
      // 这里原来是一行 12 号的灰字、没有竖条，和「外观设置 / 联网搜索」并排看就是小一号的另一套。
      SettingsSectionTitle({ title: '桌面卡片', accent: true, padBottom: 8 })

      Column({ space: 0 }) {
        SettingRow({
          icon: 'note', title: '桌面便签卡（4×2）',
          subtitle: this.widgetSubtitle('4×2', '显示置顶/最近一条'),
          onTap: (): void => { this.onOpenWidget('note'); }
        })
        SettingsDivider()
        SettingRow({
          icon: 'send', title: '快捷提问卡（4×2）',
          subtitle: this.widgetSubtitle('4×2', '开关打开的，点了就发'),
          onTap: (): void => { this.onOpenWidget('chip'); }
        })
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
      .clip(true)

      // 原来这里还有一行「前三项改的都是操作方式：震动的强弱…」，等于把上面三行标题
      // 又念了一遍。删掉，页面到卡片为止。
    }
    .width('100%')
  }
}
