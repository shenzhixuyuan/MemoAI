import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { formBindingData, formProvider, formInfo } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppContext } from '../common/AppContext';
import { NoteDao } from '../data/NoteDao';
import { MemoryDb } from '../data/MemoryDb';
import { NoteItem } from '../model/MemoryModel';
import { ChipStore } from './ChipStore';
import { QuickPrompt } from './QuickPrompts';
import {
  CARD_CHIP_SLOTS, emptySnapshot, FORM_CHIPS, FORM_NOTE, parseSnapshot, SIZE_STEPS,
  toBinding, WidgetChipData, WidgetSnapshot, WIDGET_FORMS_STORE, WIDGET_KEY_CHIP_SIZE,
  WIDGET_KEY_FORM_IDS, WIDGET_KEY_FORM_PINS, WIDGET_KEY_NOTE_SIZE, WIDGET_KEY_PIN_NOTE,
  WIDGET_KEY_SNAPSHOT, WIDGET_STORE
} from '../widget/WidgetModel';

const TAG: string = 'MemoryMateWidget';

/**
 * 桌面卡片的宿主应用侧。
 *
 * 职责只有一件：**把「卡片要显示的东西」整理成一份快照写进 preferences，再推给每张卡片**。
 *
 * 为什么不在卡片进程里直接查库：
 * 便签库是加密 RDB，卡片进程跨进程打开有锁与密钥风险；而卡片上要显示的只有一条便签
 * 和四只胶囊，由应用侧算好写过去，卡片进程只做「读字符串 + 画 UI」，永远不会有打不开库就白卡的情况。
 *
 * 调用时机：便签 / 胶囊任何一次写入之后（Index 里监听 NOTES_CHANGED / CHIPS_CHANGED）。
 * 多推一次没有副作用（卡片只是重画），漏推一次卡片就会停在旧内容 —— 所以宁可多推。
 */
export class WidgetService {
  /**
   * 读写快照统一走 **ApplicationContext**，不要用 UIAbilityContext / FormExtensionContext。
   *
   * preferences 的落盘目录跟着 context 走：UIAbilityContext 是模块级
   * （.../el2/base/haps/entry/preferences），FormExtensionContext 指向卡片自己的模块，
   * 两边各写各的，卡片进程读到的就是空的 —— 真机表现是「卡片能画出来，但里面什么都没有」。
   * 换成 ApplicationContext 后两边都落在 .../el2/base/preferences，才是同一个文件。
   */
  private static ctx(): common.Context {
    return AppContext.get().getApplicationContext();
  }

  /**
   * 重建快照并推送。失败只记日志：卡片刷不新是小事，绝不能让它反过来影响应用里的操作。
   */
  static async sync(): Promise<void> {
    try {
      /*
       * 先把数据库等到就绪再建快照。
       * 冷启动时 Index.aboutToAppear 会立刻 sync，而 MemoryDb.init 还挂在 onCreate 的异步里 ——
       * 那一次 listAll 直接抛错，整个 sync 被 catch 掉、一份快照都没写出去。
       * 卡片进程读到的就是「空偏好」（日志 raw=0），桌面上于是只有一张白卡。
       * init() 是幂等的，这里再等一次不会重复建库。
       */
      await MemoryDb.getInstance().init(WidgetService.ctx());
      const ids: string[] = await WidgetService.liveFormIds();
      const pins: Record<string, number> = await WidgetService.getPins();
      // 全局 pin 是「没单独指定过的那几张卡」的默认值 —— 便签页「加入桌面便签卡」写的就是它
      const globalPin: number = await WidgetService.getPinnedNoteId();
      /*
       * **每张卡各推一份**。
       * 桌面上可以放好几张便签卡，每张显示不同的一条 —— 所以不能只做一份全局快照推给所有人，
       * 而是按 formId 取它的 pin：单独指定过 > 全局 pin > 自动（置顶 / 最近一条）。
       */
      const fallback: WidgetSnapshot = await WidgetService.buildSnapshot(globalPin);
      // 落盘的那一份只给「重新拖到桌面时 onAddForm 首帧」兜底用
      await WidgetService.clearCache();
      const store: preferences.Preferences =
        await preferences.getPreferences(WidgetService.ctx(), { name: WIDGET_STORE });
      await store.put(WIDGET_KEY_SNAPSHOT, JSON.stringify(fallback));
      await store.flush();
      for (const id of ids) {
        const pin: number = pins[id] !== undefined ? pins[id] : globalPin;
        const snap: WidgetSnapshot = pin > 0 ? await WidgetService.buildSnapshot(pin) : fallback;
        await WidgetService.push(id, snap);
      }
      hilog.info(0x0000, TAG, 'sync done, forms=%{public}d', ids.length);
    } catch (e) {
      hilog.error(0x0000, TAG, 'sync failed');
    }
  }

