import { BusinessError } from '@kit.BasicServicesKit'
import { util } from '@kit.ArkTS'
import { webSocket } from '@kit.NetworkKit'
import { AlibabaAsrConfig } from './AsrConfig'
import {
  RecordingRecognizerListener,
  RecordingTranscriptResultPayload,
  StreamingRecordingRecognizerBackend
} from '../recording/RecordingTypes'

const ALIBABA_WS_URL: string = 'wss://dashscope.aliyuncs.com/api-ws/v1/inference'
const ALIBABA_MODEL: string = 'paraformer-realtime-v2'
const ALIBABA_STREAMING_MODE: string = 'duplex'
const ALIBABA_AUDIO_FORMAT: string = 'pcm'
const ALIBABA_SAMPLE_RATE: number = 16000

interface AlibabaTaskHeader {
  action?: string
  event?: string
  task_id?: string
  streaming?: string
  error_code?: string | number
  error_message?: string
}

export interface AlibabaSocketHeaders {
  Authorization: string
  workspaceIdHeader?: string
}

interface AlibabaTaskInput {}

interface AlibabaRunTaskParameters {
  format: string
  sample_rate: number
  language_hints: string[]
  semantic_punctuation_enabled: boolean
}

interface AlibabaRunTaskPayload {
  task_group?: string
  task?: string
  function?: string
  model?: string
  parameters?: AlibabaRunTaskParameters
  input?: AlibabaTaskInput
}

interface AlibabaClientMessage {
  header: AlibabaTaskHeader
  payload: AlibabaRunTaskPayload
}

interface AlibabaSentenceOutput {
  text?: string
  sentence_end?: boolean
}

interface AlibabaServerOutput {
  sentence?: AlibabaSentenceOutput
  text?: string
  sentence_end?: boolean
  message?: string
}

interface AlibabaServerPayload {
  output?: AlibabaServerOutput
}

interface AlibabaServerMessage {
  header?: AlibabaTaskHeader
  payload?: AlibabaServerPayload
}

interface TextDecoderApi {
  decodeToString: (input: Uint8Array) => string
}

interface HarmonySocketOpenValue {
  status: number
  message: string
}

interface HarmonySocketCloseValue {
  code: number
  reason: string
}

export interface AlibabaSocketTransportListener {
  onOpen(): void
  onMessage(message: string): void
  onError(error: Error): void
  onClose(code: number, reason: string): void
}

export interface AlibabaSocketTransport {
  setListener(listener: AlibabaSocketTransportListener): void
  connect(url: string, headers: AlibabaSocketHeaders): Promise<void>
  sendText(message: string): Promise<void>
  sendBinary(buffer: ArrayBuffer): Promise<void>
  close(): Promise<void>
}

class HarmonyAlibabaSocketTransport implements AlibabaSocketTransport {
  private readonly socket: webSocket.WebSocket = webSocket.createWebSocket()
  private readonly decoder: TextDecoderApi = util.TextDecoder.create('utf-8') as TextDecoderApi
  private listener: AlibabaSocketTransportListener | null = null

  constructor() {
    this.socket.on('open', (error: BusinessError, _value: Object): void => {
      if (error) {
        this.listener?.onError(new Error(error.message ?? 'Failed to open websocket'))
        return
      }
      this.listener?.onOpen()
    })

    this.socket.on('message', (error: BusinessError, value: string | ArrayBuffer): void => {
      if (error) {
        this.listener?.onError(new Error(error.message ?? 'Failed to receive websocket message'))
        return
      }

      const message: string = typeof value === 'string'
        ? value
        : this.decoder.decodeToString(new Uint8Array(value))
      this.listener?.onMessage(message)
    })

    this.socket.on('error', (error: BusinessError): void => {
      this.listener?.onError(new Error(error.message ?? 'Alibaba websocket error'))
    })

    this.socket.on('close', (error: BusinessError, value: webSocket.CloseResult): void => {
      if (error) {
        this.listener?.onError(new Error(error.message ?? 'Failed to close websocket'))
        return
      }
      const closeValue: HarmonySocketCloseValue = value as HarmonySocketCloseValue
      this.listener?.onClose(closeValue.code, closeValue.reason)
    })
  }

  setListener(listener: AlibabaSocketTransportListener): void {
    this.listener = listener
  }

