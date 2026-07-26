import { Context } from '@kit.AbilityKit'
import { audio } from '@kit.AudioKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { createRecording, Recording } from '../../models/Recording'
import { RecordingRepository } from './RecordingRepository'
import {
  applyRecordingTranscriptResult,
  createRecordingTranscriptState,
  finalizeRecordingTranscript,
  getRecordingTranscriptText
} from './RecordingTranscriptReducer'
import { RECORDING_UI_TEXT } from './RecordingUiText'
import {
  RecordingAudioCapturer,
  RecordingAudioFileWriter,
  RecordingLifecycleState,
  RecordingRecognizerListener,
  RecordingSessionCallbacks,
  RecordingSessionSummary,
  RecordingTranscriptResultPayload,
  RecordingTranscriptState,
  StreamingRecordingRecognizerBackend
} from './RecordingTypes'
import { RecordingRecognizerFactory } from '../asr/RecordingRecognizerFactory'
import { WaveFileWriter } from './WaveFileWriter'

const RECOGNITION_SETTLE_TIMEOUT_MS: number = 800
const NO_VALID_TRANSCRIPTION_ERROR_MESSAGE: string = '未检测到有效转写结果'
type RecordingStartStage = 'saveRecording' | 'startCapturer' | 'startRecognizer'

function createRecordingTitle(timestamp: number): string {
  const date: Date = new Date(timestamp)
  const year: string = date.getFullYear().toString()
  const month: string = (date.getMonth() + 1).toString().padStart(2, '0')
  const day: string = date.getDate().toString().padStart(2, '0')
  const hour: string = date.getHours().toString().padStart(2, '0')
  const minute: string = date.getMinutes().toString().padStart(2, '0')
  return `${RECORDING_UI_TEXT.recordingTitlePrefix} ${year}-${month}-${day} ${hour}:${minute}`
}

function getErrorMessage(error: Object | undefined, fallback: string): string {
  if (error === undefined) {
    return fallback
  }

  const businessError: BusinessError = error as BusinessError
  const errorCode: number | undefined = businessError.code
  const errorMessage: string = (error as Error).message ?? ''

  if (errorMessage.length > 0) {
    if (typeof errorCode === 'number' && !errorMessage.startsWith(`${errorCode}:`)) {
      return `${errorCode}: ${errorMessage}`
    }
    return errorMessage
  }

  if (typeof errorCode === 'number') {
    return `${errorCode}: ${fallback}`
  }

  return fallback
}

function getErrorCode(error: Object | undefined): number | undefined {
  if (error === undefined) {
    return undefined
  }

  const businessError: BusinessError = error as BusinessError
  return businessError.code
}

function matchesErrorCode(error: Object | undefined, expectedCode: number): boolean {
  const errorCode: number | undefined = getErrorCode(error)
  if (errorCode === expectedCode) {
    return true
  }

  if (error === undefined) {
    return false
  }

  const errorMessage: string = (error as Error).message ?? ''
  return errorMessage.startsWith(`${expectedCode}:`)
}

function getRecordingStartErrorMessage(error: Object | undefined, stage: RecordingStartStage): string {
  if (stage === 'startCapturer' && matchesErrorCode(error, 804)) {
    return '804: 当前模拟器可能不支持麦克风录音，请改用真机验收'
  }

  if (stage === 'startCapturer' && matchesErrorCode(error, 6800301)) {
    return '6800301: 麦克风暂时不可用，请确认系统麦克风开关已打开，并关闭其他正在录音、通话或语音识别的应用后重试'
  }

  switch (stage) {
    case 'saveRecording':
      return getErrorMessage(error, '创建录音草稿失败')
    case 'startCapturer':
      return getErrorMessage(error, '启动麦克风录音失败')
    case 'startRecognizer':
      return getErrorMessage(error, '启动实时转写失败')
    default:
      return getErrorMessage(error, '启动录音会话失败')
  }
}

function delay(ms: number): Promise<void> {
  return new Promise((resolve: () => void) => {
    setTimeout(() => resolve(), ms)
  })
}

