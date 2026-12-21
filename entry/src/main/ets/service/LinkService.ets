/**
 * 打开外部链接。
 *
 * 为什么单独抽一层：引用角标 `[1]`、正文里的 Markdown 链接、消息下方的「参考来源」列表
 * 三处都要跳同一个地方，逻辑只该有一份 —— 尤其「哪些 URL 算安全」这条判断必须统一。
 *
 * 为什么不用 Web 组件自己开一个页：系统浏览器有用户的登录态、密码管理器、广告拦截，
 * 而且用户点「返回」能回到我们的应用；自己套 Web 会多一层退不出去的历史栈。
 */
import { common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppContext } from '../common/AppContext';
import { Logger } from '../common/Logger';

const TAG: string = 'Link';

/** 只放行 http/https。javascript: / file: / data: 一律拒绝 —— 它们能被用来执行脚本或读本地文件 */
const SAFE_URL: RegExp = /^https?:\/\/[^\s]+$/i;

export class LinkService {
  /** 这个地址能不能打开（给调用方做「没链接就不显示入口」的判断用） */
  static isOpenable(url: string): boolean {
    return url !== undefined && url !== null && SAFE_URL.test(url.trim());
  }

  /**
   * 用系统浏览器打开。返回是否真的发起了跳转。
   *
   * 失败一律只记日志、不弹错：链接打不开不是用户正在做的事的错，
   * 弹一个「打开失败」反而比没反应更让人困惑。
   */
  static open(url: string): boolean {
    const target: string = (url ?? '').trim();
    if (!LinkService.isOpenable(target)) {
      Logger.warn(TAG, '拒绝打开非 http(s) 地址：' + target);
      return false;
    }
    try {
      const context: common.UIAbilityContext = AppContext.get() as common.UIAbilityContext;      const want: Want = {
        action: 'ohos.want.action.viewData',
        uri: target
      };
      context.startAbility(want).catch((e: BusinessError): void => {
        Logger.warn(TAG, '打开链接失败：' + e.code + ' ' + e.message);
      });
      return true;
    } catch (e) {
      Logger.warn(TAG, '打开链接异常：' + (e as Error).message);
      return false;
    }
  }
}
