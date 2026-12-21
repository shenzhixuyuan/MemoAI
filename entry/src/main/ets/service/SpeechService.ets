import { speechRecognizer, textToSpeech } from '@kit.CoreSpeechKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { VoiceConfig, VoiceService, VOICE_PERSON_FEMALE, VOICE_UNAVAILABLE } from './VoiceService';

const TAG: string = 'SpeechService';

/** 语音服务：端侧 ASR（语音转文字）+ TTS（文字转语音），数据不出设备 */
export class SpeechService {
  private asrEngine?: speechRecognizer.SpeechRecognitionEngine;
  private ttsEngine?: textToSpeech.TextToSpeechEngine;
  private sessionId: string = '';
  private alive: boolean = true;
  /** 当前 TTS 引擎使用的音色；person 只能在 createEngine 时指定，换了就必须重建引擎 */
  private enginePerson: number = -1;
  /** 本进程内确认不可用的音色（如未下载的男声），避免每次播放都重试并重复弹提示 */
  private demoted: number[] = [];
  /** demoted 对应的配置版本：设置页保存过音色就重置，避免"刚下载完男声却还被降级" */
  private demoteVersion: number = -1;
  /**
   * 当前正在播的那一句的 requestId。
   *
   * 为什么必须按 requestId 对账：引擎的回调是**异步**的，而且全部带着 requestId 回来。
   * 上一句被 stop() 掉之后，它的 onStop / onComplete 往往在新一句已经开始播之后才到；
   * 不对账的话「上一句被停」就会被误报成「这一句播完」，图标立刻变回喇叭。
   * 有了它，迟到的旧回调一律丢弃，不再需要靠计数器猜哪一次 stop 该吞。
   */
  private activeRequest: string = '';
  /** requestId 序号：同一毫秒内连播两句也不会撞号 */
  private static reqSeq: number = 0;
  /**
   * 兜底计时器：只在「引擎迟迟不给播放完成」时把状态收回去，防止图标永远停在播放中。
   * 估算按偏慢的语速给（宁晚勿早），正常路径下它永远不该触发。
   */
  private watchdog: number = -1;

  /** ASR 结果回调：text 为最新识别文本（中间结果会覆盖，不要拼接） */
  onResult: (text: string, isFinal: boolean) => void = () => {};
  /**
   * 「有没有人在说话」回调（vadBegin / vadEnd）。
   * 端侧 ASR 引擎不吐音量，UI 上的录音圆环只能靠这个信号做「说话时跳动、停顿时收缩」。
   */
  onSpeechState: (speaking: boolean) => void = () => {};
  /** 状态回调：用于 UI 提示（空串表示播报结束） */
  onState: (state: string) => void = () => {};
  /** 需要用户知道的一次性提示（音色未下载、播报失败等） */
  onNotice: (text: string) => void = () => {};

  /** 运行时申请麦克风权限：已授权就直接返回，不重复弹窗 */
  async ensureMicPermission(context: common.UIAbilityContext): Promise<boolean> {
    const permissions: Permissions[] = ['ohos.permission.MICROPHONE'];
    const manager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    try {
      const status: abilityAccessCtrl.GrantStatus =
        await manager.checkAccessToken(context.applicationInfo.accessTokenId, permissions[0]);
      if (status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        return true;
      }
      const grant = await manager.requestPermissionsFromUser(context, permissions);
      return grant.authResults.length > 0 && grant.authResults[0] === 0;
    } catch (e) {
      Logger.error(TAG, '申请麦克风权限失败：' + (e as BusinessError).message);
      return false;
    }
  }

  /**
   * 开始录音识别。返回 false = 没拿到麦克风权限（调用方要把「按住说话」的按下态收回去）。
   * 权限在这里申请而不是在启动时申请：只在用户真的要说话时才弹系统弹窗，
   * 一进来就弹一次权限会被当成骚扰，也被应用市场审核嫌弃。
   */
  async startListening(context: common.UIAbilityContext): Promise<boolean> {
    const granted: boolean = await this.ensureMicPermission(context);
    if (!granted) {
      this.onState('未获得麦克风权限，到系统设置里给「记忆伙伴」打开麦克风');
      return false;
    }
    if (!this.asrEngine) {
      const params: speechRecognizer.CreateEngineParams = {
        language: 'zh-CN',
        online: 1,
        extraParams: { 'locate': 'CN', 'recognizerMode': 'short' }
      };
      this.asrEngine = await speechRecognizer.createEngine(params);
      this.asrEngine.setListener({
        onStart: (id: string, message: string): void => {
          if (id === this.sessionId) {
            this.onState('正在聆听…');
          }
        },
        onEvent: (id: string, code: number, message: string): void => {
          Logger.debug(TAG, 'asr event: ' + code + ' ' + message);
          if (id === this.sessionId) {
            // 1 = 检测到人声开始，3 = 人声结束
            if (code === 1) {
              this.onSpeechState(true);
            } else if (code === 3) {
              this.onSpeechState(false);
            }
          }
        },
        onResult: (id: string, result: speechRecognizer.SpeechRecognitionResult): void => {
          if (this.alive && id === this.sessionId && result) {
            this.onResult(result.result ?? '', false);
          }
        },
        onComplete: (id: string, message: string): void => {
          if (this.alive && id === this.sessionId) {
            this.onState('识别完成');
            this.sessionId = '';
          }
        },
        onError: (id: string, code: number, message: string): void => {
          Logger.error(TAG, 'asr error: ' + code + ' ' + message);
          if (id === this.sessionId) {
            this.onState('识别失败：' + code);
            this.sessionId = '';
          }
        }
      });
    }

    this.sessionId = 'asr_' + Date.now();
    const startParams: speechRecognizer.StartParams = {
      sessionId: this.sessionId,
      audioInfo: {
        audioType: 'pcm',
        sampleRate: 16000,
        soundChannel: 1,
        sampleBit: 16
      },
      extraParams: { 'recognitionMode': 0, 'maxAudioDuration': 30000 }
    };
    this.asrEngine.startListening(startParams);
    this.onState('正在启动识别…');
    return true;
  }

