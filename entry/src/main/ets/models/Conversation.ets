// Data model for the M4 personal AI assistant.
// Pure interfaces + factory helpers, deliberately free of ArkUI decorators so
// the retrieval / store / service layers stay unit-testable in isolation.

export type ChatRole = 'user' | 'assistant'

export type SourceKind = 'note' | 'todo' | 'recording'

/**
 * A traceable pointer to the personal-knowledge item the assistant relied on
 * when answering. Surfaced under each assistant message so answers stay
 * grounded in the user's own data rather than reading as an opaque chat.
 */
export interface RetrievedSource {
  kind: SourceKind
  id: string
  title: string
  snippet: string
}

export interface ChatMessage {
  id: string
  role: ChatRole
  content: string
  createdAt: number
  // Only assistant messages carry sources; user messages leave this empty.
  sources: RetrievedSource[]
}

export interface Conversation {
  id: string
  title: string
  messages: ChatMessage[]
  createdAt: number
  updatedAt: number
}

export const DEFAULT_CONVERSATION_TITLE: string = '新对话'

export function createChatMessage(
  id: string,
  role: ChatRole,
  content: string,
  createdAt: number,
  sources: RetrievedSource[] = []
): ChatMessage {
  return { id, role, content, createdAt, sources }
}

export function createConversation(id: string, createdAt: number): Conversation {
  return {
    id,
    title: DEFAULT_CONVERSATION_TITLE,
    messages: [],
    createdAt,
    updatedAt: createdAt
  }
}

/**
 * Derive a short conversation title from the first user message so the history
 * list reads meaningfully without asking the user to name every thread.
 */
export function deriveConversationTitle(firstUserMessage: string): string {
  const normalized: string = firstUserMessage.replace(/\s+/g, ' ').trim()
  if (normalized.length === 0) {
    return DEFAULT_CONVERSATION_TITLE
  }
  const maxLength: number = 18
  return normalized.length <= maxLength ? normalized : `${normalized.slice(0, maxLength)}…`
}
