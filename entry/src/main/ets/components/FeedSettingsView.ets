import { FeedCandidate, FeedItem, FeedRunResult, FeedSource, InterestItem } from '../model/FeedModel';
import { FeedService } from '../service/FeedService';
import { LinkService } from '../service/LinkService';
import { HapticService } from '../service/HapticService';
import { TtsService } from '../service/TtsService';
import { uiFont } from '../service/AppearanceService';
import { AppDialog } from './AppDialog';
import { LineIcon } from './LineIcon';
import {
  SettingButton, SettingFoldHeader, SettingsDivider,
  SETTING_CARD_PAD_V, SETTING_ROW_PAD_V, SETTING_ROW_MIN_H
} from './SettingsKit';

/**
 * 「AI 的视野」（原「AI 看到了什么」，2026-12-13 二次重做）。
 *
 * 这个页面的形态是刻意的：
 *  - 没有未读数、没有红点、没有下拉刷新、没有时间线；
 *  - 上半屏是**配置**（兴趣范围、订阅源、让 AI 找源），下半屏是**结论**（AI 挑出来的几条）；
 *  - 永远不出现文章列表。用户要看原文只能点卡片里的「读原文」，看完就回来。
 *
 * 因为一旦出现「一屏 20 条标题」，它立刻变回一个信息流 App ——
 * 而用户要的是「AI 帮我读完了，告诉我哪几条值得看」。
 *
 * 1.24 新增「个人兴趣」：用户自己写范围（如「AI」「财经资讯」），
 * AI 只在这个范围里挑 —— 只靠记忆画像挑，用户说不清它为什么挑这些。
 */
