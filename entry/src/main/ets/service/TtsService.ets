import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { media } from '@kit.MediaKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppContext } from '../common/AppContext';
import { Logger } from '../common/Logger';
import { SpeechService } from './SpeechService';
import { PlainTextService } from './PlainTextService';
import { CloudStreamSynth, PcmPlayer, StreamVoice } from './CloudStream';
import { VoiceConfig, VoiceService, VOICE_PERSON_FEMALE } from './VoiceService';
import { ConfigService, LlmConfig } from './ConfigService';
import { ProviderDao } from '../data/ProviderDao';
import { Provider } from '../model/MemoryModel';

const TAG: string = 'TtsService';
const STORE_NAME: string = 'memorymate_tts';
/**
 * 各引擎自己的凭据键：Key 绝不能共用一格，否则切引擎就会串到别人的输入框里。
 * 用函数而不是 Record 字面量 —— ArkTS 不允许无类型的对象字面量。
 */
function credKeyOf(engine: string): string {
  if (engine === 'deepseek') { return 'cred_deepseek_key'; }
  if (engine === 'volcano') { return 'cred_volcano_key'; }
  if (engine === 'aliyun') { return 'cred_aliyun_key'; }
  if (engine === 'openai') { return 'cred_openai_key'; }
  return '';
}
const VOLCANO_APPID_KEY: string = 'cred_volcano_appId';
const CRED_MIGRATED_KEY: string = 'credV2Migrated';
/** 单次合成文本上限：再长的回复也没人一次听完，截断比失败好 */
/**
 * 单次朗读的总字数上限。超出不再"截断就完"，而是提示后读前 6000 字 ——
 * 一段 6000 字分成 25 段左右，边合成边播，不会让人干等。
 */
const SPEECH_MAX_CHARS: number = 6000;
/** 每段目标字数：约 20 秒，够长的句群又不会让首响等太久 */
const SPEECH_SEG: number = 240;
/** 边写边读时，模型一口气不带句号写到这个字数就先送出去读，免得一直没声 */
const STREAM_FORCE_CHARS: number = 120;
/**
 * 云端流式合成的门槛：文本超过这个字数才值得为它单开一条 WebSocket。
 * 短句用一次性 HTTP 更省事（对话文案通常就几十个字），流式的收益只在长文本的首包延迟。
 */
const WS_MIN_CHARS: number = 160;
/** 同时合成的段数（含正在播的那段）：2 段在飞，首响 ≈ 单段合成时间 */
const PREFETCH: number = 2;
/** 合成结果缓存条数：同一句话（点两次喇叭）不重复调接口、不重复计费 */
const CACHE_LIMIT: number = 8;

/**
 * 语音合成引擎。
 * system = 端侧 CoreSpeechKit（离线、零成本，默认）；
 * deepseek / volcano / aliyun / openai 是云端 API，需要各自的 Key。
 */
export interface TtsConfig {
  engine: string;     // system / deepseek / volcano / aliyun / openai
  autoSpeak: boolean; // 回复生成后自动朗读（默认关：语音外放要看场合）
  person: number;     // 系统音色（13 女 / 21 男）
  speed: number;      // 0.9 / 1.0 / 1.15（DeepSeek 不支持，仅其它云端生效）
  voice: string;      // 云端音色 id
  appId: string;      // 火山引擎 App ID
  apiKey: string;     // 火山 access token / 阿里 DashScope Key / OpenAI 兼容 Key / DeepSeek Key
  baseUrl: string;    // 仅 OpenAI 兼容：如 https://api.siliconflow.cn/v1
  model: string;      // 仅 OpenAI 兼容：tts-1 / FunAudioLLM/CosyVoice2-0.5B …
}

/** 一家云端引擎自己的凭据：按引擎分开存，互不串号 */
export interface TtsCreds {
  apiKey: string;
  appId: string;
}

/** 一家引擎的元信息，设置页按它渲染列表 */
export interface TtsEngineInfo {
  id: string;
  name: string;
  note: string;
  /** 需要用户填哪些字段：system 不需要，其它按位显示输入框 */
  needsAppId: boolean;
  needsBaseUrl: boolean;
  needsModel: boolean;
}

/** 可选音色 */
export interface VoiceOption {
  id: string;
  name: string;
  note: string;
}

export const TTS_ENGINES: TtsEngineInfo[] = [
  {
    id: 'system', name: '系统内置',
    note: '离线可用 · 不产生费用 · 默认',
    needsAppId: false, needsBaseUrl: false, needsModel: false
  },
  {
    id: 'deepseek', name: 'DeepSeek 云端',
    note: '两种音色 · 可复用对话 Key',
    needsAppId: false, needsBaseUrl: false, needsModel: false
  },
  {
    id: 'volcano', name: '火山引擎',
    note: '豆包语音 · 国内直连',
    needsAppId: true, needsBaseUrl: false, needsModel: false
  },
  {
    id: 'aliyun', name: '阿里云百炼',
    note: '千问 TTS · 国内直连',
    needsAppId: false, needsBaseUrl: false, needsModel: false
  },
  {
    id: 'openai', name: 'OpenAI 兼容',
    note: '任意 /audio/speech 接口',
    needsAppId: false, needsBaseUrl: true, needsModel: true
  }
];

export const SYSTEM_VOICES: VoiceOption[] = [
  { id: '13', name: '女声 · 灵小珊', note: '系统自带，离线可播' },
  { id: '21', name: '男声 · 凌飞哲', note: '首次使用需下载音色包' }
];

/**
 * DeepSeek 云端语音只有两个音色，官方文档原样（guides/tts「音色」一节）：
 * stella 海星（女声，默认）、tide 暗潮（男声）。
 * 文档里没有自定义音色、没有声音复刻、没有语速参数、也没有语种参数（按文本自动识别 10 种语言），
 * 所以这一栏就是全部，别在设置页给用户留「自定义音色 ID」的入口去撞 400。
 */
export const DEEPSEEK_VOICES: VoiceOption[] = [
  { id: 'stella', name: '海星', note: '女声 · 默认' },
  { id: 'tide', name: '暗潮', note: '男声' }
];

export const VOLCANO_VOICES: VoiceOption[] = [
  { id: 'zh_female_shuangkuaisisi_moon_bigtts', name: '爽快思思', note: '女声 · 干练清晰' },
  { id: 'zh_female_wanwanxiaohe_moon_bigtts', name: '湾湾小何', note: '女声 · 温柔' },
  { id: 'zh_female_mengyatou_uranus_bigtts', name: '萌丫头', note: '女声 · 可爱' },
  { id: 'zh_female_tiexinnvsheng_uranus_bigtts', name: '贴心女声', note: '女声 · 亲和' },
  { id: 'zh_female_jitangmei_uranus_bigtts', name: '鸡汤妹妹', note: '女声 · 治愈' },
  { id: 'zh_female_kailangjiejie_uranus_bigtts', name: '开朗姐姐', note: '女声 · 明亮' },
  { id: 'zh_female_linxiao_uranus_bigtts', name: '林潇', note: '女声 · 角色感' },
  { id: 'zh_female_lingling_uranus_bigtts', name: '玲玲姐姐', note: '女声 · 温柔' },
  { id: 'zh_male_jieshuonansheng_mars_bigtts', name: '解说男声', note: '男声 · 沉稳' },
  { id: 'zh_male_cixingjieshuonan_uranus_bigtts', name: '磁性解说', note: '男声 · 低沉' },
  { id: 'zh_male_liangsangmengzai_uranus_bigtts', name: '亮嗓萌仔', note: '男声 · 少年' },
  { id: 'zh_male_gaolengchenwen_uranus_bigtts', name: '高冷沉稳', note: '男声 · 冷静' },
  { id: 'zh_male_shenyeboke_uranus_bigtts', name: '深夜播客', note: '男声 · 电台' },
  { id: 'zh_male_kailangdidi_uranus_bigtts', name: '开朗弟弟', note: '男声 · 阳光' }
];

