import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { AppContext } from '../common/AppContext';
import { BackupSnapshot } from '../model/MemoryModel';
import { MemoryService } from './MemoryService';
import { Logger } from '../common/Logger';

const TAG: string = 'LocalBackupService';
/** 备份目录（应用私有 files 目录下），卸载应用会一起删除 */
const DIR_NAME: string = 'backups';
const PREFIX: string = 'memoai-';
const AUTO_TAG: string = 'auto-';
const SUFFIX: string = '.json';
/** 只保留最近 N 份，避免沙箱无限增长 */
const KEEP_MAX: number = 10;
/** 小于这个字节数的一定不是有效快照（空文件 / 写了一半的残留） */
const MIN_VALID_SIZE: number = 20;

/** 一份本地备份的展示信息 */
export interface LocalBackupItem {
  name: string;
  size: number;
  at: number;
  /** 覆盖式恢复前自动留的回滚点，不是用户手动建的 */
  auto: boolean;
}

/** 备份完成后的回执 */
export interface LocalBackupResult {
  name: string;
  size: number;
  memories: number;
  notes: number;
  chats: number;
}

/** 恢复前的预览：确认弹窗里给用户看清"这一份里到底有什么" */
export interface LocalBackupInfo {
  memories: number;
  notes: number;
  chats: number;
  at: number;
}

/** 从用户选中的外部文件读到的预览：多带一个 uri，确认后按它恢复 */
export interface ExternalBackupInfo {
  uri: string;
  fileName: string;
  memories: number;
  notes: number;
  chats: number;
  at: number;
}

/**
 * 本机备份：把整库快照写成应用私有目录下的 JSON 文件。
 *
 * 与 WebDAV 共用同一个 BackupSnapshot 格式和同一个 importSnapshot 恢复路径 ——
 * 两条路只有"存到哪"不同，恢复逻辑不能有两份，否则迟早出现"云端能恢复、本地恢复错位"。
 *
 * 定位：不需要网络的快速回滚点（误删记忆、改坏数据之前先点一下）。
 * 它不是"换机迁移"方案 —— 私有目录用户拿不到，换机请用 WebDAV。
 */
export class LocalBackupService {
  private memoryService: MemoryService = new MemoryService();

  private static dir(): string {
    return AppContext.get().filesDir + '/' + DIR_NAME;
  }

  private static async ensureDir(): Promise<void> {
    try {
      await fs.mkdir(LocalBackupService.dir(), true);
    } catch (e) {
      // 目录已存在：fs.mkdir 对已存在目录会抛错，忽略即可
    }
  }

  /** 文件名时间戳：20261204-003012（本地时区，用户一眼能对上时间） */
  private static stamp(d: Date): string {
    const p = (n: number): string => (n < 10 ? '0' + n : String(n));
    return d.getFullYear().toString() + p(d.getMonth() + 1) + p(d.getDate()) + '-' +
      p(d.getHours()) + p(d.getMinutes()) + p(d.getSeconds());
  }

  /**
   * 文件名只允许这个形态：memoai-[auto-]YYYYMMDD-HHmmss[-n].json
   * 恢复 / 删除 / 读取都要先过一遍 —— 文件名会被拼进路径，不能让调用方传任意字符串。
   */
  private static safeName(name: string): boolean {
    return /^memoai-(auto-)?[0-9]{8}-[0-9]{6}(-[0-9]+)?\.json$/.test(name);
  }

  /** 同一秒内连点两次「立即备份」时自动加 -2 / -3，不能互相覆盖 */
  private static async uniqueName(base: string): Promise<string> {
    let candidate: string = base;
    let seq: number = 2;
    while (await fs.access(LocalBackupService.dir() + '/' + candidate)) {
      candidate = base.substring(0, base.length - SUFFIX.length) + '-' + seq + SUFFIX;
      seq++;
      if (seq > 99) {
        break;
      }
    }
    return candidate;
  }

  /** 读文件全文，失败统一抛成人话 */
  private static async readRaw(name: string): Promise<string> {
    if (!LocalBackupService.safeName(name)) {
      throw new Error('备份文件名不合法');
    }
    try {
      return await fs.readText(LocalBackupService.dir() + '/' + name);
    } catch (e) {
      throw new Error('读取备份文件失败：' + (e as Error).message);
    }
  }

