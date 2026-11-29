import { WebDavConfig, ConfigService } from '../service/ConfigService';
import { WebDavService } from '../service/WebDavService';

/** WebDAV 云端快照同步设置页 */
@Component
export struct WebDavView {
  @State serverUrl: string = '';
  @State username: string = '';
  @State password: string = '';
  @State autoSync: boolean = false;
  @State hint: string = '';
  @State busy: string = '';
  @State lastSyncAt: number = 0;

  private service: WebDavService = new WebDavService();

  aboutToAppear(): void {
    ConfigService.getWebDavConfig().then((config: WebDavConfig): void => {
      this.serverUrl = config.serverUrl;
      this.username = config.username;
      this.password = config.password;
      this.autoSync = config.autoSync;
      this.lastSyncAt = config.lastSyncAt;
    });
  }

  private async save(): Promise<void> {
    const config: WebDavConfig = {
      serverUrl: this.serverUrl.trim(),
      username: this.username.trim(),
      password: this.password,
      autoSync: this.autoSync,
      lastSyncAt: this.lastSyncAt
    };
    if (config.serverUrl.length === 0) {
      this.hint = '请填写服务器地址';
      return;
    }
    await ConfigService.setWebDavConfig(config);
    this.hint = '已保存（密码仅存本机）';
  }

  private async test(): Promise<void> {
    await this.save();
    this.busy = '正在测试连接…';
    this.hint = '';
    try {
      const config: WebDavConfig = await ConfigService.getWebDavConfig();
      this.hint = await this.service.testConnection(config);
    } catch (e) {
      this.hint = (e as Error).message;
    } finally {
      this.busy = '';
    }
  }

  private async upload(): Promise<void> {
    await this.save();
    this.busy = '正在上传快照…';
    this.hint = '';
    try {
      this.hint = await this.service.upload();
      this.lastSyncAt = Date.now();
    } catch (e) {
      this.hint = (e as Error).message;
    } finally {
      this.busy = '';
    }
  }

  private async download(): Promise<void> {
    await this.save();
    this.busy = '正在恢复快照…';
    this.hint = '';
    try {
      this.hint = await this.service.download();
      this.lastSyncAt = Date.now();
    } catch (e) {
      this.hint = (e as Error).message;
    } finally {
      this.busy = '';
    }
  }

  build() {
    Column({ space: 10 }) {
      Text('服务器地址').fontSize(12).fontColor('#8C8C8C').width('100%')
      TextInput({ text: this.serverUrl, placeholder: 'https://dav.example.com/dav/' })
        .height(40).fontSize(14).backgroundColor('#FFFFFF').borderRadius(10).border({ width: 1, color: '#E5E5E5' }).padding({ left: 12, right: 12 })
        .onChange((v: string): void => { this.serverUrl = v; })

      Text('用户名').fontSize(12).fontColor('#8C8C8C').width('100%')
      TextInput({ text: this.username, placeholder: '账号邮箱' })
        .height(40).fontSize(14).backgroundColor('#FFFFFF').borderRadius(10).border({ width: 1, color: '#E5E5E5' }).padding({ left: 12, right: 12 })
        .onChange((v: string): void => { this.username = v; })

      Text('密码 / 应用密码').fontSize(12).fontColor('#8C8C8C').width('100%')
      TextInput({ text: this.password, placeholder: '应用专用密码' })
        .type(InputType.Password)
        .height(40).fontSize(14).backgroundColor('#FFFFFF').borderRadius(10).border({ width: 1, color: '#E5E5E5' }).padding({ left: 12, right: 12 })
        .onChange((v: string): void => { this.password = v; })

      Row() {
        Column({ space: 2 }) {
          Text('进入应用时自动上传').fontSize(14).fontColor('#333')
          Text('仅本地数据变化时建议开启').fontSize(11).fontColor('#B3B3B3')
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.autoSync })
          .onChange((v: boolean): void => { this.autoSync = v; this.save(); })
      }.width('100%').padding(12).backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
      .justifyContent(FlexAlign.SpaceBetween).alignItems(VerticalAlign.Center)

      Row({ space: 10 }) {
        Button('测试连接').layoutWeight(1).height(36).backgroundColor('#FFFFFF')
          .borderRadius(18).fontColor('#059669').onClick((): void => { this.test(); })
        Button('保存设置').layoutWeight(1).height(36).backgroundColor('#FFFFFF')
          .borderRadius(18).fontColor('#059669').onClick((): void => { this.save(); })
      }.width('100%')

      Row({ space: 10 }) {
        Button('上传到云端').layoutWeight(1).height(38).backgroundColor('#10B981')
          .borderRadius(19).fontColor('#FFFFFF')
          .onClick((): void => { this.upload(); })

        Button('从云端恢复').layoutWeight(1).height(38).backgroundColor('#FFFFFF')
          .borderRadius(19).fontColor('#D9483B')
          .border({ width: 1, color: '#D9483B' })
          .onClick((): void => { this.download(); })
      }.width('100%')

      if (this.lastSyncAt > 0) {
        Text('最近同步：' + new Date(this.lastSyncAt).toLocaleString())
          .fontSize(11).fontColor('#B3B3B3')
      }
      if (this.busy.length > 0) {
        Text(this.busy).fontSize(12).fontColor('#8C8C8C')
      }
      if (this.hint.length > 0) {
        Text(this.hint).fontSize(12).fontColor('#10B981')
      }

      Text('采用云端快照模式：上传会把本机记忆/便签/对话打包成一个 JSON 文件覆盖云端；恢复会用云端快照覆盖本机数据。恢复前请先上传备份当前数据。')
        .fontSize(11).fontColor('#B3B3B3').margin({ top: 8 })
    }
    .width('100%').padding(16)
  }
}
