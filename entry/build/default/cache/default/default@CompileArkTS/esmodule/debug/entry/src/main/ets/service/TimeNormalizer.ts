/**
 * 相对时间归一化。
 *
 * 为什么需要：记忆里如果写「明天开会」，过了几天再召回时模型不知道"明天"是哪天，
 * 等于没信息。写入前把相对说法换成绝对日期，喂给 AI 的永远是明确时间。
 *
 * 覆盖范围（按处理顺序）：
 *   1. 日：大后天 / 后天 / 明天 / 今天 / 今日 / 昨天 / 昨日 / 前天（含「明儿 / 今儿 / 昨儿」）
 *   2. 周 + 星期几：下下周三 / 下周三 / 上周三 / 本周三 / 这周三 / 周三 / 星期三
 *      ——「每周三」是周期习惯，不替换
 *   3. 单独的周：下周 / 上周 / 本周 / 这周 → 「该周周一 那一周」
 *   4. 月：上个月 / 下个月 / 这个月 / 本月 → 「YYYY年M月」
 *   5. 年：前年 / 去年 / 今年 / 明年 / 后年 → 「YYYY年」
 *   6. N 天后 / N 周后 / N 个月后 / N 年后
 *   7. X月X日 / X月X号（补当年）
 *   8. 时段 + N点：上午9点 → 09:00（24 小时制）
 *   9. 单独时段：凌晨 02:00 / 清晨 06:00 / 早上 08:00 / 上午 10:00 / 中午 12:00 /
 *                下午 15:00 / 傍晚 18:00 / 晚上 20:00 / 夜里 22:00 / 半夜 23:00
 *      —— 文本里带上代表时刻，同时给出时间戳
 *
 * 时间戳规则（timestamp，毫秒）：
 *   - 日级词 → 当天 00:00
 *   - 周末尾 / 单独周 → 该周周一 00:00
 *   - 月 → 该月 1 日 00:00；年 → 该年 1 月 1 日 00:00
 *   - 若同句里还有「N点 / 时段」，把小时合并进上面的日期（「明天下午3点」→ 明天 15:00）
 *   - 一个都没识别到 → 0
 */