  async connect(url: string, headers: AlibabaSocketHeaders): Promise<void> {
    const options: webSocket.WebSocketRequestOptions = {
      header: {
        Authorization: headers.Authorization,
        'X-DashScope-WorkSpace': headers.workspaceIdHeader ?? ''
      }
    }
    await this.socket.connect(url, options)
  }

  async sendText(message: string): Promise<void> {
    await this.socket.send(message)
  }

  async sendBinary(buffer: ArrayBuffer): Promise<void> {
    await this.socket.send(buffer)
  }

  async close(): Promise<void> {
    await this.socket.close()
  }
}

class AlibabaTransportListener implements AlibabaSocketTransportListener {
  private readonly owner: AlibabaRealtimeSpeechRecognizerBackend

  constructor(owner: AlibabaRealtimeSpeechRecognizerBackend) {
    this.owner = owner
  }

  onOpen(): void {
    void this.owner.handleTransportOpen()
  }

  onMessage(message: string): void {
    void this.owner.handleTransportMessage(message)
  }

  onError(error: Error): void {
    void this.owner.handleTransportError(error)
  }

  onClose(code: number, reason: string): void {
    void this.owner.handleTransportClose(code, reason)
  }
}

function copyBuffer(buffer: ArrayBuffer): ArrayBuffer {
  return buffer.slice(0)
}

function createTaskId(): string {
  const timestamp: string = Math.abs(Date.now()).toString(36)
  const randomSuffix: string = Math.abs(Math.floor(Math.random() * 1679616)).toString(36).padStart(4, '0')
  return `${timestamp}${randomSuffix}`.slice(-16)
}

function buildAlibabaUrl(_workspaceId: string): string {
  return ALIBABA_WS_URL
}

function buildAlibabaHeaders(apiKey: string, workspaceId: string): AlibabaSocketHeaders {
  const headers: AlibabaSocketHeaders = {
    Authorization: `Bearer ${apiKey}`,
    workspaceIdHeader: workspaceId
  }
  return headers
}

function createRunTaskMessage(taskId: string): string {
  const message: AlibabaClientMessage = {
    header: {
      action: 'run-task',
      task_id: taskId,
      streaming: ALIBABA_STREAMING_MODE
    },
    payload: {
      task_group: 'audio',
      task: 'asr',
      function: 'recognition',
      model: ALIBABA_MODEL,
      parameters: {
        format: ALIBABA_AUDIO_FORMAT,
        sample_rate: ALIBABA_SAMPLE_RATE,
        language_hints: ['zh'],
        semantic_punctuation_enabled: true
      },
      input: {}
    }
  }
  return JSON.stringify(message)
}

function createFinishTaskMessage(taskId: string): string {
  const message: AlibabaClientMessage = {
    header: {
      action: 'finish-task',
      task_id: taskId,
      streaming: ALIBABA_STREAMING_MODE
    },
    payload: {
      input: {}
    }
  }
  return JSON.stringify(message)
}

function parseServerMessage(rawMessage: string): AlibabaServerMessage {
  return JSON.parse(rawMessage) as AlibabaServerMessage
}

function getServerEvent(message: AlibabaServerMessage): string {
  return message.header?.event ?? ''
}

function getSentenceText(message: AlibabaServerMessage): string {
  const output: AlibabaServerOutput | undefined = message.payload?.output
  if (output?.sentence?.text !== undefined) {
    return output.sentence.text
  }
  return output?.text ?? ''
}

function isSentenceEnd(message: AlibabaServerMessage): boolean {
  const output: AlibabaServerOutput | undefined = message.payload?.output
  if (output?.sentence?.sentence_end !== undefined) {
    return output.sentence.sentence_end
  }
  return output?.sentence_end ?? false
}

function getServerErrorMessage(message: AlibabaServerMessage): string {
  const headerMessage: string = message.header?.error_message?.trim() ?? ''
  const payloadMessage: string = message.payload?.output?.message?.trim() ?? ''
  const baseMessage: string = headerMessage.length > 0
    ? headerMessage
    : payloadMessage.length > 0
      ? payloadMessage
      : 'Alibaba realtime ASR failed'
  const errorCode: string = `${message.header?.error_code ?? ''}`.trim()

  if (errorCode.length > 0 && !baseMessage.startsWith(`${errorCode}:`)) {
    return `${errorCode}: ${baseMessage}`
  }

  return baseMessage
}

