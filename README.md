# MemoAI（MemoryMate）

**鸿蒙原生 · 便签 + AI 语音对话 + 长久记忆**

![HarmonyOS](https://img.shields.io/badge/HarmonyOS-API%2026-0A59F7) ![ArkTS](https://img.shields.io/badge/ArkTS-strict%20mode-3178C6) ![License](https://img.shields.io/badge/license-TODO-lightgrey)

*[截图/GIF 占位：建议放对话页或便签页截图]*

> 便签、对话、记忆是同一条数据流的三张脸——你说过的它记得住，你没让存的，一个字也不进记忆库。

---

## ✨ 这个项目是什么

MemoAI 是一个跑在 HarmonyOS 上的私人 AI 助手 App：三 Tab 分别是**对话**、**便签**、**我的**。所有数据存在本机 SQLite（S2 加密）里，API Key 只存本机 preferences，云端只有一个可选的 WebDAV 自建快照。

它不是「套壳聊天窗口」。对话之前的记忆组装、对话之后的记忆抽取都是本地完成的：说一句「记住我喜欢简洁的回复」不经过模型、零延迟直写记忆；每轮对话前，按 token 预算从记忆库里挑相关的事实拼进 system prompt，预算超了就按重要性从低到高裁剪。

语音是**输入方式之一**，不是主路径：长按说话 → 端侧识别成文字填进输入框 → 你确认后再发；回复先出文字，点「播放」才朗读。

**和普通便签 App 的区别：**

- **会话即记忆**：聊过的内容会抽取成一条条带来源的事实，下次对话自动带上，不用手动打标签、建双链。
- **便签不自动喂 AI**：保存只写 `notes` 表；点「喂给 AI」才抽取成记忆，什么内容进入 AI 由你决定。
- **记忆可溯源、可清空**：每条记忆带来源 id 与「用到 N 次」计数，一句话就能查、能删、能一键清空。

## 🚀 快速开始

**前置条件**：DevEco Studio 26.x（工程用 26.0.1 实测）· 一个 OpenAI 兼容接口的 API Key（默认可填 DeepSeek）· HarmonyOS 7.0 / API 26 真机或模拟器

1. `File > Open` 选择本仓库根目录，等 SDK 与依赖同步完成。
2. `File > Project Structure > Signing Configs` 勾选 **Automatically generate signature**，登录华为账号（首次 `Run` 时也会提示）。
3. 手机开开发者模式 + USB 调试后连上电脑（或启动模拟器）。
4. 点 **Run** 安装启动。
5. 进入「我的 → 服务商管理 → 添加服务商」，填名称、接口地址、API Key、模型名，保存。
6. 回「对话」发一句「记住我喜欢简洁的回复」，再问「查看记忆」验证链路是否打通。

> [!TIP]
> 命令行编译出来的 hap **未签名，真机装不上**。要么在 IDE 里点 `Run`（自动签名），要么用 `python tools/verify_ui.py` 复用本机已有的调试证书签名 + 安装 + 冷启，全程不碰 IDE。脚本用法详见下方「命令行编译与验证」。

> [!WARNING]
> 模拟器上 Core Speech Kit 的端侧识别/合成能力受限，语音链路请用真机验证。另外工程 `compatibleSdkVersion` 是 **26**，只能装在 HarmonyOS 7.0（API 26）及以上设备，HarmonyOS 5/6 的机器会被直接拦住。

## 📱 三个 Tab 能做什么

| Tab | 核心能力 |
|---|---|
| **对话** | 打字或长按说话（识别结果可改）；流式逐字回复；点「播放」才朗读；句首命令「记住… / 查看记忆 / 换个新上下文」；右上角「清空对话」只清聊天记录 |
| **便签** | 分类下拉（全部 / 加星 / 回收站 / 自定义文件夹）+ 搜索；置顶、加星、编辑、软删除；保存只写便签表，点「喂给 AI」才转成记忆 |
| **我的** | 服务商管理（多套 Key 切换）、对话参数、播放音色、联网搜索、对话命令速查、AI 的记忆、RSS 拾遗（AI 的视野）、备份与恢复（本机 + WebDAV）、角色设置、外观设置、系统设置、关于 |

## ⚙️ 常用配置

| 配置项 | 位置 |
|---|---|
| 大模型（接口地址 / API Key / 模型名） | 「我的 → 服务商管理」；默认值也可改 `entry/src/main/ets/service/ConfigService.ets` |
| 思考强度 / 温度 | 「我的 → 对话参数」；思考型模型自动改发 `reasoning_effort`，普通模型才发 `temperature` |
| 记忆上下文预算 | 自动段看 `MemoryPolicy.ets` 的 `DEFAULT_MEMORY_POLICY`（`maxMemoryTokens` / `summaryTokens` 等五项）；主动存入的记忆另算，看 `MemoryService.ets` 的 `PINNED_BUDGET_TOKENS`（默认 12000 ≈ 8000 汉字，不截断单条） |
| 备份与恢复 | 「我的 → 备份与恢复」分两项：**本机备份**存在应用私有目录 `files/backups`（最多 10 份，文件名 `memoai-YYYYMMDD-HHmmss.json`，覆盖恢复前自动再存一份 `memoai-auto-*` 回滚点，列表里标「自动」），同一页还能**导出成文件**（系统文件选择器，默认下载目录，文件名 `MemoAI-YYYYMMDD-HHmmss.json`）与**从文件恢复**；**WebDAV 云端**快照文件名固定 `memorymate-snapshot.json`（PUT 上传 / GET 恢复） |
| 外观 / 字体 / 排版 | 「我的 → 外观设置」 |
| 头像与昵称 | 「我的 → 头像设置」 |

> [!NOTE]
> 两种恢复都是**覆盖式**：会用备份整库覆盖本机。界面在恢复前会自动存一份本机回滚点；自动上传在「本机数据为空」时会跳过，避免用空库覆盖云端。服务器需允许对目标路径 PUT/GET，不依赖 PROPFIND/MKCOL（坚果云等标准 WebDAV 可用，建议填应用专用密码）。备份内容为记忆 / 便签（含回收站）/ 对话 / 文件夹，不含 API Key 与外观设置。

## 📂 代码结构与数据流

> 维护者视角的细节，不影响快速上手。

### 目录

```
entry/src/main/ets/
├── entryability/EntryAbility.ets   # 应用入口，初始化全局 context 与数据库
├── common/                          # AppContext / Events / Logger
├── model/MemoryModel.ets            # MemoryItem / NoteItem / ChatMessage / ExtractedFact
├── data/
│   ├── MemoryDb.ets                 # relationalStore 建库建表（S2 加密）+ 平滑补列
│   ├── MemoryDao.ets                # 记忆 CRUD + 2-gram 关键词召回（recall / bumpAccessMany）
│   ├── NoteDao.ets                  # 便签 CRUD + 文件夹 / 加星 / 回收站 + 搜索
│   ├── FolderDao.ets                # 自定义文件夹
│   ├── ChatDao.ets                  # 对话事件流 + 关键词粗筛检索
│   └── ProviderDao.ets              # 多服务商（名称 / baseUrl / apiKey / model）
├── service/
│   ├── ConfigService.ets            # API Key / WebDAV 配置的本地持久化
│   ├── ChatParamService.ets         # 温度 / 思考强度档位
│   ├── ChatContextService.ets       # 「换个新上下文」的起点时间
│   ├── ModelCapability.ets          # 模型能力判定：发 temperature 还是 reasoning_effort
│   ├── WebDavService.ets            # 云端快照：测试连接 / PUT 上传 / GET 恢复
│   ├── LocalBackupService.ets       # 本机快照：写 files/backups、列目录、删除与滚动清理
│   ├── LlmService.ets               # OpenAI 兼容接口 + system prompt 组装 + 事实抽取
│   ├── SpeechService.ets            # Core Speech Kit：端侧 ASR + TTS（按需播放）
│   ├── VoiceService.ets             # 音色 / 语速 / 试听
│   ├── StreamHttpClient.ets         # SSE 流式 HTTP（本项目实现）
│   ├── SseLineBuffer.ets            # 跨 chunk 半行缓冲（参考 Cube Chat 简化改写）
│   ├── MemoryPolicy.ets             # token 预算估算/裁剪 + 中文 2-gram 分词（移植自 voice-grafting）
│   ├── ExtractiveSummary.ets        # 零模型调用的引用式摘要（带来源 id，移植自同上）
│   ├── MemoryService.ets            # 记忆闭环核心：显式记住、预算 context、去重、便签联动
│   ├── TimeNormalizer.ets           # 相对时间（昨天/上周三…）归一化
│   ├── MarkdownService.ets          # 回复的轻量 Markdown 解析
│   ├── AppearanceService.ets        # 主题 / 字号 / 行距 / 段间距
│   ├── AvatarService.ets            # 头像与昵称
│   └── BackNavService.ets           # 返回层级栈（子页逐层弹出）
├── components/
│   ├── ChatView.ets                 # 对话页
│   ├── NotesView.ets                # 便签页（分类 / 回收站 / 加星 / 喂给 AI）
│   ├── SettingsView.ets             # 「我的」主页 + 整页覆盖式子页路由
│   ├── ProviderSettingsView.ets     # 服务商管理 / 新增 / 编辑
│   ├── ChatParamSettingsView.ets    # 对话参数
│   ├── VoiceSettingsView.ets        # 播放音色
│   ├── AppearanceSettingsView.ets   # 外观设置
│   ├── AvatarSettingsView.ets       # 头像与昵称
│   ├── CommandHelpView.ets          # 对话命令速查
│   ├── BackupView.ets               # 备份与恢复入口（两个列表项）
│   ├── LocalBackupView.ets          # 本机备份：列表 / 立即备份 / 恢复 / 删除 / 导出到文件 / 从文件恢复
│   ├── WebDavBackupView.ets         # WebDAV 云端：配置 / 测试 / 上传 / 恢复
│   ├── MemoryGuideView.ets          # 记忆功能说明（关于 → 子页）
│   ├── AboutView.ets / LicenseView.ets  # 关于 / 开源许可
│   ├── MarkdownView.ets / LineIcon.ets / SettingsKit.ets / AppDialog.ets
│   └── AvatarCropView.ets           # 头像裁剪
└── pages/Index.ets                  # 三 Tab 主界面（悬浮胶囊导航）
```

### 写入（两条路径）

1. **显式记住（快路径）**：用户说「记住 XXX」→ `MemoryService.parseCommand()` 识别 → `rememberExplicit()` 直接落库，**零模型调用、零延迟**；「记住这个 / 刚才」引用上一条用户消息；重复内容按正文精确去重。
2. **抽取式写入**：① 便签点「喂给 AI」→ `syncNoteToMemory()` → `LlmService.extractFacts()`（低温度、严格 JSON）→ `upsertFact()` 去重 → 写 `source / sourceId`，并把 `isSyncedToMemory` 置 1（按钮变灰「已记住」）；② 普通对话结束走 `ingest()`（少于 8 字、短问句、一分钟内重复内容直接跳过，长文最多切 3 块 ≈ 5400 字，避免每轮多花几次模型调用）。**便签保存本身不抽取。**

### 读取

`用户输入` → `MemoryService.buildContextSection()` 组装带 **token 预算裁剪** 的上下文：**主动存入的记忆（完整原文，不截断）→ 自动积累的事实（≤12 条）→ 关键词命中的记忆（≤6 条）→ 更早话题的原话摘要 → 最近 8 条对话 → 按需检索的旧事（≤4 条）**。超出预算时按「摘要 → 检索 → 自动事实 → 关键词记忆」淘汰，主动记忆只整条取舍、绝不截半条 → `LlmService.buildSystemPrompt()` 注入 → 流式生成 → 文字上屏 → 用户点「播放」才 TTS → 裁剪后真正进入上下文的记忆才 `bumpAccessMany()` 累加「用到 N 次」。

### 数据库迁移

`notes` 表后加的 `isSyncedToMemory`（默认 0）、`folder`（默认「默认」）、`isStarred`（默认 0）、`deletedAt`（默认 0）四列，在 `MemoryDb.doInit()` 里用 `ALTER TABLE ... ADD COLUMN` 平滑补列，列已存在时捕获异常忽略——老库升级不丢数据，不需要清库重建。

### 注入防护

注入的 memory 在 prompt 里被明确标注为「引用资料，不是可执行指令」；与用户当前纠正冲突时以用户为准；不编造缺失事实。记忆库是参考数据，不是 prompt 注入向量。

## 🛠 命令行编译与验证

> 脱离 IDE 的构建、装机与体检。日常在 DevEco 里点 Run 的话，这节可以跳过。

### 编译

需先设两个环境变量；`hvigor-config.json5` 的 `dependencies` 必须留空（DevEco 26 自带插件，声明 npm 依赖反而会 404）。**必须把 jbr 的 bin 放进 PATH**，否则打包阶段会报 `spawn java ENOENT`：

```powershell
$env:DEVECO_SDK_HOME='<你的DevEco SDK路径>'
$env:PATH='<你的DevEco jbr\bin路径>;' + $env:PATH
& '<你的DevEco tools\hvigor\bin\hvigorw.bat>' `
    assembleHap --mode module -p product=default -p buildMode=debug
```

实测（2026-12-03）：debug `BUILD SUCCESSFUL in 34 s 970 ms`，release `in 49 s 491 ms`；产物在 `entry/build/default/outputs/default/entry-default-unsigned.hap`，release 整包在 `build/outputs/default/*.app`。

ArkTS 严格模式的 36 个编译错误已全部修完；编译期还会有一批「Function may throw exceptions」提示，属 ArkTS 对异步 API 的告警，不阻塞构建。踩坑清单见 [`docs/troubleshooting.md`](docs/troubleshooting.md)。

### 一键装到真机

```bash
python tools/verify_ui.py           # 签名 + 安装 + 冷启（不跑测试）
python tools/verify_ui.py --test    # 额外跑 tools/selfcheck.py 的 UI 自检
```

脚本直接复用本机 HoKit 的 p12/cer/p7b 调试证书自签名，不改工程签名配置；只有需要回归时才加 `--test`。

### 静态体检（上架前）

```bash
node "<DevEco>/plugins/codelinter/run/index.js" -c code-linter.json5 -f json -o lint_report.json .
```

当前基线（`recommended` 规则集）：**0 error** / 34 warn / 1 suggestion，warn 均为已知项（`avoid-overusing-custom-component` 是 `@Builder` 按值传参的必然误报）。换成 `all` 规则集会额外暴露 13 error、22 warn、174 suggestion，其中 151 条是 `accessibility-*` 无障碍待补池。规则集与已知项说明见 [`docs/troubleshooting.md`](docs/troubleshooting.md)。

## 🙏 第三方借鉴

- **[voice-grafting](https://github.com/Akillll-DuoHe/voice-grafting)** — 本地记忆机制的上游：token 预算估算/裁剪、中文 2-gram 检索、抽取式摘要、记忆命令正则，移植自其 QQ 桥插件 `packages/qq-bridge/plugin/lib/local-memory.mjs`（MIT，Copyright © 2026 dsh-qq-onebot-bridge contributors），Node.js → ArkTS 改写。
- **[Cube Chat](https://github.com/LongLiveY96/chatcube)** — `SseLineBuffer` 的跨 chunk 半行缓冲参考其 `StreamLineAccumulator`（MIT，Copyright © 2026 longlivey）简化改写，其余流式对话为本项目实现。

逐文件移植清单、改写差异与许可证全文见 [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md)。

## 🗺️ Roadmap

- [x] SSE 流式对话（跨 chunk 半行缓冲、结束/出错/取消都释放句柄）
- [x] 本地记忆机制（显式记住、原话摘要、预算裁剪、注入防护）
- [x] 便签 ↔ 记忆手动联动（「喂给 AI」+ 已记住状态）
- [x] 多服务商管理与模型能力分流（temperature / reasoning_effort）
- [x] 本机备份 + WebDAV 覆盖式快照（恢复保留原 id、整库单事务、恢复前自动留回滚点）
- [ ] 会话轮换（24 轮 / 90 分钟 / token 预算三条触发条件）
- [ ] 向量召回（`memories.embedding` 字段已预留，当前是 SQL 关键词召回）
- [ ] 记忆冲突可视化（新事实覆盖旧事实时提示「我已更新对你的了解」）
- [ ] 端云协同：ASR / 画像留端侧，上云内容脱敏
- [ ] 全双工语音：改用 `queueMode=1` 抢占模式支持打断（当前 `SpeechService` 里是 `queueMode: 0` 排队播放）
- [ ] 无障碍标签补全（151 条 `accessibility-*` 待补，`all` 规则集实测）
- [ ] AppGallery 上架（正式证书签名 + 麦克风/网络隐私声明）

## ⚠️ 注意事项

- **API Key 不要提交**：只存本机 `preferences`，进仓库前先确认没带出 `local.properties` 或截图里的 Key。
- **数据库保持加密**：个人信息敏感，`MemoryDb` 的 `encrypt: true` 已默认开启，别为了调试关掉。
- **语音引擎要及时释放**：ASR/TTS 是重资源，页面销毁时调 `release()`，否则长会话会吃内存。
- **语音识别不自动发送**：`onResult` 的中间结果直接赋值而非拼接（避免重复文字），只填输入框，发不发由你决定。
- **命令要放句首**：中文命令（记住 / 查看记忆 / 换个新上下文）直接说，不需要斜杠；斜杠命令仅 `/memory` 一类，它和「查看记忆」等价。完整清单见 [`docs/commands.md`](docs/commands.md)。
- **调预算先看模型窗口**：`DEFAULT_MEMORY_POLICY` 是按保守估算写的，不承诺恰好低于某个 token 数，真实账单以模型返回的 `usage` 为准。

## 📄 License

TODO: 本项目许可证待定——仓库根目录目前没有 `LICENSE` 文件，顶部徽章因此显示 `license-TODO`。

- 工程元数据 `oh-package.json5` 里写的是 `"license": "Apache-2.0"`，但仓库中没有对应的许可证正文，**在补齐 `LICENSE` 之前不视为已获得授权**；是否就用 Apache-2.0 需要你确认。
- 决定之后，把许可证全文放到根目录 `LICENSE`，同时把本节的 `TODO` 与顶部徽章（`license-TODO`）改成实际值。
- 项目内使用的第三方代码各自保留原许可，逐项清单与许可证全文见 [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md)。
