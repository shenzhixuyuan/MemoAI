/**
 * 桌面「快捷提问」卡（4×2）。
 *
 * 这四只胶囊就是对话页输入框上方那几只（同一份 ChipStore），顺序、隐藏、自建都同步。
 * 点某一只是**直接发出去**，和对话页里打开「直发」开关后一样 —— 卡片上点一下就该有结果，
 * 而不是先跳进应用再让你按一次发送。
 *
 * 点卡片空白处（不是胶囊）→ 打开应用并直达「系统设置 → 桌面卡片 → 快捷提问」。
 *
 * **这一页既不用 @Builder 画胶囊，也不用 ForEach**。
 * 卡片里的数据是后到的（onAddForm 首帧，或宿主 updateForm），
 * @Builder 收到的是值拷贝，一旦参数在创建时是空串，后续数据到了也不会跟着变；
 * ForEach 按 key 做差量，换顺序时 key 集合没变，框架不会移动已有节点。
 * 两种都踩过坑（真机表现：「永远是四个 ＋」「改了胶囊桌面不换」）。
 * 现在四格直接读 @LocalStorageProp，属性变一次就重画一次。
 */
import { chipFont } from '../WidgetModel';

let chipCardStorage: LocalStorage = new LocalStorage();
chipCardStorage.setOrCreate('chip1Id', '');
chipCardStorage.setOrCreate('chip1Label', '');
chipCardStorage.setOrCreate('chip2Id', '');
chipCardStorage.setOrCreate('chip2Label', '');
chipCardStorage.setOrCreate('chip3Id', '');
chipCardStorage.setOrCreate('chip3Label', '');
chipCardStorage.setOrCreate('chip4Id', '');
chipCardStorage.setOrCreate('chip4Label', '');
chipCardStorage.setOrCreate('chipSize', '1');

@Entry(chipCardStorage)
@Component
struct ChipCard {
  @LocalStorageProp('chip1Id') chip1Id: string = '';
  @LocalStorageProp('chip1Label') chip1Label: string = '';
  @LocalStorageProp('chip2Id') chip2Id: string = '';
  @LocalStorageProp('chip2Label') chip2Label: string = '';
  @LocalStorageProp('chip3Id') chip3Id: string = '';
  @LocalStorageProp('chip3Label') chip3Label: string = '';
  @LocalStorageProp('chip4Id') chip4Id: string = '';
  @LocalStorageProp('chip4Label') chip4Label: string = '';
  /** 用户在设置页选的字号档位 */
  @LocalStorageProp('chipSize') chipSize: string = '1';

  private textSize(): number {
    const n: number = parseInt(this.chipSize);
    return chipFont(isNaN(n) ? 1 : n);
  }

  build() {
    Column() {
      Row() {
        Row({ space: 6 }) {
          Row()
            .width(3).height(12).borderRadius(2)
            .backgroundColor('#3E7153')
          Text('快捷提问')
            .fontSize(12).fontColor('#8C8C8C')
        }
        .alignItems(VerticalAlign.Center)
        Blank()
        Text('点一下直接问')
          .fontSize(10).fontColor('#B3B3B3')
      }
      .width('100%')

      /*
       * 两列 × 两排，四格**直接写死**，不经过 ForEach / @Builder。
       *
       * 这一步是被真机教训出来的：卡片里的数据是后到的（onAddForm 首帧 or 宿主 updateForm），
       * @Builder 收的是值拷贝，ForEach 又是按 key 做差量 —— 换顺序时 key 集合没变，
       * 框架不会移动已有节点，表现就是「改了胶囊，桌面上还是老的四个」。
       * 直接读 @LocalStorageProp 就绕开了这两层：属性变一次，这一格就重画一次。
       */
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Row() {
            Text(this.chip1Label.length > 0 ? this.chip1Label :
              (this.chip1Id.length > 0 ? this.chip1Id : '＋'))
              .fontSize(this.textSize())
              .fontColor(this.chip1Label.length > 0 ? '#059669' : '#9AB3A6')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1).height('100%').borderRadius(12)
          .backgroundColor(this.chip1Label.length > 0 ? '#ECFDF5' : '#F4F6F4')
          .justifyContent(FlexAlign.Center).padding({ left: 10, right: 10 })
          .onClick((): void => { this.tap(this.chip1Id); })

          Row() {
            Text(this.chip2Label.length > 0 ? this.chip2Label :
              (this.chip2Id.length > 0 ? this.chip2Id : '＋'))
              .fontSize(this.textSize())
              .fontColor(this.chip2Label.length > 0 ? '#059669' : '#9AB3A6')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1).height('100%').borderRadius(12)
          .backgroundColor(this.chip2Label.length > 0 ? '#ECFDF5' : '#F4F6F4')
          .justifyContent(FlexAlign.Center).padding({ left: 10, right: 10 })
          .onClick((): void => { this.tap(this.chip2Id); })
        }
        .width('100%').layoutWeight(1)

        Row({ space: 8 }) {
          Row() {
            Text(this.chip3Label.length > 0 ? this.chip3Label :
              (this.chip3Id.length > 0 ? this.chip3Id : '＋'))
              .fontSize(this.textSize())
              .fontColor(this.chip3Label.length > 0 ? '#059669' : '#9AB3A6')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1).height('100%').borderRadius(12)
          .backgroundColor(this.chip3Label.length > 0 ? '#ECFDF5' : '#F4F6F4')
          .justifyContent(FlexAlign.Center).padding({ left: 10, right: 10 })
          .onClick((): void => { this.tap(this.chip3Id); })

          Row() {
            Text(this.chip4Label.length > 0 ? this.chip4Label :
              (this.chip4Id.length > 0 ? this.chip4Id : '＋'))
              .fontSize(this.textSize())
              .fontColor(this.chip4Label.length > 0 ? '#059669' : '#9AB3A6')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1).height('100%').borderRadius(12)
          .backgroundColor(this.chip4Label.length > 0 ? '#ECFDF5' : '#F4F6F4')
          .justifyContent(FlexAlign.Center).padding({ left: 10, right: 10 })
          .onClick((): void => { this.tap(this.chip4Id); })
        }
        .width('100%').layoutWeight(1)
      }
      .width('100%')
      .layoutWeight(1)
      .margin({ top: 9 })
    }
    .width('100%').height('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor('#FBFBF9')
    .alignItems(HorizontalAlign.Start)
    .onClick((): void => {
      // 空白处：进设置看这张卡用的是哪四只
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { openWidget: 'chipCard' }
      });
    })
  }

  /** 点某一格：有胶囊就带着 id 拉起应用直发，空槽则进设置 */
  private tap(id: string): void {
    if (id.length > 0) {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { chipId: id }
      });
    } else {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { openWidget: 'chipCard' }
      });
    }
  }
}
