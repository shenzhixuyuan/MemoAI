import { ChatDao } from '../data/ChatDao';
import { AttachService } from './AttachService';
import { Attachment, ChatMessage } from '../model/MemoryModel';
import { Logger } from '../common/Logger';

const TAG: string = 'ThumbBackfill';

/** 回看多少条消息：缩略图只影响正在滚动看的那一段，没必要扫全库 */
const LOOKBACK: number = 120;
/**
 * 每次启动最多补几张。
 * 补一张要读主图（约 1MB）+ 解码 + 重编码，在后台连做二十张会和滑动抢 CPU；
 * 分成几次启动慢慢补完，用户感知不到，代价是「老图第一眼仍是主图」。
 */
const MAX_PER_RUN: number = 6;

/**
 * 给「升级前发的图片」补缩略图。
 *
 * 为什么需要：缩略图是 1.04 下午才加的，之前入库的附件没有 `thumbPath` 字段，
 * 气泡会回落到主图 —— 一张 1568 长边位图解码约 9.8MB，老图多的会话滚起来照样吃内存。
 *
 * 设计要点：
 *  - **一次会话只跑一次**：`done` 标记挡住重复调度，退出进程自然清零；
 *  - **幂等**：`thumbPath` 已有值就跳过；补不了（主图被删/损坏）的写回主图路径当墓碑，
 *    下次不再重试同一张，否则每次启动都卡在同一张坏图上，后面的永远轮不到；
 *  - **不阻塞**：调用方不 await 也能用，失败只记日志。
 */
export class ThumbBackfillService {
  private static running: boolean = false;
  private static done: boolean = false;

  /** 冷启或退到后台时调一次；重入安全 */
  static async runIfNeeded(): Promise<void> {
    if (ThumbBackfillService.running || ThumbBackfillService.done) {
      return;
    }
    ThumbBackfillService.running = true;
    try {
      await ThumbBackfillService.run();
    } catch (e) {
      Logger.warn(TAG, '补缩略图失败：' + (e as Error).message);
    } finally {
      ThumbBackfillService.running = false;
      ThumbBackfillService.done = true;
    }
  }

  private static async run(): Promise<void> {
    const chatDao: ChatDao = new ChatDao();
    const msgs: ChatMessage[] = await chatDao.listRecent(LOOKBACK);
    let patched: number = 0;
    for (const m of msgs) {
      if (patched >= MAX_PER_RUN) {
        break;
      }
      const raw: string = m.attachments ?? '';
      // 粗筛：绝大多数消息没有附件，先按字符串挡掉，避免每条都 JSON.parse
      if (raw.length === 0 || raw.indexOf('"image"') < 0) {
        continue;
      }
      let list: Attachment[] = [];
      try {
        list = JSON.parse(raw) as Attachment[];
      } catch (e) {
        continue; // 老数据的脏 JSON：跳过，别让一条坏记录挡住整个回填
      }
      let changed: boolean = false;
      for (const a of list) {
        if (patched >= MAX_PER_RUN) {
          break;
        }
        if (a.kind !== 'image') {
          continue;
        }
        const thumb: string = a.thumbPath !== undefined ? a.thumbPath : '';
        if (thumb.length > 0) {
          continue;
        }
        try {
          a.thumbPath = await AttachService.rebuildThumb(a);
          patched++;
          changed = true;
        } catch (e) {
          // 主图没了或坏了：写回主图路径当墓碑（thumbUri 会直接用它，行为与今天一致）
          a.thumbPath = a.path;
          changed = true;
          Logger.info(TAG, '跳过一张补不了的图：' + (e as Error).message);
        }
      }
      const id: number = m.id !== undefined ? m.id : 0;
      if (changed && id > 0) {
        await chatDao.updateAttachments(id, JSON.stringify(list));
      }
    }
    if (patched > 0) {
      Logger.info(TAG, '已为 ' + String(patched) + ' 张历史图片补上缩略图');
    }
  }
}
