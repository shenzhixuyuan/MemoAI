# MemoryMate 项目开发规范（供 AI 代理遵循）

本文件是**项目级硬约束**。任何 UI 改动、新增页面或组件，必须先读本文件再动手。
技术栈：HarmonyOS API 26 / DevEco Studio 26 / Stage 模型 / ArkTS 严格模式。

---

## 一、设计令牌（Design Tokens）——唯一色板，禁止自造相近色

### 颜色
| 用途 | 色值 | 说明 |
|---|---|---|
| 页面底色 | `#F5F7F6` | 三个主页面统一，让白色卡片浮起来 |
| 卡片 / 气泡背景 | `#FFFFFF` | 纯白，圆角 16 + 弥散阴影 |
| 输入框背景 | `#FFFFFF` | 白底 + `1px #E5E5E5` 描边（不再用灰底） |
| 输入框描边 | `#E5E5E5` | 极淡，只做轮廓暗示 |
| 主色（翠绿） | `#10B981` | 用户气泡底、发送按钮、选中态、开关 |
| 主色深（文字/图标） | `#059669` | 浅底上的绿色文字与图标，保证可读性 |
| 主色浅底 | `#ECFDF5` | Chip / 选中导航底 / 图标砖底 |
| 中性文字 | `#232323` / `#1A1A1A` | 正文 / 大标题 |
| 辅助文字（统一） | `#8C8C8C` | 副标题、未选中态、占位提示、说明 |
| 弱提示 / 脚注 | `#B3B3B3` | 页脚、计数、喇叭等次级图标 |
| 危险色 | `#D9483B`（弹窗按钮）/ `#C0584A`（辅助文字） | 删除、清空、停止 |
| 危险浅底 | `#FBE9E5` | 危险态胶囊底、停止按钮底 |
| 阴影 | `#0A000000` | 即 rgba(0,0,0,0.04) 弥散阴影 |

> 新代码一律从上表取色。灰色只允许 `#8C8C8C`（辅助）与 `#B3B3B3`（弱提示）两级，不要再出现 `#999999`/`#9A9A9A`/`#AAAAAA` 这类近义灰。

### 圆角与阴影
- 内容卡片 / 页面区块：`borderRadius(16)` + `.shadow({ radius: 16, color: '#0A000000', offsetY: 4 })`（弥散、几乎无边界）
- 聊天气泡：**18**，靠近头像的那个上角 **4** —— AI 气泡 `{ topLeft: 4, topRight: 18, bottomLeft: 18, bottomRight: 18 }`，用户气泡 `{ topLeft: 18, topRight: 4, bottomLeft: 18, bottomRight: 18 }`
- 输入框 / 文本域：`borderRadius(10)`（搜索条等胶囊输入用高度一半）
- 胶囊标签（Chip）、主按钮：高度一半（18~19）
- 圆形头像 / 圆形按钮：高度一半（发送键 38×38 → 19）
- 底部悬浮导航：`borderRadius(34)`，导航项选中态 `borderRadius(29)`

### 字号
- 页面大标题：20~22 / **Medium + letterSpacing 0.6~0.8**（禁止 Bold，显得太"喊"）
- 子页标题：18 / Medium + letterSpacing 0.6
- 卡片主文字：14~15 / Medium
- 副标题 / 脚注：11~12 / Normal

### 间距
- 页面左右内边距：16（设置页 20）
- 卡片内边距：14~16
- 卡片间距：12~14

---

## 二、组件规范（必须遵守）

1. **背景与卡片**：页面底色 `#F5F7F6`；所有内容必须包在纯白圆角卡片中（`borderRadius: 16` + 微弱 shadow）。禁止内容裸贴在页面底色上。
2. **输入框**：所有 `TextInput` / `TextArea` 一律 **白底 `#FFFFFF` + `1px #E5E5E5` 描边 + `borderRadius(10)`**，带左右内边距 `padding({ left: 12, right: 12 })`。禁止灰底方块、禁止底部横线。
2.1 **发送键**：正圆（38×38 / radius 19），翠绿底 + 白色纸飞机图标（`LineIcon({ name: 'send' })`），**禁止写「发送」两个字的文字按钮**；生成中同一位置换成「停止」圆形键（`#FBE9E5` 底 + `#C0584A` 实心方块图标）。
3. **标签（Chips）**：浅绿底 `#ECFDF5` + 深绿小字 `#059669` 的胶囊形状，用于状态、协议、模型名展示。
4. **按钮**：主操作按钮高 36~38、圆角 18~19、`#10B981`，不要用又高又暗的大绿块。危险操作用 `#D9483B`。
5. **底部导航**：**禁止 Emoji**。选中态 = `#ECFDF5` 胶囊 + **实心图标**（`LineIcon({ filled: true })`）+ `#10B981` 文字；未选中 = 线条图标 + `#8C8C8C` 文字。图标 30vp，图标与文字间距 4vp。
6. **弹窗与轻提示**：危险确认一律用 `AlertDialog.show` 居中模态（取消灰 / 确认红），操作结果用 `getUIContext().getPromptAction().showToast`。禁止用顶部横幅、内联横条承载确认。
7. **文案**：界面上禁止出现开发说明（如「暂未实现 /new」「当前仅回复提示」）。面向用户的人话，不要技术口吻。

---

## 二·五、页面布局与顶部对齐规范（防「悬空靠下」）——强制

> 现象：页面内容整体悬空靠下、上方一大片空白、卡片浮在屏幕中部。**根因**是容器没从顶部开始排，或用了垂直居中 / 顶部大留白。任何页面必须遵守以下骨架。

1. **内容从顶部开始**：所有页面根容器用 `Column()`，内容区 `Scroll() { Column(){...} }`，`Scroll` 必须 `.layoutWeight(1).align(Alignment.Top)`；内部 `Column` 的 `padding.top` 保持 **4~12**，禁止大值。
2. **禁止垂直居中整页**：禁止在页面级容器上用 `justifyContent(FlexAlign.Center)`、`alignContent(Alignment.Center)`、`align(Alignment.Center)` 承载主体内容（仅对单个卡片内的图标/开关等小元素可用）。列表为空时的空状态提示也不要垂直居中整页。
3. **禁止顶部空白撑高**：禁止用 `Row().height(44)` 之类的空行去"避让"或"上移"内容——这不是安全区，只会把内容整体往下推。状态栏避让由系统 `expandSafeArea` / 页面自带 padding 处理；本工程页面标题行 `padding.top` 用 10~12 即可，不要加空行。
4. **标准页面骨架**（复制此结构，勿自创）：
   ```
   Column() {
     Row() { /* 标题栏：‹ 返回 + 页面标题(+右侧操作) */ }
       .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 8 })

     Scroll() {
       Column({ space: 12 }) { /* 白色卡片依次从上往下排 */ }
       .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 100 })
     }.width('100%').layoutWeight(1).align(Alignment.Top)
   }
   .width('100%').height('100%').backgroundColor('#F5F7F6')
   ```
5. **设置类入口行统一**：同一分组内的入口行结构必须完全一致：`图标(极简符号) + 标题 + 副标题 + ›`，行高内边距 `padding({ left: 12, right: 12, top: 11, bottom: 11 })`，行间用 `Divider().color('#F0F0EA').margin({ left: 48 })`。危险行（清空）文字用 `#D9483B`，但布局结构相同。
6. **危险确认零内联**：任何"确认清空 / 删除"不得用内联横条（粉色底 Row），一律 `AlertDialog.show` 居中模态；确认后用 Toast 提示结果。全局只允许一种确认样式。

---

## 二·六、返回与桌面手势规范（强制）——防「左滑直接回桌面」

> 现象：在子页（编辑便签/选文件夹/设置子页）左滑，没有返回上一级，而是直接退出到桌面。**根因**：所有子页都是同一个 `@Entry` 页面内的 `Stack` 整页覆盖，系统路由栈里始终只有一个页面，左滑被系统判定为「已在首页 → 退出应用」。

### 系统事实（不要试图改变）
- **从底部上滑 = 回桌面**：HarmonyOS 全局 home 手势，由系统处理，应用**无法拦截、也不应拦截**。这是用户随时能回桌面的唯一保证。
- **左滑 / 右下角返回键 = 返回上一级**：触发 `@Entry` 组件的 `onBackPress()` 生命周期回调。返回 `true` = 应用已消费（不退出）；返回 `false` = 交还系统（在首页会退出到桌面）。

### 铁律
1. **左滑/返回键绝不退出桌面**：`Index.onBackPress()` 必须无条件 `return true`。任何情况下都不要把返回事件交还系统。
2. **应用内返回层级**：`onBackPress` 交给 `BackNavService.pop()` 按当前激活 Tab 逐层弹子页（见下表）。已到 Tab 主页时不做任何事（仍 `return true`）。
3. **唯一回桌面路径**：只有底部上滑（系统 home 手势）。左滑、返回键、点导航图标都只在应用内流转。
4. **子页不是路由页**：继续用 `Stack` + 状态覆盖实现子页，不引入 `router.pushUrl`——否则会被系统纳入路由栈，左滑行为失控。

### 返回层级表（从深到浅，逐层弹）
| 当前 Tab | 层级顺序（左滑依次回退） |
|---|---|
| 对话 | 主页（无子页，左滑无动作） |
| 便签 | 文件夹选择器 → 便签编辑页 / 关联记忆页 → 分类下拉 / 搜索 → 主页 |
| 我的 | 添加记忆 → 我的记忆；服务商详情 → 服务商列表 → 设置主页 |

### 实现方式（BackNavService）
- `service/BackNavService.ets` 单例：`register(id, handler)` / `unregister(id)` / `setActive(id)` / `pop()`。
- 各视图在 `aboutToAppear` 注册自己的返回处理器（闭包内检查自身子页状态，弹一层返回 `true`，无子页返回 `false`），`aboutToDisappear` 注销。
- `Index` 在 `aboutToAppear` 与 Tab `onChange` 里 `setActive('chat'|'notes'|'settings')`；`onBackPress()` 调 `pop()` 后固定 `return true`。
- 新增子页时必须同步在此表登记返回层级并更新对应视图的 handler，否则会出现「左滑无响应」。

---

## 三、禁用模式（反模式，见到即改）

- 禁止 Emoji 当图标（导航、卡片、按钮一律不要）。
- 禁止用大块绿色色块垫图标；列表项图标一律用 36×36 圆角浅底「图标砖」（见二·五·5），导航图标不加底色方块。
- 禁止用 `Shape + Path`（含 `viewPort`）手绘图标：真机上 Path 的几何缩放不生效、描边却按 vp 缩放，字形只有 ~9vp 且贴在盒子左上角，`fill(Color.Transparent)` 还会失效变实心块。图标一律做成 `resources/base/media/ic_*.svg`，由 `LineIcon`（`Image` + `colorFilter` 单色着色）按 `iconSize` 渲染。
- 禁止给 `colorFilter` 矩阵的偏移列写 0–255（应为 0–1，写 255 会把图标染成纯白而"消失"）。
- 禁止在同一个自定义组件上叠多个 `bindSheet`（会互相冲突导致点了没反应）。多子页用 `Stack` + 状态整页覆盖切换。
- 禁止开发说明、TODO、命令实现状态直接写在 UI 上。
- 禁止原生蓝色 Slider，用 `.selectedColor('#10B981')` 统一绿色系。
- 禁止把 API Key、密钥上传云端或写进日志。
- 禁止在白色卡片内部使用 `Divider` 分割行，改用 `Column({ space })` 间距区隔。
- 禁止页面大标题用 `FontWeight.Bold`，统一 `Medium` + `letterSpacing`。
- 禁止给「播放」这类次级操作做带底色的文字按钮；统一用无底色图标（`LineIcon({ name: 'speaker' })`，`#B3B3B3`，播放中 `#10B981`），贴在气泡右下外侧。
- 禁止自造灰色（`#999999`/`#9A9A9A`/`#AAAAAA`/`#888888` 等）：辅助文字只能用 `#8C8C8C`，弱提示只能用 `#B3B3B3`。
- 禁止用 `MutableStyledString` 渲染富文本：`Text()` 构造只收 `string | Resource`，且 `LengthMetrics.vp()` 在 ArkTS 严格模式不能当值用（编译 10505001）。AI 回复的 Markdown 一律走 `MarkdownService` 解析 → `MarkdownView` 的 `Span` 子组件渲染。
- 禁止在 AI 气泡上直接 `Text(text)` 显示原文（`**标题**` 不会加粗）；所有 AI 回复（含流式）必须用 `MarkdownView`。