@Component
export struct FeedSettingsView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @State sources: FeedSource[] = [];
  @State cards: FeedItem[] = [];
  @State candidates: FeedCandidate[] = [];
  @State interests: InterestItem[] = [];
  /** 一句话订阅规则（1.34）：整行展示，和短关注词分开 */
  @State rules: InterestItem[] = [];
  @State interestInput: string = '';
  @State topic: string = '';
  /** 正在进行的动作：'' / 'generate' / 'run'，用来禁按钮和显示文案 */
  @State busy: string = '';
  @State hint: string = '';
  @State loaded: boolean = false;
  /** 结论先给 4 条，别一次铺 20 张卡 */
  @State cardLimit: number = 4;
  /** 已经存过便签的原文链接（卡片按钮显示「已存便签」） */
  @State savedLinks: string[] = [];
  /** 正在存的那条链接，防连点重复建便签 */
  @State savingLink: string = '';
  /** 是否正在朗读结论（1.35：把当前展示的几张卡念出来） */
  @State speaking: boolean = false;
  /** 「让 AI 找源」折叠：只有它还用折叠，其余配置都进了子页 */
  @State openAi: boolean = false;
  /** 打开子页「RSS 订阅源管理」——父页负责换面板与标题 */
  onOpenManage: () => void = (): void => {};

  private tts: TtsService = new TtsService();

  aboutToAppear(): void {
    // 朗读结束（引擎播完 / 出错 / 被停）统一由 onState('') 回收按钮状态
    this.tts.onState = (state: string): void => {
      if (state.length === 0 && this.speaking) {
        this.speaking = false;
      }
    };
    this.tts.onNotice = (text: string): void => {
      if (text.length > 0) {
        this.toast(text);
      }
    };
    this.load();
  }

  aboutToDisappear(): void {
    if (this.speaking) {
      this.tts.stop();
      this.speaking = false;
    }
  }

  /**
   * 朗读当前展示的结论（1.35 最简版「播客化」）：
   * 按屏幕顺序把每张卡的 gist + why 连成一段交给 TtsService，
   * 引擎自己负责分段/云端合成/降级系统音色；再点一次停。
   */
  private async toggleRead(): Promise<void> {
    if (this.speaking) {
      this.tts.stop();
      this.speaking = false;
      return;
    }
    const shown: FeedItem[] = this.cards.slice(0, this.cardLimit);
    const parts: string[] = [];
    for (const it of shown) {
      parts.push(it.gist.length > 0 ? it.gist : it.title);
      if (it.why.length > 0) {
        parts.push(it.why);
      }
    }
    if (parts.length === 0) {
      this.toast('还没有可听的结论');
      return;
    }
    HapticService.tap();
    this.speaking = true;
    try {
      await this.tts.speak(parts.join('。'));
    } catch (e) {
      this.speaking = false;
      this.toast('朗读失败：' + (e as Error).message);
    }
  }

  private async load(): Promise<void> {
    try {
      this.sources = await FeedService.listSources();
      this.cards = await FeedService.listCards(20);
      await this.reloadInterests();
      this.savedLinks = await FeedService.savedCardLinks(this.cards);
    } catch (e) {
      this.hint = '读取失败：' + (e as Error).message;
    }
    this.loaded = true;
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1800 });
  }

  /** 加一条兴趣：只用一句话，不弹窗 —— 这个动作会被反复做，弹窗太打断 */
  private async addInterest(): Promise<void> {
    const text: string = this.interestInput.trim();
    if (text.length === 0) {
      return;
    }
    try {
      const ok: boolean = await FeedService.addInterest(text);
      if (!ok) {
        this.toast('「' + text + '」已经在列表里了');
        return;
      }
      this.interestInput = '';
      HapticService.tap();
      await this.reloadInterests();
    } catch (e) {
      this.toast((e as Error).message);
    }
  }

  private async dropInterest(it: InterestItem): Promise<void> {
    if (it.id === undefined) {
      return;
    }
    HapticService.tap();
    try {
      await FeedService.removeInterest(it.id);
      await this.reloadInterests();
    } catch (e) {
      this.toast('删除失败：' + (e as Error).message);
    }
  }

  /** 关注词和规则都是 feed_interests，只是 kind 不同；分开放好分别渲染 */
  private async reloadInterests(): Promise<void> {
    const all: InterestItem[] = await FeedService.listInterests();
    const tags: InterestItem[] = [];
    const rules: InterestItem[] = [];
    for (const it of all) {
      if (it.kind === 'rule') {
        rules.push(it);
      } else {
        tags.push(it);
      }
    }
    this.interests = tags;
    this.rules = rules;
  }

  private sourceTitle(feedId: number): string {
    for (const s of this.sources) {
      if (s.id === feedId) {
        return s.title;
      }
    }
    return '未知来源';
  }

  private dayLabel(ts: number): string {
    if (ts <= 0) {
      return '时间不详';
    }
    const d: Date = new Date(ts);
    const now: Date = new Date();
    const sameDay: boolean = d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth() &&
      d.getDate() === now.getDate();
    if (sameDay) {
      return '今天 ' + (d.getHours() < 10 ? '0' : '') + String(d.getHours()) + ':' +
        (d.getMinutes() < 10 ? '0' : '') + String(d.getMinutes());
    }
    return String(d.getMonth() + 1) + '月' + String(d.getDate()) + '日';
  }

  private async generate(): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    const t: string = this.topic.trim();
    if (t.length === 0) {
      this.toast('先写一句你关心什么');
      return;
    }
    this.busy = 'generate';
    this.candidates = [];
    this.hint = '正在找源，并逐个实测能不能抓到…';
    try {
      const list: FeedCandidate[] = await FeedService.suggestSources(t);
      this.candidates = list;
      let alive: number = 0;
      for (const c of list) {
        if (c.ok) {
          alive++;
        }
      }
      this.hint = '找到 ' + String(alive) + ' 个可用源（其余地址打不开，已标出）';
    } catch (e) {
      this.hint = '没找到：' + (e as Error).message;
    }
    this.busy = '';
  }

  private async adopt(c: FeedCandidate): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    this.busy = 'add';
    try {
      await FeedService.addSource(c.url);
      HapticService.confirm();
      const rest: FeedCandidate[] = [];
      for (const one of this.candidates) {
        if (one.url !== c.url) {
          rest.push(one);
        }
      }
      this.candidates = rest;
      await this.load();
      this.hint = '已加入，可以点「立即获取并总结」了';
    } catch (e) {
      this.hint = '没加上：' + (e as Error).message;
    }
    this.busy = '';
  }

  private async runOnce(): Promise<void> {
    if (this.busy.length > 0) {
      return;
    }
    if (this.sources.length === 0) {
      this.toast('先加一个源');
      return;
    }
    this.busy = 'run';
    this.hint = '正在抓取、读正文、再让 AI 过一遍，二十到四十秒…';
    try {
      const r: FeedRunResult = await FeedService.runOnce();
      if (!r.ok) {
        this.hint = r.error.length > 0 ? r.error : '这一轮没跑成';
      } else {
        // 把漏斗的每一层都摊开：0 条时要能看出是「没抓到」「AI 没给分」还是「都低于门槛」
        let h: string = '';
        if (r.fetched === 0 && r.considered > 0) {
          // 加源时已经把这批收进库了，这一轮没新条目是正常的，别让用户以为没干活
          h = '这批源没有新条目，把攒下的 ' + String(r.considered) + ' 条读了一遍';
        } else {
          h = '抓到 ' + String(r.fetched) + ' 条新内容，送去精读 ' + String(r.considered) + ' 条';
        }
        if (r.articles > 0 || r.longFeeds > 0) {
          const missing: number = Math.max(0, r.considered - r.articles - r.longFeeds);
          h += '（正文 ' + String(r.articles) + ' 篇';
          if (r.longFeeds > 0) {
            h += '、全文源 ' + String(r.longFeeds) + ' 篇';
          }
          if (missing > 0) {
            h += '、抓不到 ' + String(missing) + ' 篇';
          }
          h += '）';
        }
        if (r.picked > 0) {
          h += '，AI 给分 ' + String(r.picked) + ' 条';
        }
        if (r.merged > 0) {
          h += '，同题并掉 ' + String(r.merged) + ' 条';
        }
        if (r.dropped > 0) {
          h += '，同源过多压掉 ' + String(r.dropped) + ' 条';
        }
        if (r.skipped > 0) {
          h += '（' + String(r.skipped) + ' 个源连续失败，这轮跳过）';
        }
        h += '，成卡 ' + String(r.kept) + ' 条';
        this.hint = h;
      }
      await this.load();
    } catch (e) {
      this.hint = '读失败：' + (e as Error).message;
    }
    this.busy = '';
  }

  private openCard(it: FeedItem): void {
    if (it.link.length === 0) {
      this.toast('这条没有原文地址，不能跳转');
      return;
    }
    HapticService.tap();
    LinkService.open(it.link);
    if (it.id !== undefined) {
      FeedService.markRead(it.id);
    }
  }

  /** 一键存便签：标题=AI 摘要，正文带 why、来源与原文链接，标签沿用 AI 给的 */
  private async saveCardNote(it: FeedItem): Promise<void> {
    if (this.savedLinks.indexOf(it.link) >= 0) {
      this.toast('已经存过便签了');
      return;
    }
    if (this.savingLink.length > 0) {
      return;
    }
    if (it.link.length === 0) {
      this.toast('这条没有原文地址，存不成便签');
      return;
    }
    this.savingLink = it.link;
    try {
      const created: boolean = await FeedService.saveCardNote(it,
        this.sourceTitle(it.feedId), this.dayLabel(it.publishedAt));
      if (this.savedLinks.indexOf(it.link) < 0) {
        this.savedLinks = this.savedLinks.concat([it.link]);
      }
      if (created) {
        HapticService.confirm();
        this.toast('已存为便签，可在便签里查看');
      } else {
        HapticService.tap();
        this.toast('已经存过便签了');
      }
    } catch (e) {
      this.toast('存便签失败：' + (e as Error).message);
    }
    this.savingLink = '';
  }

  /** 删一条：软删（status='low'）—— 库里留着 guid，下一轮按 guid 去重不会再推回来 */
  private async discard(it: FeedItem): Promise<void> {
    if (it.id === undefined) {
      return;
    }
    try {
      await FeedService.discardCard(it.id);
      HapticService.tap();
      await this.load();
      this.toast('已删掉这条');
    } catch (e) {
      this.toast('删除失败：' + (e as Error).message);
    }
  }

  private clearDialog: CustomDialogController = new CustomDialogController({
    builder: AppDialog({
      title: '清空 AI 精选',
      message: '只清空这个列表，被清掉的内容不会再被推回来。订阅源和 AI 的记忆都不受影响，确认清空吗？',
      confirmText: '确认清空',
      danger: true,
      onConfirm: (): void => { this.clearAll(); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: 'rgba(0, 0, 0, 0.4)'
  });

  private async clearAll(): Promise<void> {
    try {
      const n: number = await FeedService.clearCards();
      await this.load();
      this.cardLimit = 4;
      this.toast('已清空 ' + String(n) + ' 条');
    } catch (e) {
      this.toast('清空失败：' + (e as Error).message);
    }
  }

  @Builder
  candidateRow(c: FeedCandidate) {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Text(c.title).fontSize(uiFont(14)).fontColor(c.ok ? '#232323' : '#8C8C8C')
          .fontFamily(this.interfaceFont).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(c.ok ? c.note : '打不开：' + c.err).fontSize(uiFont(11))
          .fontColor(c.ok ? '#9A9A9A' : '#C0584A')
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      if (c.ok) {
        Text('加入').fontSize(uiFont(12)).fontColor('#059669').fontFamily(this.interfaceFont)
          .fontWeight(FontWeight.Medium)
          .height(32).padding({ left: 12, right: 12 })
          .backgroundColor('#ECFDF5').borderRadius(10)
          .onClick((): void => { this.adopt(c); })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(c.title + (c.ok ? '，可加入' : '，打不开'))
  }

  /** 一条一句话规则：整行展示（句子当芯片太长），右侧 × 删掉 */
  @Builder
  ruleRow(it: InterestItem) {
    Row({ space: 8 }) {
      Text('规则')
        .fontSize(uiFont(10)).fontColor('#059669')
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        .backgroundColor('#ECFDF5').borderRadius(6).flexShrink(0)
      Text(it.text)
        .fontSize(uiFont(12)).fontColor('#2E5F43').fontFamily(this.interfaceFont)
        .lineHeight(uiFont(18)).layoutWeight(1)
      Text('×').fontSize(uiFont(14)).fontColor('#8C8C8C')
        .padding({ left: 6, right: 2, top: 2, bottom: 2 }).flexShrink(0)
        .onClick((): void => { this.dropInterest(it); })
    }
    .width('100%').alignItems(VerticalAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText('订阅规则：' + it.text + '，点×删除')
  }

  /** 一条兴趣：点了 × 就删掉（它是标签，不是设置项，所以不做二次确认） */
  @Builder
  interestChip(it: InterestItem) {
    Row({ space: 6 }) {
      Text(it.text).fontSize(uiFont(12)).fontColor('#2E5F43').fontFamily(this.interfaceFont)
        .maxLines(1)
      Text('×').fontSize(uiFont(14)).fontColor('#8C8C8C')
        .padding({ left: 2, right: 2 })
        .onClick((): void => { this.dropInterest(it); })
    }
    .padding({ left: 10, right: 8, top: 6, bottom: 6 })
    .backgroundColor('#ECFDF5').borderRadius(10)
    .margin({ right: 8, bottom: 8 })
    .accessibilityGroup(true)
    .accessibilityText(it.text + '，点×删除')
  }

  /** 一张结论卡：结论 → 为什么和你有关 → 出处。三层都可追溯，这是防幻觉的底线 */
  @Builder
  cardView(it: FeedItem) {
    Column({ space: 8 }) {
      Text(it.gist.length > 0 ? it.gist : it.title)
        .fontSize(uiFont(15)).fontColor('#232323').fontFamily(this.interfaceFont)
        .lineHeight(uiFont(22)).width('100%')

      if (it.why.length > 0) {
        Row({ space: 0 }) {
          Text(it.why).fontSize(uiFont(12)).fontColor('#059669').fontFamily(this.interfaceFont)
            .lineHeight(uiFont(18))
        }
        .width('100%').padding({ left: 8 })
        .border({ width: { left: 2 }, color: { left: '#A7E3C9' } })
      }

      Row({ space: 10 }) {
        Text(this.sourceTitle(it.feedId) + ' · ' + this.dayLabel(it.publishedAt))
          .fontSize(uiFont(11)).fontColor('#B3B3B3').maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        // 单条删除在「读原文」左边、字色更淡：两个都是动作，但读原文是主路径
        Text('删除').fontSize(uiFont(11)).fontColor('#C9C9C9').flexShrink(0)
          .padding({ left: 8, right: 6, top: 6, bottom: 6 })
          .onClick((): void => { this.discard(it); })
        // 一键沉淀：存成便签（1.33）。已存过就只留浅色状态字，再点只提示不重复建
        Text(this.savedLinks.indexOf(it.link) >= 0 ? '已存便签' : '存便签')
          .fontSize(uiFont(11))
          .fontColor(this.savedLinks.indexOf(it.link) >= 0 ? '#B3B3B3' : '#059669')
          .flexShrink(0)
          .padding({ left: 6, right: 6, top: 6, bottom: 6 })
          .onClick((): void => { this.saveCardNote(it); })
        Text('读原文 ›').fontSize(uiFont(11)).fontColor('#8C8C8C').flexShrink(0)
      }
      .width('100%').alignItems(VerticalAlign.Center)
    }
    .width('100%').padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor('#FFFFFF').borderRadius(16)
    .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
    .accessibilityGroup(true)
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText((it.gist.length > 0 ? it.gist : it.title) + (it.why.length > 0 ? '，' + it.why : ''))
    .onClick((): void => { this.openCard(it); })
  }

  build() {
    Column({ space: 12 }) {
      // ① 个人兴趣：AI 按这个范围挑（1.24 用户要求）
      Column({ space: 0 }) {
        Row({ space: 12 }) {
          Row() {
            LineIcon({ name: 'tune', color: '#059669', iconSize: 19, filled: false })
          }
          .width(36).height(36).borderRadius(11).justifyContent(FlexAlign.Center)
          .backgroundColor('#ECFDF5').flexShrink(0)
          .accessibilityLevel('no')

          Column({ space: 3 }) {
            Text('个人兴趣')
              .fontSize(uiFont(15)).fontWeight(FontWeight.Medium).lineHeight(uiFont(21))
              .fontColor('#232323').fontFamily(this.interfaceFont).maxLines(1)
            Text('只挑你感兴趣的内容')
              .fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(18))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1).alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V + 2, bottom: 6 })
        .alignItems(VerticalAlign.Center)

        // 芯片区固定预留一行高度：没有芯片时也占着，加进去时是「长出来」而不是把输入框往下顶
        Flex({ wrap: FlexWrap.Wrap }) {
          if (this.interests.length === 0 && this.rules.length === 0) {
            // 空状态提示（1.39）：放在预留的那一行里，加第一个词时原地换成芯片，不顶输入框
            Text('先添加兴趣/订阅源，效果更好')
              .fontSize(uiFont(12)).fontColor('#B3B3B3').lineHeight(uiFont(18)).height(38)
              .padding({ top: 10 })
          } else {
            ForEach(this.interests, (it: InterestItem) => {
              this.interestChip(it)
            }, (it: InterestItem) => String(it.id) + '_' + it.text)
          }
        }
        .width('100%').constraintSize({ minHeight: 40 })
        .padding({ left: 16, right: 16, top: 2 })

        Row({ space: 8 }) {
          TextInput({ text: $$this.interestInput, placeholder: '输入关键词，或直接写一句话要求' })
            .layoutWeight(1).height(38).fontSize(uiFont(13))
            .fontFamily(this.interfaceFont).fontColor('#232323')
            .backgroundColor('#F7F9F8').borderRadius(10)
            .padding({ left: 12, right: 12 })
            .maxLength(120)
            .onSubmit((): void => { this.addInterest(); })
          Text('添加')
            .fontSize(uiFont(13)).fontColor('#059669').fontFamily(this.interfaceFont)
            .fontWeight(FontWeight.Medium)
            .height(38).padding({ left: 14, right: 14 })
            .backgroundColor('#ECFDF5').borderRadius(10)
            .onClick((): void => { this.addInterest(); })
        }
        .width('100%').padding({ left: 16, right: 16, top: 0, bottom: this.rules.length > 0 ? 8 : 14 })
        .alignItems(VerticalAlign.Center)

        // 一句话订阅规则（1.34）：放在输入框下面，添加时只把卡片撑高、不顶输入框
        if (this.rules.length > 0) {
          Column({ space: 6 }) {
            ForEach(this.rules, (it: InterestItem) => {
              this.ruleRow(it)
            }, (it: InterestItem) => String(it.id) + '_' + it.text)
          }
          .width('100%').padding({ left: 16, right: 16, bottom: 14 })
        }
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // ② 订阅源管理入口（订阅 / 删除 / 按文件夹挑源，全在这一页里）
      Column({ space: 0 }) {
        Row({ space: 12 }) {
          Row() {
            LineIcon({ name: 'folder', color: '#059669', iconSize: 19, filled: false })
          }
          .width(36).height(36).borderRadius(11).justifyContent(FlexAlign.Center)
          .backgroundColor('#ECFDF5').flexShrink(0)
          .accessibilityLevel('no')

          Column({ space: 3 }) {
            Row({ space: 6 }) {
              Text('我的订阅源')
                .fontSize(uiFont(15)).fontWeight(FontWeight.Medium).lineHeight(uiFont(21))
                .fontColor('#232323').fontFamily(this.interfaceFont).maxLines(1)
              Text(this.sources.length > 0 ? String(this.sources.length) + ' 个' : '暂无')
                .fontSize(uiFont(10)).fontColor('#8C8C8C')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor('#F2F4F3').borderRadius(6).flexShrink(0)
            }
            .alignItems(VerticalAlign.Center)
            Text('管理订阅源，支持分类筛选')
              .fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(18))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1).alignItems(HorizontalAlign.Start)

          Text('›').fontSize(uiFont(20)).fontColor('#C9C9C9').flexShrink(0)
        }
        .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
        .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
        .alignItems(VerticalAlign.Center)
        .accessibilityGroup(true)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('我的订阅源，共 ' + String(this.sources.length) + ' 个源')
        .onClick((): void => {
          HapticService.tap();
          this.onOpenManage();
        })
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // ② 让 AI 帮你找源（折叠，备用路径）
      Column({ space: 0 }) {
        SettingFoldHeader({
          icon: 'search',
          title: '让 AI 帮你找订阅源',
          badge: '推荐',
          subtitle: '说说兴趣，AI 为你推荐',
          expanded: this.openAi,
          onTap: (): void => { this.openAi = !this.openAi; }
        })
        if (this.openAi) {
          SettingsDivider()
          Text('它会给几个候选地址，并且逐个真抓一次 —— 打不开的会标出来，不会塞给你。')
            .fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(16))
            .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 4 })

          Row({ space: 8 }) {
            TextInput({ text: $$this.topic, placeholder: '例如：端侧大模型 / 独立开发' })
              .layoutWeight(1).height(38).fontSize(uiFont(13))
              .fontFamily(this.interfaceFont).fontColor('#232323')
              .backgroundColor('#F7F9F8').borderRadius(10)
              .padding({ left: 12, right: 12 })
            Text(this.busy === 'generate' ? '…' : '找源')
              .fontSize(uiFont(13)).fontColor('#059669').fontFamily(this.interfaceFont)
              .fontWeight(FontWeight.Medium)
              .height(38).padding({ left: 14, right: 14 })
              .backgroundColor('#ECFDF5').borderRadius(10)
              .onClick((): void => { this.generate(); })
          }
          .width('100%').padding({ left: 16, right: 16, top: 6, bottom: 8 })
          .alignItems(VerticalAlign.Center)

          ForEach(this.candidates, (c: FeedCandidate) => {
            this.candidateRow(c)
            SettingsDivider()
          }, (c: FeedCandidate) => c.url)

          Column().height(6)
        }
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // ③ 读一次（常驻，这个页面唯一的动作）
      Column({ space: 8 }) {
        SettingButton({
          label: this.busy === 'run' ? '正在读…' : '立即获取并总结',
          tone: 'primary',
          active: this.busy.length === 0,
          onTap: (): void => { this.runOnce(); }
        })
        Text(this.hint.length > 0 ? this.hint : '按兴趣筛选后，由 AI 提炼核心要点')
          .fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(16))
          .width('100%')
      }
      .width('100%').padding({ left: 16, right: 16, top: 14, bottom: 14 })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // ④ 结论（常驻）：标题右侧「清空」，单条也能删
      if (this.cards.length > 0) {
        Row() {
          Text('AI 精选')
            .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#8C8C8C')
            .letterSpacing(0.4).layoutWeight(1)
          // 听结论（1.35）：把当前展示的几张卡按顺序念出来，再点停止
          Text(this.speaking ? '停止' : '听')
            .fontSize(uiFont(12)).fontColor(this.speaking ? '#C0584A' : '#059669')
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText(this.speaking ? '停止朗读' : '朗读结论')
            .onClick((): void => { this.toggleRead(); })
          Text('清空')
            .fontSize(uiFont(12)).fontColor('#8C8C8C')
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .onClick((): void => {
              HapticService.tap();
              this.clearDialog.open();
            })
        }
        .width('100%').padding({ left: 4, right: 4, top: 8, bottom: 2 })
        .alignItems(VerticalAlign.Center)

        ForEach(this.cards.slice(0, this.cardLimit), (it: FeedItem) => {
          this.cardView(it)
        }, (it: FeedItem) => String(it.id))
        if (this.cards.length > this.cardLimit) {
          Text('看全部 ' + String(this.cards.length) + ' 条 ›')
            .fontSize(uiFont(12)).fontColor('#059669').fontFamily(this.interfaceFont)
            .width('100%').padding({ left: 4, top: 6 })
            .onClick((): void => {
              HapticService.tap();
              this.cardLimit = 99;
            })
        }
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }
}
