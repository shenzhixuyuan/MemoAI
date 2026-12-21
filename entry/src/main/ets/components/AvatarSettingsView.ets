import { AvatarService, AvatarConfig, NAME_MAX, DEFAULT_MY_NAME, DEFAULT_AI_NAME } from '../service/AvatarService';
import { AvatarCropView } from './AvatarCropView';
import { LineIcon } from './LineIcon';
import { uiFont } from '../service/AppearanceService';
import { MemoryService } from '../service/MemoryService';
import { MemoryItem } from '../model/MemoryModel';
import { Events } from '../common/Events';
import { HapticService } from '../service/HapticService';
import {
  SettingsDivider, SettingButton, SETTING_ROW_PAD_V, SETTING_ROW_MIN_H, SETTING_CARD_PAD_V, SETTING_CARD_GAP } from './SettingsKit';

/**
 * 角色设置页的一行。必须用独立 @Component + @Prop 接收 path：
 * @Builder 按值传参时，父组件 @State 变化不会可靠重绘该行（实测导入成功后仍显示默认占位）。
 */
@Component
struct AvatarSettingRow {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop path: string = '';
  @Prop kind: 'mine' | 'ai' = 'mine';
  @Prop title: string = '';
  @Prop hint: string = '';
  @Prop initial: string = 'AI';
  onImport: (kind: 'mine' | 'ai') => void = (): void => {};
  onReset: (kind: 'mine' | 'ai') => void = (): void => {};

  build() {
    Row({ space: 16 }) {
      // 这里只表示头像本身：气泡里那个 32vp 正圆用的也是这张图，改这里只改「脸」
      Stack() {
        if (this.path.length > 0) {
          Image(AvatarService.displayUri(this.path))
            .width(48).height(48).borderRadius(24).objectFit(ImageFit.Cover)
        } else if (this.kind === 'mine') {
          LineIcon({ name: 'person', color: '#059669', iconSize: 22, filled: true })
        } else {
          Text(this.initial).fontSize(uiFont(16)).fontWeight(FontWeight.Bold)
            .fontColor('#059669').fontFamily(this.interfaceFont).maxLines(1)
        }
      }
      .width(48).height(48).borderRadius(24)
      .backgroundColor('#ECFDF5')
      .flexShrink(0)
      .onClick((): void => { HapticService.tap(); this.onImport(this.kind); })

      Column({ space: 4 }) {
        Text(this.title).fontSize(uiFont(15)).fontColor('#232323').fontFamily(this.interfaceFont).lineHeight(uiFont(21))
        Text(this.hint)
          .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(16))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      // 右侧两个操作按钮包在一行里：整体垂直居中，间距 12vp
      Row({ space: 12 }) {
        if (this.path.length > 0) {
          Row() {
            Text('恢复').fontSize(uiFont(12)).fontColor('#8C8C8C')
          }
          .height(44).constraintSize({ minWidth: 40 })
          .justifyContent(FlexAlign.Center)
          .onClick((): void => { HapticService.tap(); this.onReset(this.kind); })
        }
        Row() {
          Text(this.path.length > 0 ? '更换' : '导入').fontSize(uiFont(13)).fontColor('#059669').fontFamily(this.interfaceFont)
        }
        .height(44).constraintSize({ minWidth: 40 })
        .justifyContent(FlexAlign.Center)
        .onClick((): void => { HapticService.tap(); this.onImport(this.kind); })
      }
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)
    }
    .width('100%').padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
  }
}

/** 通用开关：44×26 胶囊 + 18 白点，与应用内其它开关同一形态 */
@Component
struct ChipsSwitchChip {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop on: boolean = false;
  /** 无障碍朗读用的名字：这个开关管什么事，读屏时要能听出来 */
  @Prop label: string = '开关';
  onToggle: (value: boolean) => void = (): void => {};

  build() {
    Row() {
      Column()
        .width(18).height(18).borderRadius(9)
        .backgroundColor('#FFFFFF')
        .shadow({ radius: 2, color: '#1A000000', offsetY: 1 })
    }
    .width(44).height(26)
    .padding(4)
    .borderRadius(13)
    .backgroundColor(this.on ? '#10B981' : '#E3E7E5')
    .justifyContent(this.on ? FlexAlign.End : FlexAlign.Start)
    .animation({ duration: 180, curve: Curve.EaseOut })
    .accessibilityRole(AccessibilityRoleType.SWITCH)
    .accessibilityText(this.label + (this.on ? '已开启' : '已关闭'))
    .onClick((): void => { HapticService.tap(); this.onToggle(!this.on); })
  }
}

