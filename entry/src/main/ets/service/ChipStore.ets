import { preferences } from '@kit.ArkData';
import { AppContext } from '../common/AppContext';
import { QUICK_PROMPTS, QuickPrompt } from './QuickPrompts';
import { Events } from '../common/Events';

const STORE_NAME: string = 'memorymate_chips';
const KEY_LIST: string = 'list';
/** 一次性迁移：把「脑筋急转弯」挪到默认第 4 位（老用户列表已落库，改常量表影响不到） */
const KEY_RIDDLE_AT_FOURTH: string = 'riddleAtFourth';

/**
 * 胶囊的持久化记录。
 *
 * 为什么存整份列表而不是「隐藏 + 排序」两张表：
 * 用户挪过顺序、删过两只之后，还要还原成当初的样子 —— 存整份列表就是「所见即所得」，
 * 没有还原逻辑要维护。内置胶囊的 label/prompt 每次加载都从 QUICK_PROMPTS 取最新值
 * （改文案能生效），只认 id；自定义胶囊的 label/prompt 以这里存的为准。
 */
interface ChipRecord {
  id: string;
  /** true = 用户自建（文案要落库），false = 内置（文案跟随代码） */
  custom: boolean;
  label: string;
  prompt: string;
  /**
   * 已隐藏（对话页长按「删除」只是隐藏，不是真删）。
   *
   * 为什么不真删：删掉一只内置胶囊后想找回，就只能「恢复默认」—— 那会把顺序和自定义的
   * 一并冲掉。隐藏保留了它的位置和文案，随时能还原，「后悔」才有落点。
   */
  hidden?: boolean;
  /**
   * 点一下直接发出去（不等用户再按发送）。**只管对话页**。
   *
   * 只对「问一句就想要答案」的胶囊有意义：天气/新闻/笑话这类点了就想看结果的。
   * 默认关 —— 胶囊原本的语义是「帮我填好这句话」，改成默认直发会让人来不及改问法。
   */
  autoSend?: boolean;
  /**
   * 放到桌面那张 4×2 快捷提问卡上（卡上点一下永远是直接发）。
   *
   * 1.10 之前这两个语义挤在 autoSend 一个字段里：开关一开，既上桌面、又在对话页直发。
   * 用户要的是「桌面放哪几只」和「点它要不要直接发」分开管，所以拆成两个开关。
   * 老数据没有这个字段 → 迁移时取 autoSend（当时一个开关就是这两件事），行为不变。
   */
  onCard?: boolean;
  /**
   * 打开开关的时刻（毫秒）。**桌面卡的顺序就是它**：
   * 第一个打开的排第一格，第二个打开的排第二格，以此类推。
   * 0 = 老版本就已是打开状态（没有记录过时间），按列表顺序排在新打开的之前。
   */
  onAt?: number;
}

/** 编辑器用的一条：胶囊本体 + 是否隐藏 */
export interface ChipEntry {
  chip: QuickPrompt;
  hidden: boolean;
  /** 点一下直接发（对话页） */
  autoSend: boolean;
  /** 放到桌面快捷提问卡上（4 格上限） */
  onCard: boolean;
  /** 打开「上桌面」开关的时刻，见 ChipRecord.onAt */
  onAt: number;
}

/** 桌面卡最多放几只 —— 也是「最多允许打开几个开关」的上限 */
export const CARD_SLOTS: number = 4;

/** 自定义胶囊 id 前缀：和内置 id 分开，重置默认时只清这一类 */
const CUSTOM_PREFIX: string = 'c_';

/**
 * 快捷胶囊的持久化：**对话页长按编辑与「系统设置 → 主页小胶囊」共用这一份数据**。
 *
 * 两处编辑之所以必须同一份：它是同一排按钮的两个入口，各自存一份必然出现
 * 「在设置里删了、回到对话页还在」。所以写入只有一个出口（本类），
 * 写完广播 `Events.CHIPS_CHANGED`，两边都用 @StorageLink 监听重载。
 */
export class ChipStore {
  private static store: preferences.Preferences | undefined = undefined;
  /** id → 是否直发。见 isAutoSend() 的说明 */
  private static autoSendCache: Map<string, boolean> = new Map<string, boolean>();
  /** id → 是否在桌面卡上。见 isOnCard() 的说明 */
  private static onCardCache: Map<string, boolean> = new Map<string, boolean>();

