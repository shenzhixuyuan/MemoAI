import { Provider } from '../model/MemoryModel';
import { uiFont } from '../service/AppearanceService';
import { ProviderDao } from '../data/ProviderDao';
import { backNav } from '../service/BackNavService';
import { ModelCapability } from '../service/ModelCapability';
import { ProviderCapabilityService, CapabilityOverride } from '../service/ProviderCapabilityService';
import { ProviderBalanceService, BalanceResult } from '../service/ProviderBalanceService';
import { HapticService } from '../service/HapticService';
import { SETTING_CARD_GAP } from './SettingsKit';

/** 卡片上的余额格：state 决定文案与颜色，amount/detail 是查到的结果 */
interface BalanceCell {
  id: number;
  state: string;
  amount: string;
  detail: string;
  error: string;
}

/**
 * 服务商管理：多服务商列表 + 启用开关 + 删除 + 最简配置页。
 * 复杂的折叠面板留到下一步，这里只跑通「地址 / Key / 模型名」逻辑。
 */
@Component
export struct ProviderSettingsView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @State providers: Provider[] = [];
  @State showDetail: boolean = false;
  @State editingId: number = 0; // 0 = 新增，>0 = 编辑
  @State name: string = '';
  @State baseUrl: string = '';
  @State apiKey: string = '';
  @State selectedModel: string = '';
  @State hint: string = '';
  /** 模型能力开关：默认按模型名自动判断，用户动过就记成手动覆盖（优先级最高） */
  @State capVision: boolean = false;
  @State capAudio: boolean = false;
  @State capTouched: boolean = false;
  /** 余额格：与 providers 按 id 对齐，整数组替换触发刷新 */
  @State balances: BalanceCell[] = [];
  private dao: ProviderDao = new ProviderDao();
  /** 详情页开合上报给外层标题栏：标题随「列表 / 新增 / 编辑」切换 */
  onDetailChange: (open: boolean, editing: boolean) => void = (): void => {};

  aboutToAppear(): void {
    this.refresh(true);
    // 服务商详情子页：返回键先关详情
    backNav.register('providerDetail', (): boolean => {
      if (this.showDetail) {
        this.setDetail(false, false);
        return true;
      }
      return false;
    });
  }

  aboutToDisappear(): void {
    backNav.unregister('providerDetail');
  }

  private setDetail(open: boolean, editing: boolean): void {
    this.showDetail = open;
    this.onDetailChange(open, editing);
  }

  /**
   * 列服务商。withBalance=true 才去查余额：
   * 切启用开关跟余额无关，每次都打三个网络请求纯属浪费。
   */
  private async refresh(withBalance: boolean = false): Promise<void> {
    await this.dao.ensureSeed();
    this.providers = await this.dao.listAll();
    if (withBalance) {
      this.refreshBalances();
    }
  }

  /** 余额结果写回数组：@State 只认整体替换，改子项属性不会触发刷新 */
  private setBalance(id: number, r: BalanceResult): void {
    const next: BalanceCell[] = [];
    for (const c of this.balances) {
      next.push(c.id === id
        ? { id: c.id, state: r.state, amount: r.amount, detail: r.detail, error: r.error }
        : c);
    }
    this.balances = next;
  }

  private cellOf(p: Provider): BalanceCell {
    const id: number = p.id ?? 0;
    for (const c of this.balances) {
      if (c.id === id) {
        return c;
      }
    }
    return { id: id, state: 'loading', amount: '', detail: '', error: '' };
  }

  /** 先给每个服务商占位（能查的显示「查询中」），再各自异步查，谁先回来谁先显示 */
  private async refreshBalances(): Promise<void> {
    const cells: BalanceCell[] = [];
    for (const p of this.providers) {
      cells.push({
        id: p.id ?? 0,
        state: ProviderBalanceService.supports(p.baseUrl) ? 'loading' : 'unsupported',
        amount: '', detail: '', error: ''
      });
    }
    this.balances = cells;
    for (const p of this.providers) {
      if (ProviderBalanceService.supports(p.baseUrl)) {
        this.refreshOne(p);
      }
    }
  }

  private async refreshOne(p: Provider): Promise<void> {
    const id: number = p.id ?? 0;
    if (id <= 0) {
      return;
    }
    this.setBalance(id, { state: 'loading', amount: '', detail: '', error: '' });
    try {
      const r: BalanceResult = await ProviderBalanceService.query(p.baseUrl, p.apiKey);
      this.setBalance(id, r);
    } catch (e) {
      this.setBalance(id, { state: 'error', amount: '', detail: '', error: (e as Error).message });
    }
  }

  private balLabel(p: Provider): string {
    const c: BalanceCell = this.cellOf(p);
    if (c.state === 'ok') {
      return c.amount;
    }
    if (c.state === 'loading') {
      return '查询余额…';
    }
    if (c.state === 'empty') {
      return '未填密钥';
    }
    if (c.state === 'error') {
      return '余额查询失败 · 点重试';
    }
    return '不支持余额查询';
  }

  private balColor(p: Provider): string {
    const c: BalanceCell = this.cellOf(p);
    if (c.state === 'ok') {
      return '#059669';
    }
    if (c.state === 'error') {
      return '#C0584A';
    }
    return '#8C8C8C';
  }

  /** 余额格：点一下重查（只有支持的服务商才可点，避免无效请求） */
  @Builder
  balanceChip(p: Provider) {
    Row({ space: 4 }) {
      Text(this.balLabel(p)).fontSize(uiFont(11)).fontColor(this.balColor(p))
      if (this.cellOf(p).detail.length > 0) {
        Text(this.cellOf(p).detail).fontSize(uiFont(10)).fontColor('#A8AFAA')
      }
    }
    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
    .backgroundColor(this.cellOf(p).state === 'ok' ? '#ECFDF5' : '#F4F6F5')
    .borderRadius(9)
    .accessibilityText('当前余额 ' + this.balLabel(p))
    .onClick((): void => {
      if (ProviderBalanceService.supports(p.baseUrl)) {
        this.refreshOne(p);
      }
    })
  }

  private openAdd(): void {
    this.editingId = 0;
    this.name = '';
    this.baseUrl = '';
    this.apiKey = '';
    this.selectedModel = '';
    this.hint = '';
    this.setDetail(true, false);
  }

  private openEdit(p: Provider): void {
    this.editingId = p.id ?? 0;
    this.name = p.name;
    this.baseUrl = p.baseUrl;
    this.apiKey = p.apiKey;
    this.selectedModel = p.selectedModel;
    this.hint = '';
    this.capTouched = false;
    this.loadCapability();
    this.setDetail(true, true);
  }

  /**
   * 读能力：有人工覆盖就用覆盖值，没有就按模型名猜。
   * capTouched 只有在用户真的拨过开关时才为 true —— 否则「打开详情 → 直接保存」
   * 会把一次自动判断固化成手动结论，以后换模型也不会再重新猜。
   */
  private loadCapability(): void {
    ProviderCapabilityService.getOverride(this.baseUrl, this.selectedModel).then(
      (o: CapabilityOverride): void => {
        if (o.known) {
          this.capVision = o.vision;
          this.capAudio = o.audio;
        } else {
          this.capVision = ModelCapability.supportsVision(this.selectedModel);
          // 文件在客户端就抽成纯文字再发，任何能对话的模型都读得了，默认开
          this.capAudio = true;
        }
      });
  }

  /** 模型名改了就重新猜一次（只在不曾手动覆盖时） */
  private guessCapability(model: string): void {
    if (this.capTouched) {
      return;
    }
    this.capVision = ModelCapability.supportsVision(model);
    this.capAudio = true;
  }

  private async save(): Promise<void> {
    const n: string = this.name.trim();
    const url: string = this.baseUrl.trim();
    const key: string = this.apiKey.trim();
    const model: string = this.selectedModel.trim();
    if (n.length === 0 || url.length === 0 || key.length === 0 || model.length === 0) {
      this.hint = '名称、地址、Key、模型名都不能为空';
      return;
    }
    const active: Provider | undefined = await this.dao.getEnabled();
    // 第一个服务商自动启用；编辑当前启用的服务商时保持启用
    const shouldEnable: boolean = active === undefined ||
      (active !== undefined && active.id === this.editingId);
    const item: Provider = {
      name: n,
      baseUrl: url,
      apiKey: key,
      selectedModel: model,
      isEnabled: shouldEnable
    };
    if (this.editingId > 0) {
      item.id = this.editingId;
      await this.dao.update(item);
    } else {
      await this.dao.insert(item);
    }
    // 只写用户真正动过的能力开关，避免把自动判断固定下来
    if (this.capTouched) {
      await ProviderCapabilityService.setOverride(url, model, this.capVision, this.capAudio);
    }
    this.setDetail(false, false);
    await this.refresh(true);
    this.getUIContext().getPromptAction().showToast({ message: '已保存' });
  }

  private async toggle(p: Provider, on: boolean): Promise<void> {
    if (p.id !== undefined) {
      await this.dao.setEnabled(p.id, on);
      await this.refresh();
    }
  }

  private async remove(p: Provider): Promise<void> {
    if (p.id !== undefined) {
      await this.dao.remove(p.id);
      await this.refresh(true);
      this.getUIContext().getPromptAction().showToast({ message: '已删除服务商' });
    }
  }

  @Builder
  providerCard(p: Provider) {
    Row({ space: 12 }) {
      Text(p.name.length > 0 ? p.name.substring(0, 1).toUpperCase() : '?')
        .fontSize(uiFont(18)).fontWeight(FontWeight.Bold).fontColor('#059669').fontFamily(this.interfaceFont)
        .width(42).height(42).textAlign(TextAlign.Center)
        .backgroundColor('#ECFDF5').borderRadius(21)
        .onClick((): void => { HapticService.tap(); this.openEdit(p); })

      Column({ space: 6 }) {
        Text(p.name).fontSize(uiFont(15)).fontWeight(FontWeight.Medium).fontColor('#232323').fontFamily(this.interfaceFont)
        this.balanceChip(p)
        Text(p.selectedModel).fontSize(uiFont(11)).fontColor('#8C8C8C')
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)
      .onClick((): void => { HapticService.tap(); this.openEdit(p); })

      Column({ space: 8 }) {
        Toggle({ type: ToggleType.Switch, isOn: p.isEnabled })
          .selectedColor('#10B981')
          .onChange((v: boolean): void => { HapticService.tap(); this.toggle(p, v); })
        Text('删除').fontSize(uiFont(11)).fontColor('#C0584A')
          .onClick((): void => { HapticService.tap(); this.remove(p); })
      }
      .justifyContent(FlexAlign.Center)
    }
    .width('100%').padding(16).backgroundColor('#FFFFFF').borderRadius(16)
    .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
  }

  @Builder
  listPage() {
    // 卡片间距 12 与其它设置子页一致（原来是 14，比全站松一档）
    Column({ space: SETTING_CARD_GAP }) {
      ForEach(this.providers, (p: Provider, index: number) => {
        this.providerCard(p)
      }, (p: Provider, index: number) => String(p.id ?? index) + '_' + p.isEnabled + '_' + p.name + '_' + p.selectedModel + '_' + p.baseUrl)

      Row() {
        Text('+ 添加自定义服务商').fontSize(uiFont(14)).fontColor('#10B981').fontWeight(FontWeight.Medium)
      }
      .width('100%').height(48).justifyContent(FlexAlign.Center)
      .backgroundColor('#FFFFFF').borderRadius(16)
      .border({ width: 1, style: BorderStyle.Dashed, color: '#A7E8C9' })
      .onClick((): void => { HapticService.tap(); this.openAdd(); })

      Text('同一时间只有一个服务商生效；密钥仅保存在本机。')
        .fontSize(uiFont(11)).fontColor('#B3B3B3').width('100%').textAlign(TextAlign.Center)
    }
    .width('100%')
  }

  @Builder
  detailPage() {
    Column({ space: SETTING_CARD_GAP }) {
      // 标题栏统一由外层提供（‹ 返回 + 编辑/添加服务商），这里不再叠第二层返回箭头：
      // 旧版「‹ 服务商管理 / ‹ 编辑服务商」两级标题压在一起，既占高度信息也重复。
      // 1.13 又删掉了原来紧接其后的一段引导语（「改完点保存即刻生效……」）：
      // 4 个输入框自己带标签，标题栏已经说明这是什么页面，那段话纯属复述。
      Column({ space: 14 }) {
        Column({ space: 6 }) {
          Text('服务商名称').fontSize(uiFont(12)).fontColor('#8C8C8C').width('100%')
          TextInput({ text: this.name, placeholder: '如 DeepSeek' })
            .height(40).fontSize(uiFont(13)).backgroundColor('#FFFFFF').borderRadius(10)
            .border({ width: 1, color: '#E5E5E5' }).padding({ left: 12, right: 12 })
            .onChange((v: string): void => { this.name = v; })
        }.width('100%')

        Column({ space: 6 }) {
          Text('基础地址 baseUrl').fontSize(uiFont(12)).fontColor('#8C8C8C').width('100%')
          TextInput({ text: this.baseUrl, placeholder: 'https://api.deepseek.com' })
            .height(40).fontSize(uiFont(13)).backgroundColor('#FFFFFF').borderRadius(10)
            .border({ width: 1, color: '#E5E5E5' }).padding({ left: 12, right: 12 })
            .onChange((v: string): void => { this.baseUrl = v; })
        }.width('100%')

        Column({ space: 6 }) {
          Text('API Key').fontSize(uiFont(12)).fontColor('#8C8C8C').width('100%')
          TextInput({ text: this.apiKey, placeholder: 'sk-...' })
            .type(InputType.Password)
            .height(40).fontSize(uiFont(13)).backgroundColor('#FFFFFF').borderRadius(10)
            .border({ width: 1, color: '#E5E5E5' }).padding({ left: 12, right: 12 })
            .onChange((v: string): void => { this.apiKey = v; })
        }.width('100%')

        Column({ space: 6 }) {
          Text('模型名').fontSize(uiFont(12)).fontColor('#8C8C8C').width('100%')
          TextInput({ text: this.selectedModel, placeholder: 'deepseek-chat' })
            .height(40).fontSize(uiFont(13)).backgroundColor('#FFFFFF').borderRadius(10)
            .border({ width: 1, color: '#E5E5E5' }).padding({ left: 12, right: 12 })
            .onChange((v: string): void => {
              this.selectedModel = v;
              this.guessCapability(v);
            })
        }.width('100%')

        // 能力开关：名字猜不准的模型（尤其是中转网关）靠这里纠正，优先级高于自动判断
        Column({ space: 12 }) {
          Row() {
            Column({ space: 3 }) {
              Text('支持图片输入').fontSize(uiFont(13)).fontColor('#232323').fontFamily(this.interfaceFont)
              Text(ModelCapability.supportsVision(this.selectedModel) ? '按模型名判断：支持' : '按模型名判断：不支持')
                .fontSize(uiFont(10)).fontColor('#8C8C8C')
            }
            .alignItems(HorizontalAlign.Start).layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.capVision })
              .selectedColor('#10B981')
              .onChange((v: boolean): void => {
                this.capVision = v;
                this.capTouched = true;
              })
          }
          .width('100%')

          Divider().color('#EDEFEE').strokeWidth(0.5)

          Row() {
            Column({ space: 3 }) {
              Text('支持文件输入').fontSize(uiFont(13)).fontColor('#232323').fontFamily(this.interfaceFont)
              Text(this.capAudio ? '开启：+ 菜单里可以选 PDF / 文本文件' : '关闭：+ 菜单里的「文件」入口会置灰')
                .fontSize(uiFont(10)).fontColor('#8C8C8C')
            }
            .alignItems(HorizontalAlign.Start).layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.capAudio })
              .selectedColor('#10B981')
              .onChange((v: boolean): void => {
                this.capAudio = v;
                this.capTouched = true;
              })
          }
          .width('100%')

          Text(this.capTouched
            ? '已手动设置，会覆盖自动判断；点保存后生效。'
            : '没动过就用默认值：图片按模型名自动判断，文件默认开启。开错了发图会报错，可在这里关掉再试。')
            .fontSize(uiFont(10)).fontColor('#8C8C8C').lineHeight(uiFont(15)).width('100%')
        }
        .width('100%').padding(12)
        .backgroundColor('#F7F9F8').borderRadius(12)

        if (this.hint.length > 0) {
          Text(this.hint).fontSize(uiFont(12)).fontColor('#C0584A').width('100%')
        }

        Button('保存').width('100%').height(38).backgroundColor('#10B981')
          .borderRadius(19).margin({ top: 4 })
          .onClick((): void => { HapticService.confirm(); this.save(); })
      }
      .width('100%').padding(16).backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
    }
    .width('100%')
  }

  build() {
    Column() {
      if (this.showDetail) {
        this.detailPage()
      } else {
        this.listPage()
      }
    }
    .width('100%')
  }
}
