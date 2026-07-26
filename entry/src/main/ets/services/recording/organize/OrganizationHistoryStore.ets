// Persistence for M3 organization history.
//
// Uses a DEDICATED preferences store ('moment_recording_organize') so it never
// collides with DataService ('moment_data'), the assistant ('moment_assistant'),
// or the M2 recordings RDB ('moment_recordings.db'). This lets the SAME recording
// be organized multiple times with different templates while every result — and
// its source recording — is preserved. Serialization is split into pure functions
// (unit-testable, no context) from the preferences IO wrapper.

import { preferences } from '@kit.ArkData'
import { BusinessError } from '@kit.BasicServicesKit'
import {
  OrganizationResult,
  OrganizationTemplateId,
  TodoSuggestion
} from '../../../models/RecordingOrganization'

const STORE_NAME: string = 'moment_recording_organize'
const KEY_RESULTS: string = 'organization_results'
const MAX_STORED_RESULTS: number = 200

interface RawTodoSuggestion {
  id?: string
  title?: string
  detail?: string
  confirmed?: boolean
}

interface RawResult {
  id?: string
  recordingId?: string
  recordingTitle?: string
  templateId?: string
  templateName?: string
  title?: string
  summary?: string
  decisions?: string[]
  openQuestions?: string[]
  todoSuggestions?: RawTodoSuggestion[]
  noteBody?: string
  savedNoteId?: string
  createdAt?: number
}

function asTemplateId(value: string | undefined): OrganizationTemplateId {
  if (value === 'ideaDigest' || value === 'callHighlights') {
    return value
  }
  return 'meetingMinutes'
}

function parseTodoSuggestion(raw: RawTodoSuggestion): TodoSuggestion {
  return {
    id: raw.id ?? '',
    title: raw.title ?? '',
    detail: raw.detail ?? '',
    confirmed: raw.confirmed === true
  }
}

function parseResult(raw: RawResult): OrganizationResult {
  const rawTodos: RawTodoSuggestion[] = raw.todoSuggestions ?? []
  return {
    id: raw.id ?? '',
    recordingId: raw.recordingId ?? '',
    recordingTitle: raw.recordingTitle ?? '',
    templateId: asTemplateId(raw.templateId),
    templateName: raw.templateName ?? '',
    title: raw.title ?? '',
    summary: raw.summary ?? '',
    decisions: raw.decisions ?? [],
    openQuestions: raw.openQuestions ?? [],
    todoSuggestions: rawTodos.map((t: RawTodoSuggestion) => parseTodoSuggestion(t)),
    noteBody: raw.noteBody ?? '',
    savedNoteId: raw.savedNoteId ?? '',
    createdAt: raw.createdAt ?? 0
  }
}

export function serializeResults(results: OrganizationResult[]): string {
  return JSON.stringify(results)
}

export function deserializeResults(json: string): OrganizationResult[] {
  if (!json || json.trim().length === 0) {
    return []
  }
  try {
    const raw: RawResult[] = JSON.parse(json) as RawResult[]
    if (!Array.isArray(raw)) {
      return []
    }
    return raw
      .map((r: RawResult) => parseResult(r))
      .filter((r: OrganizationResult) => r.id.length > 0 && r.recordingId.length > 0)
  } catch (err) {
    const error: BusinessError = err as BusinessError
    console.error(`OrganizationHistoryStore: failed to parse results. ${error.message}`)
    return []
  }
}

/** Newest first, capped so history can't grow unbounded in preferences. */
export function sortAndCapResults(results: OrganizationResult[]): OrganizationResult[] {
  const sorted: OrganizationResult[] = [...results].sort(
    (a: OrganizationResult, b: OrganizationResult) => b.createdAt - a.createdAt
  )
  return sorted.slice(0, MAX_STORED_RESULTS)
}

/** Upsert by result id, preserving all other results (multi-organize history). */
export function upsertResult(
  results: OrganizationResult[],
  result: OrganizationResult
): OrganizationResult[] {
  const filtered: OrganizationResult[] = results.filter(
    (r: OrganizationResult) => r.id !== result.id
  )
  return sortAndCapResults([result, ...filtered])
}

export function filterByRecording(
  results: OrganizationResult[],
  recordingId: string
): OrganizationResult[] {
  return results.filter((r: OrganizationResult) => r.recordingId === recordingId)
}

export class OrganizationHistoryStore {
  private store: preferences.Preferences | null = null

  async init(context: Context): Promise<void> {
    if (this.store) {
      return
    }
    try {
      this.store = await preferences.getPreferences(context, STORE_NAME)
    } catch (err) {
      const error: BusinessError = err as BusinessError
      console.error(`OrganizationHistoryStore: init failed. ${error.message}`)
      this.store = null
    }
  }

  async loadAll(): Promise<OrganizationResult[]> {
    if (!this.store) {
      return []
    }
    try {
      const json: string = await this.store.get(KEY_RESULTS, '[]') as string
      return sortAndCapResults(deserializeResults(json))
    } catch (err) {
      const error: BusinessError = err as BusinessError
      console.error(`OrganizationHistoryStore: load failed. ${error.message}`)
      return []
    }
  }

  async listForRecording(recordingId: string): Promise<OrganizationResult[]> {
    const all: OrganizationResult[] = await this.loadAll()
    return filterByRecording(all, recordingId)
  }

  async save(result: OrganizationResult): Promise<OrganizationResult[]> {
    const all: OrganizationResult[] = await this.loadAll()
    const next: OrganizationResult[] = upsertResult(all, result)
    await this.persist(next)
    return next
  }

  async delete(resultId: string): Promise<OrganizationResult[]> {
    const all: OrganizationResult[] = await this.loadAll()
    const next: OrganizationResult[] = all.filter((r: OrganizationResult) => r.id !== resultId)
    await this.persist(next)
    return next
  }

  private async persist(results: OrganizationResult[]): Promise<void> {
    if (!this.store) {
      return
    }
    try {
      const capped: OrganizationResult[] = sortAndCapResults(results)
      await this.store.put(KEY_RESULTS, serializeResults(capped))
      await this.store.flush()
    } catch (err) {
      const error: BusinessError = err as BusinessError
      console.error(`OrganizationHistoryStore: save failed. ${error.message}`)
    }
  }
}
