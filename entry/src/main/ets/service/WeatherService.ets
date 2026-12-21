import { geoLocationManager } from '@kit.LocationKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { Logger } from '../common/Logger';

const TAG: string = 'Weather';

/** 只申请模糊定位：天气按城市粒度就够，不需要精确到门牌，权限弹窗也更容易被接受 */
const PERM_LOCATION: Permissions = 'ohos.permission.APPROXIMATELY_LOCATION';

/** 定位结果（只留纬度经度，其余字段用不到） */
export interface GeoFix {
  latitude: number;
  longitude: number;
}

/**
 * 今日天气：定位 → 反查城市名 → 把**地址**填进输入框，天气数据交给模型自己查。
 *
 * 为什么不再自己拉天气接口：
 *  - 拼一长串「阴，9~15℃，湿度 77%，降水概率 98%，风速 6km/h」等于替模型把答案写了一半，
 *    既啰嗦又容易被它照抄成一段参数表；
 *  - 位置才是我们独有的信息（模型不知道你在哪），有了城市名它就能查，说得还比我们拼得自然。
 * 所以这里只做「我在哪」这一件事，其余留给模型。
 */
export class WeatherService {
  /** 申请定位权限；已经授过就直接返回 true */
  static async ensurePermission(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const tokenId: number = context.applicationInfo.accessTokenId;
      const status: abilityAccessCtrl.GrantStatus =
        await atManager.checkAccessToken(tokenId, PERM_LOCATION);
      if (status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        return true;
      }
      const result = await atManager.requestPermissionsFromUser(context, [PERM_LOCATION]);
      const codes: number[] = result.authResults;
      return codes.length > 0 && codes[0] === 0;
    } catch (e) {
      Logger.warn(TAG, '定位权限申请失败：' + (e as Error).message);
      return false;
    }
  }

  /** 取一次当前位置。FIRST_FIX + 8 秒超时：室内 GPS 常常要磨很久，等不起 */
  static async locate(): Promise<GeoFix> {
    const request: geoLocationManager.CurrentLocationRequest = {
      priority: geoLocationManager.LocationRequestPriority.FIRST_FIX,
      scenario: geoLocationManager.LocationRequestScenario.UNSET,
      timeoutMs: 8000
    };
    const loc: geoLocationManager.Location = await geoLocationManager.getCurrentLocation(request);
    return { latitude: loc.latitude, longitude: loc.longitude };
  }

  /**
   * 反查城市名。设备上没装地理编码服务时会抛错，
   * 这里绝不把整条链路带崩 —— 退化成空串，用户照样能问天气。
   */
  static async cityOf(fix: GeoFix): Promise<string> {
    try {
      const req: geoLocationManager.ReverseGeoCodeRequest = {
        latitude: fix.latitude, longitude: fix.longitude, maxItems: 1, locale: 'zh'
      };
      const list: geoLocationManager.GeoAddress[] = await geoLocationManager.getAddressesFromLocation(req);
      if (list.length === 0) {
        return '';
      }
      const a: geoLocationManager.GeoAddress = list[0];
      // 优先「城市 + 区」，没有城市就用省，再没有就用 placeName
      const city: string = a.locality !== undefined && a.locality.length > 0 ? a.locality : '';
      const province: string = a.administrativeArea !== undefined ? a.administrativeArea : '';
      const district: string = a.subLocality !== undefined ? a.subLocality : '';
      if (city.length > 0) {
        return district.length > 0 ? city + district : city;
      }
      if (province.length > 0) {
        return province;
      }
      return a.placeName !== undefined ? a.placeName : '';
    } catch (e) {
      Logger.warn(TAG, '反查城市失败：' + (e as Error).message);
      return '';
    }
  }

  /**
   * 拼出要填进输入框的那段话：**只给地址和日期**，天气本身交给模型去查。
   *
   * 为什么敢只给这么点：定位是我们独有、模型猜不到的信息，日期是查天气必须的锚点；
   * 其余参数（气温、湿度、降水概率）由模型自己查，既不会像参数表一样堆一屏，
   * 也不会因为两套数据源口径不同而对不上。
   *
   * 拿不到城市名时（地理编码不可用）就只留日期 —— 模型会追问在哪，比编一个地名好。
   * 定位失败则抛带人话的 Error，由调用方 toast + 退回默认提问。
   */
  static async composePrompt(context: common.UIAbilityContext): Promise<string> {
    const granted: boolean = await WeatherService.ensurePermission(context);
    if (!granted) {
      throw new Error('没给定位权限，取不到位置。可以在系统设置里给「记忆伙伴」打开定位权限');
    }
    const fix: GeoFix = await WeatherService.locate();
    const city: string = await WeatherService.cityOf(fix);
    const now: Date = new Date();
    const dateText: string = String(now.getMonth() + 1) + '月' + String(now.getDate()) + '日';
    if (city.length === 0) {
      return dateText + '的天气怎么样？';
    }
    return city + ' ' + dateText + '的天气怎么样？';
  }
}
