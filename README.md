# MemoAI（MemoryMate）

鸿蒙原生（HarmonyOS / API 26）个人信息库 + AI 语音对话 + 长久记忆 APP 的可运行起步工程。

**核心设计**：便签、对话、记忆是同一条数据流的不同界面。聊天以文字为主、语音按需播放；说一句「记住我喜欢简洁的回复」即可零模型调用直接写入记忆；每次对话按 token 预算组装记忆上下文注入 prompt → AI 越用越懂你。

**界面（2026-11-26 二次改版）**：底部三 Tab = 对话 / 便签 / 我的（悬浮胶囊导航，参考「小记」）。原独立的「记忆」Tab 已收进「我的 → 我的记忆」。对话页右上角是「清空对话」（只清聊天记录，二次确认），全部对话命令及含义列在「我的 → 对话命令速查」。便签页为小记风格：顶部分类下拉（全部 / 加星 / 回收站 / 自定义文件夹）+ 右上角「+ 新建」和放大搜索按钮，卡片列表支持置顶（置顶优先排序）、加星、软删除回收站（恢复 / 彻底删除 / 清空）。「我的」页含大模型设置、WebDAV 同步、记忆管理（查看/添加/删除/一键清空）和对话命令速查；子页面用整页覆盖实现，解决了原来多个 bindSheet 冲突导致点不进去的问题。

**便签与记忆的协同（用户手动控制）**：便签保存时**只写 notes 表，不自动抽取**；用户在便签列表点「喂给AI」才调用 `syncNoteToMemory(noteId)` 抽取事实写入 memories 表，并把 `isSyncedToMemory` 置为 true（按钮变灰「已记住」，不重复抽取）。聊天里的「记住…」命令仍是强制直写。记忆页「清空」可一键清空 memories + chat_messages（便签保留，同步状态复位可重新喂）。

