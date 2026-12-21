/**
 * 跨页面刷新事件。
 *
 * 三个 Tab 由 Tabs 一次性创建，切换 Tab 不会重新执行 aboutToAppear，
 * 因此在对话里「记住…」写入记忆后，「我的 → AI 的记忆」若不监听事件就会一直显示旧列表。
 * 记忆表的所有写操作都在 MemoryDao 里统一广播一次，页面用 @StorageLink 接收。
 */
export class Events {
  static readonly MEMORY_CHANGED: string = 'memoryVersion';
  /**
   * 便签表被写了（对话里「一键存便签」）。
   * 便签页常驻不重建，不广播的话切过去还是旧列表，用户会以为没存上。
   */
  static readonly NOTES_CHANGED: string = 'noteVersion';
  /**
   * 整库被覆盖（恢复备份）时广播。
   * 记忆表的写操作会逐个 notifyMemoryChanged，但恢复是「删库重建」，
   * 对话页内存里的消息列表不会自动重载 —— 需要一个单独的信号让它整表重读。
   */
  static readonly DATA_RESTORED: string = 'dataRestored';
  /**
   * 快捷胶囊列表被改了（对话页长按编辑，或「系统设置 → 主页小胶囊」）。
   * 两处是同一排按钮的两个入口，共用一个存储；不广播的话改完另一处还是旧顺序。
   */
  static readonly CHIPS_CHANGED: string = 'chipVersion';

  static notifyMemoryChanged(): void {
    AppStorage.setOrCreate(Events.MEMORY_CHANGED, Date.now());
  }

  static notifyChipsChanged(): void {
    AppStorage.setOrCreate(Events.CHIPS_CHANGED, Date.now());
  }

  static notifyNotesChanged(): void {
    AppStorage.setOrCreate(Events.NOTES_CHANGED, Date.now());
  }

  static notifyDataRestored(): void {
    AppStorage.setOrCreate(Events.DATA_RESTORED, Date.now());
  }
}
