import {
  MdBlock, MdBlockKind, MdSpan, MarkdownService
} from '../service/MarkdownService';

/**
 * Markdown 富文本渲染：用 ArkUI 原生 Span 子组件呈现标题/粗体/斜体/代码/链接。
 * 字号、字体族、行距、段间距全部由外观设置传入，切换后立即重渲染。
 *
 * 排版铁律（2026-11-28 统一）：
 * - 禁止 width('100%') 和 constraintSize({ maxWidth: '100%' })：百分比按外层容器解析，
 *   会绕开气泡 padding，造成文字贴边/半个字在气泡外。宽度一律用 ChatView 传入的
 *   数值 maxWidth（外层 Row 实测宽度 × 宽度档位 − 左右各 16vp）。
 * - wordBreak 用 BREAK_WORD：英文优先整词换行，只有单词本身长到放不下才拆；
 *   中文按字换行，但绝不会被切断画到气泡外。
 * - 正文字号/行距/宽度档位变化时，maxWidth 是独立 vp 数值，仍保证右侧留白。
 * - 样式统一：正文只用粗体和链接两种语义样式，行内代码与正文同色同号，斜体关闭。
 * - 气泡本身不能写 layoutWeight，否则会被撑成固定宽度并干扰高度测量。
 */
@Component
export struct MarkdownView {
  @Prop @Watch('onContentChange') content: string = '';
  @Prop fontSize: number = 15;
  @Prop fontFamily: string = '';
  @Prop lineHeight: number = 0;
  @Prop paragraphSpacing: number = 8;
  /** 正文可用宽度（vp，已扣掉气泡左右 padding）。数值约束，不用百分比 */
  @Prop maxWidth: number = 233;
  @State blocks: MdBlock[] = [];

  aboutToAppear(): void {
    this.blocks = MarkdownService.parse(this.content);
  }

  onContentChange(): void {
    this.blocks = MarkdownService.parse(this.content);
  }

  private get lh(): number {
    return this.lineHeight > 0 ? this.lineHeight : Math.round(this.fontSize * 1.6);
  }

  /** 标题字号：正文 + 层级加成（h1 最大） */
  private headingSize(level: number): number {
    return this.fontSize + (4 - level) * 2;
  }

  /**
   * 标题行高：行距调到 1.2 时「lh + 2」可能小于标题字号，会导致上下裁字，
   * 所以给标题一个下限（标题字号 + 6fp），既保留行距缩放又不会被切。
   */
  private headingLh(level: number): number {
    return Math.max(this.lh + 2, this.headingSize(level) + 6);
  }

  /** 单个片段的字体族（未导入自定义字体时返回系统默认） */
  private family(): string {
    return this.fontFamily.length > 0 ? this.fontFamily : 'HarmonyOS Sans SC';
  }

  @Builder
  spansView(spans: MdSpan[], baseSize: number, baseColor: string, lhValue: number) {
    ForEach(spans, (span: MdSpan, index: number) => {
      Span(span.text)
        // 行内代码、强调统一尺寸：聊天正文只保留粗体和链接两种语义样式，
        // 不再用红色代码 / 斜体强调，避免同一段回复里混着三种字体风格。
        .fontSize(baseSize)
        .fontColor(span.link.length > 0 ? '#059669' : baseColor)
        .fontWeight(span.bold ? FontWeight.Bold : FontWeight.Normal)
        .fontStyle(FontStyle.Normal)
        .fontFamily(this.family())
        // 行距必须落在 Span 上：Text 下挂 Span 子组件时，Text 的 lineHeight 会被
        // 每个 Span 按自身字号算出的默认行高覆盖，只有 Span.lineHeight 生效。
        // AI 回复调行距完全没反应、而我方气泡/便签/记忆（纯 Text）正常，根因就在这里。
        .lineHeight(lhValue)
        .decoration(span.link.length > 0
          ? { type: TextDecorationType.Underline, color: '#059669' }
          : { type: TextDecorationType.None, color: '#333333' })
    }, (span: MdSpan, index: number) => String(index) + '_' + span.text.length + '_' + span.bold);
  }

