/**
 * 跨页面刷新事件。
 *
 * 三个 Tab 由 Tabs 一次性创建，切换 Tab 不会重新执行 aboutToAppear，
 * 因此在对话里「记住…」写入记忆后，「我的 → 我的记忆」若不监听事件就会一直显示旧列表。
 * 记忆表的所有写操作都在 MemoryDao 里统一广播一次，页面用 @StorageLink 接收。
 */
export class Events {
  static readonly MEMORY_CHANGED: string = 'memoryVersion';
  /**
   * 整库被覆盖（恢复备份）时广播。
   * 记忆表的写操作会逐个 notifyMemoryChanged，但恢复是「删库重建」，
   * 对话页内存里的消息列表不会自动重载 —— 需要一个单独的信号让它整表重读。
   */
  static readonly DATA_RESTORED: string = 'dataRestored';

  static notifyMemoryChanged(): void {
    AppStorage.setOrCreate(Events.MEMORY_CHANGED, Date.now());
  }

  static notifyDataRestored(): void {
    AppStorage.setOrCreate(Events.DATA_RESTORED, Date.now());
  }
}
