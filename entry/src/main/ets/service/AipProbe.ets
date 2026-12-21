import { intelligence, preferences } from '@kit.ArkData';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppContext } from '../common/AppContext';

const TAG: string = 'AipProbe';
const STORE_NAME: string = 'memorymate_probe';
/** 一次性的标记：跑过就不再跑，避免每次冷启都加载模型 */
const FLAG: string = 'aip_probe_v2';
const RESULT_FILE: string = '/aip_probe.txt';

/** 一组语义对照：前两组应该高、中间应该低、第三组故意是「语义近但事实冲突」 */
interface ProbePair {
  a: string;
  b: string;
  note: string;
}

/** 加载参数的一组组合：31300000 时只能靠换参数试出哪一种可用 */
interface LoadVariant {
  label: string;
  npu: boolean;
  /** 空串表示不传 cachePath */
  cachePath: string;
}

/**
 * P0 探针：只验证，不改变任何记忆行为。
 *
 * 要回答四个问题：
 *   1. 这台手机（API 26）上 AIP 到底能不能用，还是返回 801；
 *   2. 模型加载要多久，能不能接受放在后台；
 *   3. 单条 / 批量向量化多快，决定老数据补向量要跑几分钟；
 *   4. 向量的语义区分度够不够，「杭州 vs 上海」这种同槽位冲突能不能靠规则兜住。
 *
 * 结果同时写 hilog（TAG=AipProbe）和 filesDir/aip_probe.txt，
 * 后者是为了 hdc 取回完整文本 —— hilog 单条有长度上限，长结果会被截断。
 */
export class AipProbe {

  /** 在 EntryAbility.onCreate 里调用；不阻塞启动 */
  static runOnce(): void {
    AipProbe.shouldRun().then((go: boolean): void => {
      if (!go) {
        return;
      }
      // 等首屏渲染完再加载模型：P0 不能影响正常启动体验
      setTimeout((): void => {
        AipProbe.run().catch((e: Error): void => {
          hilog.error(0x0000, TAG, 'probe crashed: %{public}s', e.message);
        });
      }, 6000);
    }).catch((e: Error): void => {
      hilog.error(0x0000, TAG, 'probe flag failed: %{public}s', e.message);
    });
  }

  private static async shouldRun(): Promise<boolean> {
    const s: preferences.Preferences = await preferences.getPreferences(AppContext.get(), STORE_NAME);
    if (await s.get(FLAG, false) as boolean) {
      return false;
    }
    await s.put(FLAG, true);
    await s.flush();
    return true;
  }

  private static async run(): Promise<void> {
    const lines: string[] = ['AIP probe @ ' + new Date().toISOString()];
    const ctx = AppContext.get();
    // 第一轮实测 cachePath=filesDir + CPU 直接 31300000。这里把所有合理组合试一遍：
    // 文档只说 NPU 才需要 cachePath，CPU 模式多传一个路径可能正是它内部判错的原因。
    const variants: LoadVariant[] = [
      { label: 'cpu/noCache', npu: false, cachePath: '' },
      { label: 'cpu/cacheDir', npu: false, cachePath: ctx.cacheDir },
      { label: 'cpu/filesDir', npu: false, cachePath: ctx.filesDir },
      { label: 'npu/cacheDir', npu: true, cachePath: ctx.cacheDir }
    ];

    let model: intelligence.TextEmbedding | undefined = undefined;
    for (const v of variants) {
      model = await AipProbe.tryLoad(v, lines);
      if (model !== undefined) {
        break;
      }
    }
    if (model === undefined) {
      lines.push('[2] 所有参数组合都加载失败，AIP 在本机不可用');
      AipProbe.dump(lines);
      return;
    }

    // 单条向量化：首条含预热，后面几条才是稳定耗时
    const texts: string[] = [
      '我养了一只猫，叫团子',
      '我家有只橘猫叫团子',
      '今天天气不错',
      '我住在杭州',
      '我住在上海',
      '我对花生过敏',
      '我不能吃花生',
      'I prefer concise answers',
      '我喜欢简短的回答'
    ];
    const vecs: number[][] = [];
    for (const text of texts) {
      const ts: number = Date.now();
      try {
        const v: Array<number> = await model.getEmbedding(text);
        vecs.push(v);
        lines.push('[3] embed "' + text + '" dim=' + v.length + ' ' + (Date.now() - ts) + ' ms');
      } catch (e) {
        const err = e as BusinessError;
        vecs.push([]);
        lines.push('[3] embed FAIL "' + text + '" code=' + err.code + ' msg=' + err.message);
      }
    }

    // 批量接口：P1 给老数据补向量要靠它，单条调用 2000 次和批量差很多
    const tb: number = Date.now();
    try {
      const batch: Array<Array<number>> = await model.getEmbedding(texts);
      lines.push('[4] batch ' + batch.length + ' vectors ' + (Date.now() - tb) + ' ms');
    } catch (e) {
      const err = e as BusinessError;
      lines.push('[4] batch FAIL code=' + err.code + ' msg=' + err.message);
    }

    // 相似度对照（阈值判断 P1 的召回门槛该定在哪）
    const pairs: ProbePair[] = [
      { a: '我养了一只猫，叫团子', b: '我家有只橘猫叫团子', note: '同义改写 · 应高' },
      { a: '我养了一只猫，叫团子', b: '今天天气不错', note: '无关 · 应低' },
      { a: '我住在杭州', b: '我住在上海', note: '语义近但事实冲突 · 应中高' },
      { a: '我对花生过敏', b: '我不能吃花生', note: '同义改写 · 应高' },
      { a: 'I prefer concise answers', b: '我喜欢简短的回答', note: '跨语言 · 未知' }
    ];
    for (const p of pairs) {
      const ia: number = texts.indexOf(p.a);
      const ib: number = texts.indexOf(p.b);
      if (ia < 0 || ib < 0) {
        continue;
      }
      const sim: number = AipProbe.cos(vecs[ia], vecs[ib]);
      lines.push('[5] sim ' + sim.toFixed(4) + ' (' + p.note + ') ' + p.a + ' / ' + p.b);
    }

    // 512 字符上限：确认是报错、截断，还是静默处理
    let longText: string = '';
    while (longText.length < 620) {
      longText += '这是一段用来测试长度上限的文字。';
    }
    try {
      const lv: Array<number> = await model.getEmbedding(longText);
      lines.push('[6] long-text ' + longText.length + ' chars OK dim=' + lv.length);
    } catch (e) {
      const err = e as BusinessError;
      lines.push('[6] long-text ' + longText.length + ' chars FAIL code=' + err.code + ' msg=' + err.message);
    }

    const tr: number = Date.now();
    try {
      await model.releaseModel();
      lines.push('[7] releaseModel OK ' + (Date.now() - tr) + ' ms');
    } catch (e) {
      const err = e as BusinessError;
      lines.push('[7] releaseModel FAIL code=' + err.code + ' msg=' + err.message);
    }

    AipProbe.dump(lines);
  }

