import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { util, taskpool } from '@kit.ArkTS';
import { image } from '@kit.ImageKit';
import { pdfService } from '@kit.PDFKit';
import { AppContext } from '../common/AppContext';
import { Logger } from '../common/Logger';
import { Attachment } from '../model/MemoryModel';
import { compressJpeg, makeThumb } from './AttachWorker';

const TAG: string = 'AttachService';

/** 长边上限：OpenAI 视觉的「高精度」档就是 1568，再大只是白烧 token */
export const MAX_IMAGE_EDGE: number = 1568;
const JPEG_QUALITY: number = 82;
/**
 * 气泡与待发区用的缩略图：显示最大也就 60~220vp，240 足够清楚，
 * 解码内存从 9.8MB 降到约 0.23MB。全屏预览仍走主图。
 */
const MAX_THUMB_EDGE: number = 240;
const THUMB_QUALITY: number = 78;
/** 单个附件硬上限 10MB：图片还要压缩，文件/PDF 需要整块读进内存，再大就会 OOM */
export const MAX_ATTACH_BYTES: number = 10 * 1024 * 1024;
/** 单张原图上限，与总上限一致（解码内存吃不消更大的） */
const MAX_SOURCE_BYTES: number = MAX_ATTACH_BYTES;
/** 文本文件只读前 200KB，再多对理解文档没有帮助，只是烧 token */
const MAX_TEXT_BYTES: number = 200 * 1024;
/** PDF 最多读 30 页、最多取 6000 字 */
const PDF_MAX_PAGES: number = 30;
const PDF_MAX_CHARS: number = 6000;
export const MAX_IMAGES: number = 9;
export const MAX_FILES: number = 3;

const IMAGE_EXT: string[] = ['.jpg', '.jpeg', '.png', '.webp', '.bmp', '.heic', '.heif'];
const TEXT_EXT: string[] = [
  '.txt', '.md', '.markdown', '.json', '.csv', '.log', '.xml', '.yaml', '.yml', '.ini',
  '.js', '.ts', '.ets', '.py', '.java', '.kt', '.c', '.h', '.cpp', '.cs', '.go', '.rs',
  '.html', '.css', '.sql', '.sh', '.conf', '.properties', '.srt', '.vtt'
];

/** 选择结果：成功项 + 失败原因（失败项不能无声吞掉，用户会以为没点到） */
export interface AttachPickResult {
  items: Attachment[];
  error: string;
}

/**
 * 附件服务：选取 → 预处理 → 落沙箱 → 供 UI 与请求层使用。
 *
 * 设计要点：
 *  - 图片一律压到长边 1568、JPEG q82，重编码顺带丢掉 EXIF（含 GPS）；
 *  - 压缩在 TaskPool 里做，并发只用 2 —— 9 张 12MP 同时解码能吃掉几百 MB；
 *  - 文本/PDF 在主线程读（纯 IO + 字符串处理，量很小），文本截断 200KB；
 *  - 所有文件落在 filesDir/attachments，删消息时要级联删，否则沙箱会一直涨。
 */
export class AttachService {
  static dir(): string {
    return AppContext.get().filesDir + '/attachments';
  }

  private static async ensureDir(): Promise<void> {
    try {
      await fs.mkdir(AttachService.dir(), true);
    } catch (e) {
      // 已存在
    }
  }

  /** Image 组件加载沙箱文件必须带 file:// 前缀 */
  static displayUri(path: string): string {
    if (path.length === 0 || path.startsWith('file://')) {
      return path;
    }
    return 'file://' + path;
  }

  /**
   * 气泡里该用哪个 uri：有缩略图就用缩略图，没有（老数据或生成失败）就回落主图。
   * 全屏预览与发给模型都用主图，只有展示层需要这张小的。
   */
  static thumbUri(a: Attachment): string {
    const thumb: string = a.thumbPath !== undefined ? a.thumbPath : '';
    return AttachService.displayUri(thumb.length > 0 ? thumb : a.path);
  }

  private static extOf(uri: string): string {
    const lower: string = uri.toLowerCase();
    const q: number = lower.indexOf('?');
    const clean: string = q > 0 ? lower.substring(0, q) : lower;
    const dot: number = clean.lastIndexOf('.');
    return dot > 0 ? clean.substring(dot) : '';
  }

