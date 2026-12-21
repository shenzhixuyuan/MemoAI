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

### 26.9 全局动效（1.03，P0 + P1）

**规范收口在 `common/Motion.ets`**，不要再往组件里写裸数字：

| 档位 | 时长 | 曲线 | 用途 |
| --- | --- | --- | --- |
| `FAST` | 120ms | EaseOut | 按压、星标、图标变色 |
| `BODY` | 220ms | FastOutSlowIn | 气泡、搜索栏、展开收起 |
| `PAGE_IN` / `PAGE_OUT` | 280 / 240ms | FastOutSlowIn / EaseOut | Tab 切换、子页 push/pop |

内容位移一律 `SHIFT=10vp`；只有页面转场整屏位移。全部 ≤320ms，不做弹簧 / 3D / 共享元素。

**Tabs 不要同时绑 `index` 和 `controller.changeIndex`**：写 `index` 属性会立即重建内容区（瞬切），
把 `changeIndex` 的动画直接吃掉。只留 `controller` 一个驱动源 + `.animationDuration(Motion.PAGE_IN)`，
`currentTab` 退化为「高亮状态」。实测点击后 50ms 截图能看到新旧两页交叠，动画确实生效。
`switchTab()` 开头必须加 `index === currentTab` 守卫：`changeIndex` 会回触发 `onChange`，
否则「我的」页的 `settingsEnter` 每次切页广播两遍（记忆列表白查一次库）。

**导航选中态**是滑动的浅绿指示块，不是每个 item 自己换底色：
三个盒子 80 宽、间距 4，相邻中心距 84，下标 1 在 0、0/2 在 ∓84，所以不需要测量运行时宽度
（前提是胶囊给定宽 268 = 3×80 + 2×4 + 2×10，宽度不定时平移基准会浮动）。

**子页转场**：`Motion.page()` = `move(END)` + `OPACITY` 非对称。必须挂 `if` **直接包裹**的节点上，
`@Builder` 根是 Column 时要包一层 Stack；Stack 不会影响内部 `layoutWeight`（根仍是 height 100%）。
配合首页 `translate(-10vp)` + `animation(PAGE_IN)`，推进时能透出下层在让位。

**`stateStyles` 的 pressed 会卡住**：点一行进入整页覆盖的子页再返回，那一行会一直带着按下色。
设置行改成自管 `@State pressed`（Down/Up/Cancel + onClick 三处复位）。
同一个坑也会出现在任何「点击后整页覆盖」的可点组件上。

**气泡入场只给 `role === 'user'`**：AI 回复由流式气泡原地变出来，正式气泡再加淡入会和流式节点退场叠成重影。
流式节点只给 enter、不给 exit，否则说完要空等 220ms 才换成正式消息。

**验证方式**：`uitest uiInput click x y; snapshot_display -f ...` 串在同一条 shell 里（click 后立即截，
间隔 <50ms），能抓到 280ms 转场的中间帧；隔 1s 再截一张确认稳定态无残影、无偏移。

### 26.10 对话附件（1.04，图片 / 文件 / 拍照 / 语音）

**请求体形态必须二选一，不能统一发数组**：没有图片时 `content` 发**字符串**，
只有确认支持视觉的模型才发 `[{type:'text'},{type:'image_url'}]`。DeepSeek 收到数组直接 400。
判断在 `LlmService.composeUser`，依据是 `ProviderCapabilityService` 的三层结果。

**能力判定三层**（`ModelCapability` + `ProviderCapabilityService`）：
1. 按模型名前缀猜（纯文本黑名单优先，再查视觉白名单，都没命中算 false）；
2. 用户手动覆盖（服务商详情页两个开关，存 preferences，key 是 `hash(baseUrl|model)`，
   **不存 providers 表** —— 能力是「按地址+模型」的，不是按服务商）；
3. 运行时学习：带图请求失败且错误含 image/vision/unsupported/不支持 → 把该组合记成纯文本，
   下次 + 菜单直接置灰。只有用户**真的拨过**开关（`capTouched`）才写覆盖，
   否则「打开详情→直接保存」会把一次自动判断固化成手动结论。

**实测修正**：`deepseek-chat` 在 2026-12-05 实测**支持图片**（发人像，回复准确描述了发丝、
白衬衫、红色窗框、玻璃窗外水景与逆光）。所以它必须排在 `TEXT_ONLY_PREFIX` 之前特判为 true。
别再按「DeepSeek 全系纯文本」的旧认知改回去。`deepseek-reasoner` / `v4` 未验证，仍按保守处理。

**图片预处理是准入项，不是优化**：12MP 原图约 4MB，base64 后 5.3MB；
在 ArkTS 单线程里 `JSON.stringify` 这个体积的请求体会直接掉帧。
处理：解码 → 按 EXIF 摆正 → 等比缩到长边 1568 → JPEG q82 → 约 190KB（实测 2122KB→188KB，
1176×1568）。重编码顺带丢掉 GPS 等 EXIF，符合「只存本机」的定位。
压缩跑在 `AttachWorker.compressJpeg`（TaskPool），**并发只开 2** —— 9 张 12MP 同时解码会吃掉几百 MB。

**文件不依赖模型**：文本类与 PDF 都在客户端抽文本，拼进正文，所以纯文本模型也能用。
PDF 用 `@kit.PDFKit`：`doc.loadDocument(path)` → `getPageCount()` → `getPage(i).getTextContent()`；
`loadDocument` 只接受**普通路径**，picker 的 URI 必须先复制进沙箱。扫描件抽不到文字时
`text` 为空，气泡显示「无文字」，不要当失败处理。

**cameraPicker 的枚举不在自己身上**：`PickerProfile.cameraPosition` 的类型是
`camera.CameraPosition`（来自 `@kit.CameraKit` 的 camera 模块），写
`cameraPicker.CameraPosition` 编译不过。`cameraPicker` 与 `photoAccessHelper` 的选择器都**不需要权限**，
`module.json5` 不用加 CAMERA / READ_MEDIA。

**弹层必须用系统模态**：`bindSheet` 是正确解。自绘的遮罩/卡片挂在 ChatView 里，
层级永远低于 Index 的底部导航胶囊，实测被导航条切成两半、只露出半截。
`bindSheet` 要设 `showClose: false`，否则系统 × 会压在第四格图标上。

**全屏预览同理，且 `bindContentCover` 在同一节点上与 `bindSheet` 并存时不生效**（实测点了没反应）。
最终方案：把预览层放在 **Index 根 Stack 的最后一个子节点**，路径走
`AppStorage 'previewPath'`，`@StorageLink` 双向。这是唯一能盖住导航条的位置。

**历史里的附件只留占位**：`rebuildHistory` 存的是「（发来附件）〔本轮附有 N 个附件…〕」。
真实图片只在当轮发一次；每轮重传会让 token 和流量按图计费滚雪球。
模型照样能引用上文图片 —— 它看得到上一轮自己那段描述。

**清理**：删单条消息要级联 `AttachService.removeFile`，清空对话要 `clearAll()`。
只删库不删文件，沙箱会一直涨（一图 200KB，几百条就是上百 MB）。

## 二十七、联网搜索 · 异步骨架屏 · 云端语音合成（1.04，2026-12-05 夜）

### 27.1 联网搜索（`WebSearchService`）

四家可选，全部走各自原生 HTTP 接口，不引第三方 SDK：**博查 Bocha（默认，国内直连）**、Tavily、
Serper（Google）、Bing（Azure）。端点与字段在 `buildRequest/parse` 两个 switch 里收口，
新增一家只要加一条 `SEARCH_PROVIDERS` + 两个分支。

**结果拼在用户消息末尾，绝不塞 system prompt**：system 是固定前缀，动它会把 DeepSeek 的上下文缓存
整段打掉（命中缓存的部分便宜一个数量级）。`LlmService.composeUser` 的第三个参数就是它，纯文本模型
也能用 —— 搜索结果本质是文字资料，不依赖多模态。

**失败一律降级，不挡对话**：Key 没填 / 超时 / 额度用尽 / 空结果，都只 toast 一句然后按普通对话继续。
联网是加分项，用户的问题不能因为搜索挂了就发不出去。

**关键词要清洗**：只取第一行前 100 字，并在 `【附件：` 处截断。带附件的消息正文里拼着整篇文件，
直接拿去搜等于把一篇文章当 query，还可能把私密内容发给搜索服务商。

**博查的业务错误码不体现在 HTTP 状态上**（200 + `code != 200`），必须自己判 `code`，否则
「Key 无效」会被当成「没搜到结果」，用户永远查不出原因。

结果缓存 30 分钟（同一句追问不重复计费），上限 20 条；`enabled` 开关持久化在 preferences ——
用户上次开着，回对话页还是开着。

### 27.2 异步骨架屏（对话页）

发送到首字之间要经历：落库 → 记忆召回 → 附件转码 → 联网检索 → 等首包，真机上叠加起来 2~4 秒。
这段时间以前只有输入框变「停止」，用户会以为没发出去。现在：

- `isThinking && !isStreaming` 渲染骨架气泡：三条灰条 + 阶段文案
  （`prepStage`：memory / attach / search / think 四态）；
- 冷启 `!historyLoaded` 渲染三个骨架气泡，避免先闪空态再跳出消息；
- 呼吸用 `animateTo` 包住 `skelAlpha`，**不能用隐式 `.animation()`**：它只作用于「本组件」的属性，
  骨架条 opacity 挂在子 Row 上，父容器的 animation 管不到；
- 骨架的形态和即将出现的回复一致（同头像、同气泡宽度、同左对齐），读库完成时不会整页跳一下。

### 27.3 云端语音合成（`TtsService`）

`TtsService` 是朗读的唯一入口，ChatView 只认它；它内部按 `TtsConfig.engine` 分发：

| 引擎 | 接口 | 返回 | 播放方式 |
| --- | --- | --- | --- |
| `system` | CoreSpeechKit（端侧） | 直接出声 | 引擎自己播 |
| `volcano` | `openspeech.bytedance.com/api/v1/tts` | JSON + base64 mp3 | 落文件 → AVPlayer `fdSrc` |
| `aliyun` | DashScope `qwen-tts` | 音频 URL（24h） | AVPlayer `url` |
| `openai` | `{baseUrl}/audio/speech` | mp3 二进制 | 落文件 → AVPlayer `fdSrc` |

**火山这个接口的 Authorization 是 `Bearer;token`（分号）**，不是常见的空格；写错一律 401。
`app.token` 与 header 里的 token 是同一个值，两处都要带。

**AVPlayer 本地播放用 `fdSrc` 而不是 `file://` url**：`fd` 与 player 必须成对释放
（`releasePlayer` 里先 `off` 回调再 `release` 再 `closeSync(fd)`）。播完 `stateChange === 'completed'`
就释放，否则下一个 `createAVPlayer` 会拿到脏句柄。

**合成是异步的，必须能取消**：`epoch` 计数器在 `stop()` / 下一次 `speak()` 时自增，
网络回来发现 token 变了就丢弃结果 —— 否则用户点了停止，几秒后声音又自己响起来。

**同句缓存 8 条**：点两次喇叭不重复计费。缓存键 = engine + voice + speed + 文本哈希。

**音色列表**改成「引擎 → 音色」两级：系统只有 2 个（男声需下载音色包，沿用旧的下载进度逻辑），
火山 3 个、阿里 3 个、OpenAI 4 个，配置字段按需显示（火山要 App ID + Token，OpenAI 兼容要
baseUrl + model）。Key 只存本机，切引擎时清空 Key（用 A 家的 Key 打 B 家只会 401）。

**默认播报**做成了两处同一个开关：设置页「默认播报」和对话页 `+` 菜单里的「语音播报」，
都读写 `TtsConfig.autoSpeak`。自动朗读在落库后触发且**不 await** —— 朗读再慢也不能挡住下一次输入。

**`+` 菜单的两行开关**（联网搜索 / 语音播报）放在四宫格下面，行高 46、左图标 + 标题/说明 + Switch。
搜索未配置时 Switch 禁用、整行可点直达设置页（`settingsPanel='search'` + `navTab=2`）；
语音永远可切，云端没配就回退系统音色并 toast 说明。

### 27.4 测试时序坑

`bindSheet` 的弹出动画约 300ms。用 uitest 连点「+ → 面板里的开关」时，第二次点击可能落在
动画中的遮罩上：sheet 关闭，同一串事件继续穿透到底部导航，页面直接切走。真实用户不会在
300ms 内连点两下，但自动化脚本必须等动画结束（≥800ms）或先 `dumpLayout` 确认面板已就位。

## 二十八、Markdown 清洗 · 双格式复制 · 消息操作菜单（1.05，2026-12-06 午）

### 28.1 为什么复用解析器而不是写正则

渲染用的 `MarkdownService.parse()` 已经把一条回复拆成 `{kind, level, marker, spans[]}`，
`**`、`` ` ``、`[文字](url)` 在 spans 里只剩 `bold / code / link` 标记位和纯文字。
拿它生成朗读稿比正则可靠：不会被 `2*3=6`、`a_b_c`、代码里的 `#` 弄乱，也不会漏嵌套。
正则只补解析器不覆盖的部分：表格、任务框、HTML 标签、emoji、裸 URL、公式、图片。

### 28.2 `PlainTextService`：一个解析、两个出口

- `forSpeech(md)`：代码块整段跳过（连续多块只提示一次）、表格只报尺寸、裸链接删、
  emoji 删、有序列表转「第一，」、每块补句末标点（TTS 对无标点长行会一口气念完）、
  超 3000 字按最近句末标点截断并追加「（内容较长，先读到这里）」。
- `forCopy(md)`：**代码保留正文**（去掉围栏与语言名），表格转 **tab 分隔**（粘 Excel 直接成型），
  裸链接保留，其余同朗读。

**收口在 `TtsService.speak()` 第一行**：手动喇叭、自动播报、试听三条路径共用，
谁也不用记得先转一遍。

**清洗后为空必须回收状态**：整条回复就是一个代码块时，`speak()` 以前直接 `return`，
`onState('')` 永远不来，喇叭图标停在「播放中」绿着不放。现在改为
`onState('')` + toast「这条回复主要是代码或公式，已跳过朗读」。

### 28.3 几个必须收窄的判定（否则误伤比漏删更糟）

- **表格**：行首 `|` **且** 下一行是 `|---|` 才认；只看竖线会把正文里一个 `|` 吞掉。
- **代码块里的竖线不是表格**：`extractTables` 必须跟踪 ``` 围栏状态，否则有人让 AI
  写一个 markdown 表格示例，代码内容会被当表格抽走。
- **公式**：`$$…$$` 或同一行成对 `$…$` 且首字符非数字——否则「$5 到 $10」会被当公式；
  且**只在朗读侧替换，复制侧完全不动**（复制公式原文是有用的）。
- **HTML 标签只删白名单**（p/div/b/strong/code/pre/a/ul/li/table…）：
  「删所有 `<...>`」会把 `List<String>` 削成 `List`。
- **结尾只压空格不压 tab**：`result.replace(/[ \t]+/g, ' ')` 会把表格的分列 tab 和
  Python 代码的行首缩进一起吃掉，复制出来全扁了。改成 `/ {2,}/g`。
- emoji 用分段显式范围（`[\uD83C-\uD83F][\uDC00-\uDFFF]` 等），不用 `\u{...}` + u flag：
  ArkTS 运行时对 u flag 的支持不如 V8 稳。

### 28.4 双格式复制：不冲突，但要前置检测

剪贴板里写的是**两条不同 MIME 记录**，不是二选一：

```ts
const data = pasteboard.createHtmlData(html);       // text/html
data.addRecord(pasteboard.createPlainTextRecord(plain)); // text/plain 兜底
```

系统按目标应用能吃什么挑，不会打架；只写 HTML 的话，接受纯文本的目标（输入框、搜索栏）
会粘出空内容。HTML 样式全部写成**行内 style**，粘贴目标里 `<style>` 基本不生效，
语义标签（strong/em/code）才是各家都认的部分。

**前置检测**：`MarkdownService.hasFormatting(md)` 判断内容里有没有富文本能表达的结构
（标题/列表/代码/表格/链接/粗体/斜体/行内代码）。没有就**不写 HTML 记录**，直接按纯文本
复制并 toast「这段内容没有格式，已按纯文本复制」——否则用户点了富文本，粘出来和纯文本
一模一样，只会以为功能没生效。判定宁宽勿严：多写一次 HTML 没代价，漏判才会让有格式的
内容退化成纯文本。

### 28.5 消息操作菜单（`MessageMenuDialog`）

长按气泡 = 三项（复制纯文本 / 复制富文本 / 删除）；**点气泡下方的复制图标 = 同样两项，
不含删除**（删除只走长按，避免误触）。复制图标没有删掉，只是从「点一下就默默复制」
升级成「把两种格式摆出来让用户选」。

- 组件用 `@CustomDialog` 自绘（系统 ActionSheet 的背景、圆角、字号都跟主题走，和本应用的
  浅色卡片对不上；且需要「主标题 + 一行说明」的两段式条目，系统菜单只支持纯文字）。
- 条目用 `@Builder menuRow(icon, title, note, danger, action: number)`，动作走 index 分发。
  **不要在 @Builder 参数里传函数**：ArkTS 对 Builder 的闭包参数支持不稳，传数字最保险。
- `showDelete: boolean` 控制是否渲染删除项；两个 `CustomDialogController`（三项 / 两项）
  共用同一个组件的不同入参——**入参在 controller 创建时就固定了，运行时改不了**。

**坑：`setTimeout(() => dialog.open())` 里开第二个 CustomDialog 不生效**（弹窗根本不出现）。
最初为了避开「菜单关闭动画与确认框抢焦点」加了 220ms 延时，结果删除确认框再也弹不出来。
改成菜单 `close()` 后直接 `open()` 就正常——两个 CustomDialog 是各自的窗口，不需要错峰。

## 二十九、语音输入下线 · 附件限额 · 余额查询 · 快捷提问 · 搜索扩容 · 分段播报（1.06，2026-12-06 下午）

### 29.1 语音输入下线（`+` 菜单只剩三项）

对话区的语音输入（长按话筒 ASR）整条链路移除：话筒按钮、`startHoldVoice/finishHoldVoice`、
`+` 菜单里的「语音」项、空态里的那行提示，以及 `module.json5` 的 `MICROPHONE` 权限。
`+` 号左移到输入区最左，输入框因此变宽约 40vp。

**TTS 没有一起删**：喇叭朗读、自动播报、音色设置全部保留并升级（见 29.6）。
`SpeechService` 里的 ASR 方法暂时留着（只删了调用点与权限声明），端侧 TTS 仍在用它；
下次动这个文件时可以把 `startListening/stopListening/onResult` 一并清掉。

### 29.2 附件 10MB 硬上限

`MAX_ATTACH_BYTES = 10MB`，图片/文本/PDF 统一。关键是**先 `sizeOf()` 再 `readAll()`**：
读进内存之前 stat 判一次，超限直接抛「这个文件 x.xMB，超过 10MB 上限」。
`readAll` 里还有第二道闸 —— 真有漏判也不会把堆一次吃掉。

多选文件时错误原因**不再被成功项吞掉**（原来 `items.length > 0` 就把 error 清空）：
现在失败原因累积拼回去，`addPicked` 会 toast，用户知道少的是哪一个。

### 29.3 服务商余额（`ProviderBalanceService`）

只有真正开放了余额接口的三家能查，其余显示「不支持余额查询」，绝不编数：

| 服务商 | 端点 | 备注 |
| --- | --- | --- |
| DeepSeek | `GET /user/balance` | `balance_infos[]`，total/granted/topped_up 都是字符串 |
| 硅基流动 | `GET /v1/user/info` | `code=20000` 成功，金额在 `data.totalBalance` |
| Moonshot | `GET /v1/users/me/balance` | `code=0` 成功，`available_balance` 是数字 |

按**域名**判定而不是显示名（用户可以把名字改成任何值）。余额接口的路径和 chat/completions
不同层：先取 `scheme://host` 再拼固定路径，否则 `baseUrl` 带不带 `/v1` 都会拼错。

卡片上那枚 `OpenAI Chat 协议` 标签删了，位置换成余额；点余额手动重查。
**副说明只在真的有多余额度时才显示**（`含赠送 ¥x`）—— 总额就在左边，再列一遍
「充值 5.32 · 赠送 0.00」只是噪音。

### 29.4 输入框上方快捷胶囊

