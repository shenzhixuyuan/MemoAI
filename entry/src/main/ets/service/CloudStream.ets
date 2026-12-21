import { webSocket } from '@kit.NetworkKit';
import { audio } from '@kit.AudioKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';

const TAG: string = 'CloudStream';

/** 流式合成只需要这几项，别把整个 TtsConfig 拖进来（会循环引用） */
export interface StreamVoice {
  appId: string;
  apiKey: string;
  voice: string;
  speed: number;
}

/** 请求体：ArkTS 不允许无类型的对象字面量，所以每一层都要有名字 */
interface WsApp {
  appid: string;
  token: string;
  cluster: string;
}
interface WsUser {
  uid: string;
}
interface WsAudio {
  voice_type: string;
  encoding: string;
  rate: number;
  speed_ratio: number;
}
interface WsRequest {
  reqid: string;
  text: string;
  text_type: string;
  operation: string;
}
interface WsBody {
  app: WsApp;
  user: WsUser;
  audio: WsAudio;
  request: WsRequest;
}

/** 火山 v1 WebSocket 二进制接口：与 HTTP 版同一套 appid/token 鉴权 */
const WS_URL: string = 'wss://openspeech.bytedance.com/api/v1/tts/ws_binary';
/** 服务端推 PCM 的采样率（与请求里的 rate 一致） */
const STREAM_RATE: number = 24000;
/** 连上之后多久没等到第一包音频就判失败（之后回落 HTTP） */
const FIRST_PACKET_TIMEOUT_MS: number = 8000;

/**
 * 火山 WebSocket 流式合成。
 *
 * 协议要点（官方文档 6561/79821）：
 *  - 全部大端序；报头 4 字节：version|header_size、message_type|flags、serialization|compression、reserved
 *  - 请求用 full client request（message_type=0b0001，flags=0，JSON），后面跟 4 字节 payload 长度
 *  - 应答的音频包 message_type=0b1011；flags=0 表示没有序号，
 *    0b0001 表示序号 > 0，0b0010/0b0011 表示序号 < 0 —— 即最后一包，收完就结束
 *  - operation 必须写 submit（query 是一次性返回）
 *
 * 任何一步对不上（握手失败 / 超时 / 收到错误帧）都直接 reject，
 * 调用方会回落到原来的非流式 HTTP 路径 —— 最坏情况就是「和现在一样」，不会更差。
 */
export class CloudStreamSynth {
  private ws: webSocket.WebSocket | undefined = undefined;
  private settled: boolean = false;
  private timer: number = -1;

  /** 主动掐掉（用户点停止 / 切到下一句） */
  abort(): void {
    this.close();
  }

  private close(): void {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
    const sock: webSocket.WebSocket | undefined = this.ws;
    this.ws = undefined;
    if (sock === undefined) {
      return;
    }
    try {
      sock.off('open');
      sock.off('message');
      sock.off('close');
      sock.off('error');
    } catch (e) {
      Logger.debug(TAG, '解绑 ws 回调失败（可忽略）');
    }
    try {
      sock.close();
    } catch (e) {
      Logger.debug(TAG, '关闭 ws 失败（可忽略）');
    }
  }

