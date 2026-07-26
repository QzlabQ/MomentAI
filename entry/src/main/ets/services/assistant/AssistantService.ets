// Orchestrator for the M4 personal AI assistant.
//
// Ties together local retrieval (PersonalRetrieval) and the shared LLM client
// (via the stable getClient() factory — NOT AIService, to stay isolated from the
// in-flight M2 changes there). Prompt-assembly helpers are pure and exported so
// they can be unit-tested without a live model or a device context.

import { getClient } from '../llm/LLMFactory'
import { LLMChatOptions, LLMClient, LLMMessage } from '../llm/LLMClient'
import { RetrievedSource, SourceKind } from '../../models/Conversation'
import { RetrievalDoc, RetrievalHit, retrieveTopK } from './PersonalRetrieval'
import { DataService } from '../DataService'
import { Note, Todo } from '../../models/Note'
import { createRecordingRepository } from '../recording/RecordingRepositoryFactory'
import { RecordingRepository } from '../recording/RecordingRepository'
import { Recording } from '../../models/Recording'

const MODEL: string = 'deepseek-v4-flash'
const READ_TIMEOUT: number = 120000
const CONNECT_TIMEOUT: number = 60000
const DEFAULT_TOP_K: number = 5
const DEFAULT_MAX_HISTORY: number = 8

export type DocProvider = () => Promise<RetrievalDoc[]>

export interface AssistantRequest {
  query: string
  // Prior turns already in role:'user'/'assistant' form (newest last).
  history: LLMMessage[]
  // Optional foreground context (e.g. the note the user is viewing / selected text).
  focusContext?: string
  // When false, the assistant answers without reading personal data (privacy).
  includePersonalData: boolean
  onToken: (token: string) => void
}

function kindLabel(kind: SourceKind): string {
  if (kind === 'todo') {
    return '待办'
  }
  if (kind === 'recording') {
    return '录音转写'
  }
  return '笔记'
}

export function buildSystemPrompt(): string {
  return `你是 MomentAI 的个人助手，帮助用户理解和利用他们自己的笔记、待办和录音转写。
规则：
1. 优先依据「资料」部分回答，这些资料来自用户的个人数据。
2. 如果资料中没有足够信息，明确说明你不确定，不要编造事实。
3. 回答简洁、条理清晰，可使用 Markdown。
4. 使用与用户提问相同的语言（默认中文）。
5. 如果引用了某条资料，请在句末用编号标注，例如 [1]。`
}

export function buildContextBlock(hits: RetrievalHit[]): string {
  if (hits.length === 0) {
    return ''
  }
  const lines: string[] = []
  for (let i = 0; i < hits.length; i++) {
    const hit: RetrievalHit = hits[i]
    const title: string = hit.doc.title.trim().length > 0 ? hit.doc.title.trim() : '无标题'
    lines.push(`[${i + 1}] (${kindLabel(hit.doc.kind)}) ${title}: ${hit.snippet}`)
  }
  return lines.join('\n')
}

/** Keep only the most recent turns so long histories don't blow the context. */
export function trimHistory(history: LLMMessage[], maxMessages: number): LLMMessage[] {
  if (history.length <= maxMessages) {
    return history
  }
  return history.slice(history.length - maxMessages)
}

export function assembleMessages(
  contextBlock: string,
  focusContext: string,
  history: LLMMessage[],
  query: string
): LLMMessage[] {
  const messages: LLMMessage[] = []
  messages.push({ role: 'system', content: buildSystemPrompt() })

  const contextParts: string[] = []
  if (focusContext.trim().length > 0) {
    contextParts.push(`用户当前正在查看的内容：\n${focusContext.trim()}`)
  }
  if (contextBlock.trim().length > 0) {
    contextParts.push(`资料：\n${contextBlock}`)
  }
  if (contextParts.length > 0) {
    messages.push({ role: 'system', content: contextParts.join('\n\n') })
  }

  for (const turn of history) {
    messages.push(turn)
  }
  messages.push({ role: 'user', content: query })
  return messages
}

