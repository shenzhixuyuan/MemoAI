import { preferences } from '@kit.ArkData';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { picker, fileIo as fs } from '@kit.CoreFileKit';
import { window } from '@kit.ArkUI';
import { AppContext } from '../common/AppContext';

const STORE_NAME: string = 'memorymate_appearance';

/** 正文字号范围（fp）：13 太小、30 以上气泡里一行放不下几个字 */
export const FONT_SIZE_MIN: number = 13;
export const FONT_SIZE_MAX: number = 30;
/** 行距倍数范围 */
export const LINE_HEIGHT_MIN: number = 1.2;
export const LINE_HEIGHT_MAX: number = 2.4;
/** 段间距范围（vp） */
export const PARA_MIN: number = 0;
export const PARA_MAX: number = 24;
/**
 * 气泡最大宽度范围：占「聊天列表可用宽度」的百分比（默认 75%）。
 * 2026-11-29 修订：改成直接对应「屏幕宽度的 75%」这一直观语义，不再乘坐在正文行宽上，
 * 否则头像 + 操作键先吃掉一截，75% 实际只有 50% 出头。
 * 2026-11-29 再修订：上限从 90 收到 85 —— 气泡左侧还有头像 40 + 间距 8，
 * 「列表宽 − 48」才是物理天花板（约 86%），写 90 会有一段调了没反应的死区。
 */
export const WIDTH_MIN: number = 55;
export const WIDTH_MAX: number = 85;
/** 字号缩放基准：17fp 为 1.0 倍，「我的」设置页整体跟随这个比例放大/缩小 */
export const FONT_BASE: number = 17;

/**
 * 一级页面大标题基准字号。
 * 对话（顶部昵称）/ 便签（分类名）/ 我的（「设置」）三个主页面共用一个值 ——
 * 之前分别是 18 / 20 / 22，同一层级的标题三个尺寸，切 Tab 时肉眼能看出跳动。
 *
 * 2026-12-04 回调：22 在真机上（正文字号 21fp 时实渲染约 27fp）横向撑满、字面过重，
 * 观感很「廉价」；回到 18，同一设置下实渲染约 22fp，和子页标题只差一档。
 */
export const TITLE_PAGE: number = 18;
/** 设置子页标题基准字号（返回箭头右边那行字），比一级标题小一档 */
export const TITLE_SUB: number = 16;

/**
 * 外观配置：界面 + 对话排版。
 *
 * 2026-11-29 修订：行距 / 段间距 / 正文宽度由「紧凑·舒适·宽松」三档改为具体数值，
 * 字号也不再用 4 个固定档，改成可 ±1 连续调节。旧配置读取时按档位映射到数值，不会丢设置。
 */
export interface AppearanceConfig {
  displayMode: string;       // system | light | dark
  interfaceFont: string;     // 字体 familyName，'' 表示系统默认
  listView: string;          // card | compact
  immersiveStatus: boolean;
  bodyFont: string;          // 字体 familyName，'' 表示系统默认
  /**
   * 正文字体（界面文案）：'system' 默认（系统黑体，笔画饱满）/ 'thin' 原生（HarmonyOS Sans SC，笔画轻一档）。
   * 2026-12-12 新增：用户觉得默认黑体正文偏粗，希望能像其他 App 那样细一点。
   * 曾有一档 'serif'（思源宋体），真机上只在便签生效、对话页气泡不跟，已按用户要求撤掉；
   * 旧配置里残留的 'serif' 会走不到任何分支，等同 'system'。
   */
  bodyFace: string;
  bodyFontSize: number;      // 13 ~ 30（fp）
  lineHeight: number;        // 1.2 ~ 2.4 倍（行高 = 字号 × 倍数）
  paragraphSpacing: number;  // 0 ~ 24（vp，段间距）
  bodyWidth: number;         // 55 ~ 90（%，气泡最大宽度占聊天列表宽度）
}

const DEFAULT: AppearanceConfig = {
  displayMode: 'system',
  interfaceFont: '',
  listView: 'card',
  immersiveStatus: false,
  bodyFont: '',
  bodyFace: 'system',
  bodyFontSize: 17,
  lineHeight: 1.6,
  paragraphSpacing: 10,
  bodyWidth: 75
};

