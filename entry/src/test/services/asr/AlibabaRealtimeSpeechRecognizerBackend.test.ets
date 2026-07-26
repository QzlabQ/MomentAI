import { describe, expect, it } from '@ohos/hypium'
import {
  AlibabaRealtimeSpeechRecognizerBackend,
  AlibabaSocketHeaders,
  AlibabaSocketTransport,
  AlibabaSocketTransportListener
} from '../../../main/ets/services/asr/AlibabaRealtimeSpeechRecognizerBackend'
import { AlibabaAsrConfig } from '../../../main/ets/services/asr/AsrConfig'
import {
  RecordingRecognizerListener,
  RecordingTranscriptResultPayload
} from '../../../main/ets/services/recording/RecordingTypes'

interface AlibabaSentenceMessage {
  text: string
  sentence_end: boolean
}

interface AlibabaSentenceOutput {
  sentence: AlibabaSentenceMessage
}

interface AlibabaResponsePayload {
  output: AlibabaSentenceOutput
}

interface AlibabaEventHeader {
  event: string
  error_message?: string
}

interface AlibabaEventMessage {
  header: AlibabaEventHeader
  payload?: AlibabaResponsePayload
}

function stringifyServerMessage(message: AlibabaEventMessage): string {
  return JSON.stringify(message)
}

async function settleAsyncWork(): Promise<void> {
  await Promise.resolve()
  await Promise.resolve()
  await Promise.resolve()
}

class FakeAlibabaSocketTransport implements AlibabaSocketTransport {
  listener: AlibabaSocketTransportListener | null = null
  sentTextFrames: string[] = []
  sentBinaryFrames: Uint8Array[] = []
  connectUrl: string = ''
  connectHeaders: AlibabaSocketHeaders | null = null

  setListener(listener: AlibabaSocketTransportListener): void {
    this.listener = listener
  }

  async connect(url: string, headers: AlibabaSocketHeaders): Promise<void> {
    this.connectUrl = url
    this.connectHeaders = headers
  }

  async sendText(message: string): Promise<void> {
    this.sentTextFrames.push(message)
  }

  async sendBinary(buffer: ArrayBuffer): Promise<void> {
    this.sentBinaryFrames.push(new Uint8Array(buffer.slice(0)))
  }

  async close(): Promise<void> {}

  async emitOpen(): Promise<void> {
    this.listener?.onOpen()
    await settleAsyncWork()
  }

  async emitMessage(message: string): Promise<void> {
    this.listener?.onMessage(message)
    await settleAsyncWork()
  }
}

class FakeRecordingListener implements RecordingRecognizerListener {
  results: string[] = []
  finalFlags: boolean[] = []
  completeCount: number = 0
  lastError: string = ''

  onResult(result: RecordingTranscriptResultPayload): void {
    this.results.push(result.result)
    this.finalFlags.push(result.isFinal)
  }

  onComplete(): void {
    this.completeCount += 1
  }

  onError(error: Error): void {
    this.lastError = error.message
  }
}

function createPcmChunk(size: number): ArrayBuffer {
  const buffer = new ArrayBuffer(size)
  const bytes = new Uint8Array(buffer)
  for (let index = 0; index < size; index++) {
    bytes[index] = index % 255
  }
  return buffer
}

export default function alibabaRealtimeSpeechRecognizerBackendTest() {
  describe('AlibabaRealtimeSpeechRecognizerBackend', () => {
    it('buffers audio until the websocket task starts and emits partial/final transcript events', 0, async () => {
      const transport = new FakeAlibabaSocketTransport()
      const config: AlibabaAsrConfig = {
        provider: 'alibaba',
        workspaceId: 'ws-cn-demo',
        apiKey: 'sk-demo-1234567890',
        language: 'zh-CN'
      }
      const backend = AlibabaRealtimeSpeechRecognizerBackend.createForTest(config, transport)
      const listener = new FakeRecordingListener()

      await backend.start(listener)
      await backend.writeAudio(createPcmChunk(640))
      expect(transport.sentBinaryFrames.length).assertEqual(0)

      await transport.emitOpen()
      await transport.emitMessage(stringifyServerMessage({ header: { event: 'task-started' } }))
      await transport.emitMessage(stringifyServerMessage({
        header: { event: 'result-generated' },
        payload: { output: { sentence: { text: '今天先录音', sentence_end: false } } }
      }))
      await transport.emitMessage(stringifyServerMessage({
        header: { event: 'result-generated' },
        payload: { output: { sentence: { text: '今天先录音再整理', sentence_end: true } } }
      }))

      await backend.stop()
      await transport.emitMessage(stringifyServerMessage({ header: { event: 'task-finished' } }))

      expect(transport.sentTextFrames[0]).assertContain('"action":"run-task"')
      expect(transport.sentTextFrames[1]).assertContain('"action":"finish-task"')
      expect(transport.sentBinaryFrames.length > 0).assertTrue()
      expect(listener.results[0]).assertEqual('今天先录音')
      expect(listener.finalFlags[0]).assertFalse()
      expect(listener.results[1]).assertEqual('今天先录音再整理')
      expect(listener.finalFlags[1]).assertTrue()
      expect(listener.completeCount).assertEqual(1)
    })

    it('surfaces task-failed errors from the websocket header', 0, async () => {
      const transport = new FakeAlibabaSocketTransport()
      const config: AlibabaAsrConfig = {
        provider: 'alibaba',
        workspaceId: 'ws-cn-demo',
        apiKey: 'sk-demo-1234567890',
        language: 'zh-CN'
      }
      const backend = AlibabaRealtimeSpeechRecognizerBackend.createForTest(config, transport)
      const listener = new FakeRecordingListener()

      await backend.start(listener)
      await transport.emitOpen()
      await transport.emitMessage(stringifyServerMessage({
        header: {
          event: 'task-failed',
          error_message: 'Invalid API key'
        }
      }))

      expect(listener.lastError).assertEqual('Invalid API key')
    })

    it('connects through the shared DashScope websocket endpoint with workspace headers', 0, async () => {
      const transport = new FakeAlibabaSocketTransport()
      const config: AlibabaAsrConfig = {
        provider: 'alibaba',
        workspaceId: 'ws-cn-demo',
        apiKey: 'sk-demo-1234567890',
        language: 'zh-CN'
      }
      const backend = AlibabaRealtimeSpeechRecognizerBackend.createForTest(config, transport)
      const listener = new FakeRecordingListener()

      await backend.start(listener)

      expect(transport.connectUrl).assertEqual('wss://dashscope.aliyuncs.com/api-ws/v1/inference')
      expect(transport.connectHeaders?.Authorization).assertEqual('Bearer sk-demo-1234567890')
      expect(transport.connectHeaders?.workspaceIdHeader).assertEqual('ws-cn-demo')
    })
  })
}
