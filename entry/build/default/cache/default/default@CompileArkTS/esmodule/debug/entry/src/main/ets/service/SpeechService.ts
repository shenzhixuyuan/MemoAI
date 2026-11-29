import speechRecognizer from "@hms:ai.speechRecognizer";
import textToSpeech from "@hms:ai.textToSpeech";
import abilityAccessCtrl from "@ohos:abilityAccessCtrl";
import type common from "@ohos:app.ability.common";
import type { Permissions } from "@ohos:abilityAccessCtrl";
import type { BusinessError } from "@ohos:base";
import { Logger } from "@normalized:N&&&entry/src/main/ets/common/Logger&";
import { VoiceService, VOICE_PERSON_FEMALE, VOICE_UNAVAILABLE } from "@normalized:N&&&entry/src/main/ets/service/VoiceService&";
import type { VoiceConfig } from "@normalized:N&&&entry/src/main/ets/service/VoiceService&";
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
    /** ASR 结果回调：text 为最新识别文本（中间结果会覆盖，不要拼接） */
    onResult: (text: string, isFinal: boolean) => void = () => { };
    /** 状态回调：用于 UI 提示（空串表示播报结束） */
    onState: (state: string) => void = () => { };
    /** 需要用户知道的一次性提示（音色未下载、播报失败等） */
    onNotice: (text: string) => void = () => { };
    /** 运行时申请麦克风权限 */
    async ensureMicPermission(context: common.UIAbilityContext): Promise<boolean> {
        const permissions: Permissions[] = ['ohos.permission.MICROPHONE'];
        const manager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
        try {
            const grant = await manager.requestPermissionsFromUser(context, permissions);
            return grant.authResults.length > 0 && grant.authResults[0] === 0;
        }
        catch (e) {
            Logger.error(TAG, '申请麦克风权限失败：' + (e as BusinessError).message);
            return false;
        }
    }
    /** 开始录音识别 */
    async startListening(context: common.UIAbilityContext): Promise<void> {
        const granted: boolean = await this.ensureMicPermission(context);
        if (!granted) {
            this.onState('未获得麦克风权限，请在系统设置中开启');
            return;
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
    }
    /** 结束识别，等待最终回调 */
    stopListening(): void {
        if (this.asrEngine && this.sessionId.length > 0) {
            try {
                this.asrEngine.finish(this.sessionId);
            }
            catch (e) {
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
        }
        catch (e) {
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
                this.ttsEngine.stop();
                this.ttsEngine.shutdown();
            }
            catch (e) {
                Logger.warn(TAG, '重建 tts 引擎前释放失败：' + (e as BusinessError).message);
            }
            this.ttsEngine = undefined;
            this.enginePerson = -1;
        }
        if (!this.ttsEngine) {
            let engine: textToSpeech.TextToSpeechEngine | undefined = undefined;
            try {
                engine = await this.createEngine(config.person);
            }
            catch (e) {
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
                }
                catch (e2) {
                    throw new Error('语音引擎启动失败，请稍后重试');
                }
            }
            if (!engine) {
                throw new Error('语音引擎创建失败');
            }
            this.ttsEngine = engine;
            this.enginePerson = config.person;
            engine.setListener({
                onStart: (sessionId: string, response: textToSpeech.StartResponse): void => {
                    this.onState('正在播报…');
                },
                onComplete: (sessionId: string, response: textToSpeech.CompleteResponse): void => {
                    this.onState('');
                },
                onStop: (sessionId: string, response: textToSpeech.StopResponse): void => {
                    this.onState('');
                },
                onError: (sessionId: string, code: number, message: string): void => {
                    Logger.error(TAG, 'tts error: ' + code + ' ' + message);
                    this.onNotice('播报失败（' + code + '），该音色可能未下载');
                    this.onState(''); // 出错也要回收状态，否则喇叭图标会一直停在"播放中"
                }
            });
        }
        // 单次播报上限 10000 字，做粗截断保护
        const safeText: string = text.length > 9000 ? text.substring(0, 9000) : text;
        const speakParams: textToSpeech.SpeakParams = {
            requestId: 'tts_' + Date.now(),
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
        this.ttsEngine.speak(safeText, speakParams);
    }
    stopSpeak(): void {
        if (this.ttsEngine) {
            try {
                this.ttsEngine.stop();
            }
            catch (e) {
                Logger.warn(TAG, 'stop tts: ' + (e as BusinessError).message);
            }
        }
    }
    /** 页面销毁时释放引擎（引擎是重资源） */
    release(): void {
        this.alive = false;
        if (this.asrEngine) {
            try {
                if (this.sessionId.length > 0) {
                    this.asrEngine.cancel(this.sessionId);
                }
                this.asrEngine.shutdown();
            }
            catch (e) {
                Logger.warn(TAG, 'release asr: ' + (e as BusinessError).message);
            }
            this.asrEngine = undefined;
        }
        if (this.ttsEngine) {
            try {
                this.ttsEngine.stop();
                this.ttsEngine.shutdown();
            }
            catch (e) {
                Logger.warn(TAG, 'release tts: ' + (e as BusinessError).message);
            }
            this.ttsEngine = undefined;
            this.enginePerson = -1;
        }
    }
}