  /**
   * 便签变化后**只更新便签卡**，胶囊卡不动。
   * 两张卡 look 的是同一份快照，一起推也只是多一次 IPC —— 这里统一走 sync() 就够，
   * 单独留这个方法是因为笔记页的写入很频繁（每敲一次自动保存一次草稿也可能广播），
   * 调用方可以自己决定是否要节流。
   */
  static async syncQuiet(): Promise<void> {
    await WidgetService.sync();
  }

  /** 组装快照：pinId 指定的那条（0 = 自动：置顶 / 最近一条）+ 四只可见胶囊 */
  private static async buildSnapshot(pinId: number): Promise<WidgetSnapshot> {
    const snap: WidgetSnapshot = emptySnapshot();
    /*
     * 便签的优先级：
     * 1) 这张卡被指定显示的那一条（用户在设置页选的）—— 这是明确选择，永远排第一；
     * 2) 没指定，或指定的那条被删了 / 进了回收站 → 回落到「置顶优先，其次最近改过」。
     *    便签丢进回收站是常见操作，卡片不能因此变白板。
     */
    let notes: NoteItem[] = [];
    try {
      if (pinId > 0) {
        const one: NoteItem | undefined = await new NoteDao().getById(pinId);
        if (one !== undefined && one.deletedAt === 0) {
          notes = [one];
        }
      }
      if (notes.length === 0) {
        // listAll 已经按「置顶 → 更新时间」排好，取第一条就是卡片要显示的那条
        notes = await new NoteDao().listAll(1);
      }
      snap.noteTotal = await WidgetService.countNotes();
    } catch (e) {
      // 便签查不出来不该连累胶囊：缓存卡还能用，总比整张卡空白强
      hilog.error(0x0000, TAG, 'build notes failed');
    }
    if (notes.length > 0) {
      const n: NoteItem = notes[0];
      snap.hasNote = true;
      snap.noteId = n.id !== undefined ? n.id : 0;
      // 没标题就传空串：卡片这边会把标题那一行整个省掉，而不是印一个「无标题」占位
      snap.noteTitle = n.title.trim();
      snap.noteBody = WidgetService.digest(n.content);
      snap.noteDate = WidgetService.formatDate(n.updatedAt);
      snap.notePinned = n.isPinned;
    }
    // 胶囊：只取可见的，最多四只；用户隐藏/排序/自建都会立刻反映到卡片上
    await WidgetService.fillChips(snap);
    snap.updatedAt = Date.now();
    return snap;
  }

  /**
   * 只把「胶囊 + 字号」这一部分填进快照（便签字段保持原样）。
   *
   * 单独拆出来是为了 syncChips()：改胶囊根本不需要读笔记库，
   * 让这条路径完全不碰数据库，改完立刻就能推出去。
   */
  private static async fillChips(snap: WidgetSnapshot): Promise<void> {
    /*
     * 只收「开关打开」的，且**按打开顺序**排（先打开的占第一格）见 ChipStore.loadForCard。
     * 顺序不跟列表顺序走：用户是按开关决定摆哪四只、谁在第一格的。
     */
    const chips: QuickPrompt[] = await ChipStore.loadForCard(CARD_CHIP_SLOTS);
    const picked: WidgetChipData[] = [];
    for (const c of chips) {
      picked.push({ id: c.id, label: c.label });
    }
    snap.chips = picked;
    snap.noteSize = await WidgetService.getSize(WIDGET_KEY_NOTE_SIZE);
    snap.chipSize = await WidgetService.getSize(WIDGET_KEY_CHIP_SIZE);
    snap.updatedAt = Date.now();
  }

