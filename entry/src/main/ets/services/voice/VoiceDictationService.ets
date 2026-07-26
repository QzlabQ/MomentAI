import { parseVoiceCommand, VoiceCommandParseResult } from './VoiceCommandParser'
import {
  applyVoiceRecognitionResult,
  createVoiceTranscriptState,
  finalizeVoiceTranscript,
  getVoiceTranscriptText,
  VoiceRecognitionResultPayload,
  VoiceTranscriptState
} from './VoiceTranscriptReducer'
import { SpeechRecognizerBackend } from './SpeechRecognizerBackend'
import {
  VoiceDictationCallbacks,
  VoiceDictationState,
  VoiceRecognitionBackend,
  VoiceRecognitionListener
} from './VoiceRecognitionTypes'

export interface VoiceDictationResult {
  text: string
  command?: VoiceCommandParseResult
}

export class VoiceDictationService implements VoiceRecognitionListener {
  private readonly backend: VoiceRecognitionBackend
  private callbacks: VoiceDictationCallbacks = {}
  private transcriptState: VoiceTranscriptState = createVoiceTranscriptState()
  private state: VoiceDictationState = 'idle'
  private started: boolean = false

  constructor(backend?: VoiceRecognitionBackend) {
    this.backend = backend ?? new SpeechRecognizerBackend()
  }

  static createForTest(backend: VoiceRecognitionBackend): VoiceDictationService {
    return new VoiceDictationService(backend)
  }

  async start(callbacks: VoiceDictationCallbacks): Promise<void> {
    if (this.started) {
      return
    }

    this.callbacks = callbacks
    this.transcriptState = createVoiceTranscriptState()
    this.setState('starting')

    try {
      await this.backend.start(this)

      this.started = true
      this.setState('recording')
    } catch (error) {
      this.setState('error')
      this.started = false
      this.transcriptState = createVoiceTranscriptState()
      const message: string = error instanceof Error ? error.message : '语音识别启动失败'
      this.callbacks.onError?.(message)
      throw new Error(message)
    }
  }

  async stop(): Promise<VoiceDictationResult> {
    if (this.started) {
      this.setState('stopping')
      await this.backend.stop()
      this.started = false
    }

    this.transcriptState = finalizeVoiceTranscript(this.transcriptState)
    const text: string = getVoiceTranscriptText(this.transcriptState)
    const command: VoiceCommandParseResult = parseVoiceCommand(text)

    this.setState('finished')
    return {
      text,
      command: command.kind === 'todo' ? command : undefined
    }
  }

  async cancel(): Promise<void> {
    if (this.started) {
      await this.backend.cancel()
      this.started = false
    }

    this.transcriptState = createVoiceTranscriptState()
    this.setState('idle')
  }

  async shutdown(): Promise<void> {
    await this.backend.shutdown()
    this.started = false
    this.transcriptState = createVoiceTranscriptState()
    this.setState('idle')
  }

  getText(): string {
    return getVoiceTranscriptText(this.transcriptState)
  }

  getState(): VoiceDictationState {
    return this.state
  }

  onResult(result: VoiceRecognitionResultPayload): void {
    this.transcriptState = applyVoiceRecognitionResult(this.transcriptState, result)
    const currentText: string = getVoiceTranscriptText(this.transcriptState)
    this.callbacks.onPartial?.(currentText)
    if (result.isFinal) {
      this.callbacks.onFinal?.(currentText)
      if (result.isLast) {
        this.transcriptState = finalizeVoiceTranscript(this.transcriptState)
      }
    }
  }

  onError(error: Error): void {
    this.setState('error')
    this.callbacks.onError?.(error.message)
  }

  onComplete(): void {
    this.transcriptState = finalizeVoiceTranscript(this.transcriptState)
  }

  private setState(state: VoiceDictationState): void {
    this.state = state
    this.callbacks.onStateChange?.(state)
  }
}
