import { speechRecognizer } from '@kit.CoreSpeechKit'
import {
  RecordingRecognizerListener,
  RecordingTranscriptResultPayload,
  StreamingRecordingRecognizerBackend
} from './RecordingTypes'

const STREAM_CHUNK_20MS: number = 640
const STREAM_CHUNK_40MS: number = 1280
const STREAM_CHUNK_20MS_DURATION_MS: number = 20
const STREAM_CHUNK_40MS_DURATION_MS: number = 40
const DEFAULT_SESSION_AUDIO_LIMIT_MS: number = 58000

type CompletedSessionKind = 'rollover' | 'finalStop' | 'canceled'
type FinishableSessionKind = 'rollover' | 'finalStop'

export interface StreamingSpeechRecognizerBackendOptions {
  sessionAudioLimitMs?: number
}

export interface StreamingSpeechRecognizerBackendEngine {
  setListener(listener: speechRecognizer.RecognitionListener): void
  startListening(params: speechRecognizer.StartParams): void
  writeAudio(sessionId: string, audio: Uint8Array): void
  finish(sessionId: string): void
  cancel(sessionId: string): void
  shutdown(): void
}

export interface StreamingSpeechRecognizerBackendDependencies {
  createEngine(params: speechRecognizer.CreateEngineParams): Promise<StreamingSpeechRecognizerBackendEngine>
  nowMs(): number
  sleep(ms: number): Promise<void>
}

class DefaultStreamingSpeechRecognizerBackendDependencies implements StreamingSpeechRecognizerBackendDependencies {
  async createEngine(
    params: speechRecognizer.CreateEngineParams
  ): Promise<StreamingSpeechRecognizerBackendEngine> {
    return await speechRecognizer.createEngine(params)
  }

  nowMs(): number {
    return Date.now()
  }

  async sleep(ms: number): Promise<void> {
    if (ms <= 0) {
      return
    }
    await new Promise<void>((resolve: () => void) => {
      setTimeout(() => resolve(), ms)
    })
  }
}

function createSessionId(): string {
  const timestamp: string = Math.abs(Date.now()).toString(36)
  const randomSuffix: string = Math.abs(Math.floor(Math.random() * 1679616)).toString(36).padStart(4, '0')
  return `${timestamp}${randomSuffix}`.slice(-12)
}

function concatBytes(left: Uint8Array, right: Uint8Array): Uint8Array {
  const merged: Uint8Array = new Uint8Array(left.byteLength + right.byteLength)
  merged.set(left, 0)
  merged.set(right, left.byteLength)
  return merged
}

function getChunkDurationMs(byteLength: number): number {
  return byteLength <= STREAM_CHUNK_20MS
    ? STREAM_CHUNK_20MS_DURATION_MS
    : STREAM_CHUNK_40MS_DURATION_MS
}

function normalizeSessionAudioLimitMs(value: number | undefined): number {
  if (value === undefined || value < STREAM_CHUNK_20MS_DURATION_MS) {
    return DEFAULT_SESSION_AUDIO_LIMIT_MS
  }
  return Math.floor(value)
}

function toError(error: Object | undefined, fallback: string): Error {
  if (error instanceof Error) {
    return error
  }
  return new Error(fallback)
}

export class StreamingSpeechRecognizerBackend implements StreamingRecordingRecognizerBackend {
  private readonly dependencies: StreamingSpeechRecognizerBackendDependencies
  private readonly sessionAudioLimitMs: number
  private engine: StreamingSpeechRecognizerBackendEngine | null = null
  private listener: RecordingRecognizerListener | null = null
  private pendingBytes: Uint8Array = new Uint8Array(0)
  private activeSessionId: string = ''
  private activeSessionAudioDurationMs: number = 0
  private nextChunkWriteAtMs: number = 0
  private acceptingAudio: boolean = false
  private completedSessions: Map<string, CompletedSessionKind> = new Map()
  private operationChain: Promise<void> = Promise.resolve()

  constructor(
    dependencies: StreamingSpeechRecognizerBackendDependencies = new DefaultStreamingSpeechRecognizerBackendDependencies(),
    options: StreamingSpeechRecognizerBackendOptions = {}
  ) {
    this.dependencies = dependencies
    this.sessionAudioLimitMs = normalizeSessionAudioLimitMs(options.sessionAudioLimitMs)
  }

