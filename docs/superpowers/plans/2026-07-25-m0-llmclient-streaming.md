# M0 LLMClient Streaming Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the M0 foundation by routing all current AI calls through a shared `LLMClient`, making `AIService` stream-aware, and moving `DeepSeekChat` onto the same streaming pipeline.

**Architecture:** Keep business prompts in `AIService`, move DeepSeek transport and parsing into `services/llm/`, and add one small chat flow helper so page state transitions are testable without building a full M2 assistant model. The existing `NoteEditView` API surface stays stable, so current note analysis UI keeps working while `DeepSeekChat` starts consuming streamed tokens.

**Tech Stack:** ArkTS, ArkUI, `@kit.NetworkKit`, `@ohos/hypium`, HarmonyOS `hvigorw` CLI / DevEco Studio local tests

---

## File Map

### Create

- `entry/src/main/ets/services/llm/LLMClient.ets`
- `entry/src/main/ets/services/llm/DeepSeekStreamParser.ets`
- `entry/src/main/ets/services/llm/DeepSeekLLMClient.ets`
- `entry/src/main/ets/services/llm/LLMFactory.ets`
- `entry/src/main/ets/pages/chat/DeepSeekChatFlow.ets`
- `entry/src/test/llm/DeepSeekStreamParser.test.ets`
- `entry/src/test/llm/DeepSeekLLMClient.test.ets`
- `entry/src/test/services/AIService.test.ets`
- `entry/src/test/pages/DeepSeekChatFlow.test.ets`

### Modify

- `entry/src/main/ets/services/AIService.ets`
- `entry/src/main/ets/pages/DeepSeekChat.ets`
- `entry/src/test/List.test.ets`

### Verification Targets

- `entry/src/main/ets/components/NoteEditView.ets`
- `entry/src/main/ets/pages/DeveloperFeatures.ets`

### Environment Note

Use the DevEco Studio terminal or a shell where HarmonyOS Command Line Tools are on `PATH`. Huawei’s current official CLI flow uses `hvigorw` from Command Line Tools and supports command-line builds and local tests. If `hvigorw` is unavailable in a plain system shell, run the same commands inside DevEco Studio’s built-in terminal.

## Task 1: Add LLM Contracts, Parser, and DeepSeek Client

**Files:**
- Create: `entry/src/main/ets/services/llm/LLMClient.ets`
- Create: `entry/src/main/ets/services/llm/DeepSeekStreamParser.ets`
- Create: `entry/src/main/ets/services/llm/DeepSeekLLMClient.ets`
- Create: `entry/src/main/ets/services/llm/LLMFactory.ets`
- Create: `entry/src/test/llm/DeepSeekStreamParser.test.ets`
- Create: `entry/src/test/llm/DeepSeekLLMClient.test.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing parser and client tests**

```typescript
// entry/src/test/llm/DeepSeekStreamParser.test.ets
import { describe, it, expect } from '@ohos/hypium'
import { DeepSeekStreamParser } from '../../main/ets/services/llm/DeepSeekStreamParser'

export default function deepSeekStreamParserTest() {
  describe('DeepSeekStreamParser', () => {
    it('collects streamed delta content in order', 0, () => {
      const parser = new DeepSeekStreamParser()

      const firstTokens = parser.pushChunk('data: {"choices":[{"delta":{"content":"你"}}]}\n\n')
      const secondTokens = parser.pushChunk('data: {"choices":[{"delta":{"content":"好"}}]}\n\ndata: [DONE]\n\n')

      expect(firstTokens.length).assertEqual(1)
      expect(firstTokens[0]).assertEqual('你')
      expect(secondTokens.length).assertEqual(1)
      expect(secondTokens[0]).assertEqual('好')
      expect(parser.getFullText()).assertEqual('你好')
    })

    it('ignores empty deltas and stops on done marker', 0, () => {
      const parser = new DeepSeekStreamParser()

      const tokens = parser.pushChunk('data: {"choices":[{"delta":{}}]}\n\ndata: [DONE]\n\n')

      expect(tokens.length).assertEqual(0)
      expect(parser.isDone()).assertTrue()
      expect(parser.getFullText()).assertEqual('')
    })
  })
}
```

```typescript
// entry/src/test/llm/DeepSeekLLMClient.test.ets
import { describe, it, expect } from '@ohos/hypium'
import {
  DeepSeekLLMClient,
  DeepSeekLLMClientDeps
} from '../../main/ets/services/llm/DeepSeekLLMClient'
import type { LLMMessage } from '../../main/ets/services/llm/LLMClient'

