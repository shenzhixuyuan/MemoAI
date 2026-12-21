/**
 * 统一的浅色确认弹窗（替代系统 AlertDialog 的深色药丸样式）。
 *
 * 规范：
 * - 白底 #FFFFFF、圆角 18vp、超细浅灰分割线 #E5E5EA、按钮区高 50vp。
 * - 标题 #333 加粗居中；正文 #666、行高 1.5、左右各 20vp 内边距。
 * - 遮罩 rgba(0,0,0,0.4)，点击遮罩 / 返回键都可关闭（autoCancel）。
 * - 危险操作只染文字颜色（#FF3B30），不加重字重，不做整块红色按钮。
 *
 * 系统 AlertDialog 的背景色、圆角、分割线全部由系统主题决定，无法自定义，
 * 因此这里用 CustomDialogController + customStyle 自行绘制卡片。
 *
 * 触觉：两个按钮各震一下。确认/取消都是有后果的操作，按下去没反馈时
 * 用户会怀疑「是不是没点中」，尤其在弹窗刚出现的头几百毫秒。
 */
import { HapticService } from '../service/HapticService';
@CustomDialog
export struct AppDialog {
  controller?: CustomDialogController;
  title: string = '';
  message: string = '';
  cancelText: string = '取消';
  confirmText: string = '确认';
  /** true = 确认按钮用系统红；false = 用主题绿 */
  danger: boolean = true;
  onConfirm: () => void = (): void => {};

  private close(): void {
    this.controller?.close();
  }

  private cancel(): void {
    HapticService.tap();
    this.close();
  }

  private confirm(): void {
    HapticService.confirm();
    this.close();
    this.onConfirm();
  }

  build() {
    Column() {
      // 文案区：标题与正文之间 12vp，整体左右 20vp、上 24vp
      Column() {
        Text(this.title)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
          .lineHeight(24)
          .width('100%')
          .textAlign(TextAlign.Center)
        Text(this.message)
          .fontSize(14)
          .fontColor('#666666')
          .lineHeight(21)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ top: 12 })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 24, bottom: 22 })

      // 极细的贯穿分割线（0.5vp = 1px 级别）
      Divider().color('#E5E5EA').strokeWidth(0.5)

      // 按钮区：整体高 50vp，两枚按钮各占一半，中间一根短竖线
      Row() {
        Row() {
          Text(this.cancelText).fontSize(16).fontColor('#333333')
        }
        .layoutWeight(1)
        .height(50)
        .justifyContent(FlexAlign.Center)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityLevel('yes')
        .onClick((): void => { this.cancel(); })

        Divider()
          .vertical(true)
          .height(22)
          .strokeWidth(0.5)
          .color('#E5E5EA')

        Row() {
          Text(this.confirmText)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.danger ? '#FF3B30' : '#059669')
        }
        .layoutWeight(1)
        .height(50)
        .justifyContent(FlexAlign.Center)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityLevel('yes')
        .onClick((): void => { this.confirm(); })
      }
      .width('100%')
      .height(50)
    }
    // 这里原本跟了一个 .clip(true)：clip(boolean) 已被标记废弃，而 clipShape 需要写死宽高。
    // 卡片内部没有任何带背景的子节点（只有文字和 0.5vp 分割线），不裁剪也不会溢出圆角。
    .width(320)
    .backgroundColor('#FFFFFF')
    .borderRadius(18)
  }
}
