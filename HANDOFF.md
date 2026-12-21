# MemoryMate 项目交接总结（Handoff Summary）

> 新对话用法：把本文件整段粘贴到新对话首条消息，或让代理直接读取本文件（`D:/Documents/WorkBuddy_Workspace/MemoryMate/HANDOFF.md`）。动手前请一并阅读同目录 `AGENTS.md` 与 `.workbuddy/memory/2026-11-26.md`。

**交接时间**：2026-11-26 23:47　|　**工程**：`D:/Documents/WorkBuddy_Workspace/MemoryMate`　|　**Bundle**：`com.workbuddy.memorymate`
**当前状态**：可编译、可命令行自动签名安装、真机自检通过。主体功能与 UI 统一已完成。

## 1. 一句话定位
HarmonyOS API 26 原生 APP「记忆伙伴」：大模型文字/语音聊天 + 长期记忆 + 便签 + 多服务商 + WebDAV 快照，让 AI 逐渐了解用户。

## 2. 铁律（不可协商，动手前先读）
- **不要自行发挥**：严格按需求清单改，分步执行，一步一验证。用户多次强调这点。
- **便签底层定调**：便签默认只写 `notes`，**不自动抽取**；只有用户手动「喂给AI」才写 `memories`；聊天里「记住…」强制直写记忆。
- **一键清空记忆** = 清 `memories` + `chat_messages` + 复位便签 `isSyncedToMemory`，**保留便签**（使其可重新喂）。与聊天页「清空对话」职责不同。
- **危险确认一律原生 `AlertDialog.show`**（取消灰 / 确认红 `#D9483B`），禁止内联横条；结果用 `showToast`。
- **只有底部上滑可回桌面**（系统手势，不可拦截）；`Index.onBackPress()` 无条件 `return true`，子页由 `BackNavService` 逐层弹出。
- **改完只到"装到手机"为止，测试按需**：编译成功后跑 `python tools/verify_ui.py` 签名+安装+冷启即可交付。**用户没说要测，就不要跑自检、不要截图核对、不要让他手动点着验**；他说"测一下/回归"才加 `--test`。
- 任何 UI 改动前**先读 `AGENTS.md`**（设计令牌、组件规范、反模式、ArkTS 坑、顶部对齐、返回手势规范）。

## 3. 环境与可复现命令
- DevEco Studio 26 装在 `D:/Dev _Environment/DevEco_Studio/DevEco Studio`（**路径含空格**）。
- 编译（工程根，Git Bash）：
  `export DEVECO_SDK_HOME="D:/Dev _Environment/DevEco_Studio/DevEco Studio/sdk"; export PATH="/d/Dev _Environment/DevEco_Studio/DevEco Studio/jbr/bin:$PATH"; node "D:/Dev _Environment/DevEco_Studio/DevEco Studio/tools/hvigor/bin/hvigorw.js" assembleHap --mode module -p product=default -p module=entry@default --no-daemon`
- 交付（默认）：`python tools/verify_ui.py` —— 自动签名 + 安装 + force-stop/冷启，**不测试**（复用 HoKit p12/cer/p7b，`keyAlias hokit` / `SHA256withECDSA`；密钥库密码取自环境变量 `MEMOAI_SIGN_PWD` 或本地文件 `tools/.sign.env`，**不写进源码**）。
- 需要回归时才用：`python tools/verify_ui.py --test`（装完再跑自检），或单独 `python tools/selfcheck.py`。
- 设备：`192.168.0.105:40425`（无线调试，会频繁掉线，**每条 hdc 命令前先 `hdc tconn <ip:port>`**）。报告 `selfcheck/report.md`、截图 `selfcheck/screen_*.jpeg`（**均为本地调试产物，已在 .gitignore 中忽略，不入库**）。
- 环境三坑已解决：`hvigor-config.json5` dependencies 留空、`DEVECO_SDK_HOME`、`jbr/bin` 入 PATH。

## 4. 代码地图
| 层 | 关键文件 |
|---|---|
| 数据 | `data/MemoryDb.ets`（5 表 + 5 次 `ALTER TABLE ADD COLUMN` 平滑迁移）、`NoteDao / ChatDao / MemoryDao / ProviderDao / FolderDao.ets` |
| 服务 | `service/MemoryService.ets`（记忆协同核心：saveNote 只写便签 / syncNoteToMemory / clearAllMemory / 快照导入导出）、`LlmService.ets`（动态启用 Provider + 流式）、`ConfigService`、`BackNavService`、`WebDavService`、`SpeechService`、`StreamHttpClient`、`SseLineBuffer`、`MemoryPolicy`、`ExtractiveSummary` |
| 模型 | `model/MemoryModel.ets`（`NoteItem` / `Provider` / `BackupSnapshot`） |
| UI | `pages/Index.ets`（三 Tab 悬浮胶囊导航）、`components/{ChatView, NotesView, SettingsView, ProviderSettingsView, WebDavView, LineIcon}.ets` |
| 规范/工具 | 工程根 `AGENTS.md`、`tools/verify_ui.py`、`tools/selfcheck.py` |

## 5. 已完成能力
- **对话**：文字优先、语音识别只填输入框、回复手动播放 TTS、流式上屏/停止生成、长按删除单条、清空对话（弹窗+Toast）、无 Key 提示「请到「我的」设置里填入」。
- **记忆**：显式「记住」快路径、LLM 事实抽取、token 预算裁剪、中文 2-gram 召回、抽取式摘要、prompt 注入防护、来源溯源。
- **便签**：文件夹（新建/重命名/删除/选择器）、回收站、置顶、星标、搜索取消态、喂给AI、整页覆盖式子页（不用多 `bindSheet`）。
- **设置**：服务商管理（多 Provider 启用互斥 + 最简详情）、WebDAV 快照、我的记忆、清空全部记忆、对话命令速查。
- **视觉**：唯一色板、白卡片 16 圆角 + 阴影、`#F2F4F3` 输入框、线条图标（无 Emoji）、顶部对齐、返回层级、热区达标。

## 6. 交接时的验证状态（本次实际跑过）
- `assembleHap` → **BUILD SUCCESSFUL 42s，0 error**（上次被打断的 `LineIcon.ets` 新版 `Shape + viewPort` 已编译通过，三处调用方均已同步 `iconSize`）。
- 自动签名 + 安装成功；自检 **6/6 交互 PASS**（便签加星、新建、清空弹窗、服务商/WebDAV/我的记忆入口），热区仅 1 处「偏小」。
- 详细日志已追加到 `.workbuddy/memory/2026-11-26.md`，新对话可直接读取。

## 7. 已知债务与待办（按优先级）
**P0（下一任先做）**
1. **修 `selfcheck.py` 冷启动竞态**：`aa start` 后仅 sleep 1.2s 就按 3 次 Back，APP 未到前台时 Back 落在桌面/最近任务，导致 3/6 FAIL 的**假回归**（截图是桌面/recents/键盘残缺页）。手动 `aa start` + 等 3s 再跑即恢复 6/6。修法：加长等待或按 Back 前校验前台窗口。
2. ~~修订 `AGENTS.md` 验证流程~~（已做）：第六章已改成「编译 → 装到手机 → 测试按需」，`selfcheck.py` 头注释同步更新，过期的 `tools/sign_and_install.py` 已删除，签名单入口为 `tools/verify_ui.py`（`--test` 才跑自检）。

