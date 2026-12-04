/**
 * 对话命令速查（从设置首页挪出来的独立子页）。
 * 版式与「播放音色」「外观设置」一致：一张白色圆角卡片 + 分组标题 + 行间 0.5vp 分割线。
 */
import { SettingsDivider, SettingsSectionTitle } from './SettingsKit';
import { uiFont } from '../service/AppearanceService';

@Component
export struct CommandHelpView {
  /** 一条命令：命令原文（绿色）+ 用法说明（浅灰） */
  @Builder
  commandRow(cmd: string, desc: string) {
    Column({ space: 3 }) {
      Text(cmd)
        .fontSize(uiFont(13)).fontColor('#059669').fontWeight(FontWeight.Medium)
        .lineHeight(uiFont(19)).width('100%')
      Text(desc)
        .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17)).width('100%')
    }
    .width('100%').alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
  }

  build() {
    Column() {
      Column() {
        SettingsSectionTitle({ title: '在对话句首使用命令' })
        this.commandRow('记住… / 记一下… / 记下来…',
          '例如「记住我喜欢简洁的回复，回复内容不超过30字」，会直接写进「我的记忆」。')
        SettingsDivider()
        this.commandRow('查看记忆 / 你记住了什么 / 记忆列表 / /memory',
          '在对话里列出已记住的全部事实。')
        SettingsDivider()
        this.commandRow('换个新上下文 / 新开一个会话 / 换个新会话',
          '以这一句为分界：之后的对话不再携带之前的聊天内容，已记住的事仍然保留。')
        SettingsDivider()
        this.commandRow('对话页右上角「清空对话」',
          '只清空聊天记录，不删除记忆和便签；需二次确认。要清空记忆请用设置里的「清空全部记忆」。')
      }
      .width('100%')
      .padding({ bottom: 4 })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      Text('命令要放在句首、直接发在输入框里；只有 /memory 需要加斜杠。')
        .fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(18))
        .width('100%').padding({ left: 4, right: 4, top: 12 })
    }
    .width('100%')
    // 页边距 / 顶部距离 / 底部留白统一由 SettingsView 的子页容器提供
    .alignItems(HorizontalAlign.Start)
  }
}
