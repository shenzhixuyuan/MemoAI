import {
  AppearanceConfig, AppearanceService,
  FONT_SIZE_MIN, FONT_SIZE_MAX, LINE_HEIGHT_MIN, LINE_HEIGHT_MAX, PARA_MIN, PARA_MAX
} from '../service/AppearanceService';
import { OptionRow, SettingsDivider, SettingsSectionTitle } from './SettingsKit';

/** 现代风格开关：44×26 胶囊 + 18 白点，开启绿底右移（同样必须是组件，builder 不刷新） */
@Component
struct SwitchChip {
  @Prop on: boolean = false;
  onChange: (value: boolean) => void = (): void => {};

  build() {
    Row() {
      Column()
        .width(18).height(18).borderRadius(9)
        .backgroundColor('#FFFFFF')
        .shadow({ radius: 2, color: '#1A000000', offsetY: 1 })
    }
    .width(44).height(26)
    .padding(4)
    .borderRadius(13)
    .backgroundColor(this.on ? '#10B981' : '#E3E7E5')
    .justifyContent(this.on ? FlexAlign.End : FlexAlign.Start)
    .animation({ duration: 180, curve: Curve.EaseOut })
    .onClick((): void => { this.onChange(!this.on); })
  }
}

/** 字体行：右侧文案会随导入状态变化，因此也必须是组件 */
@Component
struct FontValueRow {
  @Prop label: string = '';
  @Prop familyName: string = '';
  @Prop kind: string = 'body';
  /** 字号缩放系数由父组件按当前正文字号算好传进来。
   *  不能在子组件里直接调 uiFont()：子组件的 @Prop 没变化时不会重建，
   *  内部的 uiFont() 也就不会重新执行 —— 这正是「调正文字号只有部分文字变大」的原因。 */
  @Prop textScale: number = 1;
  onImport: (kind: string) => void = (): void => {};
  onReset: (kind: string) => void = (): void => {};

  private f(n: number): number {
    return Math.round(n * this.textScale);
  }

  build() {
    Row({ space: 4 }) {
      Text(this.label).fontSize(this.f(14)).fontColor('#232323').flexShrink(0)
      Blank()
      if (this.familyName.length > 0) {
        Row() {
          Text('恢复').fontSize(this.f(12)).fontColor('#8C8C8C')
        }
        .height(44).constraintSize({ minWidth: 44 }).padding({ left: 6, right: 6 })
        .justifyContent(FlexAlign.Center)
        .onClick((): void => { this.onReset(this.kind); })
      }
      Row() {
        Text(this.familyName.length > 0 ? '更换' : (this.kind === 'body' ? '系统' : '跟随系统'))
          .fontSize(this.f(12)).fontColor('#059669')
      }
      .height(44).constraintSize({ minWidth: 56 }).padding({ left: 6, right: 6 })
      .justifyContent(FlexAlign.Center)
      .onClick((): void => { this.onImport(this.kind); })
      Text('›').fontSize(this.f(18)).fontColor('#C9C9C9').width(12).textAlign(TextAlign.Center)
    }
    .width('100%').constraintSize({ minHeight: 48 })
    .padding({ left: 16, right: 16, top: 2, bottom: 2 })
    .alignItems(VerticalAlign.Center)
  }
}

/** 步进器里的 ± 圆角键。必须是独立 @Component：@Builder 参数按值传递，
 *  到达边界时 canMinus/canPlus 变化不会重刷子树，按钮就不会变灰。 */
@Component
struct StepperKey {
  // 属性名不能叫 enabled：与 CustomComponent 基类的 enabled() 冲突（10505001）
  @Prop sign: string = '-';
  @Prop active: boolean = true;
  @Prop textScale: number = 1;
  onTap: () => void = (): void => {};

  build() {
    Row() {
      Text(this.sign).fontSize(Math.round(19 * this.textScale))
        .fontColor(this.active ? '#2E5F43' : '#CFCFCF')
    }
    .width(34).height(28).justifyContent(FlexAlign.Center)
    .borderRadius(8)
    .backgroundColor(this.active ? '#F2F6F4' : '#FBFCFC')
    .stateStyles({ pressed: { .backgroundColor(this.active ? '#E4EDE8' : '#FBFCFC') } })
    .onClick((): void => {
      if (this.active) { this.onTap(); }
    })
  }
}