## 三·五、外观设置与字体规范（强制）
- 外观配置集中在 `AppearanceService`（preferences），字段：显示模式 / 界面字体 / 列表视图 / 沉浸式状态栏 / 正文字体 / 正文字号 / 行距 / 段间距 / 正文宽度。
- **对话排版一律用具体数值，不用档位**（2026-11-29 改）：`bodyFontSize` 13~30 / `lineHeight` 1.2~2.4 / `paragraphSpacing` 0~24 / `bodyWidth` 55~90（气泡最大宽度占屏宽百分比，默认 75）。界面上是 `[-][数值][+]` 步进器（±1、±0.1、±2、±5），到边界按钮置灰。旧档位配置在 `get()` 里迁移，别写回去。
- **字号缩放的生效范围只有「对话排版」和「我的」设置页**：`uiFont(size)` 只在这两处用，缩放系数 `uiScale = clamp(正文字号/17, 0.86, 1.3)`；聊天气泡正文走 `bodyFontSize` 自身，不叠 `uiFont`。`SegmentedControl` 的标签固定 12fp，套了 `uiFont` 会截断成「跟随…」。
- **改了数值 AI 回复不刷新 → 一定是 `ForEach` 的 key 没带样式参数**。`MarkdownView` 与 `ChatView` 消息列表的 key 都必须拼上 `fontSize + lineHeight + paragraphSpacing + bodyWidth + fontFamily`，只带消息 id 不会重建节点。
- 跨页生效：保存后写 `AppStorage` 的 `appearanceVersion`（自增）与 `interfaceFont`；消费方用 `@StorageLink(AppearanceService.VERSION_KEY) @Watch('reloadAppearance')` 重新读取——**不要依赖 aboutToAppear**，Tabs 切换不触发它。
- 字体导入链路：`DocumentViewPicker`（过滤 .ttf/.otf/.ttc）→ `fs.copyFile` 到沙箱 `filesDir/fonts` → `getUIContext().getFont().registerFont({ familyName, familySrc: 'file://' + 绝对路径 })`；启动时 `restoreFonts` 重新注册（沙箱字体重启后要重注册）。
- 正文字体作用于 `MarkdownView`，界面字体作用于页面大标题；两者默认值都是 `HarmonyOS Sans SC`。

---

## 四、ArkTS 严格模式踩坑记录（改 UI 必看）

这些是本工程编译时报过错的点，改动时避免重犯：

1. 内联对象字面量不能直接当类型声明，必须抽成显式 `interface`。
2. 对象字面量赋给状态/变量时要带显式类型，如 `const item: Provider = {...}`。
3. `ForEach` 必须带 index 参数和 keyGenerator：`(item: T, index: number) => String(item.id ?? index)`。
4. `bindSheet` 的 `title` 不接受字符串参数，直接去掉。
5. 密码框用 `TextInput(...).type(InputType.Password)`，不要在构造参数里传 `type`。
6. **状态变量不能命名为 `overlay`**——CustomComponent 基类已有 `overlay` 方法，会报 10505001。用 `subPage` 之类。
7. `Divider().indent()` 当前 API 不支持，用 `.margin({ left: N })` 代替。
8. `app.json5` 用 `apiReleaseType: 'Release1'`（不是 `'Release'`），`build-profile.json5` 补 `targetSdkVersion`。

---

## 五、已整改偏差

### 2026-11-27 商业级视觉精修
- 主色统一到翠绿 `#10B981`（气泡 / 发送键 / 选中态 / 开关），配 `#059669` 承担文字与图标，浅底 `#ECFDF5`。
- 全局辅助文字收敛为 `#8C8C8C` 单一级别，弱提示 `#B3B3B3`；旧的 `#999999`/`#9A9A9A`/`#8A8A8A`/`#6A7A5A` 已清零。
- 卡片阴影由 `radius 6 / offsetY 2` 改为 `radius 16 / offsetY 4 / #0A000000`（弥散）。
- 设置页、便签页、服务商页卡片内的 `Divider` 全部移除，改 `Column({ space })` 间距。
- 设置入口行改为「图标砖 + 标题 + 副标题 + ›」，图标统一 `filled: true` 实心版。
- 聊天气泡改 18vp 圆角，靠头像的上角 4vp；「播放」文字胶囊改为气泡右下外侧的无底色喇叭图标。
- 输入区改白底 + 1px `#E5E5E5` 描边，发送键为正圆纸飞机。
- 页面大标题统一 Medium + letterSpacing（`#1A1A1A`）。

### 2026-11-26 UI 统一完成

- `ChatView` 输入区统一内边距（底色与描边已按 2026-11-27 规则改为白底 + 1px `#E5E5E5`）。
- 设置页卡片全部 `borderRadius(16)` + shadow；便签卡片、分类菜单同步为 16 + shadow。
- 全局表外色值已清除（`#EEF3E6`/`#8A9A7A`/`#EEEEE8`/`#F0F2F0`/`#ECECEC`/`#E6B7B1`/`#F5F7EC` 等统一到色板）。
- 无引用的旧文件 `LlmSettingsView.ets`、`ProfileView.ets` 已删除。

---

## 六、变更流程

1. 改任何 UI 前先对照本文件色板和组件规范。
2. 改完必须真实编译：`DEVECO_SDK_HOME` 指向 SDK，PATH 加 jbr/bin，用 `hvigorw.js assembleHap ... --no-daemon`，确认 `BUILD SUCCESSFUL`、0 error。
3. **交付默认到"装到手机"为止**：命令行产物是未签名 HAP，用 `python tools/verify_ui.py` 完成 HoKit 自动签名 + hdc 安装 + 冷启（默认不测试）。设备重连后先 `hdc tconn`，并保证应用已解锁前台。
4. **测试按需**：只有用户明确说"测一下 / 回归 / 跑一下"时才 `python tools/verify_ui.py --test`（或单独 `python tools/selfcheck.py`）。**没说要测就不要测**，也不要让用户手动点着验。
5. 涉及数据结构的改动，要同步更新 `BackupSnapshot` / WebDAV 导出导入与数据库迁移逻辑。
6. 安装新包后必须 `aa force-stop` 再 `aa start`（`verify_ui.py` 已内置），否则进程复用会看到旧界面。

---

## 七、IM 风格对话页规范（2026-11-28）

- 聊天区背景 `#F5F6F8`；接收气泡纯白 + `.shadow({ radius: 8, color: '#0A000000', offsetX: 0, offsetY: 2 })`（≈`0 2px 8px rgba(0,0,0,0.04)`）；发送气泡低饱和薄荷绿线性渐变 `#CBE7D9 → #8FBFB0`。
- 文字统一深灰 `#333333`，不用纯黑；气泡统一 **12vp 圆角**；卡片内边距**四边统一 16vp**；正文行高 **1.6 倍**（17fp ≈ 27vp），段落间距 10vp；宽度档位 tight 72% / normal 88% / loose 100%，不允许顶满屏幕。
- 头像 40vp 圆形，AI 在左、我的在右，气泡与头像间距 12vp，头像 `margin({ top: 6 })` 与首行文字对齐；短消息（≤18字且无换行）用 `VerticalAlign.Center`，长消息用 `Top`。
- 时间戳居中、`#999999`、12fp、上下留白，同一分钟内只显示一次。
- 顶部栏标题居中加粗、底部 0.5vp `#E5E5E5` 分割线；沉浸式开启时标题栏补 28vp 状态栏避让（ChatView / NotesView / SettingsView 均适用）。
- 输入区胶囊 24vp、背景 `#F0F0F0`；发送改为主题色 `#3E7153` 纯色图标，去掉高亮圆底；底部 Tab 选中 `#3E7153` + `#EDF3EF`，未选 `#8C8C8C`。
- **ArkTS 布局坑（2026-11-28 二次修订）**：`Row` 中气泡**不能**直接写固定 `width('82%')`，否则头像被挤出；但气泡自身也**不能**写 `layoutWeight(1)`，否则短消息也撑满一行、长消息高度被父级牵制导致 Markdown 文字跑出气泡。正确结构是：外层包裹 `Row().layoutWeight(1).justifyContent(Start/End)` 占掉头像之外的剩余宽度，真正的气泡只写 `.constraintSize({ maxWidth: this.bubbleWidth() })` 按内容伸缩。
- **Markdown 气泡禁令（三次修订）**：`MarkdownView` 内禁止 `width('100%')` 和 `constraintSize({ maxWidth: '100%' })`。百分比按外层容器解析会绕开气泡 padding，造成最后一个字母/汉字贴边或半个字在气泡外。宽度一律用 `ChatView` 传入的**数值** `maxWidth`（单位 vp）：`外层 Row 实测宽度(onAreaChange) × 宽度档位 − 左右各 16vp`；Markdown 根节点及每个块级 Text 都加 `.constraintSize({ maxWidth })`，列表/引用/代码再各自减去标记宽度。
- **断行规则（强制）**：正文（含用户气泡）一律 `wordBreak(WordBreak.BREAK_WORD)`，禁止 `BREAK_ALL`。英文优先整词换行，只有单词本身超过可用宽度才拆；中文按字换行但绝不画到气泡外。字号/行距/宽度档位变化只改变换行位置，数值 maxWidth 不变，保证右侧永远留 16vp。
- **正文样式统一**：聊天 Markdown 只保留「粗体」和「链接」两种语义样式。行内代码（原文反引号）与正文同色同号，不再写红色 `#C0584A`；原文 `*`/`_` 强调不再渲染斜体，一律 `FontStyle.Normal`。红色/斜体不是排版错误，是解析器的样式选择，这里主动统一。
- **双方字体必须一致**：用户气泡不再写死 `fontSize(15)/lineHeight(22)`，必须和 AI 侧共用 `appearance.bodyFontSize` / `bodyFont` / `lineHeightValue()`，否则同一页出现两种字号。
- **消息间距**：每条 `ListItem` 内层 `Column` 固定 `.padding({ top: 6, bottom: 6 })`，相邻气泡净间距 **12vp**；时间戳隐藏时不占位；禁止靠气泡自身 margin 制造间距。
- **列表缩进**：`MarkdownView` 的列表标记（序号/圆点）固定宽 24vp + 6vp 间距，正文 `maxWidth = 内容宽度 − 30vp`，所有 li 正文左边缘严格对齐，禁止悬挂缩进参差。
- **安全区与输入区**：消息列表左右 16vp；输入区左右 16vp，与底部 Tab 栏留 12vp 以上呼吸间距；根容器底部 padding 104vp 避让 Tab 栏和 Home Indicator；顶部沉浸式开启时标题栏补 28vp。
- **标题栏**：「清空」放到最右、与我方头像同列，左侧用 44vp 等宽占位保证标题居中。
- **头像链路**：`DocumentViewPicker` 返回 URI，必须先 `fs.open(uri)` 拿 FD 再 `fs.copyFile(fd, dest)`；`Image` 加载沙箱路径必须 `AvatarService.displayUri()` 加 `file://` 前缀。导入后进入 `AvatarCropView`（圆形裁剪框 + 遮罩 + 拖动/双指缩放），点完成才 `cropAndSave` 落库。头像行必须用独立 `@Component + @Prop`，不能用 `@Builder` 传值（状态变化不重绘）。
- 同理，@Builder 内多兄弟节点也可能只保留最后一个，消息行优先直接写在 `build()` 中。

---

## 八、播放音色与设置页结构（2026-11-29）

- **音色可用性判定**：不要用 `createEngine` 的异常当判据（只会拿到 1002300003，分不清「没下载」和「系统不支持」）。统一用 `textToSpeech.listVoices()` 读 `VoiceInfo.status`：
  - `INSTALLED` 已下载，可直接 `createEngine`；
  - `GA` 可下载：先 `textToSpeech.downloadVoice({requestId, language:'zh-CN', person, style:'interaction-broadcast'})`，监听 `progress`/`complete`/`error`/`cancel`，完成后再切换音色；
  - `EOM` 系统不支持，UI 明确禁用并说明；
  - 查不到（异常/旧系统）记为 `UNKNOWN`，不阻塞用户，播放失败时再降级提示。
