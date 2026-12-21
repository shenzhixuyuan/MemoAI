import {
  TtsConfig, TtsService, TTS_ENGINES, TtsEngineInfo, VoiceOption
} from '../service/TtsService';
import {
  VoiceService, VOICE_PERSON_FEMALE, VOICE_PERSON_MALE,
  VOICE_INSTALLED, VOICE_UNAVAILABLE, VOICE_UNKNOWN
} from '../service/VoiceService';
import { uiFont } from '../service/AppearanceService';
import {
  SettingsDivider, SettingsSectionTitle,
  SETTING_ROW_PAD_V, SETTING_ROW_MIN_H, SETTING_CARD_PAD_V, SETTING_CARD_GAP } from './SettingsKit';
import { HapticService } from '../service/HapticService';

/**
 * 播放音色设置：引擎（系统 / DeepSeek / 火山 / 阿里 / OpenAI 兼容）→ 音色 → 语速 → 默认播报 → 试听。
 *
 * 为什么做成「引擎列表 + 音色列表」而不是原来的两段式：
 * 系统只有两个音色，云端每家都有好几个，混在一个分段控件里既挤又说不清「这个音色要不要 Key」。
 * 引擎一行、音色一行，缺什么就在引擎下面直接补输入框，用户不用跳页。
 */
@Component
export struct VoiceSettingsView {
  @StorageLink('interfaceFont') interfaceFont: string = '';
  @State config: TtsConfig = {
    engine: 'system', autoSpeak: false, person: VOICE_PERSON_FEMALE, speed: 1.0,
    voice: '13', appId: '', apiKey: '',
    baseUrl: 'https://api.siliconflow.cn/v1', model: 'FunAudioLLM/CosyVoice2-0.5B'
  };
  @State previewing: boolean = false;
  @State stateText: string = '';
  /** 系统男声的下载状态 */
  @State maleStatus: string = '';
  @State downloading: boolean = false;
  @State downloadPercent: number = 0;
  /** 当前引擎的配置草稿：Key/AppID 边输边按引擎落库，URL/模型点「保存配置」才写 */
  @State appIdDraft: string = '';
  @State keyDraft: string = '';
  @State baseUrlDraft: string = '';
  @State modelDraft: string = '';
  /** 当前引擎的 Key 留空、但已从「服务商管理」按域名复用到的标记 */
  @State reusedKey: boolean = false;
  /** 各家自己的 Key / AppID，按 TTS_ENGINES 的下标存：切引擎时绝不能共用一格 */
  @State engineKeys: string[] = ['', '', '', '', ''];
  @State engineAppIds: string[] = ['', '', '', '', ''];
  /** 自定义音色 ID：列表里没有的音色，直接填 ID 就能用（克隆音色也走这里） */
  @State voiceDraft: string = '';
  @State savedFlash: boolean = false;
  @StorageLink(TtsService.VERSION_KEY) @Watch('reload') ttsVersion: number = 0;
  /** 自动播报开关：与加号页共用 AppStorage 同一份，切换后不再被异步 reload 覆盖 */
  @StorageLink(TtsService.AUTO_SPEAK_KEY) autoSpeakSwitch: boolean = false;

  private tts: TtsService = new TtsService();
  /** 试听计时器：端侧 TTS 的「合成完成」远早于播放结束，只能按时长兜底收起按钮 */
  private previewTimer: number = -1;

  aboutToAppear(): void {
    this.reload();
    this.checkMale();
    this.tts.onState = (state: string): void => {
      this.stateText = state;
      if (state.length === 0) {
        // 播报真的结束了（试听按钮要收回去）；非致命的提示不会走这里
        this.previewing = false;
        this.clearTimer();
      }
    };
    this.tts.onNotice = (text: string): void => {
      // 只提示，不打断试听：「云端没配好已用系统音色」这类提示出现时音频还在播
      this.toast(text);
    };
  }

  aboutToDisappear(): void {
    this.clearTimer();
    this.tts.release();
  }

  /** TTS_ENGINES 里的下标：各家凭据存在同下标的数组里 */
  private engineIndex(id: string): number {
    for (let i: number = 0; i < TTS_ENGINES.length; i++) {
      if (TTS_ENGINES[i].id === id) {
        return i;
      }
    }
    return 0;
  }

