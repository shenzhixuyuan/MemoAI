# 排错与踩坑记录

按「构建 → 签名 → ArkTS 编译 → 静态体检 → 真机调试」的顺序排。遇到新问题请补到对应小节，别只留在聊天记录里。

## 一、构建环境

### `spawn java ENOENT` / 打包阶段突然失败

hvigor 调 java 时找不到可执行文件。**必须把 jbr 的 bin 放进 PATH**，只设 `DEVECO_SDK_HOME` 不够：

```powershell
$env:DEVECO_SDK_HOME='<你的DevEco SDK路径>'
$env:PATH='<你的DevEco jbr\bin路径>;' + $env:PATH
```

### `hvigor-config.json5` 的 `dependencies` 必须留空

DevEco 26 自带构建插件；在这里声明 npm 依赖会去公网拉包并 404，表现为「找不到 hvigor-ohos-plugin」。

### 版本号只在 `AppScope/app.json5` 改

`versionName` 与 `versionCode` 都在这一个文件。编码规则沿用「次版本放万位」：`1.0.0 → 1000000`，`1.01 → 1010000`。设置页「关于」的版本胶囊读的就是 `versionName`，不要在两处分别维护。

## 二、签名（真机装不上）

命令行 `assembleHap` 产出的是 `entry-default-unsigned.hap`，日志里会有一行：

```
WARN: Will skip sign 'hos_hap'. No signingConfigs profile is configured in current project.
```

### 报错对照

| 报错 | 原因 | 处理 |
|---|---|---|
| `code:9568320 error: no signature file` | 装的是未签名 hap | 用 IDE `Run`，或 `python tools/verify_ui.py` |
| `code:9568257 error: fail to verify pkcs7 file` | 用 SDK 自带 `OpenHarmony.p12` / `hap-sign-tool.jar` 自签的包，零售机不认这条 OpenHarmony 测试证书链 | 华为零售机只认 AGC 签发的证书，必须用调试证书或正式证书 |
| `signingConfig` 相关错误（IDE 内） | 工程没有签名配置 | `File > Project Structure > Signing Configs` 勾自动签名并登录华为账号 |

### 两条可用的安装路径

1. **IDE**：点 `Run`，首次会提示自动生成调试签名（登录华为账号），之后 IDE 自己签名安装。
2. **命令行**：`python tools/verify_ui.py`，复用本机 HoKit 已生成的 p12/cer/p7b 自签名 + `hdc install` + 冷启。脚本只读签名材料，不改工程配置。加 `--test` 才会跑 UI 自检。

自动签名给的是**调试证书**，只能装在你 AGC 里登记过的设备上；对外分发或上架必须用正式发布证书重新签名（`-unsigned` 的 release 产物可以直接拿去签，不用重新打包）。

### 兼容性

`compatibleSdkVersion` 是 `26.0.0`，即 HarmonyOS 7.0 / API 26。HarmonyOS 5、6 的存量设备一律装不上，要覆盖它们得把版本降到 12 并逐个处理高版本 API。

## 三、ArkTS 严格模式编译错误

第一轮改造时一次性修掉 36 个，规律如下：

1. 内联对象字面量不能直接当类型声明，必须抽成显式 `interface`。
2. 对象字面量赋给状态/变量时要带显式类型：`const item: Provider = { ... }`。
3. `ForEach` 必须带 index 与 keyGenerator：`(item: T, index: number) => String(item.id ?? index)`。
4. `bindSheet` 的 `title` 不接受字符串参数，直接去掉。
5. 密码框用 `TextInput(...).type(InputType.Password)`，不在构造参数里传 `type`。
6. 状态变量**不能叫 `overlay`**，`CustomComponent` 基类已有同名方法，报 `10505001`。
7. 组件属性**不能叫 `enabled`**，同样是基类方法冲突（`10505001`），改叫 `active` 之类。
8. `Divider().indent()` 当前 API 不支持，用 `.margin({ left: N })`。
9. `app.json5` 用 `apiReleaseType: 'Release1'`（不是 `'Release'`），`build-profile.json5` 要补 `targetSdkVersion`。

## 四、UI 改动的隐性坑（真机才暴露）

### `@Builder` 的参数是按值传递的

父组件状态变了，`@Builder` 内部的子树不会重刷。凡是「会随状态变化」的小控件（步进器 ±、选项行）必须写成独立 `@Component` + `@Prop`，写成 `@Builder` 就会出现「点了一下没反应 / 按钮不变灰」。

### `calc(100% - 36px)` 里的 px 是物理像素

在 1260 宽的屏幕上，36px ≈ 12vp，于是 `calc(100% - 36px)` 的卡片会比容器宽出一截，右侧被裁、对勾贴边。要留边距就用 `width('100%')` + `padding`。