/** 阿里云 qwen-tts 的 voice 参数（官方英文名；Cherry/Serena/Ethan 的中文名是官方标注） */
export const ALIYUN_VOICES: VoiceOption[] = [
  { id: 'Cherry', name: '芊悦', note: '女声 · 阳光亲切' },
  { id: 'Serena', name: '苏瑶', note: '女声 · 温柔' },
  { id: 'Chelsie', name: 'Chelsie', note: '女声 · 二次元' },
  { id: 'Momo', name: 'Momo', note: '女声 · 俏皮' },
  { id: 'Vivian', name: 'Vivian', note: '女声 · 自信可爱' },
  { id: 'Maia', name: 'Maia', note: '女声 · 知性温柔' },
  { id: 'Ethan', name: '晨煦', note: '男声 · 北方口音' },
  { id: 'Moon', name: 'Moon', note: '男声 · 潇洒' },
  { id: 'Kai', name: 'Kai', note: '男声 · 舒缓' }
];

export const OPENAI_VOICES: VoiceOption[] = [
  { id: 'alloy', name: 'alloy', note: '中性' },
  { id: 'nova', name: 'nova', note: '女声 · 明快' },
  { id: 'onyx', name: 'onyx', note: '男声 · 低沉' },
  { id: 'shimmer', name: 'shimmer', note: '女声 · 轻柔' }
];

const DEFAULT_CONFIG: TtsConfig = {
  engine: 'system',
  autoSpeak: false,
  person: VOICE_PERSON_FEMALE,
  speed: 1.0,
  voice: '13',
  appId: '',
  apiKey: '',
  baseUrl: 'https://api.siliconflow.cn/v1',
  model: 'FunAudioLLM/CosyVoice2-0.5B'
};

/** 云端合成响应（字段全可选，脏数据不能崩） */
interface VolcanoApp {
  appid?: string;
  token?: string;
  cluster?: string;
}
interface VolcanoUser {
  uid?: string;
}
interface VolcanoAudio {
  voice_type?: string;
  encoding?: string;
  speed_ratio?: number;
  rate?: number;
}
interface VolcanoRequest {
  reqid?: string;
  text?: string;
  operation?: string;
}
interface VolcanoBody {
  app?: VolcanoApp;
  user?: VolcanoUser;
  audio?: VolcanoAudio;
  request?: VolcanoRequest;
}
interface VolcanoResp {
  code?: number;
  message?: string;
  data?: string;
}
interface AliyunAudioOut {
  url?: string;
  data?: string;
}
interface AliyunOutput {
  audio?: AliyunAudioOut;
}
interface AliyunInput {
  text?: string;
  voice?: string;
}
interface AliyunBody {
  model?: string;
  input?: AliyunInput;
}
interface AliyunResp {
  code?: string;
  message?: string;
  output?: AliyunOutput;
}

/** 播放中的句柄与文件描述符：AVPlayer 用 fd 播本地 mp3，必须成对释放 */
interface Playback {
  player: media.AVPlayer;
  fd: number;
}

export class TtsService {
  private static store: preferences.Preferences | undefined = undefined;
  private static seq: number = 0;
  static readonly VERSION_KEY: string = 'ttsVersion';
  /**
   * 自动播报开关的单一来源。
   *
   * 之前它只活在 preferences 里：点开关 → 写 preferences → 广播 VERSION_KEY →
   * 对话页 @Watch 异步 get() 回来再赋给 @State。只要这中间任何一趟 get() 读到的
   * engine 不是 'system'（读侧还做了强制归一），开关就被悄悄打回 false ——
   * 这就是「刚打开，过一会儿自己关了」。改成 AppStorage 同步绑定，读写都走它，
   * 异步重载不再有权改这个状态。
   */
  static readonly AUTO_SPEAK_KEY: string = 'ttsAutoSpeak';
  /** 进程内的权威开关值：UI 通过 AppStorage 读它，业务逻辑通过这里读它 */
  private static autoSpeakValue: boolean | undefined = undefined;

  /** 状态回调：'正在播报…' / ''（结束）—— 与 SpeechService.onState 语义一致 */
  onState: (state: string) => void = (): void => {};
  /** 一次性提示（Key 无效、额度用尽等） */
  onNotice: (text: string) => void = (): void => {};

  private core: SpeechService = new SpeechService();
  private playback: Playback | undefined = undefined;
  /** 合成轮次：点「停止」或开始下一句时自增，迟到的合成结果直接丢弃 */
  private epoch: number = 0;
  /** 已合成文件：key → 路径（同句重复播不必再花钱） */
  private cache: Map<string, string> = new Map<string, string>();
  private cacheOrder: string[] = [];
  private dirReady: boolean = false;
  /** 正在飞的 HTTP 请求：停止时要把它们真的掐掉，不然停了照样跑完并计费 */
  private inflight: Set<http.HttpRequest> = new Set<http.HttpRequest>();
  /** 本句用的引擎（播放失败时要判断该不该熔断） */
  private currentEngine: string = '';
  /** 云端连续失败次数：够两次就本次会话降级系统音色，别让每条回复都失败一遍 */
  private failStreak: number = 0;
  /** 已被熔断的云端引擎：本次会话内一律走系统音色 */
  private demotedEngine: string = '';
  /**
   * 「云端没配好，已用系统音色」只提示一次。
   * 自动播报开着的时候，如果每来一条回复都弹一次同样的提示，用户会被淹掉 ——
   * 而这时朗读其实是正常的（走系统音色），不需要反复解释。
   */
  private fallbackNoticed: boolean = false;

  // ---------- 边写边读（流式朗读） ----------
  /** 还没凑成整句的尾巴：等下一段 delta 补齐再送出去 */
  private streamBuf: string = '';
  /** 待朗读的句子队列 */
  private streamQueue: string[] = [];
  /** 流还没结束（模型还在写） */
  private streamOpen: boolean = false;
  private streamToken: number = 0;
  private streamRunning: boolean = false;
  private streamConfig: TtsConfig | undefined = undefined;
  /** 本轮流式是否至少成功起播过一句：用来判断要不要退回整段朗读 */
  private streamSpoke: boolean = false;
  /** 等「队列里又有句子了」的 drain 循环 */
  private itemWaiters: Array<() => void> = [];
  /** 等「端侧引擎这一句播完了」的 drain 循环 */
  private coreWaiters: Array<() => void> = [];
  /** play() 的收尾回调：stop() 时必须主动调，否则 drain 会永远挂在 await 上 */
  private playDone: (() => void) | undefined = undefined;
  /** 当前是否有声在播（UI 用它决定要不要把声波挂到刚入库的那条消息上） */
  private busy: boolean = false;
  /** 正在跑的流式合成/播放器：stop() 时要一起掐掉 */
  private streamSynth: CloudStreamSynth | undefined = undefined;
  private streamPlayer: PcmPlayer | undefined = undefined;

  constructor() {
    this.core.onState = (state: string): void => {
      if (state.length === 0) {
        // 端侧这一句真的播完了：唤醒在等它的流式队列
        this.wake(this.coreWaiters);
        this.coreWaiters = [];
      }
      this.emit(state);
    };
    this.core.onNotice = (text: string): void => { this.onNotice(text); };
  }