**P1**
3. 对话页「播放」按钮 147×149px，宽差 2px 未达阈值（非严重，微调 padding 即可）。
4. **Provider 详情页高级折叠面板**（协议类型 / 高级参数 / 模型列表拉取）——用户分步计划里明确的第二步。
5. 补齐 `/new` `/summary` `/撤回` `/help` 命令（当前仅在设置页列出、未实现）。
6. WebDAV 增量同步：当前是**覆盖式全量快照**，恢复会覆盖本地，需持续提示先上传备份。

**P2**：会话轮换（24 轮/90 分钟）、向量召回、记忆冲突可视化、全双工语音；DeepSeek 当前纯文本，无图片/文件上传。

## 8. 给下一任的开工建议
1. 先读 `AGENTS.md` → 本总结 → `.workbuddy/memory/2026-11-26.md`，再动代码。
2. 固定闭环：改动 → 编译（`BUILD SUCCESSFUL`）→ `python tools/verify_ui.py` 装到手机 → 交付。**用户说要测才加 `--test` 跑自检**，否则不要测、不要截图核对。
3. 若继续「AI 客户端级升级」，从 **Provider 详情页**开始，别跳步。
4. 保持「文字优先、手动播放语音」的对话流程，不要改回自动 TTS。
5. 用户协作偏好：直接给结果、少解释、别让他测、分步、别自行发挥。他明确说过「装到手机就行，按需测试，没说要测就不要测」。

---

## 附二：2026-11-27 修复「无法连续对话 / 只显示一个小圆圈」

**现象**：第一次对话要等很久才出字；第二次开始只留一个空白小气泡，永远不出内容。

**真凶（按严重度排序）**
1. **渲染层**：流式回复先把「空助手消息」push 进 `messages`，`ForEach` 又用 `index` 当 key。内容变了 key 没变，ArkUI 不重建节点 → 气泡永远空白。日志可证数据链路正常（72 段增量 / 117 字 / id=22 已入库），只是没画出来。
2. **结束条件不可靠**：旧 `StreamHttpClient` 要 `dataEnd` + 返回码双到齐才结算；非 2xx 或 `dataEnd` 缺失时 Promise 永不落地，UI 卡在「停止」。
3. **记忆抽取阻塞**：回复后仍 `await memoryService.ingest()`（内部一次非流式大模型调用），`isThinking` 长时间为 true；上一轮的 `finally` 还会把下一轮的 `streamController` 清空。
4. **零失败反馈**：`status` 从不渲染，失败只剩空泡。

**改法**
- `ChatView`：流式气泡改成独立 `@State streamText / isStreaming` 渲染（不进 ForEach）；列表 key 改用 `id`；加 `turnSeq` 轮次令牌，旧轮回调不再覆盖新轮；`ingest` 改后台执行、回复落库即放开输入；空回复给兜底文案 + Toast；打开页面自动滚到最新。
- `StreamHttpClient`：非 2xx 立即结算；首包 20s / 断流 45s 超时兜底；取消与结束统一清定时器 + `off()` + `destroy()`，且只结算一次。
- `LlmService`：完成/失败/取消三选一只回调一次；一个字都没收到就失败时自动重试一次；兼容服务商回整段 JSON（非 SSE）；请求头加 `Connection: close` 规避复用死连接。

**验证**：`BUILD SUCCESSFUL` 0 error；自动签名装机；`python tools/chat_two_turn.py` 连发两轮均 6s 出内容；流式中 3s 已上屏；重启后消息仍在。

**新增工具**：`tools/chat_two_turn.py`（两轮对话回归，失败即返回非 0）。

---

## 附三：2026-11-27 底栏图标放大到 32vp + 手绘 Path 换成 SVG 资源

**起因**：真机 `uitest dumpLayout` 量出底栏图标只有 28vp（96px），小于常见 32–36vp，用户要求放大。

**改动（`pages/Index.ets`）**：图标 28→32vp；`navItem` 尺寸 78×52→80×58、圆角 26→29；图标与文字间距 2→4vp；胶囊栏 62→68 高、圆角 31→34；`ChatView` 底部留白 86→92vp（输入框仍不被遮挡）。文字保持 11fp 不动（`dumpLayout` 里 Text 节点 44px 高是行盒 13vp，不是字号）。

**顺手修掉的真 bug —— `LineIcon` 的 Path 渲染在这台机器上是坏的**：
- 原来 `Shape + viewPort(24×24)` 缩小放大：**描边**按 vp 正常缩放，**几何坐标**几乎不缩放，字形只有 ~9vp 且糊在盒子左上角。28vp 时字形 26px、32vp 时 30px（放大反而更糊），底栏小字旁边就是个深色小方块。
- 换成「自己乘 iconSize/24 换算坐标 + Path 直接给 width/height」：描边对了，几何仍被压到约 0.42 倍，还是贴左上角。
- `Path.fill(Color.Transparent)` 也无效，图标被填成实心块（放大后一眼可见）。

**最终方案**：图标改为 `resources/base/media/ic_*.svg`（8 个：chat/note/person/link/cloud/database/trash/mic，24 网格、stroke 1.8、round cap），`LineIcon` 用 `Image($r('app.media.ic_xxx')).width(iconSize).height(iconSize).objectFit(Contain).colorFilter(矩阵)` 着色。`Image` 的缩放行为稳定，任何尺寸都不会失真。

**踩坑**：`colorFilter` 4×5 矩阵的偏移列是 **0–1 归一化**，写成 `r*255` 会被钳到 1.0，整张图变纯白（图标在白色底栏上直接"消失"）。矩阵应为 `[0,0,0,0,r, 0,0,0,0,g, 0,0,0,0,b, 0,0,0,1,0]`。

**验证**：`BUILD SUCCESSFUL`；装机后 `dumpLayout` 底栏 `Image 108×108px`（=32vp）、`Text 75×44px`（11fp 未变）、图标与文字间距 14px（4vp）；截图确认三个图标均为线条空心、选中绿 `#2E5F43` / 未选中灰 `#999999`；`我的` 页四个 26vp 图标同样正常。

---

## 附四：2026-11-27 商业级视觉精修（UI 统一化）

**目标**：把「像 Demo」的细节拉到商业级，并把散落的色值/阴影/分割线收敛成一套令牌。

**1) 全局色彩**
- 主色翠绿 `#10B981`（用户气泡底、发送键、选中态、Switch）；浅底 `#ECFDF5`；浅底上的文字/图标用 `#059669`（同色系深一档，保证对比度）。
- 辅助文字全部收敛到 `#8C8C8C`，弱提示 `#B3B3B3`；`#999999 / #9A9A9A / #8A8A8A / #888888 / #6A7A5A` 清零。
- 卡片阴影统一 `radius 16 / offsetY 4 / #0A000000`（= rgba(0,0,0,0.04) 弥散）。

**2) 设置页**：卡片 16 圆角 + 弥散阴影；卡片内 `Divider` 全部移除，改 `Column({ space })` 间距；入口行改为「36×36 圆角浅底图标砖 + 实心图标（`filled: true`，19vp）+ 标题 + 副标题 + ›」，危险行用 `#FBE9E5` 底 + `#D9483B`。

