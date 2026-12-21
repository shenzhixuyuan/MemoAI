import { bundleManager } from '@kit.AbilityKit';
import { MemoryService, MEMORY_CONTENT_MAX, MemoryGrouping } from '../service/MemoryService';
import { MemoryItem, EpisodeItem } from '../model/MemoryModel';
import { EpisodeDao } from '../data/EpisodeDao';
import { BackupView } from './BackupView';
import { LocalBackupView } from './LocalBackupView';
import { WebDavBackupView } from './WebDavBackupView';
import { ProviderSettingsView } from './ProviderSettingsView';
import { AppearanceSettingsView } from './AppearanceSettingsView';
import { AvatarSettingsView } from './AvatarSettingsView';
import { VoiceSettingsView } from './VoiceSettingsView';
import { SearchSettingsView } from './SearchSettingsView';
import { CommandHelpView } from './CommandHelpView';
import { ChatParamSettingsView } from './ChatParamSettingsView';
import { EpisodeListView } from './EpisodeListView';
import { FeedSettingsView } from './FeedSettingsView';
import { FeedManageView } from './FeedManageView';
import { FeedService } from '../service/FeedService';
import { MemorySwitchService } from '../service/MemorySwitchService';
import { HapticService } from '../service/HapticService';
import { SystemSettingsView } from './SystemSettingsView';
import { HapticSettingsView } from './HapticSettingsView';
import { ChipEditor } from './ChipEditor';
import { WidgetCardSettingsView } from './WidgetCardSettingsView';
import { LineIcon } from './LineIcon';
import { LicenseView } from './LicenseView';
import { AboutView } from './AboutView';
import { MemoryGuideView } from './MemoryGuideView';
import { AppDialog } from './AppDialog';
import { backNav } from '../service/BackNavService';
import { AppearanceConfig, AppearanceService, TITLE_PAGE, TITLE_SUB } from '../service/AppearanceService';
import { Events } from '../common/Events';
import { Motion } from '../common/Motion';
import {
  BackButton, SettingRow, SettingsSectionTitle, SettingsDivider,
  SETTING_ROW_PAD_V, SETTING_ROW_MIN_H, SETTING_CARD_PAD_V
} from './SettingsKit';

/**
 * 事实列表的分组。
 *
 * 事实是一句一句的「点」，全平铺时互相吞掉注意力；但按类型切成独立 Tab 又会让
 * 时间顺序消失、组间来回切。这里用「分组流」：组顺序 = 该组最新一条的更新时间，
 * 组内仍按时间倒序 —— 最近动过的那类排最前，看下去仍是时间感。
 * label 为空表示不分组（条数太少时分组标题纯属噪音）。
 */
interface FactGroup {
  label: string;
  items: MemoryItem[];
}

/** 少于这个条数就不分组：三条记忆顶两个小标题，比不分组更难扫 */
const FACT_GROUP_MIN: number = 8;

/**
 * “我的”页：服务商 / 备份与恢复 / 记忆管理 / 头像 / 音色 / 外观 / 命令速查。
 * 子页面用整页覆盖方式实现（同一个组件上叠多个 bindSheet 会互相冲突，导致点不进去）。
 */
