/**
 * 长按消息弹出的操作菜单（iOS 风格：上面一张选项卡，下面一张取消卡）。
 *
 * 为什么不用 bindMenu / 系统 ActionSheet：
 * - 系统菜单的背景、圆角、字号全部跟着主题走，和本应用的浅色卡片（#FFFFFF / 18vp）对不上；
 * - 需要「主标题 + 一行说明」的两段式条目，系统菜单只支持纯文字。
 *
 * 复制给两种格式是刻意的：
 * - 纯文本：去 markdown/emoji，粘到记事本、搜索框、另一个 AI 对话框里都干净；
 * - 富文本：写 HTML 记录，粘到备忘录/公众号编辑器里还能保留标题、加粗、列表、代码块。
 *   同时附一条纯文本记录做兜底 —— 只认 text/plain 的应用（如部分输入框）不会粘出空白。
 *
 * ⚠️ 为什么动态参数走 AppStorage 而不是构造参数：
 * CustomDialogController 的 builder 参数是在**构造那一刻**求值的，而控制器必须作为
 * 组件成员初始化时才被框架正确注册。之前每次长按都在方法里 new 一个控制器再赋值给
 * 成员，框架注入给弹窗的 controller 与实际打开它的那个对不上，`this.controller.close()`
 * 静默失效 —— 表现就是「点了复制/删除/取消，菜单纹丝不动，只能靠侧边右滑退出」。
 * 现在控制器全局只建一个，这三项在打开前写进 AppStorage，弹窗用 @StorageProp 读。
 */
import { LineIcon } from './LineIcon';
import { HapticService } from '../service/HapticService';

/** 菜单动态参数的 AppStorage 键（ChatView 打开前写入） */
export const MENU_KEY_DELETE: string = 'menuShowDelete';
export const MENU_KEY_REGEN: string = 'menuShowRegenerate';
export const MENU_KEY_TOKENS: string = 'menuTokenNote';
/** 这条能不能「存成便签 / 朗读」：只对 AI 回复开放 */
export const MENU_KEY_NOTE: string = 'menuCanNote';
/** 这条是不是正在朗读：菜单里的文案要跟着变「朗读这条 / 停止朗读」 */
export const MENU_KEY_SPEAKING: string = 'menuSpeaking';
/** 这条能不能引用回复：本地命令回执（「已记住…」）没有可引用的价值，置 false */
export const MENU_KEY_QUOTE: string = 'menuCanQuote';

@CustomDialog
export struct MessageMenuDialog {
  controller?: CustomDialogController;
  /** 长按叫出来带「删除」；点气泡下方的复制图标时只留两项复制 */
  @StorageProp(MENU_KEY_DELETE) showDelete: boolean = true;
  /** 只对 AI 回复开放：重新生成 */
  @StorageProp(MENU_KEY_REGEN) showRegenerate: boolean = false;
  /** 本条回复消耗的 token 说明（空串 = 不显示这一行） */
  @StorageProp(MENU_KEY_TOKENS) tokenNote: string = '';
  @StorageProp(MENU_KEY_NOTE) canNote: boolean = false;
  @StorageProp(MENU_KEY_SPEAKING) speaking: boolean = false;
  @StorageProp(MENU_KEY_QUOTE) canQuote: boolean = true;
  onCopyPlain: () => void = (): void => {};
  onCopyRich: () => void = (): void => {};
  onRegenerate: () => void = (): void => {};
  onDelete: () => void = (): void => {};
  onSaveNote: () => void = (): void => {};
  onSpeak: () => void = (): void => {};
  onQuote: () => void = (): void => {};

  private close(): void {
    this.controller?.close();
  }

  /** action：0 纯文本 / 1 富文本 / 2 删除 / 3 重新生成 / 4 存便签 / 5 朗读 / 6 引用回复。先关菜单再执行，避免两层弹窗叠在一起 */
  private fire(action: number): void {
    HapticService.tap();
    this.close();
    if (action === 0) {
      this.onCopyPlain();
    } else if (action === 1) {
      this.onCopyRich();
    } else if (action === 3) {
      this.onRegenerate();
    } else if (action === 4) {
      this.onSaveNote();
    } else if (action === 5) {
      this.onSpeak();
    } else if (action === 6) {
      this.onQuote();
    } else {
      this.onDelete();
    }
  }

