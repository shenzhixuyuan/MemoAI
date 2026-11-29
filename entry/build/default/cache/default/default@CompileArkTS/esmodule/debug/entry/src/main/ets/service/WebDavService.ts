import http from "@ohos:net.http";
import type { BusinessError } from "@ohos:base";
import { ConfigService } from "@normalized:N&&&entry/src/main/ets/service/ConfigService&";
import type { WebDavConfig } from "@normalized:N&&&entry/src/main/ets/service/ConfigService&";
import type { BackupSnapshot } from '../model/MemoryModel';
import { MemoryService } from "@normalized:N&&&entry/src/main/ets/service/MemoryService&";
import { Logger } from "@normalized:N&&&entry/src/main/ets/common/Logger&";
const TAG: string = 'WebDavService';
const SNAPSHOT_FILE: string = 'memorymate-snapshot.json';
/** WebDAV 云端快照同步：上传/下载一个 JSON 快照文件（不依赖 PROPFIND/MKCOL） */
export class WebDavService {
    private memoryService: MemoryService = new MemoryService();
    /** 拼接快照文件的完整 URL，规范化结尾斜杠 */
    private snapshotUrl(base: string): string {
        let url: string = base.trim();
        while (url.endsWith('/')) {
            url = url.substring(0, url.length - 1);
        }
        return url + '/' + SNAPSHOT_FILE;
    }
    /** 生成 Basic Auth 头 */
    private authHeader(config: WebDavConfig): string {
        const raw: string = config.username + ':' + config.password;
        return 'Basic ' + this.base64Encode(raw);
    }
    /** UTF-8 字符串的 Base64（手写，避免依赖 TextEncoder 的 deprecated 告警） */
    private base64Encode(input: string): string {
        const chars: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
        let out: string = '';
        let i: number = 0;
        while (i < input.length) {
            const c1: number = input.charCodeAt(i++);
            const c2: number = i < input.length ? input.charCodeAt(i++) : 0;
            const c3: number = i < input.length ? input.charCodeAt(i++) : 0;
            const enc: number = (c1 << 16) | (c2 << 8) | c3;
            out += chars.charAt((enc >> 18) & 63);
            out += chars.charAt((enc >> 12) & 63);
            out += i - 1 < input.length ? chars.charAt((enc >> 6) & 63) : '=';
            out += i < input.length ? chars.charAt(enc & 63) : '=';
        }
        return out;
    }
    /** 测试连接：OPTIONS 探测目录是否可达且认证通过（2xx 视为成功） */
    async testConnection(config: WebDavConfig): Promise<string> {
        if (config.serverUrl.trim().length === 0) {
            throw new Error('请先填写服务器地址');
        }
        if (config.username.trim().length === 0 || config.password.length === 0) {
            throw new Error('请先填写用户名和密码');
        }
        const req: http.HttpRequest = http.createHttp();
        try {
            const response: http.HttpResponse = await req.request(this.snapshotUrl(config.serverUrl), {
                method: http.RequestMethod.GET,
                header: {
                    'Authorization': this.authHeader(config),
                    'Accept': '*/*'
                },
                expectDataType: http.HttpDataType.STRING,
                connectTimeout: 15000,
                readTimeout: 15000
            });
            const code: number = response.responseCode;
            if (code >= 200 && code < 300) {
                return '连接成功（服务器返回 ' + code + '）';
            }
            if (code === 404) {
                return '连接成功（服务器可达，云端快照尚不存在）';
            }
            if (code === 401 || code === 403) {
                throw new Error('认证失败，请检查用户名/应用密码（' + code + '）');
            }
            throw new Error('服务器返回 ' + code);
        }
        catch (e) {
            const msg: string = (e as BusinessError).message ?? (e as Error).message;
            throw new Error('连接失败：' + msg);
        }
        finally {
            req.destroy();
        }
    }
    /** 上传到云端：导出快照 -> PUT JSON */
    async upload(): Promise<string> {
        const config: WebDavConfig = await ConfigService.getWebDavConfig();
        if (config.serverUrl.trim().length === 0) {
            throw new Error('请先配置 WebDAV');
        }
        const snapshot: BackupSnapshot = await this.memoryService.exportSnapshot();
        const body: string = JSON.stringify(snapshot);
        const req: http.HttpRequest = http.createHttp();
        try {
            const response: http.HttpResponse = await req.request(this.snapshotUrl(config.serverUrl), {
                method: http.RequestMethod.PUT,
                header: {
                    'Authorization': this.authHeader(config),
                    'Content-Type': 'application/json; charset=utf-8'
                },
                extraData: body,
                expectDataType: http.HttpDataType.STRING,
                connectTimeout: 20000,
                readTimeout: 20000
            });
            const code: number = response.responseCode;
            if (code < 200 || code >= 300) {
                throw new Error('上传失败，服务器返回 ' + code);
            }
            await ConfigService.touchWebDavSync(Date.now());
            Logger.info(TAG, '快照已上传：' + body.length + ' 字节');
            return '已上传（记忆 ' + snapshot.memories.length + ' / 便签 ' + snapshot.notes.length +
                ' / 对话 ' + snapshot.chatMessages.length + ' 条）';
        }
        catch (e) {
            throw new Error('上传失败：' + (e as BusinessError).message);
        }
        finally {
            req.destroy();
        }
    }
    /** 从云端恢复：GET JSON -> 解析 -> 覆盖本机（操作前建议先上传备份） */
    async download(): Promise<string> {
        const config: WebDavConfig = await ConfigService.getWebDavConfig();
        if (config.serverUrl.trim().length === 0) {
            throw new Error('请先配置 WebDAV');
        }
        const req: http.HttpRequest = http.createHttp();
        try {
            const response: http.HttpResponse = await req.request(this.snapshotUrl(config.serverUrl), {
                method: http.RequestMethod.GET,
                header: {
                    'Authorization': this.authHeader(config),
                    'Accept': 'application/json'
                },
                expectDataType: http.HttpDataType.STRING,
                connectTimeout: 20000,
                readTimeout: 20000
            });
            const code: number = response.responseCode;
            if (code < 200 || code >= 300) {
                throw new Error('下载失败，服务器返回 ' + code);
            }
            const raw: string = typeof response.result === 'string' ? response.result : String(response.result);
            const snapshot = JSON.parse(raw) as BackupSnapshot;
            const counts: number[] = await this.memoryService.importSnapshot(snapshot);
            await ConfigService.touchWebDavSync(Date.now());
            Logger.info(TAG, '快照已恢复');
            return '已恢复：记忆 ' + counts[0] + ' / 便签 ' + counts[1] + ' / 对话 ' + counts[2] + ' 条';
        }
        catch (e) {
            throw new Error('恢复失败：' + (e as BusinessError).message);
        }
        finally {
            req.destroy();
        }
    }
    /** 自动同步：仅在开启且有配置时上传（前台触发，非后台定时任务） */
    async autoSyncIfEnabled(): Promise<string> {
        const config: WebDavConfig = await ConfigService.getWebDavConfig();
        if (!config.autoSync || config.serverUrl.trim().length === 0) {
            return '';
        }
        return await this.upload();
    }
}
