import { VoiceRecognitionResultPayload } from './VoiceTranscriptReducer'

export interface VoiceRecognitionListener {
  onResult(result: VoiceRecognitionResultPayload): void
  onError?(error: Error): void
  onComplete?(): void
}

export interface VoiceRecognitionBackend {
  start(listener: VoiceRecognitionListener): Promise<void>
  stop(): Promise<void>
  cancel(): Promise<void>
  shutdown(): Promise<void>
}

export type VoiceDictationState = 'idle' | 'starting' | 'recording' | 'stopping' | 'finished' | 'error'

export interface VoiceDictationCallbacks {
  onPartial?: (text: string) => void
  onFinal?: (text: string) => void
  onStateChange?: (state: VoiceDictationState) => void
  onError?: (message: string) => void
}