  /**
   * 胶囊改动后的快速推送：**不碰数据库**。
   *
   * 走 sync() 的话要先等 MemoryDb.init + 查便签，改完立刻回桌面时那一次推送可能还在路上，
   * 卡片就停在旧的四只上。这条路径只做三件事：读上一份快照 → 换掉胶囊字段 → 推给胶囊卡。
   * 便签字段沿用快照里的旧值：便签本来没变，等下一次 sync() 会自然覆盖。
   */
  static async syncChips(): Promise<void> {
    try {
      const snap: WidgetSnapshot =
        parseSnapshot(await WidgetService.readSnapshotRaw(WidgetService.ctx()));
      await WidgetService.fillChips(snap);
      // 先落盘：卡片被重新拖到桌面时 onAddForm 是同步读这份快照的
      await WidgetService.clearCache();
      const store: preferences.Preferences =
        await preferences.getPreferences(WidgetService.ctx(), { name: WIDGET_STORE });
      await store.put(WIDGET_KEY_SNAPSHOT, JSON.stringify(snap));
      await store.flush();
      const ids: string[] = await WidgetService.liveFormIds(FORM_CHIPS);
      for (const id of ids) {
        await WidgetService.push(id, snap);
      }
      hilog.info(0x0000, TAG, 'chips synced, forms=%{public}d n=%{public}d',
        ids.length, snap.chips.length);
    } catch (e) {
      hilog.error(0x0000, TAG, 'chip sync failed');
    }
  }

  /** 字号档位（0~3）。存的是「小 / 标准 / 大 / 特大」，读不到就是标准 */
  static async getSize(key: string): Promise<number> {
    try {
      await WidgetService.clearCache();
      const store: preferences.Preferences =
        await preferences.getPreferences(WidgetService.ctx(), { name: WIDGET_STORE });
      const v = store.getSync(key, 1) as number;
      if (typeof v !== 'number' || isNaN(v)) {
        return 1;
      }
      return Math.max(0, Math.min(SIZE_STEPS - 1, Math.floor(v)));
    } catch (e) {
      return 1;
    }
  }

  /**
   * 改字号档位。写完立刻 sync：用户在设置里调完，回桌面就该看到那个字号，
   * 不然会以为「设了没生效」。
   */
  static async setSize(key: string, idx: number): Promise<void> {
    const v: number = Math.max(0, Math.min(SIZE_STEPS - 1, idx));
    try {
      await WidgetService.clearCache();
      const store: preferences.Preferences =
        await preferences.getPreferences(WidgetService.ctx(), { name: WIDGET_STORE });
      await store.put(key, v);
      await store.flush();
    } catch (e) {
      hilog.error(0x0000, TAG, 'save size failed');
    }
    await WidgetService.sync();
  }

  /** 卡片当前固定的是哪一条便签（0 = 自动）——这是**默认值**，单独指定过的卡会覆盖它 */
  static async getPinnedNoteId(): Promise<number> {
    try {
      await WidgetService.clearCache();
      const store: preferences.Preferences =
        await preferences.getPreferences(WidgetService.ctx(), { name: WIDGET_STORE });
      const v = store.getSync(WIDGET_KEY_PIN_NOTE, 0) as number;
      return typeof v === 'number' ? v : 0;
    } catch (e) {
      return 0;
    }
  }

  /** 每张卡各自指定了哪一条：{ formId: noteId } */
  static async getPins(): Promise<Record<string, number>> {
    const out: Record<string, number> = {};
    try {
      await WidgetService.clearCache();
      const store: preferences.Preferences =
        await preferences.getPreferences(WidgetService.ctx(), { name: WIDGET_STORE });
      const raw = store.getSync(WIDGET_KEY_FORM_PINS, '{}');
      if (typeof raw !== 'string' || raw.length === 0) {
        return out;
      }
      const obj = JSON.parse(raw) as Record<string, number>;
      const keys: string[] = Object.keys(obj);
      for (const k of keys) {
        const v: number = obj[k];
        if (typeof v === 'number' && v > 0) {
          out[k] = v;
        }
      }
    } catch (e) {
      // 坏数据当作全自动
    }
    return out;
  }

