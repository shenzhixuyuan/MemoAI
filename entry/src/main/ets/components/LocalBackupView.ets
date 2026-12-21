/**
 * 本机备份（设置 → 备份与恢复 → 本机备份）。
 *
 * 文件写在应用私有目录 `files/backups`，无需网络，适合"改动数据之前先存一份"。
 * 最多保留 10 份，超出按时间从旧到新清理；覆盖式恢复前会自动再存一份回滚点。
 *
 * 注意：私有目录用户拿不到，卸载应用会一起删除 —— 换机请走 WebDAV。
 */
import {
  ExternalBackupInfo, LocalBackupInfo, LocalBackupItem, LocalBackupResult, LocalBackupService
} from '../service/LocalBackupService';
import {
  SettingsDivider, SettingsSectionTitle,
  SETTING_ROW_PAD_V, SETTING_ROW_MIN_H, SETTING_CARD_PAD_V
} from './SettingsKit';
import { AppDialog } from './AppDialog';
import { uiFont } from '../service/AppearanceService';
import { HapticService } from '../service/HapticService';

@Component
export struct LocalBackupView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @State items: LocalBackupItem[] = [];
  /** 正在进行的长操作文案（空 = 空闲） */
  @State busy: string = '';
  /** 操作回执 */
  @State hint: string = '';
  @State hintOk: boolean = true;

  /** 待恢复 / 待删除的文件名 */
  @State pendingName: string = '';
  /** 恢复确认弹窗正文：按这份备份的实际内容动态拼接 */
  @State restoreMsg: string = '';
  /** 从外部文件恢复：选中的 uri 与确认文案 */
  @State pendingUri: string = '';
  @State importMsg: string = '';

  private local: LocalBackupService = new LocalBackupService();

  private restoreDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '从本机备份恢复',
      message: this.restoreMsg,
      confirmText: '覆盖恢复',
      danger: true,
      onConfirm: (): void => { this.doRestore(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  private importDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '从文件恢复',
      message: this.importMsg,
      confirmText: '覆盖恢复',
      danger: true,
      onConfirm: (): void => { this.doImport(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  private deleteDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '删除这份备份',
      message: '只会删掉这一个备份文件，不影响当前数据。删除后无法找回。',
      confirmText: '删除',
      danger: true,
      onConfirm: (): void => { this.doRemove(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });
  aboutToAppear(): void {
    this.refreshList();
  }

  private say(text: string, ok: boolean): void {
    this.hint = text;
    this.hintOk = ok;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  private async refreshList(): Promise<void> {
    try {
      this.items = await this.local.list();
    } catch (e) {
      this.items = [];
      this.say('读取备份目录失败：' + (e as Error).message, false);
    }
  }

  private async createBackup(): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    this.busy = '正在打包本机数据…';
    this.hint = '';
    try {
      const result: LocalBackupResult = await this.local.create(false);
      await this.refreshList();
      this.say('已备份：记忆 ' + result.memories + ' / 便签 ' + result.notes + ' / 对话 ' + result.chats +
        ' 条（' + LocalBackupService.formatSize(result.size) + '）', true);
      this.toast('本机备份完成');
    } catch (e) {
      this.say('备份失败：' + (e as Error).message, false);
    } finally {
      this.busy = '';
    }
  }

  /** 点「恢复」先只读解析这一份的内容，把"要覆盖什么"写清楚再让用户确认 */
  private async askRestore(item: LocalBackupItem): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    this.busy = '正在读取备份…';
    this.hint = '';
    try {
      const info: LocalBackupInfo = await this.local.inspect(item.name);
      this.pendingName = item.name;
      this.restoreMsg = '这份备份（' + LocalBackupService.formatTime(item.at) + '，' +
        LocalBackupService.formatSize(item.size) + '）包含记忆 ' + info.memories + ' 条、便签 ' +
        info.notes + ' 条、对话 ' + info.chats + ' 条。\n\n恢复会用整库覆盖当前数据，' +
        '当前数据无法找回（恢复前会自动存一份回滚点）。确定继续吗？';
      this.restoreDialog.open();
    } catch (e) {
      this.say('无法读取这份备份：' + (e as Error).message, false);
    } finally {
      this.busy = '';
    }
  }

  private async doRestore(): Promise<void> {
    const name: string = this.pendingName;
    if (name.length === 0) {
      return;
    }
    this.pendingName = '';
    this.busy = '正在备份当前数据…';
    this.hint = '';
    // 回滚点：存不下来就中止，不能"旧数据没了、新数据也没进来"
    try {
      await this.local.create(true);
    } catch (e) {
      this.busy = '';
      this.say('已中止：无法为当前数据创建回滚点（' + (e as Error).message + '）', false);
      return;
    }
    await this.refreshList();
    this.busy = '正在恢复本机备份…';
    try {
      const counts: number[] = await this.local.restore(name);
      this.say('已恢复：记忆 ' + counts[0] + ' / 便签 ' + counts[1] + ' / 对话 ' + counts[2] +
        ' 条。恢复前的数据已自动备份，可在列表里回滚。', true);
      this.toast('恢复完成');
    } catch (e) {
      this.say('恢复失败：' + (e as Error).message, false);
    } finally {
      this.busy = '';
      await this.refreshList();
    }
  }

  private askRemove(item: LocalBackupItem): void {
    this.pendingName = item.name;
    this.deleteDialog.open();
  }

  private async doRemove(): Promise<void> {
    const name: string = this.pendingName;
    if (name.length === 0) {
      return;
    }
    this.pendingName = '';
    try {
      await this.local.remove(name);
      await this.refreshList();
      this.toast('已删除这份备份');
    } catch (e) {
      this.say('删除失败：' + (e as Error).message, false);
    }
  }

  /**
   * 导出成用户可见的文件：走系统文件选择器，用户自己选目录（默认下载目录）。
   * 与「立即备份」的区别是落地位置 —— 私有目录那份拿不出来，这份能拷到电脑、能换机带走。
   */
  private async exportFile(): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    this.busy = '正在打包当前数据…';
    this.hint = '';
    try {
      const uri: string = await this.local.exportToFile();
      if (uri.length === 0) {
        // 用户在选择器里点了取消：不算失败，也不要留一条"已导出"的假回执
        this.hint = '';
        return;
      }
      const name: string = decodeURIComponent(uri.substring(uri.lastIndexOf('/') + 1));
      this.say('已导出「' + name + '」。可在文件管理的下载目录里找到，拷到电脑或其他手机都行。', true);
      this.toast('已导出备份文件');
    } catch (e) {
      this.say('导出失败：' + (e as Error).message, false);
    } finally {
      this.busy = '';
    }
  }

  /** 选一个外部备份文件，先只读解析出条数，再让用户确认覆盖 */
  private async pickImport(): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    this.busy = '正在读取文件…';
    this.hint = '';
    try {
      const info: ExternalBackupInfo | undefined = await this.local.pickFile();
      if (info === undefined) {
        return;
      }
      this.pendingUri = info.uri;
      this.importMsg = '文件「' + info.fileName + '」' +
        (info.at > 0 ? '（导出于 ' + LocalBackupService.formatTime(info.at) + '）' : '') +
        ' 包含记忆 ' + info.memories + ' 条、便签 ' + info.notes + ' 条、对话 ' + info.chats + ' 条。\n\n' +
        '恢复会用整库覆盖当前数据，当前数据无法找回（恢复前会自动存一份回滚点）。确定继续吗？';
      this.importDialog.open();
    } catch (e) {
      this.say('无法读取这个文件：' + (e as Error).message, false);
    } finally {
      this.busy = '';
    }
  }

  private async doImport(): Promise<void> {
    const uri: string = this.pendingUri;
    if (uri.length === 0) {
      return;
    }
    this.pendingUri = '';
    this.busy = '正在备份当前数据…';
    this.hint = '';
    // 同本机恢复：回滚点存不下就中止，不能"旧数据没了、新数据也没进来"
    try {
      await this.local.create(true);
    } catch (e) {
      this.busy = '';
      this.say('已中止：无法为当前数据创建回滚点（' + (e as Error).message + '）', false);
      return;
    }
    await this.refreshList();
    this.busy = '正在从文件恢复…';
    try {
      const counts: number[] = await this.local.restoreFromFile(uri);
      this.say('已从文件恢复：记忆 ' + counts[0] + ' / 便签 ' + counts[1] + ' / 对话 ' + counts[2] +
        ' 条。恢复前的数据已自动备份，可在上方列表里回滚。', true);
      this.toast('恢复完成');
    } catch (e) {
      this.say('恢复失败：' + (e as Error).message, false);
    } finally {
      this.busy = '';
      await this.refreshList();
    }
  }

  @Builder
  backupRow(item: LocalBackupItem) {
    Row() {
      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(LocalBackupService.formatTime(item.at))
            .fontSize(uiFont(14)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont).maxLines(1)
          if (item.auto) {
            Text('自动')
              .fontSize(uiFont(10)).fontColor('#8C8C8C')
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .backgroundColor('#F2F4F3').borderRadius(4)
          }
        }
        .alignItems(VerticalAlign.Center)

        Text((item.auto ? '恢复前自动回滚点' : '手动备份') + ' · ' + LocalBackupService.formatSize(item.size))
          .fontSize(uiFont(11)).fontColor('#B3B3B3').maxLines(1)
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)

      Text('恢复')
        .fontSize(uiFont(13)).fontColor('#059669').fontFamily(this.interfaceFont)
        .height(44).padding({ left: 10, right: 10 })
        .textAlign(TextAlign.Center)
        .onClick((): void => { HapticService.tap(); this.askRestore(item); })
      Text('删除')
        .fontSize(uiFont(13)).fontColor('#8C8C8C')
        .height(44).padding({ left: 10, right: 10 }).margin({ left: 2 })
        .textAlign(TextAlign.Center)
        .onClick((): void => { HapticService.tap(); this.askRemove(item); })
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      SettingsSectionTitle({ title: '本机备份', accent: true })

      Column() {
        Column({ space: 3 }) {
          Text('不需要网络，适合改动数据前先存一份')
            .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont).width('100%')
          Text('整库打包存在应用私有目录，最多保留 10 份，超出自动清理最旧的')
            .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17)).width('100%')
        }
        .width('100%').alignItems(HorizontalAlign.Start)
        .padding({ left: 16, right: 16, top: 12, bottom: 10 })

        Row() {
          Button('立即备份')
            .layoutWeight(1).height(38).backgroundColor('#10B981')
            .borderRadius(19).fontColor('#FFFFFF').fontSize(uiFont(14))
            .enabled(this.busy.length === 0)
            .opacity(this.busy.length === 0 ? 1 : 0.6)
            .onClick((): void => { HapticService.confirm(); this.createBackup(); })
        }
        .width('100%').padding({ left: 16, right: 16, bottom: 6 })

        if (this.items.length === 0) {
          Text('还没有本机备份')
            .fontSize(uiFont(12)).fontColor('#B3B3B3').width('100%')
            .padding({ left: 16, right: 16, top: 10, bottom: 16 })
        } else {
          SettingsDivider()
          ForEach(this.items, (item: LocalBackupItem) => {
            this.backupRow(item)
          }, (item: LocalBackupItem) => item.name)
        }
      }
      .width('100%').backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 第二张卡：与「本机备份」分开 —— 上面那份是应用私有目录里的快速回滚点，
      // 这里是能带出应用的实体文件，用途不同（换机 / 拷到电脑 / 发给别人）。
      SettingsSectionTitle({ title: '导出与导入', accent: true })

      Column() {
        Column({ space: 3 }) {
          Text('导出成文件，可在文件管理里找到')
            .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont).width('100%')
          Text('保存位置由系统文件选择器决定（默认下载目录）；换机时可先导出再拷到新手机导入')
            .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17)).width('100%')
        }
        .width('100%').alignItems(HorizontalAlign.Start)
        .padding({ left: 16, right: 16, top: 12, bottom: 10 })

        Row({ space: 10 }) {
          Button('导出到文件')
            .layoutWeight(1).height(38).backgroundColor('#FFFFFF')
            .borderRadius(19).fontColor('#059669').fontFamily(this.interfaceFont).fontSize(uiFont(14))
            .border({ width: 1, color: '#10B981' })
            .enabled(this.busy.length === 0)
            .opacity(this.busy.length === 0 ? 1 : 0.6)
            .onClick((): void => { HapticService.tap(); this.exportFile(); })
          Button('从文件恢复')
            .layoutWeight(1).height(38).backgroundColor('#FFFFFF')
            .borderRadius(19).fontColor('#D9483B').fontSize(uiFont(14))
            .border({ width: 1, color: '#D9483B' })
            .enabled(this.busy.length === 0)
            .opacity(this.busy.length === 0 ? 1 : 0.6)
            .onClick((): void => { HapticService.tap(); this.pickImport(); })
        }
        .width('100%').padding({ left: 16, right: 16, bottom: 16 })
      }
      .width('100%').backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      Text('导出文件包含记忆、便签（含回收站）、对话、文件夹；不含 API Key 与外观设置。' +
        '恢复前会自动在私有目录存一份回滚点。')
        .fontSize(uiFont(11)).fontColor('#B3B3B3').lineHeight(uiFont(18)).width('100%')
        .padding({ left: 4, right: 4, top: 8 })

      // 状态区：busy / 回执
      Column({ space: 4 }) {
        if (this.busy.length > 0) {
          Text(this.busy).fontSize(uiFont(12)).fontColor('#8C8C8C').width('100%')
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