初版五条（新闻/解释/写作/总结/翻译），1.04 起改成固定四条并加入天气与笑话 —— 现在的形态见 30.1。
**只填进输入框、不直接发送**：用户还要补一句"关于什么"，误触也只是多一段可删的文字。

显示条件是 `inputText.length === 0 && !isThinking && !isStreaming` —— 一开始打字就收起，
不跟用户抢注意力。横向 Scroll，浅底 `#F1F4F2` + `0.5vp` 描边，不抢正文视觉。

### 29.5 搜索扩容到七家

新增 **DeepSeek 官方、智谱 Search、秘塔**，国内直连的从 1 家变 4 家。

- **DeepSeek**：`POST https://api.deepseek.com/v1/tools/search`，Bearer，`{query,count,need_content}`
  → `results[]`（title/url/summary/site_name/date）。5 元/千次，2026-10 开放。
  **Key 可以留空**：`SearchSettingsView.resolveKey()` 会去读「服务商管理」里那把对话 Key ——
  让用户为同一串字符复制两遍纯属折腾。
- **智谱**：`POST https://open.bigmodel.cn/api/paas/v4/web_search`，
  `{search_engine:'search_std', search_query}` → `search_result[]`。条数由引擎定，拿到后按 count 截。
- **秘塔**：`POST https://metaso.cn/api/v1/search`，`{q, scope:'webpage', includeSummary, size}`
  → `webpages[]`。

**业务错误码判定要放宽**：原来只放过 `code === 200`（博查语义），智谱一系用 `code === 0`
表示成功，不放开会把正常响应当错误抛掉。

默认服务商改成 `deepseek`（老用户的 preferences 里已存具体值，不受影响）。

### 29.6 云端语音：音色扩容 + 自定义 ID + 分段预取

**音色从 3/3 扩到 14/9**，ID 全部取自官方音色表（火山 `*_uranus_bigtts` 2.0 系列 + 原有
`moon/mars`；阿里 `Cherry/Serena/Ethan/Chelsie/Momo/Vivian/Maia/Moon/Kai`）。
音色 ID 写错的表现是合成直接 3001，所以宁可少列也不要猜 —— 列表里没有的走自定义输入。

**自定义音色 ID**：输入框直接存进 `TtsConfig.voice`，`isCustomVoice()` 判断"不在预置列表里"。
**克隆音色与预置音色不冲突**：克隆的本质是在你自己的账号下新建一个 voice_id，训练完和
预置音色平级，按 id 调用，既不覆盖也不互斥。入口目前是"怎么开通"提示 + 上面那个输入框 ——
真上传训练要服务商开通「声音复刻」权限，没 Key 无法联调，代码里不假装能点。

**采样率固定 24kHz，不做开关**。8k 像电话、16k 能听出差别，给选项只会让人选错再怪音质。
火山请求里的 `audio.rate: 24000`；阿里 qwen-tts 与 OpenAI mp3 本身就是 24k。

**字数策略**：不设"最小字数"（一句「好的」也该念），单段目标 **240 字**，总量上限
**6000 字**（超了提示后读前 6000，不再像以前那样静默截断）。

**长文流式播报 = 句级分段 + 预取两段**：

1. `segment()` 先按 `。！？；\n` 切句，再聚合成 ≤240 字的段；单句超长先按逗号拆，最后才硬切；
2. 开场就并行合成第 1、2 段；
3. `startQueue()` 播完一段立刻播下一段，并在每次开播时补一个预取，**始终保持 2 段在飞**。

首响 ≈ 单段合成时间（约 1 秒），3000 字也不会"先安静二十秒再出声"。
真 WebSocket 流式（火山 PCM 分片 + AudioRenderer）收益不如预取明显，留作后续。

**几个必须注意的点**：

- `play()` 的完成态**不再直接 `onState('')`**：分段播放中间停顿一下，喇叭图标会闪回未播状态。
  改成 `play(url, onDone)`，由队列最后统一收尾。
- 预取的 Promise **必须自带 `catch`**（`TtsService.guard`）：用户中途停止时它可能永远没人 await，
  未处理的 reject 会在日志里刷一片。
- 一段失败就 `epoch++` 作废整条队列，否则后面几段会接着播，用户听到半截没头没尾。
- `setTimeout` 里开第二个 CustomDialog 不生效的老坑（28.5）在这里同样适用，别再往回调里套弹窗。

## 三十、快捷胶囊 · 话筒回归 · 长按便签新建 · 文件能力（1.04，2026-12-06 夜）

> 版本号按用户要求写成 1.04，versionCode 仍是递增的 1080400 —— 代号只管能不能覆盖安装，
> 名字只管给人看，两者不必同步。

### 30.1 快捷胶囊：定好的一组，不做管理界面

`service/QuickPrompts.ets` 里一张常量表，顺序即优先级：**今日天气 / 社会新闻 / 讲个笑话**
（最常点的三个）→ 财经资讯。

**只留四条**（1.04 下午定稿）：总结要点、翻译成英文这类「先把内容粘进来」的动作，
用胶囊点反而多一步，真要总结/翻译时开一句口更快，删掉。
**也没做「自定义增删排序」**：一行胶囊塞进一个管理入口，等于把对话页变成第二个设置页。

笑话那只的 prompt 明确「只讲一个、三句以内」—— 用户点它是想轻松一下，不是想读一段合集。

新闻那只 1.05 改名**「社会新闻」**，范围收在社会新闻，和财经资讯分开；搜索出来的条目常有
一两天前的，写死「今日」会逼着模型把旧闻包装成要闻；放宽成「最近」+ 要求「最新一条排最前、
注明来源和日期」，它按时间排就行。

财经资讯那只由「解释一下」改来（1.05）：和社会新闻同款约束 —— 最多 5 条、注明来源和日期、
最新的一条排最前，另要求**开头总结 A 股市场受到的影响**。不写死「一句话」，让模型按影响面
自己决定说多少。

`kind = 'weather'` 的那只点了先定位，再把**地址 + 日期**填进输入框（只填不发）。
定位失败 → toast 原因 + 退回默认提问，**绝不因为一次定位失败让胶囊点了没反应**。

### 30.2 今日天气：只给地址，天气交给模型

- 权限只申请 **`ohos.permission.APPROXIMATELY_LOCATION`**（注意是 APPROXIMATELY，
  写成 APPROXIMATE 会在 PreBuild 直接报 00303221「不是 SDK 预定义权限」）；
- 城市名走 `getAddressesFromLocation` 反查，失败就只留日期 —— 模型会追问在哪，
  比编一个地名好；反查和定位是两件事，不该互相拖累；
- **不再请求 Open-Meteo**（1.04 下午撤掉）：输入框里只填 `宜昌市夷陵区 12月6日的天气怎么样？`。
  原因很直接 —— 把「阴，9~15℃，湿度 77%，降水概率 98%，风速 10km/h」拼进去，等于替模型
  把答案写了一半，它多半会照着抄成一张参数表；而位置是模型猜不到、只有我们有的信息，
  给它地址和日期，让它自己查，回答反而自然。
- 代价与前提：模型要真的联网查（DeepSeek 官方搜索 / 智谱 / 秘塔等），否则只能凭常识答。
  离线或没开搜索时，答案会偏保守 —— 这是用户明确选过的取舍：**宁可短，不要那堆数据**。

历史记录：1.04 上午曾用 Open-Meteo（免 Key、吃经纬度、国内直连）拼过完整天气串，实测
`今天（12月6日）宜昌市夷陵区天气：阴，气温 9~15℃…` —— 一段话八个参数，用户判定「太蠢」，遂改。

### 30.3 话筒回归：权限在第一次按下时才要

输入区顺序恢复成 **话筒 → + → 输入框 → 发送**。`startHoldVoice` 只是把
`SpeechService.startListening` 的返回值当回事：

- `startListening` 改成 `Promise<boolean>`，没授权返回 false；
- 调用方拿到 false 必须把 `isListening` 收回去，否则话筒会一直红着等一个永远不来的结果；
- `ensureMicPermission` 先 `checkAccessToken` 再 `request`：已授权不重复弹窗。

权限放在**按下那一刻**申请，不是启动时 —— 一进来就弹权限既打扰人，也过不了市场审核。

### 30.4 长按导航「便签」= 直接新建

`Index.navItem` 上挂 `LongPressGesture`，只有便签那格有动作：

- 已经在便签页 → 立刻写 `AppStorage['noteNewRequest'] = Date.now()`；
- 从别的页过来 → 先 `switchTab(1)`，**等 `Motion.PAGE_IN + 40ms` 再写** ——
  整屏横移和子页推入同时发生会糊成一片，看不出这一下是「新建」。

`NotesView` 用 `@StorageLink('noteNewRequest')` 接，消费后立刻归零；`subPage` 非空时忽略，
不能把用户正在写的东西冲掉。首次构建时 `@Watch` 不触发，`aboutToAppear` 里补一次检查。

### 30.5 能力开关：音频 → 文件，键要换代

服务商编辑页第二行改为 **「支持文件输入」**，并真的去管 `+` 菜单里的「文件」入口。

语义变了，**preferences 的 key 必须换代（`cap_` → `cap2_`）**：旧值里 `audio=false`
意思是「模型不吃音频」，沿用会把文件入口一起关掉 —— 实测就是这么发现「文件」灰着的。
字段名仍叫 `audio`，改名会让整份 JSON 失效，代码里注明语义已变。

默认值从「按模型名猜」改成 **true**：文件在客户端就抽成纯文字再发，任何能对话的模型都读得了。

### 30.6 DeepSeek 官方搜索的计费口径

文案从「5 元/千次」改为「**搜索免费，只算 token**」。搜索调用本身不单独计费，
成本体现在模型读结果时的 token 上，所以「按次计费」的说法会误导用户。

### 30.7 朗读按钮：播放中变成方块

同一条消息的喇叭，**播放中原地换成实心方块**（`ic_stop_fill`），点击立刻停；播完自动变回喇叭。
之前只把图标从灰变绿，用户看不出「再点一下会怎样」，也判断不了自己有没有点中。

- 方块图形只占画布 10/24（`rect 7,7 10x10`），所以播放中把 `iconSize` 从 16 提到 **24**，
  视觉重量才和喇叭相当；不改会缩成一个小圆点。
- 按钮容器固定 34×30，切换图标不会引起布局跳动。
- 状态栏文案同步为「正在播报…（点方块停止）」；无障碍文案已经是「停止朗读 / 朗读这条回复」两态。

### 30.8 联网三档：关闭 / 自动 / 每条（2026-12-06 下午）

`WebSearchService` 里新增 `mode`（`off` / `auto` / `always`），与旧的 `enabled` **分开存**：
`enabled` 继续表示「是否开着」（老数据迁移用），`mode` 才是行为。
**写 mode 时顺手把 enabled 同步成 `mode !== 'off'`**，否则备份还原后两个字段会打架。

- 老数据只有 `enabled`：开着的一律迁移成 `auto` —— 这正是这次想要的省法，不需要用户再点一次。
- UI 是一个共用组件 `components/SearchModeTabs.ets`，`+` 菜单和设置页「联网搜索」都嵌它，
  两边都只读写 service + `VERSION_KEY`，**自己不发状态**，所以天然联动。
- 切档前**先查 Key**：`searchReady === false` 时点任何开档都 toast + 直接跳设置页，
  不切换 —— 否则用户以为开了，实际每轮都退回普通对话。设置页里没 Key 时整个分段控件置灰。
- 默认落到 `auto`：首次打开（或从 `off` 点任意开档以外的入口）就是自动档。

### 30.9 长会话三件套：缩略图 / 内存上限 / 附件瘦身（2026-12-06 下午）

针对「聊久了会不会卡」的实测评估，改了三个真实隐患：

1. **图片缩略图**：压缩主图（1568）后，子线程再出一张 **240 长边、q78** 的 `thumbPath`。
   气泡与待发区用 `AttachService.thumbUri(a)`（有 thumb 用 thumb，老数据回落主图），
   全屏预览与发给模型仍用主图。一张 1568 位图解码约 9.8MB，240 的只要约 230KB。
   删除附件改用 `removeAttachment()` —— 主图和缩略图都要删，少删一张沙箱就永久留垃圾。
2. **内存只留 120 条**：列表是 `ForEach` 不是 `LazyForEach`，每条都要建组件树，不设上限会越来越慢。
   超限裁掉最老的（**不删库**），`hasOlder` 置真，列表顶部出现「加载更早的对话」，
   按 `createdAt` 向上翻 40 条；插入后 `scrollToIndex` 定位回原来那条，别把人甩回去。
   启动时 `listRecent(PAGE_SIZE + 1)` 多取一条只为探「还有没有更早」，探完丢掉。
3. **附件正文入库瘦身**：`attachments` JSON 里 `text` 只留前 300 字（够判断「已读取文字」），
   完整正文留在沙箱原件里。否则一条 200KB 文本随消息入库，冷启读 40 条再 parse，最坏 8MB。

另：`rebuildHistory` 只取最近 `HISTORY_MAX = 40` 条，且截断后必须从 `user` 开头 ——
向上翻页只是回看，不该让每轮请求的上下文一起变长。

## 三十一、事件记忆层 episode：把"一段对话讲了什么"落库（1.04，2026-12-06 傍晚）

### 31.1 为什么加这一层

原有记忆是「点」不是「线」：`memories` 只存静态事实（我叫什么、不吃什么），
「我们当时为什么这么定」只存在于 `ExtractiveSummary` 里 —— 而那个摘要**每轮现算、不落库**，
聊过最近 40 条就再也回不来。所以「超长记忆」真正的缺口不是缺摘要，是缺**沉下来的东西**。

`episodes` 表就是那个东西：一条覆盖一段连续消息区间的叙事，带来源区间与时间，
写清「起因 / 结论 / 未定」。装配时用它替代原来的提取式摘要段。

### 31.2 结构

`episodes`：title（≤24 字）、digest（≤400 字叙事）、entities、topics、
fromMsgId/toMsgId（覆盖区间）、fromAt/toAt、turns、factCount、source（auto/sealed）、
edited、mergedInto、createdAt、updatedAt。索引只加 `fromAt DESC`，**不建 FTS、不做向量**。

`mergedInto` 现在恒 0（不自动合并），字段先留着 —— 以后合并两条事件时删原记录会让引用悬空。

### 31.3 何时封存（三个触发 + 一个硬上限）

| 触发 | 门槛 | 说明 |
| --- | --- | --- |
| 每轮结束 `afterTurn` | 距上次封存 ≥ 8 轮（`TARGET_TURNS`） | 主路径 |
| 「换个新上下文」`sealNow` | ≥ 1 轮 | 边界一划，之前的内容再也进不了上下文，最该留档 |
| 退到后台 `onAppBackground` | ≥ 4 轮（`MIN_TURNS`） | 兜底：聊两句就走的人等不到 8 轮 |

**没做话题切换检测**：阈值难调，误切会把「你刚才说的那个」切成两段，比不切更糟。

### 31.4 装配与回落

`buildContextSection` 里摘要段两种模式：

- `episode`：最近 3 条有效事件，**排除与「最近对话」窗口重叠的**（`ep.toAt >= recentStart`），
  每条截 340 字，标题写成 `[近期事件 · 一段对话的来龙去脉，转述而非原话]`；
- `quote`：`episodes` 为空时回落原提取式摘要，**行为与加这层之前完全一致**。

裁剪顺序按模式分：episode 模式先砍「相关旧事」（逐条回捞的原文最廉价），事件至少保 1 条；
quote 模式保持老顺序（摘要与最近对话重叠，先砍）。聊天侧 token 预算不变（`summaryTokens=600`）。

检索增强：先按 2-gram 召回相关事件，命中后**跳过它覆盖的那段原文**（`coveredBy`），
避免同一件事在「近期事件」和「相关旧事」里各说一遍。

### 31.5 生成的输入与失败处理

- 区间原文：用户消息留 400 字、助手留 200 字；总预算 3000 估算 token，
  超了**从中间删**（两头是起因与结论，中间才是可牺牲的展开）。
- 固定低温 0.1；提示词明令禁止流水账（不写"用户问…助手答…"），要求写起因/结论/未定。
- **失败即跳过**：不重试、不阻塞对话，只记日志。宁可少一条事件，不要卡住聊天。
- 模型不按 JSON 回时兜底：把整段（去围栏）当正文，标题取前 16 字 —— 实测 deepseek 偶尔会为了
  "写得像档案"而放弃 JSON 格式。

### 31.6 顺手修掉的一个真 bug：自动抽取一直是 0 条

`LlmService.request()` 返回的是**整个 HTTP 信封**（`{id, object, choices:[{message:{content}}]}`），
而 `extractFactsOnce` 直接把信封当 `{facts:[]}` 解析 → 拿不到字段 → **永远返回空数组且不报错**。
于是「每轮自动抽取事实」实际上从上线起就是 0 条，`memories` 里只有用户主动加的。
现在统一走 `completeOnce()`（发请求 + 取 `choices[0].message.content`），抽取与非流式补全都不再直接读信封。
实测修复后同样一句话从「写入 0 条」变成「写入 2 条」。

### 31.7 备份与边界

- `BackupSnapshot.episodes` 是**可选字段**：v1/v2 老快照没有它，导入按「没有事件」处理，不判为损坏；
  导入时先 `DELETE FROM episodes` 再逐条 `restore`（连 id 与时间戳），否则事件会叠加出重复档案。
- 首次封存（`since = 0`）从**最近** 80 条开始（`ChatDao.listSince` 内部转 `listRecent`），
  不能从最老的开始 —— 老库上千条，从头取等于把三年前的对话封成第一条事件。
- 删消息不级联删事件：叙事仍有效，第二步做 UI 时跳来源再提示「来源消息已删除」。

### 31.8 真机实测（2026-12-06）

- `已封存事件 #1「递归解释与个人习惯告知」：2 轮，估算 143 tokens，来源 sealed`（换上下文触发）；
- `已封存事件 #2「天尊与兔兔结束闲聊」：8 轮，估算 185 tokens，来源 auto`（连发 8 条自动触发）；
- 下一轮装配：`摘要段 episode 1 条（裁剪后），合计估算 621 tokens`；#2 因与最近对话重叠被正确排除。

### 31.9 第二步待做（本轮刻意没做）

事件列表 UI（「概况 / 事件 / 事实」分段、可编辑可删、跳来源消息）、老数据回填按钮、
事实可撤回（`supersededBy` / `validUntil`）。先观察几轮真实数据，逻辑可信了再加界面。

### 31.10 「AI 的近期记忆」：事件层的界面（1.04，2026-12-06 傍晚）

**改名**：「我的记忆」→「AI 的记忆」（10 个文件 26 处，含跨页提示语）。理由：这张表里
一半是 AI 自己抽的，叫「我的」会让人以为是自己写的；而且它唯一的用途就是喂给 AI。

**入口位置**：不在记忆页做「事实 / 事件」分段控件，而是在记忆页顶部放一张卡片，
点进独立子页 `episodes`。原因：事实是**点**（一条一句、能改能删），事件是**线**
（一条一段叙事），两种读法混在一个列表里会互相干扰。

- 卡片：`AI 的近期记忆` + 「N 条」徽标 + 副标题「它自己封存的对话回顾 · 可看可改可删」；
- 子页：`components/EpisodeListView.ets`，按 `fromAt` 倒序，每条显示
  日期（跨年补年份）/ 轮数 / 「自动封存 or 换话题时封存」/ 标题 / 4 行叙事，
  右下「编辑」「忘掉」；
- 编辑走独立面板 `episodeEdit`（标题 + 叙事两个框），保存调 `EpisodeDao.updateEdited`：
  **只改 title / digest，置 edited=1，来源区间一行不动**（改了溯源就断）。

**不能手动新建**，这是刻意的：事件必须来自真实对话、带来源消息 id 与时间区间。
手工造一条等于凭空写一份没有出处的档案，以后问「我们什么时候定的」就指不回原话。
「改」是纠正 AI 的理解，「删」是让它忘掉——两者都不是创作。

**删了不等于原文消失**：事件不再进上下文，但那段对话仍在 `chat_messages` 里，
「相关旧事」按关键词检索时仍可能捞到原话。界面上如实写了这句，没有假装删干净。

顺带修掉一个真 bug：`clearAllMemory()` 原本只清 memories / chat / notes，
**没清 episodes** —— 原文都删了，事件还留着，装配时仍会注入「一段不存在的对话」。
现在一起 `DELETE FROM episodes`。

