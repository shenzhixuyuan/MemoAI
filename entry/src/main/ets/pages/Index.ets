import { ChatView } from '../components/ChatView';
import { NotesView } from '../components/NotesView';
import { SettingsView } from '../components/SettingsView';
import { LineIcon } from '../components/LineIcon';
import { backNav } from '../service/BackNavService';
import { AppearanceService } from '../service/AppearanceService';

/** 主页面：三个 Tab —— 对话 / 便签 / 我的（记忆已收进“我的”） */
@Entry
@Component
struct Index {
  @State currentTab: number = 0;
  private controller: TabsController = new TabsController();

  @StorageLink('interfaceFont') interfaceFont: string = '';
  /** 其它页面请求切 Tab（如对话空态点「去配置」）：写目标下标，这里消费后复位 */
  @StorageLink('navTab') @Watch('onNavTab') navTab: number = -1;

  aboutToAppear(): void {
    backNav.setActive('chat');
    // 恢复已导入的界面/正文字体，并应用显示模式与沉浸式状态栏
    AppearanceService.get().then((c): void => {
      AppStorage.setOrCreate('interfaceFont', c.interfaceFont);
      AppearanceService.applyDisplayMode(c.displayMode);
      AppearanceService.applyImmersive(c.immersiveStatus);
    });
    const uiContext = this.getUIContext();
    AppearanceService.restoreFonts((name: string, path: string): void => {
      uiContext.getFont().registerFont({ familyName: name, familySrc: 'file://' + path });
    });
  }

  /**
   * 返回键 / 左滑统一拦截：逐层弹掉应用内子页。
   * 无论是否有子页都返回 true —— 左滑/返回键绝不退出桌面，只有底部上滑（系统手势）才回桌面。
   */
  onBackPress(): boolean {
    backNav.pop();
    return true;
  }

  /** 外部请求切 Tab：消费后复位成 -1，避免下次进入时被重复触发 */
  onNavTab(): void {
    const target: number = this.navTab;
    this.navTab = -1;
    if (target >= 0 && target !== this.currentTab) {
      this.switchTab(target);
    }
  }

  private switchTab(index: number): void {
    this.currentTab = index;
    if (index === 0) {
      backNav.setActive('chat');
      // 回到对话页要重新确认一次「Key 是否配好」：用户很可能刚在设置里删过 Key。
      // 以前只在进入设置页时广播，方向反了，导致清空 Key 后仍显示「已配置」。
      AppStorage.setOrCreate('chatEnter', Date.now());
    } else if (index === 1) {
      backNav.setActive('notes');
    } else {
      backNav.setActive('settings');
      // Tabs 不会重新执行 aboutToAppear：进入「我的」时广播一次，让记忆条数/列表立即刷新
      AppStorage.setOrCreate('settingsEnter', Date.now());
    }
    this.controller.changeIndex(index);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Tabs({ barPosition: BarPosition.End, index: this.currentTab, controller: this.controller }) {
        TabContent() {
          ChatView()
        }.tabBar(this.placeholderTab())

        TabContent() {
          NotesView()
        }.tabBar(this.placeholderTab())

        TabContent() {
          SettingsView()
        }.tabBar(this.placeholderTab())
      }
      .width('100%')
      .height('100%')
      .barHeight(0) // 隐藏默认 tabBar，用自定义悬浮胶囊
      .onChange((index: number): void => { this.switchTab(index); })

      // 悬浮胶囊导航：选中/未选中统一用线条图标，只靠颜色和浅绿底区分（实心黑块已去掉）
      Row({ space: 4 }) {
        this.navItem(0, 'chat', '对话')
        this.navItem(1, 'note', '便签')
        this.navItem(2, 'person', '我的')
      }
      .height(68)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .margin({ bottom: 24, left: 24, right: 24 })
      .backgroundColor('#FFFFFF')
      .borderRadius(34)
      .shadow({ radius: 20, color: '#0A000000', offsetY: 6 })
      .justifyContent(FlexAlign.SpaceAround)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F5F6F8')
  }

  @Builder
  placeholderTab() {
    Column().width(0).height(0)
  }

  @Builder
  navItem(index: number, icon: string, name: string) {
    // 图标 32vp（原 28vp 偏小），与文字间距 4vp，文字 11fp 保持不变
    Column({ space: 4 }) {
      LineIcon({
        name: icon,
        color: this.currentTab === index ? '#3E7153' : '#8C8C8C',
        iconSize: 30,
        filled: false
      })
      Text(name)
        .fontSize(11)
        .fontColor(this.currentTab === index ? '#3E7153' : '#8C8C8C')
        .fontWeight(this.currentTab === index ? FontWeight.Medium : FontWeight.Normal)
        .fontFamily(this.interfaceFont.length > 0 ? this.interfaceFont : 'HarmonyOS Sans SC')
    }
    .width(80)
    .height(58)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(this.currentTab === index ? '#EDF3EF' : '#FFFFFF')
    .borderRadius(29)
    .onClick((): void => {
      this.switchTab(index);
    })
  }
}