  private static async getStore(): Promise<preferences.Preferences> {
    if (!ChipStore.store) {
      ChipStore.store = await preferences.getPreferences(AppContext.get(), STORE_NAME);
    }
    return ChipStore.store;
  }

  private static builtin(id: string): QuickPrompt | undefined {
    for (const p of QUICK_PROMPTS) {
      if (p.id === id) {
        return p;
      }
    }
    return undefined;
  }

  private static parse(raw: string): ChipRecord[] {
    if (raw === undefined || raw === null || raw.length === 0) {
      return [];
    }
    try {
      const arr = JSON.parse(raw) as ChipRecord[];
      return Array.isArray(arr) ? arr : [];
    } catch (e) {
      return [];
    }
  }

  private static async readRecords(): Promise<ChipRecord[]> {
    const s: preferences.Preferences = await ChipStore.getStore();
    return ChipStore.parse(await s.get(KEY_LIST, '') as string);
  }

  private static async writeRecords(list: ChipRecord[]): Promise<void> {
    const s: preferences.Preferences = await ChipStore.getStore();
    await s.put(KEY_LIST, JSON.stringify(list));
    await s.flush();
    Events.notifyChipsChanged();
  }

  /** 记录 → 条目（内置胶囊的文案以代码为准，自定义的以存储为准） */
  private static toEntry(r: ChipRecord): ChipEntry | undefined {
    // onCard 是 1.10 才拆出来的字段：老记录里 undefined → 取当时的 autoSend，
    // 因为 1.10 之前「开关打开」同时意味着「上桌面」和「直发」，迁移后行为不变。
    const onCard: boolean = r.onCard !== undefined ? r.onCard === true : r.autoSend === true;
    if (r.custom) {
      return {
        chip: {
          id: r.id, label: r.label, prompt: r.prompt, kind: 'text'
        } as QuickPrompt,
        hidden: r.hidden === true,
        autoSend: r.autoSend === true,
        onCard: onCard,
        onAt: typeof r.onAt === 'number' ? r.onAt : 0
      };
    }
    const base: QuickPrompt | undefined = ChipStore.builtin(r.id);
    if (base === undefined) {
      return undefined; // 代码里已经删掉的旧 id
    }
    return {
      chip: base, hidden: r.hidden === true, autoSend: r.autoSend === true,
      onCard: onCard,
      onAt: typeof r.onAt === 'number' ? r.onAt : 0
    };
  }

  /**
   * 读**全部**条目（含已隐藏的）：编辑器用，隐藏的要能在这里点「恢复」。
   *
   * 未存过（新装 / 老版本升级）= 全部内置、全部可见，顺序照 QUICK_PROMPTS。
   * 存过则按存的顺序还原；代码里新增、但列表里没有的内置胶囊**插回它在数组里的位置**
   * （见下方 canonicalIndex 那段）—— 追加到末尾的话，老用户升级后新胶囊会飘到最后一屏。
   */
  static async loadEntries(): Promise<ChipEntry[]> {
    const s: preferences.Preferences = await ChipStore.getStore();
    const records: ChipRecord[] = await ChipStore.readRecords();
    if (records.length === 0) {
      const out: ChipEntry[] = [];
      for (const p of QUICK_PROMPTS) {
        out.push({ chip: p, hidden: false, autoSend: false, onCard: false, onAt: 0 });
      }
      return out;
    }
    // 老用户的列表已经落库，改 QUICK_PROMPTS 的顺序不会生效 —— 这里做一次性搬运。
    // 只挪这一只，其余顺序（含用户自己调过的）原样保留；迁移标志防止下次又把用户手调的顺序冲掉。
    const moved: boolean = await s.get(KEY_RIDDLE_AT_FOURTH, false) as boolean;
    if (!moved) {
      let at: number = -1;
      for (let i: number = 0; i < records.length; i++) {
        if (records[i].id === 'riddle') {
          at = i;
          break;
        }
      }
      if (at >= 0) {
        const removed: ChipRecord[] = records.splice(at, 1);
        if (removed.length > 0) {
          records.splice(Math.min(3, records.length), 0, removed[0]);
          await s.put(KEY_LIST, JSON.stringify(records));
        }
      }
      await s.put(KEY_RIDDLE_AT_FOURTH, true);
      await s.flush();
    }
    const out: ChipEntry[] = [];
    for (const r of records) {
      const e: ChipEntry | undefined = ChipStore.toEntry(r);
      if (e !== undefined) {
        out.push(e);
      }
    }
    for (let ci: number = 0; ci < QUICK_PROMPTS.length; ci++) {
      const p: QuickPrompt = QUICK_PROMPTS[ci];
      let exists: boolean = false;
      for (const e of out) {
        if (e.chip.id === p.id) {
          exists = true;
          break;
        }
      }
      if (exists) {
        continue;
      }
      // 新内置胶囊**插到它在数组里的位置附近**，不是塞末尾：
      // 老用户升级后「梗指南」要落在笑话与故事之间（第 5 位），而不是飘到最后。
      // 找「第一个出厂序号比它大的老条目」，插在它前面；都没有就追加到末尾。
      // 自定义胶囊没有出厂序号（-1），不参与定位 —— 不会有人因为加了个新内置胶囊而被打散。
      let at: number = out.length;
      for (let i: number = 0; i < out.length; i++) {
        const k: number = ChipStore.canonicalIndex(out[i].chip.id);
        if (k > ci) {
          at = i;
          break;
        }
      }
      out.splice(at, 0, { chip: p, hidden: false, autoSend: false, onCard: false, onAt: 0 });
    }
    ChipStore.refreshFlags(out);
    return out;
  }

