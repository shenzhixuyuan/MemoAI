# 第三方代码与许可

## DSH QQ Bridge 本地记忆模块（MIT）

- **来源仓库**：https://github.com/Akillll-DuoHe/voice-grafting
- **文件**：`packages/qq-bridge/plugin/lib/local-memory.mjs`
  （仓库中 `shared/local-memory.mjs` 与 `packages/voice/plugin/src/local-memory.mjs` 为同内容副本，均 10113 字节）
- **组件许可**：MIT，Copyright (c) 2026 dsh-qq-onebot-bridge contributors
- **仓库根许可**：MIT，Copyright (c) 2026 DSH Local Voice contributors

### 移植到本项目的部分（Node.js → ArkTS 改写）

| 本项目文件 | 对应上游实现 | 移植程度 |
|---|---|---|
| `service/MemoryPolicy.ets` | `memoryDefaults` | 九项预算默认值逐字照搬：12000 / 3000 / 2200 / 600 / 700 / 24 / 90 / 8 / 4 |
| `service/MemoryPolicy.ets` | `estimateTokens` | 算法照搬（UTF-8 字节数 / 2）；实现改为手写 UTF-8 字节计数，避免废弃 API |
| `service/MemoryPolicy.ets` | `trimTokens` | 逐行照搬：超预算就截到前 90%，循环直到达标 |
| `service/MemoryPolicy.ets` | `search()` 的噪声词正则 | 正则逐字照搬（你还记得 / 查一下 / 之前 / 昨天 / 什么 / 吗 / 呢 …） |
| `service/MemoryPolicy.ets` | `search()` 的中文 2-gram 分词 | 逻辑照搬：整词 + 长度 2 滑窗，`slice(0, 24)`；正则改为 `\u4e00-\u9fa5` |
| `service/MemoryPolicy.ets` | `search()` 的预算裁剪 | 逐行照搬：`left < 30`、`Math.min(250, left - 20)`、`estimate + 20`、上限 8 条 |
| `service/ExtractiveSummary.ets` | `summarize()` | 逐行照搬：只取用户原话、`slice(-12)`、`left - 35`、`Math.min(100, …)`、`unshift`；`kind: 'extractive-user-topic-summary'` 原样保留 |
| `service/MemoryService.ets` | `command()` 的记忆列表正则 | 正则逐字照搬：`你(都)记住了什么 / 查看记忆 / 记忆列表 / /memory`；「记住…」正则在此基础上扩展 |

### 未移植 / 已改写

- 上游基于 `node:sqlite` 的 events / facts / epochs / summaries / rotations 表与会话轮换（`bind` / `due` / `observeUsage` / `prepareRotation`）未移植，本项目使用自己的 `data/MemoryDb.ets`。
- 上游 `norm()` 的 NFKC 归一化去掉（只保留小写化）。
- 上游 `context()` 里的 prompt 注入防御 instruction 未逐字照搬，本项目在 `LlmService.buildSystemPrompt()` 中另行实现。

---

MIT License

Copyright (c) 2026 dsh-qq-onebot-bridge contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

---

## Cube Chat 流式行缓冲（MIT）

- **来源仓库**：https://github.com/LongLiveY96/chatcube
- **文件**：`entry/src/main/ets/services/...` 中的流式行累积实现（StreamLineAccumulator）
- **许可**：MIT，Copyright (c) 2026 longlivey
- **移植范围**：`service/SseLineBuffer.ets` 的「跨 chunk 累积字节、遇 `\n` 才吐完整行、结束时 flush 残留」思路，按本项目需要做了简化重写。

MIT License

Copyright (c) 2026 longlivey

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
