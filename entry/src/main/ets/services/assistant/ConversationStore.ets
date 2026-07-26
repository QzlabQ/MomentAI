// Persistence for M4 assistant conversations.
//
// Uses a DEDICATED preferences store ('moment_assistant') so it never collides
// with DataService's 'moment_data'. Serialization is split into pure functions
// (unit-testable, no context needed) from the preferences IO wrapper.

import { preferences } from '@kit.ArkData'
import { BusinessError } from '@kit.BasicServicesKit'
import {
  ChatMessage,
  ChatRole,
  Conversation,
  RetrievedSource,
  SourceKind
} from '../../models/Conversation'

const STORE_NAME: string = 'moment_assistant'
const KEY_CONVERSATIONS: string = 'conversations'
const MAX_STORED_CONVERSATIONS: number = 50

interface RawSource {
  kind?: string
  id?: string
  title?: string
  snippet?: string
}

interface RawMessage {
  id?: string
  role?: string
  content?: string
  createdAt?: number
  sources?: RawSource[]
}

interface RawConversation {
  id?: string
  title?: string
  messages?: RawMessage[]
  createdAt?: number
  updatedAt?: number
}

function asSourceKind(value: string | undefined): SourceKind {
  if (value === 'todo' || value === 'recording') {
    return value
  }
  return 'note'
}

function asChatRole(value: string | undefined): ChatRole {
  return value === 'user' ? 'user' : 'assistant'
}

function parseSource(raw: RawSource): RetrievedSource {
  return {
    kind: asSourceKind(raw.kind),
    id: raw.id ?? '',
    title: raw.title ?? '',
    snippet: raw.snippet ?? ''
  }
}

function parseMessage(raw: RawMessage): ChatMessage {
  const rawSources: RawSource[] = raw.sources ?? []
  return {
    id: raw.id ?? '',
    role: asChatRole(raw.role),
    content: raw.content ?? '',
    createdAt: raw.createdAt ?? 0,
    sources: rawSources.map((s: RawSource) => parseSource(s))
  }
}

function parseConversation(raw: RawConversation): Conversation {
  const rawMessages: RawMessage[] = raw.messages ?? []
  return {
    id: raw.id ?? '',
    title: raw.title ?? '',
    messages: rawMessages.map((m: RawMessage) => parseMessage(m)),
    createdAt: raw.createdAt ?? 0,
    updatedAt: raw.updatedAt ?? 0
  }
}

export function serializeConversations(conversations: Conversation[]): string {
  return JSON.stringify(conversations)
}

export function deserializeConversations(json: string): Conversation[] {
  if (!json || json.trim().length === 0) {
    return []
  }
  try {
    const raw: RawConversation[] = JSON.parse(json) as RawConversation[]
    if (!Array.isArray(raw)) {
      return []
    }
    return raw
      .map((c: RawConversation) => parseConversation(c))
      .filter((c: Conversation) => c.id.length > 0)
  } catch (err) {
    const error: BusinessError = err as BusinessError
    console.error(`ConversationStore: failed to parse conversations. ${error.message}`)
    return []
  }
}

/**
 * Keep the most recently updated conversations first and cap the stored count so
 * the assistant history can't grow unbounded in preferences.
 */
export function sortAndCapConversations(conversations: Conversation[]): Conversation[] {
  const sorted: Conversation[] = [...conversations].sort(
    (a: Conversation, b: Conversation) => b.updatedAt - a.updatedAt
  )
  return sorted.slice(0, MAX_STORED_CONVERSATIONS)
}

export class ConversationStore {
  private store: preferences.Preferences | null = null

  async init(context: Context): Promise<void> {
    if (this.store) {
      return
    }
    try {
      this.store = await preferences.getPreferences(context, STORE_NAME)
    } catch (err) {
      const error: BusinessError = err as BusinessError
      console.error(`ConversationStore: init failed. ${error.message}`)
      this.store = null
    }
  }

  async load(): Promise<Conversation[]> {
    if (!this.store) {
      return []
    }
    try {
      const json: string = await this.store.get(KEY_CONVERSATIONS, '[]') as string
      return sortAndCapConversations(deserializeConversations(json))
    } catch (err) {
      const error: BusinessError = err as BusinessError
      console.error(`ConversationStore: load failed. ${error.message}`)
      return []
    }
  }

  async saveAll(conversations: Conversation[]): Promise<void> {
    if (!this.store) {
      return
    }
    try {
      const capped: Conversation[] = sortAndCapConversations(conversations)
      await this.store.put(KEY_CONVERSATIONS, serializeConversations(capped))
      await this.store.flush()
    } catch (err) {
      const error: BusinessError = err as BusinessError
      console.error(`ConversationStore: save failed. ${error.message}`)
    }
  }
}
