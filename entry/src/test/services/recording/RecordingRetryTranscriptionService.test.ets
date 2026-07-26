import { describe, expect, it } from '@ohos/hypium'
import { Recording, createRecording } from '../../../main/ets/models/Recording'
import {
  createInMemoryRecordingRepository,
  RecordingRepository
} from '../../../main/ets/services/recording/RecordingRepository'
import {
  RecordingRetryAudioFileReader,
  RecordingRetryTranscriptionService
} from '../../../main/ets/services/recording/RecordingRetryTranscriptionService'
import {
  RecordingLifecycleState,
  RecordingRecognizerListener,
  RecordingTranscriptResultPayload,
  StreamingRecordingRecognizerBackend
} from '../../../main/ets/services/recording/RecordingTypes'

class FakeRetryRecognizer implements StreamingRecordingRecognizerBackend {
  private listener: RecordingRecognizerListener | null = null
  private started: boolean = false
  private startPromise: Promise<void>
  private resolveStartPromise: (() => void) | null = null
  readonly writtenChunks: Uint8Array[] = []

  constructor() {
    this.startPromise = new Promise((resolve: () => void) => {
      this.resolveStartPromise = resolve
    })
  }

  async start(listener: RecordingRecognizerListener): Promise<void> {
    this.listener = listener
    this.started = true
    this.resolveStartPromise?.()
    this.resolveStartPromise = null
  }

  async writeAudio(buffer: ArrayBuffer): Promise<void> {
    this.writtenChunks.push(new Uint8Array(buffer.slice(0)))
  }

  async stop(): Promise<void> {}

  async cancel(): Promise<void> {}

  async shutdown(): Promise<void> {}

  emitResult(result: RecordingTranscriptResultPayload): void {
    this.listener?.onResult(result)
  }

  emitComplete(): void {
    this.listener?.onComplete?.()
  }

  emitError(message: string): void {
    this.listener?.onError?.(new Error(message))
  }

  async waitUntilStarted(): Promise<void> {
    if (this.started) {
      return
    }
    await this.startPromise
  }
}

class FakeRetryAudioFileReader implements RecordingRetryAudioFileReader {
  private readonly bytes: Uint8Array

  constructor(bytes: Uint8Array) {
    this.bytes = bytes
  }

  readPcmBytes(_audioPath: string): Uint8Array {
    return this.bytes
  }
}

function createPcmBytes(size: number): Uint8Array {
  const bytes: Uint8Array = new Uint8Array(size)
  for (let index = 0; index < size; index++) {
    bytes[index] = (index + 1) % 255
  }
  return bytes
}

export default function recordingRetryTranscriptionServiceTest() {
  describe('RecordingRetryTranscriptionService', () => {
    it('retranscribes a failed recording from local audio and persists the final transcript', 0, async () => {
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const recording: Recording = createRecording('r1', 'idea capture', 'recordings/r1.wav', 'transcriptionFailed')
      recording.durationMs = 2400
      recording.lastError = 'recognizer failed'
      await repository.saveRecording(recording)

      const recognizer = new FakeRetryRecognizer()
      const reader = new FakeRetryAudioFileReader(createPcmBytes(1920))
      const partials: string[] = []
      const states: RecordingLifecycleState[] = []
      const service = RecordingRetryTranscriptionService.createForTest(repository, recognizer, reader)

      const retryPromise = service.retry('r1', {
        onPartial: (text: string) => {
          partials.push(text)
        },
        onStateChange: (state: RecordingLifecycleState) => {
          states.push(state)
        }
      })

      await recognizer.waitUntilStarted()
      recognizer.emitResult({
        result: 'captured idea',
        isFinal: true,
        isLast: true
      })
      recognizer.emitComplete()

      const summary = await retryPromise
      const savedRecording = await repository.getRecording('r1')

      expect(partials[0]).assertEqual('captured idea')
      expect(states[0]).assertEqual('pendingTranscription')
      expect(summary.state).assertEqual('ready')
      expect(summary.transcriptText).assertEqual('captured idea')
      expect(summary.audioPath).assertEqual('recordings/r1.wav')
      expect(savedRecording?.state).assertEqual('ready')
      expect(savedRecording?.transcriptionSource).assertEqual('cloudRealtime')
      expect(savedRecording?.transcriptionStatus).assertEqual('ready')
      expect(savedRecording?.transcriptText).assertEqual('captured idea')
      expect(savedRecording?.lastError).assertEqual('')
      expect(recognizer.writtenChunks.length).assertEqual(2)
    })

    it('keeps the saved audio when retry transcription fails again', 0, async () => {
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const recording: Recording = createRecording('r2', 'meeting retry', 'recordings/r2.wav', 'transcriptionFailed')
      recording.durationMs = 4800
      await repository.saveRecording(recording)

      const recognizer = new FakeRetryRecognizer()
      const reader = new FakeRetryAudioFileReader(createPcmBytes(640))
      const service = RecordingRetryTranscriptionService.createForTest(repository, recognizer, reader)

      const retryPromise = service.retry('r2')
      await recognizer.waitUntilStarted()
      recognizer.emitError('engine offline')

      const summary = await retryPromise
      const savedRecording = await repository.getRecording('r2')

      expect(summary.state).assertEqual('transcriptionFailed')
      expect(summary.lastError).assertEqual('engine offline')
      expect(summary.audioPath).assertEqual('recordings/r2.wav')
      expect(savedRecording?.state).assertEqual('transcriptionFailed')
      expect(savedRecording?.transcriptionSource).assertEqual('cloudRealtime')
      expect(savedRecording?.transcriptionStatus).assertEqual('failed')
      expect(savedRecording?.audioPath).assertEqual('recordings/r2.wav')
      expect(savedRecording?.lastError).assertEqual('engine offline')
    })
  })
}