**3) 聊天气泡**：18vp 圆角，靠头像的上角 4vp（AI `topLeft:4`，用户 `topRight:4`），白底配弥散阴影，去掉了原来的 1px 描边。

**4) 播放按钮**：删掉「播放 / 停止播放」文字胶囊，改成气泡右下外侧的无底色喇叭图标（`ic_speaker`，18vp，`#B3B3B3`，点一次播、再点停止）。

**5) 输入区**：白底 + `1px #E5E5E5` 描边 + 26 圆角；发送键改为 38×38 正圆 + 白色纸飞机（`ic_send`）；生成中同一位置换成粉色圆 + 实心方块停止图标。

**6) 标题**：`设置`/`记忆伙伴`/`便签` 等大标题去掉 Bold，统一 `Medium + letterSpacing 0.6~0.8`。

**新增资源**：`ic_speaker.svg`、`ic_send.svg`、`ic_stop_fill.svg`，以及实心版 `ic_chat_fill / ic_note_fill / ic_person_fill / ic_cloud_fill / ic_database_fill / ic_trash_fill`。`LineIcon` 增加 `filled` 参数切换线条/实心。

**踩坑（很重要，别再试）**
- **`ForEach` 内的 `@Builder` 不会因外部 `@State` 变化而重建**：把喇叭颜色绑到 `playingIndex` 上，点击后图标始终是灰的（换 `messages.slice()`、把播放态塞进 key 也都无效）。所以喇叭颜色固定，播放反馈靠声音本身。要在列表里做「选中态」，必须把状态放进 `@Observed` 数据对象配 `@ObjectLink`，或把该 UI 抽出 `ForEach`。
- `SpeechService.speak()` 是**立即返回**的（真正播放靠引擎回调）：不能在 `await speak()` 后立刻把 `playingIndex` 清掉，否则状态一闪而过。结束态由 `onState('')` 回收，`onError` 里也补了 `onState('')`，避免出错后状态卡住。

**回归脚本**：发送键变成图标后 `tools/chat_two_turn.py` 找不到「发送」文字，改为「输入框右侧同水平线的最右 Image」。当前结果：两轮均 6.x 秒出内容，PASS。

**验证**：`BUILD SUCCESSFUL`；装机后用 `uitest` 点击喇叭确认 TTS 真的开播（hilog 有 `hiai.tts` 音频帧）；截图确认三个页面视觉一致。

---

## 附：交接前实际执行的核验（2026-11-26 23:41–23:47）

- `assembleHap` → BUILD SUCCESSFUL 42s，0 error；确认 `LineIcon.ets` 新版 `Shape + viewPort` 可编译、三处调用方已同步 `iconSize`。
- `python tools/verify_ui.py` → 自动签名 + `hdc app install -r` 成功。
- 首次自检因冷启动竞态出现 3/6 假回归（抓到桌面/最近任务截图）；手动 `aa start` + 等 3s 后 `python tools/selfcheck.py` → 6/6 通过。
- 残留：对话页「播放」按钮 147×149px（差 2px，非严重）；`AGENTS.md` / `selfcheck.py` 两处文档与时序债务（见 §7 P0）。

---

## 附：聊天气泡溢出/字号不一致修复（2026-11-28 20:06–20:17）

**用户反馈的三张截图暴露的问题**：短气泡也被撑满整行、无上下间距；用户侧 15fp 与 AI 侧 17fp 字号不一致；带标题/列表的长 Markdown 文字跑到白色气泡外面并和下一条消息重叠；还有一条 AI 气泡下半部分全是空白。

**根因（三条）**
1. `ChatView` 的气泡自身写了 `layoutWeight(1)`，作为 `Row` 子节点会占满剩余宽度；同时其高度被父级测量牵制，导致短消息满宽、长消息内容溢出/留大片空白。
2. 用户气泡硬编码 `fontSize(15).lineHeight(22)`，AI 侧走 `AppearanceService` 的 `bodyFontSize`（默认 17），同一页出现两种字号。
3. `MarkdownView` 内 8 处 `constraintSize({ maxWidth: '100%' })`，百分比按外层容器解析成整行宽，长文冲出气泡；`ListItem` 也没有独立上下留白。

**修复**
- `ChatView`：新增外层 `Row().layoutWeight(1).justifyContent(Start/End)` 占头像之外宽度，气泡只留 `constraintSize({ maxWidth: this.bubbleWidth() })` 按内容伸缩；宽度档位相对新父容器重标为 tight 78% / normal 96% / loose 100%；用户气泡改用同一套 `bodyFontSize / bodyFont / lineHeightValue()`；`ListItem` 内层 `Column` 加 `padding({ top: 8, bottom: 8 })`；流式气泡同样改外层包裹结构。
- `MarkdownView`：删掉所有百分比 `constraintSize`，只靠父级 maxWidth + `wordBreak(BREAK_ALL)` 换行。
- `AGENTS.md`：把气泡结构、Markdown 禁令、双方字体一致、消息间距写成强制规范。
- `tools/verify_ui.py` / `tools/selfcheck.py`：hdc 自动识别当前 target 并显式传 `-t`，修复无线调试残留连接时报 `need connect-key` 导致装包失败。

**验证**：`BUILD SUCCESSFUL`（37.8s，0 error）→ 自动签名 + 装机成功 → 强制重启后自检 6/6 PASS、热区不足 0 个 → 截图 `selfcheck/chat_after_fix*.jpeg` 确认：短气泡自适应、双方字号一致、相邻气泡有间距、长 Markdown 标题/列表全部留在气泡内、原来的空白气泡恢复正常高度。

---

## 附：排版规则统一（2026-11-28 20:29–20:50）

**新问题**：长列表末尾 `Row` 被拆成 `Ro` + `w`，`o` 贴到气泡边缘；`@State` 是红色；下面两行是斜体。

**定性**
- 红色 `@State`：原文用了反引号行内代码，`MarkdownService.parseInline` 标记 `code=true`，渲染器写成 `#C0584A` + 小一号字 —— 是样式规则，不是排版错位。
- 斜体：原文用了 `*`/`_` 强调标记，渲染器按 `FontStyle.Italic` 输出 —— 同样是样式规则。
- 贴边：`wordBreak(BREAK_ALL)` 允许非 CJK 任意字符断行（所以 `Row` 被拆）；气泡 padding 与百分比 maxWidth 的参照系不一致，右侧 16vp 被吞掉。

**修复**
- `ChatView`：新增 `@State bubbleRowWidth`，外层包裹 Row 用 `onAreaChange` 回填实际宽度；新增 `textMaxWidth() = 外层宽度 × 宽度档位 − 32vp`（数值 vp，不随字号变化）。用户气泡 Text 与 AI 的 MarkdownView 都用它做数值 `constraintSize`。
- `MarkdownView`：新增 `@Prop maxWidth`；根节点和每个块级 Text 都加数值 `constraintSize`（列表/引用/代码再减标记宽度）；全部 `BREAK_ALL` 改 `BREAK_WORD`；行内代码改成与正文同色同号；`fontStyle` 固定 `FontStyle.Normal`，取消斜体。
- `tools/verify_ui.py`：修掉 hdc 参数拼接重复 HDC 路径的问题（`-t` 替换首个参数而不是再拼一次）。
- `AGENTS.md` 第七章写入新的强制排版规范。