  reload(): void {
    TtsService.get().then(async (c: TtsConfig): Promise<void> => {
      this.config = c;
      // 每家各自读自己的凭据：切过一圈再回来，Key 还在原来那家，不会串到别家输入框里
      const keys: string[] = [];
      const apps: string[] = [];
      for (const e of TTS_ENGINES) {
        const creds = await TtsService.credsOf(e.id);
        keys.push(creds.apiKey);
        apps.push(creds.appId);
      }
      this.engineKeys = keys;
      this.engineAppIds = apps;
      const idx: number = this.engineIndex(c.engine);
      const storedKey: string = idx < keys.length ? keys[idx] : '';
      const storedApp: string = idx < apps.length ? apps[idx] : '';
      this.appIdDraft = storedApp;
      this.keyDraft = storedKey;
      this.reusedKey = false;
      if (c.engine !== 'system' && storedKey.trim().length === 0) {
        // 没自己填 Key 时看能不能复用服务商管理里同家的那把；只标记，不冒充用户填过
        const reused: string = await TtsService.resolveKey(c.engine, '', c.baseUrl);
        this.reusedKey = reused.length > 0;
      }
      this.baseUrlDraft = c.baseUrl;
      this.modelDraft = c.model;
      // 只有用户真的在用自定义/克隆音色时才回填，否则输入框里会躺着一个预置音色 ID，
      // 看起来像「你已经在用自定义音色了」
      this.voiceDraft = this.isCustomVoice() ? c.voice : '';
    });
  }

  /**
   * Key / AppID 边输边按当前引擎落库。
   * 这是「切到系统内置再切回来 Key 就没了」的根治：草稿不再只活在 @State 里，
   * 切换引擎、页面重建都能取回；同时每家存各家的，不会跑到别人输入框。
   */
  private async persistCreds(): Promise<void> {
    const eng: string = this.config.engine;
    if (eng === 'system') {
      return;
    }
    const key: string = this.keyDraft.trim();
    const app: string = this.appIdDraft.trim();
    await TtsService.saveCreds(eng, key, app);
    const idx: number = this.engineIndex(eng);
    const keys: string[] = this.engineKeys.slice();
    const apps: string[] = this.engineAppIds.slice();
    while (keys.length <= idx) {
      keys.push('');
      apps.push('');
    }
    keys[idx] = key;
    apps[idx] = app;
    this.engineKeys = keys;
    this.engineAppIds = apps;
    if (key.length > 0) {
      this.reusedKey = false;
    }
  }

  /** 当前引擎现在是不是填齐了：复用中的 Key 也算可用，不必逼用户再复制一遍 */
  private effectiveKey(): string {
    if (this.keyDraft.trim().length > 0) {
      return this.keyDraft.trim();
    }
    return this.reusedKey ? this.config.apiKey : '';
  }

  private clearTimer(): void {
    if (this.previewTimer >= 0) {
      clearTimeout(this.previewTimer);
      this.previewTimer = -1;
    }
  }

  private toast(text: string): void {
    this.getUIContext().getPromptAction().showToast({ message: text, duration: 2200 });
  }

  private async save(next: TtsConfig): Promise<void> {
    this.config = next;
    await TtsService.save(next);
  }

  private async checkMale(): Promise<void> {
    const status: string = await VoiceService.statusOf(VOICE_PERSON_MALE);
    this.maleStatus = status;
  }

  private engineInfo(): TtsEngineInfo {
    return TtsService.engineOf(this.config.engine);
  }

  /** 某家引擎当前配置是否齐全（列表右侧那枚「已配置/待配置」小标签用） */
  private engineConfigured(id: string): boolean {
    const idx: number = this.engineIndex(id);
    const selected: boolean = id === this.config.engine;
    const voices: VoiceOption[] = TtsService.voicesOf(id);
    return TtsService.isReady({
      engine: id, autoSpeak: false, person: this.config.person, speed: 1,
      voice: selected ? this.config.voice : (voices.length > 0 ? voices[0].id : ''),
      appId: selected ? this.appIdDraft.trim() : (idx < this.engineAppIds.length ? this.engineAppIds[idx] : ''),
      apiKey: selected ? this.effectiveKey() : (idx < this.engineKeys.length ? this.engineKeys[idx] : ''),
      baseUrl: this.config.baseUrl, model: this.config.model
    });
  }

