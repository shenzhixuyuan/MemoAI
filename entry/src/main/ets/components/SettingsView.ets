import { bundleManager } from '@kit.AbilityKit';
import { MemoryService, MEMORY_CONTENT_MAX } from '../service/MemoryService';
import { MemoryItem } from '../model/MemoryModel';
import { BackupView } from './BackupView';
import { LocalBackupView } from './LocalBackupView';
import { WebDavBackupView } from './WebDavBackupView';
import { ProviderSettingsView } from './ProviderSettingsView';
import { AppearanceSettingsView } from './AppearanceSettingsView';
import { AvatarSettingsView } from './AvatarSettingsView';
import { VoiceSettingsView } from './VoiceSettingsView';
import { CommandHelpView } from './CommandHelpView';
import { ChatParamSettingsView } from './ChatParamSettingsView';
import { LicenseView } from './LicenseView';
import { AboutView } from './AboutView';
import { MemoryGuideView } from './MemoryGuideView';
import { AppDialog } from './AppDialog';
import { backNav } from '../service/BackNavService';
import { AppearanceConfig, AppearanceService, TITLE_PAGE, TITLE_SUB } from '../service/AppearanceService';
import { Events } from '../common/Events';
import { BackButton, SettingRow } from './SettingsKit';

/**
 * “我的”页：服务商 / 备份与恢复 / 记忆管理 / 头像 / 音色 / 外观 / 命令速查。
 * 子页面用整页覆盖方式实现（同一个组件上叠多个 bindSheet 会互相冲突，导致点不进去）。
 */