**验证（布局树实测）**：气泡边界 `[230,1124]px`、内容边界 `[284,1070]px`，左右各留 54px = **16vp**，文字节点右端没有越过 1070px。`BUILD SUCCESSFUL`（80s，0 error）→ 签名装机 → 自检 6/6、热区 0 不足 → `selfcheck/fix2_up4.jpeg` 确认 `Row/TextInput` 整词换行、`@State` 不再红色、强调不再斜体。

---

## 附：聊天整体排版 + 头像移动缩放（2026-11-28 21:10–21:42）

**聊天排版统一**：列表左右 16vp；气泡四边 padding 16vp、统一 12vp 圆角、阴影 `radius 8 / offsetY 2`；相邻消息净间距 12vp（ListItem 内层上下各 6vp）；正文行高 1.6 倍、段落 10vp；宽度档位 72/88/100%；列表标记固定 24vp + 6vp 间距，所有 li 正文左对齐；输入区左右 16vp、与 Tab 栏留白、根容器底部 104vp 安全区；「清空」移到标题栏最右与我方头像同列。

**头像导入失败根因**：`DocumentViewPicker.select()` 返回 URI，`fs.copyFile(uri, dest)` 报 `13900002 No such file or directory`。修法：`fs.open(uri, READ_ONLY)` 拿 FD 后 `fs.copyFile(fd, dest)`。第二个坑：`Image` 加载沙箱绝对路径渲染为空（裁剪页全黑），必须加 `file://` 前缀，统一走 `AvatarService.displayUri()`（ChatView 两侧头像同步修复）。

**移动缩放裁剪页**：新增 `components/AvatarCropView.ets`，圆形裁剪框 + `Canvas` 遮罩（颜色必须 `rgba(0,0,0,0.6)`，8 位十六进制 `#99000000` 会回退成不透明黑）+ `GestureGroup(Parallel, PanGesture, PinchGesture)` 拖动/缩放 + 边界钳制；点完成按预览参数反推原图裁剪区，`pixelMap.crop` → 缩放 256×256 → `ImagePacker` 打包 JPEG → 写沙箱并持久化。AvatarSettingsView 的头像行改成独立 `@Component + @Prop`，修掉 `@Builder` 按值传参导致导入成功后仍显示默认占位的问题。

**验证**：`BUILD SUCCESSFUL`；自检 6/6、热区 0 不足；真机走完「我的头像」和「AI 头像」两次导入 + 拖动 + 完成，设置页两行都显示本地图片和「恢复/更换」；聊天页左右两侧头像都显示为图片。`selfcheck/avatar_crop_final.jpeg`、`avatar_both_final.jpeg`、`chat_both_avatars.jpeg`、`chat_list_final.jpeg` 留档。

---

## 附：气泡对称 / 记忆卡片 / 对话参数 / 昵称语义（2026-11-29 第二轮）

**用户提的四件事**
1. AI 气泡字数少时可以比机主窄，字多时**宽度必须和机主一致**；左边 AI 头像与右边操作按钮要对称。
2. 「我的记忆」卡片高度与便签一致、超出截断、点开看全文，并且**允许编辑保存**，风格与便签统一。
3. 「API 的思考强度去哪了」——温度要带解释，低/中/高/Max 各对应多少。
4. 昵称语义澄清（我的昵称 = AI 对我的称呼，AI 昵称 = 它的自称），加一个「写入记忆」按钮。

**根因 / 做法**
- **气泡不对称**：一行消息里 AI 侧占「头像 40 + 操作键 44 + 两个 12 间距」共 140vp，机主侧只有 `40 + 12`，于是两侧可用宽度差 56vp，长回复自然比机主气泡窄。修法是在操作键后插一个 `Row().width(44).height(1)`，只在 `role === 'user'` 时 `Visible`（`Visibility.None` 不占位），流式气泡同样补一格。两侧 maxWidth 完全相等，短消息仍按内容收缩。
- **记忆卡片**：照 `NotesView.noteCard` 抄结构（padding 14 / 圆角 16 / 阴影 16 / 标题行 44 / 正文 13fp · maxLines 3 · lineHeight 20），高度天然等于便签卡。点标题或正文进「编辑记忆」子页（TextArea 全文 + 保存 + 删除），`MemoryService.updateMemory()` 只改 `content/object` 并做时间归一化。
- **对话参数**：之前这个工程**根本没有**温度/思考强度设置，`temperature` 是 `ConfigService` 里写死的 0.7、没有入口。新增 `ChatParamService` + `ChatParamSettingsView`，入口在「我的 → 对话参数」。四档固定映射：低 0.2 / 中 0.7 / 高 1.0 / Max 1.4，每档界面都标出温度值；滑杆 0~2 步进 0.1，离开档位值显示「自定义」，并给出「现在这档」的人话解释。改的是 `ConfigService.temperature`，LlmService 下一句就生效。**没有**偷偷塞 `reasoning_effort`（多数兼容服务商不认，会 400）。记忆抽取仍固定 0.1。
- **昵称**：`DEFAULT_MY_NAME` 改为「你」（旧值「我」在读配置时自动升级），`LlmService.buildSystemPrompt()` 注入「你自称 X / 称呼用户为 Y」，否则昵称只改了标题、模型照旧喊"用户"。`AvatarService.cachedNames` 同步缓存供提示词同步读取。新增「写入记忆」按钮：先清上一版称呼记忆再写两条 profile。

**验证**：`BUILD SUCCESSFUL`（0 error）。本轮按用户要求只保证编译通过，未再跑真机自检。

---

## 附：时间词全集 / 编辑上限 / 框内滚动（2026-11-29 第三轮）

1. **聊天空态**去掉「输入 / 查看全部命令」——命令只有「直接发在输入框」这一条路径，那行字点不动，删掉。
2. **`TimeNormalizer` 重写**为 12 步有序处理：日词 → 周前缀+星期几 → 周末 → 单独的周 → 裸周X → 月（先吃掉「下个月15号」）→ 年 → N 天后/周后/月后/年后（含半年后、半个月后）→ 中文数字小时 → 时段+N点（含半点）→ 裸时段补代表时刻 → 日期与小时合并。
   - 三个踩过的坑：周末的输出里不能带「周六」（会被裸周X再替换一次，出现「2026年11月28日（2026年11月28日）」）；「一点」只有跟在时段词后才当小时（否则「早一点」→「早1点」）；裸时段只补文本不造时间戳（防习惯被当成当天事件）。
   - 验证方式：复制成 `.ts`，`node --experimental-strip-types` 直接跑（Node 22 原生擦除类型，无需 tsc）。
3. **上限**（UI 计数 + 服务层校验双保险）：便签标题 120 / 正文 30000；记忆单条 15000（`MEMORY_CONTENT_MAX`）；对话「记住…」单段 8000、原文一次 30000。
4. **长文本编辑**：两个编辑页都断开外层 Scroll，TextArea `layoutWeight(1)` 吃掉剩余高度、框内滚动；记忆编辑新增 `memoryEditor()` @Builder，由 `panel === 'add' | 'memoryEdit'` 分流。

验证：`BUILD SUCCESSFUL`，已装机（未跑自检）。

---

## 附：便签 / 我的记忆 降噪（2026-11-29 第四轮）

