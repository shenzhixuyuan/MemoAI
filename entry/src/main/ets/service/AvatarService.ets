import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { picker, fileIo as fs } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { AppContext } from '../common/AppContext';

const STORE_NAME: string = 'memorymate_avatars';
/** 昵称长度上限（字符数，emoji 也按一个字符算尽力保证不截断代理对） */
export const NAME_MAX: number = 36;
/**
 * 「我的昵称」= AI 对这个人的称呼，所以默认值是「你」（第二人称），
 * 早期版本误写成「我」（第一人称），模型会照着叫"我"，语义是反的。
 */
export const DEFAULT_MY_NAME: string = '你';
/** 旧版默认值，读出来时自动升级成「你」 */
export const LEGACY_MY_NAME: string = '我';
export const DEFAULT_AI_NAME: string = '记忆伙伴';

/** 头像 + 昵称 + 对话背景：mine/ai = 头像路径（空串用默认占位），myName/aiName = 昵称 */
export interface AvatarConfig {
  mine: string;
  ai: string;
  myName: string;
  aiName: string;
  /**
   * 对话空态中间那块的照片（独立的一份，和 ai 头像互不影响）。
   * 空串表示没设过，显示上传占位。
   */
  bg: string;
  /**
   * 这张照片的像素尺寸（缩放落盘后的，不是相册原图的）。
   * 对话页靠它判断「原图放得下还是放不下」：放得下就按原尺寸居中（不放大糊掉），
   * 放不下才铺满裁边。老版本存过图但没记尺寸，读到 0 时一律按「不放大」处理。
   */
  bgW: number;
  bgH: number;
}

/** 图片的像素尺寸（px，不是 vp） */
export interface ImageSize {
  w: number;
  h: number;
}

/** 仅昵称这一对（同步缓存用，不带头像路径） */
export interface NamePair {
  myName: string;
  aiName: string;
}

/**
 * 双方头像：系统选择器选图 → 复制到沙箱临时文件 → 移动/缩放裁剪 → 持久化最终头像。
 * 任何变更都会自增 AppStorage 版本号，聊天页监听后即时刷新。
 */
export class AvatarService {
  static readonly VERSION_KEY: string = 'avatarVersion';
  private static store: preferences.Preferences | undefined = undefined;

  private static async getStore(): Promise<preferences.Preferences> {
    if (!AvatarService.store) {
      AvatarService.store = await preferences.getPreferences(AppContext.get(), STORE_NAME);
    }
    return AvatarService.store;
  }

  private static avatarDir(): string {
    return AppContext.get().filesDir + '/avatars';
  }

  private static async ensureDir(): Promise<void> {
    try {
      await fs.mkdir(AvatarService.avatarDir(), true);
    } catch (e) {
      // 目录已存在
    }
  }

  private static async notify(): Promise<void> {
    AppStorage.setOrCreate(AvatarService.VERSION_KEY, Date.now());
  }

  static async get(): Promise<AvatarConfig> {
    const s: preferences.Preferences = await AvatarService.getStore();
    const storedMy: string = await s.get('myName', DEFAULT_MY_NAME) as string;
    const bgPath: string = await s.get('bg', '') as string;
    let bgW: number = await s.get('bgW', 0) as number;
    let bgH: number = await s.get('bgH', 0) as number;
    /**
     * 老版本存过照片但没记尺寸（bgW 是后来才加的）。
     * 尺寸拿不到，对话页就分不清「该铺满还是该按原尺寸放」，只能一直按不放大处理。
     * 这里补读一次并写回，之后走缓存值，不会每次都读文件。
     */
    if (bgPath.length > 0 && (bgW <= 0 || bgH <= 0)) {
      const size: ImageSize = await AvatarService.measure(bgPath);
      if (size.w > 0 && size.h > 0) {
        bgW = size.w;
        bgH = size.h;
        await s.put('bgW', bgW);
        await s.put('bgH', bgH);
        await s.flush();
      }
    }
    const config: AvatarConfig = {
      mine: await s.get('mine', '') as string,
      ai: await s.get('ai', '') as string,
      // 旧版把默认昵称写成了「我」，读到就换成「你」，避免模型把用户称作"我"
      myName: storedMy === LEGACY_MY_NAME ? DEFAULT_MY_NAME : storedMy,
      aiName: await s.get('aiName', DEFAULT_AI_NAME) as string,
      bg: bgPath,
      bgW: bgW,
      bgH: bgH
    };
    // 同步缓存：LlmService 组装 system prompt 时是同步函数，拿不到 await。
    // 缓存在这里与 setNames 都会更新，保证「改完昵称下一句就让 AI 知道」。
    AvatarService.cachedNames = { myName: config.myName, aiName: config.aiName };
    // 顺带刷新保护开关的同步缓存：清空全部记忆走的是同步判断
    AvatarService.guardCached = await s.get('nameGuard', false) as boolean;
    return config;
  }