class DefaultRecordingAudioCapturer implements RecordingAudioCapturer {
  private capturer: audio.AudioCapturer | null = null
  private readDataCallback: ((buffer: ArrayBuffer) => void) | null = null

  async start(onAudioData: (buffer: ArrayBuffer) => void | Promise<void>): Promise<void> {
    if (this.capturer === null) {
      this.capturer = await this.createCapturer()
    }

    this.readDataCallback = (buffer: ArrayBuffer) => {
      try {
        const result: void | Promise<void> = onAudioData(buffer)
        if (result instanceof Promise) {
          result.catch((_error: Object) => {})
        }
      } catch (_error) {}
    }

    this.capturer.on('readData', this.readDataCallback)
    await this.capturer.start()
  }

  async stop(): Promise<void> {
    if (this.capturer === null) {
      return
    }

    await this.capturer.stop()
    if (this.readDataCallback !== null) {
      this.capturer.off('readData', this.readDataCallback)
      this.readDataCallback = null
    }
  }

  async release(): Promise<void> {
    if (this.capturer === null) {
      return
    }

    if (this.readDataCallback !== null) {
      this.capturer.off('readData', this.readDataCallback)
      this.readDataCallback = null
    }
    await this.capturer.release()
    this.capturer = null
  }

  private async createCapturer(): Promise<audio.AudioCapturer> {
    const audioCapturerOptions: audio.AudioCapturerOptions = {
      streamInfo: {
        samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
      },
      capturerInfo: {
        source: audio.SourceType.SOURCE_TYPE_MIC,
        capturerFlags: 0
      }
    }

    return new Promise((resolve: (value: audio.AudioCapturer) => void, reject: (reason?: Object) => void) => {
      audio.createAudioCapturer(audioCapturerOptions, (err: BusinessError, capturer: audio.AudioCapturer) => {
        if (err) {
          reject(err)
          return
        }
        resolve(capturer)
      })
    })
  }
}

export class RecordingSessionService implements RecordingRecognizerListener {
  private readonly capturer: RecordingAudioCapturer
  private readonly recognizerFactory: () => StreamingRecordingRecognizerBackend
  private readonly repository: RecordingRepository
  private readonly writerFactory: (recordingId: string) => RecordingAudioFileWriter
  private callbacks: RecordingSessionCallbacks = {}
  private transcriptState: RecordingTranscriptState = createRecordingTranscriptState()
  private recognizer: StreamingRecordingRecognizerBackend | null = null
  private writer: RecordingAudioFileWriter | null = null
  private currentRecording: Recording | null = null
  private started: boolean = false
  private captureActive: boolean = false
  private lastError: string = ''
  private recognitionSettled: boolean = true
  private recognitionCompletion: Promise<void> = Promise.resolve()
  private resolveRecognitionCompletion: (() => void) | null = null

  private constructor(
    capturer: RecordingAudioCapturer,
    recognizerFactory: () => StreamingRecordingRecognizerBackend,
    repository: RecordingRepository,
    writerFactory: (recordingId: string) => RecordingAudioFileWriter
  ) {
    this.capturer = capturer
    this.recognizerFactory = recognizerFactory
    this.repository = repository
    this.writerFactory = writerFactory
  }

  static create(context: Context, repository: RecordingRepository): RecordingSessionService {
    return new RecordingSessionService(
      new DefaultRecordingAudioCapturer(),
      () => RecordingRecognizerFactory.create(),
      repository,
      (recordingId: string) => WaveFileWriter.createForContext(context, recordingId)
    )
  }

  static createForTest(
    capturer: RecordingAudioCapturer,
    recognizer: StreamingRecordingRecognizerBackend,
    repository: RecordingRepository,
    writer: RecordingAudioFileWriter
  ): RecordingSessionService {
    return new RecordingSessionService(
      capturer,
      () => recognizer,
      repository,
      (_recordingId: string) => writer
    )
  }