@Component
export struct SettingsView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 字号缩放系数：首页常驻，外观变更后由 reloadHeaderTop 一起同步 */
  @State textScale: number = 1;
  /**
   * @Watch：进记忆页时重取一次条数。
   * 「AI 看到了什么」的卡片会在子页里被读一次/删掉/清空，那个组件自己知道，
   * 但记忆页那行的「N 条」是 SettingsView 在 aboutToAppear 时取的 ——
   * 不给它一个刷新点，返回后数字会一直是旧的。
   */
  @State @Watch('onPanelChanged') panel: string = '';
  /** 「RSS 订阅源管理」里正在看的文件夹（空 = 总览页） */
  @State feedFolderName: string = '';
  @State hint: string = '';
  @State memories: MemoryItem[] = [];
  @State newContent: string = '';
  /** 正在编辑的记忆 id / 全文 / 类型标签（编辑子页用） */
  @State editId: number = 0;
  @State editContent: string = '';
  @State editLabel: string = '';
  /**
   * 正在查看的事件（「AI 的近期记忆」→ 详情）：**只读**，用户只能看或忘掉。
   *
   * 为什么连"订正"都不给：事件是长段落，会被原样当「上次聊过的事」注入上下文。
   * 事实改错只错一句；事件改错，模型会顺着错叙事往下编一整段。而且事件带着客观来源
   * （起止消息 id / 时间区间），一旦允许自由改写，就等于允许造一份没有出处的档案。
   * 对话里也只支持「忘掉事件」、不支持改 —— 界面和命令层用同一套规则，用户不用记两遍。
   * 记错了的正确做法：忘掉这条，重新聊一次让它重新封存（来源区间仍然真实）。
   */
  @State editEpisodeId: number = 0;
  @State editEpisodeTitle: string = '';
  @State editEpisodeDigest: string = '';
  @State editEpisodeDay: string = '';
  @State editEpisodeTurns: number = 0;
  @State editEpisodeSource: string = '';
  /** 「AI 的近期记忆」入口行显示的事件条数 */
  @State episodeCount: number = 0;
  /** 「AI 看到了什么」入口行显示的成卡条数（外部信息源抓来、AI 挑出来的） */
  @State feedCardCount: number = 0;
  /** 入口行副标题：露出最近一条事件的日期与标题，不用点进去就知道那边有什么 */
  @State latestEpisodeLabel: string = '';
  /** 主动写入的记忆（手动添加 / 记住命令 / 便签喂 AI），单独收进「主动记忆」卡片 */
  @State activeMemories: MemoryItem[] = [];
  /** 从用户每轮输入里抽出的结构化事实（抽到才写），收进「AI 的会话总结」卡片 */
  @State autoMemories: MemoryItem[] = [];
  /** 添加/编辑记忆是从哪一页进来的：退出后回到原处（记忆页或对应子页） */
  private memoryFromPanel: string = 'memory';
  /** 记忆页三个入口卡的按压态：按下压一层浅绿，和设置首页 SettingRow 同款反馈 */
  @State pressEntry: string = '';
  /** 自动总结的记忆在子页里按类型分组，组顺序 = 组内最新更新时间 */
  @State factGroups: FactGroup[] = [];
  /** 记忆总开关（默认开）；关闭 = 不记也不用，数据保留 */
  @State memoryEnabled: boolean = true;
  @StorageLink(MemorySwitchService.EVENT) @Watch('reloadSwitch') memorySwitchVersion: number = 0;
  private episodeDao: EpisodeDao = new EpisodeDao();
  /** 沉浸式状态栏开启时，标题栏自己补一段状态栏高度，避免和状态栏重叠 */
  @State headerTop: number = 0;
  /** 对话排版（字号 / 行距 / 字体）：AI 的记忆正文与编辑框都按这套渲染 */
  @State appearance: AppearanceConfig = {
    displayMode: 'system', interfaceFont: '', listView: 'card', immersiveStatus: false,
    bodyFont: '', bodyFace: 'system', bodyFontSize: 15, lineHeight: 1.6, paragraphSpacing: 10, bodyWidth: 75
  };
  @StorageLink(AppearanceService.VERSION_KEY) @Watch('reloadHeaderTop') appearanceVersion: number = 0;
  /** 记忆表任何写操作都会广播：对话里「记住…」后回到这里能立刻看到新记忆 */
  @StorageLink(Events.MEMORY_CHANGED) @Watch('onMemoryChanged') memoryVersion: number = 0;
  /** 每次切到「我的」Tab 都会自增，保证记忆条数与列表是最新的 */
  @StorageLink('settingsEnter') @Watch('onMemoryChanged') settingsEnter: number = 0;
  /** 其它页面（如对话空态）要求直接打开某个设置子页：写进来、这里消费掉 */
  @StorageLink('settingsPanel') @Watch('onExternalPanel') externalPanel: string = '';
  /** 点的是桌面上哪一张便签卡（空 = 从菜单进来的，不针对具体卡片） */
  @StorageLink('widgetCardId') widgetCardId: string = '';
  /** 当前包版本号，取自 package 里的 versionName（关于页展示） */
  @State versionName: string = '';
  /** 服务商面板当前是否停在详情页 / 是编辑还是新增（由子组件回调，用于标题栏文案） */
  @State providerDetailOpen: boolean = false;
  @State providerEditing: boolean = false;
  /** 从「关于」进的开源许可 / 记忆说明，返回时应该退回「关于」而不是设置首页 */
  @State licenseFrom: string = '';
  @State guideFrom: string = '';
  /**
   * 进「主页小胶囊」之前停在哪一页。
   * 从桌面卡片页点「调整胶囊」时记住它，点完成就回到那张卡的设置页 ——
   * 否则用户改完胶囊被丢回系统设置首页，还得再点一次进来才看得到预览变化，
   * 体感就像「改了没生效」。
   */
  @State chipsFrom: string = '';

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
    this.reloadSwitch();
    // 返回层级：服务商详情(委托子页) → 面板 → 主页
    backNav.register('settings', (): boolean => {
      if (this.panel === 'providers') {
        // 先让服务商子页弹掉「详情」，返回 false 时才关掉整个面板
        if (backNav.popFor('providerDetail')) {
          return true;
        }
      }
      if (this.panel === 'add' || this.panel === 'memoryEdit') {
        this.panel = this.memoryFromPanel;
        return true;
      }
      if (this.panel === 'episodeEdit') {
        this.panel = 'episodes';
        return true;
      }
      if (this.panel === 'feedFolder') {
        // 文件夹是源管理的下一层，返回先回总览，别一下跳回记忆页
        this.panel = 'feedSources';
        return true;
      }
      if (this.panel === 'feedSources') {
        this.panel = 'feeds';
        return true;
      }
      if (this.panel === 'episodes' || this.panel === 'activeMemories' || this.panel === 'autoMemories') {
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
      if (this.panel === 'haptic') {
        this.panel = 'system';
        return true;
      }
      // 主页小胶囊也是「系统设置」里的二级页
      if (this.panel === 'chips') {
        this.panel = this.chipsFrom.length > 0 ? this.chipsFrom : 'system';
        this.chipsFrom = '';
        return true;
      }
      // 桌面卡片说明页：从卡片点进来也是落在这里，返回一律回系统设置
      if (this.isWidgetPanel()) {
        this.panel = 'system';
        return true;
      }
      if (this.panel.length > 0) {
        this.panel = '';
        return true;
      }
      return false;
    });
    /*
     * 冷启动时 Index 会在本组件挂载**之前**就把 settingsPanel 写成 'widget:xxx'，
     * 而 @StorageLink 的 @Watch 只在**值发生变化**时回调，初始化那次不触发 ——
     * 表现就是「点桌面卡片，进了设置首页，没进卡片页」。
     * 所以挂载时自己再看一眼，有就立刻消费掉。
     */
    this.onExternalPanel();
  }

  aboutToDisappear(): void {
    backNav.unregister('settings');
  }

  private async refresh(): Promise<void> {
    // 统一走 Service 分组接口：判据和上下文装配共用 isPinnedMemory，
    // 保证「界面上归到主动记忆的」和「AI 那边优先带上的」是同一批（判据同一个函数）。
    const grouped: MemoryGrouping = await this.memoryService.listMemoryGroups(300);
    this.activeMemories = grouped.active;
    this.autoMemories = grouped.auto;
    this.memories = this.activeMemories.concat(this.autoMemories);
    this.factGroups = this.buildFactGroups(this.autoMemories);
    // 入口行要显示「共几条事件」+ 最近那一条的标题：跟记忆条数一起取，避免进页面才闪一下
    this.episodeCount = await this.episodeDao.count();
    this.latestEpisodeLabel = '';
    if (this.episodeCount > 0) {
      const ep: EpisodeItem | undefined = await this.episodeDao.latest();
      if (ep !== undefined && ep.title.length > 0) {
        this.latestEpisodeLabel = '最近：' + this.dayLabel(ep.fromAt) + ' · ' + ep.title;
      }
    }
    // 「AI 看到了什么」的条数：外部信息源（RSS）成卡的数目。
    // 和其它入口行一起取，避免进页面后数字才跳一下变。
    try {
      this.feedCardCount = await FeedService.countCards();
    } catch (e) {
      this.feedCardCount = 0;
    }
  }

  /**
   * 按类型分组，组顺序 = 组内最新一条的更新时间（最近动过的那类排最前），组内保持时间倒序。
   * 少于 FACT_GROUP_MIN 条时退化成单个无标题组 —— 三条记忆顶两个小标题更难扫。
   */
  private buildFactGroups(list: MemoryItem[]): FactGroup[] {
    const groups: FactGroup[] = [];
    if (list.length === 0) {
      return groups;
    }
    if (list.length < FACT_GROUP_MIN) {
      groups.push({ label: '', items: list });
      return groups;
    }
    const bins: FactGroup[] = [];
    const latest: number[] = []; // 与 bins 同下标：该组最新更新时间，用于排组序
    for (const m of list) {
      let at: number = bins.length;
      for (let i: number = 0; i < bins.length; i++) {
        if (bins[i].label === this.labelOf(m.type)) {
          at = i;
          break;
        }
      }
      if (at >= bins.length) {
        bins.push({ label: this.labelOf(m.type), items: [] });
        latest.push(0);
      }
      bins[at].items.push(m);
      if (m.updatedAt > latest[at]) {
        latest[at] = m.updatedAt;
      }
    }
    const order: number[] = [];
    for (let i: number = 0; i < bins.length; i++) {
      order.push(i);
    }
    order.sort((a: number, b: number): number => latest[b] - latest[a]);
    for (const i of order) {
      groups.push({ label: bins[i].label + ' · ' + bins[i].items.length, items: bins[i].items });
    }
    return groups;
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

  /** 记忆总开关：读一次真实值（broadcast 只带时间戳，不能当开关状态用） */
  reloadSwitch(): void {
    MemorySwitchService.isEnabled().then((on: boolean): void => {
      this.memoryEnabled = on;
    }).catch((): void => {});
  }

  private async toggleMemory(on: boolean): Promise<void> {
    this.memoryEnabled = on; // 先动 UI，开关不该有延迟感
    try {
      await MemorySwitchService.setEnabled(on);
      this.getUIContext().getPromptAction().showToast({
        message: on ? '记忆已打开，之前记下的都还在' : '记忆已关闭：AI 不再自动记和用，主动交代的仍生效',
        duration: 1800
      });
    } catch (e) {
      this.memoryEnabled = !on;
      this.getUIContext().getPromptAction().showToast({
        message: '没保存成功：' + (e as Error).message, duration: 2000
      });
    }
  }

  onPanelChanged(): void {
    if (this.panel === 'memory') {
      this.refresh();
    }
  }

  /** 消费外部（对话空态「去配置」）发来的子页请求 */
  onExternalPanel(): void {
    const target: string = this.externalPanel;
    if (target.length === 0) {
      return;
    }
    this.externalPanel = '';
    this.hint = '';
    // 桌面卡片点进来：'widget:noteCard' / 'widget:chipCard'
    // 卡片类型编在 panel 里，不再另存一个 @State —— 两个状态同时更新时，
    // 子组件可能先读到旧的那个，表现就是「点便签进了胶囊页」。
    if (target.startsWith('widget:')) {
      this.panel = target;
      return;
    }
    if (target === 'memory') {
      this.refresh();
    }
    this.panel = target;
  }

  /** 子页返回：编辑类回列表，许可回来源页，其余回设置首页 */
  private goBackPanel(): void {
    if (this.panel === 'add' || this.panel === 'memoryEdit') {
      this.panel = this.memoryFromPanel;
      return;
    }
    // 事件回顾与主动记忆都是「AI 的记忆」里的二级页：详情回列表，列表回记忆页
    if (this.panel === 'episodeEdit') {
      this.panel = 'episodes';
      return;
    }
    if (this.panel === 'episodes' || this.panel === 'activeMemories') {
      this.panel = 'memory';
      return;
    }
    if (this.panel === 'feedFolder') {
      this.panel = 'feedSources';
      return;
    }
    if (this.panel === 'feedSources') {
      this.panel = 'feeds';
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
    // 震动反馈是「系统设置」里的二级页
    if (this.panel === 'haptic') {
      this.panel = 'system';
      return;
    }
    // 主页小胶囊同属「系统设置」二级页
    if (this.panel === 'chips') {
      this.panel = 'system';
      return;
    }
    if (this.isWidgetPanel()) {
      this.panel = 'system';
      return;
    }
    if (this.panel === 'feeds') {
      // 1.28：「RSS 拾遗」从记忆页移出，返回回到设置首页；顺手刷新入口行上的成卡条数
      this.panel = '';
      this.refresh();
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
      this.panel = this.memoryFromPanel;
      await this.refresh();
      this.getUIContext().getPromptAction().showToast({ message: '已添加记忆', duration: 1200 });
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({ message: '添加失败：' + (e as Error).message, duration: 2000 });
    }
  }

  private async remove(id: number): Promise<void> {
    try {
      await this.memoryService.deleteMemory(id);
      await this.refresh();
    } catch (e) {
      // 昵称记忆保护开启时删昵称记忆会抛错：直接告诉用户去哪关保护
      this.getUIContext().getPromptAction().showToast({ message: (e as Error).message, duration: 2200 });
    }
  }

  /** 点记忆卡片：进编辑页看全文（列表里只显示 3 行）并可直接改 */
  private openMemoryEdit(m: MemoryItem): void {
    if (!m.id) {
      return;
    }
    this.editId = m.id;
    this.editContent = m.content;
    this.editLabel = this.labelOf(m.type);
    this.memoryFromPanel = this.panel;
    this.panel = 'memoryEdit';
  }

  private async saveMemoryEdit(): Promise<void> {
    try {
      await this.memoryService.updateMemory(this.editId, this.editContent);
      await this.refresh();
      this.panel = this.memoryFromPanel;
      this.getUIContext().getPromptAction().showToast({ message: '已保存', duration: 1200 });
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({ message: '保存失败：' + (e as Error).message, duration: 2000 });
    }
  }

  private async deleteFromEdit(): Promise<void> {
    try {
      await this.memoryService.deleteMemory(this.editId);
    } catch (e) {
      // 被昵称记忆保护拦下：留在编辑页，别假装删掉了
      this.getUIContext().getPromptAction().showToast({ message: (e as Error).message, duration: 2200 });
      return;
    }
    await this.refresh();
    this.panel = this.memoryFromPanel;
    this.getUIContext().getPromptAction().showToast({ message: '已删除', duration: 1200 });
  }

  /** 点事件卡片 → 事件详情（只读）。日期 / 轮数 / 来源只用于展示「这段对话是什么时候、怎么封的」 */
  private openEpisodeEdit(ep: EpisodeItem): void {
    const id: number = ep.id !== undefined ? ep.id : 0;
    if (id <= 0) {
      return;
    }
    this.editEpisodeId = id;
    this.editEpisodeTitle = ep.title;
    this.editEpisodeDigest = ep.digest;
    this.editEpisodeDay = ep.source === 'manual' || ep.edited > 0 ? '手订' : this.dayLabel(ep.fromAt);
    this.editEpisodeTurns = ep.turns;
    this.editEpisodeSource = ep.source === 'manual' || ep.edited > 0
      ? '用户手订 · 不关联原对话'
      : (ep.source === 'sealed' ? '换话题时封存' : '自动封存');
    this.panel = 'episodeEdit';
  }

  private async deleteEpisodeFromEdit(): Promise<void> {
    await this.episodeDao.deleteById(this.editEpisodeId);
    this.panel = 'episodes';
    this.getUIContext().getPromptAction().showToast({ message: '已忘掉这件事', duration: 1500 });
  }

  /** 「10月24日」；跨年补年份，否则两年前的旧事看着像上周 */
  private dayLabel(at: number): string {
    if (at <= 0) {
      return '时间未知';
    }
    const d: Date = new Date(at);
    const now: Date = new Date();
    const md: string = (d.getMonth() + 1) + '月' + d.getDate() + '日';
    return d.getFullYear() === now.getFullYear() ? md : d.getFullYear() + '年' + md;
  }

  /** 清空全部记忆：统一浅色确认弹窗（与清空对话一致） */
  private clearDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '清空全部记忆',
      // 不在这里拼「昵称保护是否开启」：这个弹窗的 builder 是成员初始化时求值的，
      // 文本会停在启动那一刻的开关状态上。这条差异化说明放「记忆指南」里，用条件句表述。
      message: '将删除全部记忆、AI 整理的事件摘要和全部对话记录，便签会保留。此操作不可恢复，确认清空吗？',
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

  /**
   * AI 的记忆页右上角「清空」：删 AI 自己攒的「近期记忆 + 会话总结」，
   * 连带删掉生成它们的对话原文（否则下一轮又会把同一段对话重新总结出来）；
   * 用户亲口交代的「主动记忆」和便签不动。
   */
  private clearAutoDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '清空 AI 的记忆',
      message: '将删除 AI 的近期记忆、会话总结，以及屏幕内的对话记录；主动记忆和便签会保留。此操作不可恢复，确认清空吗？',
      confirmText: '确认清空',
      danger: true,
      onConfirm: (): void => { this.clearAuto(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  private async clearAuto(): Promise<void> {
    await this.memoryService.clearAutoMemory();
    await this.refresh();
    this.getUIContext().getPromptAction().showToast({ message: '已清空', duration: 1500 });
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

  /** 桌面卡片说明页（两种卡片共用，参数编在 panel 里） */
  private isWidgetPanel(): boolean {
    return this.panel.startsWith('widget:');
  }

  private widgetPanelIsNote(): boolean {
    return this.panel.indexOf('noteCard') >= 0;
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
    if (this.panel === 'memory') { return 'AI 的记忆'; }
    if (this.panel === 'activeMemories') { return '主动记忆'; }
    if (this.panel === 'autoMemories') { return 'AI 的会话总结'; }
    if (this.panel === 'memoryEdit') { return '编辑记忆'; }
    if (this.panel === 'add') { return '添加记忆'; }
    if (this.panel === 'episodes') { return 'AI 的近期记忆'; }
    if (this.panel === 'feeds') { return 'AI 的视野'; }
    if (this.panel === 'feedSources') { return '我的订阅源'; }
    if (this.panel === 'feedFolder') { return this.feedFolderName; }
    if (this.panel === 'episodeEdit') { return '事件回顾'; }
    if (this.panel === 'appearance') { return '外观设置'; }
    if (this.panel === 'avatars') { return '角色设置'; }
    if (this.panel === 'voice') { return '播放音色'; }
    if (this.panel === 'search') { return '联网搜索'; }
    if (this.panel === 'commands') { return '对话命令速查'; }
    if (this.panel === 'conversation') { return '对话参数'; }
    if (this.panel === 'system') { return '系统设置'; }
    if (this.panel === 'haptic') { return '震动反馈'; }
    if (this.panel === 'chips') { return '主页小胶囊'; }
    if (this.isWidgetPanel()) { return this.widgetPanelIsNote() ? '桌面便签卡' : '桌面快捷提问卡'; }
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
   * 单条记忆：主动记忆与自动事实共用这一个渲染器，保证两处条目等高。
   * 正文区固定两行高度 —— 一行和两行的卡片不再忽高忽低。
   */
  @Builder
  memoryRow(m: MemoryItem) {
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
          .height(28).padding({ left: 10, right: 10 })
          .textAlign(TextAlign.Center)
          .stateStyles({ pressed: { .fontColor('#059669').fontFamily(this.interfaceFont) } })
          .onClick((): void => { HapticService.tap(); this.openMemoryEdit(m); })
        Text('删除')
          .fontSize(this.f(12)).fontColor('#888888')
          .height(28).padding({ left: 10, right: 10 })
          .margin({ left: 6 })
          .textAlign(TextAlign.Center)
          .stateStyles({ pressed: { .fontColor('#C0584A') } })
          .onClick((): void => { if (m.id) { HapticService.tap(); this.remove(m.id); } })
      }
      .width('100%').height(28).alignItems(VerticalAlign.Center)

      Text(m.content)
        .fontSize(AppearanceService.bodySize(this.appearance))
        .fontFamily(AppearanceService.bodyFamily(this.appearance))
        .fontColor('#333333').width('100%')
        .height(this.f(52))
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        .lineHeight(AppearanceService.bodyLine(this.appearance))
        .margin({ top: 8 })
        .onClick((): void => { HapticService.tap(); this.openMemoryEdit(m); })
    }
    .width('100%').height(this.f(120)).padding(16)
    .backgroundColor('#FFFFFF').borderRadius(16)
    .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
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
          Text('[' + this.editLabel + ']').fontSize(this.f(12)).fontColor('#059669').fontFamily(this.interfaceFont)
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
            HapticService.confirm();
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
          .onClick((): void => { HapticService.tap(); this.deleteFromEdit(); })
        }
      }
      .width('100%')
    }
    // bottom 100：整页覆盖时底部悬浮导航仍浮在上面（68 高 + 24 下边距），
    // 不留这段空白，保存/删除按钮会被导航胶囊压住
    .width('100%').layoutWeight(1).padding({ left: 16, right: 16, top: 8, bottom: 100 })
    .alignItems(HorizontalAlign.Start)
  }

  /**
   * 一条事件：这一页只读，能看、能忘掉；要改叙事请在对话里说「修改第 N 条为…」。
   *
   * 界面不放编辑框，是因为事件是长段落，手滑改错会带偏一整段叙事；
   * 命令层的「修改」会同步清空出处并标成用户手订，不会冒充 AI 从对话里总结的原话。
   * 两边规则在结果上一致：改过的都不再对应某段原对话。
   */
  @Builder
  episodeEditor() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text(this.editEpisodeDay)
          .fontSize(this.f(12)).fontColor('#3E7153')
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor('#EDF3EF').borderRadius(8).flexShrink(0)
        Text(String(this.editEpisodeTurns) + ' 轮')
          .fontSize(this.f(11)).fontColor('#B3B3B3').flexShrink(0)
        Text(this.editEpisodeSource)
          .fontSize(this.f(11)).fontColor('#B3B3B3').maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      }
      .width('100%').alignItems(VerticalAlign.Center)

      Text(this.editEpisodeTitle.length > 0 ? this.editEpisodeTitle : '未命名事件')
        .fontSize(this.f(17)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont)
        .width('100%').lineHeight(this.f(24))

      Scroll() {
        Text(this.editEpisodeDigest)
          .fontSize(AppearanceService.bodySize(this.appearance))
          .fontFamily(AppearanceService.bodyFamily(this.appearance))
          .lineHeight(AppearanceService.bodyLine(this.appearance))
          .fontColor('#333333').width('100%')
      }
      .layoutWeight(1).width('100%').align(Alignment.Top)
      .scrollBar(BarState.Off)

      Text(this.editEpisodeSource.startsWith('用户手订')
        ? '这是你手订过的记录，已不再关联原对话。这里只读；要再改就在对话里说「修改第 N 条为…」。'
        : '这是 AI 对那段对话的概括，不是原话。想改就在对话里说「修改第 N 条为…」，改完会标成你的手订版。')
        .fontSize(this.f(10)).fontColor('#B3B3B3').lineHeight(this.f(16)).width('100%')

      Row() {
        Text('忘掉这件事').fontSize(this.f(13)).fontColor('#C0584A')
      }
      .height(40).constraintSize({ minWidth: 160 }).padding({ left: 12, right: 12 })
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#FBEDEB').borderRadius(20)
      .onClick((): void => { HapticService.tap(); this.deleteEpisodeFromEdit(); })
    }
    .width('100%').layoutWeight(1).padding({ left: 16, right: 16, top: 8, bottom: 100 })
    .alignItems(HorizontalAlign.Start)
  }

  /**
   * 记忆页的小节标题：只有浅灰小字，**不带绿色竖条**。
   * 用户 2026-12-12：「去掉总开关、记忆一、记忆二、记忆三前面的这个绿色的竖条」——
   * 卡片里已经有一块浅绿图标了，再加竖条两处绿打架。别再加回来。
   */
  @Builder
  memLabel(title: string, padTop: number) {
    Text(title)
      .fontSize(this.f(13)).fontWeight(FontWeight.Medium).fontColor('#8C8C8C')
      .letterSpacing(0.4).width('100%')
      .padding({ left: 4, top: padTop })
  }

  /**
   * 记忆页的入口行（2026-12-13）。
   *
   * 用户要求「前面的 4 个合并在一起」：总开关 / 近期记忆 / 主动记忆 / 会话总结
   * 原来是 4 张卡各自带小标题，占了 4 段节奏却只有 3 个入口。
   * 合成一张卡后，行与行之间只留一条细分隔线 —— 和「我的」页的多行卡同一读法：
   * 一张卡装一类东西，进去才是具体条目。所以行样式必须和 SettingRow 一致，
   * 否则同一张卡里一半是「设置行」风格、一半是卡片风格，看着像没做完。
   */
  @Builder
  memEntry(key: string, icon: string, title: string, subtitle: string, count: string, target: string) {
    Row({ space: 12 }) {
      Row() {
        LineIcon({ name: icon, color: '#059669', iconSize: 19, filled: false })
      }
      .width(36).height(36).borderRadius(11).justifyContent(FlexAlign.Center)
      .backgroundColor('#ECFDF5').flexShrink(0)
      .accessibilityLevel('no')

      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(title)
            .fontSize(this.f(15)).fontWeight(FontWeight.Medium).lineHeight(this.f(21))
            .fontColor('#232323').fontFamily(this.interfaceFont).maxLines(1)
          if (count.length > 0) {
            Text(count)
              .fontSize(this.f(10)).fontColor('#8C8C8C')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor('#F2F4F3').borderRadius(6).flexShrink(0)
          }
        }
        .alignItems(VerticalAlign.Center)

        Text(subtitle)
          .fontSize(this.f(12)).fontColor('#8C8C8C').lineHeight(this.f(18))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      Text('›').fontSize(this.f(20)).fontColor('#C9C9C9').flexShrink(0)
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.pressEntry === key ? '#F4F7F5' : Color.Transparent)
    .animation({ duration: 90, curve: Curve.FastOutSlowIn })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(title + (count.length > 0 ? '，' + count : '') + '，' + subtitle)
    .onTouch((event: TouchEvent): void => {
      this.pressEntry = event.type === TouchType.Down ? key : '';
    })
    .onClick((): void => {
      HapticService.tap();
      this.pressEntry = '';
      this.panel = target;
    })
  }

  /** 合并卡里的总开关行：唯一带 Toggle 的一行，副标题说明「开着会怎样」 */
  @Builder
  memMasterRow() {
    Row({ space: 12 }) {
      Row() {
        LineIcon({ name: 'database', color: '#059669', iconSize: 19, filled: false })
      }
      .width(36).height(36).borderRadius(11).justifyContent(FlexAlign.Center)
      .backgroundColor('#ECFDF5').flexShrink(0)
      .accessibilityLevel('no')

      Column({ space: 3 }) {
        Text('超长期记忆系统')
          .fontSize(this.f(15)).fontWeight(FontWeight.Medium).lineHeight(this.f(21))
          .fontColor('#232323').fontFamily(this.interfaceFont)
        // 合并成一行之后，副标题只有 ~13 个字的位置（左边图标、右边 Toggle、右边箭头都占宽）。
        // 真机实测：14 个字就会被省略号吃掉后半句，所以这两句都压到 11 字以内。
        Text(this.memoryEnabled
          ? '开着：会记住并主动用上'
          : '已关闭：不自动记不用')
          .fontSize(this.f(12)).lineHeight(this.f(18)).fontColor('#8C8C8C')
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: this.memoryEnabled })
        .selectedColor('#10B981')
        .flexShrink(0)
        .onChange((on: boolean): void => {
          HapticService.tap();
          this.toggleMemory(on);
        })
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText('超长期记忆系统，' + (this.memoryEnabled ? '已开启' : '已关闭'))
  }

  /** 分组标题：浅灰小字 + 左侧留白，和卡片左边缘对齐 */
  @Builder
  groupLabel(title: string) {
    Text(title)
      .fontSize(this.f(13)).fontWeight(FontWeight.Medium).fontColor('#8C8C8C')
      .letterSpacing(0.4).width('100%')
      .padding({ left: 4, top: 8 })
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
            Column({ space: 0 }) {
              SettingRow({
                icon: 'link', title: '服务商管理', subtitle: '多服务商切换',
                onTap: (): void => { this.onRowClick('providers'); }
              })
              SettingRow({
                icon: 'tune', title: '对话参数', subtitle: '思考强度 · 温度',
                onTap: (): void => { this.onRowClick('conversation'); }
              })
              SettingRow({
                icon: 'speaker', title: '播放音色', subtitle: '离线语音 · 云端语音',
                onTap: (): void => { this.onRowClick('voice'); }
              })
              SettingRow({
                icon: 'search', title: '联网搜索', subtitle: '七家可选',
                onTap: (): void => { this.onRowClick('search'); }
              })
              SettingRow({
                icon: 'note', title: '对话命令速查', subtitle: '内置命令说明',
                onTap: (): void => { this.onRowClick('commands'); }
              })
            }
            .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
            .backgroundColor('#FFFFFF').borderRadius(16)
            .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
            // 行内按压底色是直角块，裁到卡片圆角内，首尾行才不会在四个角上露出方角
            .clip(true)

            this.groupLabel('记忆与数据')
            Column({ space: 0 }) {
              SettingRow({
                icon: 'database', title: 'AI 的记忆',
                subtitle: '共 ' + this.memories.length + ' 条 · ' + this.episodeCount + ' 条事件',
                onTap: (): void => { this.onRowClick('memory'); }
              })
              SettingRow({
                icon: 'search',
                title: 'RSS 拾遗',
                subtitle: 'AI 的视野 · 每天帮你提炼要点' +
                  (this.feedCardCount > 0 ? ' · ' + String(this.feedCardCount) + ' 条' : ''),
                onTap: (): void => { this.onRowClick('feeds'); }
              })
              SettingRow({
                icon: 'cloud', title: '备份与恢复', subtitle: '本机备份 · WebDAV 云端',
                onTap: (): void => { this.onRowClick('backup'); }
              })
            }
            .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
            .backgroundColor('#FFFFFF').borderRadius(16)
            .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
            // 行内按压底色是直角块，裁到卡片圆角内，首尾行才不会在四个角上露出方角
            .clip(true)

            this.groupLabel('个性化')
            Column({ space: 0 }) {
              SettingRow({
                icon: 'person', title: '角色设置', subtitle: '头像 · 昵称设置',
                onTap: (): void => { this.onRowClick('avatars'); }
              })
              SettingRow({
                icon: 'palette', title: '外观设置', subtitle: '主题 · 字体 · 排版',
                onTap: (): void => { this.onRowClick('appearance'); }
              })
              SettingRow({
                icon: 'tune', title: '系统设置', subtitle: '震动 · 对话小胶囊 · 桌面卡片',
                onTap: (): void => { this.onRowClick('system'); }
              })
            }
            .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
            .backgroundColor('#FFFFFF').borderRadius(16)
            .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
            // 行内按压底色是直角块，裁到卡片圆角内，首尾行才不会在四个角上露出方角
            .clip(true)

            this.groupLabel('关于')
            Column({ space: 0 }) {
              SettingRow({
                icon: 'robot', title: '关于', subtitle: 'MemoAI',
                onTap: (): void => { this.onRowClick('about'); }
              })
            }
            .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
            .backgroundColor('#FFFFFF').borderRadius(16)
            .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
            // 行内按压底色是直角块，裁到卡片圆角内，首尾行才不会在四个角上露出方角
            .clip(true)

            this.groupLabel('危险操作')
            Column({ space: 0 }) {
              SettingRow({
                icon: 'trash', title: '清空全部记忆', subtitle: '记忆 · 事件 · 对话一并清除',
                onTap: (): void => { this.onRowClick('clear'); }
              })
            }
            .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
            .backgroundColor('#FFFFFF').borderRadius(16)
            .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
            // 行内按压底色是直角块，裁到卡片圆角内，首尾行才不会在四个角上露出方角
            .clip(true)

            if (this.hint.length > 0) {
              Text(this.hint).fontSize(this.f(12)).fontColor('#10B981').padding({ left: 4 })
            }
          }
          .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 104 })
        }.width('100%').layoutWeight(1).align(Alignment.Top)
        // 不画系统滚动条：真机上那条细长灰杠从标题一直拖到页脚，和纸白底、圆角卡片完全不搭。
        // 这一页本来只有几屏，一滑到底的位置靠留白就够判断（与应用内其它 Scroll 一致）。
        .scrollBar(BarState.Off)
      }
      .width('100%').height('100%').backgroundColor('#F5F7F6')
      // 子页推入时首页向左让 10vp。子页整页不透明，单看是看不出来的；
      // 但子页带淡入，推进过程中能透出下层在让位，观感是「叠了一层」而不是「换了一张」。
      .translate({ x: this.panel.length > 0 ? -Motion.SHIFT : 0 })
      .animation({ duration: Motion.PAGE_IN, curve: Curve.FastOutSlowIn })

      // 子页面整页覆盖：同一组件叠多个 bindSheet 会冲突，点不进去
      if (this.panel.length > 0) {
        Column() {
          // 返回按钮统一走 BackButton：图标盒 28×44、热区 48×48、右侧留 14vp 与标题分开
          Row() {
            BackButton({ iconSize: this.f(26), onTap: (): void => { this.goBackPanel(); } })
            Text(this.panelTitle()).fontSize(this.f(TITLE_SUB)).fontWeight(FontWeight.Medium)
              .letterSpacing(0.6).fontColor('#232323').fontFamily(this.interfaceFont)
            Blank()
            // 清空入口移到「AI 的记忆」页右上角：删近期记忆 + 会话总结，主动记忆保不动，且必须二次确认
            if (this.panel === 'memory') {
              Row() {
                Text('清空').fontSize(this.f(13)).fontColor('#8C8C8C')
              }
              .height(44).padding({ left: 12, right: 2 })
              .justifyContent(FlexAlign.Center)
              .accessibilityRole(AccessibilityRoleType.BUTTON)
              .accessibilityText('清空 AI 的记忆')
              .onClick((): void => { HapticService.tap(); this.clearAutoDialog.open(); })
            }
            // 主动记忆子页：添加入口放在标题栏右侧，记忆页本身没有（统一从子页进）
            if (this.panel === 'activeMemories') {
              Row() {
                Text('+ 添加').fontSize(this.f(13)).fontColor('#059669').fontFamily(this.interfaceFont)
              }
              .height(44).padding({ left: 12, right: 2 })
              .justifyContent(FlexAlign.Center)
              .accessibilityRole(AccessibilityRoleType.BUTTON)
              .accessibilityText('添加主动记忆')
              .onClick((): void => { HapticService.tap(); this.memoryFromPanel = 'activeMemories'; this.panel = 'add'; })
            }
          }
          .width('100%').alignItems(VerticalAlign.Center)
          .padding({ left: 16, right: 16, top: 10 + this.headerTop, bottom: 8 })

          if (this.panel === 'add' || this.panel === 'memoryEdit') {
            // 添加/编辑记忆：整页只剩一个输入区，框内自由滚动，不受外层 Scroll 抢手势
            this.memoryEditor()
          } else if (this.panel === 'episodeEdit') {
            this.episodeEditor()
          } else if (this.panel === 'chips') {
            // 胶囊编辑自带 Scroll + 底部固定操作栏，必须放在外层 Scroll **之外**：
            // 套进去的话它的 height('100%') 会按 Scroll 的内容高解析，列表撑不开、底栏被裁。
            // 包一层 Column 再给底部 104：悬浮 Tab 栏画在本页之上，
            // 不让的话「完成」按钮正好被它压住（真机上几乎点不到）。
            // 直接给 ChipEditor 加 padding 不行 —— 自定义组件上的 padding 不参与内部布局。
            Column() {
              ChipEditor({
                onDone: (): void => {
                  // 从桌面卡片页进来的，改完回那张卡（能立刻看到预览和桌面变了）
                  this.panel = this.chipsFrom.length > 0 ? this.chipsFrom : 'system';
                  this.chipsFrom = '';
                }
              })
                .width('100%').layoutWeight(1)
            }
            .width('100%').layoutWeight(1)
            .padding({ bottom: 104 })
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
                } else if (this.panel === 'search') {
                  SearchSettingsView()
                } else if (this.panel === 'appearance') {
                  AppearanceSettingsView()
                } else if (this.panel === 'system') {
                  SystemSettingsView({
                    onOpenHaptic: (): void => { this.panel = 'haptic'; },
                    onOpenChips: (): void => {
                      this.chipsFrom = '';
                      this.panel = 'chips';
                    },
                    onOpenWidget: (kind: string): void => {
                      // 从菜单进来不是「点某一张卡」：清掉 cardId，页面按全局设置显示
                      AppStorage.setOrCreate('widgetCardId', '');
                      this.panel = 'widget:' + (kind === 'note' ? 'noteCard' : 'chipCard');
                    }
                  })
                } else if (this.isWidgetPanel()) {
                  WidgetCardSettingsView({
                    kind: this.widgetPanelIsNote() ? 'note' : 'chip',
                    cardId: this.widgetCardId,
                    onOpenChips: (): void => {
                      // 记住来路，改完回这张卡，而不是回设置首页
                      this.chipsFrom = this.panel;
                      this.panel = 'chips';
                    }
                  })
                } else if (this.panel === 'haptic') {
                  HapticSettingsView()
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
                } else if (this.panel === 'episodes') {
                  EpisodeListView({
                    onOpenTap: (ep: EpisodeItem): void => { this.openEpisodeEdit(ep); }
                  })
                } else if (this.panel === 'feeds') {
                  FeedSettingsView({
                    onOpenManage: (): void => { this.panel = 'feedSources'; }
                  })
                } else if (this.panel === 'feedSources' || this.panel === 'feedFolder') {
                  // 同一个组件两层：folder 为空是总览（我的订阅 + 文件夹列表），
                  // 非空是该分类的源清单 —— 用户要求「不要全部罗列在下面」。
                  FeedManageView({
                    folder: this.panel === 'feedFolder' ? this.feedFolderName : '',
                    onOpenFolder: (name: string): void => {
                      this.feedFolderName = name;
                      this.panel = 'feedFolder';
                    },
                    // 文件夹被删掉（或改名后已不存在）：退回总览，否则标题栏会挂着一个不存在的名字
                    onFolderGone: (): void => { this.panel = 'feedSources'; }
                  })
                } else if (this.panel === 'activeMemories') {
                  // 主动记忆子页：主页那张带框入口卡点进来。条目复用同一个渲染器，
                  // 和会话总结子页等高；添加走标题栏「+ 添加」，编辑/删除留在条目上。
                  // 1.16 起主动记忆不再「全文无上限注入」：它排在常驻画像第一顺位，但同样受 8 条约束，
                  // 文案必须如实说明，否则用户会以为存了就一定生效。
                  Column({ space: 12 }) {
                    Text('这里都是你主动给 AI 的：手动添加、对话里说「记住…」、便签点「喂给 AI」。\n' +
                      '它们不受「超长期记忆系统」开关影响，关着也照写、下一轮照用；在常驻画像里排第一顺位 ——' +
                      '和 AI 自己抽的画像一起按重要度排队，最多 8 条进每轮提问。\n' +
                      '排在 8 条之外的内容不会删除，只是这一轮不带；单条超过约 800 字的部分不注入，长文档建议拆成几条。')
                      .fontSize(this.f(12)).fontColor('#8C8C8C').lineHeight(this.f(18)).width('100%')
                    ForEach(this.activeMemories, (m: MemoryItem, index: number) => {
                      this.memoryRow(m)
                    }, (m: MemoryItem, index: number) =>
                      String(m.id ?? index) + '_' + m.accessCount + '_' + m.content.length + '_' + m.content)
                    if (this.activeMemories.length === 0) {
                      Text('还没有主动写入的记忆，点右上角「+ 添加」，或在对话里说「记住…」')
                        .fontSize(this.f(12)).fontColor('#B3B3B3').padding(24)
                    }
                  }
                  .width('100%')
                } else if (this.panel === 'autoMemories') {
                  // AI 的会话总结子页：只放从用户每轮输入里抽出的结构化事实，抽到才写。
                  // 文案要说清它不是「每轮一句对话总结」——那是事件层做的事，免得用户在这找不到而困惑。
                  // 分组只是帮着扫，条目仍复用同一个渲染器，和主动记忆子页等高。
                  Column({ space: 12 }) {
                    Text('这不是「每轮一句」的对话总结 —— 那种对话回顾在「AI 的近期记忆」里。\n' +
                      '这里只看你每轮说的话，抽到身份、偏好、忌讳、习惯、重要关系或明确的时间事件才写一条；' +
                      '问天气、查新闻、聊感受都不会写。同一件事再说一次只更新原来那条，条数不会涨。\n' +
                      '同一个属性的新说法会让旧说法退场：例如先说住杭州、后说搬到上海，旧那条就不再注入、也不列在这里。')
                      .fontSize(this.f(12)).fontColor('#8C8C8C').lineHeight(this.f(18)).width('100%')
                    ForEach(this.factGroups, (g: FactGroup, gi: number) => {
                      Column({ space: 12 }) {
                        if (g.label.length > 0) {
                          Text(g.label)
                            .fontSize(this.f(11)).fontColor('#B3B3B3')
                            .width('100%').padding({ left: 4, top: 4 })
                        }
                        ForEach(g.items, (m: MemoryItem, index: number) => {
                          this.memoryRow(m)
                        }, (m: MemoryItem, index: number) =>
                          String(m.id ?? index) + '_' + m.accessCount + '_' + m.content.length + '_' + m.content)
                      }
                      .width('100%')
                    }, (g: FactGroup, gi: number) => g.label + '_' + String(g.items.length) + '_' + String(gi))
                    if (this.autoMemories.length === 0) {
                      Text('这里通常是空的：只有你说的话里抽到身份、偏好、忌讳、习惯、关系或明确时间事件才会写入。' +
                        '问天气、查新闻、聊感受这类不记。')
                        .fontSize(this.f(12)).fontColor('#B3B3B3').lineHeight(this.f(18)).padding(24)
                    }
                  }
                  .width('100%')
                } else if (this.panel === 'memory') {
                  // 2026-12-13 用户要求：「前面的 4 个合并在一起，AI 看到了什么作为一个单独的项目」。
                  // 原来 总开关 / 记忆一 / 记忆二 / 记忆三 各是一张卡、各带一条小标题，
                  // 一页四段节奏却只有三个入口；现在四行合成一张卡、行间一条细分隔线，
                  // 第二块只留「AI 看到了什么」一项（用户明确不要「记忆四」这种编号）。
                  Column({ space: 8 }) {
                    this.memLabel('记忆', 0)
                    Column({ space: 0 }) {
                      this.memMasterRow()
                      SettingsDivider()
                      this.memEntry('episodes', 'list', 'AI 的近期记忆',
                        this.latestEpisodeLabel.length > 0
                          ? this.latestEpisodeLabel
                          : '对话回顾 · 点进去看时间线',
                        this.episodeCount > 0 ? String(this.episodeCount) + ' 条' : '还没有',
                        'episodes')
                      SettingsDivider()
                      this.memEntry('active', 'note', '主动记忆', '主动写入或者以记忆命令写入',
                        this.activeMemories.length > 0 ? String(this.activeMemories.length) + ' 条' : '还没有',
                        'activeMemories')
                      SettingsDivider()
                      this.memEntry('summary', 'robot', 'AI 的会话总结', '从你的话里抽事实',
                        this.autoMemories.length > 0 ? String(this.autoMemories.length) + ' 条' : '还没有',
                        'autoMemories')
                    }
                    .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
                    .backgroundColor('#FFFFFF').borderRadius(16)
                    .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
                    .clip(true)

                    // 「每轮最多 8 条」的规则说明与空态小字：1.28 用户要求「最下面这些小字全部删掉」，不再展示。
                  }
                  // 内容整体下移一点：首个小标题不再紧贴导航栏（用户：「把内容往下移」）
                  .width('100%').padding({ top: 10 })
                }
              }
              // 底部留白 104 → 140：悬浮导航胶囊实测高约 118vp、离屏幕底还有一截，
              // 104 时滚到底最后一张卡的右下角正好被胶囊压住（角色设置的「昵称记忆保护」）。
              .width('100%').padding({ left: 16, right: 16, top: 16, bottom: 140 })
            }.width('100%').layoutWeight(1).align(Alignment.Top)
            // 子页同样不画滚动条（同上：长灰杠太抢眼）
            .scrollBar(BarState.Off)
          }
        }
        .width('100%').height('100%').backgroundColor('#F5F7F6')
        // 14 个子页共用同一套 push/pop：进入从右推入、返回向右滑出。
        // 一级页与二级页（关于→许可、服务商→详情、备份→本机）方向一致，否则层级会乱。
        .transition(Motion.page())
      }
    }
    .width('100%').height('100%')
  }
}
