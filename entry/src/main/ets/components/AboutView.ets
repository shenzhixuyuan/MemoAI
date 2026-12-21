import { common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { LineIcon } from './LineIcon';
import { uiFont } from '../service/AppearanceService';
import { HapticService } from '../service/HapticService';
import { SETTING_ROW_PAD_V, SETTING_CARD_PAD_V, SETTING_CARD_GAP } from './SettingsKit';

/** 项目开源仓库（点「开源仓库」用系统浏览器打开） */
const REPO_URL: string = 'https://github.com/shenzhixuyuan/MemoAI';
const REPO_LABEL: string = 'github.com/shenzhixuyuan/MemoAI';

/** 关于页的一行：图标砖 + 标题/副标题 + 箭头，整行可点 */
@Component
struct AboutRow {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop icon: string = 'note';
  @Prop title: string = '';
  @Prop subtitle: string = '';
  onTap: () => void = (): void => {};

  build() {
    Row({ space: 12 }) {
      Row() {
        LineIcon({ name: this.icon, color: '#059669', iconSize: 18, filled: false })
      }
      .width(34).height(34).borderRadius(10)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#ECFDF5')
      .accessibilityLevel('no')

      Column({ space: 2 }) {
        Text(this.title).fontSize(uiFont(15)).fontWeight(FontWeight.Medium)
          .fontColor('#232323').fontFamily(this.interfaceFont).lineHeight(uiFont(21)).maxLines(1)
          .accessibilityRole(AccessibilityRoleType.TEXT)
        Text(this.subtitle).fontSize(uiFont(11)).fontColor('#8C8C8C')
          .lineHeight(uiFont(17)).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .accessibilityRole(AccessibilityRoleType.TEXT)
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)
      .accessibilityRole(AccessibilityRoleType.TEXT).accessibilityLevel('no')

      Text('›').fontSize(uiFont(20)).fontColor('#C9C9C9')
        .accessibilityRole(AccessibilityRoleType.TEXT).accessibilityLevel('no')
    }
    .width('100%').padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityLevel('yes')
    .accessibilityText(this.title + '，' + this.subtitle)
    .onClick((): void => { HapticService.tap(); this.onTap(); })
  }
}

/**
 * 关于 MemoAI：品牌头（机器人图标 + 名称 + 版本）+ 开源许可 / 开源仓库入口。
 * 版本号由父组件读 bundleManager 传入，仓库用系统浏览器打开。
 */
@Component
export struct AboutView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop versionName: string = '';
  /** 开源许可在设置页是「子页的子页」，回退目标由父组件决定 */
  onOpenLicense: () => void = (): void => {};
  /** 记忆功能说明也是子页的子页，同样由父组件负责返回 */
  onOpenGuide: () => void = (): void => {};

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  private openRepo(): void {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      this.toast('打开浏览器失败，请手动访问 ' + REPO_LABEL);
      return;
    }
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: REPO_URL
    };
    (host as common.UIAbilityContext).startAbility(want).catch((err: BusinessError): void => {
      this.toast('没有找到可用浏览器，请手动访问 ' + REPO_LABEL);
      console.error('open repo failed: ' + err.message);
    });
  }

  build() {
    Column({ space: SETTING_CARD_GAP }) {
      // 品牌头：图标 + 名称 + 一句话定位 + 版本胶囊
      Column({ space: 0 }) {
        Image($r('app.media.ic_robot_hero'))
          .width(84).height(84).objectFit(ImageFit.Contain)
          .draggable(false)
          .accessibilityLevel('no')
        Text('MemoAI')
          .fontSize(uiFont(24)).fontWeight(FontWeight.Bold).fontColor('#1F2D26')
          .letterSpacing(0.4).margin({ top: 14 })
          .accessibilityRole(AccessibilityRoleType.TEXT)
        Text('会记住你的 AI 伙伴')
          .fontSize(uiFont(12)).fontColor('#8C8C8C').margin({ top: 5 })
          .accessibilityRole(AccessibilityRoleType.TEXT)

        Row({ space: 5 }) {
          Text('版本').fontSize(uiFont(10)).fontColor('#3E7153')
          Text(this.versionName.length > 0 ? this.versionName : '未知')
            .fontSize(uiFont(11)).fontWeight(FontWeight.Medium).fontColor('#3E7153')
        }
        .padding({ left: 10, right: 10, top: 3, bottom: 3 })
        .backgroundColor('#ECFDF5').borderRadius(10)
        .margin({ top: 12 })
        .accessibilityGroup(true)
        .accessibilityRole(AccessibilityRoleType.TEXT)
        .accessibilityLevel('yes')
        .accessibilityText('版本号，' + (this.versionName.length > 0 ? this.versionName : '未知'))
      }
      .width('100%')
      .padding({ top: 26, bottom: 24 })
      .backgroundColor('#FFFFFF').borderRadius(20)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      Column({ space: 0 }) {
        AboutRow({
          icon: 'list', title: '记忆是怎么工作的', subtitle: '来源、总结与注入顺序',
          onTap: (): void => { this.onOpenGuide(); }
        })
        Column() {
          Divider().color('#EBEFEC').strokeWidth(0.5)
        }
        .width('100%').padding({ left: 14, right: 14 })
        AboutRow({
          icon: 'note', title: '开源许可', subtitle: '第三方代码与 MIT 许可证全文',
          onTap: (): void => { this.onOpenLicense(); }
        })
        Column() {
          Divider().color('#EBEFEC').strokeWidth(0.5)
        }
        .width('100%').padding({ left: 14, right: 14 })
        AboutRow({
          icon: 'code', title: '开源仓库', subtitle: REPO_LABEL,
          onTap: (): void => { this.openRepo(); }
        })
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      Text('所有对话、记忆与便签默认只存本机；只有你发出的对话会经网络送往你自己配置的模型服务。')
        .fontSize(uiFont(11)).fontColor('#B3B3B3').lineHeight(uiFont(18))
        .width('100%').textAlign(TextAlign.Center)
        .padding({ left: 20, right: 20, top: 4 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }
}