  async start(recordingId: string, callbacks: RecordingSessionCallbacks = {}): Promise<void> {
    if (this.started) {
      return
    }

    this.callbacks = callbacks
    this.lastError = ''
    this.transcriptState = createRecordingTranscriptState('recording')
    this.writer = this.writerFactory(recordingId)
    let startStage: RecordingStartStage = 'saveRecording'

    try {
      startStage = 'startRecognizer'
      this.recognizer = this.recognizerFactory()
      const now: number = Date.now()
      this.currentRecording = createRecording(
        recordingId,
        createRecordingTitle(now),
        this.writer.getFilePath(),
        'recording'
      )
      this.currentRecording.transcriptionSource = 'cloudRealtime'
      this.currentRecording.transcriptionStatus = 'streaming'

      this.prepareRecognitionSettlement()
      this.started = true
      this.notifyState('recording')
      startStage = 'saveRecording'
      await this.repository.saveRecording(this.currentRecording)
      startStage = 'startCapturer'
      await this.startCapture()
      startStage = 'startRecognizer'
      await this.recognizer.start(this)
    } catch (error) {
      this.started = false
      await this.safeStopCapture()
      await this.safeCancelRecognition()
      this.lastError = getRecordingStartErrorMessage(error as Object, startStage)
      this.transcriptState = finalizeRecordingTranscript(this.transcriptState, 'transcriptionFailed')
      this.markRecognitionSettled()
      this.writer?.discard()
      if (this.currentRecording !== null) {
        const failedRecording: Recording = {
          id: this.currentRecording.id,
          title: this.currentRecording.title,
          audioPath: this.currentRecording.audioPath,
          transcriptText: this.currentRecording.transcriptText,
          durationMs: this.currentRecording.durationMs,
          state: 'transcriptionFailed',
          transcriptionSource: this.currentRecording.transcriptionSource,
          transcriptionStatus: 'failed',
          createdAt: this.currentRecording.createdAt,
          updatedAt: Date.now(),
          lastError: this.lastError,
          latestNoteId: this.currentRecording.latestNoteId
        }
        await this.repository.saveRecording(failedRecording)
      }
      this.notifyState('transcriptionFailed')
      this.callbacks.onError?.(this.lastError)
      throw new Error(this.lastError)
    }
  }

  async pause(): Promise<void> {
    if (!this.started || !this.captureActive) {
      return
    }

    await this.safeStopCapture()
  }

  async resume(): Promise<void> {
    if (!this.started || this.captureActive || this.currentRecording === null || this.writer === null) {
      return
    }

    await this.startCapture()
  }

  async stop(): Promise<RecordingSessionSummary> {
    if (this.currentRecording === null || this.writer === null) {
      throw new Error('当前没有正在进行的录音')
    }

    if (this.started) {
      this.started = false
      if (this.captureActive) {
        await this.safeStopCapture()
      }
      await this.safeStopRecognition()
    }

    await this.waitForRecognitionSettlement()

    let finalTranscriptText: string = getRecordingTranscriptText(this.transcriptState)
    let finalState: RecordingLifecycleState = this.lastError.length > 0 ? 'transcriptionFailed' : 'ready'
    let finalErrorMessage: string = this.lastError

    if (finalTranscriptText.trim().length === 0) {
      finalState = 'transcriptionFailed'
      if (finalErrorMessage.length === 0) {
        finalErrorMessage = NO_VALID_TRANSCRIPTION_ERROR_MESSAGE
        this.callbacks.onError?.(finalErrorMessage)
      }
    }

    this.transcriptState = finalizeRecordingTranscript(this.transcriptState, finalState)
    finalTranscriptText = getRecordingTranscriptText(this.transcriptState)
    this.writer.finalize()

    const recording: Recording = {
      id: this.currentRecording.id,
      title: this.currentRecording.title,
      audioPath: this.writer.getFilePath(),
      transcriptText: finalTranscriptText,
      durationMs: this.writer.getDurationMs(),
      state: finalState,
      transcriptionSource: 'cloudRealtime',
      transcriptionStatus: finalState === 'ready' ? 'ready' : 'failed',
      createdAt: this.currentRecording.createdAt,
      updatedAt: Date.now(),
      lastError: finalState === 'ready' ? '' : finalErrorMessage,
      latestNoteId: this.currentRecording.latestNoteId
    }

    await this.repository.saveRecording(recording)
    this.currentRecording = recording
    this.lastError = recording.lastError
    this.notifyState(finalState)

    return {
      recordingId: recording.id,
      transcriptText: recording.transcriptText,
      audioPath: recording.audioPath,
      durationMs: recording.durationMs,
      state: recording.state,
      lastError: recording.lastError
    }
  }