export function hitsToSources(hits: RetrievalHit[]): RetrievedSource[] {
  return hits.map((hit: RetrievalHit) => {
    const source: RetrievedSource = {
      kind: hit.doc.kind,
      id: hit.doc.id,
      title: hit.doc.title,
      snippet: hit.snippet
    }
    return source
  })
}

/**
 * Gather retrievable documents from the user's personal knowledge base.
 * Every source is read-only and defensively wrapped so the assistant degrades
 * gracefully while M2's recording pipeline is still being built.
 */
export async function gatherPersonalDocs(context: Context): Promise<RetrievalDoc[]> {
  const docs: RetrievalDoc[] = []

  try {
    const notes: Note[] = await DataService.getInstance().getNotes()
    for (const note of notes) {
      if (note.isDeleted) {
        continue
      }
      docs.push({
        kind: 'note',
        id: note.id,
        title: note.title,
        text: `${note.title}\n${note.content}`,
        updatedAt: note.updatedAt
      })
    }
  } catch (err) {
    console.error(`gatherPersonalDocs: notes unavailable. ${(err as Error).message}`)
  }

  try {
    const todos: Todo[] = await DataService.getInstance().getTodos()
    for (const todo of todos) {
      if (todo.isDeleted) {
        continue
      }
      docs.push({
        kind: 'todo',
        id: todo.id,
        title: todo.title,
        text: `${todo.title}\n${todo.description}`,
        updatedAt: todo.updatedAt
      })
    }
  } catch (err) {
    console.error(`gatherPersonalDocs: todos unavailable. ${(err as Error).message}`)
  }

  try {
    const repository: RecordingRepository = await createRecordingRepository(context)
    const recordings: Recording[] = await repository.listRecordings()
    for (const recording of recordings) {
      if (!recording.transcriptText || recording.transcriptText.trim().length === 0) {
        continue
      }
      docs.push({
        kind: 'recording',
        id: recording.id,
        title: recording.title,
        text: recording.transcriptText,
        updatedAt: recording.updatedAt
      })
    }
  } catch (err) {
    console.error(`gatherPersonalDocs: recordings unavailable. ${(err as Error).message}`)
  }

  return docs
}

export class AssistantService {
  private readonly client: LLMClient
  private readonly docProvider: DocProvider
  private readonly topK: number
  private readonly maxHistory: number

  private constructor(client: LLMClient, docProvider: DocProvider, topK: number, maxHistory: number) {
    this.client = client
    this.docProvider = docProvider
    this.topK = topK
    this.maxHistory = maxHistory
  }

  static create(docProvider: DocProvider): AssistantService {
    return new AssistantService(getClient(), docProvider, DEFAULT_TOP_K, DEFAULT_MAX_HISTORY)
  }

  static createForTest(
    client: LLMClient,
    docProvider: DocProvider,
    topK: number = DEFAULT_TOP_K,
    maxHistory: number = DEFAULT_MAX_HISTORY
  ): AssistantService {
    return new AssistantService(client, docProvider, topK, maxHistory)
  }

  /**
   * Run one assistant turn: retrieve grounding material, stream the answer, and
   * return the sources that were surfaced so the UI can show them.
   */
  async ask(request: AssistantRequest): Promise<RetrievedSource[]> {
    let hits: RetrievalHit[] = []
    if (request.includePersonalData) {
      const docs: RetrievalDoc[] = await this.docProvider()
      hits = retrieveTopK(request.query, docs, this.topK)
    }

    const messages: LLMMessage[] = assembleMessages(
      buildContextBlock(hits),
      request.focusContext ?? '',
      trimHistory(request.history, this.maxHistory),
      request.query
    )

    await this.client.streamChat(
      messages,
      {
        onToken: (token: string): void => {
          request.onToken(token)
        }
      },
      this.chatOptions()
    )

    return hitsToSources(hits)
  }

  private chatOptions(): LLMChatOptions {
    return {
      model: MODEL,
      temperature: 0.6,
      readTimeout: READ_TIMEOUT,
      connectTimeout: CONNECT_TIMEOUT
    }
  }
}
