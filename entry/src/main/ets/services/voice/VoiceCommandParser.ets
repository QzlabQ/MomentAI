export type VoiceCommandKind = 'text' | 'todo'

export interface VoiceCommandParseResult {
  kind: VoiceCommandKind
  text: string
  todos: string[]
  rawText: string
}

function splitTodoText(body: string): string[] {
  return body
    .split(/[\n\r，,、;；]+/)
    .map((item: string) => item.trim())
    .filter((item: string) => item.length > 0)
}

export function parseVoiceCommand(text: string): VoiceCommandParseResult {
  const rawText: string = text.trim()
  if (rawText.length === 0) {
    return {
      kind: 'text',
      text: '',
      todos: [],
      rawText: ''
    }
  }

  const match: RegExpMatchArray | null = rawText.match(/^(?:新建|创建|添加|生成)?(?:待办|todo|to-?do|任务)\s*[:：\-—]?\s*(.+)$/i)
  if (!match) {
    return {
      kind: 'text',
      text: rawText,
      todos: [],
      rawText
    }
  }

  const todoBody: string = match[1].trim()
  const todos: string[] = splitTodoText(todoBody)

  if (todos.length === 0) {
    return {
      kind: 'text',
      text: rawText,
      todos: [],
      rawText
    }
  }

  return {
    kind: 'todo',
    text: rawText,
    todos,
    rawText
  }
}