export interface NormalizedTime {
    text: string; // 替换后的文本
    timestamp: number; // 解析到的毫秒时间戳，未识别到时间为 0
}
/** 日级相对词（长词在前，避免「今天」吃掉「今天」以外的词） */
const DAY_WORDS: string[] = ['大后天', '后天', '明天', '今天', '今日', '昨天', '昨日', '前天', '明儿', '今儿', '昨儿'];
const DAY_OFFSETS: number[] = [3, 2, 1, 0, 0, -1, -1, -2, 1, 0, -1];
/** 周前缀：下下周 / 下周 / 上周 / 本周 / 这周 */
const WEEK_PREFIX: string[] = ['下下个星期', '下下个周', '下下周', '下个星期', '下个周', '下周', '上个星期', '上个周', '上周', '这个星期', '这个周', '本周', '这周'];
const WEEK_PREFIX_OFFSETS: number[] = [14, 14, 14, 7, 7, 7, -7, -7, -7, 0, 0, 0, 0];
/** 单独的月词（长词在前，「上上个月」不能被「上个月」咬掉） */
const MONTH_WORDS: string[] = ['上个季度', '上上个月', '下下个月', '上个月', '下个月', '这个月', '本月'];
const MONTH_DELTAS: number[] = [-3, -2, 2, -1, 1, 0, 0];
/** 周末：换成具体那个周六 */
const WEEKEND_WORDS: string[] = ['下下周末', '这个周末', '上个周末', '下周末', '上周末', '本周末', '这周末'];
const WEEKEND_OFFSETS: number[] = [14, 0, -7, 7, -7, 0, 0];
/** 年词 */
const YEAR_WORDS: string[] = ['前年', '去年', '今年', '明年', '后年'];
const YEAR_DELTAS: number[] = [-2, -1, 0, 1, 2];
/** 时段词 + 代表时刻（24 小时制整数） */
const PERIOD_WORDS: string[] = ['凌晨', '清晨', '早晨', '早上', '上午', '中午', '下午', '傍晚', '晚上', '夜里', '半夜'];
const PERIOD_HOURS: number[] = [2, 6, 8, 8, 10, 12, 15, 18, 20, 22, 23];
export class TimeNormalizer {
    /** 把文本里的相对时间换成绝对日期，返回新文本与解析到的时间戳 */
    static normalize(input: string, now: number = Date.now()): NormalizedTime {
        let text: string = input === undefined || input === null ? '' : String(input);
        let latest: number = 0;
        let hourHint: number = -1;
        let minuteHint: number = 0;
        // 1) 日级相对词
        for (let i: number = 0; i < DAY_WORDS.length; i++) {
            if (text.indexOf(DAY_WORDS[i]) >= 0) {
                const d: Date = TimeNormalizer.addDays(now, DAY_OFFSETS[i]);
                text = text.split(DAY_WORDS[i]).join(TimeNormalizer.formatDate(d));
                if (latest === 0) {
                    latest = TimeNormalizer.startOfDay(d).getTime();
                }
            }
        }
        // 2) 周前缀 + 星期几（必须先于「单独的周」处理，否则「下周三」会被拆掉）
        const weekNames: string[] = ['一', '二', '三', '四', '五', '六', '日', '天'];
        const weekNums: number[] = [1, 2, 3, 4, 5, 6, 7, 7];
        for (let p: number = 0; p < WEEK_PREFIX.length; p++) {
            for (let i: number = 0; i < weekNames.length; i++) {
                const token: string = WEEK_PREFIX[p] + weekNames[i];
                if (text.indexOf(token) >= 0) {
                    const d: Date = TimeNormalizer.weekDay(now, weekNums[i], WEEK_PREFIX_OFFSETS[p]);
                    text = text.split(token).join(TimeNormalizer.formatDate(d));
                    if (latest === 0) {
                        latest = TimeNormalizer.startOfDay(d).getTime();
                    }
                }
            }
        }
        // 2.5) 周末：换成具体那个周六（必须先于「单独的周」，否则「这周末」会被拆成「这周」
        for (let i: number = 0; i < WEEKEND_WORDS.length; i++) {
            if (text.indexOf(WEEKEND_WORDS[i]) >= 0) {
                const sat: Date = TimeNormalizer.weekDay(now, 6, WEEKEND_OFFSETS[i]);
                text = text.split(WEEKEND_WORDS[i]).join(TimeNormalizer.formatDate(sat) + '那个周末');
                if (latest === 0) {
                    latest = TimeNormalizer.startOfDay(sat).getTime();
                }
            }
        }
        // 3) 单独的周：换成「该周周一 那一周」
        for (let p: number = 0; p < WEEK_PREFIX.length; p++) {
            if (text.indexOf(WEEK_PREFIX[p]) >= 0) {
                const monday: Date = TimeNormalizer.weekDay(now, 1, WEEK_PREFIX_OFFSETS[p]);
                text = text.split(WEEK_PREFIX[p]).join(TimeNormalizer.formatDate(monday) + '那一周');
                if (latest === 0) {
                    latest = TimeNormalizer.startOfDay(monday).getTime();
                }
            }
        }
        // 4) 单独的「周三 / 星期四」按本周算；
        //    但「每周三」「每星期三」是周期性习惯，不是某一天，绝不能改写成具体日期
        for (let i: number = 0; i < weekNames.length; i++) {
            const token1: string = '周' + weekNames[i];
            const token2: string = '星期' + weekNames[i];
            const d: Date = TimeNormalizer.weekDay(now, weekNums[i], 0);
            const abs: string = TimeNormalizer.formatDate(d);
            const next1: string = TimeNormalizer.replaceRecurring(text, token1, abs);
            if (next1 !== text) {
                text = next1;
                if (latest === 0) {
                    latest = TimeNormalizer.startOfDay(d).getTime();
                }
            }
            const next2: string = TimeNormalizer.replaceRecurring(text, token2, abs);
            if (next2 !== text) {
                text = next2;
                if (latest === 0) {
                    latest = TimeNormalizer.startOfDay(d).getTime();
                }
            }
        }
        // 5) 月：「下个月15号」先整体换成具体日期，再处理裸「下个月」
        for (let i: number = 0; i < MONTH_WORDS.length; i++) {
            const re: RegExp = new RegExp('(' + MONTH_WORDS[i] + ')\\s*(\\d{1,2})\\s*[日号]');
            let m: RegExpExecArray | null = re.exec(text);
            while (m !== null) {
                const base: Date = new Date(now);
                const d: Date = new Date(base.getFullYear(), base.getMonth() + MONTH_DELTAS[i], Number(m[2]));
                text = text.substring(0, m.index) + TimeNormalizer.formatDate(d) + text.substring(m.index + m[0].length);
                if (latest === 0) {
                    latest = TimeNormalizer.startOfDay(d).getTime();
                }
                m = re.exec(text);
            }
            if (text.indexOf(MONTH_WORDS[i]) >= 0) {
                const base: Date = new Date(now);
                const d: Date = new Date(base.getFullYear(), base.getMonth() + MONTH_DELTAS[i], 1);
                text = text.split(MONTH_WORDS[i]).join(TimeNormalizer.formatMonth(d));
                if (latest === 0) {
                    latest = d.getTime();
                }
            }
        }
        // 6) 年
        for (let i: number = 0; i < YEAR_WORDS.length; i++) {
            if (text.indexOf(YEAR_WORDS[i]) >= 0) {
                const base: Date = new Date(now);
                const d: Date = new Date(base.getFullYear() + YEAR_DELTAS[i], 0, 1);
                text = text.split(YEAR_WORDS[i]).join(TimeNormalizer.formatYear(d));
                if (latest === 0) {
                    latest = d.getTime();
                }
            }
        }
        // 7) N 天后 / N 周后 / N 个月后 / N 年后（最多 8 处，防死循环）
        for (let guard: number = 0; guard < 8; guard++) {
            const mo: RegExpExecArray | null = /(\d{1,3})\s*(天|周|个?月|年)\s*(?:之)?后/.exec(text);
            if (mo === null) {
                break;
            }
            const n: number = Number(mo[1]);
            const unit: string = mo[2];
            const base: Date = new Date(now);
            let d: Date = TimeNormalizer.addDays(now, n);
            if (unit === '周') {
                d = TimeNormalizer.addDays(now, n * 7);
            }
            else if (unit === '年') {
                d = new Date(base.getFullYear() + n, base.getMonth(), base.getDate());
            }
            else if (unit !== '天') {
                d = new Date(base.getFullYear(), base.getMonth() + n, base.getDate());
            }
            const abs: string = TimeNormalizer.formatDate(d);
            text = text.substring(0, mo.index) + abs + text.substring(mo.index + mo[0].length);
            if (latest === 0) {
                latest = TimeNormalizer.startOfDay(d).getTime();
            }
        }
        // 8) 完整日期优先（YYYY年M月D日），它最可靠，直接覆盖前面月/年级别的粗粒度时间；
        //    其次才是 X月X日 / X月X号 —— 补上今年（跳过前面已带年份的，避免套两层年份）。
        const mFull: RegExpExecArray | null = /(\d{4})年(\d{1,2})月(\d{1,2})[日号]/.exec(text);
        if (mFull !== null) {
            const d: Date = new Date(Number(mFull[1]), Number(mFull[2]) - 1, Number(mFull[3]));
            latest = TimeNormalizer.startOfDay(d).getTime();
        }
        else {
            const m3: RegExpExecArray | null = /(\d{1,2})月(\d{1,2})[日号]/.exec(text);
            if (m3 !== null && (m3.index === 0 || text.charAt(m3.index - 1) !== '年')) {
                const base: Date = new Date(now);
                const d: Date = new Date(base.getFullYear(), Number(m3[1]) - 1, Number(m3[2]));
                text = text.substring(0, m3.index) + TimeNormalizer.formatDate(d) + text.substring(m3.index + m3[0].length);
                if (latest === 0) {
                    latest = TimeNormalizer.startOfDay(d).getTime();
                }
            }
        }
        // 8.5) 中文数字小时 → 阿拉伯数字（「早上八点」→「早上8点」），必须在时段处理之前。
        //      「一点」常作副词（早一点 / 有一点），只有跟在时段词后面时才当小时。
        const cnRe: RegExp = /([零一二三四五六七八九十两]{1,3})([点時时])/;
        let cm: RegExpExecArray | null = cnRe.exec(text);
        let cnGuard: number = 0;
        while (cm !== null && cnGuard < 6) {
            const h: number = TimeNormalizer.cnHour(cm[1]);
            if (h <= 0 || (cm[1] === '一' && !TimeNormalizer.afterPeriod(text, cm.index))) {
                break;
            }
            text = text.substring(0, cm.index) + String(h) + cm[2] + text.substring(cm.index + cm[0].length);
            cm = cnRe.exec(text);
            cnGuard++;
        }
        // 「半年后 / 半个月后」不在 N 单位后 的规则里，单独补（要同时给出时间戳）
        if (text.indexOf('半年后') >= 0) {
            const d: Date = TimeNormalizer.addMonths(now, 6);
            text = text.split('半年后').join(TimeNormalizer.formatDate(d));
            if (latest === 0) {
                latest = TimeNormalizer.startOfDay(d).getTime();
            }
        }
        if (text.indexOf('半个月后') >= 0) {
            const d: Date = TimeNormalizer.addDays(now, 15);
            text = text.split('半个月后').join(TimeNormalizer.formatDate(d));
            if (latest === 0) {
                latest = TimeNormalizer.startOfDay(d).getTime();
            }
        }
        // 9) 时段 + N点 → 24 小时制（「晚上8点」→ 20:00；「8点半」→ 20:30）
        for (let i: number = 0; i < PERIOD_WORDS.length; i++) {
            const re: RegExp = new RegExp('(' + PERIOD_WORDS[i] + ')\\s*(\\d{1,2})\\s*[点:时]\\s*(半)?');
            let m: RegExpExecArray | null = re.exec(text);
            while (m !== null) {
                const hour: number = TimeNormalizer.toHour24(PERIOD_WORDS[i], Number(m[2]));
                const minute: number = m[3] === '半' ? 30 : 0;
                const clock: string = TimeNormalizer.formatClock(hour, minute);
                text = text.substring(0, m.index) + clock + text.substring(m.index + m[0].length);
                if (hourHint < 0) {
                    hourHint = hour;
                    minuteHint = minute;
                }
                m = re.exec(text);
            }
        }
        // 10) 「N点」不带时段（「3点开会」）→ 03:00
        for (let guard: number = 0; guard < 4; guard++) {
            const mc: RegExpExecArray | null = /(^|[^0-9])(\d{1,2})\s*[点時时]\s*(半)?/.exec(text);
            if (mc === null || Number(mc[2]) > 24) {
                break;
            }
            const hour: number = Number(mc[2]) % 24;
            const minute: number = mc[3] === '半' ? 30 : 0;
            const clock: string = TimeNormalizer.formatClock(hour, minute);
            const start: number = mc.index + mc[1].length;
            text = text.substring(0, start) + clock + text.substring(start + mc[0].length - mc[1].length);
            if (hourHint < 0) {
                hourHint = hour;
                minuteHint = minute;
            }
        }
        // 11) 单独时段词（后面没有跟具体点钟）→ 带上代表时刻。
        //     只补文本里的时刻、不单独造时间戳：这类说法多半是习惯（「一般晚上跑步」），
        //     强行给它挂上今天的 20:00 会让一条习惯被当成今天发生的事。
        //     句子里若还有「今天 / 明天 / 上周」等日期词，第 12 步会把小时并进那一天。
        for (let i: number = 0; i < PERIOD_WORDS.length; i++) {
            const token: string = PERIOD_WORDS[i];
            if (text.indexOf(token) >= 0) {
                const hour: number = PERIOD_HOURS[i];
                text = text.split(token).join(token + TimeNormalizer.formatClock(hour, 0));
                if (hourHint < 0) {
                    hourHint = hour;
                }
            }
        }
        // 12) 合并：先有日期、后有小时 → 把小时并进当天
        if (latest > 0 && hourHint >= 0) {
            const d: Date = new Date(latest);
            if (d.getHours() === 0 && d.getMinutes() === 0) {
                d.setHours(hourHint, minuteHint, 0, 0);
                latest = d.getTime();
            }
        }
        const result: NormalizedTime = { text: text, timestamp: latest };
        return result;
    }
    /** 中文数字小时 → 整数；解析不出返回 0（调用方据此放弃这一处） */
    private static cnHour(s: string): number {
        const digits: string = '零一二三四五六七八九';
        if (s === '两') {
            return 2;
        }
        if (s.indexOf('十') < 0) {
            const i: number = digits.indexOf(s);
            return i > 0 ? i : 0;
        }
        const parts: string[] = s.split('十');
        const tens: number = parts[0].length === 0 ? 1 : digits.indexOf(parts[0]);
        const ones: number = parts.length > 1 && parts[1].length > 0 ? digits.indexOf(parts[1]) : 0;
        return tens > 0 ? tens * 10 + (ones > 0 ? ones : 0) : 0;
    }
    /** 位置 idx 前面紧邻的是不是时段词（用于区分「早上一点」与「早一点」） */
    private static afterPeriod(text: string, idx: number): boolean {
        for (let i: number = 0; i < PERIOD_WORDS.length; i++) {
            const w: string = PERIOD_WORDS[i];
            if (idx >= w.length && text.substring(idx - w.length, idx) === w) {
                return true;
            }
        }
        return false;
    }
    /** 时段 + 小时 → 24 小时制 */
    private static toHour24(period: string, hour: number): number {
        let h: number = hour;
        if ((period === '下午' || period === '傍晚' || period === '晚上' || period === '夜里') && h < 12) {
            h = h + 12;
        }
        if (period === '半夜' && h === 12) {
            h = 0;
        }
        if (period === '凌晨' && h === 12) {
            h = 0;
        }
        if (period === '中午' && h < 11) {
            h = 12;
        }
        if (h >= 24) {
            h = h % 24;
        }
        return h;
    }
    /**
     * 替换 token，但跳过前面紧跟「每」的那种（「每周三」是周期习惯，不是具体某天）。
     * 用 split/join 会把周期性说法也改写掉，只能逐个位置判断。
     */
    private static replaceRecurring(text: string, token: string, abs: string): string {
        let s: string = text;
        let idx: number = s.indexOf(token);
        while (idx >= 0) {
            if (idx > 0 && s.charAt(idx - 1) === '每') {
                idx = s.indexOf(token, idx + token.length);
                continue;
            }
            s = s.substring(0, idx) + abs + s.substring(idx + token.length);
            idx = s.indexOf(token, idx + abs.length);
        }
        return s;
    }
    private static formatDate(d: Date): string {
        const m: number = d.getMonth() + 1;
        return String(d.getFullYear()) + '年' + String(m) + '月' + String(d.getDate()) + '日';
    }
    private static formatMonth(d: Date): string {
        return String(d.getFullYear()) + '年' + String(d.getMonth() + 1) + '月';
    }
    private static formatYear(d: Date): string {
        return String(d.getFullYear()) + '年';
    }
    private static formatClock(hour: number, minute: number = 0): string {
        const h: string = hour < 10 ? '0' + String(hour) : String(hour);
        const m: string = minute < 10 ? '0' + String(minute) : String(minute);
        return h + ':' + m;
    }
    /** 加 N 个月；目标月没有那一天时落到该月最后一天（1月31日 + 1 月 → 2月28/29日） */
    private static addMonths(now: number, months: number): Date {
        const base: Date = new Date(now);
        const day: number = base.getDate();
        const d: Date = new Date(base.getFullYear(), base.getMonth() + months, 1);
        const lastDay: number = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
        d.setDate(day > lastDay ? lastDay : day);
        return d;
    }
    private static startOfDay(d: Date): Date {
        const c: Date = new Date(d.getTime());
        c.setHours(0, 0, 0, 0);
        return c;
    }
    private static addDays(now: number, days: number): Date {
        const d: Date = new Date(now);
        d.setDate(d.getDate() + days);
        return d;
    }
    /** weekday: 1=周一 ... 7=周日；extraDays: 本周 0 / 下周 7 / 下下周 14 / 上周 -7 */
    private static weekDay(now: number, weekday: number, extraDays: number): Date {
        const d: Date = new Date(now);
        const dow: number = d.getDay(); // 0=周日
        const toMonday: number = dow === 0 ? -6 : 1 - dow;
        const monday: Date = TimeNormalizer.addDays(now, toMonday + extraDays);
        return TimeNormalizer.addDays(monday.getTime(), weekday - 1);
    }
}
