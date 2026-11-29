import http from "@ohos:net.http";
import type { BusinessError } from "@ohos:base";
import { Logger } from "@normalized:N&&&entry/src/main/ets/common/Logger&";
const TAG: string = 'StreamHttpClient';
/** 流式请求的超时策略（毫秒） */
export interface StreamTimeouts {
    /** 发请求后多久没收到第一块数据就算失败 */
    firstByte: number;
    /** 两块数据之间最长空闲，超过视为断流 */
    idle: number;
}
const DEFAULT_TIMEOUTS: StreamTimeouts = { firstByte: 20000, idle: 45000 };
/**
 * 流式 HTTP POST（摘取并简化自 Cube Chat 的 HttpService.streamPost，MIT 协议）。
 * 关键点：
 * 1) requestInStream 的回调给的是字节块，不是完整行 —— 交给 SseLineBuffer 处理半行。
 * 2) 流完成 / 出错 / 主动取消都必须 off() + destroy()，否则 native 句柄泄漏会 OOM。
 * 3) 【重要】回调必须"只结算一次"：既不能重复回调，也不能永远不回调。
 *    真机上遇到过 dataEnd 不触发 / 4xx 只回 code 不给数据 / 连接被复用后请求石沉大海，
 *    这时旧实现会一直挂着 —— UI 上就是一个永远不会出现内容的气泡。所以这里加了：
 *    · 非 2xx 立刻结算为错误，不等 dataEnd；
 *    · 首包超时 / 断流超时兜底，保证调用方一定拿到结果。
 */
export class StreamHttpClient {
    private request: http.HttpRequest | undefined = undefined;
    private cleaned: boolean = false;
    private settled: boolean = false;
    private idleTimer: number = -1;
    private onCancelCallback: (() => void) | undefined = undefined;
    /**
     * @param onChunk 每个字节块回调
     * @param onComplete 正常结束（code 2xx）
     * @param onError 错误
     * @param onCancel 主动取消
     * @param timeouts 超时策略，不传用默认值
     */
    post(url: string, body: string, headers: Record<string, string>, onChunk: (chunk: ArrayBuffer) => void, onComplete: () => void, onError: (message: string) => void, onCancel?: () => void, timeouts?: StreamTimeouts): void {
        const req: http.HttpRequest = http.createHttp();
        this.request = req;
        this.cleaned = false;
        this.settled = false;
        this.onCancelCallback = onCancel;
        let dataEnded: boolean = false;
        let resolvedCode: number = -1;
        let gotChunk: boolean = false;
        const to: StreamTimeouts = timeouts !== undefined ? timeouts : DEFAULT_TIMEOUTS;
        const cleanup = (): void => {
            if (this.cleaned) {
                return;
            }
            this.cleaned = true;
            this.clearIdleTimer();
            try {
                req.off('dataReceive');
            }
            catch (e) { /* ignore */ }
            try {
                req.off('dataEnd');
            }
            catch (e) { /* ignore */ }
            try {
                req.destroy();
            }
            catch (e) { /* ignore */ }
        };
        const fail = (message: string): void => {
            if (this.settled) {
                return;
            }
            this.settled = true;
            cleanup();
            Logger.warn(TAG, '流式请求失败：' + message);
            onError(message);
        };
        const succeed = (): void => {
            if (this.settled) {
                return;
            }
            this.settled = true;
            cleanup();
            onComplete();
        };
        const tryFinish = (): void => {
            if (this.settled || !dataEnded || resolvedCode < 0) {
                return;
            }
            if (resolvedCode >= 200 && resolvedCode < 300) {
                succeed();
            }
            else {
                fail('HTTP ' + resolvedCode);
            }
        };
        const armIdle = (ms: number, isFirst: boolean): void => {
            this.clearIdleTimer();
            this.idleTimer = setTimeout((): void => {
                this.idleTimer = -1;
                if (isFirst && !gotChunk) {
                    fail('等待回复超时（' + Math.round(to.firstByte / 1000) + ' 秒内没有任何数据），请检查网络或服务商设置');
                }
                else {
                    fail('回复中断（超过 ' + Math.round(to.idle / 1000) + ' 秒没有新内容）');
                }
            }, ms);
        };
        req.on('dataReceive', (chunk: ArrayBuffer): void => {
            if (this.settled) {
                return;
            }
            if (!gotChunk) {
                Logger.info(TAG, '收到首个数据块 ' + chunk.byteLength + ' 字节');
            }
            gotChunk = true;
            armIdle(to.idle, false);
            try {
                onChunk(chunk);
            }
            catch (e) {
                Logger.error(TAG, 'onChunk: ' + (e as BusinessError).message);
            }
        });
        req.on('dataEnd', (): void => {
            dataEnded = true;
            tryFinish();
        });
        try {
            req.requestInStream(url, {
                method: http.RequestMethod.POST,
                header: headers,
                extraData: body,
                connectTimeout: 20000,
                readTimeout: 60000,
                expectDataType: http.HttpDataType.ARRAY_BUFFER
            }).then((code: number): void => {
                resolvedCode = code;
                Logger.info(TAG, 'requestInStream 返回码 ' + code + '，dataEnded=' + dataEnded);
                if (code < 200 || code >= 300) {
                    fail('HTTP ' + code); // 错误响应不一定会再触发 dataEnd，这里直接结算
                    return;
                }
                tryFinish();
            }).catch((err: BusinessError): void => {
                fail(err.message);
            });
        }
        catch (e) {
            fail((e as BusinessError).message);
        }
        armIdle(to.firstByte, true);
    }
    /** 主动取消（用户点"停止生成"） */
    cancel(): void {
        if (this.settled) {
            return;
        }
        this.settled = true;
        this.clearIdleTimer();
        if (this.request && !this.cleaned) {
            this.cleaned = true;
            try {
                this.request.off('dataReceive');
            }
            catch (e) { /* ignore */ }
            try {
                this.request.off('dataEnd');
            }
            catch (e) { /* ignore */ }
            try {
                this.request.destroy();
            }
            catch (e) {
                Logger.warn(TAG, 'cancel: ' + (e as BusinessError).message);
            }
        }
        if (this.onCancelCallback) {
            const cb: () => void = this.onCancelCallback;
            this.onCancelCallback = undefined;
            cb();
        }
    }
    private clearIdleTimer(): void {
        if (this.idleTimer >= 0) {
            clearTimeout(this.idleTimer);
            this.idleTimer = -1;
        }
    }
}