/**
 * 「原生」档的族名。同一份 /system/fonts/HarmonyOS_Sans_SC.ttf 静态字面：
 * 真机实测它的笔画只有系统默认字的一半多（同一「好」字 68px 字宽，笔画中位 5px vs 9px），
 * 和微博/小红书这类 App 的正文观感接近。想「不压眼」就选它。
 */
export const FACE_THIN: string = 'HarmonyOS Sans SC';

/**
 * 「我的」设置页的字号缩放系数（模块级，供 uiFont() 读取）。
 * 只在设置页相关组件里调用，便签页不缩放 —— 用户要求只对「对话排版」和「我的」生效。
 */
let uiScale: number = 1;

/** 把基准字号按当前外观设置缩放后返回（设置页专用） */
export function uiFont(size: number): number {
  return Math.round(size * uiScale);
}

function clamp(value: number, min: number, max: number): number {
  if (value < min) { return min; }
  if (value > max) { return max; }
  return value;
}

/** 外观设置：持久化 + 本地字体导入 + 系统显示模式/沉浸式状态栏 */
export class AppearanceService {
  private static store: preferences.Preferences | undefined = undefined;
  private static fontDir: string = '';
  /** 最近一次读到的字号，供 uiFont() 在没有重新读取时也能拿到合理缩放 */
  private static lastFontSize: number = DEFAULT.bodyFontSize;

  private static async getStore(): Promise<preferences.Preferences> {
    if (!AppearanceService.store) {
      AppearanceService.store = await preferences.getPreferences(AppContext.get(), STORE_NAME);
    }
    return AppearanceService.store;
  }

  /** 当前生效的缩放系数（供常驻组件在收到外观变更广播时主动同步） */
  static currentScale(): number {
    return uiScale;
  }

  /** 当前设置字号对应的缩放系数（1.0 = 基准 17fp） */
  static scaleOf(fontSize: number): number {
    return clamp(fontSize / FONT_BASE, 0.86, 1.3);
  }

  /**
   * 界面标题字号 = 基准 × 当前缩放。
   * 各页面标题统一从这里取，避免「有的标题跟着字号变、有的不变」。
   * 传 config 而不是直接读模块级 uiScale：config 是 @State，变了才会触发组件重绘，
   * 读模块变量在子组件的 @Prop 没变时不会重跑。
   */
  static titleSize(c: AppearanceConfig, base: number): number {
    return Math.round(base * AppearanceService.scaleOf(AppearanceService.bodySize(c)));
  }

  /** 保持 uiScale 与最新配置同步 */
  private static syncScale(fontSize: number): void {
    AppearanceService.lastFontSize = fontSize;
    uiScale = AppearanceService.scaleOf(fontSize);
  }

  static clampFontSize(v: number): number {
    return Math.round(clamp(v, FONT_SIZE_MIN, FONT_SIZE_MAX));
  }

  static clampLineHeight(v: number): number {
    return Math.round(clamp(v, LINE_HEIGHT_MIN, LINE_HEIGHT_MAX) * 10) / 10;
  }

  static clampParagraph(v: number): number {
    return Math.round(clamp(v, PARA_MIN, PARA_MAX) / 2) * 2;
  }

  static clampWidth(v: number): number {
    return Math.round(clamp(v, WIDTH_MIN, WIDTH_MAX) / 5) * 5;
  }

  /** 正文字号：对话气泡 / 便签正文 / 记忆正文共用同一套「对话排版」 */
  static bodySize(c: AppearanceConfig): number {
    return c.bodyFontSize >= FONT_SIZE_MIN ? c.bodyFontSize : DEFAULT.bodyFontSize;
  }

  /** 正文行高 = 字号 × 行距倍数（外观设置里的「行距」） */
  static bodyLine(c: AppearanceConfig): number {
    return Math.round(AppearanceService.bodySize(c) * AppearanceService.bodyRatio(c));
  }

  /** 行距倍数（1.2 ~ 2.4） */
  static bodyRatio(c: AppearanceConfig): number {
    return c.lineHeight > 0 ? c.lineHeight : DEFAULT.lineHeight;
  }

  /** 沉浸式状态栏下标题栏需要补的高度（vp）：只在这里定义一次，避免各页写死 28 */
  static headerTopOf(c: AppearanceConfig): number {
    return c.immersiveStatus ? 28 : 0;
  }