  /** 进程内缓存的双方昵称（LlmService 同步读取用） */
  static cachedNames: NamePair = { myName: DEFAULT_MY_NAME, aiName: DEFAULT_AI_NAME };

  /** 按「字符」计数（emoji 的代理对算一个字符），用于昵称长度限制 */
  static charCount(text: string): number {
    let n: number = 0;
    for (let i: number = 0; i < text.length; i++) {
      const c: number = text.charCodeAt(i);
      if (c >= 0xD800 && c <= 0xDBFF && i + 1 < text.length) {
        i++;
      }
      n++;
    }
    return n;
  }

  /** 按字符截断，不会把 emoji 切成半个 */
  static truncateChars(text: string, max: number): string {
    let out: string = '';
    let n: number = 0;
    for (let i: number = 0; i < text.length; i++) {
      const c: number = text.charCodeAt(i);
      const step: number = (c >= 0xD800 && c <= 0xDBFF && i + 1 < text.length) ? 2 : 1;
      if (n >= max) {
        break;
      }
      out += text.substring(i, i + step);
      i += step - 1;
      n++;
    }
    return out;
  }

  /**
   * 昵称清洗：允许任意符号 / emoji，只做 trim + 长度截断（36 字符）。
   */
  static sanitizeName(raw: string, fallback: string): string {
    const name: string = raw === undefined || raw === null ? '' : String(raw).trim();
    if (name.length === 0) {
      return fallback;
    }
    return AvatarService.truncateChars(name, NAME_MAX);
  }

  /** 保存双方昵称并广播（对话页标题立即变成 AI 昵称） */
  static async setNames(myName: string, aiName: string): Promise<void> {
    const s: preferences.Preferences = await AvatarService.getStore();
    const my: string = AvatarService.sanitizeName(myName, DEFAULT_MY_NAME);
    const ai: string = AvatarService.sanitizeName(aiName, DEFAULT_AI_NAME);
    await s.put('myName', my);
    await s.put('aiName', ai);
    await s.flush();
    AvatarService.cachedNames = { myName: my, aiName: ai };
    await AvatarService.notify();
  }

  /** Image 组件加载沙箱文件必须带 file:// 前缀，直接传绝对路径会渲染为空 */
  static displayUri(path: string): string {
    if (path.length === 0 || path.startsWith('file://')) {
      return path;
    }
    return 'file://' + path;
  }

  /** 选图并复制到沙箱临时文件（不立即生效），返回临时路径；用户取消返回空串 */
  static async pick(kind: 'mine' | 'ai'): Promise<string> {
    return AvatarService.pickInto(kind + '_source');
  }

