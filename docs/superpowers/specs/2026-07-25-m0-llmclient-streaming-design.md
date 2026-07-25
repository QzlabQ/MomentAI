# M0 LLMClient 抽象与流式输出设计

## 背景

根据 [docs/03-Roadmap.md](../../03-Roadmap.md)，M0 的目标是完成两件事：

1. 抽象 `LLMClient` 接口，让端侧大模型调用具备可替换性。
2. 为现有 AI 能力与 `DeepSeekChat` 补齐真正的流式输出链路。

当前实现存在几个直接问题：

- `AIService.ets` 内部多处直接使用 `http.createHttp()`，提示词编排、网络请求、响应解析耦合在同一个类里。
- `summarizeText` / `polishText` / `expandText` 虽然暴露了 `onChunk`，但实际上只在整段响应结束后回调一次，不是流式。
- `DeepSeekChat.ets` 完全绕过 `AIService`，自己拼接请求和解析响应，重复了网络层逻辑。
- 模型、端点、API Key 的获取逻辑分散在 `AIService` 与页面层，不利于后续切换到 BFF。

M0 的设计重点是打地基，而不是提前进入 M2 的正式助手能力。因此本次设计只覆盖统一调用链路、配置收敛与流式输出，不覆盖会话历史、RAG、主界面入口迁移等后续工作。

## 目标

- 为所有当前 AI 能力提供统一的 `LLMClient` 抽象。
- 将 `AIService` 改造成面向业务场景的 prompt 编排层。
- 将 `DeepSeekChat` 改造成消费统一 `LLMClient` 的页面，不再自建网络逻辑。
- 支持普通响应与流式响应两种调用方式，并优先使用流式。
- 将模型、端点、API Key 获取逻辑集中到单一配置入口。
- 提供可落地的单元测试覆盖，至少覆盖 client/解析器与 `AIService` 的核心行为。

## 非目标

- 不引入会话持久化、会话列表、上下文压缩。
- 不引入 RAG、embedding、`relationalStore`。
- 不将 `DeepSeekChat` 升级成正式 AI 助手页的完整交互。
- 不引入 Python BFF，只为未来切换预留接口。

## 设计结论

采用“中等重构”的 M0 方案：

- 新增 `LLMClient` 抽象与 `DeepSeekLLMClient` 实现。
- 新增轻量工厂或配置入口，统一管理 `apiKey`、`model`、`endpoint`。
- `AIService` 保留为业务编排层，负责 prompt 构造与结果后处理。
- `DeepSeekChat` 改为直接复用 `LLMClient.streamChat(...)`。
- 流式策略采用“优先流式，失败时允许降级到完整响应”的兼容实现，确保 M0 阶段先把链路跑通。

这是当前阶段性价比最高的方案：它足以完成 Roadmap 中 M0 的交付，同时避免过早进入 M2 的助手域建模。

## 架构调整

### 新的分层

```text
UI 层
├─ NoteEditView
└─ DeepSeekChat

业务编排层
└─ AIService

LLM 抽象层
├─ LLMClient
├─ DeepSeekLLMClient
└─ LLMFactory / AIConfigService

传输与解析层
└─ DeepSeekStreamParser（或同级工具）
```

### 分层职责

#### `AIService`

- 负责总结、润色、扩写、标签建议、待办生成等业务语义接口。
- 负责 system prompt、user prompt 的拼装。
- 负责把大模型原始文本整理成标签数组、待办数组或纯文本片段。
- 不再直接调用 `http.createHttp()`。

#### `LLMClient`

- 负责统一定义聊天与流式聊天能力。
- 不感知笔记、标签、待办等业务概念。
- 作为未来切到 BFF 的稳定接口。

#### `DeepSeekLLMClient`

- 负责 DeepSeek 请求体构造。
- 负责普通响应解析与流式响应解析。
- 负责把传输层失败统一转换成上层可处理的异常。

#### `DeepSeekChat`

