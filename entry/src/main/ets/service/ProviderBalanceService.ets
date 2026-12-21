import { http } from '@kit.NetworkKit';
import { Logger } from '../common/Logger';

const TAG: string = 'ProviderBalance';
const TIMEOUT: number = 8000;

/**
 * 余额查询结果。
 * 只有「真的开放了余额接口」的服务商才查得出来，其余一律 unsupported ——
 * 编一个假余额比不显示更糟，用户会拿它当真的用来判断该不该充值。
 */
export interface BalanceResult {
  state: string;   // ok / unsupported / error / empty
  amount: string;  // 形如 ¥12.34，unsupported / error 时为空
  detail: string;  // 充值 / 赠送拆分，可为空
  error: string;
}

/** DeepSeek：GET /user/balance */
interface DsInfo {
  currency?: string;
  total_balance?: string;
  granted_balance?: string;
  topped_up_balance?: string;
}
interface DsResp {
  is_available?: boolean;
  balance_infos?: DsInfo[];
}

/** 硅基流动：GET /v1/user/info */
interface SfData {
  balance?: string;
  chargeBalance?: string;
  totalBalance?: string;
}
interface SfResp {
  code?: number;
  message?: string;
  data?: SfData;
}

/** Moonshot：GET /v1/users/me/balance */
interface MoData {
  available_balance?: number;
  voucher_balance?: number;
  cash_balance?: number;
}
interface MoResp {
  code?: number;
  message?: string;
  data?: MoData;
}

/**
 * 服务商余额。
 *
 * 现状（2026-12）：公开余额接口只有三家 —— DeepSeek `/user/balance`、
 * 硅基流动 `/v1/user/info`、Moonshot `/v1/users/me/balance`。
 * OpenAI、通义、智谱都没有对个人开放的余额查询，强行做只能靠猜。
 *
 * 判定按域名，不按显示名：用户可以把名字改成任意值，域名才是真实指向。
 */
export class ProviderBalanceService {
  /** 是否支持查询（用于卡片上提前显示「不支持」而不是点了才报错） */
  static supports(baseUrl: string): boolean {
    return ProviderBalanceService.kindOf(baseUrl).length > 0;
  }

  static async query(baseUrl: string, apiKey: string): Promise<BalanceResult> {
    const kind: string = ProviderBalanceService.kindOf(baseUrl);
    if (kind.length === 0) {
      return {
        state: 'unsupported', amount: '', detail: '', error: ''
      };
    }
    const key: string = apiKey.trim();
    if (key.length === 0) {
      return {
        state: 'empty', amount: '', detail: '', error: '还没填密钥'
      };
    }
    const origin: string = ProviderBalanceService.originOf(baseUrl);
    let url: string = '';
    if (kind === 'deepseek') {
      url = origin + '/user/balance';
    } else if (kind === 'siliconflow') {
      url = origin + '/v1/user/info';
    } else {
      url = origin + '/v1/users/me/balance';
    }
    const raw: string = await ProviderBalanceService.get(url, key);
    return ProviderBalanceService.parse(kind, raw);
  }

  private static kindOf(baseUrl: string): string {
    const u: string = baseUrl.toLowerCase();
    if (u.indexOf('api.deepseek.com') >= 0) {
      return 'deepseek';
    }
    if (u.indexOf('api.siliconflow.cn') >= 0 || u.indexOf('api.siliconflow.com') >= 0) {
      return 'siliconflow';
    }
    if (u.indexOf('api.moonshot.cn') >= 0 || u.indexOf('api.moonshot.ai') >= 0) {
      return 'moonshot';
    }
    return '';
  }

  /** 只保留 scheme + host：余额接口的路径和 chat/completions 不在同一层 */
  private static originOf(baseUrl: string): string {
    const m: RegExpMatchArray | null = baseUrl.trim().match(/^(https?:\/\/[^\/]+)/i);
    return m !== null && m.length > 1 ? m[1] : baseUrl.trim();
  }