  /**
   * 选一张「对话背景」照片并落盘。
   *
   * 必须和头像那条链路彻底分开：早一版是复用头像选图（importAvatar('ai')），
   * 结果换背景顺手把 AI 头像也改了 —— 用户看到的是「两个入口混成一个」。
   * 这里落的是独立文件 `bg.jpg` + 独立键 `bg`，头像文件一个字节都不碰。
   *
   * 长边压到 1920 再存 JPEG：手机相册原图动辄 4000×3000、几 MB，
   * 每次进对话页都要解码一张 12MP 的图，冷启会明显卡一下；背景只需要铺满一屏。
   */
  static async importBg(): Promise<string> {
    const src: string = await AvatarService.pickInto('bg_source');
    if (src.length === 0) {
      return ''; // 用户取消
    }
    await AvatarService.ensureDir();
    const source: image.ImageSource = image.createImageSource(src);
    const info: image.ImageInfo = await source.getImageInfo();
    const pixelMap: image.PixelMap = await source.createPixelMap();
    const longest: number = Math.max(info.size.width, info.size.height);
    let scale: number = 1;
    if (longest > 1920) {
      scale = 1920 / longest;
      await pixelMap.scale(scale, scale);
    }
    // 落盘后的真实像素尺寸：对话页用它决定「原尺寸居中」还是「铺满裁边」
    const outW: number = Math.round(info.size.width * scale);
    const outH: number = Math.round(info.size.height * scale);
    const packer: image.ImagePacker = image.createImagePacker();
    const buffer: ArrayBuffer = await packer.packing(pixelMap, {
      format: 'image/jpeg', quality: 88
    } as image.PackingOption);
    /**
     * 文件名带时间戳，不用固定的 bg.jpg。
     *
     * Image 组件是按 URI 做解码缓存的：同名文件覆盖写以后，URI 没变，
     * 组件会直接复用上一次的像素，换完照片画面里还是旧图。
     * 每次换一个新文件名，URI 变了，才会真正重新解码。
     */
    const dest: string = AvatarService.avatarDir() + '/bg_' + Date.now() + '.jpg';
    const out: fs.File = await fs.open(dest,
      fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      await fs.write(out.fd, buffer);
    } finally {
      await fs.close(out.fd);
    }
    const s: preferences.Preferences = await AvatarService.getStore();
    const old: string = await s.get('bg', '') as string;
    await s.put('bg', dest);
    await s.put('bgW', outW);
    await s.put('bgH', outH);
    await s.flush();
    // 新图已经落地、配置也指向它了，再把上一张删掉；只删自己目录里 bg*.jpg，防误删
    if (old.length > 0 && old !== dest && AvatarService.isOwnBg(old)) {
      try {
        await fs.unlink(old);
      } catch (e) {
        // 旧文件可能已经不在了，删不掉不影响换图
      }
    }
    await AvatarService.notify();
    // 已经解码、压好、写盘了，源文件（相册原图，常见 2MB 上下）留着只是占地方
    try {
      await fs.unlink(src);
    } catch (e) {
      // 删不掉也不影响，下次 pickInto 会覆盖同名文件
    }
    return dest;
  }

  /** 是不是本应用存的那张对话照片（只认 avatars 目录下 bg 开头、jpg 结尾的文件） */
  private static isOwnBg(path: string): boolean {
    if (path.indexOf(AvatarService.avatarDir() + '/bg') !== 0) {
      return false;
    }
    return path.toLowerCase().endsWith('.jpg');
  }

  /** 读文件头拿像素尺寸；读不出来（文件没了 / 格式坏了）返回 0，调用方按「不知道」处理 */
  private static async measure(path: string): Promise<ImageSize> {
    try {
      const source: image.ImageSource = image.createImageSource(path);
      const info: image.ImageInfo = await source.getImageInfo();
      const size: ImageSize = { w: info.size.width, h: info.size.height };
      await source.release();
      return size;
    } catch (e) {
      return { w: 0, h: 0 };
    }
  }

  /** 去掉背景照片，回到默认渐变（沙箱里的旧图不删，误点了还能再选回来） */
  static async resetBg(): Promise<void> {
    const s: preferences.Preferences = await AvatarService.getStore();
    await s.put('bg', '');
    await s.put('bgW', 0);
    await s.put('bgH', 0);
    await s.flush();
    await AvatarService.notify();
  }

  /**
   * 选图 + 复制，destBase 决定沙箱里的文件名（不带扩展名）。
   * 抽出来是因为头像源图与相框图走的是同一套选图/复制链路，只有落盘名字不同。
   */
  private static async pickInto(destBase: string): Promise<string> {
    const ctx: common.Context = AppContext.get();
    const pickerInstance: picker.DocumentViewPicker =
      new picker.DocumentViewPicker(ctx as common.UIAbilityContext);
    const options: picker.DocumentSelectOptions = {
      fileSuffixFilters: ['.jpg', '.jpeg', '.png', '.webp', '.gif']
    };
    const uris: string[] = await pickerInstance.select(options);
    if (uris.length === 0) {
      return '';
    }
    await AvatarService.ensureDir();
    const lower: string = uris[0].toLowerCase();
    let ext: string = '.jpg';
    if (lower.endsWith('.png')) {
      ext = '.png';
    } else if (lower.endsWith('.webp')) {
      ext = '.webp';
    } else if (lower.endsWith('.gif')) {
      ext = '.gif';
    } else if (lower.endsWith('.jpeg')) {
      ext = '.jpeg';
    }
    const dest: string = AvatarService.avatarDir() + '/' + destBase + ext;
    // DocumentViewPicker 返回的是 URI，不是普通路径：必须先 open 拿 FD 再 copy，
    // 直接把 URI 传给 copyFile 会报 13900002 No such file or directory。
    const src: fs.File = await fs.open(uris[0], fs.OpenMode.READ_ONLY);
    try {
      await fs.copyFile(src.fd, dest);
    } finally {
      await fs.close(src.fd);
    }
    return dest;
  }

