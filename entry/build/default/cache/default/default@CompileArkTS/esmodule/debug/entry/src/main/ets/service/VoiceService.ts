import preferences from "@ohos:data.preferences";
import textToSpeech from "@hms:ai.textToSpeech";
import type { BusinessError } from "@ohos:base";
import { AppContext } from "@normalized:N&&&entry/src/main/ets/common/AppContext&";
import { Logger } from "@normalized:N&&&entry/src/main/ets/common/Logger&";
const TAG: string = 'VoiceService';
const STORE_NAME: string = 'memorymate_voice';
/**
 * 播放音色配置。
 *
 * Core Speech Kit 的离线 TTS 在 createEngine 时通过 person 指定音色（之后不能改，只能重建引擎）：
 *   13 = 灵小珊（女声，系统默认，本机自带）
 *   21 = 凌飞哲（男声，需要系统先下载该音色包）
 * 这里只暴露这两个稳定可选的中文音色，避免出现"选了但引擎报不支持"的空档。
 */
export interface VoiceConfig {
    person: number;
    speed: number; // 0.9 稍慢 / 1.0 标准 / 1.15 稍快
}
export const VOICE_PERSON_FEMALE: number = 13;
export const VOICE_PERSON_MALE: number = 21;
/** 音色包状态：listVoices().status 的取值 */
export const VOICE_INSTALLED: string = 'INSTALLED'; // 已下载，可直接用
export const VOICE_DOWNLOADABLE: string = 'GA'; // 可下载，但本机还没有
export const VOICE_UNAVAILABLE: string = 'EOM'; // 系统不支持
export const VOICE_UNKNOWN: string = 'UNKNOWN'; // 查询失败（老系统/引擎忙）
const DEFAULT_VOICE: VoiceConfig = {
    person: VOICE_PERSON_FEMALE,
    speed: 1.0
};
export class VoiceService {
    private static store: preferences.Preferences | undefined = undefined;
    /** 进程内配置版本号：save 后自增，SpeechService 据此丢弃"音色不可用"的旧缓存 */
    private static seq: number = 0;
    /** 配置变更通知键：设置页保存后自增，朗读时按最新值重建引擎 */
    static readonly VERSION_KEY: string = 'voiceVersion';
    static versionSeq(): number {
        return VoiceService.seq;
    }
    private static async getStore(): Promise<preferences.Preferences> {
        if (!VoiceService.store) {
            VoiceService.store = await preferences.getPreferences(AppContext.get(), STORE_NAME);
        }
        return VoiceService.store;
    }
    static async get(): Promise<VoiceConfig> {
        const s: preferences.Preferences = await VoiceService.getStore();
        return {
            person: await s.get('person', DEFAULT_VOICE.person) as number,
            speed: await s.get('speed', DEFAULT_VOICE.speed) as number
        };
    }
    static async save(config: VoiceConfig): Promise<void> {
        const s: preferences.Preferences = await VoiceService.getStore();
        await s.put('person', config.person);
        await s.put('speed', config.speed);
        await s.flush();
        VoiceService.seq++;
        AppStorage.setOrCreate(VoiceService.VERSION_KEY, Date.now());
    }
    static nameOf(person: number): string {
        if (person === VOICE_PERSON_MALE) {
            return '男声';
        }
        return '女声';
    }
    /**
     * 查询某个音色在本机的状态。
     * 这是判断"男声到底能不能用"的唯一可靠依据：直接 createEngine 只能拿到一个
     * 1002300003 的报错，分不清是"没下载"还是"系统不支持"，也就没法给用户正确的引导。
     */
    static async statusOf(person: number): Promise<string> {
        const query: textToSpeech.VoiceQuery = {
            requestId: 'vq' + Date.now(),
            online: 1,
            extraParams: { 'style': 'interaction-broadcast', 'locate': 'CN' }
        };
        try {
            const voices: textToSpeech.VoiceInfo[] = await textToSpeech.listVoices(query);
            for (let i = 0; i < voices.length; i++) {
                const v: textToSpeech.VoiceInfo = voices[i];
                if (v.person === person) {
                    const st: string = v.status ?? VOICE_UNKNOWN;
                    return st.length > 0 ? st : VOICE_UNKNOWN;
                }
            }
            return VOICE_UNKNOWN;
        }
        catch (e) {
            Logger.warn(TAG, '查询音色状态失败：' + (e as BusinessError).message);
            return VOICE_UNKNOWN;
        }
    }
    /** 从系统下载回调里取进度百分比（形如 "42" 或 "42%"），取不到就返回 -1 */
    private static parsePercent(info: string): number {
        if (!info) {
            return -1;
        }
        const m: RegExpMatchArray | null = info.match(/(\d{1,3})/);
        if (!m) {
            return -1;
        }
        const n: number = Number(m[1]);
        if (isNaN(n) || n < 0 || n > 100) {
            return -1;
        }
        return n;
    }
    /**
     * 下载音色包（系统级下载，带自己的进度弹窗；这里只同步状态）。
     * 返回 true 表示已下载完成、可以立刻 createEngine。
     */
    static async download(person: number, onProgress: (percent: number) => void): Promise<boolean> {
        return new Promise<boolean>((resolve: (done: boolean) => void): void => {
            let settled: boolean = false;
            let timer: number = -1;
            const finish = (ok: boolean): void => {
                if (settled) {
                    return;
                }
                settled = true;
                if (timer >= 0) {
                    clearTimeout(timer);
                }
                resolve(ok);
            };
            const params: textToSpeech.VoiceDownload = {
                requestId: 'vd' + Date.now(),
                language: 'zh-CN',
                person: person,
                style: 'interaction-broadcast'
            };
            try {
                textToSpeech.downloadVoice(params, (err: BusinessError, resp: textToSpeech.DownloadResponse): void => {
                    if (err) {
                        Logger.warn(TAG, '下载音色回调失败：' + err.message);
                        finish(false);
                        return;
                    }
                    resp.on('progress', (info: string): void => {
                        const p: number = VoiceService.parsePercent(info);
                        if (p >= 0) {
                            onProgress(p);
                        }
                    });
                    resp.on('complete', (info: textToSpeech.VoiceInfo): void => {
                        Logger.info(TAG, '音色下载完成：' + person);
                        onProgress(100);
                        finish(true);
                    });
                    resp.on('cancel', (info: string): void => {
                        Logger.warn(TAG, '音色下载被取消');
                        finish(false);
                    });
                    resp.on('error', (e: BusinessError): void => {
                        Logger.error(TAG, '音色下载出错：' + e.message);
                        finish(false);
                    });
                });
            }
            catch (e) {
                Logger.error(TAG, 'downloadVoice 调用异常：' + (e as BusinessError).message);
                finish(false);
            }
            // 兜底：网络断了系统可能既不回调 complete 也不回调 error
            timer = setTimeout((): void => { finish(false); }, 180000);
        });
    }
    /** 确保音色可用：已下载直接返回 true，可下载则下载后返回结果 */
    static async ensure(person: number, onProgress: (percent: number) => void): Promise<boolean> {
        const status: string = await VoiceService.statusOf(person);
        if (status === VOICE_INSTALLED) {
            return true;
        }
        if (status === VOICE_UNAVAILABLE) {
            return false;
        }
        return await VoiceService.download(person, onProgress);
    }
}
