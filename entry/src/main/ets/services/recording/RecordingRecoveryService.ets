import { Note } from '../../models/Note'
import { Recording } from '../../models/Recording'
import { RecordingRepository } from './RecordingRepository'

const SOURCE_BLOCK_START: string = '<recording-source>'
const SOURCE_BLOCK_END: string = '</recording-source>'

interface RecordingSourceLink {
  recordingId: string
  recordingTitle: string
}

export interface RecordingRecoverySummary {
  linkedFromLatestNote: number
  linkedFromSourceBlock: number
  normalizedRecordings: number
}

function normalizeLineValue(line: string, prefix: string): string {
  if (!line.startsWith(prefix)) {
    return ''
  }
  return line.slice(prefix.length).trim()
}

function parseRecordingSourceBlock(content: string): RecordingSourceLink | null {
  const startIndex: number = content.indexOf(SOURCE_BLOCK_START)
  const endIndex: number = content.indexOf(SOURCE_BLOCK_END)
  if (startIndex < 0 || endIndex < startIndex) {
    return null
  }

  const block: string = content
    .slice(startIndex + SOURCE_BLOCK_START.length, endIndex)
    .trim()
  const lines: string[] = block.split('\n').map((line: string) => line.trim())
  const recordingId: string = normalizeLineValue(
    lines.find((line: string) => line.startsWith('recordingId:')) ?? '',
    'recordingId:'
  )
  const recordingTitle: string = normalizeLineValue(
    lines.find((line: string) => line.startsWith('recordingTitle:')) ?? '',
    'recordingTitle:'
  )

  if (recordingId.length === 0) {
    return null
  }

  return {
    recordingId,
    recordingTitle
  }
}

function shouldNormalizeRecording(recording: Recording): boolean {
  const hasTranscript: boolean = recording.transcriptText.trim().length > 0
  const isMarkedFailed: boolean =
    recording.state === 'transcriptionFailed' || recording.transcriptionStatus === 'failed'
  return hasTranscript && isMarkedFailed
}

export class RecordingRecoveryService {
  private readonly repository: RecordingRepository
  private readonly noteLoader: () => Promise<Note[]>

  constructor(repository: RecordingRepository, noteLoader: () => Promise<Note[]>) {
    this.repository = repository
    this.noteLoader = noteLoader
  }

  async recover(): Promise<RecordingRecoverySummary> {
    const latestNoteLinks: Set<string> = new Set<string>()
    const sourceBlockLinks: Set<string> = new Set<string>()
    let normalizedRecordings: number = 0

    const recordings: Recording[] = await this.repository.listRecordings()
    for (const recording of recordings) {
      if (recording.latestNoteId.trim().length > 0) {
        const linkKey: string = `${recording.id}:${recording.latestNoteId}`
        if (!latestNoteLinks.has(linkKey)) {
          await this.repository.linkNote(recording.id, recording.latestNoteId)
          latestNoteLinks.add(linkKey)
        }
      }

      if (shouldNormalizeRecording(recording)) {
        const normalized: Recording = {
          id: recording.id,
          title: recording.title,
          audioPath: recording.audioPath,
          transcriptText: recording.transcriptText,
          durationMs: recording.durationMs,
          state: 'ready',
          transcriptionSource: recording.transcriptionSource,
          transcriptionStatus: 'ready',
          createdAt: recording.createdAt,
          updatedAt: Date.now(),
          lastError: '',
          latestNoteId: recording.latestNoteId
        }
        await this.repository.saveRecording(normalized)
        normalizedRecordings += 1
      }
    }

    const notes: Note[] = await this.noteLoader()
    for (const note of notes) {
      const sourceLink: RecordingSourceLink | null = parseRecordingSourceBlock(note.content)
      if (sourceLink === null) {
        continue
      }

      const linkKey: string = `${sourceLink.recordingId}:${note.id}`
      if (sourceBlockLinks.has(linkKey)) {
        continue
      }

      await this.repository.linkNote(sourceLink.recordingId, note.id)
      sourceBlockLinks.add(linkKey)
    }

    return {
      linkedFromLatestNote: latestNoteLinks.size,
      linkedFromSourceBlock: sourceBlockLinks.size,
      normalizedRecordings
    }
  }
}
