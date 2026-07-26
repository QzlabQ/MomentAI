// M3 data model for recording organization (录音整理).
//
// Deliberately isolated from the M2-owned recording layer: this describes the
// *result* of organizing a transcript with a named template, the extracted todo
// suggestions (which require explicit user confirmation before they are written
// to the real todo system), and a persisted history so the same recording can be
// organized multiple times with different templates while every result is kept.

/** Built-in organization templates. Stable string ids so persisted history and
 *  tests never depend on enum ordinal values. */
export type OrganizationTemplateId = 'meetingMinutes' | 'ideaDigest' | 'callHighlights'

export interface OrganizationTemplate {
  id: OrganizationTemplateId
  /** Short label shown in the template picker. */
  name: string
  /** One-line description of what this template produces. */
  description: string
  /** Extra instruction appended to the AI requirement for this template. */
  requirement: string
}

/** A single actionable item the AI extracted from the transcript. It is only a
 *  *suggestion* until the user confirms it — nothing is written to the todo
 *  system before confirmation. */
export interface TodoSuggestion {
  /** Stable per-result id so the UI can toggle selection without index drift. */
  id: string
  title: string
  /** Optional richer detail; may be empty. */
  detail: string
  /** User confirmation state; suggestions start unconfirmed. */
  confirmed: boolean
}

/** The structured result of organizing one transcript with one template. */
export interface OrganizationResult {
  id: string
  recordingId: string
  recordingTitle: string
  templateId: OrganizationTemplateId
  templateName: string
  /** AI-generated note title. */
  title: string
  /** Short summary paragraph. */
  summary: string
  /** Key decisions made (决策). */
  decisions: string[]
  /** Open questions / unresolved items (未决问题). */
  openQuestions: string[]
  /** Extracted todo suggestions awaiting confirmation. */
  todoSuggestions: TodoSuggestion[]
  /** Full plain-text note body assembled for saving. */
  noteBody: string
  /** Note id once this result has been saved to the note system, else ''. */
  savedNoteId: string
  createdAt: number
}

export function createTodoSuggestion(id: string, title: string, detail: string = ''): TodoSuggestion {
  return { id, title, detail, confirmed: false }
}

export function createOrganizationResult(
  id: string,
  recordingId: string,
  recordingTitle: string,
  template: OrganizationTemplate,
  createdAt: number
): OrganizationResult {
  return {
    id,
    recordingId,
    recordingTitle,
    templateId: template.id,
    templateName: template.name,
    title: '',
    summary: '',
    decisions: [],
    openQuestions: [],
    todoSuggestions: [],
    noteBody: '',
    savedNoteId: '',
    createdAt
  }
}