- **入口只在设置页**：点「男声」时若状态为 `GA` 自动开始下载，进度条就地显示在音色行下方（4vp 细条 + 百分比），下载期间试听按钮显示「下载中」且不可点；成功后自动切到男声并提示试听。
- **聊天页降级**：`SpeechService.createEngine` 失败时先 `statusOf` 再给提示（未下载 → 引导去设置下载；不支持 → 直接说明），并把该音色记入进程内 `demoted`；`VoiceService.save()` 自增 `seq`，`speak()` 发现版本变化就清空 `demoted`，避免"刚下载完仍被降级"。
- **设置页不再堆内容**：主页面只留「图标砖 + 标题 + 副标题 + 箭头」的菜单行，长内容（命令速查等）一律独立子页（`panel` 整页覆盖 + 返回键分层）。当前顺序：服务商 / 备份与恢复 / 我的记忆 / 头像 / 播放音色 / 外观设置 / 对话命令速查 / 清空全部记忆。
- **`CommandHelpView`**：与音色页同一套版式（白卡 16 圆角 + 12 号灰色分组标题 + 行间 0.5vp `#F0F0F0` 分割线 + 命令 `#059669` 13fp / 说明 `#8C8C8C` 11fp），底部一行 12fp 灰色补充说明。

---

## 九、记忆写入链路（2026-11-29 修订）

- **命令解析必须吃多行**：`parseCommand` 的正则用 `[\s\S]+`，禁止 `.`（`.` 不匹配换行，用户粘三段话时整条命令匹配失败，就会掉进普通对话，模型随口回一句"记住了"，实际一条没写库）。上限放宽到 12000 字；只有整句是短问句（≤40 字且以问号结尾）才不当记忆。
- **一段长文 = 多条记忆**：`splitMemorySegments()` 按「空行 → 编号/项目符号列表 → 单换行 → 2000 字硬切」拆分，最多 30 条；`rememberExplicit()` 返回 `number[]`，ChatView 回复里如实列出"已记住 N 条"。
- **空态不能说谎**：`syncNoteToMemory()` 只有在 `ids.length > 0` 时才 `markSynced`；抽不出结构化事实时按段落直存（与「记住」同一套拆分），绝不让「喂给AI」变成空操作。便签按钮只在 `isSyncedToMemory && memoryIds.length > 0` 时显示「已记住 N 条 · 查看」。
- **关联记忆空态分两种**：ids 为空 → "还没有关联记忆，点「喂给AI」抽取"；ids 非空但查不到 → "关联记忆已被删除，可重新喂给AI"。禁止用一句"已被清除"糊住两种情况。
- **便签内容改动**：`saveNote` 检测正文变化后复位 `isSyncedToMemory/memoryIds`，允许重新喂给 AI（旧记忆留在「我的记忆」由用户决定是否删除）。
- **删除记忆必须反向收敛便签**：`deleteMemory()` 删完 `memories` 后调 `detachMemoryFromNotes()`，遍历 notes（含回收站）从 `memoryIds` 里摘掉该 id；一条不剩就 `setSyncState(id, false, '')` 复位。只在删除侧改 memories 表，便签按钮会永远停在「已记住 N 条 · 查看」，点进去空列表——用户实测踩过。
- **进入编辑页要验活**：`openEditor()` 与 `MEMORY_CHANGED` 广播都调 `verifySyncedState()`：`getByIds` 查存活，全没了就复位并提示「关联记忆已被删除，可重新喂给 AI」；只剩一部分就收敛 `memoryIds`，按钮显示剩余条数。
- **幂等分支也要验活**：`syncNoteToMemory()` 命中「已同步」时不能直接返回旧 id，必须先 `getByIds` 校验；全被删就复位后重新抽取，否则「喂给AI」变成永远返回悬空 id 的空操作。
- **抽取失败要冒头**：`LlmService.extractFacts()` 不再 catch 后返回 `[]`（这会让调用方误判"没内容可记"）；改为分块（1800 字/块，最多 20 块）抽取，全部失败才抛真实错误；未配置 Key 仍返回 `[]`（走段落直存回退）。
- **提示词约束**：system prompt 明确写"记忆写入由应用完成，不要说已记住/已保存"，避免模型替应用宣称写库成功。
- **复制按钮**：AI 气泡右侧竖排「喇叭 44×44 + 复制 44×44」，复制走 `pasteboard.createData(MIMETYPE_TEXT_PLAIN)` + `setData`，Toast「已复制」。

### 9.1 不可见字符（2026-11-29 真机定位）

用户从聊天/笔记复制的多行文本，每行行首常带 `U+2060`（WORD JOINER）等零宽字符。`String.trim()` **不认这些字符**，于是「记住…」的第一个字符不是「记」，命令正则失配 → 整段掉进普通对话 → 模型回一句"收到"，一条没写库。肉眼完全看不见，只能靠 dump 出来的 codepoint 定位。

- **统一入口清洗**：`MemoryService.sanitizeInput()` 删除 `U+200B-200F / U+202A-202E / U+2060-2064 / U+206A-206F / U+FEFF`，`U+00A0` 转空格，逐行 trim（含全角空格）。`ChatView.send()`、`parseCommand()`、`rememberExplicit()`、`splitMemorySegments()`、`ingest()` 全部先过它，存进 `chat_messages` 的正文也是清洗后的。
- **命令宽松匹配**：`stripLeadingMarks()` 先剥掉行首一切非文字符号（标点、`*`、`#`、`>`、emoji、圈号）再匹配，`**记住：**`、`1. 记住…`、`?记住…` 都能识别；`stripMarkdown()` 去掉 `**`、`__`、标题与列表符，记忆正文保持纯文本。
- **允许说明行在前**：前 4 行内任意一行以「记住/记一下/记下来 + 冒号」开头，就取该行及之后为正文（用户常先写一句说明再换行写命令）。
- **符号行只在分段时当空行**：`--`、`***`、残留的不可见替换字符若单独成行，会打断「小标题 + 正文」的合并，`splitMemorySegments()` 内把它们视作空行；`sanitizeInput()` 不能这么干，否则一条纯 emoji 消息会被清成空消息。
- **真机复现手段**：`uitest uiInput text "<整段>"`（必须带引号，否则空格处被截断）；`U+2060` 经 hdc 传输可能被替换成 `?`，此时 `stripLeadingMarks` 的符号容错同样生效，可用于回归验证。

### 9.2 时间归一化的周期陷阱（2026-11-29）

- `TimeNormalizer` 处理裸「周三 / 星期三」时不能无脑 `split().join()`：`每周三晚上去游泳` 会被改写成 `每2026年11月25日晚上去游泳`，把习惯变成一次性事件。
- 统一走 `replaceRecurring()`：逐位置替换，遇到前一个字是「每」就跳过。带前缀的「下周三 / 这周三」仍由前缀分支正常处理。

---

## 十、气泡对称 · 记忆卡片 · 对话参数 · 昵称语义（2026-11-29 第二轮）

### 10.1 聊天气泡宽度必须左右对称（2026-11-29 第三版：操作键移到气泡下方）
- 历史坑：一行里 AI 侧占「头像 40 + 操作键 44 + 两个 12 间距」，机主侧只有头像，长回复比机主窄 56vp；当初用 44vp 空槽补偿。
- **现在不再补偿，而是把「朗读 / 复制」挪到气泡下方**（`Column` 里气泡之后一行 34×30 的图标）：省下的 44vp 全给气泡，两侧都只剩「头像 40 + 8 间距」，天然等宽，也不需要占位空槽。
- 气泡最大宽度 `bubbleMaxWidth()` = `listWidth × bodyWidth%`（默认 75%，上限 300vp），`listWidth` 由 List 的 `onAreaChange` 实测；正文 `maxWidth = 气泡宽 - 32`。**不要再用「剩余行宽 × 百分比」**，层层换算后 75% 实际只剩 50% 出头。
- 短消息仍按内容收缩（`constraintSize({ maxWidth })` 只是上界）；气泡内边距 12/16、圆角 18、列表左右 12vp、相邻消息上下各 8vp（合计 16vp）。

### 10.2 「我的记忆」卡片与便签同构
- 卡片结构照抄 `NotesView.noteCard`：`padding(14)` + `borderRadius(16)` + 阴影 16/`#0A000000`/offsetY 4；标题行 `minHeight 44`；正文 `13fp / #555 / lineHeight 20 / maxLines(3) + Ellipsis`。两种卡片高度因此天然一致。
- 列表只露 3 行，**点标题或正文进「编辑记忆」子页**看全文并修改（TextArea + 保存 + 删除），子页返回走 `panel = 'memory'`，同时注册到 `backNav`。
- 编辑保存走 `MemoryService.updateMemory(id, content)`：只改 `content / object`，不动 `subject / predicate`（那是抽取阶段的结构标签，改了召回关键词会漂），并同样过 `TimeNormalizer` 把「明天」换成具体日期。
- 卡片根节点禁止绑 `onClick`，否则会吞掉「编辑 / 删除」按钮的点击（与便签同一条铁律）。

### 10.3 对话参数（思考强度 / 温度）
- 位置：「我的 → 对话参数」（`ChatParamSettingsView` + `ChatParamService`），不放服务商详情页——一个温度对所有服务商生效，跟着某个 Provider 走会误导。
- 温度真实落在 `ConfigService` 的 `temperature` 键（`setTemperature()` 只改这一项），`LlmService.resolveActiveConfig()` 读的就是它，所以改完**下一句对话立即生效**，不需要重启。
- 四档映射写死在 `THINKING_LEVELS`：低 0.2 / 中 0.7 / 高 1.0 / Max 1.4，界面每档都标出对应温度。手拖滑杆离开档位值时档位显示「自定义」。
- 只发 `temperature`，不额外发 `reasoning_effort`：多数 OpenAI 兼容服务商不认这个字段，可能直接 400。要让"思考强度"真起作用，靠提示词或换支持 reasoning 的模型，别偷偷塞参数。
- 记忆抽取固定 0.1 温度（要稳定 JSON），页脚已写明，避免用户以为全局都改了。

### 10.4 昵称语义与写入记忆
- 「我的昵称」= **AI 怎么称呼用户**，默认值 `你`（不是 `我`——旧版默认写成第一人称，模型会照着叫"我"，语义反了；`LEGACY_MY_NAME` 在读配置时自动升级）。「AI 昵称」= **它怎么自称**，默认 `记忆伙伴`，对话页标题栏与气泡头像兜底首字都用它。
- 只改界面标题没用：`LlmService.buildSystemPrompt()` 里注入「当前人称：你自称「X」，称呼用户为「Y」」，否则模型该叫"用户"还是叫"用户"。昵称是同步读的，所以 `AvatarService.cachedNames` 在 `get()` 和 `setNames()` 里都要更新。
- 「写入记忆」：写两条 `profile`（`AI 助手称呼我为「Y」` / `这个 AI 助手自称「X」`），写之前先删掉上一版（`source === 'manual'` 且 `predicate` 是 `称呼 / 自称` 且 `subject` 是 `用户 / 助手`），否则改一次昵称多两条。

---

## 十一、时间词全集 · 编辑上限 · 全高编辑框（2026-11-29 第三轮）

### 11.1 相对时间必须是「全集 + 有序处理」
`TimeNormalizer.normalize()` 的处理顺序不能乱，每个分组都依赖前一步的结果：
1. 日词（大后天→前天，含明儿/今儿/昨儿）
2. **周前缀 + 星期几**（下下周三 / 上周三 / 本周三）——必须早于「单独的周」，否则「下周三」会被拆成「下周」+「三」
3. 周末（这周末 → 那个周六）——必须早于「单独的周」，输出里**不能**带「周六/周日」字样，否则会被第 4 步再替换一次（曾出现「2026年11月28日（2026年11月28日）」）
4. 单独的周（下周 → 「该周周一 那一周」）
5. 裸「周三 / 星期三」→ 本周那天，「每周三」跳过
6. 月（上上个月 / 上个月 / 下个月 / 这个月），先吃掉「下个月15号」这种带日号的组合
7. 年（前年 / 去年 / 今年 / 明年 / 后年）
8. N 天后 / N 周后 / N 个月后 / N 年后（循环加 guard，正则带 `后` 一定不会二次匹配）
9. 中文数字小时（早上八点 → 早上8点）：**「一点」只有跟在时段词后才当小时**，否则「早一点 / 有一点」会被改成「早1点 / 有1点」
10. 时段 + N点（含「点半」）→ 24 小时制；「N点」不带时段也转
11. 裸时段 → 补代表时刻（凌晨02:00 / 早上08:00 / 上午10:00 / 中午12:00 / 下午15:00 / 傍晚18:00 / 晚上20:00 / 半夜23:00）
12. 合并：先有日期后有小时 → 把小时并进当天（「明天下午3点」= 明天 15:00）

