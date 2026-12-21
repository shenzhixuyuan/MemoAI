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
import {
  LocalBackupItem, LocalBackupService, NotesExportResult, NotesImportResult
} from '../service/LocalBackupService';
import { HapticService } from '../service/HapticService';
import { SettingRow, SettingsSectionTitle, SETTING_CARD_PAD_V } from './SettingsKit';

@Component
export struct BackupView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 本机备份份数与最近一份时间：让用户不点进去也知道有没有备份 */
  @State localCount: number = 0;
  @State localLatest: number = 0;
  @State lastSyncAt: number = 0;
  @State serverConfigured: boolean = false;
  /** 正在导出便签 Markdown（防连点） */
  @State exportingNotes: boolean = false;
  /** 正在导入 Markdown 便签（防连点） */
  @State importingNotes: boolean = false;

  onOpenLocal: () => void = (): void => {};
  onOpenDav: () => void = (): void => {};

  private local: LocalBackupService = new LocalBackupService();

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1800 });
  }

  /** 导出全部便签为 Markdown（用户自己选目录；取消不算失败） */
  private async exportNotes(): Promise<void> {
    if (this.exportingNotes) {
      return;
    }
    HapticService.tap();
    this.exportingNotes = true;
    try {
      const r: NotesExportResult = await this.local.exportNotesMarkdown();
      if (r.uri.length > 0) {
        this.toast('已导出 ' + String(r.count) + ' 条便签为 Markdown');
      }
    } catch (e) {
      this.toast('导出失败：' + (e as Error).message);
    }
    this.exportingNotes = false;
  }

  /** 选 .md 文件导入成便签（重复内容跳过） */
  private async importNotes(): Promise<void> {
    if (this.importingNotes) {
      return;
    }
    HapticService.tap();
    this.importingNotes = true;
    try {
      const r: NotesImportResult = await this.local.importNotesMarkdown();
      if (r.files > 0) {
        this.toast(r.count > 0 ? '已导入 ' + String(r.count) + ' 条便签'
          : '这些内容已经在便签里了，没有新增');
      }
    } catch (e) {
      this.toast('导入失败：' + (e as Error).message);
    }
    this.importingNotes = false;
  }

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
      // 子页容器统一给 16 的页边距，而这个标题自己还带 14 的顶距，首屏就比系统设置那类
      // 直接开卡片的页面整体低一档。这里把自带的那段抵掉，两页第一行落在同一条基线上。
      SettingsSectionTitle({ title: '备份位置', accent: true }).margin({ top: -12 })

      Column({ space: 0 }) {
        SettingRow({
          icon: 'database', title: '本机备份', subtitle: this.localSubtitle(),
          onTap: (): void => { this.onOpenLocal(); }
        })
        SettingRow({
          icon: 'cloud', title: 'WebDAV 云端', subtitle: this.davSubtitle(),
          onTap: (): void => { this.onOpenDav(); }
        })
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      Text('两种备份都是整库快照：记忆、便签（含回收站）、对话、文件夹。' +
        '本机备份不需要网络、适合改动前留回滚点；WebDAV 适合换机迁移与异地备份。')
        .fontSize(uiFont(11)).fontColor('#B3B3B3').lineHeight(uiFont(18)).width('100%')
        .padding({ left: 4, right: 4, top: 8 })

      // 导出：只给标准 Markdown 便签（Flomo / Obsidian 通用），与整库 JSON 备份分开
      SettingsSectionTitle({ title: '导出 / 导入' }).margin({ top: 12 })
      Column({ space: 0 }) {
        SettingRow({
          icon: 'note',
          title: this.exportingNotes ? '正在导出…' : '便签导出为 Markdown',
          subtitle: '全部便签 · 标签写成 #tag · Flomo / Obsidian 可读',
          onTap: (): void => { this.exportNotes(); }
        })
        SettingRow({
          icon: 'note',
          title: this.importingNotes ? '正在导入…' : '导入 Markdown 便签',
          subtitle: '选 .md 文件 · Obsidian 笔记也行 · 重复的跳过',
          onTap: (): void => { this.importNotes(); }
        })
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