  /** 结束识别，等待最终回调 */
  stopListening(): void {
    if (this.asrEngine && this.sessionId.length > 0) {
      try {
        this.asrEngine.finish(this.sessionId);
      } catch (e) {
        Logger.warn(TAG, 'finish asr: ' + (e as BusinessError).message);
      }
    }
  }

  /**
   * 按指定音色创建引擎。
   * person 21（男声）需要系统里已下载音色包，未下载时 createEngine 会抛 1002300003；
   * 这种情况降级到默认女声并给出提示，不能让"播放"直接失败。
   */
  private async createEngine(person: number): Promise<textToSpeech.TextToSpeechEngine> {
    const params: textToSpeech.CreateEngineParams = {
      language: 'zh-CN',
      person: person,
      online: 1,
      extraParams: { 'style': 'interaction-broadcast', 'locate': 'CN', 'name': 'EngineName' }
    };
    return await textToSpeech.createEngine(params);
  }

  /** 文字转语音并播报（音色/语速取设置页的最新配置） */
  async speak(text: string): Promise<void> {
    if (text.trim().length === 0) {
      return;
    }
    let config: VoiceConfig = { person: VOICE_PERSON_FEMALE, speed: 1.0 };
    try {
      config = await VoiceService.get();
    } catch (e) {
      Logger.warn(TAG, '读取音色配置失败，使用默认女声');
    }

    // 设置页保存过音色（可能刚下载好男声）→ 清掉"不可用"缓存，重新尝试
    const seq: number = VoiceService.versionSeq();
    if (seq !== this.demoteVersion) {
      this.demoteVersion = seq;
      this.demoted = [];
    }

    if (this.demoted.indexOf(config.person) >= 0) {
      config.person = VOICE_PERSON_FEMALE;
    }

    if (this.ttsEngine && this.enginePerson !== config.person) {
      try {
        // 重建引擎前先让旧句「作废」：它迟到的回调带着旧 requestId，对不上号自然被丢弃
        this.activeRequest = '';
        this.clearWatchdog();
        this.ttsEngine.stop();
        this.ttsEngine.shutdown();
      } catch (e) {
        Logger.warn(TAG, '重建 tts 引擎前释放失败：' + (e as BusinessError).message);
      }
      this.ttsEngine = undefined;
      this.enginePerson = -1;
    }

    if (!this.ttsEngine) {
      let engine: textToSpeech.TextToSpeechEngine | undefined = undefined;
      try {
        engine = await this.createEngine(config.person);
      } catch (e) {
        Logger.warn(TAG, '音色 ' + config.person + ' 不可用：' + (e as BusinessError).message);
        if (config.person === VOICE_PERSON_FEMALE) {
          throw e as Error;
        }
        // 用 listVoices 的状态区分"没下载"和"系统不支持"，提示才能指对路
        const status: string = await VoiceService.statusOf(config.person);
        this.demoted.push(config.person);
        this.onNotice(status === VOICE_UNAVAILABLE
          ? '当前系统不支持' + VoiceService.nameOf(config.person) + '，已改用女声'
          : VoiceService.nameOf(config.person) + '还没下载，已改用女声；去「设置 → 播放音色」可下载');
        config.person = VOICE_PERSON_FEMALE;
        try {
          engine = await this.createEngine(config.person);
        } catch (e2) {
          throw new Error('语音引擎启动失败，请稍后重试');
        }
      }
      if (!engine) {
        throw new Error('语音引擎创建失败');
      }
      this.ttsEngine = engine;
      this.enginePerson = config.person;
      engine.setListener({
        onStart: (requestId: string, response: textToSpeech.StartResponse): void => {
          if (!this.isCurrent(requestId)) {
            Logger.debug(TAG, '忽略旧句 onStart：' + requestId);
            return;
          }
          this.onState('正在播报…');
        },
        onComplete: (requestId: string, response: textToSpeech.CompleteResponse): void => {
          if (!this.isCurrent(requestId)) {
            Logger.debug(TAG, '忽略旧句 onComplete：' + requestId);
            return;
          }
          // 关键：onComplete 会来两次。type=0 是「合成完成」，音频这时还在播；
          // 只有 type=1（播放完成）才算读完。早先没看这个字段，
          // 于是长文本合成一结束图标就变回喇叭，短文本合成只要零点几秒 → 只闪一下。
          if (response.type === 0) {
            Logger.info(TAG, '合成完成，音频仍在播：' + requestId);
            return;
          }
          Logger.info(TAG, '播放完成：' + requestId);
          this.finish(requestId);
        },
        onStop: (requestId: string, response: textToSpeech.StopResponse): void => {
          if (!this.isCurrent(requestId)) {
            // 主动停旧句带来的回调：绝不能让新一句的播放图标被它清掉
            Logger.debug(TAG, '忽略旧句 onStop：' + requestId);
            return;
          }
          this.finish(requestId);
        },
        onError: (requestId: string, code: number, message: string): void => {
          if (!this.isCurrent(requestId)) {
            Logger.warn(TAG, '忽略旧句 onError：' + requestId + ' ' + code + ' ' + message);
            return;
          }
          Logger.error(TAG, 'tts error: ' + code + ' ' + message);
          this.onNotice('播报失败（' + code + '），该音色可能未下载');
          this.finish(requestId); // 出错也要回收状态，否则喇叭图标会一直停在"播放中"
        }
      });
    }
    // 单次播报上限 10000 字，做粗截断保护
    const safeText: string = text.length > 9000 ? text.substring(0, 9000) : text;
    // requestId 只允许字母/数字/中文（下划线会被引擎判为非法参数）
    const requestId: string = 'tts' + String(Date.now()) + 'n' + String(SpeechService.reqSeq++);
    const speakParams: textToSpeech.SpeakParams = {
      requestId: requestId,
      extraParams: {
        'speed': config.speed > 0 ? config.speed : 1.0,
        'volume': 1.0,
        'pitch': 1.0,
        'languageContext': 'zh-CN',
        'audioType': 'pcm',
        'playType': 1,
        'queueMode': 0
      }
    };
    this.activeRequest = requestId;
    this.armWatchdog(requestId, safeText.length, config.speed);
    Logger.info(TAG, '开始播报 ' + requestId + ' 字数=' + String(safeText.length));
    this.ttsEngine.speak(safeText, speakParams);
  }

