/**
 * 对话命令速查（从设置首页挪出来的独立子页）。
 * 版式与「播放音色」「外观设置」一致：白色圆角卡片 + 分组标题 + 行间 0.5vp 分割线。
 *
 * 2026-12-12 按用户要求重排为三个板块（每块一张卡，卡间 32，与全站卡片间距同值）：
 *   ① 写入与切换上下文：记住…、换个新上下文（后者从末尾上移到这里，与「记住」同组）
 *   ② 查询：查看记忆、历史事件
 *   ③ 删改：忘掉第 N 条、忘掉某某天、修改、撤销
 */
import {
  SettingsDivider, SettingsSectionTitle, SETTING_ROW_PAD_V, SETTING_CARD_PAD_V, SETTING_CARD_GAP
} from './SettingsKit';
import { uiFont } from '../service/AppearanceService';

@Component
export struct CommandHelpView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 一条命令：命令原文（绿色）+ 用法说明（浅灰） */
  @Builder
  commandRow(cmd: string, desc: string) {
    Column({ space: 3 }) {
      Text(cmd)
        .fontSize(uiFont(13)).fontColor('#059669').fontFamily(this.interfaceFont).fontWeight(FontWeight.Medium)
        .lineHeight(uiFont(19)).width('100%')
      Text(desc)
        .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17)).width('100%')
    }
    .width('100%').alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
  }

  build() {
    Column() {
      Column() {
        SettingsSectionTitle({ title: '在对话句首使用命令', accent: true })

        // ① 写入记忆 + 切换上下文：都是「往记忆里放东西 / 断开当前上文」的动作，放同一块
        Column() {
          this.commandRow('记住… / 记一下… / 记下来…',
            '例如「记住我喜欢简洁的回复，回复内容不超过30字」，会直接写进「AI 的记忆」。')
          SettingsDivider()
          this.commandRow('换个新上下文 / 新开一个会话 / 换个新会话',
            '以这一句为分界：之后的对话不再携带之前的聊天内容，已记住的事仍然保留。')
        }
        .width('100%')
        .padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        // ② 查询：只读，单独一块
        Column() {
          this.commandRow('查看记忆 / 你记住了什么 / 记忆列表 / /memory',
            '在对话里列出已记住的全部事实，并带上编号 —— 后面的「第 N 条」都指这张表。')
          SettingsDivider()
          this.commandRow('历史事件 / 历史回顾 / 历史回忆',
            '列出已封存的对话回顾（就是「超长期记忆系统」里那些），同样带编号。')
        }
        .width('100%')
        .margin({ top: SETTING_CARD_GAP })
        .padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        // ③ 删改：会动记忆内容，单独一块
        Column() {
          this.commandRow('忘掉第 N 条 / 忘掉某某事',
            '删一条记忆或一段历史回顾，按编号或关键词都行。两类一起搜，命中多条会列出来让你选。删完说「撤销」可恢复。')
          SettingsDivider()
          this.commandRow('忘掉某某天',
            '带上日期（或「那次 / 那回」）时优先删那段对话回顾。')
          SettingsDivider()
          this.commandRow('修改第 N 条为… / 修改某某事为…',
            '改一条记忆的正文；编号指向历史回顾时改那段叙事，改完标成你的手订版、不再关联原对话。')
          SettingsDivider()
          this.commandRow('撤销 / 撤回 / 撤销刚才删的',
            '恢复刚删掉的那条记忆或那段回顾，10 分钟内有效。命令只在本地执行，AI 没有删改记忆的权限。')
        }
        .width('100%')
        .margin({ top: SETTING_CARD_GAP })
        .padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        Text('命令要放在句首、直接发在输入框里；只有 /memory 需要加斜杠。\n' +
          '编号可以写阿拉伯数字或中文（第三条 = 第 3 条），以你最近一次「查看记忆」/「历史回顾」列出的表为准。')
          .fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(18))
          .width('100%').padding({ left: 4, right: 4, top: 12 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    // 页边距 / 顶部距离 / 底部留白统一由 SettingsView 的子页容器提供
    .alignItems(HorizontalAlign.Start)
  }
}