  /** 这家引擎现在能不能用：不能用时在卡片下方说清缺哪一项 */
  private engineReady(): boolean {
    return TtsService.isReady({
      engine: this.config.engine, autoSpeak: false, person: this.config.person,
      speed: this.config.speed, voice: this.config.voice,
      appId: this.appIdDraft.trim(), apiKey: this.effectiveKey(),
      baseUrl: this.config.baseUrl, model: this.config.model
    });
  }

  private async pickEngine(e: TtsEngineInfo): Promise<void> {
    if (e.id === this.config.engine) {
      return;
    }
    this.stopPreview();
    // 先把离开的引擎草稿按它自己存好：用户在输入框里刚贴进去、还没点保存的 Key 也不能丢
    await this.persistCreds();
    // 换引擎时音色跟着换该家的第一个：沿用上一家的 voice id 只会合成失败
    const voices: VoiceOption[] = TtsService.voicesOf(e.id);
    const first: string = e.id === 'system'
      ? String(this.config.person)
      : (voices.length > 0 ? voices[0].id : '');
    // Key / AppID 读目标引擎自己的那一份 —— 不再把上一家的值带过去。
    const creds = await TtsService.credsOf(e.id);
    const wasAuto: boolean = this.config.autoSpeak;
    await this.save({
      engine: e.id,
      autoSpeak: e.id === 'system' ? this.config.autoSpeak : false,
      person: this.config.person, speed: this.config.speed, voice: first,
      appId: e.id === 'volcano' ? creds.appId : '',
      apiKey: e.id === 'system' ? '' : creds.apiKey,
      baseUrl: this.config.baseUrl, model: this.config.model
    });
    this.appIdDraft = e.id === 'volcano' ? creds.appId : '';
    this.keyDraft = e.id === 'system' ? '' : creds.apiKey;
    this.reusedKey = false;
    this.savedFlash = false;
    if (wasAuto && e.id !== 'system') {
      this.toast('自动播报只对系统内置语音开放，已关闭；云端音色请点喇叭播放');
    }
  }

  /**
   * 选音色。系统男声要先确认音色包：没下载时直接切过去，一播放就只会得到
   * 「引擎创建失败」，用户根本不知道要去哪儿下载。
   */
  private async pickVoice(v: VoiceOption): Promise<void> {
    this.stopPreview();
    if (this.config.engine === 'system') {
      const person: number = Number(v.id) === VOICE_PERSON_MALE ? VOICE_PERSON_MALE : VOICE_PERSON_FEMALE;
      if (person === VOICE_PERSON_MALE) {
        await this.pickMale();
        return;
      }
      await this.save({
        engine: 'system', autoSpeak: this.config.autoSpeak, person: person, speed: this.config.speed,
        voice: v.id, appId: this.appIdDraft.trim(), apiKey: this.keyDraft.trim(),
        baseUrl: this.config.baseUrl, model: this.config.model
      });
      return;
    }
    await this.save({
      engine: this.config.engine, autoSpeak: this.config.autoSpeak, person: this.config.person,
      speed: this.config.speed, voice: v.id, appId: this.appIdDraft.trim(), apiKey: this.keyDraft.trim(),
      baseUrl: this.config.baseUrl, model: this.config.model
    });
    if (!this.engineReady()) {
      this.toast('音色已选，但这家的 Key 还没填，暂时会退回系统音色');
    }
  }

  private async pickMale(): Promise<void> {
    if (this.downloading) {
      return;
    }
    this.stopPreview();
    if (this.maleStatus === VOICE_INSTALLED) {
      await this.save({
        engine: 'system', autoSpeak: this.config.autoSpeak, person: VOICE_PERSON_MALE,
        speed: this.config.speed, voice: String(VOICE_PERSON_MALE),
        appId: this.appIdDraft.trim(), apiKey: this.keyDraft.trim(),
        baseUrl: this.config.baseUrl, model: this.config.model
      });
      return;
    }
    if (this.maleStatus === VOICE_UNAVAILABLE) {
      this.toast('当前系统不支持男声，仅可使用女声');
      return;
    }
    if (this.maleStatus === VOICE_UNKNOWN) {
      // 查不到状态（旧系统 / 引擎忙）：先切过去，真播不出来会有明确提示
      await this.save({
        engine: 'system', autoSpeak: this.config.autoSpeak, person: VOICE_PERSON_MALE,
        speed: this.config.speed, voice: String(VOICE_PERSON_MALE),
        appId: this.appIdDraft.trim(), apiKey: this.keyDraft.trim(),
        baseUrl: this.config.baseUrl, model: this.config.model
      });
      return;
    }
    this.downloading = true;
    this.downloadPercent = 0;
    const ok: boolean = await VoiceService.ensure(VOICE_PERSON_MALE, (p: number): void => {
      if (p > this.downloadPercent) {
        this.downloadPercent = p;
      }
    });
    this.downloading = false;
    if (ok) {
      this.maleStatus = VOICE_INSTALLED;
      await this.save({
        engine: 'system', autoSpeak: this.config.autoSpeak, person: VOICE_PERSON_MALE,
        speed: this.config.speed, voice: String(VOICE_PERSON_MALE),
        appId: this.appIdDraft.trim(), apiKey: this.keyDraft.trim(),
        baseUrl: this.config.baseUrl, model: this.config.model
      });
      this.toast('男声已就绪，点「试听」听听看');
    } else {
      this.maleStatus = await VoiceService.statusOf(VOICE_PERSON_MALE);
      this.toast('男声下载失败，请检查网络后重试');
    }
  }

