import { EpisodeDao } from '../data/EpisodeDao';
import { EpisodeItem } from '../model/MemoryModel';
import { Events } from '../common/Events';
import { uiFont } from '../service/AppearanceService';
import { AppDialog } from './AppDialog';
import { HapticService } from '../service/HapticService';

/**
 * 「AI 的近期记忆」：AI 每聊几轮把一段对话封成一条事件，这里是那些事件的回看入口。
 *
 * 三个原则（都来自「这是 AI 自己整理的记忆，不是用户的笔记」）：
 *  1. **只读不写**：没有「+ 新建」。事件必须来自真实对话、带着来源消息 id 与时间区间，
 *     手工新建一条等于凭空造一份没有出处的档案，以后问「我们什么时候定的」就指不回原话。
 *  2. **本页只读不可改**：详情页就是纯展示，不放编辑框，避免手滑改错一整段叙事。
 *     要改叙事就在对话里说「修改第 N 条为…」，改完会清空出处、标成用户手订版；
 *     命令层的事实与事件用同一套编号、同一套忘掉/修改/撤销规则。
 *  3. **可删**：删掉 = 让 AI 忘掉这件事，它不再进上下文。
 *
 * 刻意不显示「来源消息」链接：来源消息可能已经被删（删消息不级联删事件），
 * 点了跳不过去反而更困惑；等聊天记录页做了定位锚点再加。
 */
@Component
export struct EpisodeListView {
  @State episodes: EpisodeItem[] = [];
  @State loading: boolean = true;
  /** 待确认删除的那条（0 = 没有） */
  @State pendingDelete: number = 0;
  @StorageLink(Events.MEMORY_CHANGED) @Watch('reload') memoryVersion: number = 0;
  /** 交给父组件切到「事件详情」页：本组件不自己管面板层级 */
  onOpenTap: (ep: EpisodeItem) => void = (): void => {};

  private dao: EpisodeDao = new EpisodeDao();

  private dialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '让 AI 忘掉这件事？',
      message: '这条事件不再进入对话上下文。你们的原话仍在聊天记录里，只是 AI 不会再把它当成「上次聊过的事」提起。',
      cancelText: '留着',
      confirmText: '忘掉',
      danger: true,
      onConfirm: (): void => {
        const id: number = this.pendingDelete;
        this.pendingDelete = 0;
        if (id > 0) {
          this.dao.deleteById(id);
        }
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    this.dao.listForView().then((list: EpisodeItem[]): void => {
      this.episodes = list;
      this.loading = false;
    }).catch((): void => {
      this.loading = false;
    });
  }

  /** 「10月24日」；跨年补上「2025年」，否则两年前的旧事看着像上周 */
  private dayLabel(at: number): string {
    if (at <= 0) {
      return '时间未知';
    }
    const d: Date = new Date(at);
    const now: Date = new Date();
    const md: string = (d.getMonth() + 1) + '月' + d.getDate() + '日';
    return d.getFullYear() === now.getFullYear() ? md : d.getFullYear() + '年' + md;
  }

  private sourceLabel(source: string): string {
    // 只在「换上下文」这种非常规封存上标注；自动封存是常态，标出来只是噪声
    return source === 'sealed' ? '换话题时封存' : '自动封存';
  }

  build() {
    Column({ space: 12 }) {
      // 说明卡：先讲清楚「这是 AI 自己记的」，否则用户会以为是自己写漏了
      Column({ space: 6 }) {
        Text('这是 AI 自己整理的')
          .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#333333')
          .width('100%')
        Text('每聊几轮，它会把这段对话封成一条：只写起因、结论和还没定的事，不写「你问了我答了」。\n' +
          '点开是那天的回顾，这里只读；想改就在对话里说「修改第 N 条为…」，改完标成你的手订版。\n' +
          '忘掉、修改、撤销这些命令，记忆和回顾都能用。')
          .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17))
          .width('100%')
      }
      .width('100%').padding(16).backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      if (this.episodes.length === 0 && !this.loading) {
        Column({ space: 6 }) {
          Text('还没攒到一条')
            .fontSize(uiFont(13)).fontColor('#666666').width('100%').textAlign(TextAlign.Center)
          Text('继续聊几轮就会出现。退到后台、或说「换个新上下文」时会提前封存。')
            .fontSize(uiFont(11)).fontColor('#B3B3B3').lineHeight(uiFont(17))
            .width('100%').textAlign(TextAlign.Center)
        }
        .width('100%').padding({ left: 16, right: 16, top: 32, bottom: 32 })
        .backgroundColor('#FFFFFF').borderRadius(16)
      }

      ForEach(this.episodes, (ep: EpisodeItem) => {
        Column() {
          // 头行：日期 · 轮数 · 来源 ｜ 忘掉
          // 卡片根节点不绑 onClick：会吞掉右侧按钮的点击（记忆卡片踩过这个坑）
          Row({ space: 8 }) {
            Text(this.dayLabel(ep.fromAt))
              .fontSize(uiFont(12)).fontWeight(FontWeight.Medium).fontColor('#3E7153')
              .maxLines(1).flexShrink(0)
            Text(String(ep.turns) + ' 轮')
              .fontSize(uiFont(10)).fontColor('#B3B3B3').maxLines(1).flexShrink(0)
            Text(this.sourceLabel(ep.source))
              .fontSize(uiFont(10)).fontColor('#B3B3B3').maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          }
          .width('100%').alignItems(VerticalAlign.Center)

          Row({ space: 8 }) {
            Text(ep.title.length > 0 ? ep.title : '未命名事件')
              .fontSize(uiFont(14)).fontWeight(FontWeight.Medium).fontColor('#232323')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              // 标题也要能点开详情：之前只有正文绑了点击，用户点标题以为卡片坏了
              .onClick((): void => { HapticService.tap(); this.onOpenTap(ep); })
            // 列表里只留「忘掉」：详情页也只读，整条链路没有留下任何改写入口
            Text('忘掉')
              .fontSize(uiFont(12)).fontColor('#888888')
              .height(36).padding({ left: 10, right: 10 }).textAlign(TextAlign.Center)
              .stateStyles({ pressed: { .fontColor('#C0584A') } })
              .onClick((): void => {
                this.pendingDelete = ep.id !== undefined ? ep.id : 0;
                if (this.pendingDelete > 0) {
                  this.dialog.open();
                }
              })
          }
          .width('100%').alignItems(VerticalAlign.Center).margin({ top: 6 })

          // 正文 4 行；完整内容在详情页。行高取「对话正文」的同一套，和聊天气泡一致
          Text(ep.digest)
            .fontSize(uiFont(13)).fontColor('#555555').width('100%')
            .maxLines(4).textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(uiFont(20))
            .margin({ top: 8 })
            .onClick((): void => { HapticService.tap(); this.onOpenTap(ep); })
        }
        .width('100%').padding(16).backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
      }, (ep: EpisodeItem, index: number) =>
        String(ep.id ?? index) + '_' + ep.edited + '_' + ep.digest.length + '_' + ep.title)

      if (this.episodes.length > 0) {
        Text('这些事件会随本机备份 / WebDAV 快照一起备份。')
          .fontSize(uiFont(10)).fontColor('#B3B3B3').width('100%')
          .padding({ left: 4, right: 4 })
      }
    }
    .width('100%')
  }
}