  /**
   * 读取外观配置并把「标题栏补偿高度 + 配置」交给调用方。
   * 设置页与便签页此前各抄了一份同样的 get().then(...)，这里统一收口。
   */
  static applyHeaderTop(apply: (top: number, c: AppearanceConfig) => void): void {
    AppearanceService.get().then((c: AppearanceConfig): void => {
      apply(AppearanceService.headerTopOf(c), c);
    });
  }

  /** 正文字体族：未导入自定义字体时用系统默认 */
  /**
   * 正文用哪套字体。
   * 「正文字体」选了「原生」时优先用它；
   * 否则「全局字体」里导入的自定义字体；没单独设置时跟随「界面字体」，最后才回系统默认。
   * 这样只换一个字体设置，全站（标题 + 列表 + 正文）都是同一套字，
   * 不会出现「换了字体只有标题变、正文还是旧字」的割裂感。
   */
  static bodyFamily(c: AppearanceConfig): string {
    if (c.bodyFace === 'thin') {
      return FACE_THIN;
    }
    if (c.bodyFont.length > 0) {
      return c.bodyFont;
    }
    return c.interfaceFont;
  }

  static async get(): Promise<AppearanceConfig> {
    const s: preferences.Preferences = await AppearanceService.getStore();
    // 行距：新键 lineHeight（数值）；没有就读旧档位键 lineSpacing 做迁移
    let lineHeight: number = await s.get('lineHeight', 0) as number;
    if (!(lineHeight >= LINE_HEIGHT_MIN && lineHeight <= LINE_HEIGHT_MAX)) {
      const legacy: string = await s.get('lineSpacing', 'normal') as string;
      lineHeight = legacy === 'tight' ? 1.4 : (legacy === 'loose' ? 1.8 : 1.6);
    }
    // 段间距：新键 paragraphSpacingVp（数值）；旧键 paragraphSpacing 是档位字符串
    let para: number = await s.get('paragraphSpacingVp', -1) as number;
    if (!(para >= PARA_MIN && para <= PARA_MAX)) {
      const legacy: string = await s.get('paragraphSpacing', 'normal') as string;
      para = legacy === 'tight' ? 6 : (legacy === 'loose' ? 14 : 10);
    }
    // 正文宽度：新键 bubbleWidthPct（占列表宽度的 %）；旧键 bodyWidthPct 是按“正文行宽”算的，
    // 语义不同，读取时按 75/88 折算一次，避免老用户升级后气泡突然又变窄/变宽。
    let widthPct: number = await s.get('bubbleWidthPct', -1) as number;
    if (!(widthPct > 0)) {
      const oldPct: number = await s.get('bodyWidthPct', -1) as number;
      if (oldPct > 0) {
        widthPct = Math.round(oldPct * 75 / 88);
      } else {
        const legacy: string = await s.get('bodyWidth', 'normal') as string;
        widthPct = legacy === 'tight' ? 60 : (legacy === 'loose' ? 90 : 75);
      }
    }
    const fontSize: number = AppearanceService.clampFontSize(await s.get('bodyFontSize', DEFAULT.bodyFontSize) as number);
    AppearanceService.syncScale(fontSize);
    return {
      displayMode: await s.get('displayMode', DEFAULT.displayMode) as string,
      interfaceFont: await s.get('interfaceFont', DEFAULT.interfaceFont) as string,
      listView: await s.get('listView', DEFAULT.listView) as string,
      immersiveStatus: await s.get('immersiveStatus', DEFAULT.immersiveStatus) as boolean,
      bodyFont: await s.get('bodyFont', DEFAULT.bodyFont) as string,
      bodyFace: await s.get('bodyFace', DEFAULT.bodyFace) as string,
      bodyFontSize: fontSize,
      lineHeight: AppearanceService.clampLineHeight(lineHeight),
      paragraphSpacing: AppearanceService.clampParagraph(para),
      bodyWidth: AppearanceService.clampWidth(widthPct)
    };
  }

  /** 配置变更通知键：任何页面保存后自增，监听方据此重新读取 */
  static readonly VERSION_KEY: string = 'appearanceVersion';