function createClient(overrides?: Partial<DeepSeekLLMClientDeps>): DeepSeekLLMClient {
  const deps: DeepSeekLLMClientDeps = {
    endpoint: 'https://unit.test/chat/completions',
    model: 'deepseek-v4-flash',
    getApiKey: () => 'unit-test-key',
    sendJsonRequest: async () => '{"choices":[{"message":{"content":"标签A, 标签B"}}]}',
    sendStreamRequest: async (_url, _payload, onChunk) => {
      onChunk('data: {"choices":[{"delta":{"content":"逐"}}]}\n\n')
      onChunk('data: {"choices":[{"delta":{"content":"段"}}]}\n\n')
      onChunk('data: {"choices":[{"delta":{"content":"输"}}]}\n\n')
      onChunk('data: {"choices":[{"delta":{"content":"出"}}]}\n\n')
      onChunk('data: [DONE]\n\n')
    }
  }

  return new DeepSeekLLMClient({
    ...deps,
    ...overrides
  })
}

export default function deepSeekLLMClientTest() {
  describe('DeepSeekLLMClient', () => {
    it('returns full text for chat requests', 0, async () => {
      const client = createClient()
      const messages: LLMMessage[] = [{ role: 'user', content: '给我两个标签' }]

      const result = await client.chat(messages)

      expect(result).assertEqual('标签A, 标签B')
    })

    it('streams tokens and completes with merged text', 0, async () => {
      const client = createClient()
      const messages: LLMMessage[] = [{ role: 'user', content: '请流式输出' }]
      let collected = ''
      let completed = ''

      await client.streamChat(messages, {
        onToken: (token: string) => {
          collected += token
        },
        onComplete: (fullText: string) => {
          completed = fullText
        }
      })

      expect(collected).assertEqual('逐段输出')
      expect(completed).assertEqual('逐段输出')
    })

    it('fails fast when api key is missing', 0, async () => {
      const client = createClient({ getApiKey: () => '' })
      let message = ''

      try {
        await client.chat([{ role: 'user', content: 'hello' }])
      } catch (error) {
        message = (error as Error).message
      }

      expect(message).assertEqual('请先配置API_KEY')
    })
  })
}
```

```typescript
// entry/src/test/List.test.ets
import localUnitTest from './LocalUnit.test'
import deepSeekStreamParserTest from './llm/DeepSeekStreamParser.test'
import deepSeekLLMClientTest from './llm/DeepSeekLLMClient.test'

export default function testsuite() {
  localUnitTest()
  deepSeekStreamParserTest()
  deepSeekLLMClientTest()
}
```

- [ ] **Step 2: Run the local test suite and verify it fails for the new files**

Run:

```bash
hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected:

- FAIL because `DeepSeekStreamParser` and `DeepSeekLLMClient` do not exist yet.
- The failure should mention unresolved imports or missing exported symbols, not unrelated build errors.

- [ ] **Step 3: Write the minimal LLM contracts, parser, client, and factory**

```typescript
// entry/src/main/ets/services/llm/LLMClient.ets
export type LLMRole = 'system' | 'user' | 'assistant'

export interface LLMMessage {
  role: LLMRole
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

```typescript
// entry/src/main/ets/services/llm/DeepSeekStreamParser.ets
export class DeepSeekStreamParser {
  private fullText: string = ''
  private done: boolean = false