  static createForTest(
    dependencies: StreamingSpeechRecognizerBackendDependencies,
    options: StreamingSpeechRecognizerBackendOptions = {}
  ): StreamingSpeechRecognizerBackend {
    return new StreamingSpeechRecognizerBackend(dependencies, options)
  }

  async start(listener: RecordingRecognizerListener): Promise<void> {
    await this.enqueueOperation(async (): Promise<void> => {
      this.listener = listener
      this.pendingBytes = new Uint8Array(0)
      this.activeSessionId = ''
      this.activeSessionAudioDurationMs = 0
      this.nextChunkWriteAtMs = this.dependencies.nowMs()
      this.acceptingAudio = true
      this.completedSessions.clear()

      try {
        await this.initializeEngine()
        this.startNewSession()
      } catch (error) {
        this.acceptingAudio = false
        this.pendingBytes = new Uint8Array(0)
        this.activeSessionId = ''
        this.activeSessionAudioDurationMs = 0
        this.nextChunkWriteAtMs = 0
        throw toError(error as Object, 'Failed to start streaming speech recognizer')
      }
    })
  }

  async writeAudio(buffer: ArrayBuffer): Promise<void> {
    const audioBytes: Uint8Array = new Uint8Array(buffer.slice(0))
    await this.enqueueOperation(async (): Promise<void> => {
      if (!this.acceptingAudio || this.engine === null || this.activeSessionId.length === 0) {
        return
      }

      this.pendingBytes = concatBytes(this.pendingBytes, audioBytes)
      await this.flushPendingChunks(false)
    })
  }

  async stop(): Promise<void> {
    await this.enqueueOperation(async (): Promise<void> => {
      this.acceptingAudio = false
      await this.flushPendingChunks(true)
      this.finishActiveSession('finalStop')
    })
  }

  async cancel(): Promise<void> {
    await this.enqueueOperation(async (): Promise<void> => {
      this.acceptingAudio = false
      this.pendingBytes = new Uint8Array(0)
      this.cancelActiveSession()
    })
  }

  async shutdown(): Promise<void> {
    await this.enqueueOperation(async (): Promise<void> => {
      this.acceptingAudio = false
      this.pendingBytes = new Uint8Array(0)
      this.activeSessionId = ''
      this.activeSessionAudioDurationMs = 0
      this.nextChunkWriteAtMs = 0
      this.completedSessions.clear()
      this.engine?.shutdown()
      this.engine = null
      this.listener = null
    })
  }

  private async enqueueOperation(operation: () => Promise<void>): Promise<void> {
    const nextOperation: Promise<void> = this.operationChain.then(() => operation())
    this.operationChain = nextOperation.catch((_error: Object) => {})
    await nextOperation
  }

  private async initializeEngine(): Promise<void> {
    if (this.engine !== null) {
      this.engine.shutdown()
      this.engine = null
    }

    this.engine = await this.dependencies.createEngine({
      language: 'zh-CN',
      online: 1,
      extraParams: {
        locate: 'CN',
        recognizerMode: 'long'
      }
    })
    this.engine.setListener(this.createRecognitionListener())
  }

  private createRecognitionListener(): speechRecognizer.RecognitionListener {
    return {
      onStart: (_sessionId: string, _eventMessage: string) => {},
      onEvent: (_sessionId: string, _eventCode: number, _eventMessage: string) => {},
      onResult: (sessionId: string, result: speechRecognizer.SpeechRecognitionResult) => {
        if (this.shouldIgnoreSessionResult(sessionId)) {
          return
        }

        const payload: RecordingTranscriptResultPayload = {
          isFinal: result.isFinal,
          isLast: result.isLast && this.completedSessions.get(sessionId) === 'finalStop',
          result: result.result
        }
        this.listener?.onResult(payload)
      },
      onComplete: (sessionId: string, _eventMessage: string) => {
        const sessionKind: CompletedSessionKind | undefined = this.completedSessions.get(sessionId)
        this.completedSessions.delete(sessionId)
        if (sessionKind === 'finalStop') {
          this.listener?.onComplete?.()
        }
      },
      onError: (sessionId: string, errorCode: number, errorMessage: string) => {
        if (this.completedSessions.get(sessionId) === 'canceled') {
          this.completedSessions.delete(sessionId)
          return
        }

        this.completedSessions.delete(sessionId)
        this.listener?.onError?.(new Error(`${errorCode}: ${errorMessage}`))
      }
    }
  }

