import preferences from "@ohos:data.preferences";
import type common from "@ohos:app.ability.common";
import picker from "@ohos:file.picker";
import fs from "@ohos:file.fs";
import image from "@ohos:multimedia.image";
import { AppContext } from "@normalized:N&&&entry/src/main/ets/common/AppContext&";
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
/** 头像 + 昵称配置：mine/ai = 头像路径（空串用默认占位），myName/aiName = 昵称 */
export interface AvatarConfig {
    mine: string;
    ai: string;
    myName: string;
    aiName: string;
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
        }
        catch (e) {
            // 目录已存在
        }
    }
    private static async notify(): Promise<void> {
        AppStorage.setOrCreate(AvatarService.VERSION_KEY, Date.now());
    }
    static async get(): Promise<AvatarConfig> {
        const s: preferences.Preferences = await AvatarService.getStore();
        const storedMy: string = await s.get('myName', DEFAULT_MY_NAME) as string;
        const config: AvatarConfig = {
            mine: await s.get('mine', '') as string,
            ai: await s.get('ai', '') as string,
            // 旧版把默认昵称写成了「我」，读到就换成「你」，避免模型把用户称作"我"
            myName: storedMy === LEGACY_MY_NAME ? DEFAULT_MY_NAME : storedMy,
            aiName: await s.get('aiName', DEFAULT_AI_NAME) as string
        };
        // 同步缓存：LlmService 组装 system prompt 时是同步函数，拿不到 await。
        // 缓存在这里与 setNames 都会更新，保证「改完昵称下一句就让 AI 知道」。
        AvatarService.cachedNames = { myName: config.myName, aiName: config.aiName };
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
        const ctx: common.Context = AppContext.get();
        const pickerInstance: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx as common.UIAbilityContext);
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
        }
        else if (lower.endsWith('.webp')) {
            ext = '.webp';
        }
        else if (lower.endsWith('.gif')) {
            ext = '.gif';
        }
        else if (lower.endsWith('.jpeg')) {
            ext = '.jpeg';
        }
        const dest: string = AvatarService.avatarDir() + '/' + kind + '_source' + ext;
        // DocumentViewPicker 返回的是 URI，不是普通路径：必须先 open 拿 FD 再 copy，
        // 直接把 URI 传给 copyFile 会报 13900002 No such file or directory。
        const src: fs.File = await fs.open(uris[0], fs.OpenMode.READ_ONLY);
        try {
            await fs.copyFile(src.fd, dest);
        }
        finally {
            await fs.close(src.fd);
        }
        return dest;
    }
    /**
     * 按裁剪页的预览参数裁剪并压缩为 256×256 JPEG，保存为最终头像。
     * scale/offsetX/offsetY 来自「移动和缩放」页面，previewSize 单位 vp。
     */
    static async cropAndSave(kind: 'mine' | 'ai', src: string, scale: number, offsetX: number, offsetY: number, previewSize: number, overscan: number = 1): Promise<string> {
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
        const out: fs.File = await fs.open(dest, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
        try {
            await fs.write(out.fd, buffer);
        }
        finally {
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
}