  /**
   * 直发开关的同步查询。
   *
   * 为什么不把 autoSend 挂在 QuickPrompt 上：内置胶囊每次加载都从 QUICK_PROMPTS 重建，
   * 挂上去的字段下次就被代码里的原值覆盖；而点胶囊那一刻是同步回调，等不了 await 读盘。
   * 所以在 loadEntries() 里顺手维护一份内存缓存，点击时同步查这张表。
   */
  static isAutoSend(id: string): boolean {
    return ChipStore.autoSendCache.get(id) === true;
  }

  /** 某只胶囊现在在不在桌面卡上（卡片页预览、编辑器同步查询都用它） */
  static isOnCard(id: string): boolean {
    return ChipStore.onCardCache.get(id) === true;
  }

  private static refreshFlags(entries: ChipEntry[]): void {
    ChipStore.autoSendCache.clear();
    ChipStore.onCardCache.clear();
    for (const e of entries) {
      ChipStore.autoSendCache.set(e.chip.id, e.autoSend);
      ChipStore.onCardCache.set(e.chip.id, e.onCard);
    }
  }

  /** 内置胶囊在 QUICK_PROMPTS 里的出厂序号；自定义 / 已下线的 id 返回 -1 */
  private static canonicalIndex(id: string): number {
    for (let i: number = 0; i < QUICK_PROMPTS.length; i++) {
      if (QUICK_PROMPTS[i].id === id) {
        return i;
      }
    }
    return -1;
  }

  /**
   * 胶囊在 ForEach 里的 key。
   *
   * **必须带上文案**：key 只用 id 的话，用户改了胶囊名字、id 没变，
   * ForEach 就认为「还是那一项」，不重建 —— 真机表现是「编辑页里已经改过来了，
   * 对话页顶上那几只绿字还是老的」。卡片那边同理（它按 key 对比后才重画）。
   */
  static rowKey(q: QuickPrompt): string {
    return q.id + '|' + q.label;
  }

  /** 只读**可见**的那几只：对话页那排胶囊用 */
  static async load(): Promise<QuickPrompt[]> {
    const entries: ChipEntry[] = await ChipStore.loadEntries();
    const out: QuickPrompt[] = [];
    for (const e of entries) {
      if (!e.hidden) {
        out.push(e.chip);
      }
    }
    return out;
  }

