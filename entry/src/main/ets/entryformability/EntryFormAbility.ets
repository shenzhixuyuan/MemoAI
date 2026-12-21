import { FormExtensionAbility, formBindingData, formProvider } from '@kit.FormKit';
import { common, Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  parseSnapshot, toBinding, WidgetSnapshot,
  WIDGET_FORMS_STORE, WIDGET_KEY_FORM_IDS, WIDGET_KEY_SNAPSHOT, WIDGET_STORE
} from '../widget/WidgetModel';

const TAG: string = 'MemoryMateForm';
/** 系统注入的卡片唯一标识，用来在 onRemoveForm 里把它从列表里摘掉 */
const KEY_FORM_ID: string = 'ohos.extra.param.key.form_identity';

/**
 * 服务卡片的提供方。
 *
 * **只读快照，不碰数据库**：见 WidgetModel 顶部说明。
 * 不加任何业务逻辑，是为了让「桌面显示不对」永远只有一个排查点 ——
 * 要么宿主没写快照，要么这里没读到，不会牵扯到 RDB 加密与跨进程锁。
 */
export default class EntryFormAbility extends FormExtensionAbility {
  /**
   * 卡片被拖到桌面。必须**同步**返回第一帧数据，所以这里只能用同步 IO 读快照。
   * 读不到就返回空快照 —— 卡片会显示「去应用里写一条」的引导，而不是一块白板。
   */
  onAddForm(want: Want): formBindingData.FormBindingData {
    // 必须用 ApplicationContext：与宿主同目录，否则卡片进程读到的是一份空偏好
    const ctx: common.Context = this.context.getApplicationContext();
    const ids: string[] = EntryFormAbility.readIds(ctx);
    const formId: string = EntryFormAbility.wantFormId(want);
    if (formId.length > 0 && ids.indexOf(formId) < 0) {
      ids.push(formId);
      EntryFormAbility.writeIds(ctx, ids);
    }
    const raw: string = EntryFormAbility.readRaw(ctx);
    const snap: WidgetSnapshot = parseSnapshot(raw);
    hilog.info(0x0000, TAG, 'onAddForm %{public}s raw=%{public}d chips=%{public}d note=%{public}s',
      formId, raw.length, snap.chips.length, snap.noteTitle);
    // 普通对象字面量：框架按 key 展开，卡片里的 @LocalStorageProp 才读得到；
    // 把 formId 一起带下去，卡片点一下能把它传回来（多张便签卡靠它区分彼此）
    return formBindingData.createFormBindingData(toBinding(snap, formId));
  }

  /**
   * 系统到点刷新（updateDuration 30 分钟一次）。
   * 这里主动 updateForm 一次而不是返回数据：卡片进程拿到的是系统给的空壳，
   * 重新推一份才能保证和宿主最后一次写的快照一致。
   */
  onUpdateForm(formId: string): void {
    const ctx: common.Context = this.context.getApplicationContext();
    const snap: WidgetSnapshot = parseSnapshot(EntryFormAbility.readRaw(ctx));
    formProvider.updateForm(formId, formBindingData.createFormBindingData(toBinding(snap, formId)))
      .catch((err: Error): void => {
        hilog.warn(0x0000, TAG, 'onUpdateForm failed: %{public}s', err.message);
      });
  }

  /** 卡片被从桌面移除：把 formId 摘掉，宿主下次 sync 不会再往一个不存在的卡片推数据 */
  onRemoveForm(formId: string): void {
    const ctx: common.Context = this.context.getApplicationContext();
    const ids: string[] = EntryFormAbility.readIds(ctx);
    const next: string[] = [];
    for (const id of ids) {
      if (id !== formId) {
        next.push(id);
      }
    }
    EntryFormAbility.writeIds(ctx, next);
    hilog.info(0x0000, TAG, 'onRemoveForm %{public}s', formId);
  }

  private static wantFormId(want: Want): string {
    const params = want.parameters;
    if (params === undefined || params === null) {
      return '';
    }
    const v = params[KEY_FORM_ID];
    return typeof v === 'string' ? v : '';
  }

  /**
   * 读快照。每次读之前清一次进程缓存 —— 快照是宿主进程写的，
   * 卡片进程的 preferences 缓存不会自动失效，不清的话会一直显示添加卡片那一刻的内容。
   */
  private static readRaw(ctx: common.Context): string {
    try {
      preferences.removePreferencesFromCacheSync(ctx, { name: WIDGET_STORE });
    } catch (e) {
      // 没有缓存，正常
    }
    try {
      const store: preferences.Preferences = preferences.getPreferencesSync(ctx, { name: WIDGET_STORE });
      const raw = store.getSync(WIDGET_KEY_SNAPSHOT, '');
      return typeof raw === 'string' ? raw : '';
    } catch (e) {
      return '';
    }
  }

  private static readIds(ctx: common.Context): string[] {
    try {
      preferences.removePreferencesFromCacheSync(ctx, { name: WIDGET_FORMS_STORE });
      const store: preferences.Preferences =
        preferences.getPreferencesSync(ctx, { name: WIDGET_FORMS_STORE });
      const raw = store.getSync(WIDGET_KEY_FORM_IDS, '[]');
      if (typeof raw !== 'string') {
        return [];
      }
      const arr = JSON.parse(raw) as string[];
      const out: string[] = [];
      for (const id of arr) {
        if (typeof id === 'string' && id.length > 0) {
          out.push(id);
        }
      }
      return out;
    } catch (e) {
      return [];
    }
  }

  private static writeIds(ctx: common.Context, ids: string[]): void {
    try {
      preferences.removePreferencesFromCacheSync(ctx, { name: WIDGET_FORMS_STORE });
      const store: preferences.Preferences =
        preferences.getPreferencesSync(ctx, { name: WIDGET_FORMS_STORE });
      store.putSync(WIDGET_KEY_FORM_IDS, JSON.stringify(ids));
      store.flushSync();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'write form ids failed');
    }
  }
}