### 31.11 历史图片补缩略图（ThumbBackfillService）

缩略图是 1.04 下午才加的，之前入库的附件没有 `thumbPath`，气泡一直按主图（1568，约 9.8MB 解码）
渲染。新增 `service/ThumbBackfillService.ets`：

- 扫最近 **120** 条消息，一次会话最多补 **6** 张（读主图 + 解码 + 重编码会和滑动抢 CPU，
  分几次启动慢慢补完，用户感知不到）；
- **幂等**：有 `thumbPath` 跳过；补不了的（主图被删/损坏）把 `thumbPath` 写成主图路径当墓碑，
  否则每次启动都卡在同一张坏图上，后面的永远轮不到；
- 触发两处：`EntryAbility.onBackground`（并行于事件封存，不互相 await）、
  `ChatView` 冷启加载历史后延迟 **2500ms**（避开首帧/滚动定位/上下文重建）；
- 写库走 `ChatDao.updateAttachments(id, json)`：只更新 `attachments` 一列，
  不用 insert/restore —— 那两条会把正文、时间、记忆 id 一起重写。

**实测（真机）**：
- 「我的」页显示 `AI 的记忆, 共 2 条 · 2 条事件`；
- 事件子页：`AI 的近期记忆` 标题 + 说明卡 + 两条（12月6日 8 轮 自动封存 / 12月6日 2 轮）；
- 点「编辑」进「订正事件」，改标题保存后返回列表出现 **已订正** 徽标，DB 里 `edited=1`。

**验证方法的坑**：`uitest uiInput click` 对 `SettingRow` 不生效（它带 `onTouch` 手动管按压态，
合成点击的 down/up 序列会被打断），但对 `Tabs`、`TextInput`、以及普通 `Row/Text.onClick`
（如新增的入口卡片、事件卡片的「编辑」）都正常。所以这一轮是靠**临时把 `panel` 初值改成
`'episodes'`** 装一次验证渲染与交互，验完再改回 `''`——别用「点不开设置行」误判成功能坏了。

### 31.12 事件只读 + 改名「超长期记忆系统」（1.05，2026-12-06 傍晚）

**一、事件彻底只读。** 1.04 给事件留了「订正」（详情页底部），但对话命令里只做了
「忘掉」、没做「改」——两套规则并存，用户得记两遍。1.05 把界面也收回：

- 删掉 `episodeEditing` 状态、`reloadEpisodeDraft()`、`saveEpisodeEdit()`、`EpisodeDao.updateEdited()`；
- 详情页只剩「日期 · 轮数 · 来源 / 标题 / 正文 / 忘掉这件事」，没有输入框、没有保存；
- 返回键不再有「退出编辑态」这一步，直接回列表；
- 事件列表去掉「已订正」徽标（已无法再订正，留着只会让人怀疑"谁改的"）；
- `episodes.edited` 列**保留**：老数据里可能已有 `edited=1`，备份/恢复要能带走，
  注入上下文仍标「〔用户已订正〕」，免得模型把那段当自己的原话；
- 文案统一成一句：「这里不提供修改 —— 想让它换个说法，就忘掉这条、重新聊一次，
  它会按真实对话再封一条。」命令速查页同步改成「事件只能看、只能忘掉，不能改」。

**二、改名。** 「AI 的记忆」→「**AI 的超长期记忆系统**」（页标题、设置入口行），
页内开关卡标题「记忆」→「**超长期记忆系统**」。全项目 12 个文件统一替换，
`AI 的近期记忆`（子页）保持不变。

**三、空态第一句。** 对话空态副标题由「说过的会记住，下次不用重复」换成
「**默认开启超长记忆系统，可前往设置中关闭**」，并且**可点**：点一下直接落
「我的 → AI 的超长期记忆系统」（走 `settingsPanel='memory'` + `navTab=2`，与「去配置」同一条通道）。

**四、顺手修的点不开。** 事件卡片的 `onClick` 只绑在正文 `Text(digest)` 上，点标题没反应，
看起来像卡片坏了。标题 `Text` 补上同一个 `onOpenTap`。

**真机实测（2026-12-06 18:0x，`192.168.0.108:40509`）**：
- 设置页入口行 `AI 的超长期记忆系统 / 共 2 条 · 2 条事件`，未截断；
- 记忆页标题 `AI 的超长期记忆系统`，卡标题 `超长期记忆系统`；
- 事件列表两条均只有「忘掉」，无「编辑」；
- 详情页标题 `事件回顾`，底部只有 `忘掉这件事`，正文下方那句说明完整显示。

**uitest 补充**：底部导航胶囊的 `Text` 在满屏像素坐标里位于 y≈2684–2731（1260×2844），
按 480 宽的预览图估算坐标会点偏；`uitest dumpLayout -p /data/local/tmp/x.json` 拿到
`bounds: [x1,y1][x2,y2]` 再用中心点点击，一次就准。截图拉回本地要
`MSYS_NO_PATHCONV=1 hdc file recv /data/local/tmp/x.jpeg ./x.jpeg`，否则 Git Bash 会把
设备路径改写成 Git 安装目录，报 `no such file or directory`。

### 31.13 命令文案去具体化 + 「修改」命令（1.05，2026-12-06 傍晚第三批）

**先回答「命令有没有排除出上下文」：有，而且是三道闸。**
1. `ChatView` 发送时 `isLocal = attached.length===0 && command.kind!==NONE`，
   用户消息与本地回执都打 `CHAT_LOCAL_MARK`，**不 push 进 `this.history`**（真正喂给模型的数组）；
2. `MemoryService.buildContextSection` 装配「最近对话」时遇到 `CHAT_LOCAL_MARK` 直接跳过，
   并用 `skipLocalReply` 连着挡掉紧随其后的回执；冷启重建 history 时同样按
   `isLocalCommand()` 过滤一次；
3. `EpisodeService.speechOnly` 封存事件时也把命令与回执剔掉，否则「查看记忆」会被写成事件。

**本轮改动：**
- 「我的 → 联网搜索」副标题 `七家可选 · 推荐 DeepSeek 官方` → `七家可选`；
- 31.12 的改名撤回：全项目恢复「AI 的记忆」（页标题、入口行、卡片标题、所有引用文案），
  子页仍是「AI 的近期记忆」。**对话空态那句「默认开启超长记忆系统，可前往设置中关闭」保留。**
- 命令速查文案去掉具体例子：`忘掉第 3 条 / 忘掉养猫那件事` → `忘掉第 N 条 / 忘掉某某事`；
  `忘掉 8月18日那次` → `忘掉某某天`；`把第 3 条改成… / 把「养猫」那条记忆改成…`
  → `修改第 N 条为… / 修改某某事为…`。
- **解析器同步支持「修改」开头**（旧「把…改成…」继续兼容）：
  - `修改第 N 条为…`，N 支持阿拉伯数字与中文数字（`第二条`、`第十二条`），走 `indexNumber()`；
  - `修改某某事为…` / `修改关于养猫的记忆为…`，关键词正则用**非贪婪 + 可选 `那条/的/记忆` 后缀**，
    否则会把「养猫那条记忆」整串吞成关键词，反而匹配不到那条记忆；
  - `isMeaningfulTarget` 补一条：`「修改这个功能为…」「修改这条设置为…」` 判为普通对话，
    不是命令 —— 否则写代码聊天时会误删/误改记忆。
- 回执文案统一：`已改成：` → `已修改：`、`把第 N 条改成…` → `修改第 N 条为…`、
  编号过期时的「忘掉 8月18日那次」→「查看事件」。

**验证**：10 条命令解析样例全过（含中文数字、引号/无引号关键词、旧写法兼容、
「修改这个功能为英文」不误判）；release 编译 0 error，已装机冷启。

**环境**：无线调试约每 20~30 分钟掉线，装包前 `hdc list targets` 为空就先
`hdc tconn 192.168.0.108:<当前端口>` 再跑 `python tools/verify_ui.py`（端口以用户告知为准，2026-12-10 为 35751）。

### 31.14 头像设置：昵称记忆状态与撤销（1.05，2026-12-06 晚）

- 「我的头像」副标题：`右侧消息旁` → `左侧消息旁`（AI 头像保持「左侧回复旁」）。
- 去掉「写入记忆」行右侧那句没效果的「存进「AI 的记忆」」，改成两行独立入口：
  `写入记忆 / 让 AI 按昵称称呼双方`、`撤销写入记忆 / 只清昵称写入的两条`。
- 昵称分组标题右侧新增状态徽标「已写入记忆 / 未写入记忆」。`@State namesInMemory` 在
  `aboutToAppear` 查库初始化，写入成功置 true、撤销后置 false；另加
  `@StorageLink(Events.MEMORY_CHANGED) @Watch('onMemoryChanged')`，对话里用「忘掉第 N 条」
  删掉称呼记忆时也会同步刷新。
- `isNameMemory()` 是唯一识别条件：`source=manual && predicate∈{称呼,自称} && subject∈{用户,助手}`，
  写入与撤销共用，撤销只删这类，其它记忆一条不碰。
- **一改再改的坑**：中途按用户要求把昵称记忆从「AI 的记忆」列表过滤隐藏，随后用户又说
  「还是别隐藏了，免得混淆」，已撤回 —— `SettingsView.refresh()` 恢复直接 `listAll(300)`，
  相关文案也全部改回「也会出现在 AI 的记忆列表里」。最终状态：**显示**，但设置页额外给
  一组写入/撤销便于成对管理。
- 长昵称：气泡头部由 `maxLines(1)` 改 `maxLines(2) + lineHeight(15)`，36 字基本能读完；
  标题栏 `titleNameSize()` 按 `AvatarService.charCount` 分三档缩放字号（>12 / >24），
  短名字不变、长名字不再只剩开头几个字；骨架昵称补 ellipsis。
- 另一处独立改动：AI 的记忆页第一张卡（开关卡）标题「记忆」→「超长期记忆系统」
  （页标题与设置入口行仍是「AI 的记忆」，子页仍是「AI 的近期记忆」）。
- 编译 0 error，已装机；真机截图确认头像设置页副标题、状态徽标、两行入口与页脚文案。

### 31.15 命令速查改名 + 清空入口重排（1.05，2026-12-06 晚）

- 事件命令对外统一叫「历史事件 / 历史回顾 / 历史回忆」，避免和事实的「查看记忆」混淆：
  `CommandHelpView` 展示新词，`MemoryService.parseCommand` 把新词并入 `LIST_EVENTS` 正则，
  旧词（查看事件 / 近期记忆 / 最近聊了什么等）继续兼容但不展示；回执里的「查看事件」
  改「历史回顾」、「AI 的近期记忆」改「超长期记忆系统里的历史事件」。
- 用户逐字指定：修改命令那行的小字改为「编号同样来自「历史回忆」列出的那张表」。
  **注意**：这条命令实际改的是事实记忆，编号真实来源仍是「查看记忆」列表；按用户要求
  字面照改了，若后续反馈「改不了」先回看这里。
- 对话页右上角「清空」误触太多，先移除；随后改成「换个新上下文」按钮：
  `newContextDialog` 先确认，`onConfirm` 调 `this.send('换个新上下文')`，
  和手动在输入框发命令走同一条路径（本地命令、不进上下文、不直接删记录）。
  标题保持居中靠两侧各 84vp 占位，不能只改一侧。
- 「AI 的记忆」子页标题栏右上角新增「清空」：`MemoryService.clearFactsOnly()` 只清
  `memories` 并作废编号表，**不碰 episodes / chat_messages / notes**，不广播 DATA_RESTORED，
  只靠 MEMORY_CHANGED 刷新列表；确认框明确「AI 的近期记忆、对话记录和便签都保留」。
  设置首页「危险操作 → 清空全部记忆」仍是全清入口。
- release 编译 0 error，dist signed 1,231,677 B，签名装机冷启完成。无线调试频繁掉线，
  装包前 `hdc tconn 192.168.0.108:<当前端口>`。

### 31.16 去掉重复的最近对话段 + 主动记忆独立成组（1.05，2026-12-06 夜）

- **重复注入检查结论**：装配路径里主动记忆/自动事实/关键词命中用 usedIds 互排、
  摘要与最近对话按 `recentStart` 切段、检索结果排除 recentIds 与 `coveredBy` 覆盖区间、
  命令消息三层拦截 —— 这些都干净。唯一漏网：`memorySection` 的「最近对话」8 条
  （截断到 160 字）与 messages 里的 `history.slice(-20)` 原文重复，每轮多烧 200~400 token。
  根因是从 DSH 插件移植时插件没有独立 history，所有东西塞 system prompt；APP 加了 history
  却没删这段。
- 修法：`ContextBundle` 删 `recent` 字段；`buildContextSection` 不再生成 recentLines
  （但 `recentEvents` 仍要算 —— 摘要边界 `recentStart` 和检索排除 `recentIds` 都依赖它）；
  `assemble()` 去掉 `[最近对话]` 段。AI 仍能接上刚才的话题，因为那 20 条原文就在 history 里，
  而且是未截断版本。`MemoryGuideView` 注入顺序第 5 步与说明段同步改掉。
- **AI 的记忆页改造**：新增 `@State activeMemories`，用 `isPinnedMemory()`（与上下文装配同一个
  判据）把手动添加 / 记住命令 / 便签喂 AI 写进来的记忆筛出来，单独放一张「主动记忆」卡片：
  标题 + 条数徽标 + 副标题「主动写入或者以记忆命令写入」，`+ 添加` 从原来的独立行挪到这张卡
  的标题行。其余自动抽取事实继续走 `buildFactGroups`（现在只吃非主动的那批）。
- 新增 `@Builder memoryRow(m)` 作为**两处共用的单条渲染器**，标题行 28vp + 正文固定
  `this.f(52)`（两行，超出省略）+ 卡片固定 `this.f(120)`，主动记忆与自动事实条目等高。
  坑：正文不固定高度时一行/两行卡片忽高忽低；外层卡片再套白卡会有白底白卡的层次问题，
  所以主动记忆卡片只留头部一张白卡，条目各自一张白卡、`space: 12` 串联。
- **ArkTS 括号坑**：替换大段 JSX 时少了一个 `}`，`.width()` 脱离组件变成独立语句，
  报 10505001 `Cannot find name 'width'`（在 build() 末尾几行）。改这类结构一定要按
  `if 分支 → 组件 → 父容器 → Scroll` 的顺序逐个配平。
- release 编译 0 error，dist signed 1,220,053 B，签名装机冷启；真机截图确认右上角清空、
  主动记忆卡片 2 条、条目等高、无错位。

### 1.05 第七批（主动记忆子页 + 列表项对齐 SettingRow）
- 「主动记忆」从主页平铺的两条改成**带框入口卡 + 子页**：主页只留一张卡（和「AI 的近期记忆」同款），
  两条记忆收进新 `panel='activeMemories'` 子页，点卡片进入；子页右上角「+ 添加」，条目复用 memoryRow。
- 返回层级：`activeMemories → memory`；新增 `memoryFromPanel` 字段，添加/编辑记忆时记下来源页，
  保存/删除/返回都退回来源（子页进就回子页），backNav 和 goBackPanel 两处都改了。
- **高度对齐**：SettingRow 行高 = padding 上下各 10 + 标题 21 + space 3 + 副标题 18 = **62vp**，
  副标题单行省略。记忆页三张卡（开关/近期记忆/主动记忆）改成同款结构：图标盒 36×36 圆角 11
  bg #ECFDF5、标题 f(15)/lineHeight 21、副标题 f(12)/lineHeight 18 单行省略、padding 14/10，
  去掉固定 height 让内容自然撑开。之前 120vp 太高空、84vp 仍偏大，62vp 与设置首页一致。
- **按压动画**：两个入口卡原来只有跳页转场、无按压反馈；加 `@State pressEntry`，
  onTouch Down/Up 切 #F4F7F5 浅绿底 + `.animation({duration:90})`，和 SettingRow 同款。
- release 编译 0 error，dist signed 1,224,157 B，签名装机冷启；真机截图确认三卡等高紧凑、
  子页两条记忆等高、添加返回层级正确。

### 31.17 「AI 的会话总结」入口卡与子页（1.05，2026-12-06 夜）
- 数据接口收口到 `MemoryService.listMemoryGroups(limit)`：一次 `listAll`，按 `isPinnedMemory`
  分成 `active` / `auto` 两组，返回 `MemoryGrouping`。判据与 `buildContextSection` 共用，
  界面归类和 AI 上下文归类不会错位；以后自动总结写入方式变了只改 `isPinnedMemory` 一处。
- 记忆页新增第四张同款入口卡「AI 的会话总结」（robot 图标、条数徽标、›、`pressEntry='summary'`
  按压反馈），副标题「每次对话后自动总结并记下的事」。点进去 `panel='autoMemories'`，
  标题栏同名，子页展示 `factGroups`（按类型分组，少于 8 条不分组），条目复用 `memoryRow`。
- 主页不再直接平铺自动事实，只留三张入口卡 + 空态提示；backNav/goBackPanel 把 autoMemories
  纳入「回 memory」层级；添加/编辑来源 `memoryFromPanel` 对子页同样生效。
- release 编译 0 error，dist signed 1,233,978 B，签名装机冷启；真机截图确认四卡等高统一、
  会话总结子页与返回层级正确（当前设备无自动总结记忆，显示空态文案）。

### 31.18 快捷胶囊改名：社会新闻 / 财经资讯（1.05，2026-12-07）
- `service/QuickPrompts.ets` 两处改名，只动常量表，ChatView 无需改：
  - `id='news'` 的 label「最近新闻」→「社会新闻」，prompt 里的「新闻热点」→「社会新闻」，
    并把「挑 5 条」改成「最多挑 5 条」——写死条数会逼模型在不足 5 条时凑数。
    其余约束保留（最新排最前、来源和日期）。范围收窄是为了和财经资讯分开。
  - `id='explain'` 的「解释一下」→ `id='finance'` 的「财经资讯」，提示词改为同款约束
    「最多 5 条、最新排最前、注明来源和日期」，另加开头要求：
    「提炼总结这些新闻背后的核心宏观逻辑，以及其中对A股市场的影响；若无明显关联就直说」。
    两次调整：先去掉「用一句话」的字数限制；再把原先只盯 A 股的说法改成宏观逻辑为主、
    A 股为「有才讲」的并列项，并给无关联时的退路，避免模型硬编。
- 原来的「解释一下」是唯一需要粘贴内容的胶囊，删掉后四个胶囊都变成「点一下填入完整提问」。
- 联网判定不用改：「最近 / 最新 / 来源」已命中 SearchDecider 的时效词，财经资讯照样会触发检索。
- 编译 release 0 error，dist signed 1,233,742 B（本地签名，未联网）；
  用户 WiFi 故障，本轮**未装机、未截图**，只交付代码与本地编译结果。

### 31.19 「AI 的会话总结」文案澄清（1.05，2026-12-07）
- 背景：用户以为每次对话后 AI 会写一句「这轮聊了什么」的总结并放进会话总结列表，
  实际那条链路只从用户每轮输入里抽结构化事实（身份/偏好/忌讳/习惯/关系/明确时间事件），
  抽到才写、抽不到就不写；问答类（问天气/查新闻/聊感受）必然 0 条。用户决定**不改逻辑，只改文案**。
- 改动（全是文字，逻辑零改动）：
  - `SettingsView.ets` 入口卡副标题：「每次对话后自动总结并记下的事」→「从你说的话里抽事实，抽到才记」。
  - 会话总结子页顶部说明：明确写出「这不是每轮一句的对话总结 —— 那种对话回顾在「AI 的近期记忆」里」，
    并列出会记的六类、不会记的三类、同事实重复只更新不涨条数。
  - 子页空态：「这里通常是空的：只有你说的话里抽到…才会写入；问天气、查新闻、聊感受这类不记。」
  - `MemoryGuideView.ets`「每轮对话后自动抽取」一行：补上「只看你这一轮说的话、不看 AI 的回复」
    与「它不写『这轮聊了什么』的总结 —— 那种每几轮的对话回顾在『AI 的近期记忆』里」。
  - 同步改准 `MemoryService.ets` MemoryGrouping 注释、SettingsView 状态变量注释（auto = 抽出的结构化事实）。
- 总开关关联此前已确认（31.x）：关掉后 ingest 直接返回、不抽不写，文案未再动这块。
- release 编译 0 error，dist signed 1,232,941 B（本地签名）；用户 WiFi 故障，本轮未装机、未截图。