- **裸时段只补文本、不单独造时间戳**：`我一般晚上跑步` 若挂上"今天 20:00"，会被 `rememberExplicit` 判成 EPISODIC 并带上 time tag，一条习惯就变成"今天发生的事"，还会随时间衰减。句子里有日期词时才合并小时。
- 时间戳粒度：日/周 → 当天 00:00；月 → 1 日 00:00；年 → 1 月 1 日；完整日期 `YYYY年M月D日` 优先级最高，会覆盖前面月/年级别的粗结果。
- 改这张规则表必须跑用例：把 `TimeNormalizer.ets` 复制成 `.ts`，`node --experimental-strip-types` 直接跑（Node 22 原生支持类型擦除，不需要 tsc）。

### 11.2 输入上限（集中常量，UI 计数与保存校验共用）
| 位置 | 常量 | 上限 |
|---|---|---|
| 便签标题 | `NotesView.NOTE_TITLE_MAX` | 120 字 |
| 便签正文 | `NotesView.NOTE_BODY_MAX` | 30000 字 |
| 记忆单条（新增/编辑） | `MemoryService.MEMORY_CONTENT_MAX` | 15000 字 |
| 对话「记住…」单段 | `MemoryService.SEGMENT_MAX` | 8000 字（原文一次最多 `BODY_MAX` 30000，按空行/编号拆条） |

- `TextArea` 必须显式 `.maxLength(...)`，否则不设限；旁边给出 `已输入 n / N` 计数，到顶变红（`#C0584A`）。
- 服务层也要校验（`updateMemory` / `addManualFromText`），不能只靠 UI——导入、语音、命令都绕得过输入框。

### 11.3 长文本编辑必须「框内滚动」
- 便签编辑页、记忆新增/编辑页都**不能把 TextArea 放进外层 Scroll**：外层 Scroll 会抢走拖动手势，内容一长既滚不动也定位不了光标。
- 做法：页面改成「标题栏 + `Column().layoutWeight(1)`」，TextArea 自己 `.layoutWeight(1).constraintSize({ minHeight: 150 })`，吃掉剩余高度并在框内滚动，其余元素（标题、文件夹、时间信息、底部按钮）固定。
- 记忆编辑是子页面板，用 `if (panel === 'add' || 'memoryEdit') { this.memoryEditor() } else { Scroll(){...} }` 分流——整页覆盖时直接换布局，不要再套一层 Scroll。

---

## 十二、便签 / 记忆列表的「降噪」视觉规范（2026-11-29 第四轮）

- **顶部导航不留容器底**：「全部便签」下拉去掉白色胶囊（只留 20fp 标题 + 12fp 箭头）；「+ 新建」用实心主色 `#10B981` + 白字（不要白底绿字）；搜索只留 `ic_search` 绿色图标，不套圆形底。整行不再画 0.5vp 分隔线——底色差（#F5F7F6 vs 卡片白）已经够分层。
- **卡片右侧操作只留「内容本身」**：置顶是 11fp 浅灰字（`#8C8C8C` 已置顶 / `#B3B3B3` 未置顶），星标只留 20fp 星形字符，**都不要再加圆形底色**（`#ECFDF5` / `#FDF4E3` / 白字绿底都是噪音）。视觉上小，热区靠外层 `height 40~44` 容器保证，别为了好看把可点区域缩到 44 以下。
- **便签正文**：`#666666`、`maxLines(2)`、`lineHeight(20)`、标题与正文之间 `margin({ top: 8 })`。（ArkUI 没有 `-webkit-line-clamp`，等价写法是 `maxLines(n) + textOverflow({ overflow: TextOverflow.Ellipsis })`。）
- **记忆卡片层级**：左「[类型] 主色 Medium 14fp + 命中次数 11fp 浅灰 margin-left 8」、右「编辑 / 删除」。操作按钮**常态一律 `#888888`**，靠 `.stateStyles({ pressed: { .fontColor('#059669' / '#C0584A') } })` 在按下时才染色——手机上没有 hover，pressed 就是最接近的语义。
- **记忆正文**：`#333333` + `lineHeight(uiFont(21))`（约 1.6 倍）+ 距头部 `margin({ top: 12 })`。
- **留白**：两种卡片统一 `padding(16)`、`borderRadius(16)`、阴影 16/`#0A000000`/offsetY 4，卡片之间 `space: 12`。
- **悬浮导航**：`margin({ bottom: 24 })`（原 18，避开手势条），页面列表底部 padding 至少 `112`，否则最后一张卡会被胶囊压住。
- 顶部提示条用固定 `height(52)` + `alignItems(VerticalAlign.Center)` 保证左右绝对居中对齐，不要靠 padding 猜。

---

## 十三、设置分组 · 全屏子页让开导航 · 气泡放大（2026-11-29 第五轮）

### 13.1 「我的」页按功能分组
- 顺序固定为：**对话与模型**（服务商管理 / 对话参数 / 播放音色 / 对话命令速查）→ **记忆与数据**（我的记忆 / 备份与恢复）→ **个性化**（头像设置 / 外观设置）→ **危险操作**（清空全部记忆）。
- 每组 = 一个 `groupLabel()` 浅灰小节标题 + 一张白卡（`Column space 4` / padding 上下 6 / 圆角 16 / 阴影 16）。新增设置项先想清楚属于哪一组，**不要往第一张卡尾巴上继续堆**。
- 危险操作必须单独一组一张卡，不能和正常设置混排。

### 13.2 整页覆盖的子页要给底部悬浮导航留 100vp
- 底部导航胶囊是 `Index` 里 Stack 的浮层（高 68 + `margin bottom 24`），**不受 TabContent 里子页面 z 序影响**，始终压在最上面。
- 便签编辑页（`NotesView.editorPage`）和记忆新增/编辑页（`SettingsView.memoryEditor`）都是整页覆盖，内容容器必须 `padding({ bottom: 100 })`，否则 TextArea / 保存、删除按钮被胶囊压住。
- 其他面板走 `Scroll` 的用 `bottom: 104`（列表底部留白同一口径）。

### 13.3 「对话排版」是全局正文排版，不是聊天专用
- 字号 / 字体 / 行距统一取 `AppearanceService.bodySize(c)` / `bodyFamily(c)` / `bodyLine(c)`（= 字号 × 行距倍数，四舍五入）。
- 已接入：AI 气泡（MarkdownView）、机主气泡、便签卡片正文、便签编辑 TextArea、我的记忆卡片正文、记忆编辑 TextArea。
- 便签页 / 记忆页自己的界面文字（标题栏、按钮、计数）**不跟随**这个字号，界面结构不跟着变形。
- 行距只对**折行后同一段里的多行**生效（`lineHeight` 的物理含义）；单行短消息看不到差异是正常的，不要为了"看起来变了"去改 padding 或字号。

### 13.4 气泡宽度档位语义
- `bodyWidth` 现在是「气泡最大宽度占屏宽的百分比」（55~90，默认 75），持久化键为 `bubbleWidthPct`。
- 旧键 `bodyWidthPct`（按正文行宽算）在 `get()` 里按 `× 75/88` 折算一次；档位字符串走 60/75/90。**改语义时一定要写迁移**，否则老用户升级后气泡宽度会跳。

## 十四、上架前静态体检（AppAnalyzer / CodeLinter，2026-11-29）

### 14.1 两者是什么关系
- **AppAnalyzer** 是 DevEco Studio 里的「上架前体检」面板（IDE 插件 `plugins/app-analyzer`），点一下出体检报告：崩溃/稳定性、性能、安全、UX、兼容性，带修复建议和部分一键修复。
- 它的静态检查引擎就是 **CodeLinter**（`plugins/codelinter`），CLI 在 `plugins/codelinter/run/index.js`，所以**命令行能跑出同一套规则的结果**，只是没有 IDE 的图形报告和一键修复。
- 需要真机跑起来的项（丢帧、内存、启动耗时、能效）CLI 做不到，那些只能靠 IDE 面板 + Profiler。

### 14.2 命令行跑体检（推荐每次大改后跑）
```bash
node "D:/Dev _Environment/DevEco_Studio/DevEco Studio/plugins/codelinter/run/index.js" \
  -c code-linter.json5 -f json -o lint_report.json .
```
- 规则集在项目根的 `code-linter.json5` 里：`@correctness` / `@performance` / `@security` / `@compatibility` / `@typescript-eslint` 的 `recommended`。
- 想要最严格的，把 ruleSet 里的 `recommended` 换成 `all`：suggestion 会从几十条涨到一百多条（绝大多数是无障碍标签）。
- 严重级：`error` > `warn` > `suggestion`。`-e error` 可以让 error 触发非零退出码，方便接 CI。
- 报告解读先看 `rule` 字段；`deprecate-api-check` 的 `line/column` 会错位（实测 AppDialog 真实位置在 91 行却报 34 行），定位不到就用 IDE 面板点开。

### 14.3 本项目已确认的「已知项」，不要反复改
- `@performance/avoid-overusing-custom-component-check`（14 条）：`OptionRow` / `StepperRow` / `FontValueRow` 等**必须**是组件而不是 `@Builder` —— `@Builder` 参数按值传递，父组件状态变了子树不刷新（见第一章的踩坑记录）。规则在这里是误报。
- `@performance/state-variable-usage-in-ui-format-check`（10 条）：`@StorageLink(...) @Watch(...)` 的版本号变量天生不参与 build，是官方推荐的「外部变更 → 局部刷新」写法，已在 `code-linter.json5` 里降级为 warn。
- `@security/no-commented-code`（3 条）：命中的是接口字段后面 `// system | light | dark` 这类枚举说明，不是注释掉的代码。
- `@performance/init-list-component`（1 条）：聊天 List 用 `layoutWeight(1)` 撑满，不写死 height 是有意的。
- `@correctness/accessibility-*`（126 条）：见 14.4。

### 14.4 无障碍是最大的待办池
- 规则只查「可点击但没有 accessibilityText / accessibilityRole」的控件。已给聊天页的图标按钮补过（清空 / 朗读 / 复制 / 停止 / 发送）。
- 剩余集中在 `SettingsView`(37)、`NotesView`(32)、`Index`(20) 等页面的行内 `onClick` 容器上。补的时候统一写法：
  ```ets
  .accessibilityRole(AccessibilityRoleType.BUTTON)
  .accessibilityText('人话描述')
  ```

### 14.5 本轮修掉的真实问题（别再写回去）
- `MemoryDb.ready()`：包一层 `async/await` 会被静态检查判成「await 非 Promise」→ 直接 `return` 同一个 Promise。
- `util.TextEncoder.encode/encodeInto`：被判废弃 API → 手写 `MemoryPolicy.utf8Bytes()`（顺带省掉每次调用的 Uint8Array 分配）。
- 全局 `promptAction.showToast`（ProviderSettingsView）：改成 `this.getUIContext().getPromptAction().showToast(...)`。
- `.clip(true)`（AppDialog）：`clip(boolean)` 已标记废弃，且卡片内没有带背景的子节点 → 直接去掉，不再写 `clipShape`（它要求写死宽高）。

## 十五、公共控件 / 开源许可 / 无障碍第一批（2026-11-29）

### 15.1 设置页公共控件（去内部复制）
- 新增 `components/SettingsKit.ets`：`SegmentedControl`、`OptionRow`、`SettingsSectionTitle`、`SettingsDivider`。全部是 `@Component`，不能改回 `@Builder`（参数按值传递，父状态变化子树不刷新）。
- `AppearanceSettingsView` / `VoiceSettingsView` / `CommandHelpView` 删除各自的三份拷贝：分段选择器 28 行、选项行 11 行、分组标题/分隔线 2 份。
- 标题样式用 `accent` 区分：外观页 `accent: true`（绿竖条 + 13fp 深色），音色/命令页 `accent: false`（12fp 浅灰）。
- `AppearanceService.headerTopOf()` / `applyHeaderTop()` 统一「沉浸式补 28vp」规则；`NotesView` / `SettingsView` 不再各写一份 `get().then(...)`。
- 复扫结果：≥6 行重复块从 9 处降到 4 处，剩下的是 `@State` 声明和 `CustomDialogController` 配置这类短胶水，暂不再抽。

