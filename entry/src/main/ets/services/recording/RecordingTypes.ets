export type RecordingLifecycleState =
  | 'draft'
  | 'recording'
  | 'pendingTranscription'
  | 'transcriptionFailed'
  | 'ready'
  | 'organizationFailed'

export interface RecordingTranscriptResultPayload {
  isFinal: boolean
  isLast: boolean
  result: string
}

export interface RecordingTranscriptState {
  committedSegments: string[]
  partialText: string
  status: RecordingLifecycleState
}

export interface RecordingRecognizerListener {
  onResult(result: RecordingTranscriptResultPayload): void
  onError?(error: Error): void
  onComplete?(): void
}

export interface StreamingRecordingRecognizerBackend {
  start(listener: RecordingRecognizerListener): Promise<void>
  writeAudio(buffer: ArrayBuffer): Promise<void>
  stop(): Promise<void>
  cancel(): Promise<void>
  shutdown(): Promise<void>
}

export interface RecordingAudioCapturer {
  start(onAudioData: (buffer: ArrayBuffer) => void | Promise<void>): Promise<void>
  stop(): Promise<void>
  release(): Promise<void>
}

export interface RecordingAudioFileWriter {
  getFilePath(): string
  getByteLength(): number
  getDurationMs(): number
  append(buffer: ArrayBuffer): void
  finalize(): void
  discard(): void
}

export interface RecordingSessionCallbacks {
  onPartial?: (text: string) => void
  onStateChange?: (state: RecordingLifecycleState) => void
  onError?: (message: string) => void
}

export interface RecordingSessionSummary {
  recordingId: string
  transcriptText: string
  audioPath: string
  durationMs: number
  state: RecordingLifecycleState
  lastError: string
}