  /** 只取大小，不读内容：超大文件在读进内存之前就要拦掉 */
  private static async sizeOf(pathOrUri: string): Promise<number> {
    const file: fs.File = await fs.open(pathOrUri, fs.OpenMode.READ_ONLY);
    try {
      const stat: fs.Stat = await fs.stat(file.fd);
      return stat.size;
    } finally {
      await fs.close(file.fd);
    }
  }

  /** 超限统一提示：文案里带实际大小，用户才知道是该压缩还是该换文件 */
  private static tooBig(size: number): Error {
    const mb: string = (size / 1024 / 1024).toFixed(1);
    return new Error('这个文件 ' + mb + 'MB，超过 10MB 上限，请压缩或截取后再发');
  }

  /** 读满一个文件。fs.read 不保证一次读全，大图必须循环到 EOF */
  static async readAll(pathOrUri: string): Promise<ArrayBuffer> {
    const file: fs.File = await fs.open(pathOrUri, fs.OpenMode.READ_ONLY);
    try {
      const stat: fs.Stat = await fs.stat(file.fd);
      const size: number = stat.size;
      if (size <= 0) {
        return new ArrayBuffer(0);
      }
      // 双保险：调用方一般已 stat 过，这里再兜一次，防止漏判把内存直接吃满
      if (size > MAX_ATTACH_BYTES) {
        throw AttachService.tooBig(size);
      }
      const out: ArrayBuffer = new ArrayBuffer(size);
      let offset: number = 0;
      while (offset < size) {
        const chunk: ArrayBuffer = out.slice(offset, size);
        const read: number = await fs.read(file.fd, chunk);
        if (read <= 0) {
          break;
        }
        // slice 是拷贝：把它写回 out 的对应位置
        const dst: Uint8Array = new Uint8Array(out, offset, read);
        dst.set(new Uint8Array(chunk, 0, read));
        offset += read;
      }
      return offset === size ? out : out.slice(0, offset);
    } finally {
      await fs.close(file.fd);
    }
  }

  private static async writeFile(name: string, data: ArrayBuffer): Promise<string> {
    await AttachService.ensureDir();
    const dest: string = AttachService.dir() + '/' + name;
    const out: fs.File = await fs.open(dest, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      await fs.write(out.fd, data);
    } finally {
      await fs.close(out.fd);
    }
    return dest;
  }

  private static fileName(prefix: string, ext: string): string {
    const rand: number = Math.floor(Math.random() * 1e6);
    return prefix + '_' + Date.now() + '_' + String(rand) + ext;
  }

  /**
   * 单张图：读原图 → 子线程压到长边 1568 → 落沙箱 → 再出一张 240 的缩略图。
   * 返回值里的 width/height 是压缩后的尺寸（用于气泡按真实比例留位，避免加载时跳动）。
   * thumbPath 是气泡/待发区用的那张小图；主图只留给全屏预览和发给模型。
   */
  static async addImage(uri: string): Promise<Attachment> {
    const size: number = await AttachService.sizeOf(uri);
    if (size > MAX_SOURCE_BYTES) {
      throw AttachService.tooBig(size);
    }
    const raw: ArrayBuffer = await AttachService.readAll(uri);
    const task: taskpool.Task = new taskpool.Task(compressJpeg, raw, MAX_IMAGE_EDGE, JPEG_QUALITY);
    const packed: ArrayBuffer = await taskpool.execute(task) as ArrayBuffer;
    const dest: string = await AttachService.writeFile(AttachService.fileName('img', '.jpg'), packed);

    let w: number = 0;
    let h: number = 0;
    try {
      const src: image.ImageSource = image.createImageSource(dest);
      const info: image.ImageInfo = await src.getImageInfo();
      w = info.size.width;
      h = info.size.height;
      src.release();
    } catch (e) {
      Logger.warn(TAG, '读取压缩图尺寸失败，按 0 处理');
    }

    // 缩略图是纯优化：失败就当没有，气泡回落到主图，绝不因为它让整个附件流程报错
    let thumbPath: string = '';
    try {
      const thumbTask: taskpool.Task = new taskpool.Task(makeThumb, packed, MAX_THUMB_EDGE, THUMB_QUALITY);
      const thumb: ArrayBuffer = await taskpool.execute(thumbTask) as ArrayBuffer;
      thumbPath = await AttachService.writeFile(AttachService.fileName('thumb', '.jpg'), thumb);
    } catch (e) {
      Logger.warn(TAG, '缩略图生成失败，气泡将使用主图：' + (e as Error).message);
    }

    Logger.info(TAG, '图片压缩：' + Math.round(size / 1024) + 'KB → ' +
      Math.round(packed.byteLength / 1024) + 'KB，' + w + 'x' + h +
      (thumbPath.length > 0 ? '（含缩略图）' : ''));
    return {
      kind: 'image', name: AttachService.baseName(uri), mime: 'image/jpeg',
      size: packed.byteLength, path: dest, thumbPath: thumbPath, width: w, height: h, text: '', duration: 0
    };
  }

