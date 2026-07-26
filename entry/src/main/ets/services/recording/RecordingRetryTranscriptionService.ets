import { fileIo as fs } from '@kit.CoreFileKit'
import { Recording } from '../../models/Recording'
import { RecordingRepository } from './RecordingRepository'
import {
  applyRecordingTranscriptResult,
  createRecordingTranscriptState,
  finalizeRecordingTranscript,
  getRecordingTranscriptText
} from './RecordingTranscriptReducer'
import {
  RecordingLifecycleState,
  RecordingRecognizerListener,
  RecordingSessionCallbacks,
  RecordingSessionSummary,
  RecordingTranscriptResultPayload,
  RecordingTranscriptState,
  StreamingRecordingRecognizerBackend
} from './RecordingTypes'
import { RecordingRecognizerFactory } from '../asr/RecordingRecognizerFactory'

const WAVE_HEADER_SIZE: number = 44
const RETRY_STREAM_CHUNK_BYTES: number = 1280
const RECOGNITION_SETTLE_TIMEOUT_MS: number = 800

function getRetryErrorMessage(error: Object | undefined, fallback: string): string {
  if (error instanceof Error && error.message.length > 0) {
    return error.message
  }
  return fallback
}

function delay(ms: number): Promise<void> {
  return new Promise((resolve: () => void) => {
    setTimeout(() => resolve(), ms)
  })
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

function createChunkBuffer(bytes: Uint8Array, start: number, end: number): ArrayBuffer {
  const chunkBytes: Uint8Array = bytes.slice(start, end)
  const buffer: ArrayBuffer = new ArrayBuffer(chunkBytes.byteLength)
  new Uint8Array(buffer).set(chunkBytes)
  return buffer
}

export interface RecordingRetryAudioFileReader {
  readPcmBytes(audioPath: string): Uint8Array
}

class DefaultRecordingRetryAudioFileReader implements RecordingRetryAudioFileReader {
  readPcmBytes(audioPath: string): Uint8Array {
    const file: fs.File = fs.openSync(audioPath, fs.OpenMode.READ_ONLY)
    try {
      const stat: fs.Stat = fs.statSync(audioPath)
      const pcmByteLength: number = Math.max(0, stat.size - WAVE_HEADER_SIZE)
      if (pcmByteLength <= 0) {
        return new Uint8Array(0)
      }

      const buffer: ArrayBuffer = new ArrayBuffer(pcmByteLength)
      const readLength: number = fs.readSync(file.fd, buffer, {
        offset: WAVE_HEADER_SIZE,
        length: pcmByteLength
      })

      if (readLength <= 0) {
        return new Uint8Array(0)
      }

      if (readLength === pcmByteLength) {
        return new Uint8Array(buffer)
      }

      const trimmed: Uint8Array = new Uint8Array(readLength)
      trimmed.set(new Uint8Array(buffer).slice(0, readLength))
      return trimmed
    } finally {
      fs.closeSync(file)
    }
  }
}

export class RecordingRetryTranscriptionService implements RecordingRecognizerListener {
  private readonly repository: RecordingRepository
  private readonly recognizerFactory: () => StreamingRecordingRecognizerBackend
  private readonly audioFileReader: RecordingRetryAudioFileReader
  private callbacks: RecordingSessionCallbacks = {}
  private transcriptState: RecordingTranscriptState = createRecordingTranscriptState()
  private currentRecording: Recording | null = null
  private recognizer: StreamingRecordingRecognizerBackend | null = null
  private lastError: string = ''
  private recognitionSettled: boolean = true
  private recognitionCompletion: Promise<void> = Promise.resolve()
  private resolveRecognitionCompletion: (() => void) | null = null

  private constructor(
    repository: RecordingRepository,
    recognizerFactory: () => StreamingRecordingRecognizerBackend,
    audioFileReader: RecordingRetryAudioFileReader
  ) {
    this.repository = repository
    this.recognizerFactory = recognizerFactory
    this.audioFileReader = audioFileReader
  }

  static create(repository: RecordingRepository): RecordingRetryTranscriptionService {
    return new RecordingRetryTranscriptionService(
      repository,
      () => RecordingRecognizerFactory.create(),
      new DefaultRecordingRetryAudioFileReader()
    )
  }

  static createForTest(
    repository: RecordingRepository,
    recognizer: StreamingRecordingRecognizerBackend,
    audioFileReader: RecordingRetryAudioFileReader
  ): RecordingRetryTranscriptionService {
    return new RecordingRetryTranscriptionService(repository, () => recognizer, audioFileReader)
  }

  async retry(
    recordingId: string,
    callbacks: RecordingSessionCallbacks = {}
  ): Promise<RecordingSessionSummary> {
    const recording: Recording | null = await this.repository.getRecording(recordingId)
    if (recording === null) {
      throw new Error('未找到录音')
    }
    if (recording.audioPath.trim().length === 0) {
      throw new Error('录音音频文件不可用')
    }

    this.callbacks = callbacks
    this.currentRecording = cloneRecording(recording)
    this.lastError = ''
    this.transcriptState = createRecordingTranscriptState('pendingTranscription')
    this.prepareRecognitionSettlement()
    this.recognizer = this.recognizerFactory()

    const pendingRecording: Recording = this.buildRecordingSnapshot(
      recording,
      '',
      'pendingTranscription',
      ''
    )
    pendingRecording.transcriptionSource = 'cloudRealtime'
    pendingRecording.transcriptionStatus = 'streaming'
    await this.repository.saveRecording(pendingRecording)
    this.currentRecording = pendingRecording
    this.callbacks.onStateChange?.('pendingTranscription')

    try {
      const pcmBytes: Uint8Array = this.audioFileReader.readPcmBytes(recording.audioPath)
      if (pcmBytes.byteLength <= 0) {
        throw new Error('录音音频中没有可读取的 PCM 数据')
      }

      await this.recognizer.start(this)
      await this.streamPcmBytes(pcmBytes)
      await this.recognizer.stop()
      await this.waitForRecognitionSettlement()
    } catch (error) {
      if (this.lastError.length === 0) {
        this.lastError = getRetryErrorMessage(error as Object, '重新转写失败')
      }
      this.callbacks.onError?.(this.lastError)
      this.markRecognitionSettled()
    } finally {
      await this.safeShutdownRecognizer()
    }

    let finalTranscriptState: RecordingTranscriptState = this.transcriptState
    let finalTranscriptText: string = getRecordingTranscriptText(finalTranscriptState)
    let finalState: RecordingLifecycleState = this.lastError.length > 0 ? 'transcriptionFailed' : 'ready'
    let finalErrorMessage: string = this.lastError

    if (finalTranscriptText.trim().length === 0) {
      finalState = 'transcriptionFailed'
      if (finalErrorMessage.length === 0) {
        finalErrorMessage = '未检测到有效转写结果'
        this.callbacks.onError?.(finalErrorMessage)
      }
    }

    finalTranscriptState = finalizeRecordingTranscript(finalTranscriptState, finalState)
    finalTranscriptText = getRecordingTranscriptText(finalTranscriptState)

    const finalRecording: Recording = this.buildRecordingSnapshot(
      this.currentRecording ?? recording,
      finalTranscriptText,
      finalState,
      finalState === 'ready' ? '' : finalErrorMessage
    )
    finalRecording.transcriptionSource = 'cloudRealtime'
    finalRecording.transcriptionStatus = finalState === 'ready' ? 'ready' : 'failed'
    await this.repository.saveRecording(finalRecording)
    this.currentRecording = finalRecording
    this.transcriptState = createRecordingTranscriptState()
    this.lastError = finalState === 'ready' ? '' : finalErrorMessage
    this.callbacks.onStateChange?.(finalState)

    return {
      recordingId: finalRecording.id,
      transcriptText: finalRecording.transcriptText,
      audioPath: finalRecording.audioPath,
      durationMs: finalRecording.durationMs,
      state: finalRecording.state,
      lastError: finalRecording.lastError
    }
  }

  onResult(result: RecordingTranscriptResultPayload): void {
    this.transcriptState = applyRecordingTranscriptResult(this.transcriptState, result)
    this.callbacks.onPartial?.(getRecordingTranscriptText(this.transcriptState))

    if (result.isLast) {
      this.markRecognitionSettled()
    }
  }

  onError(error: Error): void {
    this.lastError = error.message
    if (this.currentRecording !== null) {
      this.currentRecording.transcriptionSource = 'cloudRealtime'
      this.currentRecording.transcriptionStatus = 'failed'
    }
    this.callbacks.onError?.(this.lastError)
    this.markRecognitionSettled()
  }

  onComplete(): void {
    if (this.currentRecording !== null) {
      this.currentRecording.transcriptionSource = 'cloudRealtime'
      this.currentRecording.transcriptionStatus = this.lastError.length > 0 ? 'failed' : 'ready'
    }
    this.markRecognitionSettled()
  }

  private async streamPcmBytes(bytes: Uint8Array): Promise<void> {
    let offset: number = 0
    while (offset < bytes.byteLength) {
      const nextOffset: number = Math.min(bytes.byteLength, offset + RETRY_STREAM_CHUNK_BYTES)
      await this.recognizer?.writeAudio(createChunkBuffer(bytes, offset, nextOffset))
      offset = nextOffset
    }
  }

  private buildRecordingSnapshot(
    recording: Recording,
    transcriptText: string,
    state: RecordingLifecycleState,
    lastError: string
  ): Recording {
    return {
      id: recording.id,
      title: recording.title,
      audioPath: recording.audioPath,
      transcriptText,
      durationMs: recording.durationMs,
      state,
      transcriptionSource: recording.transcriptionSource,
      transcriptionStatus: recording.transcriptionStatus,
      createdAt: recording.createdAt,
      updatedAt: Date.now(),
      lastError,
      latestNoteId: recording.latestNoteId
    }
  }

  private prepareRecognitionSettlement(): void {
    this.recognitionSettled = false
    this.recognitionCompletion = new Promise((resolve: () => void) => {
      this.resolveRecognitionCompletion = resolve
    })
  }

  private markRecognitionSettled(): void {
    if (this.recognitionSettled) {
      return
    }

    this.recognitionSettled = true
    this.resolveRecognitionCompletion?.()
    this.resolveRecognitionCompletion = null
  }

  private async waitForRecognitionSettlement(): Promise<void> {
    if (this.recognitionSettled) {
      return
    }

    await Promise.race([
      this.recognitionCompletion,
      delay(RECOGNITION_SETTLE_TIMEOUT_MS)
    ])
    this.markRecognitionSettled()
  }

  private async safeShutdownRecognizer(): Promise<void> {
    if (this.recognizer === null) {
      return
    }

    try {
      await this.recognizer.shutdown()
    } catch (_error) {}
    this.recognizer = null
  }
}