- 便签顶栏去容器：`+ 新建` 改实心 `#10B981`+白字；搜索只留 22vp 绿图标（44x44 热区，无白底无阴影）；「全部便签」去白胶囊；整行不再画分隔线。
- 便签卡：置顶 = 11fp 浅灰字（无背景），星标 = 20fp 星形（去黄/灰圆底），两者 `space 2` 紧贴右上；正文 `#666666` / 2 行截断 / 距标题 8vp；padding 16、卡间距 12。
- 记忆卡：左「类型(主色 Medium) + 命中 N 次(11fp 浅灰, ml 8)」，右「编辑 / 删除」常态 `#888888`，靠 `stateStyles({ pressed: { .fontColor(...) } })` 按下才染色（ArkUI 无 hover）；正文 `#333333` / 行高 `uiFont(21)`（≈1.6）/ 距头部 12vp；padding 16、间距 12。
- 顶部提示条 `height(52) + alignItems(Center)` 保证左右绝对居中。
- 悬浮导航 `margin bottom 24`（避开手势条），便签列表底部 padding 112。
- ArkUI 对照：`-webkit-line-clamp` → `maxLines(n)+textOverflow(Ellipsis)`；`margin-bottom` → `margin`/`space`；`bottom:24px` → `margin({ bottom: 24 })`。

编译 `BUILD SUCCESSFUL`，已装机（未跑自检）。

---

## 附：设置分组 / 子页让开导航 / 气泡放大（2026-11-29 第五轮）

1. **「我的」按功能分组**：对话与模型 / 记忆与数据 / 个性化 / 危险操作，每组一个浅灰小节标题 + 白卡（`groupLabel()`）。
2. **整页覆盖的子页被底部导航压住**：便签编辑页、记忆新增/编辑页内容容器 `padding bottom 16 → 100`（导航 68 + 下边距 24）。导航是 `Index` 的浮层，z 序永远在子页之上，只能靠留白避让。
3. **聊天气泡放大**：
   - 朗读 / 复制两个操作键从「气泡右侧一列」挪到「气泡下面一行」（34×30、图标 16/15），不再挤占气泡宽度 → 去掉原来的 44vp 对称占位。
   - 气泡最大宽度改为 `listWidth × 75%`（`bubbleMaxWidth()`，上限 300vp），`listWidth` 由 List `onAreaChange` 实测；正文 `maxWidth = 气泡宽 - 32`。旧的「剩余行宽 × 88%」实际只有 50% 出头，正是"气泡太小"的根因。
   - 内边距 12 / 16、圆角 18、列表左右 12vp、相邻气泡 16vp（每条 `padding top/bottom 8`）。
   - 宽度档位 `bodyWidth` 语义改为「占屏宽百分比」，默认 88 → 75，键换 `bubbleWidthPct` 并写迁移（旧值 × 75/88）。
4. **对话排版作用于便签与记忆**：新增 `AppearanceService.bodySize / bodyLine / bodyFamily`，气泡、便签卡片正文、便签编辑器、记忆卡片正文、记忆编辑器统一取这套值。行距是 `lineHeight`，只影响折行后的行间，单行消息看不出差异属正常。

编译 `BUILD SUCCESSFUL`（0 error），已 `python tools/verify_ui.py` 装机启动，未跑自检。

---

## 附：AI 回复行距失效（2026-11-29 第六轮）

- 现象：外观设置里调「行距」，我方气泡、便签正文、记忆正文都跟着变，**只有 AI 回复不动**；字号 / 段间距 / 宽度都正常。
- 根因：数据链路没问题（`AppearanceService.bodyLine` → `ChatView.lineHeightValue()` → `MarkdownView.lineHeight`）。AI 回复走 `MarkdownView`，正文是 `Text() { Span(...) }`；**`Text` 下挂 `Span` 子组件时，`Text.lineHeight` 会被每个 `Span` 按自身字号算出的默认行高吃掉**，只有 `Span.lineHeight` 生效。纯 `Text(text)` 的我方气泡/便签/记忆自然不受影响。
- 修法：`MarkdownView.spansView()` 增加 `lhValue` 形参，给每个 `Span` 补 `.lineHeight(lhValue)`；`Text` 上的 `lineHeight` 保留（两处同值，谁生效都一致）。列表标记 `Text(marker)` 也补行高，避免标记与正文错位。
- 顺带：标题行高原来写死 `lh + 2`，行距调到 1.2 时会小于标题字号而裁字 → 抽出 `headingSize(level)` / `headingLh(level)`，标题行高取 `max(lh + 2, 标题字号 + 6)`。
- 教训：**ArkUI 里凡是 `Text` 里套 `Span` 的地方，行距必须写在 `Span` 上**，别指望 `Text` 的那一行。
- 编译 `BUILD SUCCESSFUL`，已装机（未跑自检）。

---

## 附：气泡宽度上限与长消息满宽（2026-11-29 第七轮）

- 现状数字：`bodyWidth` 默认 75%，值是「占聊天列表可用宽度的百分比」。手机 1260px（≈388vp）时列表宽 ≈364vp，75% ≈273vp，减左右 padding 32 → 正文 ≈241vp（17fp 一行约 14 字）。
- 为什么以前拉到 75% 以上没感觉：`bubbleMaxWidth()` 里有个写死的 `Math.min(300, ...)` 上限，80% 以上全被它吃掉。
- 天花板在哪：气泡左边是头像 40 + 间距 8 = 48vp，`列表宽 − 48` 才是物理上限（≈86%）。所以档位上限从 90 收到 **85**，消掉 5% 的死区；`clampWidth` 仍按 5% 取整。
- 长消息满宽：新增 `LONG_MESSAGE_CHARS = 80`，超过 80 字的气泡直接吃满 `列表宽 − 48`，短句仍按档位收缩。文字宽 241 → 284vp（+18%），长回复少一到两行，"被拉成细长条"的观感问题从根上缓解。
- 调用点：`bubbleMaxWidth(chars)` / `textMaxWidth(chars)` 带字数参数，AI 气泡、我方气泡、流式气泡、`MarkdownView.maxWidth` 四处同步；「正在思考…」占位传 0（按档位）。
- 编译 `BUILD SUCCESSFUL`，已装机（未跑自检）。

---

## 附：头像入气泡 / 气泡贴边满宽（2026-11-29 第八轮）

- 需求：文字会有一小半跑到气泡外；把头像挪进气泡内、统一靠左，气泡左右贴屏幕边缘，尽量多显示内容。
- **溢出根因**：气泡走 `constraintSize({maxWidth})`（最大值约束），正文又传另一套数字，两层最大值对不上时文字按上层宽度排版并溢出。修法是让宽度「确定」：气泡 `width('100%')`，正文列 `layoutWeight(1)`，Text 再按数值兜一层。
- 新骨架（AI / 我方共用，完全对称）：
  ```
  Row (100%, padding 12/14/10/12, radius 18, 背景色区分角色)
   ├─ 头像 32×32（气泡内部，flexShrink 0，margin right 10、top 1）
   └─ 正文列 layoutWeight(1)：MarkdownView / Text
  ```
  列表左右外边距 `BUBBLE_MARGIN = 8`，朗读/复制键在气泡下方、`margin left 54`（= 内边距 12 + 头像 42）与正文左边缘对齐。
