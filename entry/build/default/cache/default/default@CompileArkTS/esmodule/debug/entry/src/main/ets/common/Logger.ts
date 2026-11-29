import hilog from "@ohos:hilog";
const DOMAIN: number = 0x4D4D; // 'MM'
export class Logger {
    static info(tag: string, msg: string): void {
        hilog.info(DOMAIN, tag, '%{public}s', msg);
    }
    static warn(tag: string, msg: string): void {
        hilog.warn(DOMAIN, tag, '%{public}s', msg);
    }
    static error(tag: string, msg: string): void {
        hilog.error(DOMAIN, tag, '%{public}s', msg);
    }
    static debug(tag: string, msg: string): void {
        hilog.debug(DOMAIN, tag, '%{public}s', msg);
    }
    static stringify(obj: Object): string {
        try {
            return JSON.stringify(obj);
        }
        catch (e) {
            return String(obj);
        }
    }
}
