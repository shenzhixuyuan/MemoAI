import { util } from '@kit.ArkTS';
import { uiFont } from '../service/AppearanceService';

/**
 * 开源许可展示页：直接读取 rawfile 里的 THIRD_PARTY_LICENSES.md。
 * 与仓库根目录的源文件保持同一份内容，改许可时只需同步复制一次。
 */
@Component
export struct LicenseView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @State content: string = '';
  @State failed: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    try {
      const bytes: Uint8Array = await getContext(this).resourceManager
        .getRawFileContent('THIRD_PARTY_LICENSES.md');
      this.content = util.TextDecoder.create('utf-8').decodeToString(bytes);
    } catch (e) {
      this.failed = true;
      this.content = '许可证文件读取失败：' + (e as Error).message;
    }
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Column().width(3).height(16).backgroundColor('#10B981').borderRadius(2)
        Text('第三方代码与许可')
          .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont)
      }
      .width('100%').alignItems(VerticalAlign.Center)

      Text(this.content.length > 0 ? this.content : '正在读取…')
        .fontSize(uiFont(12))
        .lineHeight(uiFont(19))
        .fontColor('#333333')
        .fontFamily(this.interfaceFont)
        .width('100%')
        .wordBreak(WordBreak.BREAK_WORD)
        .copyOption(CopyOptions.LocalDevice)
        .padding({ bottom: 8 })

      if (this.failed) {
        Text('可重新进入本页重试；若仍失败，请检查安装包是否包含 rawfile/THIRD_PARTY_LICENSES.md')
          .fontSize(uiFont(11)).fontColor('#C0584A').lineHeight(uiFont(17)).width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
    .alignItems(HorizontalAlign.Start)
  }
}