- 负责页面输入、loading、错误展示与结果拼接。
- 不再直接构造 HTTP 请求。
- 直接消费 `streamChat(...)` 的事件回调。

## 接口设计

### `LLMClient`

建议定义如下接口：

```typescript
export interface LLMMessage {
  role: string
  content: string
}

export interface LLMChatOptions {
  temperature?: number
  model?: string
  endpoint?: string
}

export interface LLMStreamListener {
  onStart?: () => void
  onToken?: (token: string) => void
  onComplete?: (fullText: string) => void
  onError?: (error: Error) => void
}

export interface LLMClient {
  chat(messages: LLMMessage[], options?: LLMChatOptions): Promise<string>
  streamChat(messages: LLMMessage[], listener: LLMStreamListener, options?: LLMChatOptions): Promise<void>
}
```

设计原则：

- `chat(...)` 用于标签建议、待办生成等一次取整段结果的场景。
- `streamChat(...)` 用于总结、润色、扩写与聊天页等需要渐进展示的场景。
- 流式监听器拆成 `onStart / onToken / onComplete / onError`，避免 UI 或 `AIService` 再自行推断生命周期。

### 配置与工厂

建议新增：

- `entry/src/main/ets/services/llm/LLMFactory.ets`
- 或 `entry/src/main/ets/services/llm/AIConfigService.ets`

职责：

- 统一读取 `ApiKeyService` 中的 API Key。
- 统一提供默认 `model = deepseek-v4-flash`。
- 统一提供默认 `endpoint = https://api.deepseek.com/chat/completions`。
- 当前固定返回 `DeepSeekLLMClient`，未来切换 BFF 时只替换工厂逻辑。

## 数据流设计

### 笔记分析链路

以 `summarizeText` 为例：

```text
NoteEditView.startAnalysis()
  -> AIService.summarizeText(text, onChunk)
  -> AIService 构造 messages
  -> LLMFactory.getClient()
  -> DeepSeekLLMClient.streamChat(messages, listener)
  -> listener.onToken(token)
  -> AIService 将 token 透传给 onChunk
  -> NoteEditView 逐段拼接 analysisResult
```

`polishText` 与 `expandText` 复用同一流式链路。

`generateAutoTags` 与 `generateTodos` 使用：

```text
AIService -> client.chat(...) -> 返回完整文本 -> AIService 后处理为数组
```

这样业务后处理仍然留在 `AIService`，而不是散落到页面或 transport 层。

### `DeepSeekChat` 链路

```text
用户输入
  -> DeepSeekChat 组装 messages
  -> LLMFactory.getClient().streamChat(...)
  -> onStart: 清空旧结果，打开 loading
  -> onToken: 逐段拼接 responseText
  -> onComplete: 关闭 loading
  -> onError: 展示错误，关闭 loading
```

这会让 `DeepSeekChat` 与未来正式助手页共用同一底层调用方式，避免 M2 再次推倒重来。

## 流式策略

M0 的流式实现采用兼容优先策略：

1. 优先尝试 DeepSeek 流式响应。
2. 若 ArkTS 当前环境对流式读取或 SSE 解析存在兼容性问题，则允许在 client 内部降级为完整响应。
3. 即使发生降级，对上层仍保持 `streamChat(...)` 事件接口不变：
   - `onStart` 仍然触发
   - `onToken` 可在降级场景下只触发一次，携带完整文本
   - `onComplete` 仍然返回完整结果

这样 M0 先把“统一接口”和“可渐进展示能力”打通，同时把流式兼容风险收敛在 client 内部，不污染页面和业务 service。

## 错误处理

错误分两层处理：

### 传输层错误

- API Key 缺失
- 网络请求失败
- HTTP 状态码非 200
- 响应体为空
- JSON 解析失败
- 流式 chunk 解析失败

这些错误由 `DeepSeekLLMClient` 统一抛出为 `Error`，并尽量使用稳定、可展示的错误文案。

### 业务层错误