### 15.2 开源许可入口
- `entry/src/main/resources/rawfile/THIRD_PARTY_LICENSES.md`：由仓库根同名文件复制，改许可时两处同步。
- `components/LicenseView.ets`：`resourceManager.getRawFileContent()` + `util.TextDecoder.decodeToString()`，正文 `copyOption(LocalDevice)` 可长按复制。
- 设置页新增「关于」分组 →「开源许可」（`panel = 'license'`）；返回走通用 `panel.length > 0` 分支，无需单独注册。
- 真机 `uitest dumpLayout` 验证：入口读作「开源许可, MIT 许可证全文」；页面含 `MIT License`、`dsh-qq-onebot-bridge`、`Cube Chat`、`longlivey`。

### 15.3 无障碍第一批（核心对话闭环）
- 结果：`ChatView` 4 条 → **0**，`AppDialog` 2 条 → **0**。
- **规则真相**：`accessibility-status-missing-check` 只认 `accessibilityRole` / `accessibilityRoleName`；单写 `accessibilityLevel('no')` **不会消警**（实测），必须同时有 role，或父节点 `accessibilityGroup(true)` + `accessibilityLevel('yes')` 把子节点合并。
- 气泡：`Column` 上 `accessibilityGroup(true)` + `accessibilityRole(TEXT)` + `accessibilityLevel('yes')` + `accessibilityText('AI说：…' / '我说：…')`；头部头像行 `accessibilityLevel('no')`，不再单独抢焦点。
- 纯布局容器：顶部栏、朗读/复制行、输入区内外两层都 `accessibilityLevel('no')`；麦克风 `role BUTTON` +「按住说话」+ description；输入框 `role TEXT_INPUT` +「消息输入框」。
- `SettingRow`：外层 `group true + role BUTTON + level yes + text「标题，副标题」`；内部图标、标题、副标题、箭头都补 `role TEXT + level no`。
- 全量 all 规则总数 145（原 126）：新增「关于」入口的 `SettingRow` 实例会按实例展开计数；`SettingsView` 52 条属于第二批，不在本轮硬清。

### 15.4 设置页文案与图标（2026-11-29 二次打磨）
- **副标题硬约束：只能一行**（≈10 个汉字以内）。折成两行时 `Row` 的箭头会被顶到「图标砖 + 两行文字」整块的垂直中点，与标题不在一条视线，观感就是「箭头没对齐」。`SettingRow` 里已加 `maxLines(1) + Ellipsis` 兜底，但文案本身仍要短——截断比折行更难看。
- 现用文案：服务商管理「多服务商切换」/ 对话参数「思考强度 · 温度」/ 播放音色「音色 · 语速 · 试听」/ 对话命令速查「内置命令说明」/ 我的记忆「共 N 条」/ 备份与恢复「本机备份 · WebDAV 云端」/ 头像设置「头像与昵称」/ 外观设置「主题 · 字体 · 排版」/ 开源许可「MIT 许可证全文」/ 清空全部记忆「对话记录一并清除」。
- **图标不能重复**：外观设置原本和「服务商管理」共用了 `link`，一眼分不清。新增 `ic_palette.svg`（圆环 + 4 个颜料点 + 拇指孔）并在 `LineIcon` 注册 `palette`。拇指孔与外框必须留 ≥1vp 间隙，贴住会糊成一个「气泡」。
- **关于分组新增版本号**：`InfoRow`（`@Prop label/value`，无箭头、不绑 onClick）读 `bundleManager.getBundleInfoForSelfSync(GET_BUNDLE_INFO_DEFAULT).versionName`，来源是 `AppScope/app.json5` 的 `versionName`（当前 1.0.0），发版只改那一处。读屏合成「版本号，1.0.0」，不拆两个焦点。
- 编译 `BUILD SUCCESSFUL`；装到真机逐屏看过（顶部四行 / 个性化 / 关于 / 危险操作），副标题全部单行、箭头对齐，版本号显示 `1.0.0`。

## 十六、对话参数到底发了什么（2026-11-29 晚）

### 16.1 链路（改之前就是通的，不是摆设）
- UI 档位：`ChatParamSettingsView` → `ChatParamService.setLevel()`（`ChatParamService.ets:117`）→ `setTemperature()`（:110）→ `ConfigService.setTemperature()`（`ConfigService.ets:69`，写 preferences 的 `temperature` 键）。
- 请求：`LlmService.resolveActiveConfig()` 读同一条配置，`buildBody()`（`LlmService.ets:427`）拼 body，三处调用：流式 :182、非流式 :323、记忆抽取 :410。
- 抽取固定 `EXTRACT_TEMPERATURE = 0.1`，与 UI 档位无关（要稳定可解析的 JSON）。改完下一句就生效，无需重启。

### 16.2 真问题：模型不认 temperature
- 实测用户当前模型是 **deepseek-flash**：思考型，DeepSeek 官方文档写明「思考模式不支持 temperature / presence_penalty / frequency_penalty，设置不报错但也不生效」→ 发给它 = 白改，观感就是「滑块是摆设」。
- OpenAI o1/o3/o4 更狠：Chat Completions 传非默认温度直接 400。
- 但 OpenAI 格式下 DeepSeek 支持 `reasoning_effort: low|medium|high|max`（官方 thinking_mode 文档「思考强度控制」一栏）。
- 处置：新增 `service/ModelCapability.ets` 按模型名判能力，`buildBody()` 二选一：
  - 普通模型 → `temperature`；
  - 思考/推理模型（reasoner/thinking/qwq/-r1/deepseek-v4/deepseek-flash、o1~o9）→ `reasoning_effort`（`effortFor()`，四档直译 low/medium/high/max，自定义温度按区间就近归档）；
  - 两个都不吃（o1-mini / o1-preview）→ 两个字段都不发。
- **绝不同时发**：温度对思考型模型无效，两个都发只会让日志更难判断谁生效。
- 每次请求打一行 hilog：`请求体：model=X，temperature=0.7` 或 `reasoning_effort=medium`；排查「调了没反应」先看这行（`hilog -x -T LlmService`）。

### 16.3 界面（别再留死控件）
- 「思考强度」卡片右上角小标签随模型变：普通模型 `温度档位`，思考型 `推理档位`；档位徽标 `温度 0.2` ↔ `推理 low`。
- 温度滑杆**只在模型支持温度时渲染**；不支持时整块换成「档位映射说明 + 想调温度就换 deepseek-chat」。
- 底部固定一行状态（绿点 = 生效 / 橙点 = 语义已切换），文案由 `ModelCapability.temperatureNote()` 生成，三种分支：真发温度 / 改发推理强度 / 两个都不发。

### 16.4 实测
- `tools/chat_two_turn.py`（TARGET 改为自动识别 `hdc list targets`，原来写死 192.168.0.106 已失效）：两轮 6.3s / 6.3s 均正常出内容。
- hilog 实证：对话 `model=deepseek-flash，reasoning_effort=medium`；抽取 `reasoning_effort=low`；无 400。

## 十七、「用到 N 次」到底怎么算（2026-11-29 晚）

### 17.1 为什么以前永远是 0（两个断点叠加）
- 计数只写在 `MemoryDao.recall()` 里，而 `recall()` 用的是**整句 LIKE**（`%关键词%`）。
  中文长句几乎不可能原样出现在记忆正文里 → SQL 一条都匹配不到 → 一次都不自增。
- 更致命的是：`recall()` 的结果当时**根本没进 prompt**（`LlmService.buildSystemPrompt` 里
  `memorySection` 非空就直接 return，`profile/recalled` 被忽略），所以即便涨了也是假数。
- 真正进 prompt 的固定段是 `buildContextSection` 里的 `listAll(12)`，那条路径**完全不碰 accessCount**。
- 旧分词 `extractKeywords` 把「≥12 字且无标点」的整段丢掉，用户那种长句连关键词都提不出来 →
  `recall()` 根本没被调用。

### 17.2 现在的语义
- **「用到 N 次」= 这条记忆真的被写进本轮 system prompt 的次数**，不是「关键词撞上几次」。
- 结算点唯一：`MemoryService.buildContextSection()` 预算裁剪**之后**，用
  `MemoryDao.bumpAccessMany(ids)` 一条 `UPDATE ... WHERE id IN (...)` 批量 +1（100 条一片）。
  被预算裁掉的记忆不计。
- 关键词召回用 `MemoryPolicy.terms()` 的 2-gram 词元（SQL 只做粗筛，内存里按命中词数排序，
  词元 ≥3 时要求命中 ≥2 个，挡掉「的/一下」这类噪声）；命中的记忆作为
  `[相关记忆 · 关键词命中]` 段**真的进 prompt**，所以它涨的数字也是真的。
- 界面文案：`用到 N 次` / 从未进过上下文时显示 `还没用到`（不再是「命中 0 次」）。

### 17.3 验证
- 真机：装包前 3 条记忆全是「还没用到」→ 跑两轮对话 → 全部变「用到 2 次」→ 再装一次重跑两轮 → 「用到 4 次」。
- hilog：`记忆段：3 条进上下文（0 条关键词相关），估算 452 tokens`（`hilog -x -T MemoryService`）。
- CodeLinter：改动文件 0 error，全量仍 29 条已知 warn。

## 十八、便签页与分类弹层（2026-11-29 晚）

### 18.1 卡片可点区域
- 标题与正文**都**绑 `openEditor(note)`（回收站分类除外）；正文不设 `minHeight`，避免 44vp 热区把卡片撑高。
- 卡片根节点仍禁止绑整卡 onClick —— 会吞掉置顶 / 星标 / 恢复 / 删除按钮的点击。

### 18.2 分类弹层 = 遮罩 + 浮层卡片
- 结构：`Stack` 里放 `遮罩 Column(全屏, rgba(0,0,0,0.05), 点击收起)` + `Row(padding 左右 18、top = headerTop + 62)` 包 `folderMenuCard()`。
- 卡片 `padding(8)` + `borderRadius(16)` + `shadow({radius:30, color:'#26000000', offsetY:12})`。
- 内容用 `Scroll` + `constraintSize({ maxHeight: 460 })`：实测压到 150 时能截断、内部滚动、页面本身不动；恢复 460 后条目少时卡片自适应高度（不会留白）。
- 行高 `constraintSize({minHeight:44})`，行间 `space:2`；固定分类与文件夹 / 新建之间各有一条 0.5px `#EBEFEC` 分割线。
- 图标统一走 `LineIcon`（新增 `ic_list` / `ic_star` / `ic_folder`），不再混用 ▤ / ★ / ⌫ / □ 字形；左侧一律 `#8C8C8C`，选中态只靠浅绿底 + 右侧绿勾。

### 18.3 踩过的坑：`calc(100% - 36px)` 里的 px 是物理像素
- 1260px 宽的屏幕上 36px ≈ 12vp，卡片宽度直接超出屏幕右侧被裁（对勾贴边）。
- **结论：ArkUI 里给容器做「屏幕留白」不要用 calc + px**，改用 `width('100%')` + `padding({left/right:18})`。
- 已顺手把便签页两处 `calc(100% - 36px)` 也改成百分比 + padding。

### 18.4 我的记忆
- 正文 `maxLines(2)` + Ellipsis（原 3 行），完整内容在编辑页。

## 十九、品牌改名 MemoAI + 关于页 + 空态指引（2026-11-29 夜）

### 19.1 改名范围（只改展示名，不动 bundleName）
- `AppScope/resources/base/element/string.json`：`app_name` → **MemoAI**，`app_description` → 「会记住你的 AI 伙伴」。
- `entry/src/main/resources/base/element/string.json`：`module_desc` / `entry_ability_desc` / `entry_ability_label` → MemoAI。
- 界面：设置页页脚「MemoAI · 数据默认仅存本机」；`LlmService` 的 system prompt 里「你是「MemoAI」里的私人 AI 助手」。
- **`bundleName` 保持 `com.workbuddy.memorymate`**：改它等于换一个应用，装机数据、签名与设备授权全部重来，没有任何好处。