### 31.20 修复：关掉总开关后「换个新上下文」仍封存事件（1.05，2026-12-07）
- Bug：关掉「超长期记忆系统」后点「换个新上下文」，仍会写一条 AI 的近期记忆。
  根因在 `ChatView.ets:943` —— 关闭时所有命令都被拦下，**唯独 NEW_TOPIC 被显式豁免**
  （切上下文是上下文操作，不该被记忆开关绑住，豁免本身合理）；但豁免后第 1014 行调的
  `EpisodeService.sealNow()` 内部没有 `MemorySwitchService.enabledSync()` 检查，
  而 `afterTurn()` / `onAppBackground()` 都有 —— 三条事件写入口里只有这条漏了。
- 更严重的一点：`sealNow()` 走 `maybeSeal(1, ...)`，取的是**距上次封存以来的全部消息**，
  门槛仅 1 轮。关闭期间聊的内容不会当场写，但关着点一次换上下文就会整段补封。
- 修复：`sealNow()` 开头补一句和 `afterTurn()` 相同的开关检查（关掉直接 return），仅此一行逻辑。
  「换个新上下文」照常切上下文，只是不写事件。
- 用户确认的预期：**重新打开开关后，AI 的近期记忆、AI 的会话总结都要能重新开始写入**。
  已核对：所有开关检查都是每次调用实时读 `enabledSync()`（preferences 同步缓存），
  没有任何锁死状态，打开后三类写入立即恢复，无需额外改动。
- 轮数口径（用户询问，已确认）：`countUser()` 只数 `role === 'user'` 的条数，
  所以**一轮 = 你说一句话**，AI 回复不单独计轮；命令消息（记住/查看/换个新上下文）
  和它们的回执在 `speechOnly()` 里被剔除，不计入轮数；「换个新上下文」本身不算一轮。
- release 编译 0 error，dist signed 1,232,875 B（本地签名）；WiFi 故障未装机未截图。

### 31.21 主动记忆子页说明改为三种来源 + 开关差异（1.05，2026-12-07）
- 用户询问「便签喂给 AI 不走这条链路、不受总开关影响、最多切 20 块」是什么意思，已解释：
  `syncNoteToMemory`（MemoryService.ets:1425）是便签页显式动作，不经 `ingest()`，
  所以关掉总开关照样能点、照样写；`extractFacts(text, 20)` 比对话自动抽取的 3 块宽；
  抽不到就退回 `splitMemorySegments` 按段落直存，不会让按钮点了没反应；
  写完才 `markSynced` 并回填 sourceId，记忆被删后便签按钮自动复位。
  代价：关着开关喂进来的记忆当时不会被 AI 用上（buildContextSection 直接返回空）。
- 改动：`SettingsView.ets` 主动记忆子页顶部说明，原「主动写入，或以「记住…」等记忆命令写入」
  换成三行：三种来源（手动添加 / 对话「记住…」/ 便签「喂给 AI」）、
  前两种受总开关控制而便签不受（独立动作，最多 20 块，抽不到按段落直存）、
  开关关着时喂进来的记忆当时不会用上、打开后立刻可用。纯文案，逻辑零改动。
- release 编译 0 error，dist signed 1,232,380 B（本地签名）；WiFi 故障未装机未截图。

### 31.22 主动记忆升级为「最高优先级、不受开关、不设上限」（1.05，2026-12-07）
- 用户要求：手动添加、对话里说「记住…」也不该受「超长期记忆系统」开关控制；
  主动记忆优先级更高、不要限制，并提示注意 token 消耗。
- 逻辑改动（四处）：
  1. `MemoryService.ingest()`：先判命令，**REMEMBER 分支提到开关检查之前** ——
     「记住…」关着开关也照写；只有自动抽取（`extractFacts`）受开关限制。
  2. `ChatView.send()` 命令分支：开关关闭时的拦截豁免再加 `REMEMBER`
     （原来只豁免 `NEW_TOPIC`），否则会出现「表里写了但回执说没记住」。
  3. `MemoryService.buildContextSection()`：**不再整体 return 空**。先无条件装配主动记忆，
     开关关闭时只注入这一段就返回（自动事实/关键词/摘要/事件/旧对话全部不注入）；
     开关打开时继续原有流程。主动记忆仍计入 `used` 与 `bumpAccessMany`。
  4. `MemoryDao.listPinnedCandidates()` 新增：主动记忆**单独查、不设条数上限**，
     不再从 `listAll(CONTEXT_SCAN_LIMIT=500)` 里挑 —— 避免自动记忆太多把最早交代的人设挤掉。
     DAO 只给超集（source=manual / predicate=记住 / tags LIKE %explicit%），
     最终判定仍在 `isPinnedMemory()` 一处。
- 取消主动记忆的 token 预算：`PINNED_BUDGET_TOKENS` 12000 → 废弃（保留导出=0，逻辑不再引用）。
  过去「超预算就整条跳过」等于让用户以为记住了、AI 其实没看到；现在全文注入、不设上限。
  代价是每轮全额计费，UI 必须提示 token 消耗。
- 文案改动：主动记忆子页顶部说明（三种来源都不受开关、优先级最高、不设上限、token 提示）；
  记忆页开关副标题与 toggle toast（「已关闭：AI 不再自动记和用，主动交代的仍生效」）；
  `MemoryGuideView` 两类记忆待遇 + 舍弃顺序两处同步。
- 用户提问已答：`extractFacts(text, 20)` 的 20 是**单次喂给 AI 的切块上限**（每块 1800 字），
  不是总量；主动记忆**总写入量没有上限**，只有单条上限（记住 8000 字 / 手动添加 15000 字）。
- release 编译 0 error，dist signed 1,239,036 B（本地签名）；设备未连接（hdc list targets 为空）未装机。

### 31.23 发布 1.06 release 包（2026-12-07）
- `AppScope/app.json5`：`versionName` 1.05 → **1.06**，`versionCode` 1080500 → **1080600**（唯一版本号定义处，源码里无其它硬编码）。
- release 编译（`assembleHap -p buildMode=release`）BUILD SUCCESSFUL，0 error（仅历史 ArkTS WARN）。
- 本地签名（hap-sign-tool，localSign，debug profile）成功；已校验包内 `module.json` / `pack.info`
  均为 versionName=1.06、versionCode=1080600。
- 产物：`dist/MemoAI-1.06-signed.hap`（1,239,035 B）、`dist/MemoAI-1.06-release-unsigned.hap`（1,187,502 B）。
- 1.05 的两个包保留在 dist 未删除，便于回退。设备未连接，本次未装机验证。

### 31.24 修复联网搜索崩溃 + 三个 Tab 侧滑可退出应用（1.06，2026-12-07）
**问题一：社会新闻 / 财经资讯联网搜索全部失败**
- 现象：toast「联网搜索没成功：Cannot read property length of null，已按普通对话继续」。
- 根因：DeepSeek Search API 文档明确 `site_name` / `site_icon` / `date` 为 **nullable**，
  而 `WebSearchService.parse()` / `siteOf()` 用 `x !== undefined && x.length > 0` 判断 ——
  `null` 能通过 `!== undefined`，紧接着在 `.length` 上抛 TypeError，整批结果作废。
  （不是 Key、不是网络、不是开关，是解析层崩了。）
- 修复（`WebSearchService.ets`）：
  1. 新增 `str()`（null/undefined/非字符串统一归一成 ''）与 `arr()`（null/非数组归一成 []），
     `parse()` / `siteOf()` / `dateOf()` / `get()` 全部改走这两个入口，**不再出现裸 `.length`**。
  2. `RawItem` / `RawResponse` 等接口字段全部声明成 `string | null`，让编译器一起盯着。
  3. `parse()` 增加 `parsed` 本身为 null / 非对象的兜底（响应体是字面量 `null` 时原先会在 `.code` 上抛）。
  4. 顺带修一个隐性 bug：原 `for (const item of list)` 遇到数组里的 null 元素会抛，现已跳过。
  5. `SearchSource` 新增 `date` 字段 + `dateOf()`（兼容 RFC3339 与纯日期，只取到年月日），
     资料块标题从「站点」升级为「站点 · 日期」—— 新闻类提示词本来就要求「注明来源和日期」。
  6. `get()` 读 preferences 也过 `str()`，防备份还原留下 null。
**问题二：应用没有退出方式**
- 根因：`Index.onBackPress()` 无条件 `return true`，把系统返回行为整个吃掉，
  三个 Tab 停在主页时侧边右滑毫无反应，只能靠底部上滑回桌面。
- 修复：`onBackPress()` 改为「消费了才返回 true」——
  先关图片全屏预览（`previewPath`），再 `return backNav.pop()`；
  各 Tab 的 handler 在主页时一律返回 false（对话页没注册 handler，popFor 同样返回 false），
  于是主页右滑/返回键把事件交还系统 → 路由栈只有 Index 一页 → 退出应用回到桌面。
  子页层级行为不变：仍是逐层往回弹，弹到主页后再滑一次才退出。
- `BackNavService` 的注释已同步（原文写着「一律返回 true（绝不把事件交还系统）」）。
- release 编译 0 error；已本地签名，dist/MemoAI-1.06-signed.hap 1,236,933 B。
  hdc list targets 为空，**未装机验证**。

### 31.25 联网三档核查与修复（1.061，2026-12-07）
**先答用户：社会新闻 / 财经资讯胶囊受档位控制。** 胶囊只是把预设文字填进输入框
（`applyQuickPrompt()`），档位判断在 `send()` 里，和手打一句话同一条路径，不存在绕过。
三档对两只胶囊的行为：关闭=不搜；自动=搜（提示词含「注明来源」命中 ASK_WORDS 提前 return）；
每条=强制搜。

**问题一：DeepSeek「留空复用对话 Key」时档位根本切不了**
- 回落逻辑原先只写在设置页 `SearchSettingsView.resolveKey()`，于是「有没有 Key」有三套判断：
  `SearchModeTabs disabled`、`pickMode()` 守卫、对话页 `searchReady` 全只看**已保存的搜索 Key**。
  用户按 placeholder 留空（想复用对话 Key）→ 三处都判「没配好」→ 分段控件置灰、
  toast「先填好搜索 API Key」。必须先点一次「保存」把 Key 落库才解锁，与 UI 文案矛盾。
- 修复：回落规则收进 `WebSearchService.resolveKey(provider, typed)` + `isReadyResolved()`，
  设置页三处判断、对话页 `searchReady`、`search()` 内部的 isReady 全部改走它。
  `search()` 现在用回落后的 key 构造 `effective` 配置再发请求（原来留空会被直接判「没填 Key」）。

**问题二：档位亮着但 Key 缺失时静默失效**
- `searchOn = searchMode !== 'off' && searchReady`，Key 被清空后 searchOn=false → 不搜，
  而跳过提示那条分支也要求 `searchOn` → 状态栏一个字都不说。用户看着「自动」以为在联网。
- 修复：`send()` 新增一条分支，`searchMode !== 'off' && !searchReady` 时状态栏显示
  「联网搜索没生效：还没配搜索 API Key（+ 菜单 → 联网搜索）」。

**问题三（隐患加固）：财经资讯提示词同时含写作词与时效词**
- 财经资讯提示词有「提炼总结」（WRITING_WORDS）也有「最近/新闻」；原先靠 ASK_WORDS 的
  提前 return 才没被写作拦截误伤 —— 顺序一改就会把「最近有哪些财经资讯」判成写作类不搜。
- 修复：`SearchDecider.decide()` 把 TIME/FACT/NEWS 判定提到写作拦截之后、但写作词不再
  压过时效词：只有「只有写作词、没有任何时效信号」才判不搜。

**版本**：`versionName` 1.06 → **1.061**，`versionCode` 1080600 → **1080610**。
release 编译 0 error；已签名，dist/MemoAI-1.061-signed.hap 1,243,466 B；设备未连接未装机。

### 31.26 检索词与提示词解耦 + 两段式抓正文（1.07，2026-12-08）
**问题：财经资讯/社会新闻胶囊搜回来的全是「抓取工具和技能说明页面」，日期跨度 2026-01~05**
- 根因不是爬不到，是**查询词错了**：`ChatView.send()` 直接把 `content`（胶囊那整段 100 字提示词）
  当 query 丢给搜索引擎，`cleanQuery()` 只去附件块 + 截 100 字。于是「帮我看看/讲给我/注明来源/
  提炼总结」这些祈使句被当关键词，返回的自然是恰好含这些词的抓取工具/技能文档页；
  且完全没有时间约束，所以命中的是半年前的老文档。
- 官方文档里 `after:` / `before:` / `site:` / `lang:` / `-"..."` 语法一个都没用上；
  `rerank_score`（≥1.5 为优质）、`count` 最高 50、`summary` 600~800 字也都没用（还被截到 320）。

**A：检索词与给模型的话解耦**
- `QuickPrompt` 新增 `keywords` / `sites` / `days` / `deep`（全部可选，留空退回旧行为）。
  财经资讯：`keywords='财经资讯 A股 宏观政策'`，sites = cls.cn / stcn.com / cnstock.com /
  yicai.com / wallstreetcn.com，days=3；社会新闻：只锁时间窗（民生通报类没有权威白名单）。
- `WebSearchService` 新增 `SearchPlan`，`search(query, config?, plan?)` 第三参可选。
  `buildQuery()` 拼 `关键词 + site:… OR site:… + lang:zh + after:N天前`；
  `daysAgo()` 用代码算日期（不手写）。query 超 128 字符时砍关键词、绝不砍运算符。
- `SearchDecider.SearchDecision` 新增 `fresh`：手打的问题只要带时效信号也吃 7 天时间窗；
  明确说「查一下」但无时效信号的 `fresh=false`，不滤历史资料。
- 候选池：DeepSeek 请求 `count=CANDIDATE_COUNT(12)`（count 不影响单次计费），
  `rank()` 先按 `rerank_score ≥ 1.5` 过滤，再按日期倒序（有日期的在前），最后才截到用户要的条数。
  非 DeepSeek 一律原样返回，不猜拿不到的字段。
- `SNIPPET_MAX` 320 → 600（官方 summary 本来就有 600~800 字）。

**B：两段式（Search 缩范围 → Fetch 读正文）**
- `enrich()` 对靠前 `FETCH_COUNT=2` 条串行调 `POST /v1/tools/fetch` 拿 Markdown 正文，
  单条截 `BODY_MAX=1800` 字；资料块优先用正文（标【正文】），抓不到退回摘要。
- 串行是必须的：Fetch 有每域名 QPS 限制，并发打同一家媒体会 429。
- 404/403/429 一律不重试、返回空串 —— 抓不到正文只是退回摘要，绝不让整次搜索失败。
- 开关：独立 preferences key `deepFetch`（`getDeepFetch`/`setDeepFetch`，默认开）。
  **故意不塞进 `SearchConfig`** —— 那个接口在设置页/对话页/测试连接里被构造了六七处，
  加字段漏改一处就是 undefined，正是「改完搜不了」的典型死法。
  设置页新增「深度抓取：读正文 / 只摘要」一行 + token 提示。

**防「改完搜不到」的硬约束（用户明确要求）**
1. 运算符**只对 deepseek 拼**。博查/智谱/秘塔/Tavily/Serper/Bing 都不认这套语法，
   原样丢过去只会被当字面关键词 —— 搜不到还不报错，最容易把功能改死。别的家走最朴素的 base。
2. `searchWithFallback()` 三级降级：严格（站点+时间窗）→ 松站点、时间窗×4 → 不限时间 → 纯关键词。
   任何一级被质量过滤清空就降一级；全降完还空才交出第一批未过滤的原始结果（宁可给低分结果，不给空）。
3. Fetch 全程静默降级，不抛。
4. 三档（off/auto/always）、Key 回落（DeepSeek 留空取对话 Key）、`isReady` 判断全部未动。

**装机实测（hdc 192.168.0.108:40509，1.07 / 1080700）**
- 点「财经资讯」：返回真新闻 —— 社保基金境内投资管理办法（2027-01-01 起施行）、央行连续第 25 个月
  增持黄金、外汇储备 33841 亿美元环比降 0.62%、英伟达 GPU 驱动漏洞入侵韩国云服务商等；
  **来源：证券时报，2026-12-08**，带 [1][2] 引用编号，开头有宏观逻辑 + A 股影响，「五条重要资讯（由新到旧）」。
  白名单与时间窗都生效，不再出现工具文档页。
- 设置页：联网模式三档正常（自动选中、未置灰）；「深度抓取：读正文/只摘要」渲染正常；
  API Key 留空仍可用（回落逻辑完好）。
- release 编译 0 error；dist/MemoAI-1.07-signed.hap 1,254,745 B。

### 31.27 朗读播放态图标改声波 + 冷笑话提示词精简（1.07，2026-12-08）
- 播放态图标：`ic_stop_fill` 实心方块 → `playingWave()` 四根高低错落的竖条（声波）。
  用户反馈原方块「像个占位符，看不出正在读」；参考 DeepSeek 的声波图标。
  **颜色用应用强调绿 #10B981**（与分段控件选中态、设置页选中态同一个绿）——
  中途先做过蓝色 #3B82F6，用户指出「要符合 UI 统一」，已改回绿色系。
  语义：绿色声波 = 正在读（点一下停止）→ 灰色喇叭 = 没在读（点一下开始）。
  文案同步：`toggleSpeak` 的 status 由「点方块停止」改为「再点一下图标停止」。
  停止生成按钮（ChatView 2563 行附近）仍用 `ic_stop_fill`，未动。
- 冷笑话提示词：`讲一个反差感强的冷笑话，三句话以内，只讲一个。`
  → 中途为 **`讲一个冷笑话，只讲一个。`**（用户要求先后删掉「三句话以内」与「反差感强」），
  最终按用户原文定为 **`好无聊啊，讲一个冷笑话吧，只讲一个。`**。
  评估结论：不建议改。风险只有「模型可能先共情一句再讲笑话」，无害；
  真正的副作用在记忆侧 —— `ingest()` 只跳过短文本/短问句/重复输入，
  「好无聊啊」是 17 字、非问句，会被送去做事实抽取，可能存进「用户觉得无聊」这类低价值事实。
  **已向用户提示，未擅自改记忆逻辑。**
- release 编译 0 error，已签名装机（dist/MemoAI-1.07-signed.hap 1,253,650 B）；
  装机验证：点「讲个笑话」后输入框显示新文案；播放态绿色声波已确认出现
  （用户反馈「只闪了一下」—— 播报状态被 onState('') 很快复位，与本次图标改动无关）。

## 三十二、引用回复 · 胶囊拖拽排序 · 直发与上桌面分家（1.10，2026-12-09）

### 32.1 引用回复（长按双方气泡都能引用）

**入口**：`MessageMenuDialog` 第一项「引用回复」，由 `MENU_KEY_QUOTE` 控制显示；
只长按给（气泡下方复制图标那一层是「把内容带走」，不给引用）。
本地命令回执（`usedMemoryIds === CHAT_LOCAL_MARK`，如「已记住…」）不参与引用。

**输入框表现**（对齐 QQ 那一款，用户给了截图）：
- 引用条躺在**输入胶囊内部**、输入行上方，与输入行共用 `#F0F0F0` 圆角底 ——
  参考图就是「输入框上方一条灰底，里面是 `昵称:内容… ⊗`」。
  做成浮在胶囊外面的白卡是错的：那看起来像个可拖走的附件。
- 左边 2.5vp 绿竖线 + `昵称：`（`#059669`）+ 一行原文（`#8C8C8C`，超长省略）+ 右侧 ×（34×34 热区）。
- **不往输入框里插 @昵称**（用户明确要求）：引用条已经交代了「在回谁」，
  再塞一个 @ 只是多一个要删的字符。
- 输入行高度仍是 52vp、位置不动：外层只是「多了一条就往上长」，胶囊自己不重排。

**数据与上下文**：
- `chat_messages` 新增 `quote TEXT NOT NULL DEFAULT ''`（`ALTER TABLE` 平滑迁移，老消息全是空串）。
- `ChatMessage.quote` 存 `ChatQuote{role,name,text}` 的 JSON（`model/MemoryModel.ets`）。
  **存原文而不是被引用消息的 id**：那条随时可能被删（长按删除 / 清空对话），
  id 会变成指不到东西的空壳，原文永远读得懂。名字在发送那一刻定死（AI 之后改昵称，旧记录仍是当时的名字）。
