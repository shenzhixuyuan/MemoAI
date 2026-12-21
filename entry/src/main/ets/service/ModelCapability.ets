/**
 * 模型能力判断（按模型名猜，宁可保守）。
 *
 * 为什么需要这个：
 *  - OpenAI 的 o1 / o3 / o4 系列在 Chat Completions 里**只接受默认温度**，传 0.7 直接 400；
 *  - DeepSeek 的思考型模型（deepseek-reasoner、v4 系列、flash）会**静默忽略** temperature，
 *    不报错但完全不生效 —— 用户以为滑块坏了；
 *  - 其余普通对话模型（deepseek-chat / gpt-4o / qwen-plus …）正常支持 0~2 的 temperature。
 *
 * 处置：统一在发请求前判断，不支持就**整个字段不发**（不是发默认值）。
 * 少发一个字段谁都不会报错，发错一个字段是 400。
 */
export class ModelCapability {
  /** 取最后一个 '/' 之后的模型名，兼容 'deepseek/deepseek-chat' 这类网关写法 */
  private static baseName(model: string): string {
    const m: string = model.trim().toLowerCase();
    const slash: number = m.lastIndexOf('/');
    return slash >= 0 ? m.substring(slash + 1) : m;
  }

  /** OpenAI 推理系列：o1 / o1-mini / o3 / o3-mini / o4-mini …，传非默认温度会 400 */
  static isOpenAiReasoning(model: string): boolean {
    const name: string = ModelCapability.baseName(model);
    if (name.length < 2 || name.charAt(0) !== 'o') {
      return false;
    }
    const digit: string = name.charAt(1);
    if (digit < '1' || digit > '9') {
      return false;
    }
    const next: string = name.length > 2 ? name.charAt(2) : '';
    return next === '' || next === '-' || next === '.' || next === '_';
  }

  /** 思考型：默认开着思维链、因此温度被服务端忽略（不报错，但无效） */
  static isThinkingModel(model: string): boolean {
    const name: string = ModelCapability.baseName(model);
    if (name.indexOf('reasoner') >= 0 || name.indexOf('thinking') >= 0 || name.indexOf('qwq') >= 0) {
      return true;
    }
    if (name.endsWith('-r1') || name === 'r1') {
      return true;
    }
    // DeepSeek V4 系列思考模式默认开启（官方：思考模式下 temperature 不生效）
    if (name.startsWith('deepseek-v4') || name.startsWith('deepseek-flash')) {
      return true;
    }
    return false;
  }

  /** 这个模型的 temperature 到底会不会生效 */
  static supportsTemperature(model: string): boolean {
    return !ModelCapability.isOpenAiReasoning(model) && !ModelCapability.isThinkingModel(model);
  }

  /**
   * 已知「只能吃纯文本」的模型族。优先于视觉白名单判断：
   * DeepSeek 全系（截至 2026 的 API）都不接受 image_url，
   * 中转站常把模型名改成 deepseek-chat 转给别的后端，这种就没法猜，交给人工覆盖。
   */
  private static readonly TEXT_ONLY_PREFIX: string[] = [
    'deepseek', 'deep-seek', 'o1-mini', 'o1-preview', 'o3-mini',
    'codellama', 'llama-2', 'llama-3-8b', 'mistral-7b', 'qwen-turbo', 'qwen-plus',
    'ernie-3.5', 'ernie-speed', 'glm-4-9b', 'glm-4-flash', 'spark'
  ];

  /** 已知支持图片输入的模型族（前缀匹配） */
  private static readonly VISION_PREFIX: string[] = [
    'gpt-4o', 'gpt-4.1', 'gpt-4-turbo', 'gpt-4-vision', 'gpt-4.5', 'gpt-5', 'chatgpt-4o',
    'o1', 'o3', 'o4',
    'claude-3', 'claude-4', 'claude-sonnet', 'claude-opus', 'claude-haiku',
    'qwen-vl', 'qwen2-vl', 'qwen2.5-vl', 'qwen3-vl', 'qvq',
    'glm-4v', 'glm-4.1v', 'glm-4.5v',
    'gemini',
    'llava', 'internvl', 'pixtral', 'moondream', 'minicpm-v',
    'step-1v', 'step-1o',
    'yi-vl', 'yi-vision',
    'doubao-vision', 'doubao-1.5-vision', 'doubao-seed',
    'kimi-vl', 'kimi-latest-vision',
    'grok-2-vision', 'grok-3-vision', 'grok-4',
    'ernie-4.5-vl', 'ernie-4.0-turbo-vl'
  ];

