import { Provider } from '../model/MemoryModel';
import { uiFont } from '../service/AppearanceService';
import { ProviderDao } from '../data/ProviderDao';
import { backNav } from '../service/BackNavService';

/**
 * 服务商管理：多服务商列表 + 启用开关 + 删除 + 最简配置页。
 * 复杂的折叠面板留到下一步，这里只跑通「地址 / Key / 模型名」逻辑。
 */
@Component
export struct ProviderSettingsView {
  @State providers: Provider[] = [];
  @State showDetail: boolean = false;
  @State editingId: number = 0; // 0 = 新增，>0 = 编辑
  @State name: string = '';
  @State baseUrl: string = '';
  @State apiKey: string = '';
  @State selectedModel: string = '';
  @State hint: string = '';
  private dao: ProviderDao = new ProviderDao();
  /** 详情页开合上报给外层标题栏：标题随「列表 / 新增 / 编辑」切换 */
  onDetailChange: (open: boolean, editing: boolean) => void = (): void => {};

  aboutToAppear(): void {
    this.refresh();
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

  private async refresh(): Promise<void> {
    await this.dao.ensureSeed();
    this.providers = await this.dao.listAll();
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
    this.setDetail(true, true);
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
    this.setDetail(false, false);
    await this.refresh();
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
      await this.refresh();
      this.getUIContext().getPromptAction().showToast({ message: '已删除服务商' });
    }
  }

  @Builder
  chip(text: string) {
    Text(text).fontSize(uiFont(11)).fontColor('#059669')
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor('#ECFDF5').borderRadius(12)
  }

  @Builder
  providerCard(p: Provider) {
    Row({ space: 12 }) {
      Text(p.name.length > 0 ? p.name.substring(0, 1).toUpperCase() : '?')
        .fontSize(uiFont(18)).fontWeight(FontWeight.Bold).fontColor('#059669')
        .width(42).height(42).textAlign(TextAlign.Center)
        .backgroundColor('#ECFDF5').borderRadius(21)
        .onClick((): void => { this.openEdit(p); })

      Column({ space: 6 }) {
        Text(p.name).fontSize(uiFont(15)).fontWeight(FontWeight.Medium).fontColor('#232323')
        this.chip('OpenAI Chat 协议')
        Text(p.selectedModel).fontSize(uiFont(11)).fontColor('#8C8C8C')
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)
      .onClick((): void => { this.openEdit(p); })

      Column({ space: 8 }) {
        Toggle({ type: ToggleType.Switch, isOn: p.isEnabled })
          .selectedColor('#10B981')
          .onChange((v: boolean): void => { this.toggle(p, v); })
        Text('删除').fontSize(uiFont(11)).fontColor('#C0584A')
          .onClick((): void => { this.remove(p); })
      }
      .justifyContent(FlexAlign.Center)
    }
    .width('100%').padding(14).backgroundColor('#FFFFFF').borderRadius(16)
    .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })
  }

  @Builder
  listPage() {
    // 卡片间距 12 与其它设置子页一致（原来是 14，比全站松一档）
    Column({ space: 12 }) {
      ForEach(this.providers, (p: Provider, index: number) => {
        this.providerCard(p)
      }, (p: Provider, index: number) => String(p.id ?? index) + '_' + p.isEnabled + '_' + p.name + '_' + p.selectedModel + '_' + p.baseUrl)

      Row() {
        Text('+ 添加自定义服务商').fontSize(uiFont(14)).fontColor('#10B981').fontWeight(FontWeight.Medium)
      }
      .width('100%').height(48).justifyContent(FlexAlign.Center)
      .backgroundColor('#FFFFFF').borderRadius(16)
      .border({ width: 1, style: BorderStyle.Dashed, color: '#A7E8C9' })
      .onClick((): void => { this.openAdd(); })

      Text('同一时间只有一个服务商生效；密钥仅保存在本机。')
        .fontSize(uiFont(11)).fontColor('#B3B3B3').width('100%').textAlign(TextAlign.Center)
    }
    .width('100%')
  }

  @Builder
  detailPage() {
    Column({ space: 12 }) {
      // 标题栏统一由外层提供（‹ 返回 + 编辑/添加服务商），这里不再叠第二层返回箭头：
      // 旧版「‹ 服务商管理 / ‹ 编辑服务商」两级标题压在一起，既占高度信息也重复。
      Text(this.editingId > 0
        ? '改完点保存即刻生效。密钥只存在本机，不会上传到别处。'
        : '填好名称、接口地址和 Key 就能开始对话。密钥只存在本机，不会上传到别处。')
        .fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(18)).width('100%')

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
            .onChange((v: string): void => { this.selectedModel = v; })
        }.width('100%')

        if (this.hint.length > 0) {
          Text(this.hint).fontSize(uiFont(12)).fontColor('#C0584A').width('100%')
        }

        Button('保存').width('100%').height(38).backgroundColor('#10B981')
          .borderRadius(19).margin({ top: 4 })
          .onClick((): void => { this.save(); })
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