### 19.2 关于页 = 独立子页（不是设置首页的一个分组）
- 设置页「关于」分组只剩一行 `SettingRow({ icon:'robot', title:'关于', subtitle:'MemoAI' })` → `panel='about'`。
- `components/AboutView.ets`：品牌头（`ic_robot_hero.svg` 84vp + MemoAI + 一句话 + 版本胶囊）+ 两行入口（开源许可 / 开源仓库）+ 页脚隐私说明。
- 版本号仍来自 `bundleManager.getBundleInfoForSelfSync(...).versionName`，由 SettingsView 读好后用 `@Prop` 传入，AboutView 自己不碰系统接口。
- **仓库点击用系统浏览器打开**：`Want{ action:'ohos.want.action.viewData', entities:['entity.system.browsable'], uri: REPO_URL }` + `getUIContext().getHostContext()` 转 `UIAbilityContext.startAbility()`；失败只弹 Toast，不阻断页面。
- 返回层级：`licenseFrom` 记住许可页来源。`关于 → 开源许可` 返回落在「关于」，设置首页 → 许可 返回落在设置首页。

### 19.3 子页的对外入口（空态「去配置」）
- 对话页空态在没配 Key 时给「去配置」：写 `AppStorage('settingsPanel','providers')` + `AppStorage('navTab',2)`。
- `Index` 用 `@StorageLink('navTab') @Watch('onNavTab')` 消费后立刻复位 `-1`；`SettingsView` 用 `@StorageLink('settingsPanel') @Watch('onExternalPanel')` 打开对应子页再清空。**两个 key 都必须「消费即清」**，否则下次进页面会被重复触发。

### 19.4 聊天空态：给操作指引，不给一句空话
- 结构：AI 头像 → 「和「昵称」聊点什么」→ 「说过的会记住，下次不用重复」→ 3 行 tips 卡片 → 「对话、记忆与便签只存本机」。
- 三行 tips：配 Key（已配显示灰标「已配置」，未配显示绿标「去配置」且整行可点）/ 长按说话 / 记忆与便签注入。
- `historyLoaded` 门闩：`listRecent(40)` 没回来之前不渲染空态，否则冷启会先闪一下操作指引再跳出历史消息。

### 19.5 坑：实心 SVG 的 colorFilter 不生效（真机实测）
- `ic_*_fill.svg`（根节点 `fill="#000000" stroke="none"`）经 `LineIcon` 着色后**仍是纯黑**，采样 (0,0,0)；同结构的描边图标（`fill="none" stroke="#000000"`）着色正常（#059669）。
- 结论：**新写的界面一律用线性图标**（`filled: false`）。~~设置页存量实心图标目前是黑色，属已知遗留~~
  → 已在第二十章 20.3 收口：`SettingRow` 全部改为线性，设置页不再出现黑色实心块。

### 19.6 「有没有配 Key」只能问当前服务商
- 空态「已配置 / 去配置」的判断必须走 `ProviderDao.getEnabled().apiKey`（与 `LlmService.resolveActiveConfig` 同一条路）。
- **不要用 `ConfigService.isConfigured()`**：多服务商改造后它读的 `apiKey` / `endpoint` 是旧单服务商字段，常年为空 → 明明能聊天却显示「去配置」。

## 二十、设置页间距规范 + 线性图标收口 + 步进器卡片化（2026-12-03）

### 20.1 设置页统一间距（子页只写内容，不写壳）
之前每个子页各写各的内边距，`top` 出现 4 / 8 / 12 三种，左右还有 **双份 16**（SettingsView 给一次、子组件再给一次），
「对话命令速查」「播放音色」的卡片明显比「服务商管理」窄一圈。现在收口到一处：

| 位置 | 值 |
|---|---|
| 页面左右边距 | 16 |
| 标题栏 → 首张卡片 | 16 |
| 卡片 → 卡片 | 12 |
| 卡片内边距 | 16 |
| 卡片内行最小高度 | 46 |
| 底部留白 | 104（避开悬浮导航 68 + 24 + 12） |

- **规范只写在 `SettingsView` 的子页容器里**：`Scroll > Column` 用 `padding({left:16,right:16,top:16,bottom:104})`。
- 子组件（`CommandHelpView` / `VoiceSettingsView` / `AppearanceSettingsView` / `AvatarSettingsView` /
  `ChatParamSettingsView` / `ProviderSettingsView`）**不再自带左右 padding、不再自带顶部 padding、不再自带底部 104**。
- 子组件也**不要再套 `Scroll`**：外层已经有 Scroll，双层滚动会互相抢手势（`AppearanceSettingsView`、
  `VoiceSettingsView` 原来各嵌一层，已移除）。Scroll 的子节点上也不要写 `layoutWeight(1)`。
- 例外：`LicenseView` / `WebDavView` 自带白卡外观的，卡片内边距留在自己身上（16），外层只给 `#FFFFFF + radius 16 + shadow`，
  避免双层 padding。`WebDavView` 就是这么处理的。

### 20.2 标题栏只有一层（服务商详情页去掉自绘标题）
- 旧版进入「编辑服务商」时是 `‹ 服务商管理` 叠 `‹ 编辑服务商`，两级返回箭头 + 两级标题压在一起。
- 现在详情页**不再自绘标题行**，只留一段功能介绍文字（新增/编辑两套文案）；标题由 `SettingsView` 的标题栏统一给。
- 子页把开合状态回调给外层：`ProviderSettingsView({ onDetailChange: (open, editing) => {...} })`，
  `SettingsView` 用 `@State providerDetailOpen / providerEditing` 决定 `panelTitle()` 返回「服务商管理 / 编辑服务商 / 添加服务商」。
- **标题栏的 ‹ 也要能先关详情**：`goBackPanel()` 里先 `backNav.popFor('providerDetail')`，返回 true 就只关详情，
  再点一次才退出整个面板。只加标题不加这条，用户点 ‹ 会一步跳回设置首页。

### 20.3 设置页图标全部改线性（关闭 19.5 的遗留）
- `SettingRow` 的 `LineIcon` 从 `filled: true` 改为 `filled: false`。
- 依据：`ic_*_fill.svg` 的 `colorFilter` 实测不生效（纯黑），而 `ic_note / ic_person / ic_cloud / ic_database`
  都是 `fill="none" stroke="#000000"`，与已验证正常的 `ic_palette / ic_robot` 同构，能稳定染成 `#059669`。
- 效果：「对话命令速查 / 我的记忆 / WebDAV 同步 / 头像设置」与「外观设置 / 关于」同一套绿色线性语言。
- 仍保留实心的地方（不要再改）：聊天页头像小标 `person fill`、停止按钮 `stop fill`、头像设置的大占位图 —— 这些是图形本体，不是列表图标。

### 20.4 步进器改「卡片式」（与 SegmentedControl 同构）
- `StepperRow` 外框改成和 `SegmentedControl` 完全一样：`height 36 / padding 3 / bg #FFFFFF / radius 10 / border 1 #E5E5E5`。
- `±` 变成框内的 34×28 圆角键（`#F2F6F4`，按下 `#E4EDE8`），到边界时变 `#FBFCFC` + 字色 `#CFCFCF` 且不可点。
- 中间数值最小宽 56，`+` 不再被数字长度推着走。
- **`±` 键必须是独立 `@Component`（`StepperKey`），不能是 `@Builder`**：`@Builder` 参数按值传递，
  到达边界时 `canMinus/canPlus` 变了子树不重刷，按钮不会变灰（和 SettingsKit 里那条老坑同因）。
- 属性名**不能叫 `enabled`**：与 `CustomComponent` 基类的 `enabled()` 冲突，编译报 10505001。改叫 `active`。

### 20.5 对话命令速查文案
- 「记住…」示例改为：「记住我喜欢简洁的回复，回复内容不超过30字」。
- 删掉后半句「不用等 AI 回复」（示例里已经在教怎么写约束，这句说明是多余的）。

## 二十一、空态误报「已配置」+ 长按删错 + 气泡宽度统一 + 命令重复注入（2026-12-03 夜）

### 21.1 「明明没配 Key 却显示已配置」：刷新方向反了

`ChatView.refreshReady()` 本身没错（读 `ProviderDao.getEnabled()` 的 apiKey），错在**触发时机**：

| | 旧行为 | 结果 |
|---|---|---|
| 广播点 | `Index.switchTab(2)` 进设置页时 `setOrCreate('settingsEnter')` | 广播发生在**改动之前** |
| 监听方 | `ChatView` 的 `@StorageLink('settingsEnter')` | 改完 Key **回到对话页没有任何信号** |

所以「进设置 → 清空 Key → 回对话」这条最常见的路径上，`llmReady` 永远停在上一次的值。
修法：

- `Index.switchTab(0)` 广播 `chatEnter`，`ChatView` 监听它 → 读的是「回到对话」这一刻的真实状态。
- 判断口径收紧成「服务商存在 + apiKey 非空 + baseUrl 非空」，和 `LlmService.resolveActiveConfig` 一致。
- `try/catch` 兜底：**读库失败一律当未配置**。宁可让用户多点一次「去配置」，也不能没 Key 时显示已配置。
- 加一行 `Logger.info`：`配置状态：已配置/未配置（服务商=… ，key=有/空）`，下次再出这类问题直接看日志。

### 21.2 长按删除删错：ForEach 闭包捕获的 index 是旧的

`ForEach` 的 key 用的是 `msg.id`，删掉一条之后其余节点 **key 没变 → 不重建**，
于是 `LongPressGesture` 闭包里捕获的 `index` 还是删除前的下标。表现是「删第 3 条，再长按第 5 条，删的是第 6 条」。

- 改成**传 `msg` 本体**：`confirmDeleteMessage(msg)` 存 `pendingDeleteId` + `pendingDeleteAt`（老数据没 id 时按 createdAt）。
- 弹窗确认时用 `indexOfMessage(id, createdAt)` **重新定位**再删 —— 弹窗停留期间列表也可能变（流式回复落库）。
- 同类问题一并修：朗读高亮 `playingIndex`（下标）→ `playingKey`（`msgKey(msg)` = id / createdAt）。

**通用结论**：凡是「点了之后还要等一等才生效」的操作，都不要捕获 ForEach 的 index，改用 id。

### 21.3 气泡比输入框窄：List 量宽度量的是内容宽

`List` 上有 `padding({left:16,right:16})`，`onAreaChange` 返回的 `newArea.width` 是**扣掉 padding 的内容宽**，
再减一次 `BUBBLE_MARGIN*2` 就变成「输入框 100%、气泡 91%」。

- 量宽度改到根容器（全宽），`bubbleMaxWidth = 全宽 − 32`；List 的 padding 仍是 16，两者对齐。
- `TEXT_SLACK` 6 → 2：长文本气泡能真正撑到与输入胶囊同宽。
- 便签页左右 18 → 16，与对话页、设置页统一成 16。

### 21.4 命令消息重复注入：一句话进了三四次 prompt

「记住我喜欢简洁的回复」这条命令，旧版会同时出现在：

1. `history`（作为 user 消息发给模型）
2. 记忆段「用户画像 · 长期重点」（它就是那条记忆）
3. 记忆段「近期话题摘要 · 用户原话摘录」（从 chat_messages 摘的）
4. 记忆段「最近对话」（同样是 chat_messages）
5. 「相关旧事 · 按需检索」命中同一条

而且用户把记忆删掉后，**chat 里的旧命令会把内容重新"说"给模型听**，等于删除不生效。

- 新增 `CHAT_LOCAL_MARK = '#local'`（写在 `chat_messages.usedMemoryIds` 里，老库不用迁移，该字段本来只写不读）。
- 命令消息与它的一行回执入库时打上标记；`ChatView.rebuildHistory()` 与 `MemoryService.buildContextSection()`
  双双跳过带标记的消息，以及「命令 → 紧随其后的 assistant 回执」这一对（兼容改动前的旧数据）。
- 结果：同一句话在 prompt 里只剩**记忆段那一条**，token 省下来，删除也真的生效。
- 命令仍然留在界面上当聊天记录，只是不再进上下文。

---

## 二十二、记忆上下文重构：主动记忆不缩、摘要去重、淘汰顺序反转（2026-12-03 深夜，1.02）

