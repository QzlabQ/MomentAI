// M3 orchestrator: organize a recording transcript with a named template.
//
// ISOLATION: like the M4 assistant, this talks to the shared LLM via getClient()
// (NOT the M2-owned AIService), persists to its OWN history store, and writes
// notes/todos through injected narrow interfaces so unit tests need no device
// context. It reuses ONE stable pure function from the M2-owned organizer —
// buildRecordingSourceBlock — read-only, to keep every generated note traceable
// back to its source recording (Roadmap 可追溯率 = 100%).

import { getClient } from '../../llm/LLMFactory'
import { LLMChatOptions, LLMClient } from '../../llm/LLMClient'
import { Note, Todo } from '../../../models/Note'
import { DataService } from '../../DataService'
import { RecordingRepository } from '../RecordingRepository'
import { buildRecordingSourceBlock } from '../RecordingOrganizer'
import {
  OrganizationResult,
  OrganizationTemplate,
  OrganizationTemplateId,
  TodoSuggestion,
  createOrganizationResult,
  createTodoSuggestion
} from '../../../models/RecordingOrganization'
import { buildOrganizationMessages, findTemplate } from './OrganizationTemplates'
import { ParsedOrganization, buildNoteBody, parseOrganizationResponse } from './OrganizationResultParser'

const MODEL: string = 'deepseek-v4-flash'
const READ_TIMEOUT: number = 120000
const CONNECT_TIMEOUT: number = 60000

/** Narrow write surfaces so the orchestrator is testable without a real device
 *  context and stays decoupled from concrete storage. */
export interface OrganizeNoteWriter {
  saveNote(note: Note): Promise<void>
}

export interface OrganizeTodoWriter {
  saveTodo(todo: Todo): Promise<void>
}

/** Optional link-back so a saved note is traceable in the recording repository.
 *  Injected (not required) because the RDB repository is owned by the M2 work. */
export interface OrganizeNoteLinker {
  linkNote(recordingId: string, noteId: string): Promise<void>
}

class DataServiceNoteWriter implements OrganizeNoteWriter {
  async saveNote(note: Note): Promise<void> {
    await DataService.getInstance().saveNote(note)
  }
}

class DataServiceTodoWriter implements OrganizeTodoWriter {
  async saveTodo(todo: Todo): Promise<void> {
    await DataService.getInstance().saveTodo(todo)
  }
}

class RepositoryNoteLinker implements OrganizeNoteLinker {
  private readonly repository: RecordingRepository

  constructor(repository: RecordingRepository) {
    this.repository = repository
  }

  async linkNote(recordingId: string, noteId: string): Promise<void> {
    await this.repository.linkNote(recordingId, noteId)
  }
}

export interface OrganizeRequest {
  recordingId: string
  recordingTitle: string
  transcriptText: string
  templateId: OrganizationTemplateId
}

/** Result of confirming todos: the count actually written and the updated
 *  result (with matching suggestions marked confirmed). */
export interface ConfirmTodosOutcome {
  written: number
  result: OrganizationResult
}

export class RecordingOrganizeService {
  private readonly client: LLMClient
  private readonly noteWriter: OrganizeNoteWriter
  private readonly todoWriter: OrganizeTodoWriter
  private readonly noteLinker: OrganizeNoteLinker | null
  private idSeq: number = 0

  private constructor(
    client: LLMClient,
    noteWriter: OrganizeNoteWriter,
    todoWriter: OrganizeTodoWriter,
    noteLinker: OrganizeNoteLinker | null
  ) {
    this.client = client
    this.noteWriter = noteWriter
    this.todoWriter = todoWriter
    this.noteLinker = noteLinker
  }

  static createDefault(noteLinker: OrganizeNoteLinker | null = null): RecordingOrganizeService {
    return new RecordingOrganizeService(
      getClient(),
      new DataServiceNoteWriter(),
      new DataServiceTodoWriter(),
      noteLinker
    )
  }

  /** Build against an existing RecordingRepository so saved notes link back to
   *  their source recording. The repository stays owned by the M2 work. */
  static createWithRepository(repository: RecordingRepository): RecordingOrganizeService {
    return new RecordingOrganizeService(
      getClient(),
      new DataServiceNoteWriter(),
      new DataServiceTodoWriter(),
      new RepositoryNoteLinker(repository)
    )
  }