/**
 * 数值步进行：左标签 + 右侧 [- 数值 +]。
 *
 * 2026-12-03 修订：步进器改为「卡片式」——外框和同页的 SegmentedControl 完全同构
 * （白底 / 1vp #E5E5E5 描边 / 10vp 圆角 / 3vp 内边距），± 变成框内的浅色圆角键，
 * 不再是三个各自独立的灰块，和「显示模式」「列表视图」这些控件看起来是同一套语言。
 * 中间数值固定最小宽度、居中，点 ± 时数字变化不会把按钮推来推去。
 */
@Component
struct StepperRow {
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop unit: string = '';
  @Prop canMinus: boolean = true;
  @Prop canPlus: boolean = true;
  @Prop textScale: number = 1;
  onMinus: () => void = (): void => {};
  onPlus: () => void = (): void => {};

  private f(n: number): number {
    return Math.round(n * this.textScale);
  }

  build() {
    Row({ space: 8 }) {
      Text(this.label).fontSize(this.f(14)).fontColor('#232323').layoutWeight(1).maxLines(1)

      // 外框：与 SegmentedControl 同一套卡片式外壳
      Row({ space: 2 }) {
        StepperKey({
          sign: '-', active: this.canMinus, textScale: this.textScale,
          onTap: (): void => { this.onMinus(); }
        })

        Row({ space: 1 }) {
          Text(this.value)
            .fontSize(this.f(15)).fontWeight(FontWeight.Medium).fontColor('#232323')
            .textAlign(TextAlign.Center)
          if (this.unit.length > 0) {
            Text(this.unit).fontSize(this.f(10)).fontColor('#9A9A9A')
          }
        }
        .constraintSize({ minWidth: 56 })
        .height(28)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)

        StepperKey({
          sign: '+', active: this.canPlus, textScale: this.textScale,
          onTap: (): void => { this.onPlus(); }
        })
      }
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)
      .height(36)
      .padding(3)
      .backgroundColor('#FFFFFF')
      .borderRadius(10)
      .border({ width: 1, color: '#E5E5E5' })
    }
    .width('100%').constraintSize({ minHeight: 46 })
    .padding({ left: 16, right: 16, top: 5, bottom: 5 })
    .alignItems(VerticalAlign.Center)
  }
}

/** 开关行：左侧两行文字自适应剩余宽度，开关垂直居中 */
@Component
struct SwitchRow {
  @Prop label: string = '';
  @Prop subtitle: string = '';
  @Prop on: boolean = false;
  @Prop textScale: number = 1;
  onChange: (value: boolean) => void = (): void => {};

  private f(n: number): number {
    return Math.round(n * this.textScale);
  }

  build() {
    Row({ space: 12 }) {
      Column({ space: 3 }) {
        Text(this.label).fontSize(this.f(14)).fontColor('#232323').lineHeight(this.f(20))
        Text(this.subtitle).fontSize(this.f(11)).fontColor('#9A9A9A').lineHeight(this.f(16))
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      SwitchChip({ on: this.on, onChange: this.onChange })
    }
    .width('100%').constraintSize({ minHeight: 54 })
    .padding({ left: 16, right: 16, top: 8, bottom: 10 })
    .alignItems(VerticalAlign.Center)
  }
}

/**
 * 外观设置：界面 + 对话排版两组，一张白卡 + 左标签右控件。
 *
 * 2026-11-28 修订：
 * 1) 右侧溢出 —— 旧实现给分段控件写死 width(236)，标签 + 间距 + 236 超过卡片内容宽，
 *    Row 不会收缩，控件右边缘直接顶到卡片边框外（布局树实测 1206 vs 卡片 1152）。
 *    现在控件用 layoutWeight(1) 吃剩余宽度，内部选项再 layoutWeight(1) 均分，物理上不可能溢出。
 * 2) 点击不刷新 —— 旧实现用 @Builder 传参渲染控件，@Builder 参数是值传递，父状态变化后
 *    子树不会重新执行（数据库已写入、界面停在旧选中项）。现在这些行全部是独立 @Component，
 *    @Prop 单向同步，点击即刷新。
 *
 * 2026-11-29 修订：
 * 3) 「正文字号」4 个固定档改为 [- 数值 +] 连续调节（13~30），点 ±1 时中间数字同步变化。
 * 4) 行距 / 段间距 / 正文宽度由「紧凑·舒适·宽松」改为具体数值，同样是 [- 数值 +]。
 * 5) 分组「阅读排版」改名「对话排版」，页脚说明同步。
 */
@Component
export struct AppearanceSettingsView {
  @State config: AppearanceConfig = {
    displayMode: 'system', interfaceFont: '', listView: 'card', immersiveStatus: false,
    bodyFont: '', bodyFontSize: 17, lineHeight: 1.6, paragraphSpacing: 10, bodyWidth: 75
  };

