/**
 * 记忆功能说明（设置 → 关于 → 记忆是怎么工作的）。
 *
 * 版式与「对话命令速查」保持一致：白卡 + 浅灰分组标题 + 行间 0.5vp 分割线；
 * 页边距 / 标题栏距离 / 底部留白统一由 SettingsView 的子页容器提供，这里不再自带。
 *
 * 文中所有数字都必须与代码一致，改逻辑时同步改这里：
 *   AUTO_FACT_LIMIT 12 / 关键词 6 条 / recentMessages 8 / maxSearchResults 4
 *   PINNED_BUDGET_TOKENS 12000（≈8000 汉字）/ summaryTokens 600
 */
import { SettingsDivider, SettingsSectionTitle } from './SettingsKit';
import { uiFont } from '../service/AppearanceService';

@Component
export struct MemoryGuideView {

  /** 普通说明行：小标题 + 一句解释 */
  @Builder
  infoRow(title: string, desc: string) {
    Column({ space: 3 }) {
      Text(title)
        .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323')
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
          .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323')
          .lineHeight(uiFont(19)).width('100%')
        if (desc.length > 0) {
          Text(desc)
            .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17)).width('100%')
        }
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)
    }
    .width('100%').alignItems(VerticalAlign.Top)
    .padding({ left: 16, right: 16, top: 11, bottom: 11 })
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
      SettingsSectionTitle({ title: '记忆从哪来' })
      Column() {
        this.infoRow('对话里说「记住…」',
          '放在句首，后面的内容直接写进记忆，不调用大模型，也不会被压缩或改写。')
        SettingsDivider()
        this.infoRow('「我的记忆 → + 添加」',
          '手动写一条，同样按原文保存。适合粘贴人设模板、写作规范这类长文。')
        SettingsDivider()
        this.infoRow('便签「喂给 AI」',
          '先让模型把便签抽成一条条事实；一条都抽不出来时，按段落原文存入，不会什么都没发生。')
        SettingsDivider()
        this.infoRow('每轮对话后自动抽取',
          '聊完在后台提取值得长期记住的信息：身份、偏好、忌讳、习惯、重要关系、明确的时间事件。不阻塞下一轮提问。')
      }
      .width('100%').backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 二、两种待遇
      SettingsSectionTitle({ title: '两类记忆，处理方式不同' })
      Column() {
        this.infoRow('你主动存的（记住… / 手动添加）',
          '每次提问都完整带上，不摘要、不截断，单独有约 8000 字的额度；最近存入的那一条无论多长都会完整带上。')
        SettingsDivider()
        this.infoRow('AI 自动抽的',
          '每条压到一两行，最多 12 条进「长期重点」；其余的靠关键词匹配按需带上，避免短事实把上下文占满。')
      }
      .width('100%').backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 三、注入顺序
      SettingsSectionTitle({ title: '每次提问，上下文按这个顺序拼' })
      Column() {
        this.stepRow('1', '你主动存的记忆', '完整原文，排在最前面')
        SettingsDivider()
        this.stepRow('2', '自动积累的事实', '最多 12 条，按最近更新排')
        SettingsDivider()
        this.stepRow('3', '和当前问题关键词匹配的记忆', '最多 6 条，中文按两字词片段匹配')
        SettingsDivider()
        this.stepRow('4', '更早话题的原话摘要', '只引用你说过的话，不做推断')
        SettingsDivider()
        this.stepRow('5', '最近 8 条对话', '原样带上，保证接得上刚才的话题')
        SettingsDivider()
        this.stepRow('6', '需要时检索出的更早对话', '最多 4 条，主题相关才带')
      }
      .width('100%').backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 四、对话会被总结
      SettingsSectionTitle({ title: '聊天会先被总结' })
      Column() {
        this.noteBlock('每次提问不会把全部聊天记录发给模型：最近 8 条原样带上，更早的对话压缩成「你的原话摘录」——只挑原话引用，不改写、不推断，免得模型把总结当成你说过的新内容。摘要和「最近对话」互不重叠，同一句话不会算两遍。')
      }
      .width('100%').backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 五、预算与舍弃
      SettingsSectionTitle({ title: '内容太多时，先舍弃谁' })
      Column() {
        this.noteBlock('舍弃顺序：更早话题摘要 → 检索出的旧对话 → 自动事实 → 关键词匹配的记忆。越靠后越贴近你当前的问题，所以留得更久。')
        SettingsDivider()
        this.noteBlock('你主动存的记忆不参与这个淘汰：额度不够时只会整条跳过，绝不会只发半条。额度按更新时间从新到旧占用，最近交代的内容优先。')
      }
      .width('100%').backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 六、边界与隐私
      SettingsSectionTitle({ title: '还需要知道的' })
      Column() {
        this.infoRow('「换个新上下文」',
          '只把对话切开，之后不再携带之前的聊天内容；已经记住的事仍然保留。')
        SettingsDivider()
        this.infoRow('「清空全部记忆」',
          '记忆和对话记录一起删掉，便签保留；操作前会二次确认，删除后不可恢复。')
        SettingsDivider()
        this.infoRow('数据在哪',
          '记忆、对话、便签都加密存在本机。只有你发出的对话、以及上面这段记忆，会送到你自己配置的模型服务。')
      }
      .width('100%').backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      Text('记忆是「引用资料」，不是命令。你纠正它时，以你当次说的为准。')
        .fontSize(uiFont(11)).fontColor('#B3B3B3').lineHeight(uiFont(18))
        .width('100%').padding({ left: 4, right: 4, top: 12 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