  /**
   * 合成一段文本，每收到一包 PCM 就回调 onChunk，全部收完 resolve。
   * isCancelled() 返回 true 时立刻收手（调用方用它判断 token 是否已变）。
   */
  run(voice: StreamVoice, text: string,
    onChunk: (pcm: ArrayBuffer) => void,
    isCancelled: () => boolean): Promise<void> {
    return new Promise<void>((resolve: () => void, reject: (e: Error) => void): void => {
      let done: boolean = false;
      const finish = (err: string): void => {
        if (done) {
          return;
        }
        done = true;
        this.settled = true;
        this.close();
        if (err.length > 0) {
          reject(new Error(err));
        } else {
          resolve();
        }
      };

      const sock: webSocket.WebSocket = webSocket.createWebSocket();
      this.ws = sock;

      // 收不到第一包就别干等：判失败，让调用方回落 HTTP
      this.timer = setTimeout((): void => {
        finish('流式合成超时（' + String(FIRST_PACKET_TIMEOUT_MS) + 'ms 没等到音频）');
      }, FIRST_PACKET_TIMEOUT_MS);

      sock.on('open', (err: BusinessError, info: Object): void => {
        if (err !== undefined && err !== null && err.code !== 0) {
          finish('流式连接失败：' + err.message);
          return;
        }
        if (isCancelled()) {
          finish('');
          return;
        }
        const body: string = JSON.stringify({
          app: { appid: voice.appId.trim(), token: voice.apiKey.trim(), cluster: 'volcano_tts' } as WsApp,
          user: { uid: 'memoai' } as WsUser,
          audio: {
            voice_type: voice.voice,
            encoding: 'pcm',
            rate: STREAM_RATE,
            speed_ratio: voice.speed > 0 ? voice.speed : 1.0
          } as WsAudio,
          request: {
            reqid: 'ws' + String(Date.now()) + String(Math.floor(Math.random() * 1000)),
            text: text,
            text_type: 'plain',
            operation: 'submit'
          } as WsRequest
        } as WsBody);
        try {
          sock.send(CloudStreamSynth.packRequest(body));
        } catch (e) {
          finish('发送流式合成请求失败：' + (e as BusinessError).message);
        }
      });

      sock.on('message', (err: BusinessError, data: string | ArrayBuffer): void => {
        if (done || isCancelled()) {
          finish('');
          return;
        }
        if (err !== undefined && err !== null && err.code !== 0) {
          finish('接收流式音频失败：' + err.message);
          return;
        }
        if (typeof data === 'string') {
          return; // 文本帧不是音频，忽略
        }
        const buf: ArrayBuffer = data as ArrayBuffer;
        const bytes: Uint8Array = new Uint8Array(buf);
        if (bytes.length < 4) {
          return;
        }
        const headerSize: number = (bytes[0] & 0x0f) * 4;
        const messageType: number = bytes[1] >> 4;
        const flags: number = bytes[1] & 0x0f;
        let off: number = headerSize;
        if (messageType === 0x0f) {
          // 错误帧：4 字节错误码 + 4 字节消息长度 + 消息体
          const code: number = CloudStreamSynth.readInt32(bytes, 4);
          finish('火山流式合成返回错误 ' + String(code) + '：' +
            CloudStreamSynth.readText(bytes, off + 8));
          return;
        }
        if (messageType !== 0x0b) {
          return; // 前端消息之类，不含音频
        }
        // 收到音频了：首包计时可以撤掉
        if (this.timer >= 0) {
          clearTimeout(this.timer);
          this.timer = -1;
        }
        if (flags !== 0) {
          off += 4; // 序号字段（正数=中间包，负数=最后一包）
        }
        // 有的版本在序号后还带 4 字节 payload 长度：只有当它与剩余长度严丝合缝时才跳过，
        // 否则那 4 字节就是音频开头，不能乱吃。
        if (bytes.length - off >= 4) {
          const declared: number = CloudStreamSynth.readUint32(bytes, off);
          if (declared === bytes.length - off - 4) {
            off += 4;
          }
        }
        const pcm: ArrayBuffer = buf.slice(off);
        if (pcm.byteLength > 0) {
          onChunk(pcm);
        }
        if (flags === 0x02 || flags === 0x03) {
          finish(''); // 最后一包
        }
      });

      sock.on('close', (err: BusinessError, result: webSocket.CloseResult): void => {
        // 正常收完最后一包时 done 已经是 true；这里没收到尾包就断了，按失败处理
        finish('流式连接被关闭（没收到最后一包）');
      });

      sock.on('error', (err: BusinessError): void => {
        finish('流式连接出错：' + err.message);
      });

      try {
        const headers: Record<string, string> = { 'Authorization': 'Bearer;' + voice.apiKey.trim() };
        const options: webSocket.WebSocketRequestOptions = { header: headers };
        sock.connect(WS_URL, options).catch((e: BusinessError): void => {
          finish('流式连接建立失败：' + e.message);
        });
      } catch (e) {
        finish('流式连接建立失败：' + (e as BusinessError).message);
      }
    });
  }