  private static async get(url: string, key: string): Promise<string> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await req.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'Authorization': 'Bearer ' + key,
          'Accept': 'application/json'
        },
        connectTimeout: TIMEOUT,
        readTimeout: TIMEOUT,
        expectDataType: http.HttpDataType.STRING
      });
      const text: string = String(resp.result);
      if (resp.responseCode === 401 || resp.responseCode === 403) {
        throw new Error('密钥无效或无权限');
      }
      if (resp.responseCode !== 200) {
        throw new Error('HTTP ' + resp.responseCode);
      }
      return text;
    } catch (e) {
      const msg: string = (e as Error).message;
      Logger.warn(TAG, '余额查询失败：' + url + ' → ' + msg);
      throw new Error(msg.length > 0 ? msg : '网络不通');
    } finally {
      req.destroy();
    }
  }

  private static parse(kind: string, raw: string): BalanceResult {
    if (kind === 'deepseek') {
      return ProviderBalanceService.parseDeepSeek(raw);
    }
    if (kind === 'siliconflow') {
      return ProviderBalanceService.parseSiliconFlow(raw);
    }
    return ProviderBalanceService.parseMoonshot(raw);
  }

  private static parseDeepSeek(raw: string): BalanceResult {
    let resp: DsResp;
    try {
      resp = JSON.parse(raw) as DsResp;
    } catch (e) {
      throw new Error('返回内容不是 JSON');
    }
    const infos: DsInfo[] = resp.balance_infos ?? [];
    if (infos.length === 0) {
      return { state: 'ok', amount: '¥0.00', detail: '账户暂无可查询余额', error: '' };
    }
    // 优先人民币账户；只有美元账户时也照实显示
    let info: DsInfo = infos[0];
    for (const i of infos) {
      if ((i.currency ?? '').toUpperCase() === 'CNY') {
        info = i;
        break;
      }
    }
    const cur: string = (info.currency ?? 'CNY').toUpperCase() === 'USD' ? '$' : '¥';
    const total: number = ProviderBalanceService.num(info.total_balance);
    const given: number = ProviderBalanceService.num(info.granted_balance);
    const paid: number = ProviderBalanceService.num(info.topped_up_balance);
    // 总额已经显示在左边了，再列一遍「充值 x · 赠送 y」纯属重复；
    // 只有赠送额度不为零时才值得单独说一句（那部分不能提现）
    const detail: string = given > 0
      ? '含赠送 ' + ProviderBalanceService.money(cur, given) : '';
    let amount: string = ProviderBalanceService.money(cur, total);
    if (resp.is_available === false) {
      amount = amount + '（账户不可用）';
    }
    return { state: 'ok', amount: amount, detail: detail, error: '' };
  }

  private static parseSiliconFlow(raw: string): BalanceResult {
    let resp: SfResp;
    try {
      resp = JSON.parse(raw) as SfResp;
    } catch (e) {
      throw new Error('返回内容不是 JSON');
    }
    if (resp.code !== undefined && resp.code !== 20000 && resp.data === undefined) {
      const reason: string = resp.message !== undefined ? resp.message : String(resp.code);
      throw new Error('服务商返回：' + reason);
    }
    const data: SfData = resp.data ?? {};
    const total: number = ProviderBalanceService.num(data.totalBalance ?? data.balance);
    const paid: number = ProviderBalanceService.num(data.chargeBalance);
    const detail: string = paid > 0 && Math.abs(paid - total) > 0.005
      ? '含充值 ¥' + paid.toFixed(2) : '';
    return { state: 'ok', amount: '¥' + total.toFixed(2), detail: detail, error: '' };
  }

  private static parseMoonshot(raw: string): BalanceResult {
    let resp: MoResp;
    try {
      resp = JSON.parse(raw) as MoResp;
    } catch (e) {
      throw new Error('返回内容不是 JSON');
    }
    if (resp.code !== undefined && resp.code !== 0) {
      const reason: string = resp.message !== undefined ? resp.message : String(resp.code);
      throw new Error('服务商返回：' + reason);
    }
    const data: MoData = resp.data ?? {};
    const avail: number = ProviderBalanceService.num(data.available_balance);
    const cash: number = ProviderBalanceService.num(data.cash_balance);
    const voucher: number = ProviderBalanceService.num(data.voucher_balance);
    const detail: string = voucher > 0 ? '含代金券 ¥' + voucher.toFixed(2) : '';
    return { state: 'ok', amount: '¥' + avail.toFixed(2), detail: detail, error: '' };
  }

  /** 后端把金额写成字符串（DeepSeek）或数字（Moonshot），统一收成 number */
  private static num(v: string | number | undefined): number {
    if (v === undefined) {
      return 0;
    }
    const n: number = typeof v === 'number' ? v : Number(v);
    return isNaN(n) ? 0 : n;
  }

  private static money(cur: string, v: number): string {
    return cur + v.toFixed(2);
  }
}
