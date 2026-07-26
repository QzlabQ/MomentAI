import { RecordingLifecycleState } from '../services/recording/RecordingTypes'

export type RecordingTranscriptionSource = 'cloudRealtime' | 'deviceFallback'
export type RecordingTranscriptionStatus = 'idle' | 'streaming' | 'ready' | 'failed'

export interface Recording {
  id: string
  title: string
  audioPath: string
  transcriptText: string
  durationMs: number
  state: RecordingLifecycleState
  transcriptionSource: RecordingTranscriptionSource
  transcriptionStatus: RecordingTranscriptionStatus
  createdAt: number
  updatedAt: number
  lastError: string
  latestNoteId: string
}

export function createRecording(
  id: string,
  title: string,
  audioPath: string,
  state: RecordingLifecycleState = 'draft'
): Recording {
  const now: number = Date.now()
  return {
    id,
    title,
    audioPath,
    transcriptText: '',
    durationMs: 0,
    state,
    transcriptionSource: 'cloudRealtime',
    transcriptionStatus: 'idle',
    createdAt: now,
    updatedAt: now,
    lastError: '',
    latestNoteId: ''
  }
}
