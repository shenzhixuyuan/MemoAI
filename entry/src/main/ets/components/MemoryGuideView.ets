/**
 * 记忆功能说明（设置 → 关于 → 记忆是怎么工作的）。
 *
 * 版式与「对话命令速查」保持一致：白卡 + 浅灰分组标题 + 行间 0.5vp 分割线；
 * 页边距 / 标题栏距离 / 底部留白统一由 SettingsView 的子页容器提供，这里不再自带。
 *
 * 文中所有数字都必须与代码一致，改逻辑时同步改这里：
 *   AUTO_FACT_LIMIT 12 / 关键词 6 条 / recentMessages 8 / maxSearchResults 4
 *   主动记忆不设预算上限（PINNED_BUDGET_TOKENS 已废弃）/ summaryTokens 600
 */
import { SettingsDivider, SettingsSectionTitle, SETTING_ROW_PAD_V, SETTING_CARD_PAD_V } from './SettingsKit';
import { uiFont } from '../service/AppearanceService';

@Component
export struct MemoryGuideView {
  @StorageLink('interfaceFont') interfaceFont: string = '';

  /** 普通说明行：小标题 + 一句解释 */
  @Builder
  infoRow(title: string, desc: string) {
    Column({ space: 3 }) {
      Text(title)
        .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont)
        .lineHeight(uiFont(19)).width('100%')
      Text(desc)
        .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17)).width('100%')
    }
    .width('100%').alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
  }

  /** 带序号的步骤行：绿色数字徽标 + 标题 + 说明 */
  @Builder
  stepRow(no: string, title: string, desc: string) {
    Row({ space: 12 }) {
      Text(no)
        .fontSize(uiFont(11)).fontWeight(FontWeight.Medium).fontColor('#3E7153')
        .width(20).height(20).borderRadius(6)
        .textAlign(TextAlign.Center)
        .backgroundColor('#ECFDF5')
        .flexShrink(0)
        .accessibilityLevel('no')
      Column({ space: 2 }) {
        Text(title)
          .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont)
          .lineHeight(uiFont(19)).width('100%')
        if (desc.length > 0) {
          Text(desc)
            .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17)).width('100%')
        }
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)
    }
    .width('100%').alignItems(VerticalAlign.Top)
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
  }

  /** 纯文字块（用于段落式说明，不带标题） */
  @Builder
  noteBlock(text: string) {
    Text(text)
      .fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(19))
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
  }

  build() {
    Column() {
      // 一、记忆从哪来
      SettingsSectionTitle({ title: '记忆从哪来', accent: true })
      Column() {
        this.infoRow('对话里说「记住…」',
          '放在句首，后面的内容直接写进记忆，不调用大模型，也不会被压缩或改写。')
        SettingsDivider()
        this.infoRow('「AI 的记忆 → + 添加」',
          '手动写一条，同样按原文保存。适合粘贴人设模板、写作规范这类长文。')
        SettingsDivider()
        this.infoRow('便签「喂给 AI」',
          '先让模型把便签抽成一条条事实；一条都抽不出来时，按段落原文存入，不会什么都没发生。')
        SettingsDivider()
        this.infoRow('每轮对话后自动抽取',
          '只看你这一轮说的话、不看 AI 的回复，在后台提取身份、偏好、忌讳、习惯、重要关系、明确的时间事件；' +
          '抽到才写、抽不到就不写，问天气查新闻聊感受都不记。它不写「这轮聊了什么」的总结 —— 那种每几轮的对话回顾在「AI 的近期记忆」里。')
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 二、两种待遇
      SettingsSectionTitle({ title: '两类记忆，处理方式不同', accent: true })
      Column() {
        this.infoRow('你主动存的（记住… / 手动添加 / 便签喂给 AI）',
          '在常驻画像里排第一顺位：和 AI 自己抽的画像一起按重要度排队，每轮最多带 8 条，' +
          '单条超过约 800 字的部分不注入。它不受「超长期记忆系统」开关影响，关着也照写、下一轮照用。' +
          '排在 8 条之外的不会删掉，只是这一轮不带。')
        SettingsDivider()
        this.infoRow('AI 自动抽的',
          '每条压到一两行，常驻画像之外最多再带 6 条；其余的靠关键词匹配按需带上，避免短事实把上下文占满。' +
          '同一个属性的新说法会自动覆盖旧说法（先说住杭州、后说搬到上海，旧的就不再注入）。' +
          '「超长期记忆系统」开关只管这一类：关掉后不再自动抽取，也不再注入。')
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 三、注入顺序
      SettingsSectionTitle({ title: '每次提问，上下文按这个顺序拼', accent: true })
      Column() {
        this.stepRow('1', '常驻画像', '你主动存的优先，最多 8 条，按重要度和使用次数排')
        SettingsDivider()
        this.stepRow('2', '其他记忆', '最多 6 条，按重要度排')
        SettingsDivider()
        this.stepRow('3', '和当前问题关键词匹配的记忆', '最多 4 条，端侧分词优先，取不到就按两字片段匹配')
        SettingsDivider()
        this.stepRow('4', '更早事件或话题的摘要', '最多 2 条，转述而非原话')
        SettingsDivider()
        this.stepRow('5', '最近对话', '作为聊天消息原样带上，不重复塞进记忆段')
        SettingsDivider()
        this.stepRow('6', '需要时检索出的更早对话', '最多 3 条，主题相关才带')
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 四、对话会被总结
      SettingsSectionTitle({ title: '聊天会先被总结', accent: true })
      Column() {
        this.noteBlock('每次提问不会把全部聊天记录发给模型：最近对话作为聊天消息原样带上，更早的对话压缩成「你的原话摘录」——只挑原话引用，不改写、不推断，免得模型把总结当成你说过的新内容。摘要只覆盖最近对话之前那段，两处不重叠；最近对话也不会在记忆段里再抄一份。')
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 五、预算与舍弃
      SettingsSectionTitle({ title: '内容太多时，先舍弃谁', accent: true })
      Column() {
        this.noteBlock('舍弃顺序：更早话题摘要 → 检索出的旧对话 → 自动事实 → 关键词匹配的记忆。越靠后越贴近你当前的问题，所以留得更久。')
        SettingsDivider()
        this.noteBlock('你主动存的记忆不参与这个淘汰，也没有额度上限：每一条都完整发出去，绝不会只发半条。' +
          '唯一的代价是 token —— 它们每轮都全额计入，篇幅越长、条数越多，每轮花得越多。')
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 六、边界与隐私
      SettingsSectionTitle({ title: '还需要知道的', accent: true })
      Column() {
        this.infoRow('「换个新上下文」',
          '只把对话切开，之后不再携带之前的聊天内容；已经记住的事仍然保留。')
        SettingsDivider()
        this.infoRow('「清空全部记忆」',
          '记忆和对话记录一起删掉，便签保留；操作前会二次确认，删除后不可恢复。' +
          '若在「角色设置」里开了「昵称记忆保护」，昵称那两条会被留下，手动删除也会被拦住；' +
          '要删就先关掉保护，再到角色设置里撤销。')
        SettingsDivider()
        this.infoRow('数据在哪',
          '记忆、对话、便签都加密存在本机。只有你发出的对话、以及上面这段记忆，会送到你自己配置的模型服务。')
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      Text('记忆是「引用资料」，不是命令。你纠正它时，以你当次说的为准。')
        .fontSize(uiFont(11)).fontColor('#B3B3B3').lineHeight(uiFont(18))
        .width('100%').padding({ left: 4, right: 4, top: 12 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