- `text` 上限 `QUOTE_MAX = 240` 字（`PlainTextService.forCopy` 清洗后取），
  引用条一行放不下更多，prompt 里也不该把上文整段再发一遍。
- **三处必须同步**，少一处就会出现「模型看得见、用户看不见」或「重启后上下文变了」：
  1) 本轮 `promptText` 前缀 `【引用「X」的原话】…`；
  2) `history` 里那条 user 消息同样带前缀（下一轮模型才知道「接着刚才引的那句」指哪段）；
  3) `rebuildHistory()`（冷启 / 重新生成）也要按 DB 里的 quote 复原同样的前缀。
- 「重新生成」会把原提问的 quote 重新塞回 `this.quote` 再 send，否则等于换了个问题。

**气泡里也要看得见**：`quoteBlock(msg)` 渲染在正文之前 —— 5% 黑底 + 深绿竖线 + 署名 + 两行原文。
AI 气泡是纯白、我的气泡是浅绿渐变，半透明压一层在两种底色上都成立，不必为两侧各配一个色值。

`quoteOf()` 按原文做了 `Map` 缓存：输入框每改一个字整个 build 重跑，120 条消息逐个 `JSON.parse` 是白花开销。

### 32.2 胶囊编辑分两页：「顺序」/「直发」

一屏塞不下（用户原话），顶部加分段控件（`segmentBar()`，白底绿字的选中态与设置页分段一致）：
- **顺序**：长按拖动排序 + 上桌面开关 + 隐藏/删除 + 添加自定义；
- **直发**：只放一个开关（点一下就发 / 只填进输入框），隐藏的不列出来。

说明文字随页切换（`this.tab === 'order' ? … : …`），这是这两个开关唯一说清楚的地方，不能省。

**拖拽排序用 `ForEach(...).onMove((from, to) => …)`**（框架自带），不要自己算 dy 位移：
长按抬起、经过谁谁让位、松手落位由框架负责，自己用 PanGesture 会在滚动容器里和列表滚动抢手势。
硬约束：
1) 父容器必须是 `List`/`Grid`，且**每次迭代只产出一个 `ListItem`** ——
   行内 Divider 必须放进 ListItem 里，不能再像以前那样夹在 ForEach 两项之间；
2) **`ForEach` 的 key 里不能带 index**：拖拽是「同一批节点换位置」，key 带下标会让每一行都被判成
   新节点、整列表重建，让位动画还没播就被新树顶掉（真机表现：闪一下、不动）。
   key 仍要带 hidden/onCard/autoSend/文案（开关与文案要立刻刷新，见 30.x）；
3) 回调里只改顺序（splice 拿一项再插回去），其余字段一个别动，然后 `saveEntries` 落库 + 广播
   `CHIPS_CHANGED`；对话页那排绿字与桌面卡都靠这条广播重排。
4) 每行左侧加 `ic_drag.svg`（三横线）做可拖动线索 —— 说明文字滚出视野后就看不见了。

### 32.3 直发与上桌面彻底分家（`autoSend` / `onCard`）

1.10 之前一个 `autoSend` 同时表示「上桌面」和「对话页直发」，谁也说不清它管哪个。
现在：
- `ChipRecord.onCard` / `ChipEntry.onCard`：放进桌面 4×2 快捷提问卡（`CARD_SLOTS = 4` 上限、顺序 = 开关打开先后 `onAt`）；
- `ChipRecord.autoSend` / `ChipEntry.autoSend`：对话页点一下直接发（**无上限**）。
- **迁移**：老记录没有 `onCard` → 取当时的 `autoSend`（那时一个开关就是这两件事），行为不变。
- `ChipStore.loadForCard()` 只按 `onCard` 过滤，`isAutoSend()` 只给 ChatView 的 `applyQuickPrompt` 用，
  另加 `isOnCard()` 供卡片页同步查询；`countEnabled()` 数的是 `onCard`。
- 桌面卡上点胶囊永远是直接发（`force = true`），与这里的 `autoSend` 无关 —— 那是卡片本身的语义。

## 三十三、Markdown 排版修复 · 便签卡视觉降噪（1.11，2026-12-09）

### 33.1 引用块的绿条：border-left，不是 height('100%') 的 Column

真机现象（截图 `screenshot_20261209_115543`）：几行字的 `>` 引用拖着一条几百 vp 的绿线，
中间整片空白，后面的 `## 标题` 被顶到卡片底部 —— 看起来像「Markdown 排版坏了」。

根因：引用块用 `Row { Column().height('100%') + Text }` 画竖线。Row 的高度由内容撑开，
`height('100%')` 在「高度未定」的父容器里没有确定参照，实测拿到的是气泡的可用高度，
于是绿线按整块气泡的高度画，Row 被自身撑爆。

修法：竖线改成 **Text 的 `border({ width: { left: 3 } })`**。border 永远跟着自身内容高度走，
不需要测量、也不会被父容器的百分比坑到。**任何「跟着文字高度的装饰条」都该用 border，
不要用百分比高度的兄弟节点。**

### 33.2 表格终于能看了（MdBlockKind.TABLE）

`extractTables` 以前只服务「复制富文本 / 纯文本」，聊天界面里 GFM 表格会被当成
「一堆竖线的段落」，一行 `| 指标 | 同比 |` 下面紧跟 `|---|---|`，完全没法读。

- `MarkdownService.parse()` 增加 TABLE 块：行首 `|` **且**下一行是 `|---|` 才认；
  `MdBlock.cells` 存二维数组（第 0 行是表头），不塞进 spans。
- `MarkdownView.tableView()`：表头浅绿底 + Medium，单元格 0.5vp 边框，单格
  `maxWidth 140 / minWidth 56`，整表**横向 Scroll** —— 气泡只有两百多 vp，四列硬塞
  会把每格压成两三个字，横向滚动至少保证每格读得完整。
- `blockText()` 把 cells 也编进 ForEach key，否则流式输出中的表格会冻在第一帧。

### 33.3 另外三处「读起来别扭」的排版

1. **标题不粗**：`Span.fontWeight` 会覆盖外层 `Text.fontWeight`，只在外层写 Bold 等于没写。
   `spansView()` 增加 `forceBold` 参数，标题传 true。标题另加 `margin top 4`（h1/h2），
   否则它看起来像上一段的最后一行。
2. **嵌套列表被摊平**：`-` / `1.` 一律 trim 后层级全丢。现在按行首缩进算 level（0~2，
   每级 14vp 左留白，标记 `• / ◦ / ▪`），「1. 下面挂 - 」能看出从属关系。
3. **单个 `*` / `_` 被当斜体吞掉**：渲染层本来就把斜体关了（fontStyle 恒 Normal），
   解析层却还在吞符号 —— `3*4*5` 变成「345」、`user_id` 变成「userid」。
   现在单个 `*` / `_` 按原字符输出，只保留 `**` / `__` 的粗体。

引用内部软换行也不再无脑补空格：两侧都是中文时直接接上（否则「市场状 况」中间多一个空格），
只有两侧都是西文才补空格（`joinSoft()`）。

### 33.4 桌面便签卡：标题降权、正文优先、半透明

用户反馈四条，逐条落地（`NoteCard.ets` + `WidgetCardSettingsView.notePreview()` 同步）：

1. **标题变引言**：标题不再随档位放大（原来 17/19/21/24），固定 13sp、`#9A9A9A`、
   行高 18、不加粗。正文才是视觉核心。
2. **特大号不再截断**：原来是「抬头 18 + 标题 34 + 正文 2×29 = 118.8」去挤 119vp 的内容区，
   差 0.2vp 就把最后一行裁掉半截（用户说的「骄傲自大被截断」）。
   现在 `noteLines(font, hasTitle)` 按 `NOTE_INNER_HEIGHT(115) - 抬头 - 标题 - 间距` 算行数，
   宁可少一行也不留半行；标题缩小后标准/大号正文从 2 行变 3 行。
3. **正文深灰**：`#3A3A3A`（原 `#3D3D3D`），纯黑在浅底上对比过硬，读起来像警告。
4. **降噪 + 半透明**：卡片底色 `#E6FFFFFF`（90% 白），`form_config.json` 给 noteCard 开
   `transparencyEnabled: true`，深色壁纸下不再是生硬白板。
   **不做 backdropBlur**：卡片由桌面进程渲染，拿不到背后的壁纸，写了也只是假模糊。
   左侧绿线 3vp 实心深绿 → 2vp / 60% 不透明；星标 9sp `#CFC2A0`；日期 10sp `#C4C4C4`。

预览页必须与桌面用同一套数值（`noteLines` / 同一个 title 样式 / 同一个底色），
否则「设置页调好了，上桌面又变样」。

## 三十四、DeepSeek 云端语音接入 · 自动播报两处入口的耦合（1.12，2026-12-09）

### 34.1 DeepSeek TTS

官方文档（`api-docs.deepseek.com/zh-cn/guides/tts`）核对结果，**没有第三种音色**：

- `POST https://api.deepseek.com/v1/tools/tts`，`Authorization: Bearer <Key>`；响应体就是音频流。
- `voice_id` 只有两个：`stella`（海星，女声，默认）、`tide`（暗潮，男声）。
  **没有自定义音色、没有声音复刻、没有语速参数、也没有语种参数**（按文本自动识别
  普通话/粤语/英/日/韩/马来/阿拉伯/印尼/泰/越 共 10 种）。
- `format`：`wav`（默认，audio/wav）或 `pcm`（24 kHz / 16 bit / 单声道）；`filter_markdown` 默认 true。
- 限制：单次 ≤ 10,000 个**计费字符**（汉字算 2 个）、请求体 ≤ 64 KiB、音频 ≤ 30 分钟；
  账号并发 50（超出 429）；400 也可能是内容审核（`Content Exists Risk`）。
- 计费：每 10,000 字符 3 元（限时 1.5 元）。

落地（`TtsService.ets`）：

- `TTS_ENGINES` 增 `deepseek`；`DEEPSEEK_VOICES` 只有海星/暗潮；`isReady` 只看 Key；
  `synthDeepseek()` 用 `ARRAY_BUFFER` 收 WAV，落盘后交给现有 AVPlayer；
  失败时把 JSON 错误体解出 `message`，再按 400/401/429/503/504 各补一句人话。
- **Key 复用**：`TtsService.resolveKey('deepseek', typed)` 在留空时回落到「服务商管理」里的
  对话 Key —— **但只在对话 endpoint 含 `api.deepseek.com` 时回落**。把别家的 Key 发给 DeepSeek
  只会 401，那种「自动复用」比不复用更迷惑。
  回落写进 `get()`（不只是 synth 里），因为 ChatView 判断可用态用的是同步 `isReady()`。
- 设置页：切到 DeepSeek 时先清空共用的 Key 字段再回落（否则会把火山/阿里的 Key 发过去）；
  隐藏「自定义音色 ID / 克隆音色」入口（文档里压根没有）；语速三档置灰并解释。

### 34.2 自动播报：+ 菜单开了会弹回，设置页却能开

两个入口写的是同一份 preferences，但行为曾经完全不同，根因有两个：

1. **+ 菜单先自检再赋值**：`await preflight()` 对云端会真的合成一句「你好」，
   失败/超时就 `return`，而 Toggle 的 `isOn` 读的是 `this.autoSpeak` ——
   状态没改，组件重渲染立刻弹回关闭。用户看到的就是「开了马上关，怎么开都没用」。
2. **自动朗读条件写成 `autoSpeak && ttsReady`**：云端没配好时 `ttsReady=false`，
   开关开着也一声不出 —— 而用户是在另一处打开的，完全看不出这两件事被绑在一起。

修法：

- 开关**先落 UI 再落库**，自检移到后台，失败只 toast，绝不回写状态；
- 自动朗读只看 `autoSpeak`；云端不可用时由 `TtsService.speak()` 自动降级系统音色
  （「还没配置好，已用系统音色」每次会话只提示一次，否则自动播报会每轮弹一遍）；
- 两处入口都写 `TtsService.setAutoSpeak()` + `ttsVersion` 广播，谁改另一处都能同步。

## 三十五、记忆 P1：分类注入 · 权重衰减 · 覆盖合并 · 关键词召回（1.16，2026-12-11）

用户看完 GPT「Dreaming」的演进后要求把「总结式流水账 + 一股脑塞上下文」升级掉。先做了 P0 探针
（`service/AipProbe.ets`）：本机 `@ohos.data.intelligence` 的 `loadModel()` 稳定返回
`31300000 Inner error`，4 组参数 × 3 次退避全失败 —— **端侧向量这台机器用不了**，所以 P1 走
「不依赖向量」的路线：分类 + 权重 + 规则覆盖 + 端侧分词（失败回退 2-gram）。P2 才考虑自带
MindSpore Lite + bge-small-zh（+25MB）。

### 35.1 常驻画像 8 条（推翻了 12-07 的「主动记忆全文注入」）

- `MemoryRanking.PROFILE_SLOT_LIMIT = 8`：**主动记忆与自动画像一起排队**，没有例外。
  主动记忆靠类型基权 `2.4` 排最前，但同样受 8 条与 `PROFILE_TOKEN_BUDGET = 1200` 约束。
- 单条上限 `PINNED_ITEM_TOKEN_CAP = 400`（≈800 字），超出截断加「…」；自动事实 `80`。
- 预算裁剪循环的比较基准改成 `profileCost + maxMemoryTokens`（画像单独计费）。
- 界面上必须写清楚（`SettingsView` 记忆页脚 + 主动记忆子页 + `MemoryGuideView`），
  否则用户存了 30 条只有 8 条生效，会以为「它怎么不记得我说过的」。

### 35.2 权重：类型 × 衰减 × 使用 × 置信度

`MemoryRanking.weightOf()` = `类型基权 × 0.5^(天数/45)（下限 0.3） × (1 + ln(1+accessCount)×0.6) × confidence`。
**不存 weight 字段**：`updatedAt / accessCount / confidence` 都在库里，每轮现算比维护一列更不容易漂。
排序只在内存里做，`accessCount` 仍由 `bumpAccessMany` 在「真的进了 prompt」之后结算。

### 35.3 覆盖（supersede）与合并

- 新列 `memories.supersededBy`（0 = 有效，>0 = 被该 id 覆盖），迁移见 `MemoryDb` migrations。
- **写入侧**：`upsertFact` 遇到同 subject + 同 predicate 的旧记录时，若 predicate 是**单值属性**
  （`MemoryCurator.singleValued`：住哪/生日/手机/职业/公司…），旧值立刻置失效，不等后台 ——
  「我搬到上海了」的同一轮里 AI 不能再答「你住在杭州」。
- **后台侧**：`MemoryCurator`（单飞 + 8 分钟节流）扫自动事实，2-gram **Dice 系数** ≥ 0.72
  （或一条是另一条加长版且短句 ≥ 8 字）视为同一件事，保留较新的一条、旧条 `supersededBy` 指向它，
  `accessCount` 相加；再给缺 `kw:` 的补关键词。用 Dice 不用 Jaccard：后者对长度差太敏感，
  「我住在杭州」「我住在杭州市西湖区」只有 0.57 合不了；阈值也不能再低 —— 「我喜欢猫 / 我喜欢狗」
  同样是 0.667，再降就会把多值偏好误合并。
- **绝不物理删除**，也绝不碰主动记忆（`listAutoActive` 用 SQL 排除 manual/记住/explicit）。
- 上下文、`listMemoryGroups`、`查看记忆` 的列表与计数全部只看 `supersededBy = 0`；
  备份仍整表带走（`MemoryItem.supersededBy` 可选，老快照导入按 0 处理）。

### 35.4 关键词召回（@kit.NaturalLanguageKit，失败静默回退）

- `service/KeywordExtractor.ets`：`textProcessing.init()` + `getWordSegment()` / `getEntity()`。
  init 失败/超时/返回空 → 回退 `MemoryPolicy.terms()` 的 2-gram；**任何异常都不许冒到调用方**，
  记忆召回是发消息的热路径，NLP 挂了顶多召回差一点，不能发不出消息。
- 超时分层：热路径 init 最多等 1.2s（超时只作废这一次，不判死）；单次分词 800ms；探针 6s。
- 写入时把关键词落成 `tags` 里的 `kw:<词>`（`composeTags` 先清旧 kw: 再重建，最多 8 个），
  召回时命中 kw: 记 3 分、命中正文记 2 分、2-gram 记 1 分，再与权重 `blended`（×1+0.35×score）。
- 探针 `KeywordExtractor.probeOnce()`（EntryAbility，3s 后）写 hilog `NlpKeywords` +
  `files/nlp_probe.txt`，用真机结论决定是否值得继续投入这条路径。

**真机结论（2026-12-11，HBN-AL10 / API 26）：NLP 可用。** `textProcessing.init()` 355~573 ms，
分词单句 17~38 ms，实体识别能给出 `杭州/location`、`西湖/location`、`下周三/datetime`。
所以「P0 AIP 不可用」只是向量那条路走不通，分词这条路是通的 —— 这也是 P1 不依赖向量的底气。

加速冻结的取词规则（都是实测踩出来的）：

- **重叠动词丢掉**：`看看/试试/想想` 词性虽然是 v，AA 式表示「随便做一下」，不指向任何对象。
- **轻动词黑名单**：`LIGHT_VERBS`（帮/弄/搞/做/用/去/来/给/让/说/看/听/找/问/改…）。
- **单字泛名词进停用词**：`事/话/人/年/月/日/天/次/点/样/方面` —— 否则每条记忆都命中每次查询。
- **长词优先**：同一句里「杭州」和「杭州西湖」只留长的。`kw:` 召回是 `LIKE '%kw:杭州%'`，
  长标签也能被子串命中，留短的反而多拉无关内容。
- **实体并入关键词**：`keywords()` 在分词结果上再补 `entities()`（去重、总量仍受 `WORD_CAP` 约束），
  因为分词会把地名切碎（「西湖区」→「西湖」+「区」），实体给的是整块。

### 35.5 预算收紧

`DEFAULT_MEMORY_POLICY`：2200/600/700/8/4 → **1000/350/350/6/3**；其他记忆 12 → 6 条，
事件摘要 3 → 2 条，关键词相关 6 → 4 条。典型一轮记忆段从 3000+ token 降到 1200~1600。

### 35.6 主动记忆的旧值也要被新说法改正（1.16 补丁，2026-12-11）

用户实测：说过「记住我住在杭州」，后来又告知「从杭州搬到上海」，AI 回答已用上海（近期记忆/原文里有），
但「主动记忆」栏里还是「我住在杭州」。根因有两层：

1. 自动事实之间的覆盖靠 `predicate` 相同，而主动记忆的 predicate 一律是「记住」——永远判不出冲突；
   `MemoryCurator.listAutoActive` 又按设计排除主动记忆，所以后台整理也碰不到它。
2. 更关键：这台机器的库里**一条自动事实都没有**（`整理跳过：没有 AI 自动抽取的记忆`），
   所以「写入即覆盖」根本没有触发点，新信息只存在于会话总结和对话原文里。

修法（`MemoryService.correctPinned` / `reconcilePinnedFromChat` / `reconcilePinnedForText`）：

- **判据从 predicate 改成正文的属性组**（`MemoryCurator.ATTRIBUTE_GROUPS`）：住/居住/搬到/城市… 归 residence，
  生日/出生 归 birth，手机/电话 归 phone…。主动记忆按正文认组，自动事实按 predicate 认组，跨来源才能对上。
- **两个触发点**：① 每条用户消息写入时（`ingest` 里，排在总开关判断之前 —— 主动记忆关着开关也进上下文，
  那就得照样保持正确）；② 启动 25s 的补账（扫最近 200 条对话 + 有效事实），补升级前就发生过的情况。
- **只改写、不新增**：`content` 里把旧值替换成新值（`valueAfterAttribute` 取「属性词后面的那段」），
  保留 id / 来源 / 创建时间，相当于用户自己改了一遍；不做 supersede —— 否则主动记忆栏会凭空少一条。
- **安全边界**：≤60 字、能认出单一属性组、取得出旧值、非昵称、非「人设模板」长文；
  值是「上班/这里/附近」这类泛词、含「的」的修饰短语、单字碎片一律放弃。取不出就不改。
- **防误判**：只认陈述句 —— 疑问（我住哪？）、记忆命令（记住…）、否定/意愿（我不喜欢住在上海）都不认。
- **防自我阻塞**：自动改写会把 `updatedAt` 刷成现在，再用「时间比较」就会把自己挡在门外。
  所以判「谁更新」用**消息 id**（`afterMsgId > m.sourceId`，对话里的先后），并给自动改过的行打 `fix:auto`。