一次性审查记忆链路，发现四处「白烧 token 且效果更差」的问题，本轮全部改掉。改逻辑时**必须同步改
「关于 → 记忆是怎么工作的」里的数字**（`MemoryGuideView.ets` 顶部有对照表）。

### 22.1 两类记忆分开对待

| | 判据 | 上下文里的待遇 |
|---|---|---|
| 主动存入 | `source==='manual'` 或 `predicate==='记住'` 或 `tags` 含 `explicit` | 全文注入，**不 trim**；单独 12000 估算 token 预算；超了整条跳过，绝不截半条 |
| 自动抽取 | 其余 | 单条压到 120 token 内，最多 12 条；与检索/摘要共享 2200 预算 |

- 为什么三选一而不是只看 tags：老版本写入的数据没有 `explicit` 标记，用户已经存进去的人设模板
  不能因为升级就变成"会被截断"的那一类。`addManualFromText` 现在会写 `explicit`。
- **第一条主动记忆无条件装入**（哪怕自己就超预算）：用户刚交代的人设必须完整在场，这是「不要一刀切」的底线。
- 主动记忆段标题是 `[我主动让你记住的内容 · 完整原文]`，排在自动事实之前 —— 它最能定义"该怎么回答我"。

### 22.2 摘要与「最近对话」互不重叠

旧版两段都从最后一条往回取：摘要取最后 12 条用户原话（每条 ≤100 token），最近对话取最后 8 条消息，
同一句话在 prompt 里出现两遍，白烧 300~500 token/轮。

- 现在 `summaryEvents = eventRows.slice(0, len - recentMessages)`，摘要只覆盖最近对话**之前**的那一段。
- 淘汰顺序也反转了：旧版先删「关键词相关记忆」、最后才删「近期对话」，等于把和当前问题最相关的证据
  第一个扔掉。现在是 `摘要 → 检索 → 自动事实 → 关键词相关`（摘要重复度最高，先砍；相关记忆最后砍）。
- 检索结果再排除一次已出现在「最近对话」里的消息 id。

### 22.3 `searchByTerms` 的 AND/OR 优先级坑（真 bug）

```ts
// 错：a OR b OR c AND createdAt>=? → 只有最后一个 like 受时间约束
// 对：(a OR b OR c) AND createdAt>=? AND usedMemoryIds<>'#local'
predicates.beginWrap();
for (...) { like / or().like }
predicates.endWrap();
if (since > 0) predicates.and().greaterThanOrEqualTo('createdAt', since);
predicates.and().notEqualTo('usedMemoryIds', CHAT_LOCAL_MARK);
```

- 后果一：「换个新上下文」后的检索其实没被边界限制住，前几个关键词命中的旧消息照样漏回来。
- 后果二：命令原文（记住…）会从「相关旧事」段漏进 prompt —— 上一轮修的重复注入漏了这条路径。
- `CHAT_LOCAL_MARK` 常量从 `MemoryService` 挪到 `MemoryDb`，三处（ChatDao / MemoryService / ChatView）
  统一从那里 import，避免 SQL 层再手写一遍魔法字符串。

### 22.4 其它

- `listFactsText` 用 `MemoryDao.count()` 报总数（之前 `listAll(30)` 取多少报多少，超过 30 条就谎报）。
- 删掉死代码 `recallForChat` / `RecallResult`，删掉 `MemoryPolicy` 里四个从未被读取的配置项
  （`maxSessionInputTokens` / `reservedTokens` / `maxTurns` / `maxAgeMinutes`）——留着只会让人以为调了有用。
- 关于页新增「记忆是怎么工作的」入口（`MemoryGuideView`），子页返回走 `guideFrom`，与开源许可同构。
  版式沿用命令速查：白卡 + 浅灰分组标题 + 0.5vp 分割线，页边距由 SettingsView 子页容器统一给。

**仍未做**：`importSnapshot` 恢复时不保 id（`notes.memoryIds` 会错指）、每轮对话额外一次抽取调用、
`accessCount` 语义（主动记忆每轮 +1 是符合定义的，暂不改）。

---

## 二十三、备份与恢复：本机快照 + WebDAV 收进同一页（2026-12-04，1.02）

### 23.1 页面

「我的 → 备份与恢复」（`BackupView.ets`，原 `WebDavView.ets` 已删除）。两段：

1. **本机备份** —— `LocalBackupService` 把整库快照写到 `files/backups/memoai-YYYYMMDD-HHmmss.json`，
   最多保留 10 份（`KEEP_MAX`，超出按时间删最旧）；列表里可单份恢复 / 删除。
2. **WebDAV 云端** —— 原表单原样收进来（地址 / 用户名 / 应用密码 / 自动上传 / 测试连接 / 上传 / 恢复）。

两条路**共用** `BackupSnapshot` 与 `MemoryService.importSnapshot()`，只有"存到哪"不同。
恢复逻辑绝不能写两份，否则迟早出现"云端能恢复、本机恢复错位"。

### 23.2 恢复的三条铁律

旧 `importSnapshot` 用普通 `insert` 逐条写回，有三个隐患，本轮全修：

| 铁律 | 不这么做会怎样 |
|---|---|
| **保留原 id** | id 被重新分配，而 `notes.memoryIds` 存的是旧 id —— 所有便签的「已记住 N 条」指向别人的记忆或悬空。`MemoryDao.restore` / `NoteDao.restoreFromSnapshot` / `ChatDao.restore` 连 id 一起写 |
| **整库单事务** | 先删后写，中途失败留下半空库，原数据已没了。`MemoryDb.transaction()` 包住 DELETE + 逐条 INSERT，失败整体回滚 |
| **时间戳原样写回** | 刷成 `Date.now()` 会让便签排序、对话先后全乱。恢复走专用 `restore*`，不走会刷新 `updatedAt` 的普通 `insert` |

补充：

- **恢复后 `ChatContextService.clear()`**：备份可能拍在「换个新上下文」之前，旧边界会指向比所有恢复消息都新的时间点，结果界面有聊天记录、`history` 却是空的。
- **广播 `Events.DATA_RESTORED`**：`ChatView` 监听后整表重读消息并重建 history；不重读的话用户接着发消息，模型还能看见数据库里已不存在的旧对话。
- **恢复前自动留回滚点**：`BackupView` 在覆盖前先 `LocalBackupService.create()`，失败则中止恢复 —— 不能"旧数据没了、新数据也没进来"。
- **自动上传的空库保护**：`autoSyncIfEnabled()` 在本机记忆/便签/对话全为空时直接跳过，避免冷启动把云端唯一备份覆盖成空。

### 23.3 快照格式 v2

`version: 2` 增加 `folders: string[]`（空文件夹也要备份，否则恢复后分类会少几个）。
导入同时接受 v1：没有 `folders` 时从 `notes[].folder` 反推。`FolderDao.restoreAll()` 整表重建，
避免恢复旧备份时后来新建的文件夹残留。

**备份内容**：记忆 / 便签（含回收站）/ 对话 / 文件夹。
**不含**：服务商与 API Key、头像、外观 —— 属隐私取舍，页面上已写明"换机后需重新配置"。

### 23.4 顺手收紧自动抽取

`ingest()` 是每轮对话之外**额外**一次模型调用，之前每轮必发：

- 少于 8 字、短问句（问号结尾且 <40 字）、一分钟内重复同一句 → 跳过（`shouldExtract()`）；
- `LlmService.extractFacts(text, maxChunks = 3)`：默认最多 3 块 ≈ 5400 字；便签「喂给 AI」是显式操作，传 20。

### 23.5 已知限制

- 私有目录里的那份备份用户拿不到、卸载即删（已在 1.04 补上「导出到文件」，见第二十五章）。
- 云端只有一份固定文件名快照，没有多版本；上传即覆盖。

---

## 二十四、备份拆两页、清空记忆补事件、外观字号全页跟随（2026-12-04，1.03）

### 24.1 备份与恢复拆成「入口页 + 两个子页」

原来一个滚动页里塞着本机列表和一整套 WebDAV 表单，用户反馈"太挤"。现在：

| 页面 | 文件 | 内容 |
|---|---|---|
| 备份与恢复 | `BackupView.ets` | 只有两个 `SettingRow`：本机备份（N 份 · 今天 00:30）/ WebDAV 云端（已同步 · 时间），副标题即状态，不点进去也知道有没有备份 |
| 本机备份 | `LocalBackupView.ets` | 立即备份 + 备份列表（时间 / 自动标记 / 大小 / 恢复 / 删除） |
| WebDAV 云端 | `WebDavBackupView.ets` | 地址 / 账号 / 应用密码 / 自动上传 / 测试 / 上传 / 恢复 |

- 菜单行 `SettingRow` 从 `SettingsView.ets` 挪到 `SettingsKit.ets` 并导出 —— 子页要用，
  但子页反向 import `SettingsView` 会形成循环依赖。
- `panel` 新增 `backupLocal` / `backupDav`，返回键与标题栏都先回 `backup`（入口页）再退设置首页，
  避免从子页直接跳回首页、用户以为迷路。
- 两页共用 `LocalBackupService` / `WebDavService` + `MemoryService.importSnapshot()`，恢复逻辑只有一份。

### 24.2 本机备份与恢复的加固（`LocalBackupService`）

| 改动 | 为什么 |
|---|---|
| 先写 `.tmp` 再 `rename` | 写到一半被杀 / 空间不足时，坏文件不会出现在列表里，也不会被 `trim()` 当成"最旧的一份"挤掉好文件 |
| 同一秒内重名自动 `-2` | 「立即备份」连点两次、或恢复前自动回滚点与手动备份撞在同一秒，会互相覆盖 |
| 自动回滚点命名 `memoai-auto-*` | 列表里能标出「自动」，用户分得清哪份是自己建的 |
| 新增 `inspect(name)` | 点「恢复」先只读解析，把"这份里有记忆几条 / 便签几条 / 对话几条"写进确认弹窗，覆盖前知道自己在覆盖什么 |
| 列表跳过 < 20 字节的文件 | 历史上写坏的残留不再混进列表 |
| 删除加二次确认 | 之前点一下就删掉备份文件，误触代价太大 |

### 24.3 「清空全部记忆」为什么看起来没删对话

数据库其实删了（`DELETE FROM chat_messages`），问题在 UI 层：Tabs 一次性创建，对话页不会重新
`aboutToAppear`，内存里的 `messages` 还挂着旧消息；下一条消息进来时 `rebuildHistory()` 又按这份
旧数组重建上下文 —— 清空等于没生效。

修法（`MemoryService.clearAllMemory()`）：

1. `ChatContextService.clear()`：旧的「换个新上下文」边界必须归零，否则恢复/清空后边界仍指向未来某个时间点；
2. `Events.notifyDataRestored()`：对话页整表重读（复用恢复备份的通道）；
3. `Events.notifyMemoryChanged()`：我的记忆列表刷新。

`ChatDao.clear()` 同时从谓词删除改成 `DELETE FROM chat_messages`：整表清空没有条件可写错。

### 24.4 外观设置只有部分文字跟着字号变（真 bug）

`uiFont()` 依赖模块级 `uiScale`，自身不是响应式的。父组件 `config` 变化会重跑 build，
但**子组件的 `@Prop` 没变就不会重建**，子组件内部的 `uiFont()` 也就不会重新执行 ——
于是「显示模式 / 列表视图」这 8 个字（`labelSize` 由父组件按值传入）会变，其余行全部不动。

修法：

- 外观页新增 `scaleNow() = AppearanceService.scaleOf(config.bodyFontSize)` 与 `f(n)`，
  所有字号都由父组件现算后传入（`textScale`）；`FontValueRow` / `StepperRow` / `StepperKey` / `SwitchRow`
  用 `Math.round(base * textScale)` 取字号。
- `SettingsSectionTitle` / `SegmentedControl` / `OptionRow` 增加可选 `textScale`（默认 0 = 原行为），
  只在外观页传值，其它设置页不受影响。
- **属性名不能叫 `scale`**：与 `CustomComponent` 基类/通用属性冲突（10505001），实际用了 `textScale`。
- 用 `config.bodyFontSize` 现算而不是等 `persist()` 里的 `uiScale`：否则每次点 ± 会先按旧比例渲染一帧，
  观感是"点一下没反应、再点才变"。