  /** 已知支持音频输入的模型族 */
  private static readonly AUDIO_PREFIX: string[] = [
    'gpt-4o-audio', 'gpt-4o-mini-audio', 'gpt-4o-realtime',
    'qwen-audio', 'qwen2-audio',
    'glm-4-voice', 'step-audio', 'gemini-2.0-flash'
  ];

  private static startsWithAny(name: string, prefixes: string[]): boolean {
    for (const p of prefixes) {
      if (name.indexOf(p) === 0) {
        return true;
      }
    }
    return false;
  }

  /**
   * 这个模型能不能看图（OpenAI 的 image_url 内容块）。
   *
   * 医学式保守：命中纯文本黑名单直接 false（DeepSeek 全系在这里），
   * 命中视觉白名单才 true，其余一律 false —— 猜错成「支持」会让用户发出去就 400，
   * 猜错成「不支持」只是少一个入口，用户可以在服务商设置里手动打开。
   */
  static supportsVision(model: string): boolean {
    const name: string = ModelCapability.baseName(model);
    if (name.length === 0) {
      return false;
    }
    /**
     * deepseek-chat 实测可用（2026-12-05 真机：发一张人像，回复准确描述了
     * 头发、白衬衫、红色窗框、玻璃窗外水景与逆光，不是编的）。
     * 所以它必须排在下面的纯文本黑名单之前 —— 黑名单是按「DeepSeek 全系不支持视觉」
     * 这条旧认知写的，实测推翻了它。deepseek-reasoner / v4 没验过，仍按保守处理。
     */
    if (name.indexOf('deepseek-chat') === 0) {
      return true;
    }
    if (ModelCapability.startsWithAny(name, ModelCapability.TEXT_ONLY_PREFIX)) {
      return false;
    }
    if (name.indexOf('mini') >= 0 && name.indexOf('o1') === 0) {
      return false; // o1-mini 没有视觉
    }
    return ModelCapability.startsWithAny(name, ModelCapability.VISION_PREFIX);
  }

  /** 这个模型能不能听音频（OpenAI 的 input_audio 内容块） */
  static supportsAudio(model: string): boolean {
    const name: string = ModelCapability.baseName(model);
    if (name.length === 0) {
      return false;
    }
    if (ModelCapability.startsWithAny(name, ModelCapability.TEXT_ONLY_PREFIX)) {
      return false;
    }
    return ModelCapability.startsWithAny(name, ModelCapability.AUDIO_PREFIX);
  }

  /**
   * 给 + 菜单用的一句话说明。返回空串表示「不支持」且不需要额外解释。
   * 文案要短，它会被塞进 2 行以内的 toast / 置灰提示。
   */
  static visionBlockReason(model: string): string {
    const name: string = model.trim().length > 0 ? model.trim() : '当前模型';
    if (ModelCapability.supportsVision(model)) {
      return '';
    }
    return name + ' 只接受文字，看不了图片。可到「我的 → 服务商管理」开启图片支持，或换一个多模态模型。';
  }

  /**
   * 这个模型认不认 reasoning_effort（推理强度）。
   * 只有「思考型 / 推理型」才有意义：
   *  - DeepSeek 思考模式（deepseek-flash / v4 / reasoner）：OpenAI 格式支持 reasoning_effort = low|high|max；
   *  - OpenAI o 系列：支持 low|medium|high；但 o1-mini / o1-preview 不支持，直接排除。
   * 普通对话模型（deepseek-chat、gpt-4o…）不发这个字段，免得被严格的网关判 400。
   */
  static supportsReasoningEffort(model: string): boolean {
    const name: string = ModelCapability.baseName(model);
    if (name.indexOf('mini') >= 0 || name.indexOf('preview') >= 0) {
      return false;
    }
    return ModelCapability.isOpenAiReasoning(model) || ModelCapability.isThinkingModel(model);
  }

  /**
   * 给界面用的一句话状态：
   *  - 支持温度 → 说明温度真的会发出去；
   *  - 思考型 → 说明温度被忽略，同一档位改去控制 reasoning_effort（旋钮照样有用）；
   *  - OpenAI 推理（不支持 reasoning_effort 的那些）→ 说明参数不发，档位无效。
   */
  static temperatureNote(model: string): string {
    const name: string = model.trim().length > 0 ? model.trim() : '当前模型';
    if (ModelCapability.supportsTemperature(model)) {
      return name + '：温度会随每次对话请求发出，改完下一句就生效。';
    }
    if (ModelCapability.supportsReasoningEffort(model)) {
      return name + ' 是思考型模型，不读温度；这四档已改去控制推理强度（reasoning_effort），' +
        '档位越高想得越久、也越费 token。';
    }
    return name + ' 不接受温度也不支持推理强度，这个档位对它无效（已自动不发这两个参数）。';
  }
}