- 正文宽 `bubbleTextWidth() = 列表宽 − 88`（16 外边距 + 26 内边距 + 42 头像列 + 4 兜底）。列表宽 364 时正文 ≈276vp，比上一版 241 多 15%；气泡 348vp ≈ 屏宽 90%。
- **「气泡宽度」档位取消**：气泡固定满宽，`bodyWidth` 不再参与布局（字段与持久化保留，避免配置读取出错），外观页删掉该 StepperRow 与 `stepWidth()`，页脚说明同步改写。
- 角色区分从「左右站位」改为「底色」：AI 白底 + `#333`，我方 `#CBE7D9→#8FBFB0` 渐变 + `#22332B`。
- 真机截图核对：头像完整在气泡内、与正文无重叠；文字右缘未越界；气泡两侧距屏幕各约 8vp。
- 编译 `BUILD SUCCESSFUL`，已装机（未跑自检）。

---

## 附：气泡随内容收缩 + 头像改头部行（2026-11-29 第九轮）

- 需求：气泡不要强制满屏 —— 短句随文字收缩，长句撑到「距屏幕边缘留白」处换行；头像那一列不该空着，除了头像块以外全部显示文字。
- **做法（头部行）**：气泡 = `Column{ 头部行(头像 24 + 昵称 11fp) → 正文 }`，正文从第二行起吃满气泡宽度。
  - 为什么不做「文字绕排」：ArkUI 没有 CSS `float`，Text/Span/ImageSpan 都不支持元素绕排；要按行截断文本再拼两段 Text 才能模拟，会切断 Markdown 行内样式、流式输出每帧都要重算，得不偿失。头部行是唯一不掉链子的等价方案。
  - 我方气泡标签固定写「我」：`myName` 是「AI 对我的称呼」，可能是「九天十地八荒…」这种长名号，当自己的标签又长又怪（实测会把气泡撑到满宽）。
- **宽度**：`bubbleMaxWidth() = 列表宽 − 16×2`，`bubbleTextWidth() = 气泡宽 − 14×2 − 6`。列表左右 16vp → 长消息两侧各一道留白；气泡自身 wrapContent，短句自然收缩。`bodyWidth` 彻底不参与布局，外观页已无该项。
- 坑：消息条目外层 `Column` 默认 cross-axis 居中，短气泡会被摆到屏幕正中 —— 必须 `.alignItems(HorizontalAlign.Start)`。
- 常量：`BUBBLE_AVATAR=24`、`BUBBLE_AVATAR_GAP=6`、`BUBBLE_MARGIN=16`、`BUBBLE_PAD_X=14`、`TEXT_SLACK=6`（粗体比测量值宽，兜 6vp 防半个字出界）。
- 编译 `BUILD SUCCESSFUL`，已装机；截图核对：短气泡收缩靠左、长气泡两侧留白、头像头部行正常、图标与气泡左缘对齐、无溢出。

---

## 附：上架前静态体检（AppAnalyzer / CodeLinter，2026-11-29）

- AppAnalyzer = DevEco Studio 的体检面板，静态引擎是 CodeLinter，可以用 `plugins/codelinter/run/index.js` 命令行跑同一套规则（用法见 AGENTS.md 第十四章）。真机性能/功耗那部分 CLI 覆盖不了。
- 新增项目根 `code-linter.json5`（correctness / performance / security / compatibility / typescript-eslint 的 recommended），`state-variable-usage-in-ui-format-check` 降级为 warn（@StorageLink+@Watch 版本号变量本来就该这样写）。
- 修掉 4 类真实问题：
  1. `MemoryDb.ready()` 的 `async/await` → 直接 return Promise（await-thenable 误判，且少一次微任务）。
  2. `MemoryPolicy` 弃用 `util.TextEncoder` → 手写 `utf8Bytes()`：UTF-8 三档宽度 + 代理对按 4 字节，零分配。
  3. `ProviderSettingsView` 的全局 `promptAction.showToast` → `this.getUIContext().getPromptAction()`。
  4. `AppDialog` 的 `.clip(true)` 去掉（clip(boolean) 已废弃；卡片内没有带背景的子节点，不裁剪也不会溢出圆角）。
  5. 另删掉 ChatView 里已不再使用的 `@State myName`。
- 给聊天页 5 个图标按钮补了 `accessibilityRole + accessibilityText`（清空 / 朗读 / 复制 / 停止 / 发送）。
- 结果：recommended 规则集 **error 0**，warn 28（14 条 @Builder 误报 + 10 条 @Watch 版本号 + 3 条枚举注释 + 1 条高频日志）；`all` 规则集 suggestion 148（其中无障碍标签 126 条）。
- 遗留 1 条 `deprecate-api-check` 定位在 ChatView，报告的 line/column 错位（AppDialog 同规则实测偏了 57 行），未能确认具体 API，需要在 IDE 面板里点开看。
- 编译 `BUILD SUCCESSFUL`，已装机（未跑自检）。

---

## 附：代码来源核对（2026-11-29）

用户问「哪些代码是抄来的」，并给出 QQ 桥仓库链接 `https://github.com/cheesehaqi/dsh-qq-onebot-bridge#readme`。

### 结论：仓库链接对，README 里的出处标注错
- 仓库确实是 DSH-QQ-Bridge-Offline，`v0.8.0` 标签存在（sha `1c5b414…`）。
- 但 README 原写的 `plugin/lib/local-memory.mjs` **在该仓库 main 和 v0.8.0 里都不存在**，整个仓库 168/200 个文件中没有任何路径含 `memory` / `local` / `plugin`。
- 该仓库自己的 README 第 475–477 行明确写：人设、偏好、群规则等「灵魂」记忆由**另一个插件 dsh-mnemon** 的 `~/.mnemon/runtime/USER.md` + `MEMORY.md` 注入，本插件只负责功能。
- 它真实的记忆实现在 `lib/bridge.js` 的 `#recordMemory` / `#clearMemory`：把最近 N 轮对话写进 `cwd/qq-memory/<key>.json` 滚动窗口，`memoryMaxEntries` 默认 30。**没有** token 预算裁剪、中文 2-gram 召回、抽取式摘要、prompt 注入防护——即本项目 MemoryMate 的核心记忆算法不是从它移植的。
- 作者 `cheesehaqi` 公开仓库只有 2 个，没有 dsh-mnemon，无法从该账号追溯。
- 因此 README 第 11 行与文件树里「← DSH 插件」「摘取自 Cube Chat」的标注已撤销，改为「本项目独立实现」。

### Cube Chat 核对
- 仓库本身是 HarmonyOS ArkTS 项目，不是 README 原写的 Node.js。
- 抽查了 7 个关键文件（AIApiService 169KB、ChatViewModel 173KB、HttpService、AITaskService、ChatMessagePartsHelper、DisplaySyncTypewriter、SendCancellationSignal），与本地 43 个源码文件做逐行归一化比对，**连续 5 行以上相同块 0 处**。
- 完整 tarball 因网络超时未拉全，所以这不是穷尽证明；但现有证据不支持「摘取自 Cube Chat」。