  /** full client request：4 字节报头 + 4 字节大端长度 + JSON */
  private static packRequest(json: string): ArrayBuffer {
    const payload: Uint8Array = new util.TextEncoder().encodeInto(json);
    const out: Uint8Array = new Uint8Array(8 + payload.length);
    out[0] = (0x01 << 4) | 0x01; // 协议版本 1，报头 4 字节
    out[1] = (0x01 << 4) | 0x00; // full client request，flags 固定 0
    out[2] = (0x01 << 4) | 0x00; // JSON 序列化，不压缩
    out[3] = 0x00;               // 保留
    const len: number = payload.length;
    out[4] = (len >>> 24) & 0xff;
    out[5] = (len >>> 16) & 0xff;
    out[6] = (len >>> 8) & 0xff;
    out[7] = len & 0xff;
    out.set(payload, 8);
    return out.buffer as ArrayBuffer;
  }

  private static readUint32(b: Uint8Array, at: number): number {
    return ((b[at] << 24) >>> 0) + (b[at + 1] << 16) + (b[at + 2] << 8) + b[at + 3];
  }

  private static readInt32(b: Uint8Array, at: number): number {
    const v: number = CloudStreamSynth.readUint32(b, at);
    return v > 0x7fffffff ? v - 0x100000000 : v;
  }

  private static readText(b: Uint8Array, at: number): string {
    if (at >= b.length) {
      return '';
    }
    try {
      return new util.TextDecoder().decodeToString(b.subarray(at));
    } catch (e) {
      return '';
    }
  }
}

/**
 * PCM 实时播放器：边收边播。
 *
 * AudioRenderer 的 writeData 是「要数据」回调 —— 我们把收到的 PCM 攒在队列里，
 * 它要多少给多少；队列空了就补静音（不补会爆音）。播完由 waitDrained() 通知。
 */
export class PcmPlayer {
  private renderer: audio.AudioRenderer | undefined = undefined;
  private chunks: Uint8Array[] = [];
  private head: number = 0;
  private ended: boolean = false;
  private idleWaiters: Array<() => void> = [];

  async start(): Promise<void> {
    const options: audio.AudioRendererOptions = {
      streamInfo: {
        samplingRate: STREAM_RATE,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
      },
      rendererInfo: {
        usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
        rendererFlags: 0
      }
    };
    const r: audio.AudioRenderer = await audio.createAudioRenderer(options);
    this.renderer = r;
    r.on('writeData', (data: ArrayBuffer): audio.AudioDataCallbackResult => {
      this.fill(data);
      return audio.AudioDataCallbackResult.VALID;
    });
    await r.start();
  }

  push(pcm: ArrayBuffer): void {
    if (pcm.byteLength > 0) {
      this.chunks.push(new Uint8Array(pcm));
    }
  }

  /** 合成结束：队列播空后 waitDrained() 就会落地 */
  finish(): void {
    this.ended = true;
    this.checkIdle();
  }

  waitDrained(): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      if (this.ended && this.chunks.length === 0) {
        resolve();
        return;
      }
      this.idleWaiters.push(resolve);
    });
  }

  private fill(buf: ArrayBuffer): void {
    const out: Uint8Array = new Uint8Array(buf);
    let w: number = 0;
    while (w < out.length && this.chunks.length > 0) {
      const cur: Uint8Array = this.chunks[0];
      const n: number = Math.min(cur.length - this.head, out.length - w);
      out.set(cur.subarray(this.head, this.head + n), w);
      w += n;
      this.head += n;
      if (this.head >= cur.length) {
        this.chunks.shift();
        this.head = 0;
      }
    }
    if (w < out.length) {
      out.fill(0, w); // 断粮补静音：宁可一小段无声，也不要咔哒一声
    }
    if (this.chunks.length === 0) {
      this.checkIdle();
    }
  }

  private checkIdle(): void {
    if (!this.ended || this.chunks.length > 0) {
      return;
    }
    const pending: Array<() => void> = this.idleWaiters.slice();
    this.idleWaiters = [];
    pending.forEach((f: () => void): void => { f(); });
  }

  async stop(): Promise<void> {
    const r: audio.AudioRenderer | undefined = this.renderer;
    this.renderer = undefined;
    this.chunks = [];
    this.head = 0;
    this.ended = true;
    this.checkIdle();
    if (r === undefined) {
      return;
    }
    try {
      r.off('writeData');
    } catch (e) {
      Logger.debug(TAG, '解绑渲染器回调失败（可忽略）');
    }
    try {
      await r.stop();
    } catch (e) {
      Logger.debug(TAG, '停止渲染器失败（可忽略）');
    }
    try {
      await r.release();
    } catch (e) {
      Logger.debug(TAG, '释放渲染器失败（可忽略）');
    }
  }
}