  aboutToAppear(): void {
    AppearanceService.get().then((c: AppearanceConfig): void => {
      this.config = c;
    });
  }

  /** 复制一份再改，保证 @State 拿到新引用，界面一定刷新 */
  private clone(): AppearanceConfig {
    const c: AppearanceConfig = this.config;
    return {
      displayMode: c.displayMode,
      interfaceFont: c.interfaceFont,
      listView: c.listView,
      immersiveStatus: c.immersiveStatus,
      bodyFont: c.bodyFont,
      bodyFontSize: c.bodyFontSize,
      lineHeight: c.lineHeight,
      paragraphSpacing: c.paragraphSpacing,
      bodyWidth: c.bodyWidth
    };
  }

  private async persist(): Promise<void> {
    await AppearanceService.save(this.config);
  }

  private async setDisplayMode(mode: string): Promise<void> {
    const next: AppearanceConfig = this.clone();
    next.displayMode = mode;
    this.config = next;
    AppearanceService.applyDisplayMode(mode);
    await this.persist();
  }

  private async setListView(mode: string): Promise<void> {
    const next: AppearanceConfig = this.clone();
    next.listView = mode;
    this.config = next;
    await this.persist();
  }

  private async setImmersive(on: boolean): Promise<void> {
    const next: AppearanceConfig = this.clone();
    next.immersiveStatus = on;
    this.config = next;
    await AppearanceService.applyImmersive(on);
    await this.persist();
  }

  /** 导入字体：正文字体 / 界面字体 */
  private async importFont(kind: 'body' | 'interface'): Promise<void> {
    try {
      const uiContext = this.getUIContext();
      const familyName: string = await AppearanceService.pickAndRegisterFont(kind,
        (name: string, path: string): void => {
          uiContext.getFont().registerFont({
            familyName: name,
            familySrc: 'file://' + path
          });
        });
      if (familyName.length === 0) {
        return; // 用户取消
      }
      const next: AppearanceConfig = this.clone();
      if (kind === 'body') {
        next.bodyFont = familyName;
      } else {
        next.interfaceFont = familyName;
      }
      this.config = next;
      await this.persist();
      this.getUIContext().getPromptAction().showToast({ message: '字体已导入', duration: 1500 });
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({
        message: '导入失败：' + (e as Error).message, duration: 2000
      });
    }
  }

  private async resetFont(kind: 'body' | 'interface'): Promise<void> {
    const next: AppearanceConfig = this.clone();
    if (kind === 'body') {
      next.bodyFont = '';
    } else {
      next.interfaceFont = '';
    }
    this.config = next;
    await this.persist();
    this.getUIContext().getPromptAction().showToast({ message: '已恢复系统字体', duration: 1200 });
  }

  /** 字号 ±1：中间数值同步变化，到 13 / 30 时按钮置灰 */
  private async stepFontSize(delta: number): Promise<void> {
    const next: AppearanceConfig = this.clone();
    next.bodyFontSize = AppearanceService.clampFontSize(next.bodyFontSize + delta);
    this.config = next;
    await this.persist();
  }

  /** 行距 ±0.1 倍 */
  private async stepLineHeight(delta: number): Promise<void> {
    const next: AppearanceConfig = this.clone();
    next.lineHeight = AppearanceService.clampLineHeight(
      Math.round((next.lineHeight + delta) * 10) / 10);
    this.config = next;
    await this.persist();
  }

  /** 段间距 ±2vp */
  private async stepParagraph(delta: number): Promise<void> {
    const next: AppearanceConfig = this.clone();
    next.paragraphSpacing = AppearanceService.clampParagraph(next.paragraphSpacing + delta);
    this.config = next;
    await this.persist();
  }

  /**
   * 当前字号对应的缩放系数：直接由 config 现算，不等 persist() 里模块级 uiScale 更新。
   * 否则点一次 ± 会先按旧比例渲染一帧，视觉上是"点了没反应、再点才变"。
   */
  private scaleNow(): number {
    return AppearanceService.scaleOf(this.config.bodyFontSize);
  }

  private f(n: number): number {
    return Math.round(n * this.scaleNow());
  }