  /**
   * 立即备份一份。
   * @param auto true = 覆盖式恢复前自动留的回滚点，列表里会标出来
   */
  async create(auto: boolean = false): Promise<LocalBackupResult> {
    await LocalBackupService.ensureDir();
    const snapshot: BackupSnapshot = await this.memoryService.exportSnapshot();
    const base: string = PREFIX + (auto ? AUTO_TAG : '') + LocalBackupService.stamp(new Date()) + SUFFIX;
    const name: string = await LocalBackupService.uniqueName(base);
    const path: string = LocalBackupService.dir() + '/' + name;
    const content: string = JSON.stringify(snapshot);

    // 先写 .tmp 再改名：写到一半被杀 / 空间不足时，坏文件不会出现在备份列表里，
    // 也不会被 trim 当成"最旧的一份"把好的挤掉。
    const tmpPath: string = path + '.tmp';
    const file = await fs.open(tmpPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      await fs.write(file.fd, content);
      await fs.fsync(file.fd);
    } finally {
      await fs.close(file);
    }
    try {
      await fs.rename(tmpPath, path);
    } catch (e) {
      // rename 失败就退回直接写目标路径，至少别让这次备份丢在临时文件里
      const fallback = await fs.open(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        await fs.write(fallback.fd, content);
      } finally {
        await fs.close(fallback);
      }
      try {
        await fs.unlink(tmpPath);
      } catch (ignore) {
        // 临时文件清不掉不影响本次备份结果
      }
    }

    Logger.info(TAG, '本地备份已写入：' + name + '（' + content.length + ' 字节）');
    await this.trim();
    const result: LocalBackupResult = {
      name: name,
      size: content.length,
      memories: snapshot.memories.length,
      notes: snapshot.notes.length,
      chats: snapshot.chatMessages.length
    };
    return result;
  }

  /** 列出全部本地备份（按时间倒序），跳过空文件与写坏的残留 */
  async list(): Promise<LocalBackupItem[]> {
    await LocalBackupService.ensureDir();
    const names: string[] = await fs.listFile(LocalBackupService.dir());
    const out: LocalBackupItem[] = [];
    for (const name of names) {
      if (!LocalBackupService.safeName(name)) {
        continue;
      }
      try {
        const st = await fs.stat(LocalBackupService.dir() + '/' + name);
        if (st.size < MIN_VALID_SIZE) {
          continue;
        }
        out.push({
          name: name,
          size: st.size,
          at: st.mtime * 1000,
          auto: name.indexOf(PREFIX + AUTO_TAG) === 0
        });
      } catch (e) {
        // 单个文件读不到就跳过，不影响整个列表
      }
    }
    out.sort((a: LocalBackupItem, b: LocalBackupItem): number => b.at - a.at);
    return out;
  }

  /** 只读预览一份备份的内容条数（恢复确认弹窗用，不改任何数据） */
  async inspect(name: string): Promise<LocalBackupInfo> {
    const snapshot: BackupSnapshot = LocalBackupService.parse(await LocalBackupService.readRaw(name));
    const info: LocalBackupInfo = {
      memories: snapshot.memories.length,
      notes: snapshot.notes.length,
      chats: snapshot.chatMessages.length,
      at: snapshot.exportedAt
    };
    return info;
  }

  /** 从某份本地备份恢复（覆盖本机，调用方负责二次确认） */
  async restore(name: string): Promise<number[]> {
    const snapshot: BackupSnapshot = LocalBackupService.parse(await LocalBackupService.readRaw(name));
    return await this.memoryService.importSnapshot(snapshot);
  }

  /** 删除一份本地备份 */
  async remove(name: string): Promise<void> {
    if (!LocalBackupService.safeName(name)) {
      throw new Error('备份文件名不合法');
    }
    await fs.unlink(LocalBackupService.dir() + '/' + name);
    Logger.info(TAG, '已删除本地备份：' + name);
  }

  /** 只保留最近 KEEP_MAX 份，多出来的按时间从旧到新删掉 */
  private async trim(): Promise<void> {
    const items: LocalBackupItem[] = await this.list();
    for (let i: number = KEEP_MAX; i < items.length; i++) {
      try {
        await fs.unlink(LocalBackupService.dir() + '/' + items[i].name);
      } catch (e) {
        // 删不掉就留到下次
      }
    }
  }

  // ---------------------------------------------------------------- 导出 / 导入文件
  //
  // 私有目录里的备份用户拿不到、卸载即删，只能当"快速回滚点"。要真正能带出应用，
  // 必须走系统文件选择器（DocumentViewPicker）：导出时用户自己选目录（默认下载），
  // 导入时用户自己选文件。两条路仍然复用同一份快照格式与同一个 importSnapshot。

  /** 导出用的文件名：MemoAI-20261204-124530.json（进到文件管理器里一眼能认出来） */
  private static externalName(): string {
    return 'MemoAI-' + LocalBackupService.stamp(new Date()) + SUFFIX;
  }

  /** picker 需要 UIAbilityContext，这里跟字体导入用同一套拿法 */
  private static pickerInstance(): picker.DocumentViewPicker {
    const ctx: common.Context = AppContext.get();
    return new picker.DocumentViewPicker(ctx as common.UIAbilityContext);
  }

  /** 从 uri 里取文件名（尾部最后一段），取不到就给个兜底名 */
  private static fileNameOf(uri: string): string {
    const cut: number = uri.lastIndexOf('/');
    const name: string = cut >= 0 ? uri.substring(cut + 1) : uri;
    return name.length > 0 ? decodeURIComponent(name) : '备份文件';
  }

