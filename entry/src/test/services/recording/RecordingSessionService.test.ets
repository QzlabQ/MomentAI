import { describe, it, expect } from '@ohos/hypium'
import { createInMemoryRecordingRepository, RecordingRepository } from '../../../main/ets/services/recording/RecordingRepository'
import { RecordingSessionService } from '../../../main/ets/services/recording/RecordingSessionService'
import {
  RecordingAudioCapturer,
  RecordingAudioFileWriter,
  RecordingRecognizerListener,
  RecordingTranscriptResultPayload,
  StreamingRecordingRecognizerBackend
} from '../../../main/ets/services/recording/RecordingTypes'

class FakeRecordingCapturer implements RecordingAudioCapturer {
  private onAudioData: ((buffer: ArrayBuffer) => void | Promise<void>) | null = null
  private readonly callLog: string[]
  private readonly startError: Error | null
  startCalls: number = 0
  stopCalls: number = 0

  constructor(callLog: string[] = [], startError: Error | null = null) {
    this.callLog = callLog
    this.startError = startError
  }

  async start(onAudioData: (buffer: ArrayBuffer) => void | Promise<void>): Promise<void> {
    this.callLog.push('capturer.start')
    this.startCalls += 1
    if (this.startError !== null) {
      throw this.startError
    }
    this.onAudioData = onAudioData
  }

  async stop(): Promise<void> {
    this.callLog.push('capturer.stop')
    this.stopCalls += 1
    this.onAudioData = null
  }

  async release(): Promise<void> {}

  emitPcm(buffer: ArrayBuffer): void {
    this.onAudioData?.(buffer)
  }
}

class FakeStreamingRecognizer implements StreamingRecordingRecognizerBackend {
  private listener: RecordingRecognizerListener | null = null
  writtenBuffers: Uint8Array[] = []
  private readonly callLog: string[]

  constructor(callLog: string[] = []) {
    this.callLog = callLog
  }

  async start(listener: RecordingRecognizerListener): Promise<void> {
    this.callLog.push('recognizer.start')
    this.listener = listener
  }

  async writeAudio(buffer: ArrayBuffer): Promise<void> {
    this.writtenBuffers.push(new Uint8Array(buffer.slice(0)))
  }

  async stop(): Promise<void> {
    this.callLog.push('recognizer.stop')
  }

  async cancel(): Promise<void> {
    this.callLog.push('recognizer.cancel')
  }

  async shutdown(): Promise<void> {
    this.callLog.push('recognizer.shutdown')
  }

  emitResult(result: RecordingTranscriptResultPayload): void {
    this.listener?.onResult(result)
  }

  emitError(message: string): void {
    this.listener?.onError?.(new Error(message))
  }

  emitComplete(): void {
    this.listener?.onComplete?.()
  }
}

class FakeRecordingWriter implements RecordingAudioFileWriter {
  private byteLength: number = 0
  private filePath: string

  constructor(filePath: string) {
    this.filePath = filePath
  }

  getFilePath(): string {
    return this.filePath
  }

  getByteLength(): number {
    return this.byteLength
  }

  getDurationMs(): number {
    return Math.floor(this.byteLength / 32)
  }

  append(buffer: ArrayBuffer): void {
    this.byteLength += buffer.byteLength
  }

  finalize(): void {}

  discard(): void {
    this.byteLength = 0
  }
}

function createPcmBuffer(values: number[]): ArrayBuffer {
  const buffer: ArrayBuffer = new ArrayBuffer(values.length)
  const bytes: Uint8Array = new Uint8Array(buffer)
  for (let index = 0; index < values.length; index++) {
    bytes[index] = values[index]
  }
  return buffer
}