/** 昵称输入行：允许任意符号与 emoji，右侧显示已用字符数 */
@Component
struct NicknameRow {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @Prop label: string = '';
  @Prop hint: string = '';
  @Prop value: string = '';
  @Prop placeholder: string = '';
  @Prop count: number = 0;
  onChanged: (value: string) => void = (): void => {};

  build() {
    Row({ space: 12 }) {
      // 标签与说明竖排：单行写「我的昵称 · AI 怎么称呼你」会被挤成省略号
      Column({ space: 1 }) {
        Text(this.label).fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont).maxLines(1)
        Text(this.hint).fontSize(uiFont(10)).fontColor('#B3B3B3').maxLines(1)
      }
      .constraintSize({ minWidth: 88 }).alignItems(HorizontalAlign.Start).flexShrink(0)

      TextInput({ text: this.value, placeholder: this.placeholder })
        .layoutWeight(1).height(40).fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont)
        .placeholderColor('#B3B3B3')
        .backgroundColor('#F7F9F8').borderRadius(10)
        .border({ width: 1, color: '#E8ECE9' })
        .padding({ left: 12, right: 10 })
        .maxLength(NAME_MAX * 2) // 粗限定：emoji 占两个 UTF-16 单元，实际字符数在右侧单独统计
        .onChange((v: string): void => { this.onChanged(v); })
      Text(this.count + '/' + NAME_MAX)
        .fontSize(uiFont(10)).fontColor(this.count >= NAME_MAX ? '#C0584A' : '#B3B3B3')
        .width(34).textAlign(TextAlign.End).flexShrink(0)
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
  }
}

/**
 * 双方头像与昵称设置：参照 QQ 聊天，分别给「我」和「AI」设置头像与昵称。
 * 选图后进入「移动和缩放」页裁剪，最终头像复制到沙箱并持久化；
 * 聊天页通过 AvatarService.VERSION_KEY 即时刷新（标题栏显示 AI 昵称）。
 */
