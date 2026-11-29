import { AvatarService, AvatarConfig, NAME_MAX, DEFAULT_MY_NAME, DEFAULT_AI_NAME } from '../service/AvatarService';
import { AvatarCropView } from './AvatarCropView';
import { LineIcon } from './LineIcon';
import { uiFont } from '../service/AppearanceService';
import { MemoryService } from '../service/MemoryService';
import { MemoryItem } from '../model/MemoryModel';

/**
 * 头像设置页的一行。必须用独立 @Component + @Prop 接收 path：
 * @Builder 按值传参时，父组件 @State 变化不会可靠重绘该行（实测导入成功后仍显示默认占位）。
 */
@Component
struct AvatarSettingRow {
  @Prop path: string = '';
  @Prop kind: 'mine' | 'ai' = 'mine';
  @Prop title: string = '';
  @Prop hint: string = '';
  @Prop initial: string = 'AI';
  onImport: (kind: 'mine' | 'ai') => void = (): void => {};
  onReset: (kind: 'mine' | 'ai') => void = (): void => {};

  build() {
    Row({ space: 16 }) {
      Stack() {
        if (this.path.length > 0) {
          Image(AvatarService.displayUri(this.path))
            .width(48).height(48).borderRadius(24)
            .objectFit(ImageFit.Cover)
        } else if (this.kind === 'mine') {
          LineIcon({ name: 'person', color: '#059669', iconSize: 24, filled: true })
        } else {
          Text(this.initial).fontSize(uiFont(15)).fontWeight(FontWeight.Bold)
            .fontColor('#059669').maxLines(1)
        }
      }
      .width(48).height(48).borderRadius(24)
      .backgroundColor('#ECFDF5')
      .flexShrink(0)
      .onClick((): void => { this.onImport(this.kind); })

      Column({ space: 4 }) {
        Text(this.title).fontSize(uiFont(15)).fontColor('#232323').lineHeight(uiFont(21))
        Text(this.hint + (this.path.length > 0 ? ' · 本地图片' : ' · 默认'))
          .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(16))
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
          .onClick((): void => { this.onReset(this.kind); })
        }
        Row() {
          Text(this.path.length > 0 ? '更换' : '导入').fontSize(uiFont(13)).fontColor('#059669')
        }
        .height(44).constraintSize({ minWidth: 40 })
        .justifyContent(FlexAlign.Center)
        .onClick((): void => { this.onImport(this.kind); })
      }
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)
    }
    .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
  }
}

