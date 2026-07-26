import { stripRecordingSourceBlock } from './recording/RecordingOrganizer'

function isTodoLine(line: string): boolean {
  const trimmed: string = line.trim()
  return trimmed.startsWith('[ ]') || trimmed.startsWith('[x]')
}

export function buildNotePreviewText(content: string, skipFirstLine: boolean = false): string {
  const visibleContent: string = stripRecordingSourceBlock(content).trim()
  if (visibleContent.length === 0) {
    return ''
  }

  const lines: string[] = visibleContent
    .split('\n')
    .filter((line: string) => !isTodoLine(line))
  const startIndex: number = skipFirstLine ? 1 : 0
  return lines.slice(startIndex).join('\n').trim()
}

export function buildNoteDisplayTitle(title: string, content: string, fallback: string = ''): string {
  const trimmedTitle: string = title.trim()
  if (trimmedTitle.length > 0) {
    return trimmedTitle
  }

  const previewText: string = buildNotePreviewText(content)
  const firstVisibleLine: string = previewText
    .split('\n')
    .map((line: string) => line.trim())
    .find((line: string) => line.length > 0) ?? ''
  return firstVisibleLine.length > 0 ? firstVisibleLine : fallback
}