export class AlibabaRealtimeSpeechRecognizerBackend implements StreamingRecordingRecognizerBackend {
  private readonly config: AlibabaAsrConfig
  private readonly transport: AlibabaSocketTransport
  private listener: RecordingRecognizerListener | null = null
  private pendingAudio: ArrayBuffer[] = []
  private taskId: string = ''
  private taskStarted: boolean = false
  private finishRequested: boolean = false
  private completed: boolean = false
  private canceled: boolean = false
  private operationChain: Promise<void> = Promise.resolve()

  constructor(
    config: AlibabaAsrConfig,
    transport: AlibabaSocketTransport = new HarmonyAlibabaSocketTransport()
  ) {
    this.config = config
    this.transport = transport
    this.transport.setListener(new AlibabaTransportListener(this))
  }

  static createForTest(
    config: AlibabaAsrConfig,
    transport: AlibabaSocketTransport
  ): AlibabaRealtimeSpeechRecognizerBackend {
    return new AlibabaRealtimeSpeechRecognizerBackend(config, transport)
  }

  async start(listener: RecordingRecognizerListener): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      this.listener = listener
      this.pendingAudio = []
      this.taskId = createTaskId()
      this.taskStarted = false
      this.finishRequested = false
      this.completed = false
      this.canceled = false
      await this.transport.connect(
        buildAlibabaUrl(this.config.workspaceId),
        buildAlibabaHeaders(this.config.apiKey, this.config.workspaceId)
      )
    })
  }

  async writeAudio(buffer: ArrayBuffer): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      if (this.completed || this.canceled) {
        return
      }

      const copied: ArrayBuffer = copyBuffer(buffer)
      if (!this.taskStarted) {
        this.pendingAudio.push(copied)
        return
      }

      await this.transport.sendBinary(copied)
    })
  }

  async stop(): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      if (this.completed || this.canceled || this.finishRequested) {
        return
      }

      this.finishRequested = true
      if (this.taskStarted) {
        await this.transport.sendText(createFinishTaskMessage(this.taskId))
      }
    })
  }

  async cancel(): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      if (this.canceled) {
        return
      }

      this.canceled = true
      this.completed = true
      this.pendingAudio = []
      await this.transport.close()
    })
  }

  async shutdown(): Promise<void> {
    await this.cancel()
    this.listener = null
  }

  async handleTransportOpen(): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      if (this.completed || this.canceled) {
        return
      }
      await this.transport.sendText(createRunTaskMessage(this.taskId))
    })
  }

  async handleTransportMessage(message: string): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      if (this.completed || this.canceled) {
        return
      }
      await this.handleServerMessage(message)
    })
  }

  async handleTransportError(error: Error): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      if (this.completed || this.canceled) {
        return
      }
      this.completed = true
      this.listener?.onError?.(error)
    })
  }

  async handleTransportClose(code: number, reason: string): Promise<void> {
    await this.enqueue(async (): Promise<void> => {
      if (this.completed || this.canceled) {
        return
      }
      this.completed = true
      const message: string = reason.length > 0 ? reason : `Alibaba websocket closed (${code})`
      this.listener?.onError?.(new Error(message))
    })
  }

  private async handleServerMessage(rawMessage: string): Promise<void> {
    const message: AlibabaServerMessage = parseServerMessage(rawMessage)
    const event: string = getServerEvent(message)

    if (event === 'task-started') {
      this.taskStarted = true
      await this.flushBufferedAudio()
      if (this.finishRequested) {
        await this.transport.sendText(createFinishTaskMessage(this.taskId))
      }
      return
    }

    if (event === 'result-generated') {
      const text: string = getSentenceText(message)
      if (text.trim().length === 0) {
        return
      }

      const payload: RecordingTranscriptResultPayload = {
        result: text,
        isFinal: isSentenceEnd(message),
        isLast: false
      }
      this.listener?.onResult(payload)
      return
    }

    if (event === 'task-finished') {
      this.completed = true
      this.taskStarted = false
      this.listener?.onComplete?.()
      return
    }

    if (event === 'task-failed') {
      this.completed = true
      this.listener?.onError?.(new Error(getServerErrorMessage(message)))
    }
  }

  private async flushBufferedAudio(): Promise<void> {
    for (let index = 0; index < this.pendingAudio.length; index++) {
      await this.transport.sendBinary(this.pendingAudio[index])
    }
    this.pendingAudio = []
  }

  private async enqueue(operation: () => Promise<void>): Promise<void> {
    const nextOperation: Promise<void> = this.operationChain.then(() => operation())
    this.operationChain = nextOperation.catch((_error: Object) => {})
    await nextOperation
  }
}