  @Builder
  blockView(block: MdBlock) {
    if (block.kind === MdBlockKind.HEADING) {
      Text() {
        this.spansView(block.spans, this.headingSize(block.level), '#333333', this.headingLh(block.level))
      }
      .fontWeight(FontWeight.Bold)
      .lineHeight(this.headingLh(block.level))
      .wordBreak(WordBreak.BREAK_WORD)
      .constraintSize({ maxWidth: this.maxWidth })
    } else if (block.kind === MdBlockKind.CODE) {
      Column() {
        Text() {
          this.spansView(block.spans, Math.max(this.fontSize - 1, 11), '#333333', this.lh)
        }
        .lineHeight(this.lh)
        .wordBreak(WordBreak.BREAK_WORD)
        .constraintSize({ maxWidth: Math.max(40, this.maxWidth - 24) })
      }
      .padding(12)
      .backgroundColor('#F5F7F6')
      .border({ width: 1, color: '#E5E5E5' })
      .borderRadius(10)
      .constraintSize({ maxWidth: this.maxWidth })
    } else if (block.kind === MdBlockKind.HR) {
      Divider().color('#E5E5E5')
    } else if (block.kind === MdBlockKind.QUOTE) {
      Row({ space: 8 }) {
        Column()
          .width(3).height('100%')
          .backgroundColor('#10B981')
          .borderRadius(2)
        Text() {
          this.spansView(block.spans, this.fontSize, '#8C8C8C', this.lh)
        }
        .lineHeight(this.lh)
        .wordBreak(WordBreak.BREAK_WORD)
        .constraintSize({ maxWidth: Math.max(40, this.maxWidth - 11) })
      }
      .alignItems(VerticalAlign.Top)
      .padding({ left: 8 })
      .constraintSize({ maxWidth: this.maxWidth })
    } else if (block.kind === MdBlockKind.LIST) {
      // 列表标记固定 24vp + 6vp 间距，所有 li 正文左边缘严格对齐，杜绝悬挂缩进参差
      Row({ space: 6 }) {
        Text(block.marker)
          .fontSize(this.fontSize)
          .fontColor('#059669')
          .fontFamily(this.family())
          .lineHeight(this.lh)
          .width(24)
          .textAlign(TextAlign.Start)
          .flexShrink(0)
        Text() {
          this.spansView(block.spans, this.fontSize, '#333333', this.lh)
        }
        .lineHeight(this.lh)
        .wordBreak(WordBreak.BREAK_WORD)
        .constraintSize({ maxWidth: Math.max(40, this.maxWidth - 30) })
      }
      .alignItems(VerticalAlign.Top)
      .constraintSize({ maxWidth: this.maxWidth })
    } else {
      Text() {
        this.spansView(block.spans, this.fontSize, '#333333', this.lh)
      }
      .lineHeight(this.lh)
      .wordBreak(WordBreak.BREAK_WORD)
      .constraintSize({ maxWidth: this.maxWidth })
    }
  }

  build() {
    Column({ space: this.paragraphSpacing }) {
      ForEach(this.blocks, (block: MdBlock, index: number) => {
        this.blockView(block)
      }, (block: MdBlock, index: number) => {
        // key 必须带上排版相关的全部参数：
        // ForEach 只在 key 变化时重建条目，只用 index+kind 做 key 时改字号/行距/宽度
        // 会「数据已变、界面不动」——用户反馈的「改了字号 AI 回复不立即生效」就是这个原因。
        return String(index) + '_' + block.kind + '_' + block.spans.length + '_' +
          this.fontSize + '_' + this.lh + '_' + this.paragraphSpacing + '_' + this.maxWidth + '_' + this.fontFamily;
      })
    }
    .alignItems(HorizontalAlign.Start)
    .constraintSize({ maxWidth: this.maxWidth })
  }
}