/** 昵称输入行：允许任意符号与 emoji，右侧显示已用字符数 */
@Component
struct NicknameRow {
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
        Text(this.label).fontSize(uiFont(14)).fontColor('#232323').maxLines(1)
        Text(this.hint).fontSize(uiFont(10)).fontColor('#B3B3B3').maxLines(1)
      }
      .constraintSize({ minWidth: 88 }).alignItems(HorizontalAlign.Start).flexShrink(0)

      TextInput({ text: this.value, placeholder: this.placeholder })
        .layoutWeight(1).height(40).fontSize(uiFont(14)).fontColor('#232323')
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
    .width('100%').padding({ left: 16, right: 16, top: 8, bottom: 8 })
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
  @State mine: string = '';
  @State ai: string = '';
  @State myName: string = DEFAULT_MY_NAME;
  @State aiName: string = DEFAULT_AI_NAME;
  @State cropSrc: string = '';
  @State cropKind: 'mine' | 'ai' = 'mine';
  /** 昵称输入防抖：连续输入时只在停手后写一次 */
  private saveTimer: number = -1;
  private memoryService: MemoryService = new MemoryService();

  aboutToAppear(): void {
    AvatarService.get().then((c: AvatarConfig): void => {
      this.mine = c.mine;
      this.ai = c.ai;
      this.myName = c.myName;
      this.aiName = c.aiName;
    });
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
   * 把两个称呼写进「我的记忆」。
   * 语义：我的昵称 = AI 怎么称呼我；AI 昵称 = 它怎么自称。
   * 先清掉上一版的称呼记忆（只清 source=manual 且 subject 是「用户 / 助手」的），
   * 否则改一次昵称就多两条，越攒越乱。
   */
  private async writeNamesToMemory(): Promise<void> {
    try {
      // 防抖可能还没触发，这里先落一次库，保证写的是输入框里当前的值
      await AvatarService.setNames(this.myName, this.aiName);
      const my: string = AvatarService.cachedNames.myName;
      const ai: string = AvatarService.cachedNames.aiName;
      const existing: MemoryItem[] = await this.memoryService.memory.listAll(1000);
      for (const m of existing) {
        const isNameMemory: boolean = m.source === 'manual' &&
          (m.predicate === '称呼' || m.predicate === '自称') &&
          (m.subject === '用户' || m.subject === '助手');
        if (isNameMemory && m.id) {
          await this.memoryService.deleteMemory(m.id);
        }
      }
      await this.memoryService.addManual('profile', '用户', '称呼', my,
        'AI 助手称呼我为「' + my + '」');
      await this.memoryService.addManual('profile', '助手', '自称', ai,
        '这个 AI 助手自称「' + ai + '」');
      this.toast('已写入「我的记忆」');
    } catch (e) {
      this.toast('写入失败：' + (e as Error).message);
    }
  }

  build() {
    // 顶部对齐：Stack 默认居中会让白色卡片浮在页面中间，上下留白过大
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        Column({ space: 0 }) {
          AvatarSettingRow({
            path: this.mine, kind: 'mine', title: '我的头像', hint: '右侧消息旁',
            initial: '我',
            onImport: (kind: 'mine' | 'ai'): void => { this.importAvatar(kind); },
            onReset: (kind: 'mine' | 'ai'): void => { this.resetAvatar(kind); }
          })
          Divider().color('#F2F2F2').strokeWidth(0.5).margin({ left: 16, right: 16 })
          AvatarSettingRow({
            path: this.ai, kind: 'ai', title: 'AI 头像', hint: '左侧回复旁',
            initial: this.aiInitial(),
            onImport: (kind: 'mine' | 'ai'): void => { this.importAvatar(kind); },
            onReset: (kind: 'mine' | 'ai'): void => { this.resetAvatar(kind); }
          })

          Divider().color('#F0F2F1').strokeWidth(0.5).margin({ left: 16, right: 16, top: 8, bottom: 6 })

          Row({ space: 8 }) {
            Column().width(3).height(15).backgroundColor('#10B981').borderRadius(2)
            Text('昵称').fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323')
          }
          .width('100%').padding({ left: 16, right: 16, top: 2, bottom: 4 })
          .alignItems(VerticalAlign.Center)

          NicknameRow({
            label: '我的昵称', hint: 'AI 怎么称呼你', value: this.myName, placeholder: DEFAULT_MY_NAME,
            count: AvatarService.charCount(this.myName),
            onChanged: (v: string): void => { this.changeName('mine', v); }
          })
          Divider().color('#F2F2F2').strokeWidth(0.5).margin({ left: 16, right: 16 })
          NicknameRow({
            label: 'AI 昵称', hint: '它怎么自称', value: this.aiName, placeholder: DEFAULT_AI_NAME,
            count: AvatarService.charCount(this.aiName),
            onChanged: (v: string): void => { this.changeName('ai', v); }
          })

          Divider().color('#F0F2F1').strokeWidth(0.5).margin({ left: 16, right: 16, top: 6, bottom: 2 })

          // 写入记忆：让这两个称呼进「我的记忆」，用户自己看得见、改得动，也会随快照备份
          Row({ space: 8 }) {
            Text('写入记忆').fontSize(uiFont(13)).fontColor('#059669').fontWeight(FontWeight.Medium)
            Blank()
            Text('存进「我的记忆」').fontSize(uiFont(11)).fontColor('#8C8C8C')
          }
          .width('100%').height(48).padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)
          .onClick((): void => { this.writeNamesToMemory(); })
        }
        .width('100%')
        .padding({ top: 4, bottom: 6 })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        // 页脚与卡片左边缘对齐（不再额外 padding-left），行高 1.5
        Text('「我的昵称」是 AI 对你的称呼，「AI 昵称」是它对自己的称呼：前者用于对话里怎么叫你，' +
          '后者是对话标题栏与它自称的名字。两个称呼改完立刻对下一句对话生效；' +
          '点「写入记忆」会另存进「我的记忆」，方便你查看、修改或删除，也会随快照一起备份。\n' +
          '头像从本机图片导入，可拖动和缩放后裁剪；昵称最多 ' + NAME_MAX +
          ' 个字符，支持 emoji 与所有符号。以上内容仅保存在此设备。')
          .fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(18))
          .width('100%').padding({ top: 12 })
      }
      .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 16 })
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
    .width('100%').height('100%')
  }
}