export default function recordingSessionServiceTest() {
  describe('RecordingSessionService', () => {
    it('streams partial transcript while preserving the audio asset path on stop', 0, async () => {
      const capturer = new FakeRecordingCapturer()
      const recognizer = new FakeStreamingRecognizer()
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const writer = new FakeRecordingWriter('recordings/r1.wav')
      const partials: string[] = []
      const service = RecordingSessionService.createForTest(capturer, recognizer, repository, writer)

      await service.start('r1', {
        onPartial: (text: string) => {
          partials.push(text)
        }
      })

      capturer.emitPcm(createPcmBuffer([1, 2, 3, 4]))
      const finalResult: RecordingTranscriptResultPayload = {
        result: 'brain dump',
        isFinal: true,
        isLast: true
      }
      recognizer.emitResult(finalResult)

      const summary = await service.stop()
      const persisted = await repository.getRecording('r1')

      expect(partials[0]).assertEqual('brain dump')
      expect(summary.transcriptText).assertEqual('brain dump')
      expect(summary.audioPath).assertEqual('recordings/r1.wav')
      expect(summary.state).assertEqual('ready')
      expect(persisted?.audioPath).assertEqual('recordings/r1.wav')
      expect(persisted?.transcriptionSource).assertEqual('cloudRealtime')
      expect(persisted?.transcriptionStatus).assertEqual('ready')
      expect(persisted?.title).assertContain('录音 ')
      expect(recognizer.writtenBuffers.length).assertEqual(1)
    })

    it('pauses and resumes capture without restarting the recognizer session', 0, async () => {
      const callLog: string[] = []
      const capturer = new FakeRecordingCapturer(callLog)
      const recognizer = new FakeStreamingRecognizer(callLog)
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const writer = new FakeRecordingWriter('recordings/r1-pause.wav')
      const service = RecordingSessionService.createForTest(capturer, recognizer, repository, writer)

      await service.start('r1-pause')
      capturer.emitPcm(createPcmBuffer([1, 2, 3, 4]))

      await service.pause()
      capturer.emitPcm(createPcmBuffer([5, 6, 7, 8]))

      await service.resume()
      capturer.emitPcm(createPcmBuffer([9, 10, 11, 12]))

      recognizer.emitResult({
        result: 'continued recording',
        isFinal: true,
        isLast: true
      })

      const summary = await service.stop()

      expect(summary.state).assertEqual('ready')
      expect(capturer.startCalls).assertEqual(2)
      expect(capturer.stopCalls).assertEqual(2)
      expect(recognizer.writtenBuffers.length).assertEqual(2)
      expect(callLog[0]).assertEqual('capturer.start')
      expect(callLog[1]).assertEqual('recognizer.start')
      expect(callLog[2]).assertEqual('capturer.stop')
      expect(callLog[3]).assertEqual('capturer.start')
      expect(callLog[4]).assertEqual('capturer.stop')
      expect(callLog[5]).assertEqual('recognizer.stop')
    })

    it('marks transcription failure without dropping the saved audio path', 0, async () => {
      const capturer = new FakeRecordingCapturer()
      const recognizer = new FakeStreamingRecognizer()
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const writer = new FakeRecordingWriter('recordings/r2.wav')
      const service = RecordingSessionService.createForTest(capturer, recognizer, repository, writer)

      await service.start('r2')
      capturer.emitPcm(createPcmBuffer([1, 2, 3, 4]))
      recognizer.emitError('recognizer failed')

      const summary = await service.stop()
      const persisted = await repository.getRecording('r2')

      expect(summary.audioPath).assertEqual('recordings/r2.wav')
      expect(summary.state).assertEqual('transcriptionFailed')
      expect(summary.lastError).assertEqual('recognizer failed')
      expect(persisted?.transcriptionSource).assertEqual('cloudRealtime')
      expect(persisted?.transcriptionStatus).assertEqual('failed')
    })

    it('marks the first recording as transcription failed when no valid transcript is received before stop', 0, async () => {
      const capturer = new FakeRecordingCapturer()
      const recognizer = new FakeStreamingRecognizer()
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const writer = new FakeRecordingWriter('recordings/r2b.wav')
      const service = RecordingSessionService.createForTest(capturer, recognizer, repository, writer)

      await service.start('r2b')
      capturer.emitPcm(createPcmBuffer([1, 2, 3, 4]))
      recognizer.emitComplete()

      const summary = await service.stop()
      const persisted = await repository.getRecording('r2b')

      expect(summary.audioPath).assertEqual('recordings/r2b.wav')
      expect(summary.state).assertEqual('transcriptionFailed')
      expect(summary.lastError.length > 0).assertTrue()
      expect(persisted?.state).assertEqual('transcriptionFailed')
      expect(persisted?.transcriptText).assertEqual('')
    })

    it('starts audio capture before booting streaming recognition', 0, async () => {
      const callLog: string[] = []
      const capturer = new FakeRecordingCapturer(callLog)
      const recognizer = new FakeStreamingRecognizer(callLog)
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const writer = new FakeRecordingWriter('recordings/r3.wav')
      const service = RecordingSessionService.createForTest(capturer, recognizer, repository, writer)

      await service.start('r3')
      await service.cancel()

      expect(callLog[0]).assertEqual('capturer.start')
      expect(callLog[1]).assertEqual('recognizer.start')
    })

    it('surfaces a simulator-specific message when microphone capture is unsupported in the emulator', 0, async () => {
      const capturer = new FakeRecordingCapturer([], new Error('804: simulator unsupported'))
      const recognizer = new FakeStreamingRecognizer()
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const writer = new FakeRecordingWriter('recordings/r4.wav')
      const service = RecordingSessionService.createForTest(capturer, recognizer, repository, writer)

      let message: string = ''
      try {
        await service.start('r4')
      } catch (error) {
        message = (error as Error).message
      }

      expect(message).assertContain('804:')
      expect(message).assertContain('真机')
    })
  })
}