  private speedId(): string {
    if (this.config.speed >= 1.1) { return 'fast'; }
    if (this.config.speed <= 0.95) { return 'slow'; }
    return 'normal';
  }

  /** DeepSeek 接口没有语速参数：档位置灰，点了只解释一句，别让用户以为坏了 */
  private speedLocked(): boolean {
    return this.config.engine === 'deepseek';
  }

  private async setSpeed(value: string): Promise<void> {
    let speed: number = 1.0;
    if (value === 'slow') { speed = 0.9; }
    if (value === 'fast') { speed = 1.15; }
    await this.save({
      engine: this.config.engine, autoSpeak: this.config.autoSpeak, person: this.config.person,
      speed: speed, voice: this.config.voice, appId: this.appIdDraft.trim(), apiKey: this.keyDraft.trim(),
      baseUrl: this.config.baseUrl, model: this.config.model
    });
  }

  private async setAutoSpeak(on: boolean): Promise<void> {
    // 自动播报只对系统内置语音开放：云端音色每读一句都要花钱，不该在后台自动发生。
    if (this.config.engine !== 'system') {
      this.toast('自动播报只对系统内置语音开放；云端音色请点消息下方的喇叭');
      return;
    }
    // 不再直接改 config.autoSpeak：setAutoSpeak 写的是 AppStorage 同步源，
    // @StorageLink 会立即把开关停在用户手指的位置，异步 reload 也不能把它改回去。
    await TtsService.setAutoSpeak(on);
    this.config.autoSpeak = on;
    this.toast(on ? '新回复会自动朗读' : '已关闭自动播报，改为手动点喇叭');
  }

  /** 云端配置只在用户点保存时落库，同时校验必填项 */
  private async saveRemote(): Promise<void> {
    const next: TtsConfig = {
      engine: this.config.engine, autoSpeak: this.config.autoSpeak, person: this.config.person,
      speed: this.config.speed, voice: this.config.voice,
      appId: this.appIdDraft.trim(), apiKey: this.keyDraft.trim(),
      baseUrl: this.baseUrlDraft.trim(), model: this.modelDraft.trim()
    };
    await this.save(next);
    this.savedFlash = true;
    if (TtsService.isReady(next)) {
      this.toast('已保存，点「试听」验证一下音色');
    } else {
      this.toast('已保存，但还缺少必填项，暂时会用系统音色');
    }
  }

  private stopPreview(): void {
    if (this.previewing) {
      this.tts.stop();
      this.clearTimer();
      this.previewing = false;
    }
  }

  /** 试听：用当前音色朗读一句示例，再点一次停止 */
  private async preview(): Promise<void> {
    if (this.downloading) {
      this.toast('音色包还在下载，稍等一下再试听');
      return;
    }
    if (this.previewing) {
      this.stopPreview();
      return;
    }
    const sample: string = '你好，我是你的 AI 助手。以后我会用这个声音，为你朗读回复。';
    this.previewing = true;
    this.clearTimer();
    // 中文约 5 字/秒；云端合成还要几秒，上限放宽到 25s 兜底
    this.previewTimer = setTimeout((): void => {
      this.previewing = false;
      this.previewTimer = -1;
    }, Math.min(25000, Math.max(3000, sample.length * 220 + 4000)));
    try {
      await this.tts.speak(sample);
    } catch (e) {
      this.clearTimer();
      this.previewing = false;
      this.toast('试听失败：' + (e as Error).message);
    }
  }

  // ---------- UI ----------

