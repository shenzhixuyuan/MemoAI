import util from "@ohos:util";
/**
 * SSE 行缓冲（摘取并简化自 Cube Chat 的 StreamLineAccumulator，MIT 协议）。
 * 网络层给的是任意切分的字节块，一行 `data: {...}\n` 可能跨 2~3 个 chunk。
 * 本类把字节累积起来，只在遇到 \n 时吐出完整一行；结束时 flush 残留。
 */
export class SseLineBuffer {
    private pending: number[] = [];
    /** 喂入一块字节，返回若干个完整行（不含换行符） */
    append(chunk: ArrayBuffer): string[] {
        const bytes: Uint8Array = new Uint8Array(chunk);
        const lines: string[] = [];
        for (let i: number = 0; i < bytes.length; i++) {
            const b: number = bytes[i];
            if (b === 10) { // \n
                lines.push(this.decode(this.pending));
                this.pending = [];
            }
            else if (b !== 13) { // 忽略 \r
                this.pending.push(b);
            }
        }
        return lines;
    }
    /** 流结束后处理最后一行（可能没有结尾换行） */
    flush(): string | undefined {
        if (this.pending.length === 0) {
            return undefined;
        }
        const line: string = this.decode(this.pending);
        this.pending = [];
        return line;
    }
    reset(): void {
        this.pending = [];
    }
    private decode(bytes: number[]): string {
        if (bytes.length === 0) {
            return '';
        }
        const arr: Uint8Array = new Uint8Array(bytes.length);
        for (let i: number = 0; i < bytes.length; i++) {
            arr[i] = bytes[i];
        }
        const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
        return decoder.decodeToString(arr);
    }
}
/** 解析一行 SSE，提取 data 载荷；返回 undefined 表示非数据行 */
export function parseSseData(line: string): string | undefined {
    const trimmed: string = line.trim();
    if (trimmed.length === 0 || trimmed.startsWith(':')) {
        return undefined;
    }
    if (!trimmed.startsWith('data:')) {
        return undefined; // 忽略 event: / id: / retry: 等
    }
    let data: string = trimmed.substring(5);
    if (data.startsWith(' ')) {
        data = data.substring(1);
    }
    if (data === '[DONE]') {
        return undefined;
    }
    return data;
}