@Component
export struct SettingsView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 字号缩放系数：首页常驻，外观变更后由 reloadHeaderTop 一起同步 */
  @State textScale: number = 1;
  @State panel: string = '';
  @State hint: string = '';
  @State memories: MemoryItem[] = [];
  @State newContent: string = '';
  /** 正在编辑的记忆 id / 全文 / 类型标签（编辑子页用） */
  @State editId: number = 0;
  @State editContent: string = '';
  @State editLabel: string = '';
  /** 沉浸式状态栏开启时，标题栏自己补一段状态栏高度，避免和状态栏重叠 */
  @State headerTop: number = 0;
  /** 对话排版（字号 / 行距 / 字体）：我的记忆正文与编辑框都按这套渲染 */
  @State appearance: AppearanceConfig = {
    displayMode: 'system', interfaceFont: '', listView: 'card', immersiveStatus: false,
    bodyFont: '', bodyFontSize: 15, lineHeight: 1.6, paragraphSpacing: 10, bodyWidth: 75
  };
  @StorageLink(AppearanceService.VERSION_KEY) @Watch('reloadHeaderTop') appearanceVersion: number = 0;
  /** 记忆表任何写操作都会广播：对话里「记住…」后回到这里能立刻看到新记忆 */
  @StorageLink(Events.MEMORY_CHANGED) @Watch('onMemoryChanged') memoryVersion: number = 0;
  /** 每次切到「我的」Tab 都会自增，保证记忆条数与列表是最新的 */
  @StorageLink('settingsEnter') @Watch('onMemoryChanged') settingsEnter: number = 0;
  /** 其它页面（如对话空态）要求直接打开某个设置子页：写进来、这里消费掉 */
  @StorageLink('settingsPanel') @Watch('onExternalPanel') externalPanel: string = '';
  /** 当前包版本号，取自 package 里的 versionName（关于页展示） */
  @State versionName: string = '';
  /** 服务商面板当前是否停在详情页 / 是编辑还是新增（由子组件回调，用于标题栏文案） */
  @State providerDetailOpen: boolean = false;
  @State providerEditing: boolean = false;
  /** 从「关于」进的开源许可 / 记忆说明，返回时应该退回「关于」而不是设置首页 */
  @State licenseFrom: string = '';
  @State guideFrom: string = '';

  private memoryService: MemoryService = new MemoryService();

  reloadHeaderTop(): void {
    // 外观变更广播（VERSION_KEY）也走这里：首页常驻不重建，必须主动同步缩放系数
    this.textScale = AppearanceService.currentScale();
    AppearanceService.applyHeaderTop((top: number, c: AppearanceConfig): void => {
      this.headerTop = top;
      this.appearance = c;
    });
  }

  private f(n: number): number {
    return Math.round(n * this.textScale);
  }

  aboutToAppear(): void {
    this.textScale = AppearanceService.currentScale();
    this.refresh();
    this.reloadHeaderTop();
    this.loadVersion();
    // 返回层级：服务商详情(委托子页) → 面板 → 主页
    backNav.register('settings', (): boolean => {
      if (this.panel === 'providers') {
        // 先让服务商子页弹掉「详情」，返回 false 时才关掉整个面板
        if (backNav.popFor('providerDetail')) {
          return true;
        }
      }
      if (this.panel === 'add') {
        this.panel = 'memory';
        return true;
      }
      if (this.panel === 'memoryEdit') {
        this.panel = 'memory';
        return true;
      }
      if (this.panel === 'license') {
        // 许可页可能是从「关于」进来的，按来源退回
        this.panel = this.licenseFrom;
        return true;
      }
      if (this.panel === 'memoryGuide') {
        this.panel = this.guideFrom;
        return true;
      }
      if (this.panel === 'backupLocal' || this.panel === 'backupDav') {
        this.panel = 'backup';
        return true;
      }
      if (this.panel.length > 0) {
        this.panel = '';
        return true;
      }
      return false;
    });
  }

  aboutToDisappear(): void {
    backNav.unregister('settings');
  }

  private async refresh(): Promise<void> {
    this.memories = await this.memoryService.memory.listAll(300);
  }

  /**
   * 读本包的 versionName（app.json5 里的 versionName，发版改这里即可）。
   * getBundleInfoForSelfSync 为同步接口，不占 UI 首帧，失败也不抛给界面。
   */
  private loadVersion(): void {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.versionName = info.versionName.length > 0 ? info.versionName : '未知';
    } catch (e) {
      this.versionName = '未知';
    }
  }

  /** 记忆变更事件：Tabs 切换不会触发 aboutToAppear，只能靠广播刷新 */
  onMemoryChanged(): void {
    this.refresh();
  }

  /** 消费外部（对话空态「去配置」）发来的子页请求 */
  onExternalPanel(): void {
    const target: string = this.externalPanel;
    if (target.length === 0) {
      return;
    }
    this.externalPanel = '';
    this.hint = '';
    if (target === 'memory') {
      this.refresh();
    }
    this.panel = target;
  }

  /** 子页返回：编辑类回列表，许可回来源页，其余回设置首页 */
  private goBackPanel(): void {
    if (this.panel === 'add' || this.panel === 'memoryEdit') {
      this.panel = 'memory';
      return;
    }
    if (this.panel === 'license') {
      this.panel = this.licenseFrom;
      return;
    }
    if (this.panel === 'memoryGuide') {
      this.panel = this.guideFrom;
      return;
    }
    // 备份与恢复是两个列表项各开一页，返回先回入口页
    if (this.panel === 'backupLocal' || this.panel === 'backupDav') {
      this.panel = 'backup';
      return;
    }
    // 服务商详情是面板内的二级页：标题栏的返回先关详情、退回列表，再点一次才退出面板
    if (this.panel === 'providers' && backNav.popFor('providerDetail')) {
      return;
    }
    this.panel = '';
  }

  private async addMemory(): Promise<void> {
    const text: string = this.newContent.trim();
    if (text.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请输入记忆内容', duration: 1200 });
      return;
    }
    try {
      // 手动添加：直接落库，不依赖大模型；"明天"等相对时间已自动换成具体日期
      await this.memoryService.addManualFromText(text);
      this.newContent = '';
      this.panel = 'memory';
      await this.refresh();
      this.getUIContext().getPromptAction().showToast({ message: '已添加记忆', duration: 1200 });
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({ message: '添加失败：' + (e as Error).message, duration: 2000 });
    }
  }

  private async remove(id: number): Promise<void> {
    await this.memoryService.deleteMemory(id);
    await this.refresh();
  }

  /** 点记忆卡片：进编辑页看全文（列表里只显示 3 行）并可直接改 */
  private openMemoryEdit(m: MemoryItem): void {
    if (!m.id) {
      return;
    }
    this.editId = m.id;
    this.editContent = m.content;
    this.editLabel = this.labelOf(m.type);
    this.panel = 'memoryEdit';
  }

  private async saveMemoryEdit(): Promise<void> {
    try {
      await this.memoryService.updateMemory(this.editId, this.editContent);
      await this.refresh();
      this.panel = 'memory';
      this.getUIContext().getPromptAction().showToast({ message: '已保存', duration: 1200 });
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({ message: '保存失败：' + (e as Error).message, duration: 2000 });
    }
  }

  private async deleteFromEdit(): Promise<void> {
    await this.memoryService.deleteMemory(this.editId);
    await this.refresh();
    this.panel = 'memory';
    this.getUIContext().getPromptAction().showToast({ message: '已删除', duration: 1200 });
  }

  /** 清空全部记忆：统一浅色确认弹窗（与清空对话一致） */
  private clearDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '清空全部记忆',
      message: '将删除全部记忆和对话记录，便签会保留。此操作不可恢复，确认清空吗？',
      confirmText: '确认清空',
      danger: true,
      onConfirm: (): void => { this.clearAll(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  private confirmClearAll(): void {
    this.clearDialog.open();
  }

  private async clearAll(): Promise<void> {
    await this.memoryService.clearAllMemory();
    await this.refresh();
    this.getUIContext().getPromptAction().showToast({ message: '已清空', duration: 1500 });
  }

  private onRowClick(key: string): void {
    if (key === 'clear') {
      this.confirmClearAll();
      return;
    }
    this.hint = '';
    if (key === 'memory') {
      this.refresh(); // 打开时再取一次，避免事件与打开顺序造成空列表
    }
    this.licenseFrom = key === 'license' ? this.panel : '';
    this.panel = key;
  }

  private panelTitle(): string {
    if (this.panel === 'providers') {
      // 详情页是服务商面板内的二级页，标题跟着切换，避免和列表页共用「服务商管理」造成层级混乱
      if (this.providerDetailOpen) {
        return this.providerEditing ? '编辑服务商' : '添加服务商';
      }
      return '服务商管理';
    }
    if (this.panel === 'backup') { return '备份与恢复'; }
    if (this.panel === 'backupLocal') { return '本机备份'; }
    if (this.panel === 'backupDav') { return 'WebDAV 云端'; }
    if (this.panel === 'memory') { return '我的记忆'; }
    if (this.panel === 'memoryEdit') { return '编辑记忆'; }
    if (this.panel === 'add') { return '添加记忆'; }
    if (this.panel === 'appearance') { return '外观设置'; }
    if (this.panel === 'avatars') { return '头像设置'; }
    if (this.panel === 'voice') { return '播放音色'; }
    if (this.panel === 'commands') { return '对话命令速查'; }
    if (this.panel === 'conversation') { return '对话参数'; }
    if (this.panel === 'about') { return '关于'; }
    if (this.panel === 'memoryGuide') { return '记忆功能说明'; }
    if (this.panel === 'license') { return '开源许可'; }
    return '设置';
  }

  private labelOf(type: string): string {
    if (type === 'profile') { return '画像'; }
    if (type === 'preference') { return '偏好'; }
    if (type === 'episodic') { return '情景'; }
    return '记忆';
  }


  /**
   * 添加 / 编辑记忆：整页布局，输入框吃掉剩余高度并在框内滚动。
   * 之前嵌在外层 Scroll 里，内容一长拖动手势会被 Scroll 抢走，看不到后半段也定位不了光标。
   */
  @Builder
  memoryEditor() {
    Column({ space: 10 }) {
      if (this.panel === 'add') {
        Text('写一句话直接存为记忆；带时间的会自动换成具体日期')
          .fontSize(this.f(12)).fontColor('#8C8C8C').width('100%')
      } else {
        Row({ space: 8 }) {
          Text('[' + this.editLabel + ']').fontSize(this.f(12)).fontColor('#059669')
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor('#ECFDF5').borderRadius(8)
          Text('完整内容，可直接修改后保存').fontSize(this.f(12)).fontColor('#8C8C8C')
        }
        .width('100%').alignItems(VerticalAlign.Center)
      }

      TextArea({
        text: this.panel === 'add' ? this.newContent : this.editContent,
        placeholder: '例如：明天下午3点开会，我对花生过敏'
      })
        .layoutWeight(1).constraintSize({ minHeight: 160 })
        .fontSize(AppearanceService.bodySize(this.appearance))
        .fontFamily(AppearanceService.bodyFamily(this.appearance))
        .fontColor('#333333')
        .backgroundColor('#F7F9F8').borderRadius(10)
        .border({ width: 1, color: '#E8ECE9' }).padding(12)
        .maxLength(MEMORY_CONTENT_MAX)
        .onChange((v: string): void => {
          if (this.panel === 'add') {
            this.newContent = v;
          } else {
            this.editContent = v;
          }
        })

      Row() {
        Text('已输入 ' + (this.panel === 'add' ? this.newContent.length : this.editContent.length) +
          ' / ' + MEMORY_CONTENT_MAX + ' 字')
          .fontSize(this.f(10))
          .fontColor((this.panel === 'add' ? this.newContent.length : this.editContent.length) >= MEMORY_CONTENT_MAX
            ? '#C0584A' : '#B3B3B3')
        Blank()
        Text('内容多可在框内上下滑动').fontSize(this.f(10)).fontColor('#B3B3B3')
      }
      .width('100%')

      Text('保存时会把「明天 / 下周三」这类相对时间换成具体日期。')
        .fontSize(this.f(11)).fontColor('#B3B3B3').lineHeight(this.f(17)).width('100%')

      Row({ space: 10 }) {
        Button('保存')
          .layoutWeight(1).height(40).backgroundColor('#10B981').borderRadius(20)
          .onClick((): void => {
            if (this.panel === 'add') {
              this.addMemory();
            } else {
              this.saveMemoryEdit();
            }
          })
        if (this.panel === 'memoryEdit') {
          Row() {
            Text('删除').fontSize(this.f(13)).fontColor('#C0584A')
          }
          .height(40).constraintSize({ minWidth: 72 }).padding({ left: 12, right: 12 })
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#FBEDEB').borderRadius(20)
          .onClick((): void => { this.deleteFromEdit(); })
        }
      }
      .width('100%')
    }
    // bottom 100：整页覆盖时底部悬浮导航仍浮在上面（68 高 + 24 下边距），
    // 不留这段空白，保存/删除按钮会被导航胶囊压住
    .width('100%').layoutWeight(1).padding({ left: 16, right: 16, top: 8, bottom: 100 })
    .alignItems(HorizontalAlign.Start)
  }

  /** 分组标题：浅灰小字 + 左侧留白，和卡片左边缘对齐 */
  @Builder
  groupLabel(title: string) {
    Text(title)
      .fontSize(this.f(12)).fontWeight(FontWeight.Medium).fontColor('#8C8C8C')
      .letterSpacing(0.4).width('100%')
      .padding({ left: 4, top: 6 })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // 主页面
      Column() {
        // 去掉「设置」二字，但**保留标题行的高度**，并从标题行高里扣掉 2vp 与便签页对齐（2026-12-04）：
        // 便签页有标题行，设置页没有，若按整行高度留白，整页内容会比便签页低 62px，
        // 左右滑动切换时肉眼就是「上面空一块、内容往下掉」。
        // 取「标题行高 − 2」后：第一个分组标题落在便签页标题所在的那条带上，
        // 第一张卡片顶边与便签页第一张卡片齐平（实测 337px vs 337px）。
        // 用 f() 现算而不是写死像素，字号放大时两侧留白同步变宽，不会错位。
        Row().width('100%').height(this.headerTop + this.f(TITLE_PAGE) * 1.5 - 2)

        Scroll() {
          // 按功能分组：对话与模型 / 记忆与数据 / 个性化 / 危险操作。
          // 每组一个浅灰小节标题 + 一张白卡，找设置不用在一条长列表里逐行扫。
          Column({ space: 8 }) {
            this.groupLabel('对话与模型')
            Column({ space: 4 }) {
              SettingRow({
                icon: 'link', title: '服务商管理', subtitle: '多服务商切换',
                onTap: (): void => { this.onRowClick('providers'); }
              })
              SettingRow({
                icon: 'tune', title: '对话参数', subtitle: '思考强度 · 温度',
                onTap: (): void => { this.onRowClick('conversation'); }
              })
              SettingRow({
                icon: 'speaker', title: '播放音色', subtitle: '音色 · 语速 · 试听',
                onTap: (): void => { this.onRowClick('voice'); }
              })
              SettingRow({
                icon: 'note', title: '对话命令速查', subtitle: '内置命令说明',
                onTap: (): void => { this.onRowClick('commands'); }
              })
            }
            .width('100%').padding({ top: 6, bottom: 6 })
            .backgroundColor('#FFFFFF').borderRadius(16)
            .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

            this.groupLabel('记忆与数据')
            Column({ space: 4 }) {
              SettingRow({
                icon: 'database', title: '我的记忆',
                subtitle: '共 ' + this.memories.length + ' 条',
                onTap: (): void => { this.onRowClick('memory'); }
              })
              SettingRow({
                icon: 'cloud', title: '备份与恢复', subtitle: '本机备份 · WebDAV 云端',
                onTap: (): void => { this.onRowClick('backup'); }
              })
            }
            .width('100%').padding({ top: 6, bottom: 6 })
            .backgroundColor('#FFFFFF').borderRadius(16)
            .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

            this.groupLabel('个性化')
            Column({ space: 4 }) {
              SettingRow({
                icon: 'person', title: '头像设置', subtitle: '头像与昵称',
                onTap: (): void => { this.onRowClick('avatars'); }
              })
              SettingRow({
                icon: 'palette', title: '外观设置', subtitle: '主题 · 字体 · 排版',
                onTap: (): void => { this.onRowClick('appearance'); }
              })
            }
            .width('100%').padding({ top: 6, bottom: 6 })
            .backgroundColor('#FFFFFF').borderRadius(16)
            .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

            this.groupLabel('关于')
            Column({ space: 0 }) {
              SettingRow({
                icon: 'robot', title: '关于', subtitle: 'MemoAI',
                onTap: (): void => { this.onRowClick('about'); }
              })
            }
            .width('100%').padding({ top: 6, bottom: 6 })
            .backgroundColor('#FFFFFF').borderRadius(16)
            .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

            this.groupLabel('危险操作')
            Column({ space: 0 }) {
              SettingRow({
                icon: 'trash', title: '清空全部记忆', subtitle: '对话记录一并清除',
                onTap: (): void => { this.onRowClick('clear'); }
              })
            }
            .width('100%').padding({ top: 6, bottom: 6 })
            .backgroundColor('#FFFFFF').borderRadius(16)
            .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

            if (this.hint.length > 0) {
              Text(this.hint).fontSize(this.f(12)).fontColor('#10B981').padding({ left: 4 })
            }

            Text('MemoAI · 数据默认仅存本机')
              .fontSize(this.f(11)).fontColor('#B3B3B3').width('100%').textAlign(TextAlign.Center).padding({ top: 6 })
          }
          .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 104 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
      }
      .width('100%').height('100%').backgroundColor('#F5F7F6')

      // 子页面整页覆盖：同一组件叠多个 bindSheet 会冲突，点不进去
      if (this.panel.length > 0) {
        Column() {
          // 返回按钮统一走 BackButton：图标盒 28×44、热区 48×48、右侧留 14vp 与标题分开
          Row() {
            BackButton({ iconSize: this.f(26), onTap: (): void => { this.goBackPanel(); } })
            Text(this.panelTitle()).fontSize(this.f(TITLE_SUB)).fontWeight(FontWeight.Medium)
              .letterSpacing(0.6).fontColor('#232323')
          }
          .width('100%').alignItems(VerticalAlign.Center)
          .padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 8 })

          if (this.panel === 'add' || this.panel === 'memoryEdit') {
            // 添加/编辑记忆：整页只剩一个输入区，框内自由滚动，不受外层 Scroll 抢手势
            this.memoryEditor()
          } else {
            Scroll() {
              // 设置子页的统一间距规范收口在这里，子组件内部不再自带左右/顶部内边距：
              // 页边距 16 · 标题栏到首张卡片 16 · 卡片之间 12 · 底部留 104 避开悬浮导航。
              Column() {
                if (this.panel === 'providers') {
                  ProviderSettingsView({
                    onDetailChange: (open: boolean, editing: boolean): void => {
                      this.providerDetailOpen = open;
                      this.providerEditing = editing;
                    }
                  })
                } else if (this.panel === 'avatars') {
                  AvatarSettingsView()
                } else if (this.panel === 'voice') {
                  VoiceSettingsView()
                } else if (this.panel === 'appearance') {
                  AppearanceSettingsView()
                } else if (this.panel === 'commands') {
                  CommandHelpView()
                } else if (this.panel === 'conversation') {
                  ChatParamSettingsView()
                } else if (this.panel === 'about') {
                  AboutView({
                    versionName: this.versionName,
                    onOpenLicense: (): void => {
                      this.licenseFrom = 'about';
                      this.panel = 'license';
                    },
                    onOpenGuide: (): void => {
                      this.guideFrom = 'about';
                      this.panel = 'memoryGuide';
                    }
                  })
                } else if (this.panel === 'memoryGuide') {
                  MemoryGuideView()
                } else if (this.panel === 'license') {
                  LicenseView()
                } else if (this.panel === 'backup') {
                  BackupView({
                    onOpenLocal: (): void => { this.panel = 'backupLocal'; },
                    onOpenDav: (): void => { this.panel = 'backupDav'; }
                  })
                } else if (this.panel === 'backupLocal') {
                  LocalBackupView()
                } else if (this.panel === 'backupDav') {
                  WebDavBackupView()
                } else if (this.panel === 'memory') {
                Column({ space: 12 }) {
                  Row() {
                    Text('AI 依据这些记忆了解你').fontSize(this.f(12)).fontColor('#8C8C8C')
                    Blank()
                    Row() {
                      Text('+ 添加').fontSize(this.f(13)).fontColor('#059669')
                    }
                    .height(44).padding({ left: 12, right: 2 })
                    .justifyContent(FlexAlign.Center)
                    .onClick((): void => { this.panel = 'add'; })
                  }
                  .width('100%').padding({ left: 16, right: 10, top: 0, bottom: 0 })
                  .height(52)
                  .alignItems(VerticalAlign.Center)
                  .backgroundColor('#FFFFFF').borderRadius(16)
                  .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

                  ForEach(this.memories, (m: MemoryItem, index: number) => {
                    // 层级：标签 + 用到次数（左）｜ 编辑 / 删除（右，常态浅灰、按下染色）
                    // 「用到」= 这条记忆真的被写进对话请求的 system prompt 的次数；
                    // 计数在 MemoryService.buildContextSection 预算裁剪之后统一结算
                    // 正文 1.6 倍行高、#333，跟头部留 12vp
                    // 铁律：卡片根节点不绑 onClick，否则会吞掉按钮的点击。
                    Column() {
                      Row() {
                        Text('[' + this.labelOf(m.type) + ']')
                          .fontSize(this.f(14)).fontWeight(FontWeight.Medium).fontColor('#3E7153')
                          .maxLines(1).flexShrink(0)
                        Text(m.accessCount > 0 ? '用到 ' + m.accessCount + ' 次' : '还没用到')
                          .fontSize(this.f(11)).fontColor('#B3B3B3')
                          .maxLines(1).margin({ left: 8 }).flexShrink(0)
                        Blank()
                        Text('编辑')
                          .fontSize(this.f(12)).fontColor('#888888')
                          .height(40).padding({ left: 10, right: 10 })
                          .textAlign(TextAlign.Center)
                          .stateStyles({ pressed: { .fontColor('#059669') } })
                          .onClick((): void => { this.openMemoryEdit(m); })
                        Text('删除')
                          .fontSize(this.f(12)).fontColor('#888888')
                          .height(40).padding({ left: 10, right: 10 })
                          .margin({ left: 6 })
                          .textAlign(TextAlign.Center)
                          .stateStyles({ pressed: { .fontColor('#C0584A') } })
                          .onClick((): void => { if (m.id) { this.remove(m.id); } })
                      }
                      .width('100%').alignItems(VerticalAlign.Center)

                      // 正文只展示前 2 行，超出打省略号；完整内容在编辑页。
                      // 字号 / 字体 / 行距取「对话排版」，与聊天气泡、便签正文一致
                      Text(m.content)
                        .fontSize(AppearanceService.bodySize(this.appearance))
                        .fontFamily(AppearanceService.bodyFamily(this.appearance))
                        .fontColor('#333333').width('100%')
                        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                        .lineHeight(AppearanceService.bodyLine(this.appearance))
                        .margin({ top: 12 })
                        .onClick((): void => { this.openMemoryEdit(m); })
                    }
                    .width('100%').padding(16).backgroundColor('#FFFFFF').borderRadius(16)
                    .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
                  }, (m: MemoryItem, index: number) =>
                    String(m.id ?? index) + '_' + m.accessCount + '_' + m.content.length + '_' + m.content)

                    if (this.memories.length === 0) {
                      Text('还没有记忆。可以在对话里说「记住…」，或点右上角添加。')
                        .fontSize(this.f(12)).fontColor('#B3B3B3').padding(24)
                    }
                  }
                  .width('100%')
                }
              }
              .width('100%').padding({ left: 16, right: 16, top: 16, bottom: 104 })
            }.width('100%').layoutWeight(1).align(Alignment.Top)
          }
        }
        .width('100%').height('100%').backgroundColor('#F5F7F6')
      }
    }
    .width('100%').height('100%')
  }
}