  @Builder
  menuRow(icon: string, title: string, note: string, danger: boolean, action: number) {
    Row({ space: 12 }) {
      LineIcon({ name: icon, color: danger ? '#FF3B30' : '#5F7A6B', iconSize: 19 })
      Column({ space: 3 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(danger ? '#FF3B30' : '#333333')
        if (note.length > 0) {
          Text(note)
            .fontSize(11)
            .fontColor('#9A9A9A')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 13, bottom: 13 })
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityLevel('yes')
    .accessibilityText(title + (note.length > 0 ? '，' + note : ''))
    .onClick((): void => { this.fire(action); })
  }

  build() {
    Column({ space: 8 }) {
      Column() {
        // 用量说明：不可点，只是一条信息。放在最上面，用户长按第一条回复时一眼能看到
        if (this.tokenNote.length > 0) {
          Row({ space: 12 }) {
            LineIcon({ name: 'code', color: '#9A9A9A', iconSize: 19 })
            Column({ space: 3 }) {
              Text('本次消耗')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor('#333333')
              Text(this.tokenNote)
                .fontSize(11)
                .fontColor('#9A9A9A')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 18, right: 18, top: 13, bottom: 13 })
          .accessibilityRole(AccessibilityRoleType.TEXT)
          .accessibilityLevel('yes')
          .accessibilityText('本次消耗，' + this.tokenNote)

          Divider().color('#EFEFEF').strokeWidth(0.5).margin({ left: 18, right: 18 })
        }
        // 引用回复排最前：长按气泡十有八九是「想就着这句话回一句」，
        // 复制反而是要把它搬走时才做。输入框那条引用条与这里同一个入口。
        if (this.showDelete && this.canQuote) {
          this.menuRow('quote', '引用回复', '把这段话带到输入框上方，回它一句', false, 6)
          Divider().color('#EFEFEF').strokeWidth(0.5).margin({ left: 18, right: 18 })
        }
        this.menuRow('copy', '复制为纯文本', '去掉符号与 emoji，代码表格保留', false, 0)
        Divider().color('#EFEFEF').strokeWidth(0.5).margin({ left: 18, right: 18 })
        this.menuRow('format', '复制为富文本', '保留标题、加粗、列表与表格排版', false, 1)
        // 顺序按「拿走 → 消化 → 重做 → 销毁」排：
        // 复制（把内容带走）→ 存便签（留在应用里）→ 朗读（听一遍）→ 重新生成（重做）→ 删除（销毁）。
        if (this.canNote) {
          Divider().color('#EFEFEF').strokeWidth(0.5).margin({ left: 18, right: 18 })
          this.menuRow('bookmark', '存成便签', '存进便签，之后可编辑、也能喂给 AI', false, 4)
          Divider().color('#EFEFEF').strokeWidth(0.5).margin({ left: 18, right: 18 })
          this.menuRow('speaker', this.speaking ? '停止朗读' : '朗读这条',
            this.speaking ? '正在用当前音色播放，点一下停' : '用当前音色念一遍', false, 5)
        }
        if (this.showRegenerate) {
          Divider().color('#EFEFEF').strokeWidth(0.5).margin({ left: 18, right: 18 })
          this.menuRow('refresh', '重新生成', '按同一句提问重答一遍，这条回复会被替换', false, 3)
        }
        if (this.showDelete) {
          Divider().color('#EFEFEF').strokeWidth(0.5).margin({ left: 18, right: 18 })
          this.menuRow('trash', '删除这条消息', '会影响记忆；其他消息不受影响', true, 2)
        }
      }
      .width('100%')
      .backgroundColor('#FFFFFF')
      .borderRadius(18)

      Row() {
        Text('取消').fontSize(16).fontColor('#333333')
      }
      .width('100%')
      .height(52)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#FFFFFF')
      .borderRadius(18)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityLevel('yes')
      .onClick((): void => { HapticService.tap(); this.close(); })
    }
    .width(320)
  }
}