  /**
   * 给老图片补一张缩略图（升级前发的图没有 thumbPath，气泡一直按主图解码）。
   *
   * 只读主图、重编码成 240 长边，不改主图本身；失败直接抛给调用方跳过 ——
   * 主图可能早被清理，这不是错误，是「这一张补不了」。
   */
  static async rebuildThumb(a: Attachment): Promise<string> {
    const raw: ArrayBuffer = await AttachService.readAll(a.path);
    const task: taskpool.Task = new taskpool.Task(makeThumb, raw, MAX_THUMB_EDGE, THUMB_QUALITY);
    const thumb: ArrayBuffer = await taskpool.execute(task) as ArrayBuffer;
    return await AttachService.writeFile(AttachService.fileName('thumb', '.jpg'), thumb);
  }

  /** 文本文件：读前 200KB，UTF-8 解码。超限只截断并标注，不报错 */
  private static async addTextFile(uri: string): Promise<Attachment> {
    const total: number = await AttachService.sizeOf(uri);
    if (total > MAX_ATTACH_BYTES) {
      throw AttachService.tooBig(total);
    }
    const raw: ArrayBuffer = await AttachService.readAll(uri);
    const limit: number = Math.min(raw.byteLength, MAX_TEXT_BYTES);
    const bytes: Uint8Array = new Uint8Array(raw, 0, limit);
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    let text: string = decoder.decodeToString(bytes);
    if (raw.byteLength > MAX_TEXT_BYTES) {
      text += '\n…（文件超过 200KB，已截断后面部分）';
    }
    // 原文件也复制一份进沙箱：气泡上点「原件」还能打开看
    const ext: string = AttachService.extOf(uri);
    const dest: string = await AttachService.writeFile(AttachService.fileName('file', ext.length > 0 ? ext : '.txt'),
      raw.byteLength > MAX_TEXT_BYTES ? raw.slice(0, MAX_TEXT_BYTES) : raw);
    return {
      kind: 'file', name: AttachService.baseName(uri), mime: AttachService.mimeOf(ext),
      size: raw.byteLength, path: dest, width: 0, height: 0, text: text, duration: 0
    };
  }

