import { Recording } from '../../models/Recording'

export interface RecordingRepository {
  saveRecording(recording: Recording): Promise<void>
  getRecording(id: string): Promise<Recording | null>
  listRecordings(): Promise<Recording[]>
  linkNote(recordingId: string, noteId: string): Promise<void>
  listLinkedNoteIds(recordingId: string): Promise<string[]>
  listRecordingIdsForNote(noteId: string): Promise<string[]>
}

function cloneRecording(recording: Recording): Recording {
  return {
    id: recording.id,
    title: recording.title,
    audioPath: recording.audioPath,
    transcriptText: recording.transcriptText,
    durationMs: recording.durationMs,
    state: recording.state,
    transcriptionSource: recording.transcriptionSource,
    transcriptionStatus: recording.transcriptionStatus,
    createdAt: recording.createdAt,
    updatedAt: recording.updatedAt,
    lastError: recording.lastError,
    latestNoteId: recording.latestNoteId
  }
}

function appendUnique(values: string[], value: string): string[] {
  if (values.includes(value)) {
    return [...values]
  }
  return [...values, value]
}

class InMemoryRecordingRepository implements RecordingRepository {
  private readonly recordings: Map<string, Recording> = new Map<string, Recording>()
  private readonly noteLinksByRecording: Map<string, string[]> = new Map<string, string[]>()
  private readonly recordingLinksByNote: Map<string, string[]> = new Map<string, string[]>()

  async saveRecording(recording: Recording): Promise<void> {
    this.recordings.set(recording.id, cloneRecording(recording))
  }

  async getRecording(id: string): Promise<Recording | null> {
    const recording: Recording | undefined = this.recordings.get(id)
    return recording ? cloneRecording(recording) : null
  }

  async listRecordings(): Promise<Recording[]> {
    const recordings: Recording[] = Array.from(this.recordings.values()).map((recording: Recording) => {
      return cloneRecording(recording)
    })
    recordings.sort((left: Recording, right: Recording) => right.updatedAt - left.updatedAt)
    return recordings
  }

  async linkNote(recordingId: string, noteId: string): Promise<void> {
    const noteLinks: string[] = this.noteLinksByRecording.get(recordingId) ?? []
    const recordingLinks: string[] = this.recordingLinksByNote.get(noteId) ?? []
    this.noteLinksByRecording.set(recordingId, appendUnique(noteLinks, noteId))
    this.recordingLinksByNote.set(noteId, appendUnique(recordingLinks, recordingId))

    const recording: Recording | undefined = this.recordings.get(recordingId)
    if (recording !== undefined) {
      const nextRecording: Recording = cloneRecording(recording)
      nextRecording.latestNoteId = noteId
      nextRecording.updatedAt = Date.now()
      this.recordings.set(recordingId, nextRecording)
    }
  }

  async listLinkedNoteIds(recordingId: string): Promise<string[]> {
    return [...(this.noteLinksByRecording.get(recordingId) ?? [])]
  }

  async listRecordingIdsForNote(noteId: string): Promise<string[]> {
    return [...(this.recordingLinksByNote.get(noteId) ?? [])]
  }
}

export function createInMemoryRecordingRepository(): RecordingRepository {
  return new InMemoryRecordingRepository()
}