  async cancel(): Promise<void> {
    if (this.started) {
      this.started = false
      if (this.captureActive) {
        await this.safeStopCapture()
      }
      await this.safeCancelRecognition()
    }

    this.writer?.discard()
    this.writer = null
    this.currentRecording = null
    this.lastError = ''
    this.transcriptState = createRecordingTranscriptState()
    this.markRecognitionSettled()
    this.notifyState('draft')
  }

  async shutdown(): Promise<void> {
    await this.capturer.release()
    if (this.recognizer !== null) {
      await this.recognizer.shutdown()
      this.recognizer = null
    }
    this.writer = null
    this.currentRecording = null
    this.started = false
    this.captureActive = false
    this.lastError = ''
    this.transcriptState = createRecordingTranscriptState()
    this.markRecognitionSettled()
  }

  onResult(result: RecordingTranscriptResultPayload): void {
    const stateBeforeUpdate: RecordingLifecycleState = this.lastError.length > 0 ? 'transcriptionFailed' : 'recording'
    if (this.transcriptState.status !== stateBeforeUpdate && this.transcriptState.status !== 'ready') {
      this.transcriptState = finalizeRecordingTranscript(this.transcriptState, stateBeforeUpdate)
    }

    this.transcriptState = applyRecordingTranscriptResult(this.transcriptState, result)
    const currentText: string = getRecordingTranscriptText(this.transcriptState)
    this.callbacks.onPartial?.(currentText)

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
    this.transcriptState = finalizeRecordingTranscript(this.transcriptState, 'transcriptionFailed')
    this.callbacks.onError?.(this.lastError)
    this.notifyState('transcriptionFailed')
    this.markRecognitionSettled()
  }

  onComplete(): void {
    if (this.currentRecording !== null) {
      this.currentRecording.transcriptionSource = 'cloudRealtime'
      this.currentRecording.transcriptionStatus = this.lastError.length > 0 ? 'failed' : 'ready'
    }
    const finalState: RecordingLifecycleState = this.lastError.length > 0 ? 'transcriptionFailed' : 'ready'
    this.transcriptState = finalizeRecordingTranscript(this.transcriptState, finalState)
    this.markRecognitionSettled()
  }

  private async handleAudioData(buffer: ArrayBuffer): Promise<void> {
    if (this.writer === null) {
      return
    }

    try {
      this.writer.append(buffer)
      await this.recognizer?.writeAudio(buffer)
    } catch (error) {
      const message: string = getErrorMessage(error as Object, '写入语音识别流失败')
      this.onError(new Error(message))
    }
  }

  private notifyState(state: RecordingLifecycleState): void {
    this.callbacks.onStateChange?.(state)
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

  private async startCapture(): Promise<void> {
    await this.capturer.start((buffer: ArrayBuffer) => this.handleAudioData(buffer))
    this.captureActive = true
  }

  private async safeStopCapture(): Promise<void> {
    try {
      await this.capturer.stop()
    } catch (_error) {}
    this.captureActive = false
  }

  private async safeStopRecognition(): Promise<void> {
    if (this.recognizer === null) {
      this.markRecognitionSettled()
      return
    }

    try {
      await this.recognizer.stop()
    } catch (error) {
      this.lastError = getErrorMessage(error as Object, '结束语音识别失败')
      this.transcriptState = finalizeRecordingTranscript(this.transcriptState, 'transcriptionFailed')
      this.callbacks.onError?.(this.lastError)
      this.notifyState('transcriptionFailed')
      this.markRecognitionSettled()
    }
  }

  private async safeCancelRecognition(): Promise<void> {
    if (this.recognizer === null) {
      this.markRecognitionSettled()
      return
    }

    try {
      await this.recognizer.cancel()
    } catch (_error) {}
    this.markRecognitionSettled()
  }
}
