/**
 * 服务卡片与宿主应用之间的数据契约。
 *
 * **这个文件必须保持「零依赖」**：卡片进程（FormExtensionAbility）也要 import 它，
 * 那边没有 AppContext、没有初始化过数据库，也不能碰 UIAbility 那套上下文。
 * 所以这里只放 interface、常量和一个纯函数式的 JSON 解析。
 *
 * 为什么卡片不直接读数据库：
 * 便签库是加密 RDB，卡片进程跨进程打开有锁与密钥风险；而卡片要显示的东西
 * 只有「一条便签 + 四只胶囊」，宿主应用在数据变化时把这几个字段写进 preferences 就够了。
 * 卡片只读这一份快照，读不到就显示引导文案 —— 永远不会因为库打不开而白屏。
 */

/** 卡片上的一个胶囊（只有 id 与文案，够用且体积小） */
export interface WidgetChipData {
  id: string;
  label: string;
}

/** 一张卡里多条目模式下的一行（标题 + 一行摘要，正文在设置页能看全） */

/** 一张卡片渲染所需的全部数据 */
export interface WidgetSnapshot {
  /** 有没有便签可显示。false 时卡片显示引导文案 */
  hasNote: boolean;
  /** 这条便签的 id（0 = 没有）。设置页靠它显示「当前固定的是哪一条」 */
  noteId: number;
  noteTitle: string;
  /** 正文摘要：宿主应用侧已按行截断，卡片里不再做字符截断（卡片环境拿不到精确行高） */
  noteBody: string;
  /** 预格式化的日期，如 12-08 */
  noteDate: string;
  /** 是否置顶，卡片右上角显示一枚小星标 */
  notePinned: boolean;
  /** 便签总数（卡片底部「还有 N 条」） */
  noteTotal: number;
  /** 快捷胶囊，最多 4 只 */
  chips: WidgetChipData[];
  /** 便签字号档位（0 小 / 1 标准 / 2 大 / 3 特大），见 noteFont */
  noteSize: number;
  /** 胶囊字号档位，同一个四档 */
  chipSize: number;
  updatedAt: number;
}

export const WIDGET_STORE: string = 'memorymate_widget';
export const WIDGET_KEY_SNAPSHOT: string = 'snapshot';
export const WIDGET_KEY_FORM_IDS: string = 'form_ids';
/**
 * formId 列表单独放一个 preferences 文件。
 * 卡片进程 onAddForm 要写 formId，如果和快照同一个文件，它加载-修改-落盘的整份写回
 * 会把宿主刚写的快照冲掉（卡片下一帧就白了）。分开存，谁也不碰谁的 key。
 */
export const WIDGET_FORMS_STORE: string = 'memorymate_widget_forms';
/** 用户固定让卡片显示的那条便签 id（0 = 自动：置顶或最近一条） */
export const WIDGET_KEY_PIN_NOTE: string = 'pin_note_id';
/** 便签字号档位 / 胶囊字号档位，都在这一个文件里 */
export const WIDGET_KEY_NOTE_SIZE: string = 'note_size';
export const WIDGET_KEY_CHIP_SIZE: string = 'chip_size';
/**
 * 「哪张卡显示哪一条」的表：{ formId: noteId }。
 *
 * 桌面上可以放多张 4×2 便签卡，每张显示不同的一条才有意义 ——
 * 所以这件事必须按 formId 分开记，不能是一个全局的 pin。
 * 表里没有的卡片走「自动」（置顶优先，其次最近改过），和以前的行为一致。
 */
export const WIDGET_KEY_FORM_PINS: string = 'form_pins';

/** 字号档位：小 / 标准 / 大 / 特大 */
export const SIZE_STEPS: number = 4;
export const SIZE_LABELS: string[] = ['小', '标准', '大', '特大'];