  static createForTest(
    client: LLMClient,
    noteWriter: OrganizeNoteWriter,
    todoWriter: OrganizeTodoWriter,
    noteLinker: OrganizeNoteLinker | null = null
  ): RecordingOrganizeService {
    return new RecordingOrganizeService(client, noteWriter, todoWriter, noteLinker)
  }

  private nextId(prefix: string): string {
    this.idSeq += 1
    return `${prefix}-${Date.now()}-${this.idSeq}`
  }

  /**
   * Organize a transcript into a structured result. Does NOT save a note or any
   * todos — it only produces the result (with unconfirmed todo suggestions) so
   * the UI can let the user review, edit the note, and confirm todos explicitly.
   */
  async organize(request: OrganizeRequest): Promise<OrganizationResult> {
    const transcript: string = request.transcriptText.trim()
    if (transcript.length === 0) {
      throw new Error('转写内容为空，无法整理')
    }

    const template: OrganizationTemplate = findTemplate(request.templateId)
    const responseText: string = await this.client.chat(
      buildOrganizationMessages(template, request.recordingTitle, transcript),
      this.chatOptions()
    )

    const parsed: ParsedOrganization = parseOrganizationResponse(responseText, request.recordingTitle)
    const result: OrganizationResult = createOrganizationResult(
      this.nextId('org'),
      request.recordingId,
      request.recordingTitle,
      template,
      Date.now()
    )
    result.title = parsed.title
    result.summary = parsed.summary
    result.decisions = parsed.decisions
    result.openQuestions = parsed.openQuestions
    result.noteBody = buildNoteBody(parsed)
    result.todoSuggestions = parsed.todos.map(
      (text: string) => createTodoSuggestion(this.nextId('todo'), text)
    )
    return result
  }

  /**
   * Persist the organized result as a note. Prepends the recording source block
   * so the note stays traceable to its recording, then links it in the recording
   * repository when a linker is available. Returns the saved Note.
   */
  async saveAsNote(result: OrganizationResult): Promise<Note> {
    const sourceBlock: string = buildRecordingSourceBlock({
      recordingId: result.recordingId,
      recordingTitle: result.recordingTitle
    })
    const bodyParts: string[] = [sourceBlock, result.noteBody.trim()].filter(
      (part: string) => part.length > 0
    )
    const noteTitle: string = result.title.trim().length > 0
      ? result.title.trim()
      : (result.recordingTitle.trim().length > 0 ? result.recordingTitle.trim() : '录音整理')
    const note: Note = new Note(noteTitle, bodyParts.join('\n\n'))

    await this.noteWriter.saveNote(note)
    if (this.noteLinker) {
      await this.noteLinker.linkNote(result.recordingId, note.id)
    }
    result.savedNoteId = note.id
    return note
  }

  /**
   * Write ONLY the user-confirmed todo suggestions into the real todo system.
   * This is the confirmation gate required by the Roadmap: nothing reaches the
   * todo store until the user has explicitly confirmed each suggestion.
   */
  async confirmTodos(result: OrganizationResult, confirmedIds: string[]): Promise<ConfirmTodosOutcome> {
    const idSet: Set<string> = new Set<string>(confirmedIds)
    let written: number = 0

    for (const suggestion of result.todoSuggestions) {
      if (!idSet.has(suggestion.id)) {
        continue
      }
      if (suggestion.title.trim().length === 0) {
        continue
      }
      const todo: Todo = new Todo(suggestion.title.trim(), this.buildTodoDescription(result, suggestion))
      await this.todoWriter.saveTodo(todo)
      suggestion.confirmed = true
      written += 1
    }

    return { written, result }
  }

  private buildTodoDescription(result: OrganizationResult, suggestion: TodoSuggestion): string {
    const parts: string[] = []
    if (suggestion.detail.trim().length > 0) {
      parts.push(suggestion.detail.trim())
    }
    parts.push(`来自录音整理：${result.recordingTitle.trim().length > 0 ? result.recordingTitle.trim() : '未命名录音'}`)
    return parts.join('\n')
  }

  private chatOptions(): LLMChatOptions {
    return {
      model: MODEL,
      temperature: 0.5,
      readTimeout: READ_TIMEOUT,
      connectTimeout: CONNECT_TIMEOUT
    }
  }
}