  /**
   * 指定「这一张卡」显示哪一条（formId 为空 = 写全局默认）。
   * noteId 传 0 表示这张卡改回自动。
   */
  static async setPinFor(formId: string, noteId: number): Promise<void> {
    if (formId.length === 0) {
      await WidgetService.setPinnedNoteId(noteId);
      return;
    }
    try {
      await WidgetService.clearCache();
      const pins: Record<string, number> = await WidgetService.getPins();
      // ArkTS 不支持 delete：重建一份把这张卡剔掉的表
      const next: Record<string, number> = {};
      const keys: string[] = Object.keys(pins);
      for (const k of keys) {
        if (k !== formId) {
          next[k] = pins[k];
        }
      }
      if (noteId > 0) {
        next[formId] = noteId;
      }
      const store: preferences.Preferences =
        await preferences.getPreferences(WidgetService.ctx(), { name: WIDGET_STORE });
      await store.put(WIDGET_KEY_FORM_PINS, JSON.stringify(next));
      await store.flush();
    } catch (e) {
      hilog.error(0x0000, TAG, 'save form pin failed');
    }
    await WidgetService.sync();
  }

  /** 某张卡当前显示哪一条（没有单独指定就回落到全局 pin，0 = 自动） */
  static async pinOf(formId: string): Promise<number> {
    if (formId.length === 0) {
      return await WidgetService.getPinnedNoteId();
    }
    const pins: Record<string, number> = await WidgetService.getPins();
    if (pins[formId] !== undefined) {
      return pins[formId];
    }
    return await WidgetService.getPinnedNoteId();
  }

  /**
   * 指定卡片显示哪一条便签（id = 0 表示改回自动）。
   * 写完立刻 sync：用户是在便签里点的「加入便签卡」，回到桌面就该看到结果，不能等切页。
   */
  static async setPinnedNoteId(id: number): Promise<void> {
    try {
      await WidgetService.clearCache();
      const store: preferences.Preferences =
        await preferences.getPreferences(WidgetService.ctx(), { name: WIDGET_STORE });
      await store.put(WIDGET_KEY_PIN_NOTE, id);
      await store.flush();
    } catch (e) {
      hilog.error(0x0000, TAG, 'save pinned note failed');
    }
    await WidgetService.sync();
  }

  /**
   * 当前**真的在桌面上**的卡片 id。
   *
   * 不再信任自己记的 formId 列表：那张表是卡片进程在 onAddForm 时写进去的，
   * 覆盖安装 / 系统重启 / 用户换了一页都可能让它和桌面实际状态对不上，
   * 于是宿主的 updateForm 推给了一堆已经不存在的 id —— 桌面上那张卡**一次数据都没收到**，
   * 却因为 updateForm 不报错而毫无线索（真机就是永远的四个「＋」）。
   *
   * getPublishedRunningFormInfos 是系统侧的权威答案，直接问它要；
   * 万一这个接口不可用（老设备），再退回自己记的列表。
   */
  private static async liveFormIds(only: string = ''): Promise<string[]> {
    const out: string[] = [];
    try {
      const list: formInfo.RunningFormInfo[] = await formProvider.getPublishedRunningFormInfos();
      for (const f of list) {
        // only 非空时就只收这一种卡：改胶囊不需要惊动便签卡，少一次 IPC
        const match: boolean = only.length > 0
          ? f.formName === only
          : (f.formName === FORM_NOTE || f.formName === FORM_CHIPS);
        if (match) {
          out.push(String(f.formId));
        }
      }
      if (out.length > 0) {
        return out;
      }
    } catch (e) {
      hilog.warn(0x0000, TAG, 'running form list unavailable');
    }
    await WidgetService.clearCache();
    try {
      const formsStore: preferences.Preferences =
        await preferences.getPreferences(WidgetService.ctx(), { name: WIDGET_FORMS_STORE });
      const raw: string = formsStore.getSync(WIDGET_KEY_FORM_IDS, '[]') as string;
      return WidgetService.parseIds(raw);
    } catch (e) {
      return [];
    }
  }

  /** 便签总数：卡片底部「还有 N 条」用。上限 500 足够，不为了精确再查一次 count */
  private static async countNotes(): Promise<number> {
    const all: NoteItem[] = await new NoteDao().listAll(500);
    return all.length;
  }