  /** 解析快照文本，格式不对一律抛人话 */
  private static parse(raw: string): BackupSnapshot {
    let snapshot: BackupSnapshot | undefined = undefined;
    try {
      snapshot = JSON.parse(raw) as BackupSnapshot;
    } catch (e) {
      throw new Error('文件不是有效的备份（无法解析 JSON）');
    }
    if (!snapshot) {
      throw new Error('备份文件为空');
    }
    if (!Array.isArray(snapshot.memories) || !Array.isArray(snapshot.notes) || !Array.isArray(snapshot.chatMessages)) {
      throw new Error('备份内容不完整，可能文件已损坏或不是 MemoAI 的备份');
    }
    return snapshot;
  }

  /** 读任意 uri 的全文（picker 返回的是 uri，不能当普通路径用） */
  private static async readUri(uri: string): Promise<string> {
    let file: fs.File | undefined = undefined;
    try {
      file = await fs.open(uri, fs.OpenMode.READ_ONLY);
      const stat: fs.Stat = await fs.stat(file.fd);
      if (stat.size <= 0) {
        throw new Error('文件是空的');
      }
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
      const read: number = await fs.read(file.fd, buffer);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
      return decoder.decodeToString(new Uint8Array(buffer.slice(0, read)));
    } catch (e) {
      throw new Error('读取文件失败：' + (e as Error).message);
    } finally {
      if (file !== undefined) {
        try {
          await fs.close(file);
        } catch (ignore) {
          // 关闭失败不影响已读到内容
        }
      }
    }
  }

  /**
   * 导出当前整库快照到用户选择的目录（默认下载目录）。
   * 与「立即备份」的区别：这里直接打包当前数据写成用户可见的文件，不占私有目录配额。
   * @returns 保存后的 uri；用户取消选择时返回空串
   */
  async exportToFile(): Promise<string> {
    const snapshot: BackupSnapshot = await this.memoryService.exportSnapshot();
    const content: string = JSON.stringify(snapshot);
    const options: picker.DocumentSaveOptions = {
      newFileNames: [LocalBackupService.externalName()]
    };
    const uris: string[] = await LocalBackupService.pickerInstance().save(options);
    if (uris.length === 0) {
      return '';
    }
    const uri: string = uris[0];
    let file: fs.File | undefined = undefined;
    try {
      file = await fs.open(uri, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      await fs.write(file.fd, content);
      await fs.fsync(file.fd);
    } catch (e) {
      throw new Error('写入文件失败：' + (e as Error).message);
    } finally {
      if (file !== undefined) {
        try {
          await fs.close(file);
        } catch (ignore) {
          // 同上
        }
      }
    }
    Logger.info(TAG, '已导出备份文件：' + LocalBackupService.fileNameOf(uri) + '（' + content.length + ' 字节）');
    return uri;
  }

  /**
   * 让用户选一个外部备份文件并只读解析（不覆盖任何数据）。
   * @returns 预览信息；用户取消返回 undefined
   */
  async pickFile(): Promise<ExternalBackupInfo | undefined> {
    const options: picker.DocumentSelectOptions = {
      maxSelectNumber: 1,
      fileSuffixFilters: ['.json']
    };
    const uris: string[] = await LocalBackupService.pickerInstance().select(options);
    if (uris.length === 0) {
      return undefined;
    }
    const snapshot: BackupSnapshot = LocalBackupService.parse(await LocalBackupService.readUri(uris[0]));
    const info: ExternalBackupInfo = {
      uri: uris[0],
      fileName: LocalBackupService.fileNameOf(uris[0]),
      memories: snapshot.memories.length,
      notes: snapshot.notes.length,
      chats: snapshot.chatMessages.length,
      at: snapshot.exportedAt
    };
    return info;
  }

  /**
   * 从用户选中的文件恢复（覆盖本机，调用方负责二次确认与回滚点）。
   * 重新读一次文件而不是缓存内容：文件可能在这期间被改过或被移走，此时应当明确失败。
   */
  async restoreFromFile(uri: string): Promise<number[]> {
    const snapshot: BackupSnapshot = LocalBackupService.parse(await LocalBackupService.readUri(uri));
    return await this.memoryService.importSnapshot(snapshot);
  }

  /** 文件大小的人类可读形式 */
  static formatSize(size: number): string {
    if (size < 1024) {
      return size + ' B';
    }
    if (size < 1024 * 1024) {
      return (size / 1024).toFixed(0) + ' KB';
    }
    return (size / 1024 / 1024).toFixed(1) + ' MB';
  }

  /** 时间的人类可读形式：今天 00:30 / 12月3日 22:11 */
  static formatTime(at: number): string {
    const d: Date = new Date(at);
    const now: Date = new Date();
    const p = (n: number): string => (n < 10 ? '0' + n : String(n));
    const hm: string = p(d.getHours()) + ':' + p(d.getMinutes());
    if (d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth() && d.getDate() === now.getDate()) {
      return '今天 ' + hm;
    }
    return (d.getMonth() + 1) + '月' + d.getDate() + '日 ' + hm;
  }
}