/**
 * 便签卡的一套字号。
 *
 * 2026-12-09 改版：**标题不再跟着档位放大**，固定当一行浅灰引言。
 * 原来标题 17/19/21/24 一路涨，特大号时「抬头 18 + 标题 34 + 正文 2×29」正好把
 * 119vp 的内容区撑满，最后一行正文只露半截 —— 用户看到的就是「骄傲自大」被截断。
 * 现在标题恒定 13sp / 行高 18，省下来的高度全给正文，正文字数反而比原来多。
 *
 * 四个档位只决定正文字号和行高；行数用 noteLines() 按剩余高度算，不再手写。
 */
export interface CardFont {
  title: number;
  body: number;
  line: number;
  lines: number;
}

/** 4×2 卡的内容区高度：卡片 ≈141vp，上下 padding 各 11vp，再留 4vp 余量给行高取整 */
export const NOTE_INNER_HEIGHT: number = 115;
/** 抬头行（「便签」+ 星 + 日期）固定高度 */
export const NOTE_HEADER_H: number = 15;
/** 抬头上边距 + 标题/正文之间的小间距 */
const NOTE_HEADER_GAP: number = 4;
const NOTE_TITLE_H: number = 18;
const NOTE_BODY_GAP: number = 3;

export function noteFont(size: number): CardFont {
  if (size <= 0) {
    return { title: 13, body: 15, line: 21, lines: 4 };
  }
  if (size >= 3) {
    return { title: 13, body: 22, line: 29, lines: 3 };
  }
  if (size >= 2) {
    return { title: 13, body: 19, line: 25, lines: 3 };
  }
  return { title: 13, body: 17, line: 24, lines: 4 };
}

/**
 * 正文最多能放几行 —— 按剩余高度算，而不是按档位写死。
 *
 * 写死行数的后果是「差 0.2vp」也会把最后一行裁掉半截（字的下半部分没了，
 * 看着像「被截断」）。这里把抬头、标题、间距全部扣掉后取整，宁可少一行，
 * 也不让半行露在框里。
 */
export function noteLines(f: CardFont, hasTitle: boolean): number {
  const used: number = NOTE_HEADER_H + NOTE_HEADER_GAP + (hasTitle ? NOTE_TITLE_H : 0) + NOTE_BODY_GAP;
  const fit: number = Math.floor((NOTE_INNER_HEIGHT - used) / f.line);
  return Math.max(1, fit);
}

/** 胶囊字号：四只排成两排，宽度够，可以比原来大不少 */
export function chipFont(size: number): number {
  if (size <= 0) {
    return 12;
  }
  if (size >= 3) {
    return 18;
  }
  if (size >= 2) {
    return 16;
  }
  return 14;
}

/** 两张卡片的 name，必须与 form_config.json 里的 name 一致 */
export const FORM_NOTE: string = 'noteCard';
export const FORM_CHIPS: string = 'chipCard';

/** 4×2 卡片一行放四只，再多会挤成一团 */
export const CARD_CHIP_SLOTS: number = 4;

export function emptySnapshot(): WidgetSnapshot {
  return {
    hasNote: false,
    noteId: 0,
    noteTitle: '',
    noteBody: '',
    noteDate: '',
    notePinned: false,
    noteTotal: 0,
    chips: [],
    noteSize: 1,
    chipSize: 1,
    updatedAt: 0
  };
}

/**
 * 解析快照。
 * 任何一版字段缺失都按默认值补齐 —— 升级后老快照仍能渲染，不会因为多/少一个字段就白卡。
 */