  pushChunk(rawChunk: string): string[] {
    const tokens: string[] = []
    const lines = rawChunk.split('\n')

    for (const rawLine of lines) {
      const line = rawLine.trim()
      if (!line.startsWith('data:')) {
        continue
      }

      const payload = line.substring(5).trim()
      if (payload === '[DONE]') {
        this.done = true
        continue
      }

      if (!payload) {
        continue
      }

      const parsed = JSON.parse(payload) as Record<string, Object>
      const choices = parsed.choices as Record<string, Object>[] | undefined
      if (!choices || choices.length === 0) {
        continue
      }

      const delta = choices[0].delta as Record<string, Object> | undefined
      const content = (delta?.content as string | undefined) ?? ''
      if (!content) {
        continue
      }

      this.fullText += content
      tokens.push(content)
    }

    return tokens
  }

  getFullText(): string {
    return this.fullText
  }

  isDone(): boolean {
    return this.done
  }
}
```

```typescript
// entry/src/main/ets/services/llm/DeepSeekLLMClient.ets
import { util } from '@kit.ArkTS'
import { http } from '@kit.NetworkKit'
import { ApiKeyService } from '../ApiKeyService'
import { DeepSeekRequest } from '../../models/DeepSeek'
import type { LLMClient, LLMMessage, LLMChatOptions, LLMStreamListener } from './LLMClient'
import { DeepSeekStreamParser } from './DeepSeekStreamParser'

export interface DeepSeekLLMClientDeps {
  endpoint: string
  model: string
  getApiKey: () => string
  sendJsonRequest: (url: string, payload: string, headers: Record<string, string>) => Promise<string>
  sendStreamRequest: (url: string, payload: string, onChunk: (chunk: string) => void, headers: Record<string, string>) => Promise<void>
}

function createDefaultDeps(): DeepSeekLLMClientDeps {
  return {
    endpoint: 'https://api.deepseek.com/chat/completions',
    model: 'deepseek-v4-flash',
    getApiKey: () => ApiKeyService.getInstance().getApiKey(),
    sendJsonRequest: async (url: string, payload: string, headers: Record<string, string>) => {
      const client = http.createHttp()
      try {
        const response = await client.request(url, {
          method: http.RequestMethod.POST,
          header: headers,
          extraData: payload,
          expectDataType: http.HttpDataType.STRING,
          readTimeout: 120000,
          connectTimeout: 60000
        })
        if (response.responseCode !== 200) {
          throw new Error(`请求失败，状态码: ${response.responseCode}`)
        }
        return response.result as string
      } finally {
        client.destroy()
      }
    },
    sendStreamRequest: async (url: string, payload: string, onChunk: (chunk: string) => void, headers: Record<string, string>) => {
      const client = http.createHttp()
      const decoder = util.TextDecoder.create('utf-8')
      try {
        client.on('dataReceive', (chunk: ArrayBuffer) => {
          const text = decoder.decodeToString(new Uint8Array(chunk))
          onChunk(text)
        })
        client.on('dataEnd', () => {
        })

        const responseCode = await client.requestInStream(url, {
          method: http.RequestMethod.POST,
          header: headers,
          extraData: payload,
          readTimeout: 120000,
          connectTimeout: 60000
        })
        if (responseCode !== 200) {
          throw new Error(`请求失败，状态码: ${responseCode}`)
        }
      } finally {
        client.off('dataReceive')
        client.off('dataEnd')
        client.destroy()
      }
    }
  }
}

export class DeepSeekLLMClient implements LLMClient {
  constructor(private readonly deps: DeepSeekLLMClientDeps = createDefaultDeps()) {}

  async chat(messages: LLMMessage[], options?: LLMChatOptions): Promise<string> {
    const apiKey = this.requireApiKey()
    const payload = this.buildPayload(messages, false, options)
    const result = await this.deps.sendJsonRequest(this.resolveEndpoint(options), payload, this.buildHeaders(apiKey))
    return this.extractText(result)
  }

