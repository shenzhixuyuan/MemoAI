/**
 * 备份与恢复（设置 → 备份与恢复）入口页。
 *
 * 原来两套备份挤在同一个滚动页里，本机列表 + 一整套 WebDAV 表单连着排，
 * 视觉上又长又挤、也分不清「哪个按钮属于哪套」。现在这里只留两个列表项，
 * 点进去各自一页：本机备份在本地文件，云端备份走 WebDAV。
 *
 * 两页共用同一份快照格式与同一个恢复入口（MemoryService.importSnapshot），
 * 只有「存到哪」不同 —— 恢复逻辑不能写两份，否则迟早出现「云端能恢复、本机恢复错位」。
 */
import { WebDavConfig, ConfigService } from '../service/ConfigService';
import { uiFont } from '../service/AppearanceService';
import { LocalBackupItem, LocalBackupService } from '../service/LocalBackupService';
import { SettingRow, SettingsSectionTitle } from './SettingsKit';

@Component
export struct BackupView {
  /** 本机备份份数与最近一份时间：让用户不点进去也知道有没有备份 */
  @State localCount: number = 0;
  @State localLatest: number = 0;
  @State lastSyncAt: number = 0;
  @State serverConfigured: boolean = false;

  onOpenLocal: () => void = (): void => {};
  onOpenDav: () => void = (): void => {};

  private local: LocalBackupService = new LocalBackupService();

  aboutToAppear(): void {
    this.refresh();
  }

  private async refresh(): Promise<void> {
    try {
      const items: LocalBackupItem[] = await this.local.list();
      this.localCount = items.length;
      this.localLatest = items.length > 0 ? items[0].at : 0;
    } catch (e) {
      this.localCount = 0;
      this.localLatest = 0;
    }
    try {
      const config: WebDavConfig = await ConfigService.getWebDavConfig();
      this.serverConfigured = config.serverUrl.trim().length > 0;
      this.lastSyncAt = config.lastSyncAt;
    } catch (e) {
      this.serverConfigured = false;
      this.lastSyncAt = 0;
    }
  }

  private localSubtitle(): string {
    if (this.localCount === 0) {
      return '还没有备份';
    }
    return this.localCount + ' 份 · ' + LocalBackupService.formatTime(this.localLatest);
  }

  private davSubtitle(): string {
    if (!this.serverConfigured) {
      return '未配置服务器';
    }
    if (this.lastSyncAt <= 0) {
      return '已配置 · 还没上传过';
    }
    return '已同步 · ' + LocalBackupService.formatTime(this.lastSyncAt);
  }

  build() {
    Column() {
      SettingsSectionTitle({ title: '备份位置' })

      Column({ space: 4 }) {
        SettingRow({
          icon: 'database', title: '本机备份', subtitle: this.localSubtitle(),
          onTap: (): void => { this.onOpenLocal(); }
        })
        SettingRow({
          icon: 'cloud', title: 'WebDAV 云端', subtitle: this.davSubtitle(),
          onTap: (): void => { this.onOpenDav(); }
        })
      }
      .width('100%').padding({ top: 6, bottom: 6 })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      Text('两种备份都是整库快照：记忆、便签（含回收站）、对话、文件夹。' +
        '本机备份不需要网络、适合改动前留回滚点；WebDAV 适合换机迁移与异地备份。')
        .fontSize(uiFont(11)).fontColor('#B3B3B3').lineHeight(uiFont(18)).width('100%')
        .padding({ left: 4, right: 4, top: 8 })

      Text('服务商与 API Key、头像、外观等设置不在备份里，换机后需重新配置。')
        .fontSize(uiFont(11)).fontColor('#B3B3B3').lineHeight(uiFont(18)).width('100%')
        .padding({ left: 4, right: 4, top: 4 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
