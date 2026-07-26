// Pure parser: section-tagged LLM output -> structured organization fields.
//
// No IO, no context, no model — fully unit-testable. Tolerant of the model
// drifting slightly (missing sections, "无" placeholders, stray blank lines,
// leading bullets of various shapes).

import {
  SECTION_DECISIONS,
  SECTION_QUESTIONS,
  SECTION_SUMMARY,
  SECTION_TITLE,
  SECTION_TODOS
} from './OrganizationTemplates'

export interface ParsedOrganization {
  title: string
  summary: string
  decisions: string[]
  todos: string[]
  openQuestions: string[]
}

const SECTION_MARKERS: string[] = [
  SECTION_TITLE,
  SECTION_SUMMARY,
  SECTION_DECISIONS,
  SECTION_TODOS,
  SECTION_QUESTIONS
]

function isSectionMarker(line: string): boolean {
  const trimmed: string = line.trim()
  return SECTION_MARKERS.some((marker: string) => trimmed.startsWith(marker))
}

/** Strip a leading list bullet ("- ", "* ", "1. ", "• ") from a line. */
function stripBullet(line: string): string {
  const trimmed: string = line.trim()
  const withoutSymbol: string = trimmed.replace(/^[-*•·]\s*/, '')
  return withoutSymbol.replace(/^\d+[.)、]\s*/, '').trim()
}

/** A "无"/"none"/"n/a" placeholder line means the section is intentionally empty. */
function isEmptyPlaceholder(value: string): boolean {
  const normalized: string = value.trim().toLowerCase()
  return normalized === '无' || normalized === '暂无' || normalized === '没有'
    || normalized === 'none' || normalized === 'n/a' || normalized === '-'
}

interface SectionBuckets {
  title: string
  summaryLines: string[]
  decisionLines: string[]
  todoLines: string[]
  questionLines: string[]
}

function collectSections(normalized: string): SectionBuckets {
  const buckets: SectionBuckets = {
    title: '',
    summaryLines: [],
    decisionLines: [],
    todoLines: [],
    questionLines: []
  }
  const lines: string[] = normalized.split('\n')
  let current: string = ''

  for (const rawLine of lines) {
    const line: string = rawLine
    const trimmed: string = line.trim()

    if (isSectionMarker(line)) {
      if (trimmed.startsWith(SECTION_TITLE)) {
        buckets.title = trimmed.slice(SECTION_TITLE.length).trim()
        current = SECTION_TITLE
      } else if (trimmed.startsWith(SECTION_SUMMARY)) {
        const inline: string = trimmed.slice(SECTION_SUMMARY.length).trim()
        if (inline.length > 0) {
          buckets.summaryLines.push(inline)
        }
        current = SECTION_SUMMARY
      } else if (trimmed.startsWith(SECTION_DECISIONS)) {
        current = SECTION_DECISIONS
      } else if (trimmed.startsWith(SECTION_TODOS)) {
        current = SECTION_TODOS
      } else if (trimmed.startsWith(SECTION_QUESTIONS)) {
        current = SECTION_QUESTIONS
      }
      continue
    }

    if (trimmed.length === 0) {
      continue
    }

    if (current === SECTION_SUMMARY) {
      buckets.summaryLines.push(trimmed)
    } else if (current === SECTION_DECISIONS) {
      buckets.decisionLines.push(stripBullet(line))
    } else if (current === SECTION_TODOS) {
      buckets.todoLines.push(stripBullet(line))
    } else if (current === SECTION_QUESTIONS) {
      buckets.questionLines.push(stripBullet(line))
    }
  }

  return buckets
}

function cleanList(lines: string[]): string[] {
  const out: string[] = []
  for (const line of lines) {
    const value: string = line.trim()
    if (value.length === 0 || isEmptyPlaceholder(value)) {
      continue
    }
    out.push(value)
  }
  return out
}

export function parseOrganizationResponse(responseText: string, fallbackTitle: string): ParsedOrganization {
  const normalized: string = responseText.replace(/\r/g, '').trim()
  const defaultTitle: string = fallbackTitle.trim().length > 0 ? fallbackTitle.trim() : '录音整理'

  if (normalized.length === 0) {
    return { title: defaultTitle, summary: '', decisions: [], todos: [], openQuestions: [] }
  }

  const buckets: SectionBuckets = collectSections(normalized)
  const title: string = buckets.title.length > 0 ? buckets.title : defaultTitle
  const summary: string = buckets.summaryLines.join(' ').trim()

  return {
    title,
    summary,
    decisions: cleanList(buckets.decisionLines),
    todos: cleanList(buckets.todoLines),
    openQuestions: cleanList(buckets.questionLines)
  }
}

/** Assemble a readable plain-text note body from the parsed sections, used both
 *  for the saved note and the detail preview. Sections with no content are
 *  omitted entirely so the note stays clean. */
export function buildNoteBody(parsed: ParsedOrganization): string {
  const parts: string[] = []
  if (parsed.summary.length > 0) {
    parts.push(`摘要\n${parsed.summary}`)
  }
  if (parsed.decisions.length > 0) {
    parts.push(`决策\n${parsed.decisions.map((d: string) => `- ${d}`).join('\n')}`)
  }
  if (parsed.todos.length > 0) {
    parts.push(`待办建议\n${parsed.todos.map((t: string) => `- ${t}`).join('\n')}`)
  }
  if (parsed.openQuestions.length > 0) {
    parts.push(`未决问题\n${parsed.openQuestions.map((q: string) => `- ${q}`).join('\n')}`)
  }
  return parts.join('\n\n')
}