  /**
   * PDF：先复制到沙箱（PDFKit 要求普通路径，不接受 picker 的 URI），再逐页抽文本。
   * 抽不到文字（扫描件）时返回空 text，UI 会提示「这是图片版 PDF，需要多模态模型」。
   */
  private static async addPdf(uri: string): Promise<Attachment> {
    const total: number = await AttachService.sizeOf(uri);
    if (total > MAX_ATTACH_BYTES) {
      throw AttachService.tooBig(total);
    }
    const raw: ArrayBuffer = await AttachService.readAll(uri);
    const dest: string = await AttachService.writeFile(AttachService.fileName('pdf', '.pdf'), raw);
    let text: string = '';
    let pages: number = 0;
    const doc: pdfService.PdfDocument = new pdfService.PdfDocument();
    try {
      const loaded: pdfService.ParseResult = await doc.loadDocument(dest);
      if (loaded === pdfService.ParseResult.PARSE_SUCCESS) {
        pages = doc.getPageCount();
        const take: number = Math.min(pages, PDF_MAX_PAGES);
        for (let i: number = 0; i < take; i++) {
          if (text.length >= PDF_MAX_CHARS) {
            break;
          }
          const page: pdfService.PdfPage = doc.getPage(i);
          const piece: string = page.getTextContent() ?? '';
          if (piece.length > 0) {
            text += piece + '\n';
          }
        }
      }
    } catch (e) {
      Logger.warn(TAG, 'PDF 解析失败：' + (e as Error).message);
    } finally {
      try {
        doc.releaseDocument();
      } catch (e) {
        // 未成功加载时释放会抛错，忽略
      }
    }
    if (text.length > PDF_MAX_CHARS) {
      text = text.substring(0, PDF_MAX_CHARS) + '\n…（PDF 较长，已截断）';
    }
    if (text.trim().length === 0) {
      Logger.info(TAG, 'PDF 无可提取文本（可能是扫描件），共 ' + pages + ' 页');
    }
    return {
      kind: 'file', name: AttachService.baseName(uri), mime: 'application/pdf',
      size: raw.byteLength, path: dest, width: 0, height: 0, text: text, duration: pages
    };
  }

  private static baseName(uri: string): string {
    const clean: string = uri.split('?')[0];
    const slash: number = clean.lastIndexOf('/');
    const name: string = slash >= 0 ? clean.substring(slash + 1) : clean;
    return name.length > 0 ? name : '附件';
  }

  private static mimeOf(ext: string): string {
    if (ext === '.json') {
      return 'application/json';
    }
    if (ext === '.csv') {
      return 'text/csv';
    }
    return 'text/plain';
  }

  /** 相册选图：photoAccessHelper 的选择器不需要相册权限 */
  static async pickImages(context: common.UIAbilityContext, max: number = MAX_IMAGES): Promise<AttachPickResult> {
    const items: Attachment[] = [];
    let uris: string[] = [];
    try {
      const p: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const opt: photoAccessHelper.PhotoSelectOptions = {
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
        maxSelectNumber: max
      };
      const res: photoAccessHelper.PhotoSelectResult = await p.select(opt);
      uris = res ? res.photoUris : [];
    } catch (e) {
      return { items: items, error: '没有拿到图片：' + (e as Error).message };
    }
    if (uris.length === 0) {
      return { items: items, error: '' };
    }
    return await AttachService.processImages(uris);
  }

  /** 拍照：cameraPicker 拉起系统相机，同样不需要 CAMERA 权限 */
  static async takePhoto(context: common.UIAbilityContext): Promise<AttachPickResult> {
    const items: Attachment[] = [];
    let uri: string = '';
    try {
      const profile: cameraPicker.PickerProfile = {
        cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK
      };
      const res: cameraPicker.PickerResult = await cameraPicker.pick(
        context, [cameraPicker.PickerMediaType.PHOTO], profile);
      uri = res ? res.resultUri : '';
    } catch (e) {
      return { items: items, error: '相机没有打开：' + (e as Error).message };
    }
    if (uri.length === 0) {
      return { items: items, error: '' };
    }
    return await AttachService.processImages([uri]);
  }

  /** 批量压缩：分两路并发。一次 9 张同时解码，低端机会被系统直接杀掉 */
  private static async processImages(uris: string[]): Promise<AttachPickResult> {
    const items: Attachment[] = [];
    let error: string = '';
    for (let i: number = 0; i < uris.length; i += 2) {
      const batch: string[] = uris.slice(i, i + 2);
      const settled: Promise<Attachment | undefined>[] = batch.map(
        (u: string): Promise<Attachment | undefined> =>
          AttachService.addImage(u).catch((e: Error): Attachment | undefined => {
            Logger.warn(TAG, '图片处理失败：' + e.message);
            if (error.length === 0) {
              error = e.message;
            }
            return undefined;
          }));
      const done: (Attachment | undefined)[] = await Promise.all(settled);
      for (const d of done) {
        if (d !== undefined) {
          items.push(d);
        }
      }
    }
    return { items: items, error: items.length === 0 ? (error.length > 0 ? error : '图片处理失败') : '' };
  }