  private shouldIgnoreSessionResult(sessionId: string): boolean {
    return this.completedSessions.get(sessionId) === 'canceled'
  }

  private startNewSession(): void {
    if (this.engine === null) {
      return
    }

    const sessionId: string = createSessionId()
    this.activeSessionId = sessionId
    this.activeSessionAudioDurationMs = 0
    this.engine.startListening({
      sessionId,
      audioInfo: {
        audioType: 'pcm',
        sampleRate: 16000,
        soundChannel: 1,
        sampleBit: 16
      },
      extraParams: {
        recognitionMode: 1,
        maxAudioDuration: this.sessionAudioLimitMs,
        recognizerOption: {
          enablePartialResult: true
        }
      }
    })
  }

  private async flushPendingChunks(forceFlushTail: boolean): Promise<void> {
    while (this.pendingBytes.byteLength >= STREAM_CHUNK_20MS) {
      const chunkSize: number = this.pendingBytes.byteLength >= STREAM_CHUNK_40MS
        ? STREAM_CHUNK_40MS
        : STREAM_CHUNK_20MS
      await this.sendChunk(this.pendingBytes.slice(0, chunkSize))
      this.pendingBytes = this.pendingBytes.slice(chunkSize)
    }

    if (!forceFlushTail || this.pendingBytes.byteLength === 0) {
      return
    }

    const paddedChunkSize: number = this.pendingBytes.byteLength <= STREAM_CHUNK_20MS
      ? STREAM_CHUNK_20MS
      : STREAM_CHUNK_40MS
    const chunk: Uint8Array = new Uint8Array(paddedChunkSize)
    chunk.set(this.pendingBytes, 0)
    this.pendingBytes = new Uint8Array(0)
    await this.sendChunk(chunk)
  }

  private async sendChunk(chunk: Uint8Array): Promise<void> {
    if (this.engine === null || this.activeSessionId.length === 0) {
      return
    }

    const chunkDurationMs: number = getChunkDurationMs(chunk.byteLength)
    if (this.activeSessionAudioDurationMs + chunkDurationMs > this.sessionAudioLimitMs) {
      this.finishActiveSession('rollover')
      this.startNewSession()
    }

    if (this.engine === null || this.activeSessionId.length === 0) {
      return
    }

    const nowMs: number = this.dependencies.nowMs()
    const waitMs: number = this.nextChunkWriteAtMs - nowMs
    if (waitMs > 0) {
      await this.dependencies.sleep(waitMs)
    }

    const writeStartedAtMs: number = this.dependencies.nowMs()
    this.engine.writeAudio(this.activeSessionId, chunk)
    const writeBaseTimeMs: number = writeStartedAtMs > this.nextChunkWriteAtMs
      ? writeStartedAtMs
      : this.nextChunkWriteAtMs
    this.nextChunkWriteAtMs = writeBaseTimeMs + chunkDurationMs
    this.activeSessionAudioDurationMs += chunkDurationMs
  }

  private finishActiveSession(sessionKind: FinishableSessionKind): void {
    if (this.engine === null || this.activeSessionId.length === 0) {
      return
    }

    const sessionId: string = this.activeSessionId
    this.completedSessions.set(sessionId, sessionKind)
    this.activeSessionId = ''
    this.activeSessionAudioDurationMs = 0
    this.engine.finish(sessionId)
  }

  private cancelActiveSession(): void {
    if (this.engine === null || this.activeSessionId.length === 0) {
      return
    }

    const sessionId: string = this.activeSessionId
    this.completedSessions.set(sessionId, 'canceled')
    this.activeSessionId = ''
    this.activeSessionAudioDurationMs = 0
    this.engine.cancel(sessionId)
  }
}