  build() {
    // 外层 SettingsView 已提供 Scroll 与统一页边距（16 / 16 / 16 / 104），
    // 这里不再嵌套 Scroll、不再自带背景色和左右 padding。
    Column() {
      Column() {
        SettingsSectionTitle({ title: '界面', accent: true, textScale: this.scaleNow() })
            OptionRow({
              label: '显示模式', labelSize: this.f(14), textScale: this.scaleNow(), options: ['system', 'light', 'dark'],
              labels: ['跟随系统', '浅色', '深色'], selected: this.config.displayMode,
              onSelect: (v: string): void => { this.setDisplayMode(v); }
            })
            SettingsDivider()
            FontValueRow({
              label: '界面字体', familyName: this.config.interfaceFont, kind: 'interface',
              textScale: this.scaleNow(),
              onImport: (kind: string): void => { this.importFont(kind as 'interface' | 'body'); },
              onReset: (kind: string): void => { this.resetFont(kind as 'interface' | 'body'); }
            })
            SettingsDivider()
            OptionRow({
              label: '列表视图', labelSize: this.f(14), textScale: this.scaleNow(), options: ['card', 'compact'],
              labels: ['卡片', '紧凑列表'], selected: this.config.listView,
              onSelect: (v: string): void => { this.setListView(v); }
            })
            SettingsDivider()
            SwitchRow({
              label: '沉浸式状态栏', subtitle: '隐藏系统状态栏，让页面内容延伸到屏幕顶部',
              textScale: this.scaleNow(),
              on: this.config.immersiveStatus,
              onChange: (v: boolean): void => { this.setImmersive(v); }
            })

            Divider().color('#F0F2F1').strokeWidth(0.5).margin({ left: 16, right: 16, top: 10, bottom: 6 })

            SettingsSectionTitle({ title: '对话排版', accent: true, textScale: this.scaleNow() })
            FontValueRow({
              label: '正文字体', familyName: this.config.bodyFont, kind: 'body',
              textScale: this.scaleNow(),
              onImport: (kind: string): void => { this.importFont(kind as 'interface' | 'body'); },
              onReset: (kind: string): void => { this.resetFont(kind as 'interface' | 'body'); }
            })
            SettingsDivider()
            StepperRow({
              label: '正文字号', value: String(this.config.bodyFontSize), unit: 'fp',
              textScale: this.scaleNow(),
              canMinus: this.config.bodyFontSize > FONT_SIZE_MIN,
              canPlus: this.config.bodyFontSize < FONT_SIZE_MAX,
              onMinus: (): void => { this.stepFontSize(-1); },
              onPlus: (): void => { this.stepFontSize(1); }
            })
            SettingsDivider()
            StepperRow({
              label: '行距', value: this.config.lineHeight.toFixed(1), unit: '倍',
              textScale: this.scaleNow(),
              canMinus: this.config.lineHeight > LINE_HEIGHT_MIN + 0.001,
              canPlus: this.config.lineHeight < LINE_HEIGHT_MAX - 0.001,
              onMinus: (): void => { this.stepLineHeight(-0.1); },
              onPlus: (): void => { this.stepLineHeight(0.1); }
            })
            SettingsDivider()
            StepperRow({
              label: '段间距', value: String(this.config.paragraphSpacing), unit: 'vp',
              textScale: this.scaleNow(),
              canMinus: this.config.paragraphSpacing > PARA_MIN,
              canPlus: this.config.paragraphSpacing < PARA_MAX,
              onMinus: (): void => { this.stepParagraph(-2); },
              onPlus: (): void => { this.stepParagraph(2); }
            })
          }
          .width('100%')
          .padding({ top: 2, bottom: 10 })
          .backgroundColor('#FFFFFF').borderRadius(16)
          .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

          // 页脚说明：左边缘与白卡对齐，字号 12、行高 1.5
          Text('字号 ' + FONT_SIZE_MIN + '-' + FONT_SIZE_MAX + 'fp，行距 ' + LINE_HEIGHT_MIN.toFixed(1) +
            '-' + LINE_HEIGHT_MAX.toFixed(1) + ' 倍，段间距 ' + PARA_MIN + '-' + PARA_MAX + 'vp。' +
            '气泡已固定为贴边满宽（头像在气泡内左侧，不占额外宽度），所以不再提供宽度档位。' +
            '字号 / 字体 / 行距同时作用于聊天气泡、便签正文和我的记忆，「我的」页界面文字跟随字号缩放。导入的字体仅保存在本机。')
            .fontSize(this.f(12)).fontColor('#8C8C8C').lineHeight(this.f(18))
            .width('100%').padding({ top: 12 })
      }
      .width('100%')
    }
  }