  /** 选文件：只接文本类与 PDF，其余给出明确提示而不是静默丢弃 */
  static async pickFiles(context: common.UIAbilityContext): Promise<AttachPickResult> {
    const items: Attachment[] = [];
    let uris: string[] = [];
    try {
      const dp: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const opt: picker.DocumentSelectOptions = {
        maxSelectNumber: MAX_FILES,
        fileSuffixFilters: ['.txt', '.md', '.markdown', '.json', '.csv', '.log', '.xml', '.yaml', '.yml',
          '.ini', '.js', '.ts', '.ets', '.py', '.java', '.kt', '.c', '.h', '.cpp', '.go', '.rs',
          '.html', '.css', '.sql', '.sh', '.properties', '.srt', '.vtt', '.pdf']
      };
      uris = await dp.select(opt);
    } catch (e) {
      return { items: items, error: '没有拿到文件：' + (e as Error).message };
    }
    if (uris.length === 0) {
      return { items: items, error: '' };
    }
    let error: string = '';
    for (const uri of uris) {
      try {
        const ext: string = AttachService.extOf(uri);
        if (ext === '.pdf') {
          items.push(await AttachService.addPdf(uri));
        } else if (TEXT_EXT.indexOf(ext) >= 0) {
          items.push(await AttachService.addTextFile(uri));
        } else {
          error = '暂不支持 ' + (ext.length > 0 ? ext : '这种') + ' 格式，目前可发文本类文件和 PDF';
        }
      } catch (e) {
        // 多选时可能只有一个超限：失败原因必须带回去，否则用户不知道少的是哪一个
        const msg: string = '文件读取失败：' + (e as Error).message;
        error = error.length > 0 ? error + '；' + msg : msg;
      }
    }
    return { items: items, error: error };
  }

  /** 图片转 base64 data URL（请求体用）。只在该轮真的发出去时调用一次 */
  static async toDataUrl(att: Attachment): Promise<string> {
    const raw: ArrayBuffer = await AttachService.readAll(att.path);
    const helper: util.Base64Helper = new util.Base64Helper();
    const b64: string = helper.encodeToStringSync(new Uint8Array(raw));
    return 'data:' + att.mime + ';base64,' + b64;
  }

  /** 扩展名标签：report.pdf → PDF，过长截成 4 位免得把文件卡撑变形 */
  static extensionLabel(name: string): string {
    const dot: number = name.lastIndexOf('.');
    if (dot < 0 || dot === name.length - 1) {
      return 'FILE';
    }
    const ext: string = name.substring(dot + 1).toUpperCase();
    return ext.length > 4 ? ext.substring(0, 4) : ext;
  }

  /** 人类可读体积 */
  static sizeLabel(bytes: number): string {
    if (bytes <= 0) {
      return '';
    }
    if (bytes < 1024) {
      return String(bytes) + ' B';
    }
    if (bytes < 1024 * 1024) {
      return String(Math.round(bytes / 1024)) + ' KB';
    }
    return (bytes / (1024 * 1024)).toFixed(1) + ' MB';
  }

  /** 删除单个附件文件（消息被删时级联调用） */
  static async removeFile(path: string): Promise<void> {
    if (path.length === 0) {
      return;
    }
    try {
      await fs.unlink(path);
    } catch (e) {
      Logger.warn(TAG, '删除附件失败：' + (e as Error).message);
    }
  }

  /** 删掉一个附件的全部文件：主图 + 缩略图。少删一张，沙箱里就永远留一份垃圾 */
  static async removeAttachment(a: Attachment): Promise<void> {
    await AttachService.removeFile(a.path);
    const thumb: string = a.thumbPath !== undefined ? a.thumbPath : '';
    if (thumb.length > 0) {
      await AttachService.removeFile(thumb);
    }
  }

  /** 清空整个附件目录（清空对话时用） */
  static async clearAll(): Promise<void> {
    try {
      const names: string[] = await fs.listFile(AttachService.dir());
      for (const n of names) {
        await AttachService.removeFile(AttachService.dir() + '/' + n);
      }
    } catch (e) {
      Logger.info(TAG, '附件目录为空或不存在');
    }
  }
}