  @Builder
  engineRow(e: TtsEngineInfo) {
    Row({ space: 10 }) {
      Stack() {
        if (this.config.engine === e.id) {
          Column().width(8).height(8).borderRadius(4).backgroundColor('#FFFFFF')
        }
      }
      .width(18).height(18).borderRadius(9)
      .backgroundColor(this.config.engine === e.id ? '#10B981' : '#FFFFFF')
      .border({ width: 1.5, color: this.config.engine === e.id ? '#10B981' : '#D6DAD8' })

      Column({ space: 3 }) {
        Text(e.name).fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont)
        Text(e.note).fontSize(uiFont(11)).fontColor('#9A9A9A').maxLines(1)
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      if (e.id !== 'system') {
        Text(this.engineConfigured(e.id) ? '已配置' : '待配置')
          .fontSize(uiFont(10))
          .fontColor(this.engineConfigured(e.id) ? '#059669' : '#B3B3B3')
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .backgroundColor('#F4F6F5').borderRadius(8)
      }
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .accessibilityRole(AccessibilityRoleType.RADIO)
    .accessibilityText(e.name + '，' + e.note + (this.config.engine === e.id ? '，已选中' : ''))
    .onClick((): void => { HapticService.tap(); this.pickEngine(e); })
  }

  @Builder
  field(label: string, value: string, placeholder: string, password: boolean, kind: string) {
    Column({ space: 6 }) {
      Text(label).fontSize(uiFont(11)).fontColor('#8C8C8C').width('100%')
      TextInput({ text: value, placeholder: placeholder })
        .type(password ? InputType.Password : InputType.Normal)
        .height(38).fontSize(uiFont(13)).backgroundColor('#FFFFFF').borderRadius(10)
        .border({ width: 1, color: '#E5E5E5' }).padding({ left: 12, right: 12 })
        .onChange((v: string): void => {
          this.savedFlash = false;
          if (kind === 'appId') {
            this.appIdDraft = v;
            this.persistCreds();
          } else if (kind === 'key') {
            this.keyDraft = v;
            this.persistCreds();
          } else if (kind === 'baseUrl') {
            this.baseUrlDraft = v;
          } else {
            this.modelDraft = v;
          }
        })
    }
    .width('100%')
  }

  /** 云端引擎的配置区：缺什么就只显示什么，不把用不到的字段堆出来 */
  @Builder
  remoteConfig() {
    Column({ space: 10 }) {
      if (this.reusedKey) {
        Text('正在复用「服务商管理」里同一家的 Key：留空就跟着那边的 Key 走，在这里填则以填的为准。')
          .fontSize(uiFont(10)).fontColor('#059669').fontFamily(this.interfaceFont).lineHeight(uiFont(15)).width('100%')
      }
      if (this.engineInfo().needsAppId) {
        this.field('App ID', this.appIdDraft, '火山引擎控制台的应用 App ID', false, 'appId')
        this.field('Access Token', this.keyDraft, '控制台里的 access_token', true, 'key')
      } else {
        this.field('API Key', this.keyDraft,
          this.reusedKey
            ? '已自动复用「服务商管理」里同家的 Key'
            : (this.config.engine === 'deepseek'
              ? '留空 · 自动复用「服务商管理」里的 DeepSeek Key'
              : '该服务的 API Key'),
          true, 'key')
      }
      if (this.engineInfo().needsBaseUrl) {
        this.field('接口地址', this.baseUrlDraft, 'https://api.siliconflow.cn/v1', false, 'baseUrl')
      }
      if (this.engineInfo().needsModel) {
        this.field('模型名', this.modelDraft, 'FunAudioLLM/CosyVoice2-0.5B', false, 'model')
      }

      Row({ space: 10 }) {
        Text(this.engineReady() ? '配置可用' : '还缺必填项，暂时会用系统音色')
          .fontSize(uiFont(11))
          .fontColor(this.engineReady() ? '#059669' : '#C0584A')
          .layoutWeight(1).maxLines(2)
        Row() {
          Text(this.savedFlash ? '已保存' : '保存配置')
            .fontSize(uiFont(12)).fontWeight(FontWeight.Medium)
            .fontColor(this.savedFlash ? '#8C8C8C' : '#2E5F43')
        }
        .height(32).constraintSize({ minWidth: 74 }).padding({ left: 12, right: 12 })
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.savedFlash ? '#F3F4F4' : '#ECFDF5').borderRadius(16)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('保存云端语音配置')
        .onClick((): void => { HapticService.confirm(); this.saveRemote(); })
      }
      .width('100%').alignItems(VerticalAlign.Center)

      Text(this.config.engine === 'deepseek'
        ? 'DeepSeek 语音只有「海星（女声）」和「暗潮（男声）」两个音色，语种按文本自动识别' +
          '（普通话/粤语/英/日/韩等 10 种），不支持语速调节，也没有自定义音色。' +
          'Key 可以直接用「服务商管理」里那把 DeepSeek Key。'
        : (this.config.engine === 'volcano'
          ? '火山引擎：控制台 → 语音合成 → 复制 App ID 与 Access Token，音色 ID 可在音色列表里查。'
          : (this.config.engine === 'aliyun'
            ? '阿里云：百炼控制台开通「通义千问 TTS」后创建 API Key 即可，音色用模型内置名称。'
            : 'OpenAI 兼容：任何实现 /audio/speech 的服务都行（如硅基流动），模型与音色按服务方文档填。')))
        .fontSize(uiFont(10)).fontColor('#B3B3B3').lineHeight(uiFont(16)).width('100%')
    }
    .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 14 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  voiceRow(v: VoiceOption) {
    Row({ space: 10 }) {
      Stack() {
        if (this.isVoiceSelected(v.id)) {
          Column().width(8).height(8).borderRadius(4).backgroundColor('#FFFFFF')
        }
      }
      .width(18).height(18).borderRadius(9)
      .backgroundColor(this.isVoiceSelected(v.id) ? '#10B981' : '#FFFFFF')
      .border({ width: 1.5, color: this.isVoiceSelected(v.id) ? '#10B981' : '#D6DAD8' })

      Column({ space: 2 }) {
        Text(v.name).fontSize(uiFont(13)).fontColor('#232323').fontFamily(this.interfaceFont)
        Text(v.note).fontSize(uiFont(10)).fontColor('#9A9A9A').maxLines(1)
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      if (this.downloading && v.id === String(VOICE_PERSON_MALE)) {
        Text(this.downloadPercent + '%').fontSize(uiFont(10)).fontColor('#059669').fontFamily(this.interfaceFont)
      }
    }
    .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
    .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
    .alignItems(VerticalAlign.Center)
    .accessibilityRole(AccessibilityRoleType.RADIO)
    .accessibilityText(v.name + '，' + v.note + (this.isVoiceSelected(v.id) ? '，已选中' : ''))
    .onClick((): void => { HapticService.tap(); this.pickVoice(v); })
  }

  private isVoiceSelected(id: string): boolean {
    if (this.config.engine === 'system') {
      return String(this.config.person) === id;
    }
    return this.config.voice === id;
  }

  private voices(): VoiceOption[] {
    return TtsService.voicesOf(this.config.engine);
  }

  /** 当前 voice 不在列表里 = 用户自己填的 ID（含克隆音色） */
  private isCustomVoice(): boolean {
    if (this.config.engine === 'system' || this.config.voice.length === 0) {
      return false;
    }
    for (const v of this.voices()) {
      if (v.id === this.config.voice) {
        return false;
      }
    }
    return true;
  }

  private async saveCustomVoice(): Promise<void> {
    const id: string = this.voiceDraft.trim();
    this.stopPreview();
    await this.save({
      engine: this.config.engine, autoSpeak: this.config.autoSpeak, person: this.config.person,
      speed: this.config.speed, voice: id, appId: this.appIdDraft.trim(), apiKey: this.keyDraft.trim(),
      baseUrl: this.config.baseUrl, model: this.config.model
    });
    if (id.length === 0) {
      this.toast('已清空自定义音色，请在上面重新选一个');
      return;
    }
    this.toast('已保存音色 ID，点「试听」确认服务商认不认这个 ID');
  }

  private showCloneInfo(): void {
    const who: string = this.config.engine === 'volcano' ? '火山引擎'
      : (this.config.engine === 'aliyun' ? '阿里云百炼' : '对应服务商');
    this.toast('克隆音色要先去' + who + '控制台开通「声音复刻」，训练完把音色 ID 填到上面的输入框');
  }

  @Builder
  customVoiceBlock() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text('自定义音色 ID').fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont)
        if (this.isCustomVoice()) {
          Text('使用中').fontSize(uiFont(10)).fontColor('#059669').fontFamily(this.interfaceFont)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .backgroundColor('#ECFDF5').borderRadius(8)
        }
      }
      .width('100%')