  async streamChat(messages: LLMMessage[], listener: LLMStreamListener, options?: LLMChatOptions): Promise<void> {
    const apiKey = this.requireApiKey()
    const payload = this.buildPayload(messages, true, options)
    const parser = new DeepSeekStreamParser()
    listener.onStart?.()

    try {
      await this.deps.sendStreamRequest(this.resolveEndpoint(options), payload, (chunk: string) => {
        const tokens = parser.pushChunk(chunk)
        for (const token of tokens) {
          listener.onToken?.(token)
        }
      }, this.buildHeaders(apiKey))
      listener.onComplete?.(parser.getFullText())
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error))
      listener.onError?.(err)
      throw err
    }
  }

  private requireApiKey(): string {
    const apiKey = this.deps.getApiKey().trim()
    if (!apiKey) {
      throw new Error('请先配置API_KEY')
    }
    return apiKey
  }

  private resolveEndpoint(options?: LLMChatOptions): string {
    return options?.endpoint?.trim() ?? this.deps.endpoint
  }

  private resolveModel(options?: LLMChatOptions): string {
    return options?.model?.trim() ?? this.deps.model
  }

  private buildPayload(messages: LLMMessage[], stream: boolean, options?: LLMChatOptions): string {
    const request = new DeepSeekRequest(
      this.resolveModel(options),
      messages.map((message: LLMMessage) => ({ role: message.role, content: message.content })),
      options?.temperature ?? 0.7,
      stream
    )
    return JSON.stringify(request)
  }

  private buildHeaders(apiKey: string): Record<string, string> {
    return {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${apiKey}`
    }
  }

  private extractText(raw: string): string {
    const parsed = JSON.parse(raw) as Record<string, Object>
    const choices = parsed.choices as Record<string, Object>[] | undefined
    const message = choices?.[0]?.message as Record<string, Object> | undefined
    return (message?.content as string | undefined) ?? ''
  }
}
```

```typescript
// entry/src/main/ets/services/llm/LLMFactory.ets
import type { LLMClient } from './LLMClient'
import { DeepSeekLLMClient } from './DeepSeekLLMClient'

export class LLMFactory {
  private static client: LLMClient | null = null

  static getClient(): LLMClient {
    if (!LLMFactory.client) {
      LLMFactory.client = new DeepSeekLLMClient()
    }
    return LLMFactory.client
  }

  static setClientForTesting(client: LLMClient | null): void {
    LLMFactory.client = client
  }
}
```

- [ ] **Step 4: Re-run the local test suite and verify the parser/client tests pass**

Run:

```bash
hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected:

- PASS for `DeepSeekStreamParser` and `DeepSeekLLMClient` tests.
- Existing `localUnitTest` still passes.

- [ ] **Step 5: Commit the LLM foundation**

```bash
git add entry/src/main/ets/services/llm entry/src/test/llm entry/src/test/List.test.ets
git commit -m "feat: add llm client foundation"
```

## Task 2: Refactor AIService onto LLMClient

**Files:**
- Modify: `entry/src/main/ets/services/AIService.ets`
- Create: `entry/src/test/services/AIService.test.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing AIService tests**

```typescript
// entry/src/test/services/AIService.test.ets
import { describe, it, expect } from '@ohos/hypium'
import { AIService } from '../../main/ets/services/AIService'
import type { LLMClient, LLMMessage, LLMChatOptions, LLMStreamListener } from '../../main/ets/services/llm/LLMClient'

class FakeLLMClient implements LLMClient {
  constructor(
    private readonly chatResult: string,
    private readonly streamTokens: string[]
  ) {}

  async chat(_messages: LLMMessage[], _options?: LLMChatOptions): Promise<string> {
    return this.chatResult
  }

  async streamChat(_messages: LLMMessage[], listener: LLMStreamListener, _options?: LLMChatOptions): Promise<void> {
    listener.onStart?.()
    for (const token of this.streamTokens) {
      listener.onToken?.(token)
    }
    listener.onComplete?.(this.streamTokens.join(''))
  }
}

export default function aiServiceTest() {
  describe('AIService', () => {
    it('passes streamed summary tokens to onChunk in order', 0, async () => {
      const service = AIService.createForTest(new FakeLLMClient('', ['逐', '段', '总', '结']))
      let collected = ''

      await service.summarizeText('原文', (chunk: string) => {
        collected += chunk
      })

      expect(collected).assertEqual('逐段总结')
    })

    it('splits comma separated tags', 0, async () => {
      const service = AIService.createForTest(new FakeLLMClient('工作, 学习, 重要', []))

      const result = await service.generateAutoTags('标题', '内容', [], [])

      expect(result.length).assertEqual(3)
      expect(result[0]).assertEqual('工作')
      expect(result[2]).assertEqual('重要')
    })

    it('splits line separated todos', 0, async () => {
      const service = AIService.createForTest(new FakeLLMClient('整理资料\n提交周报\n同步进度', []))

      const result = await service.generateTodos('帮我拆分待办')

      expect(result.length).assertEqual(3)
      expect(result[1]).assertEqual('提交周报')
    })
  })
}
```

```typescript
// entry/src/test/List.test.ets
import localUnitTest from './LocalUnit.test'
import deepSeekStreamParserTest from './llm/DeepSeekStreamParser.test'
import deepSeekLLMClientTest from './llm/DeepSeekLLMClient.test'
import aiServiceTest from './services/AIService.test'

export default function testsuite() {
  localUnitTest()
  deepSeekStreamParserTest()
  deepSeekLLMClientTest()
  aiServiceTest()
}
```

- [ ] **Step 2: Run the local test suite and verify AIService tests fail**

Run:

```bash
hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected:

- FAIL because `AIService.createForTest(...)` does not exist yet.
- The tag/todo tests should also fail until `AIService` stops using direct HTTP calls.

- [ ] **Step 3: Replace direct HTTP logic in AIService with LLMClient usage**

```typescript
// entry/src/main/ets/services/AIService.ets
import type { LLMClient, LLMMessage } from './llm/LLMClient'
import { LLMFactory } from './llm/LLMFactory'

export class AIService {
  private static instance: AIService

  private constructor(private readonly client: LLMClient = LLMFactory.getClient()) {}

  static getInstance(): AIService {
    if (!AIService.instance) {
      AIService.instance = new AIService()
    }
    return AIService.instance
  }

  static createForTest(client: LLMClient): AIService {
    return new AIService(client)
  }

  async generateAutoTags(title: string, content: string, todoTexts: string[], existingTags: string[]): Promise<string[]> {
    const systemPrompt = `你是一个智能标签助手。根据用户提供的笔记内容，建议最合适的标签。

要求：
1. 标签要简洁明了，通常2-4个字
2. 优先使用已有的标签（如果有的话）
3. 标签要能准确反映笔记的主题和内容
4. 返回格式：只返回标签列表，用英文逗号分隔，不要有其他内容
5. 建议3-8个标签，不要太多也不要太少

现有标签列表：${existingTags.length > 0 ? existingTags.join(', ') : '无'}`

    let userInput = `笔记标题：${title}\n`
    if (content.trim()) {
      userInput += `笔记内容：${content}\n`
    }
    if (todoTexts.length > 0) {
      userInput += `待办项：${todoTexts.join(', ')}\n`
    }
    userInput += '\n请为这篇笔记生成合适的标签。'

    const responseText = await this.client.chat(this.createMessages(systemPrompt, userInput))
    return responseText.split(',').map((tag: string) => tag.trim()).filter((tag: string) => tag.length > 0)
  }

  async summarizeText(text: string, onChunk: (chunk: string) => void): Promise<void> {
    const systemPrompt = `你是一个专业的文本总结助手。请根据用户提供的文本，生成简洁、准确、全面的总结。`
    await this.streamPrompt(systemPrompt, `请对以下文本进行总结：\n\n${text}`, onChunk)
  }

  async polishText(text: string, requirement: string, onChunk: (chunk: string) => void): Promise<void> {
    let systemPrompt = `你是一个专业的文本润色助手。请对用户提供的文本进行润色优化。`
    if (requirement.trim()) {
      systemPrompt += `\n特别注意用户的润色要求：${requirement.trim()}`
    }
    await this.streamPrompt(systemPrompt, `请对以下文本进行润色：\n\n${text}`, onChunk)
  }

  async expandText(text: string, requirement: string, onChunk: (chunk: string) => void): Promise<void> {
    let systemPrompt = `你是一个专业的文本扩写助手。请对用户提供的文本进行扩写，丰富内容。`
    if (requirement.trim()) {
      systemPrompt += `\n特别注意用户的扩写要求：${requirement.trim()}`
    }
    await this.streamPrompt(systemPrompt, `请对以下文本进行扩写：\n\n${text}`, onChunk)
  }

  async generateTodos(text: string): Promise<string[]> {
    const systemPrompt = `你是一个专业的待办项生成助手。请根据用户提供的文本内容，分析其中需要执行的任务，生成待办项列表。`
    const responseText = await this.client.chat(this.createMessages(systemPrompt, `请根据以下文本生成待办项：\n\n${text}`))
    return responseText.split('\n').map((line: string) => line.trim()).filter((line: string) => line.length > 0)
  }

  private async streamPrompt(systemPrompt: string, userInput: string, onChunk: (chunk: string) => void): Promise<void> {
    await this.client.streamChat(this.createMessages(systemPrompt, userInput), {
      onToken: (token: string) => {
        onChunk(token)
      }
    })
  }

  private createMessages(systemPrompt: string, userInput: string): LLMMessage[] {
    return [
      { role: 'system', content: systemPrompt },
      { role: 'user', content: userInput }
    ]
  }
}
```

- [ ] **Step 4: Re-run the local test suite and verify AIService tests pass**

Run:

```bash
hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected:

- PASS for `AIService` stream and parsing tests.
- PASS for all Task 1 tests.

- [ ] **Step 5: Commit the AIService refactor**

```bash
git add entry/src/main/ets/services/AIService.ets entry/src/test/services/AIService.test.ets entry/src/test/List.test.ets
git commit -m "refactor: route ai service through llm client"
```

## Task 3: Move DeepSeekChat onto a Testable Streaming Flow

**Files:**
- Create: `entry/src/main/ets/pages/chat/DeepSeekChatFlow.ets`
- Modify: `entry/src/main/ets/pages/DeepSeekChat.ets`
- Create: `entry/src/test/pages/DeepSeekChatFlow.test.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing DeepSeekChat flow tests**

```typescript
// entry/src/test/pages/DeepSeekChatFlow.test.ets
import { describe, it, expect } from '@ohos/hypium'
import { DeepSeekChatFlow } from '../../main/ets/pages/chat/DeepSeekChatFlow'
import type { LLMClient, LLMMessage, LLMChatOptions, LLMStreamListener } from '../../main/ets/services/llm/LLMClient'

class StubLLMClient implements LLMClient {
  constructor(
    private readonly tokens: string[],
    private readonly errorText: string = ''
  ) {}

  async chat(_messages: LLMMessage[], _options?: LLMChatOptions): Promise<string> {
    return ''
  }

  async streamChat(_messages: LLMMessage[], listener: LLMStreamListener, _options?: LLMChatOptions): Promise<void> {
    listener.onStart?.()
    if (this.errorText) {
      const error = new Error(this.errorText)
      listener.onError?.(error)
      throw error
    }
    for (const token of this.tokens) {
      listener.onToken?.(token)
    }
    listener.onComplete?.(this.tokens.join(''))
  }
}

export default function deepSeekChatFlowTest() {
  describe('DeepSeekChatFlow', () => {
    it('clears old response and accumulates streamed tokens', 0, async () => {
      let responseText = '旧结果'
      let loading = false
      const flow = new DeepSeekChatFlow(new StubLLMClient(['新', '答', '案']))

      await flow.sendMessage('你好', '', {
        onStart: () => {
          responseText = ''
          loading = true
        },
        onToken: (token: string) => {
          responseText += token
        },
        onComplete: () => {
          loading = false
        },
        onError: () => {
          loading = false
        }
      })

      expect(responseText).assertEqual('新答案')
      expect(loading).assertFalse()
    })

    it('forwards error messages and ends loading', 0, async () => {
      let errorMessage = ''
      let loading = false
      const flow = new DeepSeekChatFlow(new StubLLMClient([], '网络异常'))

      try {
        await flow.sendMessage('你好', '', {
          onStart: () => {
            loading = true
          },
          onError: (error: Error) => {
            errorMessage = error.message
            loading = false
          }
        })
      } catch (_error) {
      }

      expect(errorMessage).assertEqual('网络异常')
      expect(loading).assertFalse()
    })
  })
}
```

```typescript
// entry/src/test/List.test.ets
import localUnitTest from './LocalUnit.test'
import deepSeekStreamParserTest from './llm/DeepSeekStreamParser.test'
import deepSeekLLMClientTest from './llm/DeepSeekLLMClient.test'
import aiServiceTest from './services/AIService.test'
import deepSeekChatFlowTest from './pages/DeepSeekChatFlow.test'

export default function testsuite() {
  localUnitTest()
  deepSeekStreamParserTest()
  deepSeekLLMClientTest()
  aiServiceTest()
  deepSeekChatFlowTest()
}
```

- [ ] **Step 2: Run the local test suite and verify the chat flow tests fail**

Run:

```bash
hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected:

- FAIL because `DeepSeekChatFlow` does not exist yet.
- The failure should be isolated to the new flow test import.

- [ ] **Step 3: Add DeepSeekChatFlow and wire DeepSeekChat to the shared stream pipeline**

```typescript
// entry/src/main/ets/pages/chat/DeepSeekChatFlow.ets
import type { LLMClient, LLMMessage } from '../../services/llm/LLMClient'
import { LLMFactory } from '../../services/llm/LLMFactory'

export interface DeepSeekChatCallbacks {
  onStart?: () => void
  onToken?: (token: string) => void
  onComplete?: (fullText: string) => void
  onError?: (error: Error) => void
}

export class DeepSeekChatFlow {
  constructor(private readonly client: LLMClient = LLMFactory.getClient()) {}

  async sendMessage(inputText: string, systemPrompt: string, callbacks: DeepSeekChatCallbacks): Promise<void> {
    if (!inputText.trim()) {
      return
    }

    const messages: LLMMessage[] = []
    if (systemPrompt.trim()) {
      messages.push({ role: 'system', content: systemPrompt })
    }
    messages.push({ role: 'user', content: inputText.trim() })

    await this.client.streamChat(messages, {
      onStart: callbacks.onStart,
      onToken: callbacks.onToken,
      onComplete: callbacks.onComplete,
      onError: callbacks.onError
    })
  }
}
```

```typescript
// entry/src/main/ets/pages/DeepSeekChat.ets
import { BusinessError } from '@kit.BasicServicesKit'
import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'
import { DeepSeekChatFlow } from './chat/DeepSeekChatFlow'

@Entry
@ComponentV2
struct DeepSeekChat {
  private uiContext: UIContext | null = null
  private chatFlow: DeepSeekChatFlow = new DeepSeekChatFlow()
  @Local inputText: string = ''
  @Local responseText: string = ''
  @Local isLoading: boolean = false
  private SYSTEM_PROMPT: string = ''

  onPageShow() {
    this.uiContext = this.getUIContext()
  }

  async sendMessage() {
    if (!this.inputText.trim()) {
      return
    }

    try {
      await this.chatFlow.sendMessage(this.inputText, this.SYSTEM_PROMPT, {
        onStart: () => {
          this.isLoading = true
          this.responseText = ''
        },
        onToken: (token: string) => {
          this.responseText += token
        },
        onComplete: () => {
          this.isLoading = false
        },
        onError: (error: Error) => {
          this.isLoading = false
          this.responseText = `错误: ${error.message}`
        }
      })
    } catch (error) {
      const err = error as BusinessError
      this.isLoading = false
      if (!this.responseText) {
        this.responseText = `错误: ${JSON.stringify(err)}`
      }
    }
  }
}
```

- [ ] **Step 4: Re-run the local test suite and verify the chat flow tests pass**

Run:

```bash
hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected:

- PASS for `DeepSeekChatFlow` tests.
- PASS for all earlier tests.

- [ ] **Step 5: Commit the chat flow migration**

```bash
git add entry/src/main/ets/pages/chat/DeepSeekChatFlow.ets entry/src/main/ets/pages/DeepSeekChat.ets entry/src/test/pages/DeepSeekChatFlow.test.ets entry/src/test/List.test.ets
git commit -m "refactor: stream deepseek chat through shared flow"
```

## Task 4: Full Verification, Build, and Manual Smoke Check

**Files:**
- Verify: `entry/src/main/ets/components/NoteEditView.ets`
- Verify: `entry/src/main/ets/pages/DeepSeekChat.ets`
- Verify: `entry/src/main/ets/services/AIService.ets`

- [ ] **Step 1: Run the full local unit test suite from a clean state**

Run:

```bash
hvigorw clean --no-daemon
hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected:

- `clean` completes without errors.
- All local unit tests pass after a clean build.

- [ ] **Step 2: Build the debug HAP to catch ArkTS compile and packaging issues**

Run:

```bash
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected:

- BUILD SUCCESSFUL
- A debug HAP is produced under `entry/build/default/outputs/default/`

- [ ] **Step 3: Run the manual smoke checks in DevEco Studio or on a connected device**

Smoke checklist:

```text
1. Open NoteEditView -> choose summarize on a long note -> confirm analysisResult updates progressively instead of only once at the end.
2. Open NoteEditView -> choose polish and expand -> confirm both still finish and no duplicate text appears.
3. Open tag generation -> confirm generated tags still show in the confirmation dialog.
4. Open todo generation -> confirm generated todos still appear and can be added.
5. Open DeveloperFeatures -> DeepSeekChat -> send one prompt -> confirm old output is cleared, loading toggles on, and new text appears incrementally.
6. Force an invalid API key -> confirm DeepSeekChat surfaces a readable error instead of freezing in loading state.
```

Expected:

- All six checks pass.
- No regression in note analysis entry points.

- [ ] **Step 4: Review the diff against the M0 acceptance checklist**

Checklist:

```text
[ ] AIService no longer calls http.createHttp() directly.
[ ] DeepSeekChat no longer builds its own DeepSeek request.
[ ] summarizeText / polishText / expandText stream through LLMClient.
[ ] generateAutoTags / generateTodos use LLMClient.chat(...).
[ ] apiKey / model / endpoint now live behind one factory/dependency entrypoint.
[ ] LLM client, parser, AIService, and chat flow all have automated local-unit coverage.
```

Expected:

- Every box is checked before the final commit.

- [ ] **Step 5: Commit the verified M0 implementation**

```bash
git add entry/src/main/ets/services/AIService.ets entry/src/main/ets/services/llm entry/src/main/ets/pages/DeepSeekChat.ets entry/src/main/ets/pages/chat entry/src/test
git commit -m "feat: complete m0 llm client streaming foundation"
```