@Component
export struct AvatarSettingsView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @State mine: string = '';
  @State ai: string = '';
  @State myName: string = DEFAULT_MY_NAME;
  @State aiName: string = DEFAULT_AI_NAME;
  /** 对话空态的全屏背景照片：独立的一份，和 AI 头像无关 */
  @State bg: string = '';
  @State cropSrc: string = '';
  @State cropKind: 'mine' | 'ai' = 'mine';
  /** 昵称是否写入了记忆：这里一眼可见，并与写入/撤销（以及对话里的删除命令）联动 */
  @State namesInMemory: boolean = false;
  /** 昵称记忆保护（默认关闭）：开了之后清空和手动删除都不碰昵称，要删先关保护 */
  @State guardOn: boolean = false;
  /** 点对话照片是否全屏预览（默认关闭）：关着时照片只是照片，点它不跳全屏 */
  @State stagePreviewOn: boolean = false;
  /** 昵称记忆被别处删掉（对话命令 / 清空）时也要同步状态 */
  @StorageLink(Events.MEMORY_CHANGED) @Watch('onMemoryChanged') memoryVersion: number = 0;
  /** 昵称输入防抖：连续输入时只在停手后写一次 */
  private saveTimer: number = -1;
  private memoryService: MemoryService = new MemoryService();

  aboutToAppear(): void {
    AvatarService.get().then((c: AvatarConfig): void => {
      this.mine = c.mine;
      this.ai = c.ai;
      this.myName = c.myName;
      this.aiName = c.aiName;
      this.bg = c.bg;
    });
    this.refreshNameMemoryState();
    AvatarService.getGuard().then((on: boolean): void => {
      this.guardOn = on;
    }).catch((): void => {});
    AvatarService.getStagePreview().then((on: boolean): void => {
      this.stagePreviewOn = on;
    }).catch((): void => {});
  }

  /** 点照片全屏预览：写配置 + 广播（对话页常驻，不广播会还按旧开关走） */
  private async setStagePreview(on: boolean): Promise<void> {
    this.stagePreviewOn = on;
    await AvatarService.setStagePreview(on);
    this.toast(on ? '已开启：点对话照片可全屏' : '已关闭：点照片不再跳全屏');
  }

  /** 昵称记忆保护：写配置 + 立刻生效（清空逻辑每次执行前都读一次当前值） */
  private async setGuard(on: boolean): Promise<void> {
    this.guardOn = on;
    await AvatarService.setGuard(on);
    this.toast(on ? '已开启：清空和手动删除都保留昵称' : '已关闭：昵称可被清空或删除');
  }

  /** 记忆被别处改动时重查一次：对话里「忘掉第 N 条」删掉称呼记忆，这里也要跟着变 */
  private onMemoryChanged(): void {
    this.refreshNameMemoryState();
  }

  /** 查库判断昵称是否已写入：只要还有一条称呼记忆就算已写入 */
  private async refreshNameMemoryState(): Promise<void> {
    try {
      const all: MemoryItem[] = await this.memoryService.memory.listAll(1000);
      for (const m of all) {
        if (this.isNameMemory(m)) {
          this.namesInMemory = true;
          return;
        }
      }
      this.namesInMemory = false;
    } catch (e) {
      // 读库失败按未写入显示，写入/撤销按钮仍然可用
      this.namesInMemory = false;
    }
  }

  aboutToDisappear(): void {
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
      this.saveTimer = -1;
      AvatarService.setNames(this.myName, this.aiName);
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 1400 });
  }

  private async importAvatar(kind: 'mine' | 'ai'): Promise<void> {
    try {
      const path: string = await AvatarService.pick(kind);
      if (path.length === 0) {
        return; // 用户取消
      }
      // 先进入移动/缩放裁剪页，点「完成」才真正写入头像配置
      this.cropKind = kind;
      this.cropSrc = path;
    } catch (e) {
      this.toast('导入失败：' + (e as Error).message);
    }
  }

  private async resetAvatar(kind: 'mine' | 'ai'): Promise<void> {
    await AvatarService.reset(kind);
    if (kind === 'mine') {
      this.mine = '';
    } else {
      this.ai = '';
    }
    this.toast('已恢复默认头像');
  }

  /**
   * 上传对话背景照片。
   * 走 AvatarService.importBg：单独解码、单独缩放、单独落盘成 bg.jpg，
   * 与「AI 头像」那条裁剪链路没有任何交集 —— 换背景只换背景。
   */
  private async importBg(): Promise<void> {
    try {
      const path: string = await AvatarService.importBg();
      if (path.length === 0) {
        return; // 用户取消
      }
      this.bg = path;
      this.toast('已换成这张背景');
    } catch (e) {
      this.toast('导入失败：' + (e as Error).message);
    }
  }

  /** 恢复默认渐变（只清配置，沙箱里的旧图不删） */
  private async resetBg(): Promise<void> {
    await AvatarService.resetBg();
    this.bg = '';
    this.toast('已恢复默认背景');
  }

  private changeName(kind: 'mine' | 'ai', value: string): void {
    // 超长即时按字符截断（emoji 不会被切一半）；不在这里做「空的就回退默认」，
    // 否则用户清空输入框准备重输时，500ms 后又被填回默认昵称，光标也跟着乱跳。
    const clean: string = AvatarService.truncateChars(value, NAME_MAX);
    if (kind === 'mine') {
      this.myName = clean;
    } else {
      this.aiName = clean;
    }
    if (this.saveTimer >= 0) {
      clearTimeout(this.saveTimer);
    }
    this.saveTimer = setTimeout((): void => {
      this.saveTimer = -1;
      AvatarService.setNames(this.myName, this.aiName); // 空值在存储层回退为默认昵称
    }, 500);
  }

  /** AI 头像兜底首字 */
  private aiInitial(): string {
    return this.aiName.length > 0 ? this.aiName.substring(0, 1) : DEFAULT_AI_NAME;
  }

  /**
   * 昵称写入的那两条记忆的唯一识别条件。
   * 只认 source=manual + 主体「用户 / 助手」+ 谓语「称呼 / 自称」，
   * 这样撤销时绝不会碰到用户自己记的其它事。
   */
  private isNameMemory(m: MemoryItem): boolean {
    return MemoryService.isNameMemory(m);
  }

  /**
   * 把两个称呼写进记忆，让 AI 在对话里按昵称称呼双方。
   * 这类记忆也会出现在「AI 的记忆」列表里；要成组清掉就用下面的「撤销写入记忆」。
   */
  private async writeNamesToMemory(): Promise<void> {
    try {
      // 防抖可能还没触发，这里先落一次库，保证写的是输入框里当前的值
      await AvatarService.setNames(this.myName, this.aiName);
      const my: string = AvatarService.cachedNames.myName;
      const ai: string = AvatarService.cachedNames.aiName;
      const existing: MemoryItem[] = await this.memoryService.memory.listAll(1000);
      for (const m of existing) {
        if (this.isNameMemory(m) && m.id) {
          // 覆盖写入是内部替换：昵称记忆保护开着也允许（用户主动点的是「写入记忆」）
          await this.memoryService.deleteMemory(m.id, true);
        }
      }
      await this.memoryService.addManual('profile', '用户', '称呼', my,
        'AI 助手称呼我为「' + my + '」');
      await this.memoryService.addManual('profile', '助手', '自称', ai,
        '这个 AI 助手自称「' + ai + '」');
      this.namesInMemory = true;
      this.toast('已写入：AI 会按昵称称呼双方');
    } catch (e) {
      this.toast('写入失败：' + (e as Error).message);
    }
  }

  /** 撤销：只清昵称写入的那两条（以及旧版残留的同类条目），其它记忆一条不碰 */
  private async removeNamesFromMemory(): Promise<void> {
    if (this.guardOn) {
      // 保护已开：手动删除路径统一拦下，要删先关保护
      this.toast('昵称记忆保护已开启：先关闭保护再撤销');
      return;
    }
    try {
      const existing: MemoryItem[] = await this.memoryService.memory.listAll(1000);
      let removed: number = 0;
      for (const m of existing) {
        if (this.isNameMemory(m) && m.id) {
          await this.memoryService.deleteMemory(m.id);
          removed++;
        }
      }
      this.namesInMemory = false;
      this.toast(removed > 0 ? '已撤销，清掉 ' + removed + ' 条昵称记忆' : '没有找到昵称写入的记忆');
    } catch (e) {
      this.toast('撤销失败：' + (e as Error).message);
    }
  }

  build() {
    // 顶部对齐：Stack 默认居中会让白色卡片浮在页面中间，上下留白过大
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        Column({ space: 0 }) {
          AvatarSettingRow({
            path: this.mine, kind: 'mine', title: '我的头像', hint: '左侧消息旁',
            initial: '我',
            onImport: (kind: 'mine' | 'ai'): void => { this.importAvatar(kind); },
            onReset: (kind: 'mine' | 'ai'): void => { this.resetAvatar(kind); }
          })
          SettingsDivider()
          AvatarSettingRow({
            path: this.ai, kind: 'ai', title: 'AI 头像', hint: '左侧回复旁',
            initial: this.aiInitial(),
            onImport: (kind: 'mine' | 'ai'): void => { this.importAvatar(kind); },
            onReset: (kind: 'mine' | 'ai'): void => { this.resetAvatar(kind); }
          })

          SettingsDivider({ spacing: 4 })

          /**
           * 对话照片：只作用于「对话空态」中间那块展示区，和上面两个头像完全独立。
           *
           * 早一版借的是头像选图（importAvatar('ai')），于是换照片顺手改了 AI 头像，
           * 两个入口在用户眼里混成了一个。现在它是自己的照片、自己的入口、自己的文件；
           * 换了也不影响气泡里那个圆头像。
           *
           * 布局压成一整行：52×84 的竖预览 + 文字 + 两颗小按钮。
           * 之前是 104 高的预览加一整行按钮，宽度不够时按钮会顶出卡片外。
           */
          Row({ space: 12 }) {
            Stack() {
              if (this.bg.length > 0) {
                Image(AvatarService.displayUri(this.bg))
                  .width('100%').height('100%').objectFit(ImageFit.Contain)
              } else {
                LineIcon({ name: 'image', color: '#B3B3B3', iconSize: 18 })
              }
            }
            .width(52).height(84).borderRadius(9)
            .backgroundColor('#F4F6F5')
            .border({ width: 0.5, color: '#E6EAE7' })
            .flexShrink(0)
            .accessibilityLevel('no')

            Column({ space: 2 }) {
              Text('对话照片')
                .fontSize(uiFont(14)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont)
              Text(this.bg.length > 0 ? '小图原尺寸，大图铺满 · 不影响气泡头像' : '未设置 · 空态中间会留白')
                .fontSize(uiFont(10)).fontColor('#8C8C8C')
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })

              Row({ space: 6 }) {
                Text(this.bg.length > 0 ? '换一张' : '上传')
                  .fontSize(uiFont(12)).fontColor('#059669').fontFamily(this.interfaceFont)
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .backgroundColor('#ECFDF5').borderRadius(8)
                  .onClick((): void => { HapticService.tap(); this.importBg(); })
                if (this.bg.length > 0) {
                  Text('恢复')
                    .fontSize(uiFont(12)).fontColor('#8C8C8C')
                    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                    .backgroundColor('#F2F4F3').borderRadius(8)
                    .onClick((): void => { HapticService.tap(); this.resetBg(); })
                }
              }
              .margin({ top: 6 })
            }
            .layoutWeight(1).alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
          .alignItems(VerticalAlign.Center)

          /**
           * 点这张照片要不要全屏预览（默认关闭）。
           *
           * 为什么不默认开：空态整屏只有这张照片能点，铺上照片后点哪都跳全屏，
           * 想滚动或找输入框时极易误触。需要看大图的人在这里打开一次即可。
           * 放在照片正下方而不是「系统设置」里 —— 它管的就是上面这一张照片。
           */
          Row({ space: 12 }) {
            Column({ space: 3 }) {
              Text('点击照片全屏预览').fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont)
              Text(this.stagePreviewOn ? '已开：点对话照片可全屏看大图' : '已关：点对话照片不会跳全屏')
                .fontSize(uiFont(11)).fontColor('#9A9A9A')
            }
            .layoutWeight(1).alignItems(HorizontalAlign.Start)

            ChipsSwitchChip({
              on: this.stagePreviewOn,
              label: '点击照片全屏预览',
              onToggle: (v: boolean): void => { this.setStagePreview(v); }
            })
          }
          .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
          .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        // 最后一行（全屏开关）自带 10 的底距，卡片这里不再叠加，否则和下一张卡的间距会松掉
        .padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        /**
         * 昵称卡：和上面的头像卡分开。
         *
         * 一张卡里原来塞了七件事（两个头像、对话照片、全屏开关、两个昵称、写入/撤销记忆），
         * 一眼看不出分段；头像和昵称本来就是两件事 —— 前者决定「长什么样」，
         * 后者决定「它怎么叫你我、要不要进记忆」。拆成两张卡，靠 12 的间距和圆角自然分界。
         */
        Column({ space: 0 }) {
          Row({ space: 8 }) {
            Column().width(3).height(15).backgroundColor('#10B981').borderRadius(2)
            Text('昵称').fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont)
            // 状态紧跟在「昵称」后面：写入 / 撤销 / 命令删掉都会联动刷新
            if (this.namesInMemory) {
              Text('已写入记忆')
                .fontSize(uiFont(10)).fontColor('#059669').fontFamily(this.interfaceFont)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor('#ECFDF5').borderRadius(8)
            } else {
              Text('未写入记忆')
                .fontSize(uiFont(10)).fontColor('#8C8C8C')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor('#F2F4F3').borderRadius(8)
            }
          }
          .width('100%').padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: 4 })
          .alignItems(VerticalAlign.Center)

          NicknameRow({
            label: '我的昵称', hint: 'AI 怎么称呼你', value: this.myName, placeholder: DEFAULT_MY_NAME,
            count: AvatarService.charCount(this.myName),
            onChanged: (v: string): void => { this.changeName('mine', v); }
          })
          SettingsDivider()
          NicknameRow({
            label: 'AI 昵称', hint: '它怎么自称', value: this.aiName, placeholder: DEFAULT_AI_NAME,
            count: AvatarService.charCount(this.aiName),
            onChanged: (v: string): void => { this.changeName('ai', v); }
          })

          SettingsDivider({ spacing: 4 })

          /**
           * 昵称记忆也会出现在「AI 的记忆」列表里，这里额外给一组写入 / 撤销，方便成对管理。
           *
           * 这两个是**按钮**，不是列表项：早先写成「左文字 + 右灰注释、点整行」，
           * 夹在上面的昵称输入行中间，看不出哪个能点、哪个只是说明。
           * 现在收成一颗浅绿（写入）、一颗浅红（撤销）的胶囊按钮，宽度平分、高 42，
           * 与「对话照片」那组小按钮同一套视觉；说明文字挪到按钮下方一行。
           */
          Row({ space: 12 }) {
            Column() {
              SettingButton({
                label: '写入记忆', tone: 'primary', active: true,
                onTap: (): void => { this.writeNamesToMemory(); }
              })
            }
            .layoutWeight(1)

            Column() {
              // 没写入过就没有可撤销的；保护开着时也置灰（手动删除被保护拦住）
              SettingButton({
                label: '撤销写入记忆', tone: 'danger', active: this.namesInMemory && !this.guardOn,
                onTap: (): void => { this.removeNamesFromMemory(); }
              })
            }
            .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: 6 })

          Text(this.guardOn
            ? '昵称记忆保护已开启：先关闭保护，才能撤销或删除这两条'
            : (this.namesInMemory
              ? '已写入：AI 会按昵称称呼双方，撤销只清这两条'
              : '写入后 AI 按昵称称呼双方；没写入过时撤销不可用'))
            .fontSize(uiFont(10)).fontColor('#8C8C8C').maxLines(2)
            .width('100%').padding({ left: 20, right: 20, bottom: SETTING_ROW_PAD_V })
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .margin({ top: SETTING_CARD_GAP })
        .padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        /**
         * 昵称记忆保护：开启后「清空全部记忆」和手动删除都不会动昵称，要删先关保护。
         *
         * 为什么单独给一个开关：昵称是驱动 system prompt 人称的那两条记忆
         * （「你自称 X / 称呼用户为 Y」），清空全部之后 AI 会退回叫「你」和「记忆伙伴」，
         * 用户得重新去角色设置里写一遍。默认关闭 —— 保护是一条策略，不是默认行为。
         *
         * 为什么单独一张卡、并且写死行高：它原来跟在上面的昵称卡末尾，结果卡片底边
         * 只算到上一行，这一行被画到白底外面（开关压着底部导航，说明文字落在灰底上）。
         * 拆成独立卡 + 显式 height，卡片高度就等于这一行本身，不再依赖最后一行的高度回收。
         */
        Column() {
          Row({ space: 12 }) {
            Column({ space: 3 }) {
              Text('昵称记忆保护').fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont)
              Text(this.guardOn ? '已开：清空和手动删除都保留昵称' : '关闭：清空全部记忆会连昵称一起删')
                .fontSize(uiFont(11)).fontColor('#9A9A9A').maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1).alignItems(HorizontalAlign.Start)

            ChipsSwitchChip({
              on: this.guardOn,
              label: '昵称记忆保护',
              onToggle: (v: boolean): void => { this.setGuard(v); }
            })
          }
          .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
          .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .margin({ top: SETTING_CARD_GAP })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
      }
      .width('100%')
      /**
       * 这里原来挂的是 `.constraintSize({ minHeight: '100%' })`，想「至少撑满一屏」。
       *
       * 但在 Scroll 里百分比是相对**视口**解析的：Stack 的高度被钉成视口高，
       * Scroll 拿到的内容高就等于视口高 → 认为一屏装得下、滚不动；
       * 而真实内容更高，多出来的部分（昵称记忆保护那张卡）就永远停在折叠线以下，
       * 正好压在底部导航上。1.17 修：不设最小高度，让 Stack 由内容撑开，
       * Scroll 才能滚到底（父容器已留 104 的底部留白避开悬浮导航）。
       */
      .alignItems(HorizontalAlign.Start)

      // 移动/缩放裁剪页整页覆盖；取消不改动头像，完成才落库
      if (this.cropSrc.length > 0) {
        AvatarCropView({
          src: this.cropSrc,
          kind: this.cropKind,
          onDone: (path: string): void => {
            if (this.cropKind === 'mine') {
              this.mine = path;
            } else {
              this.ai = path;
            }
            this.cropSrc = '';
            this.toast('头像已更新');
          },
          onCancel: (): void => {
            this.cropSrc = '';
          }
        })
        .width('100%').height('100%')
      }
    }
    // 根 Stack 只给宽度：原来还挂了 height('100%')，同样会把自己钉成视口高，
    // 让外层 Scroll 以为内容只有一屏 —— 高度交给内容撑开（裁剪页那层仍是 100%，跟着内容走）。
    .width('100%')
  }
}