  /**
   * 按裁剪页的预览参数裁剪并压缩为 256×256 JPEG，保存为最终头像。
   * scale/offsetX/offsetY 来自「移动和缩放」页面，previewSize 单位 vp。
   */
  static async cropAndSave(kind: 'mine' | 'ai', src: string, scale: number,
    offsetX: number, offsetY: number, previewSize: number, overscan: number = 1): Promise<string> {
    await AvatarService.ensureDir();
    const source: image.ImageSource = image.createImageSource(src);
    const info: image.ImageInfo = await source.getImageInfo();
    const pixelMap: image.PixelMap = await source.createPixelMap();
    const w: number = info.size.width;
    const h: number = info.size.height;

    // 预览里 Image 用 cover×overscan 填满正方形，再乘用户缩放；据此反推原图裁剪框。
    const cover: number = Math.max(previewSize / w, previewSize / h) * overscan;
    const effective: number = cover * Math.max(scale, 0.01);
    let side: number = Math.min(previewSize / effective, w, h);
    let left: number = w / 2 - offsetX / effective - side / 2;
    let top: number = h / 2 - offsetY / effective - side / 2;
    left = Math.max(0, Math.min(left, w - side));
    top = Math.max(0, Math.min(top, h - side));

    await pixelMap.crop({
      x: Math.round(left),
      y: Math.round(top),
      size: { width: Math.round(side), height: Math.round(side) }
    } as image.Region);
    if (side > 256) {
      await pixelMap.scale(256 / side, 256 / side);
    }

    const packer: image.ImagePacker = image.createImagePacker();
    const buffer: ArrayBuffer = await packer.packing(pixelMap, {
      format: 'image/jpeg', quality: 90
    } as image.PackingOption);
    const dest: string = AvatarService.avatarDir() + '/' + kind + '.jpg';
    const out: fs.File = await fs.open(dest,
      fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      await fs.write(out.fd, buffer);
    } finally {
      await fs.close(out.fd);
    }

    const s: preferences.Preferences = await AvatarService.getStore();
    await s.put(kind, dest);
    await s.flush();
    await AvatarService.notify();
    return dest;
  }

  /** 恢复默认头像（只清配置，不动沙箱里已裁剪的文件） */
  static async reset(kind: 'mine' | 'ai'): Promise<void> {
    const s: preferences.Preferences = await AvatarService.getStore();
    await s.put(kind, '');
    await s.flush();
    await AvatarService.notify();
  }

  /**
   * 昵称记忆保护（默认关闭）。
   *
   * 开启后「清空全部记忆」不删那两条称呼记忆 —— 昵称是驱动 system prompt 人称的输入，
   * 清空后 AI 会退回叫「你 / 记忆伙伴」，用户得重新写一遍。
   * 默认关闭：保护是一条策略，不该默认改变「清空 = 全清」的语义。
   */
  static async getGuard(): Promise<boolean> {
    const s: preferences.Preferences = await AvatarService.getStore();
    return await s.get('nameGuard', false) as boolean;
  }

  static async setGuard(on: boolean): Promise<void> {
    const s: preferences.Preferences = await AvatarService.getStore();
    await s.put('nameGuard', on);
    await s.flush();
    AvatarService.guardCached = on;
  }

  /**
   * 点对话照片要不要全屏预览（默认关闭）。
   *
   * 为什么会有人想关：空态那张照片是「摆在那给你看」的，不是入口。
   * 铺了一张图之后整屏只有它能点，点哪都跳全屏 —— 想滚动、想找输入框时很容易误触。
   * 关闭时点照片什么都不做（没照片时仍然是「点一下挑一张」，那条路不该堵死）。
   */
  static async getStagePreview(): Promise<boolean> {
    const s: preferences.Preferences = await AvatarService.getStore();
    return await s.get('stagePreview', false) as boolean;
  }

  static async setStagePreview(on: boolean): Promise<void> {
    const s: preferences.Preferences = await AvatarService.getStore();
    await s.put('stagePreview', on);
    await s.flush();
    // 广播一次：对话页常驻不重建，不广播就还按旧开关走
    await AvatarService.notify();
  }

  /**
   * 同步读取昵称记忆保护开关（`clearAllMemory` 是同步链路的一部分，
   * 不能在那里 await 再决定删不删）。缓存由 getGuard / setGuard 更新，
   * ChatView 启动时本来就会 `AvatarService.get()`，所以这里补一次读取。
   */
  static guardCached: boolean = false;
  static async refreshGuardCache(): Promise<void> {
    AvatarService.guardCached = await AvatarService.getGuard();
  }
}
