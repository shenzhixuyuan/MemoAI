import type AbilityConstant from "@ohos:app.ability.AbilityConstant";
import UIAbility from "@ohos:app.ability.UIAbility";
import type Want from "@ohos:app.ability.Want";
import hilog from "@ohos:hilog";
import type window from "@ohos:window";
import { AppContext } from "@normalized:N&&&entry/src/main/ets/common/AppContext&";
import { MemoryDb } from "@normalized:N&&&entry/src/main/ets/data/MemoryDb&";
import { WebDavService } from "@normalized:N&&&entry/src/main/ets/service/WebDavService&";
import { ConfigService } from "@normalized:N&&&entry/src/main/ets/service/ConfigService&";
const TAG: string = 'MemoryMateEntryAbility';
export default class EntryAbility extends UIAbility {
    onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
        hilog.info(0x0000, TAG, 'onCreate');
        // 保存全局 context，供数据库 / 偏好设置使用
        AppContext.set(this.context);
        // 初始化记忆库（建表），异步不阻塞 UI 启动
        MemoryDb.getInstance().init(this.context).catch((err: Error) => {
            hilog.error(0x0000, TAG, 'init db failed: %{public}s', err.message);
        });
    }
    onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
        hilog.info(0x0000, TAG, 'onNewWant');
    }
    onDestroy(): void {
        hilog.info(0x0000, TAG, 'onDestroy');
    }
    onWindowStageCreate(windowStage: window.WindowStage): void {
        hilog.info(0x0000, TAG, 'onWindowStageCreate');
        windowStage.loadContent('pages/Index', (err) => {
            if (err.code) {
                hilog.error(0x0000, TAG, 'loadContent failed: %{public}d', err.code);
                return;
            }
            hilog.info(0x0000, TAG, 'loadContent success');
        });
    }
    onWindowStageDestroy(): void {
        hilog.info(0x0000, TAG, 'onWindowStageDestroy');
    }
    onForeground(): void {
        hilog.info(0x0000, TAG, 'onForeground');
        // WebDAV 自动同步：仅在用户开启且已配置时上传快照；异步不阻塞 UI
        ConfigService.getWebDavConfig().then((config): void => {
            if (config.autoSync && config.serverUrl.trim().length > 0) {
                new WebDavService().autoSyncIfEnabled()
                    .then((msg: string): void => { hilog.info(0x0000, TAG, 'auto sync: %{public}s', msg); })
                    .catch((err: Error): void => { hilog.error(0x0000, TAG, 'auto sync failed: %{public}s', err.message); });
            }
        }).catch((err: Error): void => {
            hilog.error(0x0000, TAG, 'read dav config failed: %{public}s', err.message);
        });
    }
    onBackground(): void {
        hilog.info(0x0000, TAG, 'onBackground');
    }
}
