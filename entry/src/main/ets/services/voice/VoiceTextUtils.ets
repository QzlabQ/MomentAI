export interface VoiceTextRange {
  start: number
  end: number
}

export interface VoiceTextInsertResult {
  text: string
  caret: number
}

export function insertTextAtRange(text: string, range: VoiceTextRange, insertedText: string): VoiceTextInsertResult {
  const start: number = Math.max(0, Math.min(range.start, range.end))
  const end: number = Math.max(start, Math.max(range.start, range.end))
  const nextText: string = text.slice(0, start) + insertedText + text.slice(end)

  return {
    text: nextText,
    caret: start + insertedText.length
  }
}