  /**
   * 试一组加载参数：getModel → loadModel，失败按 1s / 2s 退避重试两次。
   * 每次重试都重新取实例 —— 同一个实例 loadModel 失败后，内部状态未必能复用。
   */
  private static async tryLoad(v: LoadVariant,
    lines: string[]): Promise<intelligence.TextEmbedding | undefined> {
    for (let attempt: number = 1; attempt <= 3; attempt++) {
      const cfg: intelligence.ModelConfig = {
        version: intelligence.ModelVersion.BASIC_MODEL,
        isNpuAvailable: v.npu
      };
      if (v.cachePath.length > 0) {
        cfg.cachePath = v.cachePath;
      }
      let m: intelligence.TextEmbedding | undefined = undefined;
      const t0: number = Date.now();
      try {
        m = await intelligence.getTextEmbeddingModel(cfg);
        lines.push('[1] getModel OK (' + v.label + ') ' + (Date.now() - t0) + ' ms');
      } catch (e) {
        const err = e as BusinessError;
        lines.push('[1] getModel FAIL (' + v.label + ') code=' + err.code + ' msg=' + err.message);
        return undefined;
      }
      if (m === undefined) {
        lines.push('[1] getModel undefined (' + v.label + ')');
        return undefined;
      }
      const t1: number = Date.now();
      try {
        await m.loadModel();
        lines.push('[2] loadModel OK (' + v.label + ') attempt=' + attempt + ' ' + (Date.now() - t1) + ' ms');
        return m;
      } catch (e) {
        const err = e as BusinessError;
        lines.push('[2] loadModel FAIL (' + v.label + ') attempt=' + attempt +
          ' code=' + err.code + ' msg=' + err.message);
        try {
          await m.releaseModel();
        } catch (e2) {
          lines.push('[2] release after fail also failed');
        }
      }
      await AipProbe.sleep(attempt * 1000);
    }
    return undefined;
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout(resolve, ms);
    });
  }

  /** 余弦相似度；任一向量为空直接 0，避免 NaN 污染结果 */
  private static cos(a: Array<number>, b: Array<number>): number {
    if (a.length === 0 || b.length === 0 || a.length !== b.length) {
      return 0;
    }
    let dot: number = 0;
    let na: number = 0;
    let nb: number = 0;
    for (let i: number = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    if (na === 0 || nb === 0) {
      return 0;
    }
    return dot / (Math.sqrt(na) * Math.sqrt(nb));
  }

  /** 逐行打 hilog（单条太长会被系统截断），再整份写文件供 hdc 取回 */
  private static dump(lines: string[]): void {
    for (const line of lines) {
      hilog.info(0x0000, TAG, '%{public}s', line);
    }
    try {
      const path: string = AppContext.get().filesDir + RESULT_FILE;
      const file = fileIo.openSync(path,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, lines.join('\n'));
      fileIo.closeSync(file);
      hilog.info(0x0000, TAG, 'result written to %{public}s', path);
    } catch (e) {
      hilog.error(0x0000, TAG, 'write result failed: %{public}s', (e as Error).message);
    }
  }
}