  /** 回调里的 requestId 是不是当前这一句 */
  private isCurrent(requestId: string): boolean {
    return this.activeRequest.length > 0 && requestId === this.activeRequest;
  }

  /** 这一句真正结束（播完 / 被停 / 出错）：统一收状态 */
  private finish(requestId: string): void {
    if (this.activeRequest !== requestId) {
      return;
    }
    this.activeRequest = '';
    this.clearWatchdog();
    this.onState('');
  }

  private clearWatchdog(): void {
    if (this.watchdog >= 0) {
      clearTimeout(this.watchdog);
      this.watchdog = -1;
    }
  }

  /**
   * 兜底：按偏慢的语速估一个「最晚也该播完」的时刻。
   * 中文播报约 5 字/秒，这里按 3 字/秒估，再留 15 秒余量 ——
   * 宁可图标多留一会儿，也不能在没读完时把它收掉。
   */
  private armWatchdog(requestId: string, chars: number, speed: number): void {
    this.clearWatchdog();
    const sp: number = speed > 0 ? speed : 1.0;
    const ms: number = Math.ceil(chars * 340 / sp) + 15000;
    this.watchdog = setTimeout((): void => {
      this.watchdog = -1;
      if (this.activeRequest !== requestId) {
        return;
      }
      Logger.warn(TAG, '未收到播放完成回调，兜底收起播放态：' + requestId);
      this.activeRequest = '';
      this.onState('');
    }, ms);
  }

  stopSpeak(): void {
    // 先把 activeRequest 清掉：这次 stop 是「主动停掉上一句」，
    // 它异步回来的 onStop / onComplete 带着旧 requestId，对不上号就不会误报结束。
    this.activeRequest = '';
    this.clearWatchdog();
    if (this.ttsEngine) {
      try {
        this.ttsEngine.stop();
      } catch (e) {
        Logger.warn(TAG, 'stop tts: ' + (e as BusinessError).message);
      }
    }
  }

  /** 页面销毁时释放引擎（引擎是重资源） */
  release(): void {
    this.alive = false;
    this.activeRequest = '';
    this.clearWatchdog();
    if (this.asrEngine) {
      try {
        if (this.sessionId.length > 0) {
          this.asrEngine.cancel(this.sessionId);
        }
        this.asrEngine.shutdown();
      } catch (e) {
        Logger.warn(TAG, 'release asr: ' + (e as BusinessError).message);
      }
      this.asrEngine = undefined;
    }
    if (this.ttsEngine) {
      try {
        this.ttsEngine.stop();
        this.ttsEngine.shutdown();
      } catch (e) {
        Logger.warn(TAG, 'release tts: ' + (e as BusinessError).message);
      }
      this.ttsEngine = undefined;
      this.enginePerson = -1;
    }
  }
}