      Text('列表里没有的音色（包括自己克隆的）直接填 ID。克隆音色是账号下的一个独立 ID，' +
        '和预置音色平级，不会互相覆盖。')
        .fontSize(uiFont(10)).fontColor('#9A9A9A').lineHeight(uiFont(15)).width('100%')

      Row({ space: 8 }) {
        TextInput({ text: this.voiceDraft, placeholder: '如 zh_female_xxx_bigtts 或 VoiceId' })
          .height(36).fontSize(uiFont(12)).layoutWeight(1)
          .backgroundColor('#FFFFFF').borderRadius(9)
          .border({ width: 1, color: '#E5E5E5' }).padding({ left: 10, right: 10 })
          .onChange((v: string): void => {
            this.voiceDraft = v;
            this.savedFlash = false;
          })
        Row() {
          Text('使用').fontSize(uiFont(12)).fontColor('#2E5F43').fontFamily(this.interfaceFont).fontWeight(FontWeight.Medium)
        }
        .height(36).constraintSize({ minWidth: 56 }).padding({ left: 12, right: 12 })
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#ECFDF5').borderRadius(9)
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('使用这个自定义音色 ID')
        .onClick((): void => { HapticService.confirm(); this.saveCustomVoice(); })
      }
      .width('100%')

      Row({ space: 6 }) {
        Text('克隆我的声音').fontSize(uiFont(12)).fontColor('#2E5F43').fontFamily(this.interfaceFont)
        Text('需先在控制台开通声音复刻').fontSize(uiFont(10)).fontColor('#B3B3B3').layoutWeight(1)
        Text('怎么开通').fontSize(uiFont(11)).fontColor('#059669').fontFamily(this.interfaceFont)
      }
      .width('100%').height(30)
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText('克隆音色需要先在服务商控制台开通声音复刻')
      .onClick((): void => { HapticService.tap(); this.showCloneInfo(); })
    }
    .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: SETTING_CARD_GAP }) {
      // 引擎
      Column() {
        SettingsSectionTitle({ title: '语音引擎', accent: true })
        Text('默认本地离线：不联网、不花钱；切到云端音色更自然，需要自备 Key')
          .fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(16))
          .width('100%').padding({ left: 16, right: 16, bottom: 6 })
        ForEach(TTS_ENGINES, (e: TtsEngineInfo) => {
          this.engineRow(e)
          if (e.id !== TTS_ENGINES[TTS_ENGINES.length - 1].id) {
            SettingsDivider()
          }
        }, (e: TtsEngineInfo) => e.id + '_' + (this.config.engine === e.id ? '1' : '0'))

        if (this.config.engine !== 'system') {
          this.remoteConfig()
        }
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 音色
      Column() {
        SettingsSectionTitle({ title: '音色', accent: true })
        ForEach(this.voices(), (v: VoiceOption) => {
          this.voiceRow(v)
          if (v.id !== this.voices()[this.voices().length - 1].id) {
            SettingsDivider()
          }
        }, (v: VoiceOption) => this.config.engine + '_' + v.id + '_' + (this.isVoiceSelected(v.id) ? '1' : '0'))

        // 自定义 / 克隆音色：云端引擎才有意义（系统音色就那两个）。
        // DeepSeek 没有自定义音色（官方只有 stella/tide），不给入口，免得用户填了 ID 撞 400。
        if (this.config.engine !== 'system' && this.config.engine !== 'deepseek') {
          SettingsDivider()
          this.customVoiceBlock()
        }

        if (this.downloading) {
          Row({ space: 10 }) {
            Stack({ alignContent: Alignment.Start }) {
              Row().width('100%').height(4).borderRadius(2).backgroundColor('#EDEDED')
              Row().width(this.downloadPercent + '%').height(4).borderRadius(2).backgroundColor('#10B981')
            }
            .layoutWeight(1).height(4)
            Text(this.downloadPercent + '%')
              .fontSize(uiFont(11)).fontColor('#8C8C8C').width(36).textAlign(TextAlign.End)
          }
          .width('100%').padding({ left: 16, right: 16, bottom: 12 })
          .alignItems(VerticalAlign.Center)
        }

        SettingsDivider()
        Row({ space: 10 }) {
          Text('语速').fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont).flexShrink(0)
          Row() {
            this.speedPill('slow', '稍慢')
            this.speedPill('normal', '标准')
            this.speedPill('fast', '稍快')
          }
          .layoutWeight(1).justifyContent(FlexAlign.End)
        }
        .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
        .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
        .alignItems(VerticalAlign.Center)

        if (this.speedLocked()) {
          // 说清「为什么点了没反应」：不是坏了，是这家接口压根没有语速参数
          Text('DeepSeek 的两种音色都是自然语速，接口不支持调速。想要快慢可以换回系统音色。')
            .fontSize(uiFont(10)).fontColor('#B3B3B3').lineHeight(uiFont(15))
            .width('100%').padding({ left: 16, right: 16, bottom: 10 })
        }

        SettingsDivider()
        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text('试听').fontSize(uiFont(14)).fontColor('#232323').fontFamily(this.interfaceFont).lineHeight(uiFont(20))
            Text(this.stateText.length > 0 ? this.stateText : '用当前音色朗读一句示例')
              .fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(16)).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1).alignItems(HorizontalAlign.Start)

          Row() {
            Text(this.downloading ? '下载中' : (this.previewing ? '停止' : '试听'))
              .fontSize(uiFont(13)).fontWeight(FontWeight.Medium)
              .fontColor(this.downloading ? '#B3B3B3' : (this.previewing ? '#C0584A' : '#2E5F43'))
          }
          .height(36).constraintSize({ minWidth: 76 }).padding({ left: 14, right: 14 })
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.downloading ? '#F3F4F4' : (this.previewing ? '#FBEEEC' : '#ECFDF5'))
          .borderRadius(18)
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText(this.previewing ? '停止试听' : '试听当前音色')
          .onClick((): void => { HapticService.tap(); this.preview(); })
        }
        .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
        .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%').padding({ top: SETTING_CARD_PAD_V, bottom: SETTING_CARD_PAD_V })
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 播报行为
      Column() {
        Row({ space: 10 }) {
          Column({ space: 3 }) {
            Text('默认播报').fontSize(uiFont(14))
              .fontColor(this.config.engine === 'system' ? '#232323' : '#9A9A9A').lineHeight(uiFont(20))
            Text(this.config.engine === 'system'
              ? '仅系统内置语音可用：开启后每条回复生成完自动朗读'
              : '仅系统内置语音支持自动播报；云端音色请点喇叭')
              .fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(16))
          }
          .layoutWeight(1).alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.autoSpeakSwitch })
            .selectedColor('#10B981')
            .enabled(this.config.engine === 'system')
            .onChange((v: boolean): void => { HapticService.tap(); this.setAutoSpeak(v); })
        }
        .width('100%').constraintSize({ minHeight: SETTING_ROW_MIN_H })
        .padding({ left: 16, right: 16, top: SETTING_ROW_PAD_V, bottom: SETTING_ROW_PAD_V })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .backgroundColor('#FFFFFF').borderRadius(16)
      .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

      // 底部说明只留「云端统一…已准备好」这一句：上面那些「离线可用 / 要自己填 Key / 费用谁结算」
      // 在引擎行和音色行里已经各说了一遍，摆在这里只是重复，还把页面拉得更长。
      Text('云端统一 24kHz 采样率，长回复会分段合成、上一段还在播时下一段已经准备好。')
        .fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(18))
        .width('100%').padding({ left: 4, right: 4, top: 2 })
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  speedPill(id: string, label: string) {
    Row() {
      Text(label)
        .fontSize(uiFont(12)).maxLines(1)
        .fontWeight(!this.speedLocked() && this.speedId() === id ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.speedLocked() ? '#C4C4C4'
          : (this.speedId() === id ? '#2E5F43' : '#8C8C8C'))
    }
    .height(30).constraintSize({ minWidth: 54 }).padding({ left: 10, right: 10 })
    .justifyContent(FlexAlign.Center)
    .borderRadius(8)
    .backgroundColor(!this.speedLocked() && this.speedId() === id ? '#ECFDF5' : Color.Transparent)
    .accessibilityRole(AccessibilityRoleType.RADIO)
    .accessibilityText(label + (this.speedLocked() ? '，当前引擎不支持调速'
      : (this.speedId() === id ? '，已选中' : '')))
    .onClick((): void => {
      HapticService.tap();
      if (this.speedLocked()) {
        this.toast('DeepSeek 不支持调节语速，两种音色都是自然语速');
        return;
      }
      this.setSpeed(id);
    })
  }
}
