/**
 * 桌面「便签」卡（4×2，横向）。
 *
 * 为什么是 4×2 而不是 2×2：便签的内容是**成段的文字**，方形卡里正文只能挤出三行，
 * 看起来像被裁过的截图；横向卡能把标题和正文摊平，像一张真的便条。
 *
 * 设计上刻意**不铺整块色**：米白底 + 左侧一条 3vp 绿线，和桌面上一堆高饱和第三方组件区分开，
 * 也不会把壁纸切出一个方块。
 *
 * **一张卡只显示一条**，但桌面上可以放好几张、每张显示不同的一条 ——
 * 靠的是把 formId 一起绑下来：点卡片时回传 cardId，设置页就能只改这一张。
 *
 * 交互：点卡片任意位置 → 打开应用并直达设置里「这张卡」的那一页。
 */
import { CardFont, noteFont, noteLines } from '../WidgetModel';

let noteCardStorage: LocalStorage = new LocalStorage();
noteCardStorage.setOrCreate('hasNote', '');
noteCardStorage.setOrCreate('noteTitle', '');
noteCardStorage.setOrCreate('noteBody', '');
noteCardStorage.setOrCreate('noteDate', '');
noteCardStorage.setOrCreate('notePinned', '');
noteCardStorage.setOrCreate('noteTotal', '0');
noteCardStorage.setOrCreate('noteSize', '1');
noteCardStorage.setOrCreate('cardId', '');

@Entry(noteCardStorage)
@Component
struct NoteCard {
  @LocalStorageProp('hasNote') hasNote: string = '';
  @LocalStorageProp('noteTitle') noteTitle: string = '';
  @LocalStorageProp('noteBody') noteBody: string = '';
  @LocalStorageProp('noteDate') noteDate: string = '';
  @LocalStorageProp('notePinned') notePinned: string = '';
  @LocalStorageProp('noteTotal') noteTotal: string = '0';
  /** 用户在设置页选的字号档位（小 / 标准 / 大 / 特大） */
  @LocalStorageProp('noteSize') noteSize: string = '1';
  /** 这张卡自己的 formId，点下去要带回去 */
  @LocalStorageProp('cardId') cardId: string = '';

  /** 档位 → 一套字号。行数跟着档位一起变，见 WidgetModel.noteFont 的说明 */
  private font(): CardFont {
    const n: number = parseInt(this.noteSize);
    return noteFont(isNaN(n) ? 1 : n);
  }

  /** 抬头右侧只放日期 */
  private metaText(): string {
    return this.noteDate.length > 0 ? this.noteDate : '';
  }

  build() {
    Row({ space: 0 }) {
      // 左侧竖线：整卡唯一的彩色，既是「便签」的身份色，又不至于铺满。
      // 1.11 起减到 2vp、降到 60% 不透明度 —— 原来的 3vp 实心深绿在深色壁纸上
      // 比正文还抢眼，便签卡应该让字先被看见。
      Row()
        .width(2).height('100%').borderRadius(1)
        .backgroundColor('#993E7153')

      Column() {
        // 抬头整体降权：标签、星标、日期都压到 9~11sp 浅灰，
        // 它们只是「这是什么、哪天写的」的注脚，不该和正文抢视线。
        Row({ space: 4 }) {
          Text('便签')
            .fontSize(11).fontColor('#A6A6A6').lineHeight(15)
          if (this.notePinned === '1') {
            Text('★')
              .fontSize(9).fontColor('#CFC2A0').lineHeight(15)
          }
          Blank()
          Text(this.metaText())
            .fontSize(10).fontColor('#C4C4C4')
            .lineHeight(15)
            .maxLines(1)
        }
        .width('100%')
        .height(15)
        .alignItems(VerticalAlign.Center)

        if (this.hasNote === '1') {
          // 没有标题就不占那一行：空标题印成「无标题」既难看又白占一行，
          // 正文直接顶到最上面，字还能多显示半行。
          if (this.noteTitle.length > 0) {
            // 标题 = 浅灰引言，不是标题：小一号、不加粗、贴着正文当「这条便签讲什么」
            Text(this.noteTitle)
              .fontSize(this.font().title).fontColor('#9A9A9A')
              .lineHeight(18)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%').margin({ top: 4 })
          }
          // 正文：深灰而不是纯黑。纯黑在浅底上对比过硬，整段读起来像警告不像便签
          Text(this.noteBody)
            .fontSize(this.font().body).fontColor('#3A3A3A')
            .lineHeight(this.font().line)
            .maxLines(noteLines(this.font(), this.noteTitle.length > 0))
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .margin({ top: 3 })
        } else {
          Column({ space: 4 }) {
            Text('还没有便签')
              .fontSize(14).fontColor('#8C8C8C')
            Text('点一下打开应用，写一条就显示在这里')
              .fontSize(12).fontColor('#B3B3B3')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
        }
        Blank()
      }
      .layoutWeight(1)
      .height('100%')
      .padding({ left: 11, right: 2 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%').height('100%')
    .padding({ left: 12, right: 12, top: 11, bottom: 11 })
    // 半透明白：form_config 里给这张卡开了 transparencyEnabled，
    // 90% 白压在壁纸上会透出一点底色，深色桌面下不再是一块生硬的白板。
    // 不做毛玻璃（backdropBlur）：卡片由桌面进程渲染，模糊背景拿不到，强行写只是假象；
    // 降低不透明度已经能消除「白得扎眼」，还不会让正文对比度掉到看不清。
    .backgroundColor('#E6FFFFFF')
    .alignItems(VerticalAlign.Top)
    // 字号调到特大时宁可裁掉，也不要让文字跑到卡片框外面
    .clip(true)
    .onClick((): void => {
      // 带 cardId：桌面上可能有好几张便签卡，设置页要能分清点的是哪一张
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { openWidget: 'noteCard', cardId: this.cardId }
      });
    })
  }
}