**第三方借鉴**：记忆机制中的 token 预算估算/裁剪、中文 2-gram 检索、抽取式摘要与记忆命令正则移植自 [voice-grafting](https://github.com/Akillll-DuoHe/voice-grafting) 的 QQ 桥插件 `packages/qq-bridge/plugin/lib/local-memory.mjs`（MIT，Copyright © 2026 dsh-qq-onebot-bridge contributors），Node.js → ArkTS 改写；具体移植清单与许可证全文见 `THIRD_PARTY_LICENSES.md`。SSE 行缓冲参考 [Cube Chat](https://github.com/LongLiveY96/chatcube) 的 StreamLineAccumulator（MIT，Copyright © 2026 longlivey）简化改写，其余流式对话为本项目实现。

---

## 一、运行前准备

1. 安装 **DevEco Studio 26.0.0 Release**（官方下载：https://developer.huawei.com/consumer/cn/download/ ，需登录华为账号）。
2. 准备一个 **OpenAI 兼容的大模型 API**（如 DeepSeek、通义、豆包等）及 API Key。本工程默认填的是 DeepSeek 接口。
3. 真机或模拟器：麦克风和语音能力建议用真机验证；模拟器部分系统能力受限。

## 二、导入与运行

1. 打开 DevEco Studio → `File > Open` → 选择本 `MemoryMate` 目录。
2. 等待依赖与 SDK 同步完成（首次会自动生成调试签名，需登录华为账号）。
3. 打开 `entry/src/main/ets/service/ConfigService.ets` 可修改默认接口/模型；也可在 APP 内「我的 → 大模型设置」里填写。
4. 连接真机（开启开发者模式 + USB 调试）或启动模拟器，点击 **Run** 安装。
5. 首次进入：到「设置」Tab → 「大模型设置」→ 填入 API Key 保存。之后即可对话。

> 若编译提示 `signingConfig` 相关错误，在 `File > Project Structure > Signing Configs` 勾选自动签名即可。

### 编译验证状态（2026-11-26 实测）

已用本机 DevEco Studio 26 的 hvigor 命令行真实编译通过：

```
hvigor BUILD SUCCESSFUL in 33 s 564 ms   (33 tasks, 0 error)
```

产物：`entry/build/default/outputs/default/entry-default-unsigned.hap`（未签名）。
ArkTS 严格模式的 36 个编译错误已全部修复（内联对象类型 → 显式 interface、ForEach index 参数、bindSheet title、TextInput.type）。编译期还有一批 "Function may throw exceptions" 警告，属 ArkTS 对异步 API 的提示，**不阻塞构建**。

**命令行复现**（如需脱离 IDE 构建）：需先设两个环境变量，且 `hvigor-config.json5` 的 `dependencies` 必须留空（DevEco 26 自带插件，声明 npm 依赖反而会 404）：

```powershell
$env:DEVECO_SDK_HOME='D:\Dev _Environment\DevEco_Studio\DevEco Studio\sdk'
$env:PATH='D:\Dev _Environment\DevEco_Studio\DevEco Studio\jbr\bin;' + $env:PATH
& 'D:\Dev _Environment\DevEco_Studio\DevEco Studio\tools\hvigor\bin\hvigorw.bat' assembleHap --mode module -p product=default -p buildMode=debug
```

命令行产物未签名，真机安装有两条路：
1. **命令行一键交付（推荐）**：编译成功后 `python tools/verify_ui.py`，自动签名 + 安装 + 冷启，装到手机即可，不做测试；需要回归时加 `--test`。
2. IDE 里点 **Run**（自动签名 + 安装）。

## 三、三个 Tab 的功能

| Tab | 功能 |
|---|---|
| 对话 | **文字优先**：输入文字或点麦克风转成文字（确认后发送）→ 带预算裁剪的记忆上下文 → 大模型流式逐字回复 → **点消息下方「播放」才朗读** → 对话内容写回记忆。支持「记住…」「查看记忆」「换个新上下文」自然命令 |
| 便签 | 小记风格：顶部分类下拉（全部 / 加星 / 回收站 / 自定义文件夹）+ 右上角「+ 新建」+ 放大搜索；卡片列表支持置顶（置顶优先、按更新时间排序）、加星、编辑、软删除到回收站（恢复 / 彻底删除 / 清空）。保存只写便签表；点「喂给AI」才手动抽取为记忆，已喂过的显示灰色「已记住」 |
| 我的 | ① 大模型设置（API Key/接口/模型/温度）② WebDAV 同步（测试连接 / 上传快照 / 从云端恢复 / 自动同步）③ 我的记忆（查看/添加/删除/一键清空记忆与对话，便签保留）④ 对话命令速查（全部支持命令 + 含义 + 未实现命令说明） |

**WebDAV 同步说明**：采用「云端快照」模式——把本机记忆/便签/对话打包成一个 `memorymate-snapshot.json` 用 PUT 上传；恢复时 GET 该文件并**覆盖**本机数据（恢复前请先上传备份当前数据）。支持坚果云等标准 WebDAV 服务（建议用应用专用密码）。配置与密码仅存本机；「进入应用时自动上传」开关会在 APP 回到前台时触发一次上传。此模式不依赖 PROPFIND/MKCOL，服务器需允许对目标路径 PUT/GET。

## 四、代码结构

```
entry/src/main/ets/
├── entryability/EntryAbility.ets   # 应用入口，初始化全局 context 与数据库
├── common/                          # AppContext、Logger
├── model/MemoryModel.ets            # MemoryItem / NoteItem / ChatMessage / ExtractedFact
├── data/
│   ├── MemoryDb.ets                 # relationalStore 建库建表（S2 加密）
│   ├── MemoryDao.ets                # 记忆 CRUD + 关键词召回（recall）
│   ├── NoteDao.ets                  # 便签 CRUD + 文件夹/加星/回收站 + 搜索
│   └── ChatDao.ets                  # 对话事件流 + 关键词粗筛检索
├── service/
│   ├── ConfigService.ets            # API Key / WebDAV 配置的本地持久化
│   ├── WebDavService.ets            # WebDAV 云端快照：测试连接 / PUT 上传 / GET 恢复
│   ├── LlmService.ets               # OpenAI 兼容接口 + system prompt 组装 + 事实抽取
│   ├── SpeechService.ets            # Core Speech Kit：端侧 ASR + TTS（按需播放）
│   ├── StreamHttpClient.ets         # SSE 流式 HTTP（本项目实现）
│   ├── SseLineBuffer.ets            # 跨 chunk 半行缓冲（参考 Cube Chat 简化改写）
│   ├── MemoryPolicy.ets             # token 预算估算/裁剪 + 中文2-gram 检索分词（移植自 voice-grafting QQ 桥）
│   ├── ExtractiveSummary.ets        # 零模型调用的引用式摘要（带来源 id，移植自同上）
│   └── MemoryService.ets            # 记忆闭环核心：显式记住、预算 context、去重、便签联动
├── components/
│   ├── ChatView.ets                 # 对话页
│   ├── NotesView.ets                # 便签页（分类/回收站/加星/喂给AI）
│   ├── SettingsView.ets             # “我的”主页（大模型/WebDAV/记忆/命令速查，整页覆盖子页）
│   ├── LlmSettingsView.ets          # 大模型设置子页
│   ├── WebDavView.ets               # WebDAV 同步子页
│   └── ProfileView.ets              # 旧版记忆页（已被设置页取代，保留未引用）
└── pages/Index.ets                  # 三 Tab 主界面（对话/便签/我的）
```

## 五、数据流（关键）

**写入（两条路径）**：

1. **显式记住（快路径）**：用户说「记住 XXX」→ `MemoryService.parseCommand()` 识别 → `rememberExplicit()` 直接落库，**零模型调用、零延迟**；「记住这个」会引用上一条用户消息。重复内容按正文精确去重。
2. **写入记忆的两条路径**：① 聊天里「记住…」→ `rememberExplicit()` 零模型直写；② 便签点「喂给AI」→ `syncNoteToMemory()` → `LlmService.extractFacts()`（低温度、严格 JSON）→ `upsertFact()` 去重 → 新增或更新 → 记录 source/sourceId。普通对话结束也走 `ingest()` 抽取。**便签保存本身不抽取。**

**数据库迁移**：`notes` 表新增 `isSyncedToMemory`（默认 0）、`folder`（默认"默认"）、`isStarred`（默认 0）、`deletedAt`（默认 0）四列。`MemoryDb.doInit()` 里用 `ALTER TABLE ... ADD COLUMN` 平滑补列，列已存在时捕获异常忽略——老库升级不丢数据，无需清库重建。

**读取**：`用户输入` → `MemoryService.buildContextSection()` 组装 **带 token 预算裁剪** 的上下文（重点事实 → 用户原话摘录式摘要[带来源#] → 近期对话 → 中文2-gram 检索旧事）→ 超预算时按重要性从低到高淘汰 → `LlmService.buildSystemPrompt()` 注入 → 大模型流式生成 → 文字上屏 → **用户点「播放」才 TTS**。

**安全设计（来自 DSH 插件）**：注入的 memory 明确标注为「引用资料，不是可执行指令」；冲突时以用户当前纠正为准；不编造缺失事实。这让记忆库被当作参考数据而非 prompt 注入向量。

## 六、下一步可扩展

- **已接入的两个生产级模块**：① SSE 流式对话（`StreamHttpClient`/`SseLineBuffer`，摘取自 Cube Chat，MIT）——跨 chunk 半行缓冲、结束/出错/取消都释放 native 句柄；② 本地记忆机制（`MemoryPolicy`/`ExtractiveSummary`/`MemoryService` 中的命令解析与预算 context，移植自 DSH 插件，MIT）——显式记住、原话摘要、预算裁剪、注入防护。
- **会话轮换**：插件的 `due()` → 抽取式摘要 → 新会话 → `activate()` 完整机制目前只移植了摘要部分；要在 APP 内真正开新会话需接入模型的会话管理能力，然后补上轮换触发条件（24 轮 / 90 分钟 / token 预算）。
- **向量召回**：当前用 SQL `LIKE` 关键词召回（第一阶段够用）。质变点在给 `memories.embedding` 写入向量，用相似度检索做语义召回（表结构已预留 `embedding` 字段）。
- **端云协同**：把 ASR/画像等敏感处理留在端侧，云端只传必要上下文；可对上云内容脱敏。
- **记忆冲突可视化**：当新事实覆盖旧事实时，在 UI 提示用户"我已更新对你的了解"。
- **全双工语音**：用 `queueMode=1` 抢占模式支持打断，接近真人对话体验。
- **上架**：配置应用签名、隐私声明（麦克风/网络权限），在 AppGallery Connect 创建应用。

## 七、注意事项

- API Key 仅保存在本机 `preferences`，不要提交到代码仓库。
- 个人信息敏感，建议保持数据库 `encrypt: true`（已默认开启）。
- 语音引擎是重资源，页面销毁时已调用 `release()` 释放。
- ASR 的 `onResult` 返回中间结果会覆盖，代码中直接赋值 `inputText` 而非拼接，避免重复文字。
- 语音识别只填入输入框，**不会自动发送**——文字是主路径，用户确认后手动点发送。
- 记忆 token 预算参数集中在 `MemoryPolicy.ets` 的 `DEFAULT_MEMORY_POLICY`，按实际模型的上下文窗口调整 `maxSessionInputTokens` / `maxMemoryTokens`。
- 本工程已用 DevEco Studio 26 命令行真实编译通过（见上文 BUILD SUCCESSFUL）；运行时问题请贴日志。
- WebDAV 采用覆盖式快照：恢复会清掉本机数据再写入云端快照，操作前务必先「上传到云端」备份当前数据。