### 实心 SVG 的 `colorFilter` 不生效

`ic_*_fill.svg` 这类 `fill="#000000"` 的实心图标，`colorFilter` 在真机上不生效，渲染成纯黑块。**新界面一律用线性图标**（`fill="none" stroke="#000000"`），能稳定染成主题色。仍保留实心的只有图形本体（头像占位、停止按钮）。

### 「有没有配 Key」别问 `ConfigService.isConfigured()`

那是旧的单服务商字段，接入多服务商后常年为空，表现为「明明配好了，空态还提示去配置」。正确判断是 `ProviderDao.getEnabled().apiKey`。

### 冷启瞬间会闪一下空态

数据库读盘是异步的，首帧 `memories.length` 还是 0。用一个 `historyLoaded` 门闩，加载完成后才决定渲染空态还是列表。

## 五、静态体检（CodeLinter）

```bash
node "<DevEco>/plugins/codelinter/run/index.js" -c code-linter.json5 -f json -o lint_report.json .
```

- IDE 里的 AppAnalyzer 面板用的就是 CodeLinter 引擎（`plugins/codelinter`），命令行能跑出同一套规则，只是没有图形报告与一键修复。
- 需要真机跑的项（丢帧、内存、启动耗时、能效）CLI 做不到，只能上 Profiler。
- `-e error` 可让 error 触发非零退出码，方便接 CI；`deprecate-api-check` 的 `line/column` 偶有错位，定位不到就用 IDE 面板点开。

### 已确认的「已知项」，不要反复改

| 规则 | 数量级 | 为什么不是问题 |
|---|---|---|
| `@performance/avoid-overusing-custom-component-check` | 十几条 | 选项行/步进器**必须**是组件而不是 `@Builder`（见上一节），规则在这里是误报 |
| `@performance/state-variable-usage-in-ui-format-check` | 十来条 | `@StorageLink(...) @Watch(...)` 天生不参与 build，是官方的「外部变更 → 局部刷新」写法，已降级为 warn |
| `@security/no-commented-code` | 3 条 | 命中的是 `// system \| light \| dark` 这类枚举说明，不是注释掉的代码 |
| `@performance/init-list-component` | 1 条 | 聊天 List 用 `layoutWeight(1)` 撑满是有意的 |
| `@correctness/accessibility-*` | 151 条（`all` 规则集；`recommended` 下为 0） | 真正的待办池：可点击但没写 `accessibilityText` / `accessibilityRole` 的容器 |

补无障碍的统一写法：

```ets
.accessibilityRole(AccessibilityRoleType.BUTTON)
.accessibilityText('人话描述')
```

### 修过的真实问题（别写回去）

- `MemoryDb.ready()`：包一层 `async/await` 会被判「await 非 Promise」，直接 `return` 同一个 Promise。
- `util.TextEncoder.encode/encodeInto` 被判废弃 API → 手写 `MemoryPolicy.utf8Bytes()`，顺带省掉每次调用的 Uint8Array 分配。
- 全局 `promptAction.showToast` → `this.getUIContext().getPromptAction().showToast(...)`。
- `.clip(true)` 已标记废弃，卡片内没有带背景的子节点时直接去掉；`clipShape` 要求写死宽高，也不要用。

## 六、真机调试

```bash
hdc list targets                                   # 看设备
hdc tconn <设备IP>:<端口>                          # 无线调试重连（端口每次开无线调试都会变）
hdc -t <ip:port> install -r <signed.hap>           # 安装
hdc shell hilog -x -D 0x4D4D                      # 抓本项目日志（domain 0x4D4D = 'MM'，tag 随调用点不同）
```

- 无线调试掉线是常态，端口会变；`hdc kill` + `hdc start` 可重置本机 hdc 服务。
- 装完不放心数据是否被清：具体安装参数见 `tools/verify_ui.py`，默认不带清数据逻辑。

## 七、运行期

- **语音不响**：先确认是「点播放」触发的 TTS，不是自动播；再确认设备媒体音量与 TTS 引擎是否可用。模拟器的 Core Speech Kit 能力受限，语音一律用真机验。
- **语音引擎占内存**：ASR/TTS 是重资源，页面销毁要 `release()`。
- **识别出重复文字**：ASR 的 `onResult` 返回的是中间结果，只赋值不拼接。
- **「命中 0 次」不涨**：记忆命中计数只在「裁剪后真正进入 prompt」时累加（`bumpAccessMany`），召回阶段不自增；如果两轮对话都是闲聊、没有相关记忆，数字不动是正常的。
- **温度像摆设**：思考型模型（`deepseek-flash`、`reasoner`、`o1` 等）忽略 `temperature`，此时工程改发 `reasoning_effort`，日志里会打印实际发出的字段。详见 `service/ModelCapability.ets`。
