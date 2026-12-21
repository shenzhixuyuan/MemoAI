import {
  SearchConfig, WebSearchService, SEARCH_PROVIDERS, SearchProviderInfo, SearchOutcome
} from '../service/WebSearchService';
import { uiFont } from '../service/AppearanceService';
import {
  OptionRow, SettingsDivider, SettingsSectionTitle,
  SETTING_ROW_PAD_V, SETTING_ROW_MIN_H, SETTING_CARD_PAD_V, SETTING_CARD_GAP } from './SettingsKit';
import { SearchModeTabs } from './SearchModeTabs';
import { HapticService } from '../service/HapticService';

/**
 * 联网搜索设置：服务商 + Key + 每次结果数 + 连通性测试。
 *
 * 为什么把服务商做成列表而不是分段控件：各家的「能否直连 / 计费方式」差异很大，
 * 只给一个名字，用户根本不知道该选哪个、也看不出还有一家更便宜。
 */
@Component
export struct SearchSettingsView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @State config: SearchConfig = {
    provider: 'deepseek', apiKey: '', count: 3, enabled: false
  };
  @State testing: boolean = false;
  @State testResult: string = '';
  @State keyDraft: string = '';
  @State savedHint: boolean = false;
  /**
   * 档位控件是否可用：按回落后的真实 Key 算（DeepSeek 留空时看对话那把）。
   * 之前这里直接看 `config.apiKey`，留空复用会被判成没配好、整个分段控件置灰。
   */
  @State ready: boolean = false;
  /** 与「+」菜单共用同一份持久状态：这里改完那边立刻生效，反之亦然 */
  @State mode: string = 'off';
  /** 两段式第二段（抓正文）开没开：默认开。单独一个 key，不塞进 SearchConfig */
  @State deepFetch: boolean = true;
  @StorageLink(WebSearchService.VERSION_KEY) @Watch('reload') searchVersion: number = 0;

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    WebSearchService.get().then((c: SearchConfig): void => {
      this.config = c;
      this.keyDraft = c.apiKey;
      this.refreshReady();
    });
    WebSearchService.getMode().then((m: string): void => {
      this.mode = m;
    });
    WebSearchService.getDeepFetch().then((on: boolean): void => {
      this.deepFetch = on;
    });
  }

  private async setDeep(on: boolean): Promise<void> {
    this.deepFetch = on;
    await WebSearchService.setDeepFetch(on);
    this.toast(on ? '已开启：靠前的结果会再读一遍正文，更准但更费 token'
      : '已关闭：只用搜索摘要，更省 token');
  }

  /** 切档位：写进 service 后 VERSION_KEY 会广播，对话页的「+」菜单自动跟上 */
  private async pickMode(m: string): Promise<void> {
    if (m === this.mode) {
      return;
    }
    // 没 Key 之前不让切到可用档：否则用户以为开了、实际每次都会退回普通对话
    if (m !== 'off' && !this.ready) {
      this.toast('先填好搜索 API Key：配好后默认用「自动」');
      return;
    }
    this.mode = m;
    await WebSearchService.setMode(m);
    this.toast('联网搜索已设为「' + WebSearchService.modeLabel(m) + '」');
  }

  private toast(text: string): void {
    this.getUIContext().getPromptAction().showToast({ message: text, duration: 2200 });
  }

  private async save(next: SearchConfig): Promise<void> {
    this.config = next;
    await WebSearchService.save(next);
  }

  private infoOf(id: string): SearchProviderInfo {
    for (const p of SEARCH_PROVIDERS) {
      if (p.id === id) {
        return p;
      }
    }
    return SEARCH_PROVIDERS[0];
  }

  private async pickProvider(id: string): Promise<void> {
    if (id === this.config.provider) {
      return;
    }
    // 换服务商：Key 是各家的，不能沿用（用 A 家的 Key 打 B 家的接口只会 401）
    await this.save({
      provider: id, apiKey: '', count: this.config.count, enabled: this.config.enabled
    });
    this.keyDraft = '';
    this.testResult = '';
    await this.refreshReady();
  }

  /**
   * 实际可用的 Key：DeepSeek 留空时回落到「服务商管理」里那把对话 Key。
   * 1.061 起回落规则收进 `WebSearchService.resolveKey()`，这里只做转发 ——
   * 之前设置页自己写一套，导致「留空复用」在档位控件上被误判成没配好。
   */
  private async resolveKey(): Promise<string> {
    return WebSearchService.resolveKey(this.config.provider, this.keyDraft);
  }

  /** 档位控件能不能点：必须按回落后的真实 Key 判断，而不是只看已保存的那串 */
  private async refreshReady(): Promise<void> {
    this.ready = await WebSearchService.isReadyResolved(this.config.provider, this.config.apiKey);
  }

  private async saveKey(): Promise<void> {
    const typed: string = this.keyDraft.trim();
    const key: string = await this.resolveKey();
    await this.save({
      provider: this.config.provider, apiKey: key,
      count: this.config.count, enabled: this.config.enabled
    });
    await this.refreshReady();
    this.savedHint = true;
    if (key.length === 0) {
      this.toast('已清空 Key，联网搜索已不可用');
    } else if (typed.length === 0) {
      this.toast('已复用「服务商管理」里的 DeepSeek Key');
    } else {
      this.toast('已保存，回对话页点「联网」即可使用');
    }
  }

  private async setCount(value: string): Promise<void> {
    const n: number = Number(value);
    await this.save({
      provider: this.config.provider, apiKey: this.config.apiKey,
      count: n >= 1 && n <= 5 ? n : 3, enabled: this.config.enabled
    });
  }

  /** 真打一次接口：Key 对不对、网络通不通，只有发出去才知道 */
  private async testNow(): Promise<void> {
    if (this.testing) {
      return;
    }
    const key: string = await this.resolveKey();
    if (key.length === 0) {
      this.toast('先填 API Key 再测试');
      return;
    }
    this.testing = true;
    this.testResult = '';
    // 用「今天」这种必然有结果、又不涉及用户隐私的词试
    const outcome: SearchOutcome = await WebSearchService.search('今天的新闻', {
      provider: this.config.provider, apiKey: key, count: 2, enabled: true
    });
    this.testing = false;
    if (outcome.ok) {
      const first: string = outcome.sources.length > 0 ? outcome.sources[0].title : '';
      this.testResult = '连接成功，返回 ' + String(outcome.sources.length) + ' 条结果' +
        (first.length > 0 ? '：「' + first + '」' : '');
    } else {
      this.testResult = '连接失败：' + outcome.error;
    }
  }

  @Builder
  providerRow(p: SearchProviderInfo) {
    Row({ space: 10 }) {
      // 单选圆点：选中实心 + 白点，未选中只有描边
      Stack() {
        if (this.config.provider === p.id) {
          Column().width(8).height(8).borderRadius(4).backgroundColor('#FFFFFF')
        }
      }
      .width(18).height(18).borderRadius(9)
      .backgroundColor(this.config.provider === p.id ? '#10B981' : '#FFFFFF')
      .border({ width: 1.5, color: this.config.provider === p.id ? '#10B981' : '#D6DAD8' })

      Column({ space: 3 }) {
        Text(p.name).fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont)
        Text(p.note).fontSize(uiFont(11)).fontColor('#9A9A9A').maxLines(1)
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      if (this.config.provider === p.id) {
        Text('已选').fontSize(uiFont(10)).fontColor('#059669').fontFamily(this.interfaceFont)
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .backgroundColor('#ECFDF5').borderRadius(8)
      }
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .accessibilityRole(AccessibilityRoleType.RADIO)
    .accessibilityText(p.name + '，' + p.note + (this.config.provider === p.id ? '，已选中' : ''))
    .onClick((): void => { HapticService.tap(); this.pickProvider(p.id); })
  }

  build() {
    Column({ space: SETTING_CARD_GAP }) {
      Column() {
        SettingsSectionTitle({ title: '联网模式', accent: true })
        Column({ space: 7 }) {
          SearchModeTabs({
            mode: this.mode,
            disabled: !this.ready,
            onPick: (m: string): void => { this.pickMode(m); }
          })
          Text(this.ready
            ? WebSearchService.modeHint(this.mode)
            : '还没有 Key：填好下面的 API Key 才能联网；配好后默认用「自动」。')
            .fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(16))
            .width('100%')
        }
        .width('100%').padding({ left: 16, right: 16, top: 2, bottom: 12 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 2026-12-12：用户要求「把联网模式和下面的服务商切割一下，距离要一致」。
      // 原来整页只有一张卡，联网模式和三个服务商挤在同一块白底里，中间只隔一条
      // 0.5 的线，层次读不出来。现在拆成两张卡，卡间距走页面容器的 SETTING_CARD_GAP，
      // 与「系统设置 / 外观设置」完全同一档。
      Column() {
        SettingsSectionTitle({ title: '服务商', accent: true })
        ForEach(SEARCH_PROVIDERS, (p: SearchProviderInfo) => {
          this.providerRow(p)
          if (p.id !== SEARCH_PROVIDERS[SEARCH_PROVIDERS.length - 1].id) {
            SettingsDivider()
          }
        }, (p: SearchProviderInfo) => p.id + '_' + (this.config.provider === p.id ? '1' : '0'))
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      /**
       * 2026-12-12：用户要求「从 API Key 这里分割」。
       * 上一张卡只负责「选哪家」（服务商列表），这一张从「填凭据」开始，
       * 连同下面的检索参数、深度抓取、连通性测试 —— 都是「配好这家之后怎么用」。
       */
      Column() {
        SettingsSectionTitle({ title: 'API Key 与检索', accent: true })

        Column({ space: 6 }) {
          Text('API Key').fontSize(uiFont(12)).fontColor('#8C8C8C').width('100%')
          Row({ space: 8 }) {
            TextInput({ text: this.keyDraft, placeholder: this.config.provider === 'deepseek'
                ? '可留空 · 自动复用对话的 DeepSeek Key'
                : '粘贴该服务商的 API Key' })
              .type(InputType.Password)
              .layoutWeight(1).height(38).fontSize(uiFont(13))
              .backgroundColor('#FFFFFF').borderRadius(10)
              .border({ width: 1, color: '#E5E5E5' }).padding({ left: 12, right: 12 })
              .onChange((v: string): void => {
                this.keyDraft = v;
                this.savedHint = false;
              })
            Row() {
              Text(this.testing ? '测试中' : '保存')
                .fontSize(uiFont(13)).fontWeight(FontWeight.Medium)
                .fontColor(this.testing ? '#B3B3B3' : '#2E5F43')
            }
            .height(38).constraintSize({ minWidth: 62 }).padding({ left: 12, right: 12 })
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.testing ? '#F3F4F4' : '#ECFDF5').borderRadius(10)
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText('保存搜索 API Key')
            .onClick((): void => { HapticService.confirm(); this.saveKey(); })
          }
          .width('100%')

          Text('在' + this.infoOf(this.config.provider).keyHint + '获取。Key 只存本机。')
            .fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(17)).width('100%')
        }
        .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 14 })
        .alignItems(HorizontalAlign.Start)

        SettingsDivider()
        OptionRow({
          label: '每次结果数',
          labelSize: uiFont(14),
          options: ['1', '2', '3', '4', '5'],
          labels: ['1', '2', '3', '4', '5'],
          selected: String(this.config.count),
          onSelect: (v: string): void => { this.setCount(v); }
        })
        SettingsDivider()
        OptionRow({
          label: '深度抓取',
          labelSize: uiFont(14),
          options: ['on', 'off'],
          labels: ['读正文', '只摘要'],
          selected: this.deepFetch ? 'on' : 'off',
          onSelect: (v: string): void => { this.setDeep(v === 'on'); }
        })
        Text(this.deepFetch
          ? '开启后，「社会新闻 / 财经资讯」会对靠前的 2 条结果再读一遍正文（DeepSeek 专属），' +
            '回答更准，但正文比摘要长得多，token 消耗会明显上升。'
          : '只使用搜索返回的摘要，最省 token；新闻类问题可能提炼不出细节。')
          .fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(17))
          .width('100%').padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
        SettingsDivider()

        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text('测试连接').fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont).lineHeight(uiFont(20))
            Text('用「今天的新闻」发一次真实检索').fontSize(uiFont(11)).fontColor('#9A9A9A')
              .lineHeight(uiFont(16))
          }
          .layoutWeight(1).alignItems(HorizontalAlign.Start)

          Row() {
            Text(this.testing ? '测试中…' : '测试')
              .fontSize(uiFont(13)).fontWeight(FontWeight.Medium)
              .fontColor(this.testing ? '#B3B3B3' : '#2E5F43')
          }
          .height(36).constraintSize({ minWidth: 68 }).padding({ left: 14, right: 14 })
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.testing ? '#F3F4F4' : '#ECFDF5').borderRadius(18)
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText('测试搜索连接')
          .onClick((): void => { HapticService.tap(); this.testNow(); })
        }
        .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
        .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
        .alignItems(VerticalAlign.Center)

        if (this.testResult.length > 0) {
          Text(this.testResult)
            .fontSize(uiFont(11))
            .fontColor(this.testResult.indexOf('成功') >= 0 ? '#059669' : '#C0584A')
            .lineHeight(uiFont(17)).width('100%')
            .padding({ left: 16, right: 16, bottom: 12 })
        }
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }
}