  /** 所有状态出口统一走这里：顺手把「有没有声在播」这个标记维护住 */
  private emit(state: string): void {
    this.busy = state.length > 0;
    this.onState(state);
  }

  /** 现在还有没有在播（自动播报把声波挂到刚入库的消息上之前要问一句） */
  isBusy(): boolean {
    return this.busy;
  }

  /** 本轮边写边读有没有真的起播过：没有就退回整段朗读 */
  streamDidSpeak(): boolean {
    return this.streamSpoke;
  }

  private wake(list: Array<() => void>): void {
    const pending: Array<() => void> = list.slice();
    list.length = 0;
    pending.forEach((f: () => void): void => { f(); });
  }

  static versionSeq(): number {
    return TtsService.seq;
  }

  private static async getStore(): Promise<preferences.Preferences> {
    if (!TtsService.store) {
      TtsService.store = await preferences.getPreferences(AppContext.get(), STORE_NAME);
    }
    return TtsService.store;
  }

  /** 取 URL 的主机名：服务商表里存的可能带 /v1，接口地址也一样，只比主机 */
  private static hostOf(url: string): string {
    return url.trim().replace(/^https?:\/\//i, '').split('/')[0].split(':')[0].toLowerCase();
  }

  /**
   * 这家云端引擎实际能用的 Key：自己填的优先；留空时复用「服务商管理」里同一家的 Key。
   *
   * 旧实现只翻 ConfigService 那一份单一配置，而应用早就是多服务商表了 ——
   * 用户在「服务商管理」里配的 Key 根本读不到，所以「自动复用」一直是摆设。
   * 现在按域名匹配：DeepSeek / 火山 / 阿里各自认自己的主机；OpenAI 兼容则认当前接口地址的主机，
   * 这样硅基流动之类的自定义服务也能复用。优先启用中的服务商，其次其它服务商，最后才是旧配置。
   */
  static async resolveKey(engine: string, typed: string, baseUrl: string = ''): Promise<string> {
    const t: string = typed.trim();
    if (t.length > 0) {
      return t;
    }
    const targets: string[] = [];
    if (engine === 'deepseek') {
      targets.push('api.deepseek.com');
    } else if (engine === 'volcano') {
      targets.push('openspeech.bytedance.com');
    } else if (engine === 'aliyun') {
      targets.push('dashscope.aliyuncs.com');
    } else if (engine === 'openai') {
      const host: string = TtsService.hostOf(baseUrl);
      if (host.length > 0) {
        targets.push(host);
      }
    }
    if (targets.length === 0) {
      return '';
    }
    try {
      const list: Provider[] = await new ProviderDao().listAll();
      for (const preferred of [true, false]) {
        for (const p of list) {
          if (p.isEnabled !== preferred || p.apiKey.trim().length === 0) {
            continue;
          }
          if (targets.indexOf(TtsService.hostOf(p.baseUrl)) >= 0) {
            return p.apiKey.trim();
          }
        }
      }
      // 老版本只有一个 LLM 配置时留下的路径，仍保底认一次
      const llm: LlmConfig = await ConfigService.getLlmConfig();
      if (llm.apiKey.trim().length > 0 && targets.indexOf(TtsService.hostOf(llm.endpoint)) >= 0) {
        return llm.apiKey.trim();
      }
    } catch (e) {
      Logger.warn(TAG, '复用服务商 Key 失败：' + (e as Error).message);
    }
    return '';
  }

  /** 老版本所有引擎共用一格 apiKey：一次性搬到「当前启用的引擎」名下，之后各存各的 */
  private static async migrateCreds(s: preferences.Preferences): Promise<void> {
    const done: boolean = await s.get(CRED_MIGRATED_KEY, false) as boolean;
    if (done) {
      return;
    }
    const engine: string = await s.get('engine', DEFAULT_CONFIG.engine) as string;
    const legacyKey: string = await s.get('apiKey', '') as string;
    const legacyApp: string = await s.get('appId', '') as string;
    const keyField: string = credKeyOf(engine);
    if (keyField.length > 0 && legacyKey.trim().length > 0) {
      await s.put(keyField, legacyKey.trim());
    }
    if (engine === 'volcano' && legacyApp.trim().length > 0) {
      await s.put(VOLCANO_APPID_KEY, legacyApp.trim());
    }
    await s.put(CRED_MIGRATED_KEY, true);
    await s.flush();
    Logger.info(TAG, '云端语音凭据已迁移为按引擎分开保存');
  }

  /** 读某一家引擎自己的凭据（切换引擎时用它回填输入框，绝不拿别家的来填） */
  static async credsOf(engine: string): Promise<TtsCreds> {
    const s: preferences.Preferences = await TtsService.getStore();
    await TtsService.migrateCreds(s);
    const keyField: string = credKeyOf(engine);
    const apiKey: string = keyField.length > 0 ? await s.get(keyField, '') as string : '';
    const appId: string = engine === 'volcano' ? await s.get(VOLCANO_APPID_KEY, '') as string : '';
    return { apiKey: apiKey, appId: appId };
  }

  /**
   * 只存某一家引擎的凭据，不动其它引擎、也不广播版本变化。
   * 设置页边输边存走这条路：切到系统内置再切回来，刚刚填的 Key 还在。
   */
  static async saveCreds(engine: string, apiKey: string, appId: string): Promise<void> {
    const s: preferences.Preferences = await TtsService.getStore();
    await TtsService.migrateCreds(s);
    const keyField: string = credKeyOf(engine);
    if (keyField.length > 0) {
      await s.put(keyField, apiKey.trim());
    }
    if (engine === 'volcano') {
      await s.put(VOLCANO_APPID_KEY, appId.trim());
    }
    await s.flush();
  }

  static async get(): Promise<TtsConfig> {
    const s: preferences.Preferences = await TtsService.getStore();
    await TtsService.migrateCreds(s);
    const voice: VoiceConfig = await VoiceService.get();
    const engine: string = await s.get('engine', DEFAULT_CONFIG.engine) as string;
    // 开关以进程内权威值为准（冷启动首次从 preferences 取）：
    // 若仍每次以 preferences 为准，一趟迟到的 save()（带旧 config）就能把刚打开的开关读回 false。
    if (TtsService.autoSpeakValue === undefined) {
      TtsService.autoSpeakValue = await s.get('autoSpeak', DEFAULT_CONFIG.autoSpeak) as boolean;
      // 冷启动把真实值推给 UI：@StorageLink 默认 false，不推的话开关显示是关的、实际是开的
      AppStorage.setOrCreate(TtsService.AUTO_SPEAK_KEY, TtsService.autoSpeakValue);
    }
    const storedAutoSpeak: boolean = TtsService.autoSpeakValue;
    const person: number = await s.get('person', voice.person) as number;
    const speed: number = await s.get('speed', voice.speed) as number;
    const voiceId: string = await s.get('voice', DEFAULT_CONFIG.voice) as string;
    const rawBase: string = await s.get('baseUrl', DEFAULT_CONFIG.baseUrl) as string;
    const baseUrl: string = rawBase.length > 0 ? rawBase : DEFAULT_CONFIG.baseUrl;
    const model: string = await s.get('model', DEFAULT_CONFIG.model) as string;
    const resolvedEngine: string = engine.length > 0 ? engine : DEFAULT_CONFIG.engine;
    const creds: TtsCreds = await TtsService.credsOf(resolvedEngine);
    // 自动播报是否可用由界面开关的 enabled 决定（云端引擎会置灰、写入时也会归一），
    // 读取这里不再二次归 false —— 那正是「系统语音打开后又被莫名关掉」的元凶。
    const autoSpeak: boolean = storedAutoSpeak;
    // 读的时候就把复用 Key 补好：ChatView 的 isReady 是同步判断，
    // 不在这一层补齐，用户明明在服务商管理里配过，也会被判成「没配好」。
    // 补的是返回值，不写回存储 —— 服务商换了 Key，下次读自动跟着换。
    const apiKey: string = resolvedEngine === 'system' ? ''
      : (creds.apiKey.trim().length > 0 ? creds.apiKey
        : await TtsService.resolveKey(resolvedEngine, '', baseUrl));
    return {
      engine: resolvedEngine,
      autoSpeak: autoSpeak,
      person: person,
      speed: speed,
      voice: voiceId,
      appId: creds.appId,
      apiKey: apiKey,
      baseUrl: baseUrl,
      model: model.length > 0 ? model : DEFAULT_CONFIG.model
    };
  }

  static async save(config: TtsConfig): Promise<void> {
    const s: preferences.Preferences = await TtsService.getStore();
    await TtsService.migrateCreds(s);
    // 切到云端时关掉自动播报，切回系统时不擅自改开关（尊重用户当前的选择）。
    // 新值同步进 AppStorage：这样对话页的 @StorageLink 立刻跟上，不需要等一趟异步 get()。
    const wanted: boolean = TtsService.autoSpeakValue !== undefined
      ? TtsService.autoSpeakValue : config.autoSpeak;
    const autoSpeak: boolean = config.engine === 'system' ? wanted : false;
    TtsService.autoSpeakValue = autoSpeak;
    await s.put('autoSpeak', autoSpeak);
    AppStorage.setOrCreate(TtsService.AUTO_SPEAK_KEY, autoSpeak);
    await s.put('engine', config.engine);
    await s.put('person', config.person);
    await s.put('speed', config.speed);
    await s.put('voice', config.voice);
    await s.put('appId', config.appId.trim());
    await s.put('apiKey', config.apiKey.trim());
    await s.put('baseUrl', config.baseUrl);
    await s.put('model', config.model);
    const keyField: string = credKeyOf(config.engine);
    if (keyField.length > 0) {
      await s.put(keyField, config.apiKey.trim());
    }
    if (config.engine === 'volcano') {
      await s.put(VOLCANO_APPID_KEY, config.appId.trim());
    }
    await s.flush();
    // 系统音色与语速同时写回 VoiceService：端侧引擎读的是那一份，两边不能各存一套
    await VoiceService.save({ person: config.person, speed: config.speed });
    TtsService.seq++;
    AppStorage.setOrCreate(TtsService.VERSION_KEY, Date.now());
  }

  /** 只切「自动播报」，不动其它字段；云端引擎一律拒绝开启 */
  static async setAutoSpeak(on: boolean): Promise<void> {
    const s: preferences.Preferences = await TtsService.getStore();
    const engine: string = await s.get('engine', DEFAULT_CONFIG.engine) as string;
    const accepted: boolean = engine === 'system' ? on : false;
    TtsService.autoSpeakValue = accepted;
    await s.put('autoSpeak', accepted);
    await s.flush();
    // 先写同步源，再广播：任何 @Watch 读到的都是新值，不会再拿旧值把它盖回去
    AppStorage.setOrCreate(TtsService.AUTO_SPEAK_KEY, accepted);
    TtsService.seq++;
    AppStorage.setOrCreate(TtsService.VERSION_KEY, Date.now());
  }

  static engineOf(id: string): TtsEngineInfo {
    for (const e of TTS_ENGINES) {
      if (e.id === id) {
        return e;
      }
    }
    return TTS_ENGINES[0];
  }

  static voicesOf(engine: string): VoiceOption[] {
    if (engine === 'deepseek') {
      return DEEPSEEK_VOICES;
    }
    if (engine === 'volcano') {
      return VOLCANO_VOICES;
    }
    if (engine === 'aliyun') {
      return ALIYUN_VOICES;
    }
    if (engine === 'openai') {
      return OPENAI_VOICES;
    }
    return SYSTEM_VOICES;
  }

  /** 这一套配置现在能不能出声：系统引擎永远可用，云端要看各自的必填项 */
  static isReady(config: TtsConfig): boolean {
    if (config.engine === 'system') {
      return true;
    }
    if (config.engine === 'deepseek') {
      return config.apiKey.trim().length > 0;
    }
    if (config.engine === 'volcano') {
      return config.appId.trim().length > 0 && config.apiKey.trim().length > 0;
    }
    if (config.engine === 'aliyun') {
      return config.apiKey.trim().length > 0;
    }
    if (config.engine === 'openai') {
      return config.apiKey.trim().length > 0 && config.baseUrl.trim().length > 0;
    }
    return false;
  }

  /**
   * 打开「自动播报」前的自检。返回空串 = 可以放心开；否则返回一句给用户看的原因。
   *
   * 只在**打开开关时**跑一次，不要每条回复都检：
   * 系统引擎离线零成本，直接放行；云端才需要确认 Key 真的能用 ——
   * 合成一句两个字就能把「Key 无效 / 服务没开通 / 额度用尽」拦在这里，
   * 而不是等用户听完一整段才发现没声。
   */
  async preflight(): Promise<string> {
    let config: TtsConfig;
    try {
      config = await TtsService.get();
    } catch (e) {
      return '读取语音配置失败：' + (e as Error).message;
    }
    if (config.engine === 'system') {
      return '';
    }
    const name: string = TtsService.engineOf(config.engine).name;
    if (!TtsService.isReady(config)) {
      return name + '还没配置好，先去「设置 → 播放音色」填好再开自动播报';
    }
    if (this.demotedEngine === config.engine) {
      return name + '刚才连续失败，已临时改用系统音色；修好后再开自动播报';
    }
    try {
      await this.synthesize('你好', config, this.epoch);
      return '';
    } catch (e) {
      return name + '自检没通过：' + (e as Error).message;
    }
  }

  /**
   * 开始流式朗读（边写边读）：之后用 feed() 送增量文本，finish() 收尾。
   *
   * 与 speak() 互斥 —— 调用时会打断正在播的那一句。
   * 首响从「整条回复生成完」提前到「第一句写完」，这是自动播报体验最大的一步。
   */
  startStream(): void {
    this.stop();
    this.streamBuf = '';
    this.streamQueue = [];
    this.streamOpen = true;
    this.streamRunning = false;
    this.streamToken = this.epoch;
    this.streamConfig = undefined;
    this.streamSpoke = false;
    this.emit('正在播报…');
    // 配置异步读，读到再开跑；这期间 feed() 进来的句子先在队列里排队
    TtsService.get().then((c: TtsConfig): void => {
      if (!this.streamOpen || this.streamToken !== this.epoch) {
        return;
      }
      this.streamConfig = c;
      this.currentEngine = c.engine;
      this.pump();
    }).catch((e: Error): void => {
      Logger.warn(TAG, '读取语音配置失败：' + e.message);
      this.streamOpen = false;
      this.emit('');
    });
  }

  /**
   * 送一段增量文本。写完的句子立刻进队列去合成朗读，没写完的留在缓冲里等下一段。
   * 句子切在句末标点上：太碎会每句重新起音、语气断裂；太大又会把首响拖慢。
   */
  feed(text: string): void {
    if (!this.streamOpen || text.length === 0) {
      return;
    }
    this.streamBuf += text;
    let cut: number = -1;
    for (let i: number = 0; i < this.streamBuf.length; i++) {
      const ch: string = this.streamBuf.charAt(i);
      if (ch === '。' || ch === '！' || ch === '？' || ch === '；' || ch === '\n') {
        cut = i;
      }
    }
    if (cut >= 0) {
      this.pushSentence(this.streamBuf.substring(0, cut + 1));
      this.streamBuf = this.streamBuf.substring(cut + 1);
    }
    // 模型偶尔一口气写一百多字不带句号：憋着不送会一直没声，到上限就先读出来
    if (this.streamBuf.length >= STREAM_FORCE_CHARS) {
      this.pushSentence(this.streamBuf);
      this.streamBuf = '';
    }
    this.wake(this.itemWaiters);
    this.pump();
  }

  /** 模型写完了：把尾巴送出去，队列播完就收状态 */
  finish(): void {
    if (!this.streamOpen) {
      return;
    }
    this.streamOpen = false;
    if (this.streamBuf.trim().length > 0) {
      this.pushSentence(this.streamBuf);
      this.streamBuf = '';
    }
    this.wake(this.itemWaiters);
    this.pump();
  }

  private pushSentence(raw: string): void {
    const clean: string = PlainTextService.forSpeech(raw);
    if (clean.trim().length > 0) {
      this.streamQueue.push(clean);
    }
  }

  private pump(): void {
    if (this.streamRunning || this.streamConfig === undefined) {
      return;
    }
    if (this.streamToken !== this.epoch) {
      return;
    }
    const token: number = this.streamToken;
    this.streamRunning = true;
    this.drain(token).then((): void => {
      this.streamRunning = false;
    }).catch((e: Error): void => {
      this.streamRunning = false;
      Logger.warn(TAG, '流式朗读异常：' + e.message);
      this.emit('');
    });
  }

  /** 顺序消费句子队列；队列空了但流还没结束就原地等 feed() 再来 */
  private async drain(token: number): Promise<void> {
    const config: TtsConfig | undefined = this.streamConfig;
    if (config === undefined) {
      return;
    }
    const demoted: boolean = config.engine !== 'system' && this.demotedEngine === config.engine;
    if (config.engine === 'system' || !TtsService.isReady(config) || demoted) {
      await this.drainCore(token);
      return;
    }
    await this.drainCloud(config, token);
  }

  /** 端侧引擎：一句播完再送下一句（引擎自己会排队，但我们要的是「上一句完了才给下一句」） */
  private async drainCore(token: number): Promise<void> {
    while (true) {
      if (token !== this.epoch) {
        return;
      }
      const item: string | undefined = this.streamQueue.shift();
      if (item === undefined) {
        if (!this.streamOpen) {
          this.emit('');
          return;
        }
        await this.waitItem();
        continue;
      }
      try {
        this.streamSpoke = true;
        await this.core.speak(item);
      } catch (e) {
        this.streamSpoke = false;
        this.noteFailure((e as Error).message);
        this.emit('');
        return;
      }
      await this.waitCore();
    }
  }

  /** 云端：播这一句的同时下一句已经在合成，句间几乎无缝 */
  private async drainCloud(config: TtsConfig, token: number): Promise<void> {
    let head: Promise<string> | undefined = undefined;
    while (true) {
      if (token !== this.epoch) {
        return;
      }
      if (this.streamQueue.length === 0) {
        if (!this.streamOpen) {
          this.emit('');
          return;
        }
        await this.waitItem();
        continue;
      }
      if (head === undefined) {
        // 够长的句子优先走流式：边合成边播；没走成就放回队列走老路
        const first: string | undefined = this.streamQueue[0];
        if (first !== undefined && first.length >= WS_MIN_CHARS) {
          this.streamQueue.shift();
          const ok: boolean = await this.tryCloudStream(first, config, token);
          if (token !== this.epoch) {
            return;
          }
          if (ok) {
            continue;
          }
          this.streamQueue.unshift(first);
        }
        head = TtsService.guard(this.synthesize(this.streamQueue[0], config, token));
      }
      const job: Promise<string> = head;
      this.streamQueue.shift();
      head = undefined;
      // 播这一句的同时，下一句已经在合成了：句间几乎无缝
      if (this.streamQueue.length > 0) {
        head = TtsService.guard(this.synthesize(this.streamQueue[0], config, token));
      }
      const path: string = await job;
      if (token !== this.epoch) {
        return;
      }
      if (path.startsWith('ERR:')) {
        this.noteFailure(path.substring(4));
        this.emit('');
        return;
      }
      this.failStreak = 0;
      await this.playAsync(path.startsWith('http') ? path : 'file://' + path, token);
    }
  }

  private waitItem(): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      this.itemWaiters.push(resolve);
    });
  }

  private waitCore(): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      this.coreWaiters.push(resolve);
    });
  }

  private playAsync(url: string, token: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      this.play(url, resolve, token);
    });
  }

  /** 朗读一段文字。立即返回；结束由 onState('') 通知（与端侧引擎一致）。 */
  async speak(text: string): Promise<void> {
    // 手动喇叭 / 试听进来：把边写边读那套队列收掉，两条路径不能同时出声
    this.resetStream();
    // 清洗收口在这里：手动喇叭、自动播报、试听三条路径共用，
    // 谁也不用记得先转一遍。Markdown 符号 / emoji / 代码块由 PlainTextService 处理
    const clean: string = PlainTextService.forSpeech(text);
    if (clean.length === 0) {
      // 整条回复只有代码或公式：必须回收状态，否则喇叭图标会一直停在"播放中"
      this.emit('');
      this.onNotice('这条回复主要是代码或公式，已跳过朗读');
      return;
    }
    const tooLong: boolean = clean.length > SPEECH_MAX_CHARS;
    const body: string = tooLong ? clean.substring(0, SPEECH_MAX_CHARS) : clean;
    const config: TtsConfig = await TtsService.get();
    // 上一句还在播就先停（不调 stop()，避免它顺手把 onState 清成空、UI 闪一下）
    this.core.stopSpeak();
    this.releasePlayer();
    this.abortInflight();
    this.epoch++;
    const token: number = this.epoch;
    this.currentEngine = config.engine;

    if (tooLong) {
      this.onNotice('内容较长，先读前 ' + String(SPEECH_MAX_CHARS) + ' 字');
    }

    // 熔断后的云端引擎本次会话一律走系统音色
    const demoted: boolean = config.engine !== 'system' && this.demotedEngine === config.engine;
    if (config.engine === 'system' || !TtsService.isReady(config) || demoted) {
      if (config.engine !== 'system' && !demoted && !this.fallbackNoticed) {
        this.fallbackNoticed = true;
        this.onNotice(TtsService.engineOf(config.engine).name + '还没配置好，已用系统音色朗读');
      }
      try {
        this.emit('正在播报…');
        await this.core.speak(body);
      } catch (e) {
        // 引擎建不起来（音色包损坏等）：把状态收回去，否则喇叭会一直停在"播放中"
        this.emit('');
        throw e as Error;
      }
      return;
    }

    // 云端长文本：先试流式（边合成边播，首包到了就出声）；没走成再回落分段合成。
    this.emit('正在播报…');
    if (await this.tryCloudStream(body, config, token)) {
      this.emit('');
      return;
    }
    if (token !== this.epoch) {
      return;
    }

    // 云端：分段 + 预取。第一段合成完立刻播，同时后台在合成第二、三段，
    // 播完一段无缝接下一段 —— 长回复不用先干等十几秒才出声。
    const segs: string[] = TtsService.segment(body);
    this.emit(segs.length > 1 ? '正在分段合成…' : '正在合成…');
    const prefetch: Map<number, Promise<string>> = new Map<number, Promise<string>>();
    const head: number = Math.min(PREFETCH, segs.length);
    for (let i: number = 0; i < head; i++) {
      prefetch.set(i, TtsService.guard(this.synthesize(segs[i], config, token)));
    }
    this.startQueue(segs, config, token, prefetch);
  }

  /**
   * 顺序播放队列。不用 Promise 串行 await：AVPlayer 的完成是事件回调，
   * 用「播完调 step」的递归比每次包一层 Promise 更直白，也更好中断。
   * token 一变（用户点停止 / 开始读下一句）整条队列立刻作废。
   */
  private startQueue(segs: string[], config: TtsConfig, token: number,
    prefetch: Map<number, Promise<string>>): void {
    let cursor: number = 0;
    const step = (): void => {
      if (token !== this.epoch) {
        return;
      }
      if (cursor >= segs.length) {
        this.emit('');
        return;
      }
      const i: number = cursor;
      cursor++;
      // 补一段预取，始终保持 PREFETCH 段在飞
      const next: number = i + PREFETCH;
      if (next < segs.length && prefetch.get(next) === undefined) {
        prefetch.set(next, TtsService.guard(this.synthesize(segs[next], config, token)));
      }
      let job: Promise<string> | undefined = prefetch.get(i);
      if (job === undefined) {
        job = TtsService.guard(this.synthesize(segs[i], config, token));
      }
      prefetch.delete(i);
      job.then((path: string): void => {
        if (token !== this.epoch) {
          return;
        }
        if (path.startsWith('ERR:')) {
          Logger.warn(TAG, '分段合成失败：' + path.substring(4));
          this.noteFailure(path.substring(4));
          this.emit('');
          this.epoch++; // 后面的段也没必要再合成
          return;
        }
        this.failStreak = 0;
        this.play(path.startsWith('http') ? path : 'file://' + path, step, token);
      });
    };
    step();
  }

  /**
   * 云端失败记账：同一引擎连着挂两次就本次会话降级系统音色。
   * 不熔断的话，用户开了自动播报之后每一条回复都会失败一次，
   * 满屏 Toast 却不知道该去哪儿修。
   */
  private noteFailure(reason: string): void {
    this.failStreak++;
    const engine: string = this.currentEngine;
    if (engine.length === 0 || engine === 'system' || this.failStreak < 2) {
      this.onNotice(reason);
      return;
    }
    this.demotedEngine = engine;
    this.onNotice(TtsService.engineOf(engine).name + '连续失败，已临时改用系统音色（' + reason + '）');
  }

  /** 停止时把还在飞的合成请求真的掐掉：不然停了照样跑完并计费 */
  private abortInflight(): void {
    if (this.inflight.size === 0) {
      return;
    }
    this.inflight.forEach((req: http.HttpRequest): void => {
      try {
        req.destroy();
      } catch (e) {
        Logger.debug(TAG, '中断合成请求失败（可忽略）');
      }
    });
    this.inflight.clear();
  }

  /** 预取的 Promise 必须自带 catch：用户中途停止时它可能永远没人 await */
  private static guard(p: Promise<string>): Promise<string> {
    return p.catch((e: Error): string => 'ERR:' + e.message);
  }

  /**
   * 按句切段：先切句末标点，再聚合成 SPEECH_SEG 左右的段。
   * 单句超长（模型偶尔一口气写两百字不带句号）时先按逗号拆，实在不行才硬切 ——
   * 硬切只作为最后的兜底，宁可切在词中间，也不能把一整段几百字塞给接口。
   */
  private static segment(text: string): string[] {
    if (text.length <= SPEECH_SEG) {
      return [text];
    }
    const sentences: string[] = [];
    let cur: string = '';
    for (let i: number = 0; i < text.length; i++) {
      const ch: string = text.charAt(i);
      cur += ch;
      if (ch === '。' || ch === '！' || ch === '？' || ch === '；' || ch === '\n') {
        sentences.push(cur);
        cur = '';
      }
    }
    if (cur.length > 0) {
      sentences.push(cur);
    }
    const out: string[] = [];
    let buf: string = '';
    for (const s of sentences) {
      if (s.length > SPEECH_SEG) {
        if (buf.length > 0) {
          out.push(buf);
          buf = '';
        }
        for (const piece of TtsService.splitLong(s)) {
          out.push(piece);
        }
        continue;
      }
      if (buf.length > 0 && buf.length + s.length > SPEECH_SEG) {
        out.push(buf);
        buf = '';
      }
      buf += s;
    }
    if (buf.trim().length > 0) {
      out.push(buf);
    }
    return out.length > 0 ? out : [text];
  }

  private static splitLong(s: string): string[] {
    const clauses: string[] = [];
    let cur: string = '';
    for (let i: number = 0; i < s.length; i++) {
      const ch: string = s.charAt(i);
      cur += ch;
      if (ch === '，' || ch === '、' || ch === '：' || ch === ',') {
        clauses.push(cur);
        cur = '';
      }
    }
    if (cur.length > 0) {
      clauses.push(cur);
    }
    const out: string[] = [];
    let buf: string = '';
    for (const c of clauses) {
      if (c.length > SPEECH_SEG) {
        if (buf.length > 0) {
          out.push(buf);
          buf = '';
        }
        for (let k: number = 0; k < c.length; k += SPEECH_SEG) {
          out.push(c.substring(k, k + SPEECH_SEG));
        }
        continue;
      }
      if (buf.length > 0 && buf.length + c.length > SPEECH_SEG) {
        out.push(buf);
        buf = '';
      }
      buf += c;
    }
    if (buf.length > 0) {
      out.push(buf);
    }
    return out.length > 0 ? out : [s];
  }

  /** 停止播报（合成中也能停：epoch 一变，返回的结果直接丢弃；in-flight 请求直接掐掉） */
  stop(): void {
    this.epoch++;
    this.core.stopSpeak();
    this.releasePlayer();
    this.abortInflight();
    this.resetStream();
    this.emit('');
  }

  /**
   * 收掉边写边读那套队列，并把所有在 await 的循环叫醒 ——
   * 不叫醒的话 drain 会永远挂在那儿，streamRunning 一直是 true，之后再也起不来。
   */
  private resetStream(): void {
    this.streamOpen = false;
    this.streamBuf = '';
    this.streamQueue = [];
    this.wake(this.itemWaiters);
    this.wake(this.coreWaiters);
    const done: (() => void) | undefined = this.playDone;
    this.playDone = undefined;
    if (done !== undefined) {
      done();
    }
    this.abortCloudStream();
  }

  /** 掐掉正在跑的云端流式（WebSocket + 实时播放器） */
  private abortCloudStream(): void {
    const synth: CloudStreamSynth | undefined = this.streamSynth;
    this.streamSynth = undefined;
    if (synth !== undefined) {
      synth.abort();
    }
    const player: PcmPlayer | undefined = this.streamPlayer;
    this.streamPlayer = undefined;
    if (player !== undefined) {
      player.stop().catch((e: Error): void => {
        Logger.debug(TAG, '停止流式播放器失败（可忽略）');
      });
    }
  }

  /**
   * 尝试用云端流式合成 + 边收边播读一段话。
   * 返回 true = 这段已经读完了；返回 false = 没走成（不支持 / 失败），
   * 调用方应当回落到原来的「整段合成再播」路径 —— 最坏情况就是和现在一样。
   */
  private async tryCloudStream(text: string, config: TtsConfig, token: number): Promise<boolean> {
    if (config.engine !== 'volcano' || text.length < WS_MIN_CHARS) {
      return false;
    }
    const player: PcmPlayer = new PcmPlayer();
    const synth: CloudStreamSynth = new CloudStreamSynth();
    this.streamPlayer = player;
    this.streamSynth = synth;
    const voice: StreamVoice = {
      appId: config.appId,
      apiKey: config.apiKey,
      voice: config.voice,
      speed: config.speed
    };
    try {
      await player.start();
      await synth.run(voice, text, (pcm: ArrayBuffer): void => {
        if (token === this.epoch) {
          player.push(pcm);
        }
      }, (): boolean => token !== this.epoch);
      player.finish();
      await player.waitDrained();
      this.failStreak = 0;
      return token === this.epoch;
    } catch (e) {
      Logger.warn(TAG, '云端流式失败，回落整段合成：' + (e as Error).message);
      return false;
    } finally {
      this.streamSynth = undefined;
      this.streamPlayer = undefined;
      player.stop().catch((e: Error): void => {
        Logger.debug(TAG, '收尾流式播放器失败（可忽略）');
      });
    }
  }

  release(): void {
    this.stop();
    this.core.release();
    this.cache.clear();
    this.cacheOrder = [];
  }

  // ---------- 合成 ----------

  private async synthesize(text: string, config: TtsConfig, token: number): Promise<string> {
    const key: string = config.engine + '|' + config.voice + '|' + String(config.speed) + '|' + TtsService.hash(text);
    const cached: string | undefined = this.cache.get(key);
    if (cached !== undefined) {
      return cached;
    }
    let path: string = '';
    if (config.engine === 'deepseek') {
      path = await this.synthDeepseek(text, config);
    } else if (config.engine === 'volcano') {
      path = await this.synthVolcano(text, config);
    } else if (config.engine === 'aliyun') {
      path = await this.synthAliyun(text, config);
    } else {
      path = await this.synthOpenAi(text, config);
    }
    if (token !== this.epoch) {
      return path;
    }
    this.putCache(key, path);
    return path;
  }

  /**
   * DeepSeek 云端 TTS：POST https://api.deepseek.com/v1/tools/tts，响应体直接是 WAV 字节。
   *
   * 文档里的硬约束都在这里落好：
   * - 只有 stella / tide 两个 voice_id，别的值会是 400；
   * - 单次最多 10,000 个「计费字符」（汉字算 2）且请求体 ≤ 64 KiB —— 我们按 240 字分段，
   *   离上限很远，所以不做额外截断；
   * - 不支持语速调节（所以 TtsConfig.speed 在这里被忽略，UI 上也说明了）；
   * - 400 可能是内容审核（Content Exists Risk），把响应体里的 message 带出来，
   *   比只报一个状态码有用得多；429 是并发超限（账号 50 个），503/504 可重试。
   */
  private async synthDeepseek(text: string, config: TtsConfig): Promise<string> {
    const key: string = await TtsService.resolveKey('deepseek', config.apiKey);
    if (key.length === 0) {
      throw new Error('没有可用的 DeepSeek Key：去「服务商管理」配一个 DeepSeek，或在这里直接填');
    }
    const voice: string = config.voice === 'tide' ? 'tide' : 'stella';
    const body: string = JSON.stringify({
      text: text,
      voice_id: voice,
      format: 'wav',
      // 我们送进来的已经是朗读稿，再让服务端剥一次 Markdown 是白做的双保险，但不会出错；
      // 关掉反而担心哪天有调用点忘了先清洗，所以保持默认 true。
      filter_markdown: true
    });
    const req: http.HttpRequest = http.createHttp();
    this.inflight.add(req);
    try {
      const resp: http.HttpResponse = await req.request('https://api.deepseek.com/v1/tools/tts', {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ' + key
        },
        extraData: body,
        connectTimeout: 10000,
        // 一段 240 字的 WAV 通常几百 KB，60 秒足够；比整段合成超时更早放弃，避免用户干等
        readTimeout: 60000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      });
      const buf: ArrayBuffer = resp.result as ArrayBuffer;
      if (resp.responseCode !== 200) {
        throw new Error('DeepSeek 语音 HTTP ' + String(resp.responseCode) +
          TtsService.httpDetail(buf) + TtsService.deepseekHint(resp.responseCode));
      }
      if (buf.byteLength === 0) {
        throw new Error('DeepSeek 语音没有返回音频');
      }
      return this.writeAudio(buf, 'wav');
    } finally {
      this.inflight.delete(req);
      req.destroy();
    }
  }

  /** 失败响应是 JSON，但我们在 ARRAY_BUFFER 模式下只能拿到字节：解出来取 message */
  private static httpDetail(buf: ArrayBuffer): string {
    if (buf === undefined || buf.byteLength === 0) {
      return '';
    }
    try {
      const text: string = util.TextDecoder.create('utf-8')
        .decodeToString(new Uint8Array(buf.slice(0, 2048)));
      const hit: RegExpExecArray | null = /"message"\s*:\s*"([^"]{1,120})"/.exec(text);
      if (hit !== null) {
        return '：' + hit[1];
      }
    } catch (e) {
      Logger.debug(TAG, '解析语音错误响应失败（可忽略）');
    }
    return '';
  }

  /** 把文档里的状态码翻成一句人话，用户知道下一步该干什么 */
  private static deepseekHint(code: number): string {
    if (code === 400) {
      return '（文本为空或未通过内容审核）';
    }
    if (code === 401 || code === 403) {
      return '（Key 无效或没有该服务的权限）';
    }
    if (code === 429) {
      return '（并发太多，稍等再试）';
    }
    if (code === 503 || code === 504) {
      return '（服务繁忙或合成超时，可重试）';
    }
    return '';
  }

  /** 火山引擎：一次性返回 base64 音频，落成 mp3 再播 */
  private async synthVolcano(text: string, config: TtsConfig): Promise<string> {
    const key: string = await TtsService.resolveKey('volcano', config.apiKey);
    const body: string = JSON.stringify({
      app: {
        appid: config.appId.trim(),
        token: key,
        cluster: 'volcano_tts'
      } as VolcanoApp,
      user: { uid: 'memoai' } as VolcanoUser,
      audio: {
        voice_type: config.voice,
        encoding: 'mp3',
        speed_ratio: config.speed,
        rate: 24000
      } as VolcanoAudio,
      request: {
        reqid: 'tts_' + String(Date.now()),
        text: text,
        operation: 'query'
      } as VolcanoRequest
    } as VolcanoBody);
    const raw: string = await this.postJson(
      'https://openspeech.bytedance.com/api/v1/tts',
      // 火山这个接口的 Authorization 是「Bearer;token」用分号，不是常见的空格
      { 'Content-Type': 'application/json', 'Authorization': 'Bearer;' + key },
      body
    );
    const resp: VolcanoResp = JSON.parse(raw) as VolcanoResp;
    if (resp.code !== undefined && resp.code !== 3000) {
      throw new Error('火山引擎返回 ' + String(resp.code) + '：' +
        (resp.message !== undefined ? resp.message : '合成失败'));
    }
    if (resp.data === undefined || resp.data.length === 0) {
      throw new Error('火山引擎没有返回音频数据');
    }
    const bytes: Uint8Array = new util.Base64Helper().decodeSync(resp.data);
    return this.writeAudio(bytes.buffer as ArrayBuffer, 'mp3');
  }

  /** 阿里云百炼 qwen-tts：返回一个 24 小时有效的音频 URL，直接播 */
  private async synthAliyun(text: string, config: TtsConfig): Promise<string> {
    const key: string = await TtsService.resolveKey('aliyun', config.apiKey);
    const body: string = JSON.stringify({
      model: 'qwen-tts',
      input: { text: text, voice: config.voice } as AliyunInput
    } as AliyunBody);
    const raw: string = await this.postJson(
      'https://dashscope.aliyuncs.com/api/v1/services/aigc/multimodal-generation/generation',
      { 'Content-Type': 'application/json', 'Authorization': 'Bearer ' + key },
      body
    );
    const resp: AliyunResp = JSON.parse(raw) as AliyunResp;
    if (resp.code !== undefined && resp.code.length > 0) {
      throw new Error('阿里云返回 ' + resp.code + '：' +
        (resp.message !== undefined ? resp.message : '合成失败'));
    }
    const url: string = resp.output !== undefined && resp.output.audio !== undefined &&
      resp.output.audio.url !== undefined ? resp.output.audio.url : '';
    if (url.length === 0) {
      throw new Error('阿里云没有返回音频地址（确认已开通 qwen-tts）');
    }
    return url;
  }

  /** OpenAI 兼容 /audio/speech：响应体就是 mp3 字节 */
  private async synthOpenAi(text: string, config: TtsConfig): Promise<string> {
    const key: string = await TtsService.resolveKey('openai', config.apiKey, config.baseUrl);
    const base: string = config.baseUrl.trim().replace(/\/+$/, '');
    const url: string = base + '/audio/speech';
    const body: string = JSON.stringify({
      model: config.model.trim().length > 0 ? config.model.trim() : 'tts-1',
      input: text,
      voice: config.voice,
      response_format: 'mp3',
      speed: config.speed
    });
    const req: http.HttpRequest = http.createHttp();
    this.inflight.add(req);
    try {
      const resp: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ' + key
        },
        extraData: body,
        connectTimeout: 10000,
        readTimeout: 45000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      });
      if (resp.responseCode !== 200) {
        throw new Error('语音接口 HTTP ' + String(resp.responseCode) + '（Key 或模型名可能不对）');
      }
      const buf: ArrayBuffer = resp.result as ArrayBuffer;
      if (buf.byteLength === 0) {
        throw new Error('语音接口没有返回音频');
      }
      return this.writeAudio(buf, 'mp3');
    } finally {
      this.inflight.delete(req);
      req.destroy();
    }
  }

  private async postJson(url: string, header: Record<string, string>, body: string): Promise<string> {
    const req: http.HttpRequest = http.createHttp();
    this.inflight.add(req);
    try {
      const resp: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.POST,
        header: header,
        extraData: body,
        connectTimeout: 10000,
        readTimeout: 45000,
        expectDataType: http.HttpDataType.STRING
      });
      const text: string = String(resp.result);
      if (resp.responseCode !== 200) {
        // 401/403 是最常见的：Key 没开通或复制错了，直接把状态码摆出来
        const hint: string = resp.responseCode === 401 || resp.responseCode === 403
          ? '（Key 无效或未开通该服务）' : '';
        throw new Error('HTTP ' + String(resp.responseCode) + hint);
      }
      return text;
    } finally {
      this.inflight.delete(req);
      req.destroy();
    }
  }

  // ---------- 播放 ----------

  /**
   * 播一个音频，播完调 onDone 继续下一段。
   * 完成态不再直接 onState('')：分段播报时中间停顿一下图标会闪，必须由队列最后统一收尾。
   */
  private async play(url: string, onDone: () => void, token: number): Promise<void> {
    const av: media.AVPlayer = await media.createAVPlayer();
    // createAVPlayer 是异步的：等它回来的这段时间里用户可能已经点了停止或切了下一句。
    // 不在这里补一次 token 校验，就会出现「图标已经变回喇叭、声音却自己冒出来」的幽灵播放，
    // 还会把 this.playback 覆盖掉，导致后面停不掉。
    if (token !== this.epoch) {
      try {
        av.release();
      } catch (e) {
        Logger.debug(TAG, '丢弃过期播放器失败（可忽略）');
      }
      onDone(); // 叫醒在等这一段的队列，让它看到 token 变了就退出
      return;
    }
    this.playback = { player: av, fd: -1 };
    this.playDone = onDone;
    let settled: boolean = false;
    const finish = (): void => {
      const done: (() => void) | undefined = this.playDone;
      this.playDone = undefined;
      if (done !== undefined) {
        done();
      }
    };
    const fail = (msg: string): void => {
      if (settled) {
        return;
      }
      settled = true;
      Logger.warn(TAG, '播放失败：' + msg);
      this.noteFailure('播放失败：' + msg);
      this.emit('');
      this.epoch++; // 这一段失败，后面排队的段也一并作废
      this.releasePlayer();
      finish(); // 队列不能卡在这一段上
    };
    av.on('error', (err: BusinessError): void => {
      fail(err.message);
    });
    av.on('stateChange', (state: string): void => {
      if (state === 'initialized') {
        av.prepare();
      } else if (state === 'prepared') {
        this.emit('正在播报…');
        av.play();
      } else if (state === 'completed') {
        settled = true;
        this.releasePlayer();
        finish();
      }
    });
    if (url.startsWith('http')) {
      av.url = url;
    } else {
      const path: string = url.substring('file://'.length);
      this.ensureDir();
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      if (this.playback !== undefined) {
        this.playback.fd = file.fd;
      }
      av.fdSrc = { fd: file.fd };
    }
  }

  private releasePlayer(): void {
    const pb: Playback | undefined = this.playback;
    this.playback = undefined;
    if (pb === undefined) {
      return;
    }
    try {
      pb.player.off('stateChange');
      pb.player.off('error');
    } catch (e) {
      Logger.warn(TAG, '解绑播放器回调失败：' + (e as BusinessError).message);
    }
    try {
      pb.player.release();
    } catch (e) {
      Logger.warn(TAG, '释放播放器失败：' + (e as BusinessError).message);
    }
    if (pb.fd >= 0) {
      try {
        fileIo.closeSync(pb.fd);
      } catch (e) {
        Logger.warn(TAG, '关闭音频文件失败：' + (e as BusinessError).message);
      }
    }
  }

  // ---------- 文件 ----------

  private ensureDir(): void {
    if (this.dirReady) {
      return;
    }
    try {
      fileIo.mkdirSync(this.dir());
    } catch (e) {
      // 已存在就是正常情况，不当作错误
      Logger.debug(TAG, 'tts 目录已存在');
    }
    this.dirReady = true;
  }

  private dir(): string {
    return AppContext.get().cacheDir + '/tts';
  }

  private writeAudio(buf: ArrayBuffer, ext: string): string {
    this.ensureDir();
    const path: string = this.dir() + '/tts_' + String(Date.now()) + '_' +
      String(Math.floor(Math.random() * 1000)) + '.' + ext;
    const file = fileIo.openSync(path,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, buf);
    } finally {
      fileIo.closeSync(file);
    }
    return path;
  }

  private putCache(key: string, path: string): void {
    this.cache.set(key, path);
    this.cacheOrder.push(key);
    while (this.cacheOrder.length > CACHE_LIMIT) {
      const old: string | undefined = this.cacheOrder.shift();
      if (old === undefined) {
        break;
      }
      const oldPath: string | undefined = this.cache.get(old);
      this.cache.delete(old);
      if (oldPath !== undefined && oldPath.startsWith('file://')) {
        try {
          fileIo.unlinkSync(oldPath.substring('file://'.length));
        } catch (e) {
          Logger.debug(TAG, '清理旧合成文件失败（可忽略）');
        }
      }
    }
  }

  /** 文本短哈希：只用于缓存键，不需要抗碰撞 */
  private static hash(text: string): string {
    let h: number = 5381;
    for (let i: number = 0; i < text.length; i++) {
      h = ((h << 5) + h + text.charCodeAt(i)) | 0;
    }
    return String(text.length) + '_' + String(h);
  }
}