### 项目内部真正的复制粘贴（自复制，非外部抄袭）
| 位置 | 重复内容 | 规模 |
|---|---|---|
| `AppearanceSettingsView.ets:14-46` ↔ `VoiceSettingsView.ets:8-41` | `SegmentedControl` / `VoiceSegment` 分段选择器，仅改名 | 28 行 |
| `AppearanceSettingsView.ets:110-118` ↔ `VoiceSettingsView.ets:46-54` | `OptionRow` 的 @Prop 声明与结构 | 8 行 |
| `CommandHelpView.ets:21-31` ↔ `VoiceSettingsView.ets:253-263` | `sectionTitle()` / `sep()` 两个 @Builder | 11 行 |
| `AppearanceSettingsView.ets:375-384` ↔ `VoiceSettingsView.ets:260-269` | 同上两个 @Builder 的另一份拷贝 | 8 行 |
| `NotesView.ets:81-86` ↔ `SettingsView.ets:82-87` | `reloadHeaderTop()` 完整函数 | 6 行 |
| 其余 `NotesView`↔`SettingsView`、`ChatView`↔前两者 | 状态声明/回调小块 | 各 6 行 |

这些是本项目内自己复制的代码，属于维护问题（改一处漏一处），不涉及第三方版权。注意抽公共代码时不能用 @Builder（按值传参不刷新），必须做成 @Component。

---

## 附：代码来源核对（2026-11-29）

用户问「哪些代码是抄来的」，并给出 QQ 桥仓库链接 `https://github.com/cheesehaqi/dsh-qq-onebot-bridge#readme`。

### 结论：仓库链接对，README 里的出处标注错
- 仓库确实是 DSH-QQ-Bridge-Offline，`v0.8.0` 标签存在（sha `1c5b414…`）。
- 但 README 原写的 `plugin/lib/local-memory.mjs` **在该仓库 main 和 v0.8.0 里都不存在**，整个仓库 168/200 个文件中没有任何路径含 `memory` / `local` / `plugin`。
- 该仓库自己的 README 第 475–477 行明确写：人设、偏好、群规则等「灵魂」记忆由**另一个插件 dsh-mnemon** 的 `~/.mnemon/runtime/USER.md` + `MEMORY.md` 注入，本插件只负责功能。
- 它真实的记忆实现在 `lib/bridge.js` 的 `#recordMemory` / `#clearMemory`：把最近 N 轮对话写进 `cwd/qq-memory/<key>.json` 滚动窗口，`memoryMaxEntries` 默认 30。**没有** token 预算裁剪、中文 2-gram 召回、抽取式摘要、prompt 注入防护——即本项目 MemoryMate 的核心记忆算法不是从它移植的。
- 作者 `cheesehaqi` 公开仓库只有 2 个，没有 dsh-mnemon，无法从该账号追溯。
- 因此 README 第 11 行与文件树里「← DSH 插件」「摘取自 Cube Chat」的标注已撤销，改为「本项目独立实现」。

### Cube Chat 核对
- 仓库本身是 HarmonyOS ArkTS 项目，不是 README 原写的 Node.js。
- 抽查了 7 个关键文件（AIApiService 169KB、ChatViewModel 173KB、HttpService、AITaskService、ChatMessagePartsHelper、DisplaySyncTypewriter、SendCancellationSignal），与本地 43 个源码文件做逐行归一化比对，**连续 5 行以上相同块 0 处**。
- 完整 tarball 因网络超时未拉全，所以这不是穷尽证明；但现有证据不支持「摘取自 Cube Chat」。

### 项目内部真正的复制粘贴（自复制，非外部抄袭）
| 位置 | 重复内容 | 规模 |
|---|---|---|
| `AppearanceSettingsView.ets:14-46` ↔ `VoiceSettingsView.ets:8-41` | `SegmentedControl` / `VoiceSegment` 分段选择器，仅改名 | 28 行 |
| `AppearanceSettingsView.ets:110-118` ↔ `VoiceSettingsView.ets:46-54` | `OptionRow` 的 @Prop 声明与结构 | 8 行 |
| `CommandHelpView.ets:21-31` ↔ `VoiceSettingsView.ets:253-263` | `sectionTitle()` / `sep()` 两个 @Builder | 11 行 |
| `AppearanceSettingsView.ets:375-384` ↔ `VoiceSettingsView.ets:260-269` | 同上两个 @Builder 的另一份拷贝 | 8 行 |
| `NotesView.ets:81-86` ↔ `SettingsView.ets:82-87` | `reloadHeaderTop()` 完整函数 | 6 行 |
| 其余 `NotesView`↔`SettingsView`、`ChatView`↔前两者 | 状态声明/回调小块 | 各 6 行 |

这些是本项目内自己复制的代码，属于维护问题（改一处漏一处），不涉及第三方版权。注意抽公共代码时不能用 @Builder（按值传参不刷新），必须做成 @Component。

---

## 附：代码来源核对（补正，2026-11-29 20:00）

- 上一条「代码来源核对」中撤销 DSH 出处的结论**是错的**：当时查错了仓库（同名上游 `cheesehaqi/dsh-qq-onebot-bridge`，其 v0.8.0 确实没有该文件）。
- 用户给出的正确来源是 **https://github.com/Akillll-DuoHe/voice-grafting** —— 仓库自述「源码维护仓：两个离线包的干净源码、安装入口、文档与测试」，MIT，653 个文件。
- `packages/qq-bridge/plugin/lib/local-memory.mjs` **确实存在**；`shared/local-memory.mjs` 与 `packages/voice/plugin/src/local-memory.mjs` 是同内容副本（均 10113 字节）。README 原写的 `plugin/lib/local-memory.mjs` 只是省略了 `packages/qq-bridge/` 前缀，出处标注本身成立。
- 许可证：插件目录 `LICENSE` = MIT / Copyright (c) 2026 dsh-qq-onebot-bridge contributors；仓库根 `LICENSE` = MIT / Copyright (c) 2026 DSH Local Voice contributors。
- 逐行比对出的「直接搬过来」清单：
  - `MemoryPolicy.ets:22-32` 九项预算默认值与上游 `memoryDefaults` 完全一致（12000 / 3000 / 2200 / 600 / 700 / 24 / 90 / 8 / 4）。
  - `MemoryPolicy.ets:77-84` `trim()` 与上游 `trimTokens` 逐行等价（超预算就截到前 90%，循环）。
  - `MemoryPolicy.ets:86-90` 噪声词正则逐字照搬；上游 `norm()` 的 NFKC 归一化去掉了。
  - `MemoryPolicy.ets:92-116` 中文 2-gram 滑窗 + `slice(0,24)` 照搬，正则改为 `\u4e00-\u9fa5`。
  - `MemoryPolicy.ets:118-164` 预算裁剪常量照搬：`left < 30` / `Math.min(250, left - 20)` / `estimate + 20` / 上限 8 条。
  - `ExtractiveSummary.ets:36-67` 与上游 `summarize()` 逐行等价，`kind: 'extractive-user-topic-summary'` 原样保留。
  - `MemoryService.ets:130` 记忆列表正则逐字照搬；「记住…」正则是在上游基础上扩展的。
  - `estimateTokens` 算法照搬但实现改为手写 `utf8Bytes()`（规避废弃 API）；上游 SQLite 表结构 / 会话轮换 / usage 观测未移植。
- 处置：新增 `THIRD_PARTY_LICENSES.md`（MIT 全文 + 版权方 + 移植清单），README 第 11 行与文件树注释改回正确出处，不再声称「未逐行复制」。
- Cube Chat 部分维持原判断：抽查 7 个关键文件未见 5 行以上相同块，按「本项目实现」表述；完整 tarball 因网络超时未穷尽。

