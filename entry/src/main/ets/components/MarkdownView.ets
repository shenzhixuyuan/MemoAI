import {
  MdBlock, MdBlockKind, MdSpan, MarkdownService
} from '../service/MarkdownService';
import { LengthMetrics, LengthUnit } from '@kit.ArkUI';
import { LinkService } from '../service/LinkService';
import { HapticService } from '../service/HapticService';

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
 *
 * 链接与引用角标（1.09）：
 * - 正文里的 `[文字](url)` 和角标 `[1]` 都可点击，用系统浏览器打开。
 * - 角标画成小号上标（字号约 0.62 倍、基线上移），不再占正文行高、也不再顶着一对方括号。
 *   之前它是正文大小的 `[2]`，夹在「4~10℃」和「；」之间，读起来像正文的一部分。
 * - 角标能不能点取决于本条回复有没有存来源：sources 里第 n 条存在才挂点击，
 *   否则只是一个装饰性小数字（老消息没有 sources，角标照样画，只是不给点）。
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
  /**
   * 本条回复引用的来源 URL 列表（下标 0 对应角标 [1]）。
   * 空数组 = 没联网或老消息：角标仍然渲染成小上标，但不可点。
   */
  @Prop sourceUrls: string[] = [];
  /**
   * 是否正在流式输出。
   * 打开时在最后一个块的末尾挂一个闪烁光标；关闭时立刻收掉（避免生成结束后光标还留在正式气泡里）。
   */
  @Prop @Watch('onStreamingChange') streaming: boolean = false;
  @State blocks: MdBlock[] = [];
  /** 光标亮/灭相位。只驱动最后一块重建，不重解析 Markdown */
  @State cursorOn: boolean = true;
  private cursorTimer: number = -1;

  aboutToAppear(): void {
    this.blocks = MarkdownService.parse(this.content);
    if (this.streaming) {
      this.startCursor();
    }
  }

  aboutToDisappear(): void {
    this.stopCursor();
  }

  onContentChange(): void {
    this.blocks = MarkdownService.parse(this.content);
  }

  onStreamingChange(): void {
    if (this.streaming) {
      this.cursorOn = true;
      this.startCursor();
    } else {
      this.stopCursor();
    }
  }

  /** 光标闪烁：520ms 一个相位，接近系统输入光标的节奏 */
  private startCursor(): void {
    if (this.cursorTimer >= 0) {
      return;
    }
    this.cursorTimer = setInterval((): void => {
      this.cursorOn = !this.cursorOn;
    }, 520);
  }

  private stopCursor(): void {
    if (this.cursorTimer >= 0) {
      clearInterval(this.cursorTimer);
      this.cursorTimer = -1;
    }
    this.cursorOn = false;
  }

  /**
   * 块的内容指纹，**必须参与 ForEach 的 key**。
   *
   * 这是「流式文字全挤在最左侧一列、生成完才瞬间铺满」的根因：
   * 原来的 key 只有 index + kind + spans.length，流式追加正文时这三样都不变，
   * ForEach 判定条目没变化、不重建，界面就永远停在第一小段文本上 ——
   * 气泡宽度也就按那一小段算，看着就是窄窄一列。直到生成结束，气泡换成正式
   * 消息（key 变成 m+id）才整体重建，一次性铺满 = 用户说的「瞬间炸开」。
   */
  private blockText(block: MdBlock): string {
    let text: string = '';
    for (let i: number = 0; i < block.spans.length; i++) {
      text += block.spans[i].text;
    }
    // 表格没有 spans，内容全在 cells 里。不把 cells 编进指纹，流式输出中的表格
    // 会一直停在第一帧（key 不变 → 条目不重建），长完才突然出现。
    if (block.cells !== undefined) {
      const rows: string[][] = block.cells as string[][];
      for (let r: number = 0; r < rows.length; r++) {
        for (let c: number = 0; c < rows[r].length; c++) {
          text += rows[r][c] + '\u0002';
        }
      }
    }
    return text;
  }

  /** 只有最后一块末尾挂光标（列表/引用/代码块也一样，视觉上始终在最末尾） */
  private hasCursor(index: number): boolean {
    return this.streaming && index === this.blocks.length - 1;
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

  /**
   * 单个片段的字体族：原样透传，空串 = 系统默认。
   *
   * 2026-12-12 修：这里原来兜底写死 'HarmonyOS Sans SC'。本机实测该 family 解析到的
   * 静态字面比系统默认字（我方气泡 Text 用的是空串 → 系统默认）明显细一圈，
   * 同一个「好」字、同样 68px 字宽，笔画只有一半多粗 —— 结果就是「我」的气泡看着像加粗了，
   * 其实是被 AI 回复那半边偏细的字面反衬出来的。
   * 字体族必须和正文 Text 走同一个来源（bodyFamily），空就是空，交给系统。
   */
  private family(): string {
    return this.fontFamily;
  }

  /** 角标 [n] 对应的来源地址；没有就返回空串（不可点） */
  private citeUrl(n: number): string {
    if (n < 1 || n > this.sourceUrls.length) {
      return '';
    }
    return this.sourceUrls[n - 1];
  }

  /** 点链接 / 角标：给一下触觉反馈再交给系统浏览器，失败只记日志 */
  private openUrl(url: string): void {
    if (url.length === 0) {
      return;
    }
    HapticService.tap();
    LinkService.open(url);
  }

  @Builder
  spansView(spans: MdSpan[], baseSize: number, baseColor: string, lhValue: number, cursor: boolean,
    forceBold: boolean) {
    ForEach(spans, (span: MdSpan, index: number) => {
      if (span.cite > 0) {
        // 引用角标：小号上标，不带方括号。有来源就能点，没有就只是个小数字
        Span(span.text)
          .fontSize(Math.max(9, Math.round(baseSize * 0.62)))
          .fontColor('#059669')
          .fontWeight(FontWeight.Medium)
          .fontFamily(this.family())
          .lineHeight(lhValue)
          .baselineOffset(new LengthMetrics(Math.round(baseSize * 0.32), LengthUnit.VP))
          .decoration({ type: TextDecorationType.None, color: '#059669' })
          .onClick((): void => { this.openUrl(this.citeUrl(span.cite)); })
      } else {
        Span(span.text)
          // 行内代码、强调统一尺寸：聊天正文只保留粗体和链接两种语义样式，
          // 不再用红色代码 / 斜体强调，避免同一段回复里混着三种字体风格。
          .fontSize(baseSize)
          .fontColor(span.link.length > 0 ? '#059669' : baseColor)
          // 标题必须整体加粗：Text 上的 fontWeight 会被每个 Span 自己的 fontWeight 覆盖，
          // 只写在外层 Text 上等于没写（标题和正文一样细，层级全靠字号撑）。
          .fontWeight(span.bold || forceBold ? FontWeight.Bold : FontWeight.Normal)
          .fontStyle(FontStyle.Normal)
          .fontFamily(this.family())
          // 行距必须落在 Span 上：Text 下挂 Span 子组件时，Text 的 lineHeight 会被
          // 每个 Span 按自身字号算出的默认行高覆盖，只有 Span.lineHeight 生效。
          // AI 回复调行距完全没反应、而我方气泡/便签/记忆（纯 Text）正常，根因就在这里。
          .lineHeight(lhValue)
          .decoration(span.link.length > 0
            ? { type: TextDecorationType.Underline, color: '#059669' }
            : { type: TextDecorationType.None, color: '#333333' })
          .onClick((): void => {
            if (span.link.length > 0) {
              this.openUrl(span.link);
            }
          })
      }
    }, (span: MdSpan, index: number) =>
      String(index) + '_' + span.text.length + '_' + span.bold + '_' + span.cite + '_' + span.link)

    // 流式光标：始终作为最后一个 Span 存在，只切换颜色做闪烁。
    // 不能「亮时插入、灭时删除」—— 那会让每 520ms 少/多一个字符宽度，
    // 最后一行跟着重排一次，看着就是一直在抖。
    if (cursor) {
      Span('▌')
        .fontSize(baseSize)
        .fontColor(this.cursorOn ? '#2F7F5F' : '#00000000')
        .fontFamily(this.family())
        .lineHeight(lhValue)
    }
  }

  @Builder
  blockView(block: MdBlock, cursor: boolean) {
    if (block.kind === MdBlockKind.HEADING) {
      Text() {
        this.spansView(block.spans, this.headingSize(block.level), '#2A2A2A',
          this.headingLh(block.level), cursor, true)
      }
      .lineHeight(this.headingLh(block.level))
      .wordBreak(WordBreak.BREAK_WORD)
      .constraintSize({ maxWidth: this.maxWidth })
      // 标题和上一段之间要留出「换章节」的气口：统一 8vp 段距时，
      // 标题看起来像上一段的最后一行。
      .margin({ top: block.level <= 2 ? 4 : 2 })
    } else if (block.kind === MdBlockKind.CODE) {
      Column() {
        Text() {
          this.spansView(block.spans, Math.max(this.fontSize - 1, 11), '#333333', this.lh, cursor, false)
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
    } else if (block.kind === MdBlockKind.TABLE) {
      this.tableView(block)
    } else if (block.kind === MdBlockKind.QUOTE) {
      // 引用条用 border-left，**不能用一根 height('100%') 的 Column**。
      // 百分比高度在「高度由内容撑开」的 Row 里没有确定的参照，实测会拿到整块气泡的
      // 可用高度：几行字的引用拖着一条几百 vp 的绿线，中间全是空白，后面的标题被顶到底部。
      // border 跟着 Text 自身高度走，永远和文字一样长。
      Text() {
        this.spansView(block.spans, this.fontSize, '#5F6E64', this.lh, cursor, false)
      }
      .lineHeight(this.lh)
      .wordBreak(WordBreak.BREAK_WORD)
      .constraintSize({ maxWidth: Math.max(40, this.maxWidth - 12) })
      .padding({ left: 9, right: 2, top: 1, bottom: 1 })
      .border({ width: { left: 3 }, color: '#10B981' })
    } else if (block.kind === MdBlockKind.LIST) {
      // 列表标记固定 24vp + 6vp 间距，所有 li 正文左边缘严格对齐，杜绝悬挂缩进参差。
      // 嵌套层级用左侧留白表达（每级 14vp），不然「1. 下挂 - 」会被读成并列项。
      Row({ space: 6 }) {
        Text(block.marker)
          .fontSize(this.fontSize)
          .fontColor('#059669')
          .fontFamily(this.family())
          .lineHeight(this.lh)
          .width(block.level >= 2 ? 20 : 24)
          .textAlign(TextAlign.Start)
          .flexShrink(0)
        Text() {
          this.spansView(block.spans, this.fontSize, '#333333', this.lh, cursor, false)
        }
        .lineHeight(this.lh)
        .wordBreak(WordBreak.BREAK_WORD)
        .constraintSize({ maxWidth: Math.max(40, this.maxWidth - 30 - block.level * 14) })
      }
      .alignItems(VerticalAlign.Top)
      .padding({ left: block.level * 14 })
      .constraintSize({ maxWidth: this.maxWidth })
    } else {
      Text() {
        this.spansView(block.spans, this.fontSize, '#333333', this.lh, cursor, false)
      }
      .lineHeight(this.lh)
      .wordBreak(WordBreak.BREAK_WORD)
      .constraintSize({ maxWidth: this.maxWidth })
    }
  }

  /**
   * 表格：第一行当表头（加粗、浅绿底），列宽按内容自适应，整张表可横向滚动。
   *
   * 气泡宽度本来就窄，四列表格硬塞进去每格只剩两三个字；横向滚动至少保证
   * 每一格都能读完整，而不是把「营收同比」压成两行单字。
   */
  @Builder
  tableView(block: MdBlock) {
    Scroll() {
      Column() {
        ForEach(block.cells !== undefined ? (block.cells as string[][]) : [],
          (row: string[], r: number) => {
            Row() {
              ForEach(row, (cell: string, c: number) => {
                Text(cell)
                  .fontSize(Math.max(this.fontSize - 2, 11))
                  .fontWeight(r === 0 ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(r === 0 ? '#2F4F3F' : '#3A3A3A')
                  .lineHeight(this.lh)
                  .wordBreak(WordBreak.BREAK_WORD)
                  .padding({ left: 8, right: 8, top: 5, bottom: 5 })
                  .constraintSize({ maxWidth: 140, minWidth: 56 })
                  .backgroundColor(r === 0 ? '#EEF5F1' : '#FFFFFF')
                  .border({ width: { left: 0.5, top: 0.5, right: 0.5, bottom: 0.5 },
                    color: '#E1E8E4' })
              }, (cell: string, c: number) => String(r) + '_' + String(c) + '_' + cell)
            }
          }, (row: string[], r: number) => String(r) + '_' + row.join('|'))
      }
      .alignItems(HorizontalAlign.Start)
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .constraintSize({ maxWidth: this.maxWidth })
    .border({ width: 1, color: '#E1E8E4' })
    .borderRadius(8)
    .clip(true)
  }

  build() {
    Column({ space: this.paragraphSpacing }) {
      ForEach(this.blocks, (block: MdBlock, index: number) => {
        // 这里必须传 hasCursor(index)，不能传「是不是最后一块」。
        // 传「最后一块」的后果：任何一条正式消息的最后一段都会挂上光标（cursorOn 初始为 true，
        // 又没启动计时器，就变成一块常亮的绿方块），用户看到的就是「渲染完了光标还赖着」。
        this.blockView(block, this.hasCursor(index))
      }, (block: MdBlock, index: number) => {
        // key 必须带上排版相关的全部参数，**以及块本身的文字内容**：
        // ForEach 只在 key 变化时重建条目。只用 index+kind+spans.length 做 key 时，
        // 流式追加文字不会改变任何一项 → 条目不重建 → 界面冻在第一小段（气泡也只有那一小段宽），
        // 生成结束换成正式消息才整体重排。这就是「文字挤成一条、最后瞬间铺满」的根因。
        // 段落文字参与 key 后，每个增量只会重建「正在长的那一块」，历史块不动，成本可控。
        const cursor: string = this.hasCursor(index) ? '_c' + (this.cursorOn ? '1' : '0') : '';
        return String(index) + '_' + block.kind + '_' + this.blockText(block) + '_' +
          this.fontSize + '_' + this.lh + '_' + this.paragraphSpacing + '_' + this.maxWidth +
          '_' + this.fontFamily + cursor;
      })
    }
    .alignItems(HorizontalAlign.Start)
    .constraintSize({ maxWidth: this.maxWidth })
  }
}
