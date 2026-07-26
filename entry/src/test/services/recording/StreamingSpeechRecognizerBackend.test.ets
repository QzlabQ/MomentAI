import { describe, expect, it } from '@ohos/hypium'
import { speechRecognizer } from '@kit.CoreSpeechKit'
import {
  StreamingSpeechRecognizerBackend,
  StreamingSpeechRecognizerBackendDependencies,
  StreamingSpeechRecognizerBackendOptions
} from '../../../main/ets/services/recording/StreamingSpeechRecognizerBackend'
import {
  RecordingRecognizerListener,
  RecordingTranscriptResultPayload
} from '../../../main/ets/services/recording/RecordingTypes'

class FakeWriteCall {
  sessionId: string
  audio: Uint8Array
  writtenAtMs: number

  constructor(sessionId: string, audio: Uint8Array, writtenAtMs: number) {
    this.sessionId = sessionId
    this.audio = audio
    this.writtenAtMs = writtenAtMs
  }
}

class FakeSpeechRecognitionEngine {
  private listener: speechRecognizer.RecognitionListener | null = null
  private readonly nowMsProvider: () => number
  startCalls: speechRecognizer.StartParams[] = []
  finishCalls: string[] = []
  writeCalls: FakeWriteCall[] = []

  constructor(nowMsProvider: () => number) {
    this.nowMsProvider = nowMsProvider
  }

  setListener(listener: speechRecognizer.RecognitionListener): void {
    this.listener = listener
  }

  startListening(params: speechRecognizer.StartParams): void {
    this.startCalls.push(params)
    this.listener?.onStart(params.sessionId, 'started')
  }

  writeAudio(sessionId: string, audio: Uint8Array): void {
    this.writeCalls.push(new FakeWriteCall(sessionId, audio.slice(0), this.nowMsProvider()))
  }

  finish(sessionId: string): void {
    this.finishCalls.push(sessionId)
    const result: speechRecognizer.SpeechRecognitionResult = {
      result: `segment-${this.finishCalls.length}`,
      isFinal: true,
      isLast: true
    } as speechRecognizer.SpeechRecognitionResult
    this.listener?.onResult(sessionId, result)
    this.listener?.onComplete?.(sessionId, 'completed')
  }

  cancel(_sessionId: string): void {}

  shutdown(): void {}
}

class FakeStreamingSpeechRecognizerDependencies implements StreamingSpeechRecognizerBackendDependencies {
  private nowMsValue: number = 0
  readonly engine: FakeSpeechRecognitionEngine = new FakeSpeechRecognitionEngine((): number => this.nowMs())
  readonly sleepCalls: number[] = []

  async createEngine(_params: speechRecognizer.CreateEngineParams): Promise<FakeSpeechRecognitionEngine> {
    return this.engine
  }

  nowMs(): number {
    return this.nowMsValue
  }

  async sleep(ms: number): Promise<void> {
    this.sleepCalls.push(ms)
    this.nowMsValue += ms
  }
}

class FakeRecordingRecognizerListener implements RecordingRecognizerListener {
  results: RecordingTranscriptResultPayload[] = []
  completeCount: number = 0

  onResult(result: RecordingTranscriptResultPayload): void {
    this.results.push(result)
  }

  onComplete(): void {
    this.completeCount += 1
  }
}

function create20MsChunk(): ArrayBuffer {
  const buffer: ArrayBuffer = new ArrayBuffer(640)
  const bytes: Uint8Array = new Uint8Array(buffer)
  for (let index = 0; index < bytes.length; index++) {
    bytes[index] = index % 255
  }
  return buffer
}

function create80MsChunk(): ArrayBuffer {
  const buffer: ArrayBuffer = new ArrayBuffer(2560)
  const bytes: Uint8Array = new Uint8Array(buffer)
  for (let index = 0; index < bytes.length; index++) {
    bytes[index] = (index + 3) % 255
  }
  return buffer
}

export default function streamingSpeechRecognizerBackendTest() {
  describe('StreamingSpeechRecognizerBackend', () => {
    it('paces burst audio writes to the documented 40ms chunk cadence', 0, async () => {
      const dependencies = new FakeStreamingSpeechRecognizerDependencies()
      const backend = StreamingSpeechRecognizerBackend.createForTest(dependencies)
      const listener = new FakeRecordingRecognizerListener()

      await backend.start(listener)
      await backend.writeAudio(create80MsChunk())

      expect(dependencies.engine.writeCalls.length).assertEqual(2)
      expect(dependencies.engine.writeCalls[0].audio.byteLength).assertEqual(1280)
      expect(dependencies.engine.writeCalls[0].writtenAtMs).assertEqual(0)
      expect(dependencies.engine.writeCalls[1].audio.byteLength).assertEqual(1280)
      expect(dependencies.engine.writeCalls[1].writtenAtMs).assertEqual(40)
      expect(dependencies.sleepCalls.length).assertEqual(1)
      expect(dependencies.sleepCalls[0]).assertEqual(40)
    })

    it('rolls over long writeAudio sessions before hitting the single-session audio limit', 0, async () => {
      const dependencies = new FakeStreamingSpeechRecognizerDependencies()
      const options: StreamingSpeechRecognizerBackendOptions = {
        sessionAudioLimitMs: 40
      }
      const backend = StreamingSpeechRecognizerBackend.createForTest(dependencies, options)
      const listener = new FakeRecordingRecognizerListener()

      await backend.start(listener)
      await backend.writeAudio(create20MsChunk())
      await backend.writeAudio(create20MsChunk())
      await backend.writeAudio(create20MsChunk())
      await backend.stop()

      expect(dependencies.engine.startCalls.length).assertEqual(2)
      expect(dependencies.engine.finishCalls.length).assertEqual(2)
      expect(dependencies.engine.startCalls[0].extraParams?.['maxAudioDuration'] as number).assertEqual(40)
      expect(listener.results.length).assertEqual(2)
      expect(listener.results[0].result).assertEqual('segment-1')
      expect(listener.results[0].isLast).assertFalse()
      expect(listener.results[1].result).assertEqual('segment-2')
      expect(listener.results[1].isLast).assertTrue()
      expect(listener.completeCount).assertEqual(1)
    })
  })
}