- 历史脏值自愈：早先取值把方向词带进来（「我住在上海去」），启动时按 `/(去了|来了|去|来)+$/` 清尾巴。
- `buildContextSection` 增加 `coveredByProfile()`：主动记忆改正后，同属性同值的自动事实不再重复占画像名额。

真机验证：旧值「我住在杭州」→ 启动补账 1 条 → 「我住在上海」（先出现过「我住在上海去」，清尾巴后修正）；
再次冷启无任何更正日志 = 幂等。

## 三十六、交互动效四件套（1.17，2026-12-12）

用户点名单要的四条动画：发送跟手、删除收拢、展台共享元素、朗读呼吸光。全部在既有 `Motion`
规范内做（≤320ms、位移 ≤10vp、不用弹簧），只有第 3 条破例用共享元素 —— 理由是它属于
「同一个物体从 A 位置变到 B 位置」，不是列表刷新，不存在抢帧。

### 36.1 发送后列表要「跟手」

`send()` 里 push 用户消息后调 `followNewMessage()`，不再是等第一段流回来才滚。

**为什么分两拍**：push 那一刻新 item 还没测量出高度，`scrollTo(99999)` 只能滚到「旧的底」，
等它真长出来人已经停在上方一屏。所以立刻滚一次接住当前高度，160ms 后再滚一次并回弹。

**回弹是自己做的**（`nudgeJelly()`，`JELLY_NUDGE = 0.012`）：`EdgeEffect.Spring` 只在手指
拖越界时才触发，程序化 `scrollTo` 到底不会弹。做法是把列表 `scaleY` 瞬间拉到 1.012，
40ms 后用 `releaseJelly()` 的 Friction 曲线收回 —— 手上有一下「到底了」，肉眼几乎看不出形变。

### 36.2 删除分两拍 + 5 秒撤销

- **第一拍**：`deletingKey` 标记这条，`opacity → 0`、`scale → 0.96`，130ms。
- **第二拍**：`commitDelete()` 里用 `animateTo` 包 `splice`，下面的行滑上来补位。
  一步到位的话被删那条是硬消失的，像闪了一下。
- **撤销条**：`undoBar()` 占一行（不是浮层 —— 浮层要么挡输入区，要么被底部导航裁掉），
  5 秒窗口。`undoDelete()` 重新 `insert` 并**按 createdAt 插回原位**，不是追加到末尾。
- **附件文件延迟删**：`stashUndo` 只记下来，`finishUndo(true)` 才真删。
  否则撤销回来的图片全是裂的。删第二条时先把上一条结算掉，同时只留一份待撤销。

### 36.3 展台照片 ⇄ 全屏预览的共享元素

`STAGE_PREVIEW_ID` 两边共用（ChatView 的展台 `Image`、Index 预览层 `Image`）。

- 展台主图点击 = 看大图（换图仍然只走右下角玻璃圆钮，两个动作不抢手势）。
- 打开时 `stageDim = true` 把展台那张 `visibility(None)` —— 转场要求同 id 在树上只有一份，
  否则系统不知道从哪个几何开始插值。
- 打开/关闭都在 `animateTo` 里发起；关闭用 `Index.closePreview()`，同一帧里
  「预览节点退出 + 展台节点复原」，两端才都在。
- **Index 不再直接用 `previewPath` 做条件渲染**：路径清空节点就没了，共享元素没有目标可缩回。
  改成 `showPreview` + `previewSrc`，路径清空后仍留着图，等退场播完再收。
- 跨 `TabContent` 能否取到源节点未经验证（本机取不到截图）。**不成立也不会坏** ——
  预览层仍带 `Motion.fade`，会退化成淡入淡出。

### 36.4 朗读呼吸光

`BREATH_MS = 1400`，和声波（130ms）**分开两个相位**：共用一个相位的话气泡会每秒抖 7 次，
像报警而不是在说话。`startWave()/stopWave()` 里成对启停 `breath`。

作用在气泡的 `border`（1vp 品牌绿 `#143E7153 ↔ #3D3E7153`）与 `shadow`（radius 6 ↔ 14）上，
配 `.animation({ duration: BREATH_MS })`。**用描边而不是放大气泡**：流式输出时气泡高度一直在变，
任何改尺寸的效果都会跟着抖；描边画在边界上、不参与布局。

### 36.5 1.17 装机后的四处修正（同日）

用户真机验收后提的，全部落在 1.17 上，没有升版本号。

1. **撤销条不再是黑框**：原 `undoBar()` 是 `#2E2E2E` 实心深色横条，整个 App 是纸白 + 墨绿，
   那块黑条像别的 App 的通知。改成白底 `#FFFFFF` + 淡描边 `#E7EAE8` + 轻投影 `#14000000`，
   文字 `#5F6E64`，左侧补 `trash` 图标，「撤销」改成墨绿浅底胶囊（`#E3F0E9` / `#2F6B4F`）。
2. **恢复也要有动画**：`undoDelete()` 原来只把 `animateTo` 包在 splice 上，节点是硬出现的。
   新增 `@State restoringKey`：插回之前先立成「透明 + scale 0.96」，48ms 后放开，
   由行上的 `.animation` 走到终态 —— 删除与恢复共用同一套几何，一进一出对称。
   `.animation` 的时长按状态切（删除 130ms / 恢复 `Motion.BODY`）；
   恢复中那条的 `.transition` 强制 `IDENTITY`，否则会与 `rise()` 叠成两层淡入。
3. **呼吸光原来太淡**：1vp 描边 8%↔24%、投影 6%↔15%，纸白底上等于没有。
   现在描边 2vp `#4D3E7153 ↔ #BF3E7153`（30%↔75%），投影 radius 12↔24、`#1F↔#5C`（12%↔36%）。
   仍然只动颜色与投影，不改尺寸。
4. **文字与开关四件**（用户追加）：`头像设置 → 对话照片` 下面加「点击照片全屏预览」开关，
   默认关闭（`AvatarService.getStagePreview/setStagePreview`，存 `stagePreview`，写后 `notify()`）；
   `ChatView.stagePreviewOn` 关着时点展台照片不跳全屏（没照片时仍可点去挑图）；
   「播放音色」底部说明只留「云端统一 24kHz…已准备好」一句；
   「我的」页副标题里的「、」统一成「·」，系统设置副标题改为「震动 · 对话小胶囊 · 桌面卡片」。

### 36.6 粒子三处 + 撤销条的取舍（12-12 下午）

用户先要「华为那种粒子特效」，确认可用后落在三处，最后按验收砍掉一处。

- **能不能调**：能。`Particle` 是 ArkUI 自带组件（`component/particle.d.ts`，
  `SystemCapability.ArkUI.ArkUI.Full`，API 10 起），不是私有接口、不需要权限，
  华为官方「粒子动效」就是它。**做不到的**是「按字形碎开」：那要把文本渲染结果读成像素再取样，
  ArkUI 没有这条通路，只能 Canvas 逐帧算，流式列表里跑不动。做的是「整块区域代表性粒子化」。
- **发送迸发**（`SendBurst`）：发射线压在输入框上沿、盒子做到 200vp 高再 `offset` 上移，
  否则 `Particle` 只画在自己盒子内，抛物线整段被裁掉（第一版只看到贴上沿一排点）。
  50~110vp/s + 向下加速度，最高 10~40vp，正好在输入框与上方气泡之间的空白里抛一下。
- **删除消散**（`DissolveCloud`）：两簇粒子（深灰绿模拟墨点 + 亮绿点缀），全向 10~55vp/s，
  520ms 淡完。**尺寸必须由外部给死**：用 `100%` 会在「Stack 尺寸由子节点撑开、子节点又要百分比」
  的循环里退化成整屏铺开（实测整页下灰雪）。ChatView 用 `rowBoxes`（每行 `onAreaChange`
  记尺寸）+ `delW/delH` 传入，并内缩 `[16,34] / [w-32,h-62]` 只从气泡本体散出。
- **朗读碎屑**：做完又被用户否掉（读长文时右下角一直在动，抢注意力），已删，只留呼吸光。
- **撤销横幅删除**：用户说「好傻」。`undoBar` / `undoMsg` / `undoDelete` / `stashUndo` /
  `finishUndo` / `UNDO_WINDOW_MS` 全删；附件文件从「5 秒后删」改为 `commitDelete` 里当场删。
  `restoringKey` 保留（恒 -1，将来撤销挪到别处时可直接用）。
- **补位动画**：`animateTo` 的时长从 `Motion.BODY`(220) 提到 **300ms + EaseOut** ——
  删一条要挪动整段对话，位移可能几百 vp，220ms 会显得「弹」一下。
- **呼吸光 v3（折中）**：描边退回 1vp、22%↔52%；光晕交给更亮的绿 `#5FA97C`，
  半径 12↔22、10%↔30%。线只勾边，亮度来自晕开的投影 —— v2 的 2vp 深绿实线被嫌「太难看」。

### 36.7 顺手改的四处（同日）

- 头像设置「对话照片」下加「点击照片全屏预览」开关，**默认关**（`AvatarService.getStagePreview/
  setStagePreview`，key `stagePreview`，写后 `notify()` 广播）；关着时点展台照片不跳全屏。
- 「播放音色」底部说明只留「云端统一 24kHz…已准备好」。
- 「我的」页副标题顿号统一成 `·`；系统设置副标题改为「震动 · 对话小胶囊 · 桌面卡片」。

### 36.8 文案收口与版式统一（12-12 下午第二拨）

- **联网搜索**：`WebSearchService.modeHint('auto')` 两处统一成「「查一下」命令可直接启用搜索功能」
  （原来设置页是四类场景的四行长句，没人读完）；页面底部那段「三档只在…同一处设置…不挡住你的问题」整段删掉。
- **对话参数**：删掉卡片外那段「温度只影响对话回答…无需重启」（`EXTRACT_TEMPERATURE` 随之不再 import）。
- **对话命令速查**：删掉第三句「记忆和历史事件用同一套编号…不用记两套规则」。
- **备份与恢复**：删掉「服务商与 API Key、头像、外观等设置不在备份里，换机后需重新配置」。
- **震动反馈**：删掉档位卡下面那段「选中的那一档会立刻震一下…把本应用的震动关掉了」。
- **头像设置分三张卡**：头像卡（我的/AI 头像 · 对话照片 · 全屏预览开关）/ 昵称卡（昵称 · 两个昵称 ·
  写入/撤销记忆）/ 昵称记忆保护卡。
- **「昵称记忆保护」跑到卡片外面**：根因不是这一行，是整页的高度被钉死 —— 根 Stack 的 `height('100%')`
  和根 Column 的 `constraintSize({ minHeight: '100%' })` 在 Scroll 里都按**视口**解析，
  外层 Scroll 拿到的内容高等于视口高 → 认为一屏装得下、滚不动，多出来的部分就被画到卡外、压在导航上。
  两个都去掉，高度交给内容撑开，页面才能滚（真机已验证）。这一行还额外给了独立卡 + 写死 60 行高。
- **子页底部留白 104 → 140**：悬浮导航实测比 104 高，滚到底最后一张卡会被压住。
- **滚动条**：设置首页与 14 个子页的 Scroll 全部 `scrollBar(BarState.Off)`（那条细长灰杠和纸白底不搭）。
- **外观设置分两张卡**：界面（显示模式/界面字体/列表视图/沉浸式状态栏）/ 对话排版（正文/字号/行距/段间距）。
- **系统设置**：「桌面卡片」由 12 号灰字改成 `SettingsSectionTitle(accent)`，与其它子页分组标题一致。
- **震动反馈字号**：档位行 14/11 → 15/12 且走 `uiFont()`；总开关行同样走 `uiFont()`（原来写死，不跟外观字号缩放）。
- **桌面便签卡 / 快捷提问卡子页**：根容器原来自己带 `padding({left:16,right:16,bottom:96})`，
  叠在外层 16 页边距上，卡片左右各多 16、比其它页窄一圈；宽度与底部留白交还容器，卡片标题 14 → 15。

### 36.9 设置页留白统一（12-12 下午第三拨，1.18）

用户反馈链路：先「分割之后列表项太紧凑，能不能设一个统一距离，加大留白」→ 改完说
「原来的也要改，UI 要全部统一」→「界面太紧凑了，毫无呼吸感」→「比如 AI 的记忆页面，
这些列表项之间的间距是多少？我要加的就是这种间距」→「行高不用再加了」。

关键是分清**行高**与**间距**：他反复说的「间距」是列表项/卡片之间的空隙，不是把行撑高。
行高基准来自「我的」页那条入口行（图标 + 标题 + 副标题 = 66vp），他说「这个高度就可以」。

最终只留四个常量，**全部在 `components/SettingsKit.ets`**，页面里不许再写 5/8/10/14/16 的散数：

| 常量 | 值 | 用在哪 |
| --- | --- | --- |
| `SETTING_GAP` / `SETTING_ROW_PAD_V` | 12 | 所有行内上下（分割线两侧各 12，相邻两行 24） |
| `SETTING_ROW_MIN_H` | 66 | 行最小高（12 + 42 + 12），分段控件/步进器/开关行全部撑到同一高度 |
| `SETTING_CARD_GAP` | 32 | 卡片与卡片之间（AI 的记忆、系统设置这种一卡一项的列表） |
| `SETTING_SECTION_GAP` | 24 | 分组标题上方 |
| `SETTING_CARD_PAD_V` | 4 | 卡片自身上下补一点，别让首行贴圆角 |

- 改到的页面：我的（分组标签 12→13）、外观设置、头像设置（副标题收成单行，去掉「· 本地图片」后缀）、
  系统设置、震动反馈、桌面卡片两页、备份与恢复、本机备份、WebDAV、联网搜索、对话参数、播放音色、
  对话命令速查、记忆是怎么工作的、关于、服务商管理、对话小胶囊编辑页。
- **所有子页分组标题统一 `SettingsSectionTitle(accent: true)`**（绿色竖条 + 13 号）：原来有一半页面是
  12 号浅灰字，和带竖条的页并排看就是两套。BackupView 的 `margin top -14` 随之改 `-12`。
- **AI 的记忆页**：四张卡原来是 `padding({left:14,right:14,top:10,bottom:10})` 写死，行高只有 56；
  现在走常量，行高 66，卡间距 32 —— 这页就是用户点名「间距不够」的那页。
- 卡内列表不再叠 `Column({space:4})`，相邻行的间距只由行自身 padding 决定（否则 24 + 4 = 28 又乱了）。
- 头像行副标题必须 `maxLines(1)`：右侧「恢复/更换」两个按钮占宽，不锁单行会折成两行把行撑高。

### 36.10 AI 的记忆页改「靠左小标题 + 单卡一行」（12-12 下午第四拨，版本仍 1.17）

用户要求：「AI 的记忆页面现在又太空，把内容往下移」→「超长期记忆系统这里添加一个总开关，
后面的列表项添加记忆1、记忆2、记忆3，这种靠左的小标题」→「效果和我的页面这一样的」
→「总开关，记忆一：记忆二，用汉字吧，前面也要有那个竖着的绿色1」→
「去掉总开关、记忆一、记忆二、记忆三，前面的这个绿色的竖条」（**最终结论：只有字，不要竖条**）。

结构（`SettingsView.ets` 的 `panel === 'memory'` 分支）：
- `Column({ space: 8 })`，节奏与本文件 `build()` 里「我的」页一致（标签 → 8 → 卡）；
- 四个小节标签：`总开关` / `记忆一` / `记忆二` / `记忆三`，走新增的 `@Builder memLabel(title, padTop)`
  —— 13 号 `#8C8C8C`、`letterSpacing 0.4`、左 4；**不带绿色竖条**（卡里已有浅绿图标，两处绿打架）；
- 每组一张白卡（radius 16 + 轻投影 + `clip(true)`），卡里就一行：开关行 / 近期记忆 / 主动记忆 / 会话总结；
- `padTop`：首个标签 0，其余 16 → 卡到下一个标签 = 父 space 8 + 16 = 24；
- 整块 `.padding({ top: 10 })`，首个小标题不贴着导航栏（「把内容往下移」）。

### 36.11 分组标题上下间距的「双倍」坑（同批修复）

`SettingsSectionTitle` 自带 `padTop=SETTING_SECTION_GAP(24)` / `padBottom=4`。
页面外层如果是 `Column({ space: SETTING_CARD_GAP })`，标题作为 sibling 会**再吃一次 32**：
上方 24+32=56、下方 4+32=36 —— 这就是「系统设置 → 桌面卡片标题上下各空一大块」。

现在组件有两个可调参数：`padTop`（默认 24）、`padBottom`（默认 4）。规则：
- 父容器**不带** space（`Column()` / `Column({ space: 0 })`）→ 用默认值；
- 父容器**带** `SETTING_CARD_GAP` → 必须把父容器 space 改 0 或显式给 `padTop/padBottom`。
`SystemSettingsView` 已改为 `Column({ space: 0 })` + `padBottom: 8`。

### 36.12 版本号被要求改回旧值时的装包坑

`versionName 1.17 / versionCode 1170000` 装到已装 1.18 的机器上会报
`9568263 install version downgrade`。`hdc app install -r -d` 可降级覆盖（不清数据）。
`tools/verify_ui.py` 已加兜底：识别 `downgrade` 后自动带 `-d` 重试一次。

### 36.13 一级大标题「一深一浅」的根因是 fontFamily（12-12 下午第五拨，1.17）

用户：「对话页顶部的这个昵称，和便签页面的全部便签，看的就是不一样，这个昵称太大了」
→ 实测同字号（TITLE_PAGE）、同行框（y150–241）、每字宽差 0.4%，判定不是字号问题
→ 用户：「选第一个」（只统一颜色）→ 又补：「我就是觉得这个全部便签更黑一些」
→ 最终：「原来是字体不一样，哈哈」。

**根因**：标题栏昵称是**全应用唯一**强制 `.fontFamily('HarmonyOS Sans SC')` 的文本
（`ChatView.ets` 里 `this.interfaceFont` 全页只出现这一处），便签页大标题没设字族、
走系统默认。同一个字形在两种字族下笔画覆盖率不同 → 同字号也会一深一浅。

像素实测（1260×2844，密度 3.0）：
- 改前：昵称 dark10=14.2 / 每字 2447 墨点；便签 dark10=22.4 / 每字 2605 墨点
  —— 昵称**核心更深但笔画更细**，整体观感反而偏淡。
- 改后：两处 dark10 均 23.5（完全相等）。

**处理**：两处标题的字族、色值、字距全部对齐
- `ChatView` 昵称：`fontColor('#1A1A1A')` → `'#232323'`（与便签字面一致）；
- `NotesView` 大标题：补 `.fontFamily(interfaceFont || 'HarmonyOS Sans SC')` +
  `@StorageLink('interfaceFont')`，让「外观设置 → 界面字体」对一级标题一并生效。

教训：**大标题的「一致」不能只看 fontSize 和 fontColor**，fontFamily 必须在同一层级统一；
以后新增一级页面标题，字族表达式要抄同一份，不要留孤例。

### 36.14 联网搜索页拆卡 + 「界面字体」真正全站跟随（12-12 傍晚，1.18）

用户两拨要求：
1. 「把联网搜索页面的联网模式和下面的服务商切割一下，距离要一致，UI 要统一」
   —— 原页整页只有一张卡（联网模式 → 三个服务商 → API Key → 结果数 → 深度抓取 → 测试连接），
   中间只隔着 0.5 的分割线。现在拆成两张卡：卡一「联网模式」，卡二「服务商」，
   卡间距走页面容器的 `SETTING_CARD_GAP(32)`，与系统设置/外观设置同一档。
