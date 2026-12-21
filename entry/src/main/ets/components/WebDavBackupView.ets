/**
 * WebDAV 云端备份（设置 → 备份与恢复 → WebDAV 云端）。
 *
 * 覆盖式快照：上传用本机数据覆盖云端那一份，恢复用云端覆盖本机。
 * 恢复前先在本机存一份回滚点（LocalBackupService，标 auto），失败就中止。
 */
import { WebDavConfig, ConfigService } from '../service/ConfigService';
import { uiFont } from '../service/AppearanceService';
import { WebDavService } from '../service/WebDavService';
import { LocalBackupService } from '../service/LocalBackupService';
import { SettingsSectionTitle } from './SettingsKit';
import { AppDialog } from './AppDialog';
import { HapticService } from '../service/HapticService';

@Component
export struct WebDavBackupView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @State serverUrl: string = '';
  @State username: string = '';
  @State password: string = '';
  @State autoSync: boolean = false;
  @State lastSyncAt: number = 0;
  @State busy: string = '';
  @State hint: string = '';
  @State hintOk: boolean = true;

  private dav: WebDavService = new WebDavService();
  private local: LocalBackupService = new LocalBackupService();

  private restoreDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '从云端恢复',
      message: '将用云端快照覆盖当前全部记忆、便签与对话记录，当前数据无法找回。' +
        '恢复前会自动在本机存一份回滚点。确定继续吗？',
      confirmText: '覆盖恢复',
      danger: true,
      onConfirm: (): void => { this.doDownload(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  aboutToAppear(): void {
    ConfigService.getWebDavConfig().then((config: WebDavConfig): void => {
      this.serverUrl = config.serverUrl;
      this.username = config.username;
      this.password = config.password;
      this.autoSync = config.autoSync;
      this.lastSyncAt = config.lastSyncAt;
    });
  }

  private say(text: string, ok: boolean): void {
    this.hint = text;
    this.hintOk = ok;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  private async save(): Promise<boolean> {
    const config: WebDavConfig = {
      serverUrl: this.serverUrl.trim(),
      username: this.username.trim(),
      password: this.password,
      autoSync: this.autoSync,
      lastSyncAt: this.lastSyncAt
    };
    if (config.serverUrl.length === 0) {
      this.say('请填写服务器地址', false);
      return false;
    }
    await ConfigService.setWebDavConfig(config);
    return true;
  }

  private async test(): Promise<void> {
    const saved: boolean = await this.save();
    if (!saved) {
      return;
    }
    this.busy = '正在测试连接…';
    this.hint = '';
    try {
      const config: WebDavConfig = await ConfigService.getWebDavConfig();
      this.say(await this.dav.testConnection(config), true);
    } catch (e) {
      this.say((e as Error).message, false);
    } finally {
      this.busy = '';
    }
  }

  private async upload(): Promise<void> {
    const saved: boolean = await this.save();
    if (!saved) {
      return;
    }
    this.busy = '正在上传快照…';
    this.hint = '';
    try {
      this.say(await this.dav.upload(), true);
      this.lastSyncAt = Date.now();
      await this.save();
      this.toast('已上传到云端');
    } catch (e) {
      this.say((e as Error).message, false);
    } finally {
      this.busy = '';
    }
  }

  private async doDownload(): Promise<void> {
    this.busy = '正在备份当前数据…';
    this.hint = '';
    // 云端快照要覆盖本机：先在本地留一份回滚点，存不下就别开始
    try {
      await this.local.create(true);
    } catch (e) {
      this.busy = '';
      this.say('已中止：无法为当前数据创建回滚点（' + (e as Error).message + '）', false);
      return;
    }
    this.busy = '正在恢复云端快照…';
    try {
      this.say(await this.dav.download(), true);
      this.lastSyncAt = Date.now();
      this.toast('恢复完成');
    } catch (e) {
      this.say((e as Error).message, false);
    } finally {
      this.busy = '';
    }
  }

  @Builder
  inputField(label: string, value: string, placeholder: string, isPassword: boolean,
    onChange: (v: string) => void) {
    Column({ space: 6 }) {
      Text(label).fontSize(uiFont(12)).fontColor('#8C8C8C').width('100%')
      TextInput({ text: value, placeholder: placeholder })
        .type(isPassword ? InputType.Password : InputType.Normal)
        .height(40).fontSize(uiFont(14)).backgroundColor('#FFFFFF')
        .borderRadius(10).border({ width: 1, color: '#E5E5E5' })
        .padding({ left: 12, right: 12 })
        .onChange((v: string): void => { onChange(v); })
    }
    .width('100%').padding({ left: 16, right: 16, top: 16, bottom: 0 })
  }

  build() {
    Column() {
      SettingsSectionTitle({ title: 'WebDAV 云端', accent: true })

      Column() {
        Column({ space: 3 }) {
          Text('传到自己的 WebDAV 目录，用于换机迁移与异地备份')
            .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont).width('100%')
          Text('上传会用本机数据覆盖云端那一份；恢复会用云端覆盖本机')
            .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17)).width('100%')
        }
        .width('100%').alignItems(HorizontalAlign.Start)
        .padding({ left: 16, right: 16, top: 12, bottom: 4 })

        this.inputField('服务器地址', this.serverUrl, 'https://dav.example.com/dav/', false,
          (v: string): void => { this.serverUrl = v; })
        this.inputField('用户名', this.username, '账号邮箱', false,
          (v: string): void => { this.username = v; })
        this.inputField('密码 / 应用密码', this.password, '应用专用密码', true,
          (v: string): void => { this.password = v; })

        Row() {
          Column({ space: 2 }) {
            Text('进入应用时自动上传').fontSize(uiFont(14)).fontColor('#333')
            Text('仅在需要"随时有一份云端副本"时开启').fontSize(uiFont(11)).fontColor('#B3B3B3')
          }
          .alignItems(HorizontalAlign.Start).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.autoSync })
            .onChange((v: boolean): void => { HapticService.tap(); this.autoSync = v; this.save(); })
        }
        .width('100%').padding({ left: 16, right: 16, top: 16, bottom: 16 })
        .justifyContent(FlexAlign.SpaceBetween).alignItems(VerticalAlign.Center)

        Row({ space: 10 }) {
          Button('测试连接').layoutWeight(1).height(36).backgroundColor('#F5F7F6')
            .borderRadius(18).fontColor('#059669').fontFamily(this.interfaceFont).fontSize(uiFont(14))
            .onClick((): void => { HapticService.tap(); this.test(); })
          Button('保存设置').layoutWeight(1).height(36).backgroundColor('#F5F7F6')
            .borderRadius(18).fontColor('#059669').fontFamily(this.interfaceFont).fontSize(uiFont(14))
            .onClick((): void => {
              this.save().then((ok: boolean): void => {
                if (ok) { this.toast('已保存（密码仅存本机）'); }
              });
            })
        }
        .width('100%').padding({ left: 16, right: 16, top: 12 })

        Row({ space: 10 }) {
          Button('上传到云端').layoutWeight(1).height(38).backgroundColor('#10B981')
            .borderRadius(19).fontColor('#FFFFFF').fontSize(uiFont(14))
            .onClick((): void => { HapticService.confirm(); this.upload(); })
          Button('从云端恢复').layoutWeight(1).height(38).backgroundColor('#FFFFFF')
            .borderRadius(19).fontColor('#D9483B').fontSize(uiFont(14))
            .border({ width: 1, color: '#D9483B' })
            .onClick((): void => { HapticService.tap(); this.restoreDialog.open(); })
        }
        .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 16 })
      }
      .width('100%').backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      Text('服务器需允许对目标路径 PUT / GET，不依赖 PROPFIND / MKCOL（坚果云等标准 WebDAV 可用，建议填应用专用密码）。' +
        '云端只有一份固定文件名快照，上传即覆盖。')
        .fontSize(uiFont(11)).fontColor('#B3B3B3').lineHeight(uiFont(18)).width('100%')
        .padding({ left: 4, right: 4, top: 8 })

      Column({ space: 4 }) {
        if (this.busy.length > 0) {
          Text(this.busy).fontSize(uiFont(12)).fontColor('#8C8C8C').width('100%')
        }
        if (this.lastSyncAt > 0) {
          Text('最近云端同步：' + new Date(this.lastSyncAt).toLocaleString())
            .fontSize(uiFont(11)).fontColor('#B3B3B3').width('100%')
        }
        if (this.hint.length > 0) {
          Text(this.hint)
            .fontSize(uiFont(12)).fontColor(this.hintOk ? '#10B981' : '#D9483B')
            .lineHeight(uiFont(18)).width('100%')
        }
      }
      .width('100%').padding({ left: 4, right: 4, top: 10 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