  /**
   * 桌面卡要显示的那几只：**按开关打开的先后**排，先打开的占第一格。
   *
   * 排序键是 onAt（打开那一刻的时间戳），不是列表顺序 —— 用户要的是「我按开的顺序摆」。
   * onAt = 0 的是升级前就开着的（当时没记时间），它们排在所有新打开的之前，彼此按列表顺序。
   * 排序用 seq 兜底：时间戳相同（同一毫秒连点两下）时保持列表顺序，不会随机跳。
   */
  static async loadForCard(limit: number): Promise<QuickPrompt[]> {
    const entries: ChipEntry[] = await ChipStore.loadEntries();
    const on: ChipEntry[] = [];
    for (const e of entries) {
      // 只看「上桌面」这个开关，不再看 autoSend：直发是对话页的事，与卡片无关
      if (!e.hidden && e.onCard) {
        on.push(e);
      }
    }
    const seq: number[] = [];
    for (let i: number = 0; i < on.length; i++) {
      seq.push(i);
    }
    seq.sort((ia: number, ib: number): number => {
      const ka: number = on[ia].onAt > 0 ? on[ia].onAt : 0;
      const kb: number = on[ib].onAt > 0 ? on[ib].onAt : 0;
      if (ka !== kb) {
        return ka - kb;
      }
      return ia - ib;
    });
    const out: QuickPrompt[] = [];
    for (const i of seq) {
      if (out.length >= limit) {
        break;
      }
      out.push(on[i].chip);
    }
    return out;
  }

  /** 现在有几只开关是打开的（编辑页卡 4 只上限用） */
  static countEnabled(entries: ChipEntry[]): number {
    let n: number = 0;
    for (const e of entries) {
      if (!e.hidden && e.onCard) {
        n++;
      }
    }
    return n;
  }

  /** 保存整份条目（顺序、隐藏、新增都走这里；隐藏项一并写回，才能还原） */
  static async saveEntries(entries: ChipEntry[]): Promise<void> {
    const records: ChipRecord[] = [];
    for (const e of entries) {
      records.push({
        id: e.chip.id,
        custom: e.chip.id.startsWith(CUSTOM_PREFIX),
        label: e.chip.label,
        prompt: e.chip.prompt,
        hidden: e.hidden,
        autoSend: e.autoSend,
        onCard: e.onCard,
        onAt: e.onAt
      } as ChipRecord);
    }
    await ChipStore.writeRecords(records);
  }

  /** 新增一只自定义胶囊，返回新 id */
  static newId(): string {
    return CUSTOM_PREFIX + String(Date.now());
  }

  /**
   * 恢复默认：内置胶囊回到出厂顺序、全部可见、清掉自定义胶囊。
   *
   * 但「上桌面」和「直发」属于另一个维度：桌面 4×2 卡片是用户自己挑的四只，
   * 它们的开关和打开顺序跟「这一排胶囊长什么样」无关。之前这里直接清空整份存储，
   * 桌面卡的四格跟着一起被清空、开关全灭 —— 用户恢复一次排序就得重新挑一遍卡片。
   * 所以现在按 id 把这两组开关接回来：内置胶囊原样保留；自定义胶囊只在它上了桌面时留下
   * （否则卡片会指向一只已经不存在的胶囊）。
   */
  static async reset(): Promise<void> {
    const s: preferences.Preferences = await ChipStore.getStore();
    const old: ChipRecord[] = await ChipStore.readRecords();
    const autoSendById: Map<string, boolean> = new Map<string, boolean>();
    const onCardById: Map<string, boolean> = new Map<string, boolean>();
    const onAtById: Map<string, number> = new Map<string, number>();
    for (const r of old) {
      const onCard: boolean = r.onCard !== undefined ? r.onCard === true : r.autoSend === true;
      autoSendById.set(r.id, r.autoSend === true);
      onCardById.set(r.id, onCard);
      onAtById.set(r.id, typeof r.onAt === 'number' ? r.onAt : 0);
    }
    const fresh: ChipRecord[] = [];
    for (const p of QUICK_PROMPTS) {
      const at: number | undefined = onAtById.get(p.id);
      fresh.push({
        id: p.id, custom: false, label: p.label, prompt: p.prompt,
        hidden: false,
        autoSend: autoSendById.get(p.id) === true,
        onCard: onCardById.get(p.id) === true,
        onAt: at !== undefined ? at : 0
      } as ChipRecord);
    }
    // 自定义胶囊里上了桌面的那几只也留下，卡片才不会出现空格
    for (const r of old) {
      if (r.custom && onCardById.get(r.id) === true) {
        const at: number | undefined = onAtById.get(r.id);
        fresh.push({
          id: r.id, custom: true, label: r.label, prompt: r.prompt,
          hidden: false,
          autoSend: r.autoSend === true,
          onCard: true,
          onAt: at !== undefined ? at : 0
        } as ChipRecord);
      }
    }
    await s.put(KEY_LIST, JSON.stringify(fresh));
    await s.flush();
    Events.notifyChipsChanged();
  }
}