2. 「字体改为全部跟随」「除了副标题，其他字体全部跟随」
   —— ArkUI 没有容器级字体继承，只能逐组件设 `fontFamily`。做法：
   - `SettingsKit` 的 `SegmentedControl / OptionRow / SettingsSectionTitle(accent) / SettingRow`
     各自加 `@StorageLink('interfaceFont')` 并给主文字加 `.fontFamily(this.interfaceFont)`；
   - 其余 18 个设置页文件用脚本给每个 `struct` 补同一个 `@StorageLink`，
     并把 `fontColor('#232323' / '#2E5F43' / '#059669')` 的文本统一追加 `.fontFamily(this.interfaceFont)`；
   - **灰色小字（#8C8C8C / #9A9A9A / #B3B3B3 / #C9C9C9）一律不设 fontFamily**，
     即用户说的「小字统一为默认的鸿蒙字体」。
   - `AppearanceService.bodyFamily` 改为：`bodyFont` 优先，未设则回退 `interfaceFont`，
     最后空串 = 系统默认。这样便签正文、记忆正文、聊天气泡都跟着同一个字体走。
   - 三处大标题的兜底从写死 `'HarmonyOS Sans SC'` 改为传空串（`fontFamily(this.interfaceFont)`），
     真正跟随系统字体。
   - 设置项名称从「大标题字体」改回「界面字体」，副标题写明
     「标题、列表、按钮与正文统一跟随；灰色小字保持系统字体」。

版本 1.18 / 1180000，产物 `dist/MemoAI-1.18-release-signed.hap`。

### 36.15 「正文字形」开关：默认 / 细黑 / 宋体（12-12 傍晚，1.19）

**起因**：用户觉得「我」的气泡、便签正文、记忆正文「被加粗了」，和 AI 回复不一致，
并给了两张参考图（阅读类 App 的宋体正文、小红书的细黑正文）。

**结论（不是加粗，是字体族）**：
- 三处正文代码里一个 `fontWeight` 都没有，默认 400。真机像素实测：
  同一「好」字、同样 68px 字宽，笔画中位宽 —— 系统默认字 9px、`HarmonyOS Sans SC` 只有 5～6px。
- `MarkdownView.family()` 原来兜底写死 `'HarmonyOS Sans SC'`，导致**只有 AI 回复**用了那份细字面，
  其余全是系统默认字 → 对比之下「我方气泡显得粗」。已改成原样透传 `this.fontFamily`。
- 顺手去掉 `LicenseView` 的同款硬编码。

**新增开关**（`AppearanceConfig.bodyFace`，`'system' | 'thin' | 'serif'`，默认 `system`）：
- 位置：外观设置 →「对话排版」第一行「正文字形」，两档 `默认 / 细黑`。
- 映射：`thin → 'HarmonyOS Sans SC'`（`/system/fonts/HarmonyOS_Sans_SC.ttf`，鸿蒙黑体简中 Regular，usWeightClass 400）。
- **「宋体」档已删**（同日撤）：`'Noto Serif CJK SC'` 在真机上便签正文能生效、对话页气泡完全不跟，
  属于「改了看不见」的选项，用户要求删掉。旧的 `bodyFace: 'serif'` 配置走不到分支，等同 `system`。
- 只走 `AppearanceService.bodyFamily()`，因此只影响**气泡、便签正文、记忆正文、AI 回复**；
  界面标题 / 列表项仍归「界面字体」管，两套互不影响。
- 真机实测（同字 68px）：「默认」笔画中位 9px、均值 13.4；「细黑」6px、均值 9.6。
  「宋体」在便签页肉眼即见横细竖粗（对话页气泡不跟，故撤档）。

**改到的文件**：AppearanceService（接口 + DEFAULT + get/save + bodyFamily + 两个族名常量）、
AppearanceSettingsView（OptionRow + setBodyFace + clone/state 补字段）、
ChatView / NotesView / SettingsView 三处 `@State appearance` 字面量补 `bodyFace: 'system'`、
MarkdownView、LicenseView。

版本最终按用户要求回到 **1.18 / 1180000**，产物 `dist/MemoAI-1.18-release-signed.hap`（-unsigned 同名）。

### 36.16 「角色设置」改名 + 动作按钮收口 + 命令速查三板块（12-12 傍晚，1.18 内）

**1. 头像设置 → 角色设置**
- 入口行标题、子页标题、副标题（`头像 · 昵称 · 记忆写入`）、记忆说明页里的引用文案全部改为「角色设置」；
  代码注释里出现的旧名也一并同步，避免以后按注释找不到入口。
- `panel` 标识仍是 `'avatars'`（改它要动路由，没必要）。

**2. 写入 / 撤销写入记忆 → 统一按钮**
- 新增 `SettingsKit.SettingButton`：胶囊按钮，高 42、圆角 12、字号 14 / Medium，
  `tone: 'primary'`（浅绿底 `#ECFDF5` + 深绿字 `#059669`）、`'danger'`（浅红底 `#FDF0EE` + 红字 `#C0584A`），
  `active: false` 时灰底 `#F2F4F3` + 灰字且吞掉点击。带 `HapticService.tap()`。
- 角色设置页：两行「左文字 + 右灰注释、点整行」换成并排两颗按钮（`Row space 12`，各 `layoutWeight(1)`），
  说明文字下移成一行 10 号居中灰字，并按 `namesInMemory` 切换文案。
- **「撤销写入记忆」按 `namesInMemory` 置灰**：没写入过就没有可撤销的，原来点了会弹「没有找到昵称写入的记忆」。

**3. 对话命令速查：一张卡 → 三张卡**
- 顺序按用户口径重排，`换个新上下文` 从末尾上移到 `记住…` 下面（同属「写入 / 切上文」）；
  卡间 `SETTING_CARD_GAP = 32`，卡内行间仍是 `SettingsDivider()`（0.5vp + 行内 12 上下）。
- 板块划分：① 记住… / 换个新上下文 ② 查看记忆 / 历史事件（只读查询）③ 忘掉 / 修改 / 撤销（会动记忆）。
- 顶部「在对话句首使用命令」标题与底部两行说明原样保留。

**验证**：BUILD SUCCESSFUL；签名装机（同 versionCode 1.18 覆盖安装通过，无需 `-d`）；
真机截图确认入口行显示「角色设置 / 头像 · 昵称 · 记忆写入」、子页两颗等宽胶囊按钮、
命令速查三卡顺序与间距一致。版本号本次未动（仍 1.18 / 1180000）。

### 36.17 文案收口 + 联网搜索三卡 + 版本 1.20（12-12 晚）

**1. 角色设置副标题**：`头像 · 昵称 · 记忆写入` → `头像 · 昵称设置`。
中间点与全站一致（`·`，U+00B7，两侧各一个半角空格，同「思考强度 · 温度」）。

**2. 外观设置「对话排版」改名 + 加解释**
| 改前 | 改后 |
|---|---|
| 正文字形（默认 / 细黑） | **正文字体**（默认 / **原生**） |
| 正文字体（导入字体） | **全局字体** |
| — | 新增一行 11 号灰字：`只调整对话页、便签、记忆的字体显示效果。` |

- 选项 key 仍是 `'system' | 'thin'`，只改显示文案，**不动存储**（老配置 `bodyFace: 'thin'` 照旧生效）。
- 「界面」「对话排版」两个区块的分工不变：`界面字体` 管界面文字，`正文字体` 管正文，`全局字体` 是导入入口。
- 注意：`全局字体`（`bodyFont`）实际只进 `bodyFamily`，也就是**只作用于正文**；名字叫「全局」但行为没变，
  真要全站生效得同时写 `interfaceFont`。本次未改行为，避免一次改两件事。

**3. 联网搜索：从「API Key」处分割**
- 一页三卡，卡间 `SETTING_CARD_GAP = 32`：① 联网模式 ② 服务商（七家列表）③ **API Key 与检索**
  （API Key 输入 + 保存 → 分割线 → 每次结果数 / 深度抓取 / 测试连接 / 测试结果）。
- 先按「每次结果数」拆过一版，用户改成「从 API Key 这里分割」，已按后者落地。

**4. 版本 1.20 / 1200000**（先改 1.19，用户随后要求 1.20）。
产物：`dist/MemoAI-1.20-release-signed.hap` / `-unsigned.hap`（1.18 的两个包保留未删）。
BUILD SUCCESSFUL；签名装机；真机截图核对：角色设置副标题、外观设置四行、联网搜索三卡间距一致。

### 36.18 外部信息源 P0：RSS 当喂料管道，不当阅读器（12-13，1.21）

**用户口径（两条已定）**
1. 落位并入「AI 的记忆」，不做独立入口 —— 「用户的感知应该是 AI 看到了什么新东西」；
2. 冷启动同意「AI 生成源候选」（不是用户自己找 RSS）。

**为什么不做阅读器**：手机上比 RSS 阅读打不过专业工具；而「我关心的事今天有什么变化 + 跟我三个月前说的那句
话联起来」需要画像，别处没有。所以界面上永远没有文章列表、未读数、红点、下拉刷新。

**新增文件**
- `model/FeedModel.ets`：FeedSource / FeedItem / ParsedFeed / FeedCandidate / FeedPick / FeedRunResult。
- `data/FeedDao.ets`：源与条目的 CRUD。去重靠 `(feedId, guid)` 唯一索引 + INSERT OR IGNORE，
  **不靠时间窗**（源的 pubDate 经常乱写/缺失）。
- `service/RssParser.ets`：`convertxml`（@kit.ArkTS）把 XML 转对象树 + 容错取值。
  走系统实现而不是自写状态机：CDATA / 命名空间前缀 / 实体 / 畸形闭合在真实中文源里全会遇到。
  **坑**：`ConvertOptions` 的 11 个 key 名在 d.ts 里是必填（trim + declarationKey…elementsKey），
  只写 ignoreXxx 会编译失败（10505001）。
- `service/FeedService.ets`：四级漏斗。抓取 → 本地剪枝 → 一次批量精读 → 成卡。
- `components/FeedSettingsView.ets`：关注源 / 让 AI 找源 / 现在读一次 / 结论卡。
- `MemoryDb`：`feeds`、`feed_items` 两表 + 两个索引。
- `LlmService.jsonChat(system, user, temperature)`：通用一次性 JSON 调用（复用 completeOnce + stripJson）。

**漏斗与成本**
| 层 | 做什么 | 成本 |
|---|---|---|
| L0 | http 抓取 + convertxml 解析，摘要去 HTML 截 600 字 | 0 |
| L1 | guid 去重、只取有标题的条目 | 0 |
| L2 | 画像词表重合度 55% + 新鲜度 45%，取 Top 12 | 0（端侧分词） |
| L3 | 12 条一次请求，低温，出 picks | 唯一花 token 的一步 |
| L4 | score≥0.5 且 gist/why/link 齐全才成卡 | 0 |

**三条防退化的硬约束**（写死在提示词与服务里）
1. 没有原文链接不成卡；2. why 为空不成卡（否则每条都写「与你相关」）；3. 0 条是合法答案，不凑数。

**冷启动**：模型给的 RSS 地址十有八九是编的，所以每个候选都要**实测抓一次**，
抓不到的标「打不开」并显示原因，而不是悄悄丢掉 —— 用户看到失败比看到空白更有信息量。

**版本**：1.21 / 1210000。release 编译 BUILD SUCCESSFUL，已签名装机。

### 36.19 RSS P0 真机修正（2026-12-13，1.21 内）

真机跑通之前，这一整条链路**从来没成功解析过一条**。三处硬伤，全部实测暴露：

1. **convertxml 形状假设错**：设了 `elementsKey` 之后，输出不是「内联子节点」，而是
   `{ '#type': 'element', '#name': 'item', element: [ … ] }`。原解析器全按 `node['title']`
   取值，一律拿到 undefined → 每条都被判「没有标题」。修法：`kids()` 先试内联、再扫 `element`
   数组按 `#name` 匹配；`rootOf()` 同样兼容三种位置。
2. **CDATA 没认**：Solidot 这类源标题整段在 `<![CDATA[…]]>` 里，节点是
   `{ '#type': 'cdata', '#cdata-section': '…' }`。`text()` 补齐 `#cdata-section`。
3. **纯文本节点多一层**：正文在 `{ '#type': 'text', '#text': '…' }` 叶子里，`text()` 要往下钻。

另外三处产品层修正：

- **冷启动换成内置目录**：模型给的 feed 地址 5 个候选 0 个可用（全是站点首页/死链）。
  用户提供 204 条 OPML（anyfeeder 代理），电脑上逐条验活 167 条，做成
  `resources/rawfile/feeds_catalog.json`，页面新增「② 挑现成的源」按 9 个分类 chip 选，
  点「加入」即订阅。AI 找源降级为兜底。
- **站点首页 → 真 feed 探测**：`resolveFeed()` 遇「返回网页 / 非合法 XML」时，用
  `FEED_PATHS`（/feed、/rss、/atom.xml、/index.rss…）并行试，命中即停；超时/404 不探。
  候选卡片会标「已自动定位到真 feed 地址」。
- **输入框改 `$$` 双向绑定**：`text: this.xxx` + onChange 回写会每次重绘、光标重置，
  粘长地址时字符错位（真机实测）。回执文案也改成逐层摊开：
  「抓到 N 条新内容，送去精读 M 条，AI 给分 K 条，成卡 X 条」，0 条时能看出断在哪一层。

**真机验收**（HBN-AL10，2026-12-13 12:31）
- 加源：喷嚏图卦 / Solidot / cnBeta 三个源全部抓取解析成功；
- 读一次：`送去精读 12 条，AI 给分 3 条，成卡 3 条`，卡片带结论 + 理由 + 来源 + 读原文；
- 仍缺：后台三触发点（启动 20s、退后台、workScheduler 日兜底）属 P2，未接。

### 36.20 记忆页合并 + 信息源三改（2026-12-13，1.22 / 1.23）

**1.22：AI 的记忆页**
- 用户：「前面的 4 个合并在一起，AI 看到了什么作为一个单独的项目，这个『记忆四』改一下」。
- 总开关 / 近期记忆 / 主动记忆 / 会话总结 → **一张卡四个行**，行间 `SettingsDivider()`，
  小标题只留一个「记忆」；新增 `memEntry()` / `memMasterRow()` 两个 @Builder（行样式对齐 SettingRow：
  36 图标砖 + 15 标题 + 数量胶囊 + 12 灰副标 + ›）。
- 「AI 看到了什么」不再叫「记忆四」：小标题就是它，行标题改成「它替你读到的」。
- 合并后副标题只有约 13 个字的位置（左图标右 Toggle 右箭头），真机实测 14 字就被吃掉后半句 →
  「已关闭：不自动记不用」「开着：会记住并主动用上」「从你的话里抽事实」「读你关注的源，挑出几条」。

**1.23：AI 看到了什么页**
- 新增 `SettingFoldHeader`（SettingsKit）：标题 + 数量胶囊 + 一句说明 + › 旋转 90°，
  折叠状态**由父页持有**（`openSet: string[]`），父页才能在「一个源都没有」时默认展开目录。
- 用户：「挑现成的源改成 RSS 订阅源管理，可添加、可删除、可按文件夹分类，
  这里面的每一项都做成一个单独的子页，不要在下面罗列出来」：
  - 新增 `FeedManageView`（一个组件两层，`folder === ''` 总览 / 非空是该文件夹）：
    总览 = 我的订阅（逐条移除）+ 手贴地址 + 源库（**每个文件夹一行**「N 个源 · 已加 M 个」）；
    文件夹页 = 该分类的源逐条「加入 / 移除」，地址只显示 host+path。
  - 信息源主页只留一行入口「RSS 订阅源管理 N 个 ›」（`onOpenManage` 回调换面板）。
  - 新面板 `feedSources` / `feedFolder`，返回链 feedFolder → feedSources → feeds → memory，
    `panelTitle` 里 `feedFolder` 返回 `feedFolderName`（标题就是文件夹名）。
- 用户：「它挑出来的右边加清空，每一条要可以删除」：
  - `FeedDao.discardCard()` / `clearCards()` 都是**软删**（`status='low'`），
    物理删了 guid 就丢了，下一轮抓取会把同一条当新内容重新推一遍。
  - 清空走 `AppDialog` 确认（危险操作只染文字红）；单条删除在卡片 meta 行「读原文」左边，字色 #C9C9C9。
- 记忆页那行「N 条」易过期：`@State @Watch('onPanelChanged') panel`，进 memory 面板时重取一次。

**真机验收**（HBN-AL10，2026-12-13 13:20）
- 记忆页：一张卡四行 + 「AI 看到了什么」单独一项，副标题无截断；
- 管理页：我的订阅 3 条可移除；源库 9 个文件夹（新闻 24 / 科技 21 / 知识 5 / 财经 7 / 编程 1 / 外国媒体 7 / 生活 1 / 娱乐 2 / 公众号 99）；
- 文件夹页：科技 21 个源，已加的显示「移除」、未加的「加入」；
- 清空：弹窗确认后列表清空、回到记忆页该行变「还没有」；单条删除后原第一条消失。
- 仍缺：后台三触发点（P2）、OPML 直接导入。

### 36.21 RSS 拾遗：源库可编辑 + 个人兴趣 + 文件夹管理（2026-12-13，1.24）

**这一版把「信息源」从只读清单变成了用户自己的库。**
- 源库从打包的 `rawfile/feeds_catalog.json` 搬进数据库：新表 `feed_lib(folder,title,url,sort,id)`，
  首次启动 `ensureLibrary()` 用它**铺底一次**（判据是「库为空」，不是版本号 —— 用户把源全删了不该被再铺一遍）。
  老库启动自动补建表，不动原有数据。
- 新表 `feed_interests`（用户手写的关注范围，如「AI」「财经资讯」，≤16 字/条，重名拒绝）。
  这份清单**两头吃**：本地打分命中抬到 0.9 相关度（否则「财经资讯」这种词在记忆画像里根本没有对应词，
  第一层就被剪掉）；精读提示词也塞进去，范围外除非是重大变化否则不选。
- OPML 导入：`picker.DocumentViewPicker`（.opml/.xml）→ `OpmlParser` 解析 → **一律进「未分类」**，
  按地址去重，回执「新收 X 个、Y 个已经有了」。`OpmlParser` 兼容 outline 的内联与 `element` 数组两种形状。
  注意：系统选择器的 resCode 可能是 -1（用户取消 / 上一次窗口还没退），不要当成解析失败。
- `FeedManageView` 两层扩成完整管理：
  - 总览：我的订阅（逐条移除 + 粘地址加入）/ 导入 OPML / **文件夹分类**（每文件夹一行「N 个源 · 已加 M 个」）；
  - 文件夹页：**一键加入所有源**（串行抓 + 「正在加入 3/21」进度 + 回执）、源地址长按换文件夹
    （`LongPressGesture` 420ms 弹 `MoveDialog`，行本身不挂 onClick 免得长按先跳走）、
    单个源「删除」（只动源库）、**页内改名**（不弹窗：弹窗里输入法光标不稳）、删除文件夹；
  - 删除规则（用户口径）：≥2 个源不许删（toast 提示先删/移走）；只剩 1 个源可以删，
    那 1 个**自动落到「未分类」**；「未分类」是兜底，不能改名也不能删。
- **`@Prop @Watch` 的坑**：总览与文件夹页在**同一个 `if` 分支**里，切换时组件实例不重建，
  `aboutToAppear` 不会再跑 → 标题换了、清单还是上一层（表现为「0 个源」）。
  `@Prop @Watch('onFolderChanged') folder` 里重取，才是对的。
- 文案定稿：小标题「RSS 拾遗」、行「AI 的视野」、副标题「它每天替你阅读整理资讯」；
  导入 OPML 时**不写**「选一个 .opml 文件…」那行小字（系统选择器自己会说，且只会闪一下）；
  一键加入按钮**不带数字**（「一键加入所有源」），进度只在执行时出现。
- 真机验收（14:20~14:40）：娱乐 2 源一键加入 → 加了 1 失败 1；长按书评 → 移到「生活」；
  娱乐改名「影视」→ 只剩 1 源删文件夹 → 影评落到「未分类」；生活 2 源点删除 → toast 拒绝。
- 仍缺：后台自动读三触发点（P2）；OPML 导入只验了选择器能打开，文件挑选流程未跑完（手机上没有这份文件，
  用户也不希望再下一份 —— 他给的那份早已在装机时变成内置目录）。

### 36.22 RSS 第四级补强：时间窗 / 同源配额 / 跨源同题 / 读正文（2026-12-14，1.25）

**这版只做「结论质量」四件事，后台自动读仍然不做（用户明确：先手动跑，看卡行不行）。**

1. **时间窗（硬闸）** `WINDOW_HOURS=168`：`listByStatus(status, limit, sinceTs)` 里用
   `CASE WHEN publishedAt>0 THEN publishedAt ELSE fetchedAt END >= since` 过滤；窗外的 `new`
   由 `markStaleNew(since)` 一次性收成 `low`（不收会永远躺在池子里每轮白排序）。
   没穿这道闸之前，新加的源会把几个月前的老文一起排进来 —— 当天没更新就全是旧闻。