补充（同一天发现，同一根因）：**设置首页也是常驻页面**。子页只是盖在首页上，改完字号退回来时
`SettingsView` 不重建，`SettingRow` / `SettingsSectionTitle` 的 `@Prop` 也没变 —— 首页整体仍是旧字号。
现在 `SettingRow`、`SettingsSectionTitle` 各自 `@StorageLink(AppearanceService.VERSION_KEY)` +
`@Watch` 同步 `textScale`；`SettingsView` 复用已有的 `appearanceVersion` 监听，在 `reloadHeaderTop()`
里一并更新 `textScale` 并用 `f(n)` 取字号。`AppearanceService.currentScale()` 供这些常驻组件读取当前系数。

**同样不能把方法/属性命名成 `scale`**（与通用属性冲突，见上面 10505001）。

### 24.5 便签编辑页两个按钮拉开

`NotesView` 编辑页底部原来 `Row({space:10})` 左对齐，「喂给AI / 已记住」与「删除便签」只隔 10vp。
改成 `.justifyContent(FlexAlign.SpaceBetween)`：主动作在左、破坏性操作贴右，误触概率和视觉分组一起解决。

---

## 二十五、备份能带出应用了：DocumentViewPicker 导出/导入 + 标题字号统一（2026-12-04，1.04）

### 25.1 导出到文件 / 从文件恢复（`LocalBackupService`）

之前「本机备份」只写私有目录 `files/backups`，用户拿不出来、卸载即删 —— 只有回滚价值，没有迁移价值。
本轮补上系统文件选择器这一环：

| 方法 | 做什么 |
|---|---|
| `exportToFile()` | `exportSnapshot()` → `DocumentViewPicker.save({newFileNames:[MemoAI-YYYYMMDD-HHmmss.json]})` → 按返回的 uri 写文件。返回 uri，用户取消返回 `''` |
| `pickFile()` | `DocumentViewPicker.select({fileSuffixFilters:['.json']})` → **只读解析**，返回 `ExternalBackupInfo`（uri/文件名/三类条数/导出于），不碰数据 |
| `restoreFromFile(uri)` | 重新读一次文件再 `importSnapshot()`；文件被改过/移走就明确失败 |

要点：

- **写/读都用 uri，不当普通路径用**。picker 给的是 `file://docs/...`，写用 `fs.open(uri, WRITE_ONLY|CREATE|TRUNC)` + `write` + `fsync`，
  读用 `fs.open(uri, READ_ONLY)` + `fs.stat(fd)` + `fs.read(fd, buffer)` + `util.TextDecoder`（`fs.readText` 只吃沙箱路径）。
- **导出打包的是当前数据**，不是复制私有目录里那份旧备份 —— 用户要的是"现在这一刻的快照"。
- **取消不算失败**：`exportToFile` 返回空串时页面不留"已导出"的假回执。
- 界面分两张卡：「本机备份」（私有目录，快速回滚点）与「导出与导入」（实体文件，换机/拷电脑）。
  覆盖恢复前仍先 `create(true)` 存回滚点，存不下就中止。
- 快照格式、`importSnapshot`、`folders` v2 兼容全部复用，没有第二套恢复逻辑。

### 25.2 标题字号统一（`AppearanceService`）

`TITLE_PAGE = 22` / `TITLE_SUB = 18` 两个常量 + `AppearanceService.titleSize(config, base)`。

之前同一层级的标题三个尺寸：对话顶部昵称 18、便签分类名 20、设置「设置」22，而且对话/便签那两个
**完全不跟随字号设置**。现在：

- 三个一级页面标题统一 `TITLE_PAGE`，设置子页标题 `TITLE_SUB`，便签子页（编辑便签 / 转移到文件夹 / 关联记忆）
  标题与返回箭头也走 `titleSize()`；
- `titleSize()` 收 `config` 而**不是**读模块级 `uiScale`：`config` 是 `@State`，改了才会触发重绘；
  读模块变量在子组件 `@Prop` 没变时不会重跑（和 24.4 同一个坑）；
- 三个主页面的标题栏内边距统一成 `left/right 16 · top 8+headerTop · bottom 8`（原来 20/16/16 与 10/8/10 三种）。
  设置页标题左边距 20 而卡片是 16，标题和卡片的左边缘本来就差 4vp，这次一并对齐。

### 25.3 子页字号全部接入 `uiFont()`

`LicenseView` / `CommandHelpView` / `WebDavBackupView` / `LocalBackupView` / `VoiceSettingsView` /
`ProviderSettingsView` / `BackupView` 里的 `fontSize(N)` / `lineHeight(N)` 字面量全部改成 `uiFont(N)`。
此前这些页面完全不跟随字号设置，和「关于」「头像设置」并排看，同样是子页却一个会变大一个不变。

**注意**：这些子页是在 `panel` 切换时新建的，进去时读到的就是当前 `uiScale`，所以不需要再各自订阅
`VERSION_KEY`；需要**实时**变化的只有常驻页面（三个主页面、`SettingRow`、`SettingsSectionTitle`）。

## 二十六、真机装机 + 昵称标题截断/字重修正（2026-12-04，1.05）

### 26.1 无线调试与装机的两个坑

- 该版本 `hdc` **没有 `connect` 子命令**，无线调试是 `hdc tconn <ip>:<port>`，连上后 `list targets -v` 会显示 `TCP / Connected`。
- `hdc file recv /data/local/tmp/x.jpeg ./x.jpeg` 在 Git Bash 里会被 MSYS 改写路径（报 `path:D:/.../data/local/tmp/...`），
  必须加 `MSYS_NO_PATHCONV=1`。

### 26.2 对话页昵称被截断成「~ 爱聊天的兔…」

原写法是 `Blank() + Text(constraintSize({ maxWidth: '62%' })) + Blank()`。`constraintSize` 的百分比
按**扣掉左右各 44 固定占位后**的剩余宽度解析（448 − 88 = 360，62% ≈ 223vp），22fp 下
「~ 爱聊天的兔兔 ~」十个字符放不下，末尾的 `~` 被省略号吃掉。

改成 `layoutWeight(1) + textAlign(TextAlign.Center)` 占满中间区；左右各 44 的占位等宽，标题依然真正居中。
`maxLines(1) + Ellipsis` 保留，超长昵称仍优雅截断。

### 26.3 三处大标题的「看起来不一样大」

字号都是 `titleSize(TITLE_PAGE)` = 22 × scale，但字重/颜色没统一：

| 页面 | 字重 | 颜色 |
| --- | --- | --- |
| 对话顶部昵称 | ~~Bold~~ → **Medium** | ~~#333333~~ → **#1A1A1A** |
| 便签分类名 | Medium | #232323 |
| 设置「设置」 | Medium | #1A1A1A |

同字号下 Bold 视觉上大一圈，用户直接感知为「昵称为什么这么大」。三处统一 `Medium + #1A1A1A + letterSpacing 0.6`。

### 26.4 便签分类名限宽

分类名是用户自定内容，补 `maxLines(1) + textOverflow(Ellipsis) + constraintSize({ maxWidth: '56%' })`，
字号放大后长文件夹名不会把「+ 新建」「搜索」挤出屏幕。

### 26.5 大标题回调：22 → 18（1.06）

真机上（正文字号 21fp，缩放 1.235）`TITLE_PAGE=22` 实渲染约 27fp，横排「~ 爱聊天的兔兔 ~」
几乎撑满整行、字面过重，用户直接判定「观感 low」。

`TITLE_PAGE` 22 → **18**，`TITLE_SUB` 18 → **16**（保持「子页比一级小一档」的关系）。
同一设置下实渲染约 22fp / 20fp。三处仍共用 `TITLE_PAGE`，切 Tab 不会跳字号。

**取舍**：18 档下页面标题与卡片内列表项标题（16fp）只差 2fp，层级偏弱；若后续觉得「标题压不住」，
往上调到 20 而不是回 22 —— 22 在放大字号下会重新撑满。

### 26.6 去掉「设置」大标题 + 首个 release 包（1.02）

- 设置页顶部那行「设置」二字已删（2026-12-04 用户要求）。`SettingsView.build()` 里原来那个标题 `Row`
  换成 `Row().width('100%').height(this.headerTop + 8)` —— **只保留状态栏避让高度**，否则 Scroll 会顶到状态栏下面。
  `TITLE_PAGE` 在该文件已无引用，import 一并收窄，避免未使用告警。
- `versionCode` 1070000 / `versionName` 1.02。**versionCode 不能往回退**：`bm install -r` 对低版本直接报
  `9568263 install version downgrade`，要保持手机上已有数据就只能让 code 单调递增，`versionName` 只负责显示。
- release 构建：`assembleHap --mode module -p product=default -p buildMode=release`，产物 `debug:false`、
  786 KB（比 debug 包小一半，无调试符号）。签名沿用 HoKit 的 debug 证书链**可以装**，
  但 `appProvisionType` 仍为 `debug`，受 AGC profile 的设备白名单限制，且不能用于应用市场提审 ——
  真正对外发布需要 AGC 重新申请 release 证书 + release profile。

### 26.7 空标题行的高度怎么算（1.02，按「容器对齐」校准过两次）

删掉「设置」二字后要留一行等高空白，**目标是让设置页第一张卡片与便签页第一张卡片顶边齐平**，
不是让内容回到「带标题时」的位置 —— 这两件事差 62px，踩过两次：

| 写法 | 设置页首卡顶边 | 便签页首卡顶边 | 结论 |
| --- | --- | --- | --- |
| `headerTop + 8` | 内容整体上移 45vp | 317px | 太贴状态栏 |
| `headerTop + f(TITLE_PAGE)*1.5 + 16` | 379px | 317px | 整页低 62px，滑动切换时「上面空一块」 |
| `headerTop + f(TITLE_PAGE)*1.5 - 2` | **318px** | 317px | 对齐（差 1px） |

```ts
Row().width('100%').height(this.headerTop + this.f(TITLE_PAGE) * 1.5 - 2)
```

`f(TITLE_PAGE) * 1.5` ≈ 标题行高；`-2` 是抵消分组标题自带的 `padding top 6` 与卡片间距差。
用 `f()` 而不是写死像素，字号放大时留白同步变宽。

**校准方法**（别靠肉眼估算截图）：`uitest dumpLayout` 导出布局树，取两页
「第一张白色卡片所在 `Column` 的 bounds 顶边」直接比数，比截图对比可靠得多 ——
截图缩放比例不确定，肉眼读出来的 y 和实际布局差过 50px。

**别用 `visibility(Visibility.None)` 或 `opacity(0)` 去「隐藏」标题**：前者不占位等于没写，
后者会把一个不可见文本留在无障碍树里，且字号一变高度就跟着变，比显式算高度更难控。

### 26.8 返回按钮：间距 / 垂直居中 / 48dp 热区（1.02）

用户反馈「‹ 和标题挤在一起，看着像一段整体文本，点返回有误触的压迫感」。抽成 `SettingsKit.BackButton`
统一收口，四个子页共用（设置子页 1 处 + 便签编辑 / 选择文件夹 / 关联记忆 3 处）。

**三点缺一不可**：

| 问题 | 做法 |
| --- | --- |
| 间距太近 | 图标盒右侧 `margin right: 14`；父 Row 不再用 `space: 8` |
| 垂直没对齐 | 图标盒固定 `28×44` + `justifyContent(Center)`，父 Row 显式 `alignItems(VerticalAlign.Center)` |
| 热区不足 | `responseRegion({ x: -10, y: -2, width: 48, height: 48 })` |

**热区不能靠放大盒子**：把盒子做成 48 宽会把标题整体右移 24vp，顶部左对齐全乱。
`responseRegion` 只扩点击范围、不参与布局，视觉尺寸一个像素都不变。

**为什么 8vp 的 space 看起来还是挤**：`‹` 字形自带 6~8vp 左右的边距，`space: 8` 实际视觉只剩 10vp 出头，
字号放大后边距还会变小（字形按比例，盒子不按）。所以间距要给到 margin 14，视觉才有 20vp+。

**验证方式**（别只看截图）：
1. `uitest dumpLayout` 取图标盒 bounds 与标题 Text bounds，算右边距与两者垂直中心是否相等；
2. 点一个**图标盒之外、热区之内**的坐标（如 x=30，盒子从 54 起），确认仍能返回 —— 这一步才能证明热区真的扩了。

实测：设置子页与便签编辑页均是「图标盒右 149px / 标题左 196px」（13.4vp），两者垂直中心都在 202.5px。