  static async save(config: AppearanceConfig): Promise<void> {
    const s: preferences.Preferences = await AppearanceService.getStore();
    // 先同步缩放系数：设置页自身要在这次重绘里就用上新字号
    AppearanceService.syncScale(config.bodyFontSize);
    await s.put('displayMode', config.displayMode);
    await s.put('interfaceFont', config.interfaceFont);
    await s.put('listView', config.listView);
    await s.put('immersiveStatus', config.immersiveStatus);
    await s.put('bodyFont', config.bodyFont);
    await s.put('bodyFace', config.bodyFace);
    await s.put('bodyFontSize', config.bodyFontSize);
    await s.put('lineHeight', config.lineHeight);
    await s.put('paragraphSpacingVp', config.paragraphSpacing);
    await s.put('bubbleWidthPct', config.bodyWidth);
    await s.flush();
    // 通知所有页面重新读取（Tabs 切换不触发 aboutToAppear，靠这个立即生效）
    AppStorage.setOrCreate(AppearanceService.VERSION_KEY, Date.now());
    AppStorage.setOrCreate('interfaceFont', config.interfaceFont);
  }

  /** 把显示模式应用到系统配置（跟随系统 / 浅色 / 深色） */
  static applyDisplayMode(mode: string): void {
    const ctx: common.Context = AppContext.get();
    const appCtx: common.ApplicationContext = ctx.getApplicationContext();
    if (mode === 'light') {
      appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } else if (mode === 'dark') {
      appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } else {
      appCtx.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    }
  }

  /** 沉浸式状态栏：让页面内容延伸到屏幕顶部 */
  static async applyImmersive(enabled: boolean): Promise<void> {
    try {
      const ctx: common.Context = AppContext.get();
      const win: window.Window = await window.getLastWindow(ctx);
      await win.setWindowLayoutFullScreen(enabled);
    } catch (e) {
      // 部分设备不支持时静默跳过，不影响其他设置
    }
  }

  /** 字体沙箱目录（懒创建） */
  private static async fontFolder(): Promise<string> {
    if (AppearanceService.fontDir.length === 0) {
      const ctx: common.Context = AppContext.get();
      const dir: string = ctx.filesDir + '/fonts';
      try {
        await fs.mkdir(dir, true);
      } catch (e) {
        // 目录已存在
      }
      AppearanceService.fontDir = dir;
    }
    return AppearanceService.fontDir;
  }

  /**
   * 打开系统文件选择器，复制选中的字体到沙箱并注册。
   * @param kind body = 正文字体，interface = 界面字体
   * @param register 由 UI 组件传入的注册回调（需要 UIContext 的 Font 对象）
   * @returns 字体 familyName；用户取消返回空串
   */
  static async pickAndRegisterFont(
    kind: 'body' | 'interface',
    register: (familyName: string, filePath: string) => void
  ): Promise<string> {
    const ctx: common.Context = AppContext.get();
    const pickerInstance: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx as common.UIAbilityContext);
    const options: picker.DocumentSelectOptions = {
      fileSuffixFilters: ['.ttf', '.otf', '.ttc']
    };
    const uris: string[] = await pickerInstance.select(options);
    if (uris.length === 0) {
      return '';
    }
    const dir: string = await AppearanceService.fontFolder();
    const familyName: string = kind === 'body' ? 'MemoryMateBody' : 'MemoryMateUI';
    const suffix: string = uris[0].toLowerCase().endsWith('.otf') ? '.otf' : '.ttf';
    const dest: string = dir + '/' + familyName + suffix;
    await fs.copyFile(uris[0], dest);
    register(familyName, dest);
    return familyName;
  }

  /** 应用启动时恢复已导入的字体（文件在沙箱里，重新注册即可） */
  static async restoreFonts(register: (familyName: string, filePath: string) => void): Promise<void> {
    const config: AppearanceConfig = await AppearanceService.get();
    const dir: string = await AppearanceService.fontFolder();
    if (config.bodyFont.length > 0) {
      const path: string = dir + '/' + config.bodyFont + '.ttf';
      const otf: string = dir + '/' + config.bodyFont + '.otf';
      try {
        await fs.access(path);
        register(config.bodyFont, path);
      } catch (e) {
        try {
          await fs.access(otf);
          register(config.bodyFont, otf);
        } catch (e2) {
          // 字体文件丢失，忽略
        }
      }
    }
    if (config.interfaceFont.length > 0) {
      const path: string = dir + '/' + config.interfaceFont + '.ttf';
      const otf: string = dir + '/' + config.interfaceFont + '.otf';
      try {
        await fs.access(path);
        register(config.interfaceFont, path);
      } catch (e) {
        try {
          await fs.access(otf);
          register(config.interfaceFont, otf);
        } catch (e2) {
          // 字体文件丢失，忽略
        }
      }
    }
  }
}