2. **每源配额**：候选按 `PER_SOURCE_SOFT=2` 取，凑不满 `TOP_N` 再放宽到 `PER_SOURCE_HARD=3`；
   成卡阶段 `CARD_PER_SOURCE=2`（3 张卡全来自 cnBeta 等于没做策展）。
3. **跨源同题**：标题先 `normTitle()`（去标点/空格/站点后缀）再 2-gram Jaccard，
   阈值 `DEDUP_SIM=0.66`，另外「一条完整包含另一条且都 ≥6 字」也算同题。
   候选阶段并掉（`dropSameStory`），成卡阶段再跟**时间窗内已有卡片**比一遍。
   被并掉的条目**仍留在 new 池**，下一轮自己轮上 —— 不做物理删除，避免两条一起消失。
4. **读正文** `ArticleReader.read()`：`<p>` 段落 → 太少退回整页纯文本；去 script/style/nav/
   header/footer/aside/form；行级黑名单（责任编辑/扫码/分享到/纯链接）；段落要有句末标点
   （否则是导航条）；截断落在句号上。**最多 800 字**（`BODY_MAX`），摘要已 ≥420 字（`SUMMARY_ENOUGH`）
   的全文源不抓。抓到的写回 `feed_items.content` 缓存，下一轮不重复抓。
   - **302 必须跟**：联合早报把 `www.zaobao.com.sg` 302 到 `www.zaobao.com`，不跟就 0 字节。
     现在 `MAX_HOPS=3` 手动跟 Location（含相对路径补全）。
   - **UA 不要带 App 名**：中文站见到非浏览器 UA 直接 403，改成手机 Chrome UA。
   - **gbk/gb2312**：`TextDecoder.create('gbk')`，失败退 utf-8 —— 乱码正文比没有正文更糟。
5. **并发锁** `running: boolean`：连点「现在读一次」会跑两遍（抓两遍、烧两次 token、第二轮覆盖第一轮分数），
   第二下直接回「上一轮还在读」。
6. **回执要能自证**：`FeedRunResult` 增 `articles` / `longFeeds` / `merged` / `dropped`，
   界面一行打完：「抓到 X 条，送去精读 12 条（正文 a 篇、全文源 b 篇、抓不到 c 篇），
   AI 给分 x 条，同题并掉 y 条，同源过多压掉 z 条，成卡 k 条」。

**提示词（这版的重点不是筛，是说人话）**
- `gist` 禁止复述标题、禁止同义改写标题，禁止「本文介绍了」；写谁把什么改成了什么、数字是多少。
- `why` 禁止「命中 XX 兴趣」「与 XX 交叉」「与画像相关」——用户自己写的兴趣他自己知道，
  告诉他「你的兴趣被命中了」等于什么都没说（这是用户原话的诉求）。`why` ≤25 字，只写后果。
- 明确禁止投资建议与具体标的（实测第一版写出了「可关注甘肃基建、建材相关标的」，必须堵掉）。

**真机验收（18:30~18:48，24 个新闻源）**
- 首轮：12 条进精读，正文只拿到 4 篇 → 定位到 302 没跟 + UA 带 App 名；修完第二轮 6 篇正文 + 6 篇全文源、**0 抓不到**。
- 「同题并掉 8~13 条」每轮都出现，说明 20 多家新闻源确实在重复报同一件事，去重是有效的。
- 卡片来源从「全 cnBeta」变成 抽屉新热榜 / 联合早报 / 人民网 / 南方周末 混排。
- 已知残留：`gist` 经常 45 字左右（超过 40 的软限制），因为它在说清事实，暂不硬截；
  「直连正文」对 m.weibo.cn 这类 JS 站点仍然拿不到（回落摘要，已在回执里算进「抓不到」）。

### 36.23 撤销「不给投资建议」限制（2026-12-14，1.26）

用户口径：「给太多限制了不好」。删掉精读提示词里的
`- 不要给投资建议、不要点具体标的（「可关注 X 板块」「利好 Y 股」一律不写）。`
其余 `why` 约束保留（禁「命中 XX 兴趣」这类机器话、写不出后果不选）。
真机一轮：33 条新内容 → 精读 12（正文 7 / 全文源 5 / 抓不到 0）→ 给分 3 → 同题并 8 → 成卡 3；
来源 澎湃 / 抽屉 / 联合早报 三源不撞，「若考虑配置韩股…」这类表述已正常出现（说明限制确实撤掉了）。

### 36.24 失败退避 + 兴趣近义词（2026-12-14，1.26）

用户：按 9 → 7 做（8 反馈闭环等后台自动读上线、攒到数据量再说）。

**9 失败退避**（`FAIL_SLEEP_STREAK=3` / `FAIL_BACKOFF_HOURS=24` / `FAIL_BACKOFF_MAX_HOURS=72`）
- `backoffMs(failCount)`：<3 次不歇；第 3 次歇 1 天，每多失败一次翻倍，封顶 3 天。
- `isSleeping(s)` 用 **updatedAt 当「上次尝试时间」**（markSourceFail / markSourceOk 都会更新它），
  不给表加列。成功过的源永远不会被这条挡住。
- 抓取循环里跳过并计数 `skipped`，`FeedRunResult.skipped` 进回执
  「（N 个源连续失败，这轮跳过）」；全都睡时直接回「N 个源连续失败在暂停中，等恢复后会自动再试」。
- 源行第二行改走 `FeedManageView.sourceStatus()`：退避中优先写「连续失败 4 次，12-16 后再试」——
  退避是隐形的，不写出来用户只会看到「这个源一直没更新」。
- 不做「失败 N 次永久停用」：站点会恢复（证书过期、临时 502），永久停用等于要用户自己发现并重配。

**7 兴趣近义词**
- 本地打分是**字面子串匹配**：写「AI」命中不到「人工智能/大模型/AGI」，写「财经资讯」连「降息/财报」都不算命中，
  整类内容在第一层漏斗就被剪，用户还以为「AI 没挑出来」。同义词表维护不动（中文新闻词天天变），交给模型现扩。
- `feed_interests` 加 `aliases TEXT NOT NULL DEFAULT ''`（逗号分隔）。`expandAliases()` 让模型给 3~5 个
  2~6 字的新闻常见说法，过滤掉原词/超长/超短/重复，取前 5 个写库。
- **异步回填**：`addInterest` 先落库（`addInterest` 返回 id，0 = 重名）让界面秒回，再 `expandLater()` 补别名；
  `listInterests()` 里发现老条目（1.24 加的）别名为空也顺手补 —— 用户不用为此重加一遍。
- **`expandTried: Set<string>` 去重**：`listInterests()` 每次进页面都跑，不加这层的话模型失败一次、
  用户每进一次页面就再烧一次 token。进程内有效即可。
- `interestTexts()` 返回「原词 + 别名」扁平列表，本地打分与精读 prompt 同一份 —— 两边口径必须一致，
  否则本地把条目抬上来、prompt 里模型却不知道这个词算命中。

真机：清空后一轮 12 条精读（正文 3 / 全文源 9）→ 给分 3 → 同题并 8 → 成卡 3，回执照常。

### 36.25 AI 的视野文案收口 + 源库文件夹多选（2026-12-15，1.27）

用户（分几条连续发的，按最终口径）：
1. 「个人兴趣太啰嗦，『还没写。比如』这些全部删掉，一件事有三个说明」→ **只删垃圾说明，副标题必须留**（我第一版把两处副标题一起删了，用户立刻指正「我只让你删一个或者部分，你全删了」—— 已恢复）。
2. 「个人兴趣和添加之间要预留空间，添加进去直接挤进去太突兀」。
3. 「所有文件夹添加多选，右边『删除』去掉，之后可以一键加入、一键删除；原来『一键加入所有源』不要了」。
4. 「文件夹分类的『点进去挑源』删了」；「让 AI 帮你找源加一个图标」。
5. 「『一次二三十秒』突兀 → 改成『筛选后交由大模型进行提炼总结』」；「让 AI 帮你找源下的小字（候选真抓那句）弄回来」。

**做了什么**
- 文案（`FeedSettingsView`）：删内联空态「还没写。比如…」；副标题「它只按这些范围挑」与「订阅、删除、按文件夹挑源」**保留**；
  placeholder「加一个关注词，如 AI」；读一次默认 hint `'筛选后交由大模型进行提炼总结'`；
  折叠展开内恢复「它会给几个候选地址，并且逐个真抓一次 —— 打不开的会标出来，不会塞给你。」。
- 兴趣芯片区**固定预留高度**：`Flex` 改为无条件渲染 + `constraintSize({ minHeight: 40 })`（原来 `if (length>0)` 才画，
  加芯片时把输入框往下顶）。注意 `FlexAttribute` **没有** `alignItems(ItemAlign.Start)`，会编译错（10505001）。
- `SettingFoldHeader` 新增 `@Prop icon: string`（空串不画；36×36 圆角 11、#ECFDF5 底、LineIcon 19 绿），
  `让 AI 帮你找源` 传 `icon: 'search'`。
- **源库文件夹页多选**（`FeedManageView`）：
  - 状态 `selecting` / `picked: number[]`，`@Watch onFolderChanged` 与确认后都要清（picked 是上一个文件夹的行 id）。
  - 头部卡：`N 个源 · 已加 M 个` + 右侧「多选/取消」；多选模式出第二行「全选/取消全选 · 已选 N 个 · 加入 · 删除」，
    加入/删除按 `pickedUnadded() > 0` / `picked.length > 0` 置灰。旧 `SettingButton`「一键加入所有源」删除。
  - `libRow`：多选时左侧画 ✓ 圈、行 onClick 切换；非多选维持「加入/移除」，**行内「删除」去掉**；
    长按换文件夹在 selecting 时不响应（`LongPressGesture` 的 onAction 里判断，不是去掉了 gesture）。
  - 删除走 `ConfirmPayload.kind='libMany'` + `ids?: number[]`（新增可选字段，跨 AppStorage JSON 传递），
    `FeedService.deleteLibSources(ids)` → `FeedDao.deleteLibMany`（一条 `IN (...)` SQL）。
  - 加入走 `FeedService.subscribeUrls(urls, onProgress)`（原 `subscribeFolder` 删掉）：串行抓、过滤已订阅、回进度。
  - 单个删除链路整条删掉：`askDeleteLib`、`FeedService.deleteLibSource`、`FeedDao.deleteLib` 都不再存在。

**真机验收（09:45~09:55）**
- AI 的视野：副标题都在；芯片区空时留白、加「AI」后不顶输入框（截图确认）；折叠头有放大镜图标；展开小字回来了。
- 新闻文件夹：24 源 → 多选 → 点两行「已选 2 个」→ 全选 24 → 取消全选 → 只选 1 行 → 删除确认框
  「删掉选中的 2 个源？」→ 删后 23 个源、退出多选；再选 1 行「加入」→ 回执「加了 1 个，失败 0 个」，头部「已加 1 个」。
- **坑**：`&&` 串 `grep "BUILD"` 会把 "BUILD FAILED" 也匹配到，误跑了 verify_ui（把旧包又装了一遍）。
  编译失败后必须单跑 verify，或 grep `BUILD SUCCESSFUL`。

### 36.26 设置收口 + 昵称记忆保护/隐藏 + RSS 一键存便签（2026-12-17，1.30~1.33）

**1.30 · RSS 拾遗移出入口 + 删记忆页底部小字**
- 「AI 的记忆」页底部两段小字（空态「还没有记忆…」、8 条常驻画像规则说明）全删；
- 「RSS 拾遗」从 AI 的记忆页移出，在「记忆与数据」卡（AI 的记忆下方）新增入口行（icon search，副标题
  「AI 的视野 · 它每天替你阅读整理资讯」+ 条数）；`feeds` 返回链改回设置首页，两处（backNav 与 goBackPanel）。
- 编译坑：PATH 用 `D:/...` 形式时 PackageHap 报 `spawn java ENOENT`；用 `/d/...` POSIX 路径 + JAVA_HOME 才过。

**1.31 · 昵称记忆保护 + 删除后仍注入**
- 根因两条：① 保护只拦「清空全部记忆」，列表删除/编辑页/对话命令/角色设置「撤销写入记忆」都不检查；
  ② `LlmService.buildSystemPrompt` 的「当前人称」永远读 `AvatarService.cachedNames`，与记忆表无关，删了也照注入。
- 修：`MemoryService.isMyNameMemory/isAiNameMemory/isNameMemory` 统一判据；`deleteMemory(id, ignoreGuard)` 保护拦截；
  `buildContextSection` 返回 `myNameActive/aiNameActive` → ChatView → `chatStream` → 按两半分别注入人称（都没了整句不注入）。

**1.32 · 昵称记忆从主动记忆列表隐藏**
- 用户：「昵称的记忆直接改为隐藏，在主动记忆中不可见」。
- `MemoryService.listMemoryGroups` 的 `isPinnedMemory` 分支内再排除 `MemoryService.isNameMemory(m)`；
  库里照存、人称注入（1.31）与删除保护不变；「查看记忆」命令列表未改（仍按 listActive 列）。

**1.33 · RSS 结论卡一键存便签**
- `FeedService.savedCardLinks(cards)`（按便签正文含原文链接判定，只看非回收站便签）/ `saveCardNote(it, sourceTitle, dateLabel)`：
  标题 = gist，正文 = why + `标签：…` + `来源：源名 · 日期` + `原文：link`，tags 字段同时写 AI 给的标签，folder '默认'；
  已存过同一链接返回 false 不重复建；写库后必须 `Events.notifyNotesChanged()`（便签页常驻 Tab 不重建，不广播就看不到新便签）。
- `FeedSettingsView`：卡片底栏「删除」与「读原文 ›」之间加「存便签 / 已存便签」（存入后置灰，再点只 toast）；
  `load()` 时刷新 `savedLinks`；`savingLink` 防连点。`tags` 字段目前便签页不展示也不进搜索，所以标签同时拼进正文。
- 真机：保存后按钮变「已存便签」、重进页面仍保持；便签页实时出现新便签（标题 gist、正文含标签/来源/原文链接）。

### 36.27 自然语言订阅规则：个人兴趣拆「关注词 / 一句话规则」（2026-12-17，1.34）

**需求**：个人兴趣除了关键词，允许写一句话规则，如「只保留 Android 开发、独立开发相关，过滤广告和招聘」，
由大模型判断是否推送（路线图第 2 项，1.33 存便签之后做）。

**做法**
- 表结构：`feed_interests` 新增 `kind TEXT NOT NULL DEFAULT 'tag'`（CREATE 语句 + 迁移 ALTER），
  `InterestItem.kind`；老数据默认 tag。`FeedDao.addInterest(text, kind='tag')`。
- 分类（`FeedService.looksLikeRule`）：长度 >16 或含筛选动词（只保留/只要/过滤/屏蔽/排除/不要/拒绝/避开/优先…）→ `rule`，
  上限 120 字；否则 `tag`（上限 16 字）。规则**不展开近义词**（`listInterests` 回填别名时跳过 rule）。
- 本地粗筛（`interestBundle()` + `ruleTerms()`）：按标点分句，含「过滤/不要…」的句进 ban，其余进 keep；
  去掉虚词后留 ≥2 字词。`localScore`：关注词命中 0.9；规则正向词命中 0.85；ban 词命中压到 0.1
  —— 不加这层，规则里的领域词会在本地前 12 就被剪掉；ban 词则可能占掉精读名额。
- 精读提示词（`refine(items, tags, rules)`）：system 增加第 5 条硬约束「规则说只保留哪类就只选哪类，
  要过滤/排除的一律不选，哪怕和画像相关」；user 加 `<订阅规则>` 段（整句原样，不拆词，否则否定语义丢失），
  与 `<兴趣范围>` 并列。
- UI（`FeedSettingsView`）：`interests`（tag 芯片）+ `rules`（整行：绿色「规则」角标 + 正文 + ×，放输入框下方，
  添加规则只把卡片撑高、不顶输入框）。输入框 `maxLength` 16→120，placeholder「加关注词；也能写一句话规则」。
  `reloadInterests()` 按 kind 分流，load / 添加 / 删除都走它。

**真机验证（17:37~17:42）**
- 旧库升级：cover 安装后 `kind` 列迁移成功，原有 0 条兴趣 → 添加规则行显示正常，× 可删。
- 添加规则「只保留 Android 开发、独立开发相关，过滤广告和招聘」→ 整行「规则」展示、输入框清空；
  再加短词「AI」→ 上方芯片 + 下方规则并存，互不干扰。
- 规则在场时跑「现在读一次」：抓到 9 条（正文 3、全文 6）→ 成卡 0；此前无规则时同类综合科技源产出 4 张卡，
  说明规则约束生效（单次观测，非对照）。

### 36.28 结论卡「听」+ 便签 Markdown 导出/导入（2026-12-17，1.35~1.37）

**1.35 · 筛后内容转语音（最简版）**
- `FeedSettingsView` 结论区标题行加「听 / 停止」（`toggleRead()`）：把当前展示的卡
  （`cards.slice(0, cardLimit)`）按顺序拼成 `gist。why。…` 一次交给 `TtsService.speak()`，
  长文本/分段/云端降级全由 TtsService 负责；再点一次 `tts.stop()`。
- `aboutToAppear` 里挂 `tts.onState`（空串 → `speaking=false`）与 `tts.onNotice`（toast），
  `aboutToDisappear` 调 `tts.stop()`。不缓存 TTS 实例到全局，页面销毁即停。

**1.36 · 便签导出为 Markdown**
- `LocalBackupService.exportNotesMarkdown()`：取全部正常便签（不含回收站），拼成单个 `.md`：
  `# MemoAI 便签导出` + 每条 `## 标题` + 引用块元信息（文件夹/更新/标签 `#tag`）+ 正文，
  用 `picker.DocumentSaveOptions`（文件名 `MemoAI-notes-YYYYMMDD-HHmmss.md`）让用户选目录保存。
- 入口在 `BackupView`：新增「导出 / 导入」分组，第一行「便签导出为 Markdown」。

**1.37 · 导入 Markdown 便签**
- `LocalBackupService.importNotesMarkdown()`：`select` 最多 20 个 `.md`；聚合格式（含 `# MemoAI 便签导出`）
  按 `## ` 拆多条并带回文件夹；普通 Markdown / Obsidian 文件取第一个 `# 标题`（否则文件名）为标题，
  跳过 YAML frontmatter。
- **坑**：聚合解析里元信息引用块只在「正文开始前」跳过，且要先跳过它前面的空行 ——
  第一版用 `body.length === 0` 判断，空行先被 push 进 body，导致 `>` 标签行进了正文，
  内容跟原便签对不上，去重失效，导入自己导出的文件反而复制了一份。改成 `started` 标志并去掉尾部空行/`---`。
- 去重键 = `title.trim() + '\u0001' + content.trim()`；导入完成若新增 >0 调 `Events.notifyNotesChanged()`。
- 真机：导出文件写入「我的手机」根目录，格式正确；重复导入同一导出的文件 → toast「这些内容已经在便签里了，没有新增」、便签数不变。

### 36.29 文案收口（2026-12-17，1.38）

- `FeedSettingsView`：兴趣副标题「只挑你感兴趣的内容」；输入框 placeholder「输入关键词，或直接写一句话要求」；
  行标题「我的订阅源」（无障碍同步；`SettingsView.panelTitle` 的 feedSources 也改）；「让 AI 帮你找源」badge「推荐」、
  副标题「说说你关心什么，AI 帮你推荐合适的源」；结论区标题「AI 精选」（清空弹窗「清空 AI 精选」）；
  按钮「立即获取并总结」（busy 时「正在读…」），hint 与空态引用同步。

### 36.30 文案再收口（2026-12-18，1.39）

- `SettingsView` RSS 拾遗副标题 →「AI 的视野 · 每天帮你提炼要点」。
- `FeedSettingsView`：空兴趣/规则时在原预留 40vp 芯片行显示「先添加兴趣/订阅源，效果更好」（加词即换芯片、不顶输入框）；
  「我的订阅源」徽标「暂无」（原「还没有」）、副标题「管理订阅源，支持分类筛选」；
  折叠头「让 AI 帮你找订阅源」/「说说兴趣，AI 为你推荐」；默认 hint「按兴趣筛选后，由 AI 提炼核心要点」；
  删除结论空态整句（`else if (this.loaded)` 分支一并删）。