- 标签结果为空
- 待办结果为空
- 页面中用户中断生成

这些错误由 `AIService` 或页面层处理，决定是提示用户、展示空态，还是静默结束。

目标是让 UI 层拿到稳定错误，而不是直接展示底层异常对象或原始网络错误结构。

## 文件调整建议

### 新增文件

- `entry/src/main/ets/services/llm/LLMClient.ets`
- `entry/src/main/ets/services/llm/DeepSeekLLMClient.ets`
- `entry/src/main/ets/services/llm/LLMFactory.ets`
- `entry/src/main/ets/services/llm/DeepSeekStreamParser.ets`
- `entry/src/test/llm/DeepSeekLLMClient.test.ets`
- `entry/src/test/services/AIService.test.ets`

### 修改文件

- `entry/src/main/ets/services/AIService.ets`
- `entry/src/main/ets/pages/DeepSeekChat.ets`
- `entry/src/test/List.test.ets`

如测试目录结构需要与仓库现有风格保持更简单的一层，也可以将测试文件平铺在 `entry/src/test/` 下，但职责拆分保持一致。

## 测试策略

M0 至少覆盖以下行为：

### `DeepSeekLLMClient` / 解析器单测

- 能解析普通完整响应。
- 能把多个流式片段按顺序拼接为完整文本。
- 流式片段异常时能抛出可识别错误。
- API Key 缺失时能快速失败。

### `AIService` 单测

- `summarizeText` / `polishText` / `expandText` 能把流式 token 增量透传给回调。
- `generateAutoTags` 能将逗号分隔文本解析为标签数组。
- `generateTodos` 能将换行分隔文本解析为待办数组。

### 页面回归检查

- `DeepSeekChat` 在一次新请求开始前会清空旧结果。
- `DeepSeekChat` 在流式过程中会持续拼接 `responseText`。
- `DeepSeekChat` 在完成或失败后会关闭 `isLoading`。
- `NoteEditView` 继续能消费 `onChunk`，但现在是渐进式更新，而不是只在最后更新一次。

考虑到当前仓库已有 `@ohos/hypium` 基础，M0 的“`LLMClient` 可单元测试”应作为硬性交付，而不是只停留在设计层。

## 实施边界

本次实现只完成 Roadmap 中 M0 的内容：

- 统一 `LLMClient`
- 现有 AI 能力流式化
- `DeepSeekChat` 接入统一流式链路

明确不做：

- 多轮消息管理
- Markdown 渲染聊天消息
- 会话持久化
- 助手首页入口调整
- 端侧 RAG

这样可以确保 M0 在一个聚焦范围内落地，并为 M1/M2 保持清晰的增量空间。

## 验收标准

满足以下条件即可视为 M0 完成：

1. `AIService` 中不再直接使用 `http.createHttp()`。
2. `DeepSeekChat` 不再自行构造 DeepSeek HTTP 请求。
3. `summarizeText` / `polishText` / `expandText` 的输出能逐段更新 UI。
4. `generateAutoTags` / `generateTodos` 通过 `LLMClient.chat(...)` 获取结果。
5. `apiKey`、`model`、`endpoint` 的默认配置收敛到单一入口。
6. `DeepSeekLLMClient` 与 `AIService` 至少具备基础单元测试覆盖。

## 风险与缓解

### ArkTS 流式兼容性

风险：端侧对流式响应或 SSE 分块读取支持不稳定。

缓解：client 内部保留完整响应降级路径，对上仍暴露一致的 `streamChat(...)` 接口。

### 现有页面状态管理较轻

风险：页面在流式过程中容易出现 loading 与文本状态错位。

缓解：统一使用 `onStart / onToken / onComplete / onError` 事件，减少页面自行推断状态。

### M0 范围被 M2 需求牵引变重

风险：实现过程中顺手加入消息历史、上下文注入等能力，导致交付失焦。

缓解：坚持本 spec 的非目标边界，M0 只做底层抽象与流式链路。
