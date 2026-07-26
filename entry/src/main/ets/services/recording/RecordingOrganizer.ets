import { Note } from '../../models/Note'
import { AIService, StructuredNoteDraft } from '../AIService'
import { DataService } from '../DataService'
import { RecordingRepository } from './RecordingRepository'

export interface RecordingSourceLink {
  recordingId: string
  recordingTitle: string
}

export interface CreateRecordingNoteParams {
  recordingId: string
  title: string
  transcriptText: string
  requirement?: string
}

export interface RecordingOrganizerNoteStore {
  saveNote(note: Note): Promise<void>
}

const SOURCE_BLOCK_START: string = '<recording-source>'
const SOURCE_BLOCK_END: string = '</recording-source>'

class DataServiceNoteStore implements RecordingOrganizerNoteStore {
  async saveNote(note: Note): Promise<void> {
    await DataService.getInstance().saveNote(note)
  }
}

function normalizeLineValue(line: string, prefix: string): string {
  if (!line.startsWith(prefix)) {
    return ''
  }
  return line.slice(prefix.length).trim()
}

export function buildRecordingSourceBlock(sourceLink: RecordingSourceLink): string {
  return [
    SOURCE_BLOCK_START,
    `recordingId: ${sourceLink.recordingId}`,
    `recordingTitle: ${sourceLink.recordingTitle}`,
    SOURCE_BLOCK_END
  ].join('\n')
}

export function parseRecordingSourceBlock(content: string): RecordingSourceLink | null {
  const startIndex: number = content.indexOf(SOURCE_BLOCK_START)
  const endIndex: number = content.indexOf(SOURCE_BLOCK_END)
  if (startIndex < 0 || endIndex < startIndex) {
    return null
  }

  const block: string = content
    .slice(startIndex + SOURCE_BLOCK_START.length, endIndex)
    .trim()
  const lines: string[] = block.split('\n').map((line: string) => line.trim())
  const recordingId: string = normalizeLineValue(lines.find((line: string) => line.startsWith('recordingId:')) ?? '', 'recordingId:')
  const recordingTitle: string = normalizeLineValue(lines.find((line: string) => line.startsWith('recordingTitle:')) ?? '', 'recordingTitle:')

  if (recordingId.length === 0) {
    return null
  }

  return {
    recordingId,
    recordingTitle
  }
}

export function stripRecordingSourceBlock(content: string): string {
  const startIndex: number = content.indexOf(SOURCE_BLOCK_START)
  const endIndex: number = content.indexOf(SOURCE_BLOCK_END)
  if (startIndex < 0 || endIndex < startIndex) {
    return content
  }

  const stripped: string =
    content.slice(0, startIndex) +
    content.slice(endIndex + SOURCE_BLOCK_END.length)
  return stripped.trim()
}

export class RecordingOrganizer {
  private readonly aiService: AIService
  private readonly recordingRepository: RecordingRepository
  private readonly noteStore: RecordingOrganizerNoteStore

  private constructor(
    aiService: AIService,
    recordingRepository: RecordingRepository,
    noteStore: RecordingOrganizerNoteStore
  ) {
    this.aiService = aiService
    this.recordingRepository = recordingRepository
    this.noteStore = noteStore
  }

  static createDefault(): RecordingOrganizer {
    return new RecordingOrganizer(
      AIService.getInstance(),
      DataService.getInstance().getRecordingRepository(),
      new DataServiceNoteStore()
    )
  }

  static createForTest(
    aiService: AIService,
    recordingRepository: RecordingRepository,
    noteStore: RecordingOrganizerNoteStore
  ): RecordingOrganizer {
    return new RecordingOrganizer(aiService, recordingRepository, noteStore)
  }

  async createTranscriptNoteFromRecording(params: CreateRecordingNoteParams): Promise<Note> {
    const transcriptText: string = params.transcriptText.trim()
    if (transcriptText.length === 0) {
      throw new Error('转写内容为空，无法保存原文笔记')
    }

    const noteTitle: string = params.title.trim().length > 0 ? params.title.trim() : '录音转写'
    return this.saveLinkedRecordingNote(params.recordingId, params.title, noteTitle, transcriptText)
  }

  async createNoteFromRecording(params: CreateRecordingNoteParams): Promise<Note> {
    const structuredNote: StructuredNoteDraft = await this.aiService.generateStructuredNoteFromTranscript(
      params.title,
      params.transcriptText,
      params.requirement ?? ''
    )
    const noteTitle: string = structuredNote.title.trim().length > 0 ? structuredNote.title.trim() : params.title
    return this.saveLinkedRecordingNote(
      params.recordingId,
      params.title,
      noteTitle,
      structuredNote.content.trim()
    )
  }

  private async saveLinkedRecordingNote(
    recordingId: string,
    recordingTitle: string,
    noteTitle: string,
    noteBody: string
  ): Promise<Note> {
    const sourceBlock: string = buildRecordingSourceBlock({
      recordingId,
      recordingTitle
    })
    const noteContent: string = [sourceBlock, noteBody.trim()]
      .filter((part: string) => part.length > 0)
      .join('\n\n')
    const note: Note = new Note(
      noteTitle.trim().length > 0 ? noteTitle.trim() : recordingTitle.trim(),
      noteContent
    )

    await this.noteStore.saveNote(note)
    await this.recordingRepository.linkNote(recordingId, note.id)
    return note
  }
}