export function parseSnapshot(raw: string): WidgetSnapshot {
  const out: WidgetSnapshot = emptySnapshot();
  if (raw.length === 0) {
    return out;
  }
  try {
    const obj = JSON.parse(raw) as WidgetSnapshot;
    out.hasNote = obj.hasNote === true;
    out.noteId = typeof obj.noteId === 'number' ? obj.noteId : 0;
    out.noteTitle = typeof obj.noteTitle === 'string' ? obj.noteTitle : '';
    out.noteBody = typeof obj.noteBody === 'string' ? obj.noteBody : '';
    out.noteDate = typeof obj.noteDate === 'string' ? obj.noteDate : '';
    out.notePinned = obj.notePinned === true;
    out.noteTotal = typeof obj.noteTotal === 'number' ? obj.noteTotal : 0;
    out.noteSize = typeof obj.noteSize === 'number' ? obj.noteSize : 1;
    out.chipSize = typeof obj.chipSize === 'number' ? obj.chipSize : 1;
    out.updatedAt = typeof obj.updatedAt === 'number' ? obj.updatedAt : 0;
    const chips: WidgetChipData[] = [];
    if (obj.chips !== undefined && obj.chips !== null) {
      for (const c of obj.chips) {
        if (c !== undefined && c !== null && typeof c.id === 'string' && c.id.length > 0) {
          chips.push({ id: c.id, label: typeof c.label === 'string' ? c.label : '' });
        }
      }
    }
    out.chips = chips;
    return out;
  } catch (e) {
    return out;
  }
}

/** 卡片绑定的字段集合（全部 string：布尔用 '1' / ''，见 toBinding 注释） */
export interface WidgetBinding {
  hasNote: string;
  noteId: string;
  noteTitle: string;
  noteBody: string;
  noteDate: string;
  notePinned: string;
  noteTotal: string;
  chip1Id: string;
  chip1Label: string;
  chip2Id: string;
  chip2Label: string;
  chip3Id: string;
  chip3Label: string;
  chip4Id: string;
  chip4Label: string;
  noteSize: string;
  chipSize: string;
  /** 这张卡自己的 formId：卡片点一下要把它带回来，设置页才知道改的是哪一张 */
  cardId: string;
}

/**
 * 快照 → 卡片绑定字段。
 *
 * **必须返回接口类型的普通对象字面量，不能用 Record 拼。**
 * Record 经过 createFormBindingData 后属性会丢光（日志里 formData.size = 0，卡片白屏）；
 * 传 JSON 字符串则相反 —— 整串被当成一个字段，size 是字节数，卡片里一个 key 都读不到。
 * 只有普通对象字面量才是框架真正按 key 展开的形式。
 *
 * 布尔统一转 '1' / ''：formBindingData 对 boolean 的支持随版本变化，字符串最稳。
 * 4 个胶囊也扁平化成 chip1Id…chip4Id，卡片渲染时不用解析数组。
 */
export function toBinding(snap: WidgetSnapshot, cardId: string): WidgetBinding {
  const c1: WidgetChipData | undefined = snap.chips.length > 0 ? snap.chips[0] : undefined;
  const c2: WidgetChipData | undefined = snap.chips.length > 1 ? snap.chips[1] : undefined;
  const c3: WidgetChipData | undefined = snap.chips.length > 2 ? snap.chips[2] : undefined;
  const c4: WidgetChipData | undefined = snap.chips.length > 3 ? snap.chips[3] : undefined;
  return {
    hasNote: snap.hasNote ? '1' : '',
    noteId: String(snap.noteId),
    noteTitle: snap.noteTitle,
    noteBody: snap.noteBody,
    noteDate: snap.noteDate,
    notePinned: snap.notePinned ? '1' : '',
    noteTotal: String(snap.noteTotal),
    chip1Id: c1 !== undefined ? c1.id : '',
    chip1Label: c1 !== undefined ? c1.label : '',
    chip2Id: c2 !== undefined ? c2.id : '',
    chip2Label: c2 !== undefined ? c2.label : '',
    chip3Id: c3 !== undefined ? c3.id : '',
    chip3Label: c3 !== undefined ? c3.label : '',
    chip4Id: c4 !== undefined ? c4.id : '',
    chip4Label: c4 !== undefined ? c4.label : '',
    noteSize: String(snap.noteSize),
    chipSize: String(snap.chipSize),
    cardId: cardId
  };
}