---

## 附：开源许可页 / 公共控件合并 / 无障碍第一批（2026-11-29）

- **开源许可**：新增 `rawfile/THIRD_PARTY_LICENSES.md` 与 `LicenseView.ets`；设置页「关于」分组加「开源许可」入口（`panel='license'`）。真机 dumpLayout 已确认入口朗读为「开源许可, 第三方代码 · MIT 许可证全文」，页面含 DSH、Cube Chat 两段 MIT 全文。
- **去重**：抽 `SettingsKit.ets`（SegmentedControl / OptionRow / SettingsSectionTitle / SettingsDivider），外观、音色、命令速查三页不再各存一份；`AppearanceService.headerTopOf/applyHeaderTop` 收口标题栏 28vp。重复块 9 → 4（剩余为 @State 与弹窗配置）。
- **无障碍第一批**：ChatView 4→0、AppDialog 2→0。关键坑：该规则只认 `accessibilityRole`，`accessibilityLevel('no')` 单独写不消警；气泡用 `group+role TEXT+level yes+text` 合并朗读，容器用 level no，输入框/麦克风/发送/停止/朗读/复制均有动作+对象。
- 全量 all 规则 145 条（新增入口与 SettingRow 实例展开所致）；SettingsView 52 条留第二批，NotesView 32、Index 22 第三批。
- 编译 `BUILD SUCCESSFUL`，已签名安装冷启（设备重连 `192.168.0.108:40425` 后成功）。

### 设置页二次打磨（2026-11-29 晚）

- **副标题统一单行**：10 条全部压到 ~10 字（服务商「多服务商切换」、外观「主题 · 字体 · 排版」、头像「头像与昵称」、记忆「共 N 条」、许可「MIT 许可证全文」、清空「对话记录一并清除」等）。`SettingRow` 内 `maxLines(1)+Ellipsis` 兜底，箭头因此与标题同行。
- **外观设置换图标**：新增 `media/ic_palette.svg`（圆环 + 4 颜料点 + 拇指孔，孔径内收 1vp 不与外环粘连），`LineIcon` 注册 `palette`；不再和「服务商管理」共用 `link`。
- **关于分组加版本号**：新增 `InfoRow`（只读、无箭头），值取 `bundleManager.getBundleInfoForSelfSync(...).versionName`，来源 `AppScope/app.json5`（1.0.0）。读屏「版本号，1.0.0」。
- 真机截图核对：所有副标题单行未截断、箭头对齐、版本号 1.0.0 正常；CodeLinter 0 error（仅剩 `avoid-overusing-custom-component` / `state-variable-usage-in-ui-format-check` 两类已知 warn，共 29 条）。

### 对话参数落地核查（2026-11-29 晚）

- 结论：温度链路本来就是通的（UI → ChatParamService → ConfigService → LlmService.buildBody），但用户当前模型 **deepseek-flash 是思考型，服务端忽略 temperature** —— 代码发了，实际无效，观感就是"摆设"。
- 修复：新增 `ModelCapability.ets`；`buildBody()` 改为「普通模型发 temperature / 思考型发 reasoning_effort（low|medium|high|max）/ 都不吃就都不发」，三处请求体统一走它。
- 界面：档位徽标随模型切换（温度 0.2 ↔ 推理 low）；温度滑杆在思考型模型上不渲染，改成映射说明；底部加一行生效状态（绿点/橙点）。
- 实测：`chat_two_turn.py` 两轮 PASS（6.3s/6.3s）；hilog 显示 `reasoning_effort=medium`（对话）与 `low`（抽取），无 400。
- 顺手修：`chat_two_turn.py` 的设备地址改为自动探测，不再写死失效 IP。

### 「命中 0 次」根因修复（2026-11-29 晚）

- 根因：计数只在 `MemoryDao.recall()` 自增，而它用整句 LIKE（中文长句几乎不可能原样命中）；且 `recall()` 的结果当时压根没进 prompt（`memorySection` 优先后 `profile/recalled` 被忽略）。真正进 prompt 的 `listAll(12)` 不计任何数。
- 改法：`recall()` 换成 2-gram 词元检索 + 内存打分（只读不自增）；新增 `bumpAccessMany()`；`buildContextSection()` 返回 `{ text, used }`，在预算裁剪之后统一结算，并新增 `[相关记忆 · 关键词命中]` 段让关键词召回真正进 prompt。
- 界面：`命中 N 次` → `用到 N 次` / `还没用到`。
- ChatView 不再重复调 `recallForChat()`，气泡条直接用 `ctx.used`（显示的 = 发出去的）。
- 验证：真机两轮 → 3 条全部「用到 2 次」；重装再两轮 → 「用到 4 次」；hilog 见「记忆段：3 条进上下文」。

### 便签页交互 + 分类弹层重做（2026-11-29 晚）

- 便签卡片：点正文也能进编辑（之前只有标题可点）；回收站分类仍只给恢复/删除。
- 分类菜单从「内联挤在标题下」改成「遮罩 + 浮层卡片」：淡遮罩点击收起、阴影加强、距标题 6vp、行高 44、加分割线、`Scroll` 限高 460 内部滚动。
- 图标：新增 `ic_list` / `ic_star` / `ic_folder` 三个线性图标，替换 ▤ / ★ / ⌫ / □ 字形。
- 修坑：`calc(100% - 36px)` 的 px 是物理像素（≈12vp），卡片超宽被裁 → 改 `width('100%') + padding`。
- 我的记忆正文 3 行 → 2 行。
- 验证：正文点击进编辑页；弹层左右留白对称、点空白收起、新建文件夹输入框可展开；临时把限高改 150 验证内部滚动可用后恢复 460。

### MemoAI 改名 + 关于页 + 空态指引（2026-11-29 夜）

- 应用名改 **MemoAI**（AppScope/entry 的 string.json + 设置页页脚 + system prompt）；bundleName 不动。
- 新增 `components/AboutView.ets`：机器人品牌头 + 版本胶囊 + 开源许可 / 开源仓库两行；仓库行用 `startAbility(viewData+browsable)` 拉起系统浏览器（真机实测直接打开 GitHub 仓库页）。
- 「关于」分组收成一行 `关于 / MemoAI`；`licenseFrom` 保证许可页返回回到「关于」。
- 空态改成 3 条操作指引；未配 Key 时「去配置」直达服务商页（`navTab` + `settingsPanel` 两个 StorageLink 消费即清）；配好显示灰色「已配置」。加 `historyLoaded` 门闩消除冷启闪空态。
- 应用图标换成机器人：新增 `ic_robot.svg`（线性 24）、`ic_robot_hero.svg`（彩色 96），`app_icon.png` 用 PIL 按同一造型重绘 1024×1024（淡薄荷渐变底 + 墨绿描边 + 白色脸），桌面实测清晰。
- 已知遗留：`ic_*_fill.svg` 这类纯填充图标 colorFilter 不生效、渲染成黑色，新界面统一改用线性图标。
- 修正：空态 Key 状态改用 `ProviderDao.getEnabled()`（`ConfigService.isConfigured()` 是旧单服务商字段，会误报未配置）。