  /**
   * 正文摘要。
   *
   * 去 markdown 记号（`## ` / `- ` / `> ` / `1. `）：卡片上不渲染 markdown，
   * 原样传过去就是「## 今天」这种噪点。换行保留 —— 卡片是多行文本，保留分段才像一段话。
   */
  private static digest(content: string): string {
    let s: string = content;
    s = s.replace(/^#{1,6}\s+/gm, '');
    s = s.replace(/^[-*+]\s+/gm, '');
    s = s.replace(/^>\s?/gm, '');
    s = s.replace(/^\d+\.\s+/gm, '');
    s = s.replace(/```[\s\S]*?```/g, '');
    s = s.trim();
    // 160 字：2×2 卡片正文最多 3 行，再多也是被截掉的，传过去只是浪费 IPC
    if (s.length > 160) {
      s = s.substring(0, 160) + '…';
    }
    return s;
  }

  private static formatDate(ts: number): string {
    const t: number = ts > 0 ? ts : Date.now();
    const d: Date = new Date(t);
    const m: number = d.getMonth() + 1;
    const day: number = d.getDate();
    return (m < 10 ? '0' : '') + String(m) + '-' + (day < 10 ? '0' : '') + String(day);
  }

  /** 推一份数据给指定卡片 */
  private static async push(formId: string, snap: WidgetSnapshot): Promise<void> {
    try {
      // 普通对象字面量（WidgetBinding），框架才会按 key 展开成卡片 LocalStorage；
      // formId 也一起带下去，卡片点自己的时候能把它带回来，设置页才知道改的是哪一张
      const data: formBindingData.FormBindingData =
        formBindingData.createFormBindingData(toBinding(snap, formId));
      await formProvider.updateForm(formId, data);
      hilog.info(0x0000, TAG, 'push %{public}s note=%{public}s chips=%{public}d',
        formId, snap.hasNote ? String(snap.noteId) : '-', snap.chips.length);
    } catch (e) {
      // 卡片可能已经被用户从桌面删掉：删除是正常操作，不该把整轮 sync 打断
      hilog.warn(0x0000, TAG, 'update form failed: %{public}s', formId);
    }
  }

  private static parseIds(raw: string): string[] {
    const out: string[] = [];
    try {
      const arr = JSON.parse(raw) as string[];
      for (const id of arr) {
        if (typeof id === 'string' && id.length > 0) {
          out.push(id);
        }
      }
    } catch (e) {
      // 坏数据当作没有卡片
    }
    return out;
  }

  /**
   * 清进程内的 preferences 缓存。
   * **两个文件都要清**：快照和 formId 列表已经分文件存了，
   * 只清 WIDGET_STORE 的话，宿主这边会一直拿着「一张卡都没加」的旧 formId 列表 ——
   * 真机表现就是卡片加上了却始终不刷新，日志里 sync done, forms=0。
   */
  private static async clearCache(): Promise<void> {
    try {
      await preferences.removePreferencesFromCache(WidgetService.ctx(), { name: WIDGET_STORE });
    } catch (e) {
      // 缓存本来就没建过，忽略
    }
    try {
      await preferences.removePreferencesFromCache(WidgetService.ctx(), { name: WIDGET_FORMS_STORE });
    } catch (e) {
      // 同上
    }
  }

  /**
   * 让系统按快照重推一次（设置页「预览卡片」用不到，留给将来的定时刷新）。
   * 现在卡片自身 updateDuration = 30 分钟，加上应用内每次写操作都会 sync，够用。
   */
  static async refreshNow(): Promise<void> {
    await WidgetService.sync();
  }

  /** 卡片进程/宿主都用它来读快照，保证「读之前先清缓存」这条规则只有一处 */
  static async readSnapshotRaw(context: Object): Promise<string> {
    try {
      const store: preferences.Preferences =
        await preferences.getPreferences(context as Context, { name: WIDGET_STORE });
      return store.getSync(WIDGET_KEY_SNAPSHOT, '') as string;
    } catch (e) {
      return '';
    }
  }

  /** 快照里是否有内容（设置页显示「已同步」用） */
  static async hasSnapshot(): Promise<boolean> {
    const raw: string = await WidgetService.readSnapshotRaw(WidgetService.ctx());
    return parseSnapshot(raw).updatedAt > 0;
  }

  /** 设置页预览用：读当前快照（不重新建，避免每次进设置都查一次库） */
  static async preview(): Promise<WidgetSnapshot> {
    const raw: string = await WidgetService.readSnapshotRaw(WidgetService.ctx());
    return parseSnapshot(raw);
  }

  /**
   * 已经放到桌面的卡片数（两张卡合计）。
   * 直接问系统，和 sync 用的是同一个真源，不会出现「设置里说有 2 张、桌面上其实 1 张」。
   */
  static async countForms(): Promise<number> {
    const ids: string[] = await WidgetService.liveFormIds();
    return ids.length;
  }
}
