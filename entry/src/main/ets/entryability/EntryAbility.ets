import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { AppContext } from '../common/AppContext';
import { MemoryDb } from '../data/MemoryDb';
import { WebDavService } from '../service/WebDavService';
import { ConfigService } from '../service/ConfigService';
import { EpisodeService } from '../service/EpisodeService';
import { MemorySwitchService } from '../service/MemorySwitchService';
import { HapticService } from '../service/HapticService';
import { ThumbBackfillService } from '../service/ThumbBackfillService';
import { AipProbe } from '../service/AipProbe';
import { KeywordExtractor } from '../service/KeywordExtractor';
import { MemoryCurator } from '../service/MemoryCurator';
import { MemoryService } from '../service/MemoryService';

const TAG: string = 'MemoryMateEntryAbility';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, TAG, 'onCreate');
    // 冷启动也可能来自桌面卡片（点胶囊 / 点卡片说明），尽量早地把意图放进 AppStorage：
    // 页面这时还没创建，等 ChatView / Index 起来时自己会取一次。
    EntryAbility.pushWidgetIntent(want);
    // 保存全局 context，供数据库 / 偏好设置使用
    AppContext.set(this.context);
    // 初始化记忆库（建表），异步不阻塞 UI 启动
    MemoryDb.getInstance().init(this.context).catch((err: Error) => {
      hilog.error(0x0000, TAG, 'init db failed: %{public}s', err.message);
    });
    // 记忆开关是同步缓存读的，必须尽早加载；失败内部按「开启」兜底
    MemorySwitchService.load().catch((err: Error) => {
      hilog.error(0x0000, TAG, 'load memory switch failed: %{public}s', err.message);
    });
    // 震动档位同理：热路径同步读，必须在界面起来之前加载好
    HapticService.load().catch((err: Error) => {
      hilog.error(0x0000, TAG, 'load haptic config failed: %{public}s', err.message);
    });
    // P0 探针：验证端侧向量化在本机是否可用（一次性，跑完自动停，不改任何记忆行为）
    AipProbe.runOnce();
    // P1 探针：验证端侧分词/实体（@kit.NaturalLanguageKit）。失败会自动回退 2-gram，不影响主流程；
    // 这里只是把「这台机器到底行不行」写进 hilog + files/nlp_probe.txt，供真机排查。
    KeywordExtractor.probeOnce();
    // 后台整理：合并重复说法、覆盖失效的旧值、补关键词。启动 20 秒后跑一次（不抢首屏 CPU），
    // 之后由每次写入与退后台触发，8 分钟节流 + 单飞，用户感知不到。
    setTimeout((): void => { MemoryCurator.schedule('startup'); }, 20000);
    // 启动补账：升级前就发生过的「搬家/换号/换工作」不会重放，靠这里用有效事实把
    // 主动记忆里的旧值改过来（只碰短句单属性，昵称与长文不动）。排在整理之后，避免抢它的表。
    setTimeout((): void => {
      new MemoryService().reconcilePinnedOnStartup().catch((err: Error): void => {
        hilog.warn(0x0000, TAG, 'reconcile pinned failed: %{public}s', err.message);
      });
    }, 25000);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, TAG, 'onNewWant');
    // 热启动（应用已在后台）：页面都活着，写进 AppStorage 会立刻触发它们的 @Watch
    EntryAbility.pushWidgetIntent(want);
  }

  /**
   * 卡片的点击意图 → AppStorage。
   *
   * 两种意图共用一个 key、一段 JSON：分开两个 key 的话，页面要监听两次、还要自己处理
   * 「先切 Tab 再开面板」的先后顺序；合成一条就能保证顺序只在一处决定。
   * 带上 at 是为了让同一只胶囊连点两次也能再次触发（内容不变时 @Watch 不触发）。
   */
  private static pushWidgetIntent(want: Want): void {
    const params = want.parameters;
    if (params === undefined || params === null) {
      return;
    }
    const chip = params['chipId'];
    if (typeof chip === 'string' && chip.length > 0) {
      const intent: WidgetIntent = { kind: 'chip', id: chip, cardId: '', at: Date.now() };
      AppStorage.setOrCreate('widgetIntent', JSON.stringify(intent));
      hilog.info(0x0000, TAG, 'widget chip intent: %{public}s', chip);
      return;
    }
    const open = params['openWidget'];
    if (typeof open === 'string' && open.length > 0) {
      /*
       * cardId：桌面上可能放了多张便签卡，点哪张就该改哪张。
       * 卡片页面把 onAddForm 时绑下去的 formId 原样回传，这里只负责透传。
       */
      const card = params['cardId'];
      const cardId: string = typeof card === 'string' ? card : '';
      const intent: WidgetIntent = { kind: 'panel', id: open, cardId: cardId, at: Date.now() };
      AppStorage.setOrCreate('widgetIntent', JSON.stringify(intent));
      hilog.info(0x0000, TAG, 'widget panel intent: %{public}s card=%{public}s', open, cardId);
    }
  }

  onDestroy(): void {
    hilog.info(0x0000, TAG, 'onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(0x0000, TAG, 'onWindowStageCreate');
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x0000, TAG, 'loadContent failed: %{public}d', err.code);
        return;
      }
      hilog.info(0x0000, TAG, 'loadContent success');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(0x0000, TAG, 'onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(0x0000, TAG, 'onForeground');
    // WebDAV 自动同步：仅在用户开启且已配置时上传快照；异步不阻塞 UI
    ConfigService.getWebDavConfig().then((config): void => {
      if (config.autoSync && config.serverUrl.trim().length > 0) {
        new WebDavService().autoSyncIfEnabled()
          .then((msg: string): void => { hilog.info(0x0000, TAG, 'auto sync: %{public}s', msg); })
          .catch((err: Error): void => { hilog.error(0x0000, TAG, 'auto sync failed: %{public}s', err.message); });
      }
    }).catch((err: Error): void => {
      hilog.error(0x0000, TAG, 'read dav config failed: %{public}s', err.message);
    });
  }

  onBackground(): void {
    hilog.info(0x0000, TAG, 'onBackground');
    // 事件层兜底：聊了 4 轮以上就封一条，免得"聊两句就走"的对话永远等不到 8 轮阈值。
    // 后台时限有限，这次请求可能被打断 —— 失败就算了，不重试、不影响退出。
    EpisodeService.onAppBackground()
      .then((): void => { hilog.info(0x0000, TAG, 'episode seal on background done'); })
      .catch((err: Error): void => { hilog.error(0x0000, TAG, 'episode seal failed: %{public}s', err.message); });
    // 退后台是整理记忆最合适的时机：没有对话要抢 CPU，正好合并/覆盖/补标签
    MemoryCurator.schedule('background');

    // 历史图片补缩略图：一次会话只跑一次，最多补 6 张，失败跳过。
    // 与上面并行，不 await —— 后台时限紧，谁先被打断都不该拖累另一个。
    ThumbBackfillService.runIfNeeded()
      .catch((err: Error): void => { hilog.warn(0x0000, TAG, 'thumb backfill failed: %{public}s', err.message); });
  }
}

/** 桌面卡片带过来的点击意图 */
interface WidgetIntent {
  kind: string;
  id: string;
  /** 便签卡自己的 formId（桌面上可能有好几张），没带就是空串 */
  cardId: string;
  at: number;
}
