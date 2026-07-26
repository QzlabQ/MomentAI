# M2 Network Streaming ASR Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the current CoreSpeechKit-first recording transcription path with a network-backed Alibaba real-time WebSocket ASR path that supports live captions, 10+ minute capture, local audio preservation, and source-linked AI notes.

**Architecture:** Keep the existing recording closed loop, repository, playback, and AI organization flow. Add a dedicated ASR settings service plus an Alibaba WebSocket recognizer backend, then refactor the recording session and retry services to create recognizers from saved ASR config instead of hard-wiring `StreamingSpeechRecognizerBackend`.

**Tech Stack:** ArkTS, ArkUI, `@kit.ArkData` preferences and `relationalStore`, `@kit.AudioKit`, `@kit.NetworkKit` WebSocket client, existing `AIService`, Hypium tests, DevEco Studio manual acceptance, hvigor CLI via `node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js"`.

---

## File Structure

- Create: `entry/src/main/ets/services/asr/AsrConfig.ets`
  Responsibility: provider enums, config shape, validation helpers, and persisted defaults for network ASR.
- Create: `entry/src/main/ets/services/asr/AsrSettingsCodec.ets`
  Responsibility: lightweight reversible obfuscation for stored ASR credentials, mirroring the existing API key storage fallback pattern.
- Create: `entry/src/main/ets/services/asr/AsrSettingsService.ets`
  Responsibility: sync-access settings owner for ASR provider config, init from `Context`, save/clear config, and fail-fast validation before capture starts.
- Create: `entry/src/main/ets/services/asr/AlibabaRealtimeSpeechRecognizerBackend.ets`
  Responsibility: Harmony WebSocket adapter that connects to Alibaba real-time ASR, buffers pre-open audio, streams PCM, and normalizes vendor events into `RecordingTranscriptResultPayload`.
- Create: `entry/src/main/ets/services/asr/RecordingRecognizerFactory.ets`
  Responsibility: build the recording recognizer from saved ASR config and throw user-facing config errors when network ASR is not configured.
- Modify: `entry/src/main/ets/entryability/EntryAbility.ets`
  Responsibility: initialize `AsrSettingsService` alongside `ApiKeyService` and `DataService`.
- Modify: `entry/src/main/ets/models/Recording.ets`
  Responsibility: add `transcriptionSource` and `transcriptionStatus` metadata to persisted recordings.
- Modify: `entry/src/main/ets/services/recording/RecordingRepository.ets`
  Responsibility: carry the new transcription metadata through in-memory and repository interfaces.
- Modify: `entry/src/main/ets/services/recording/RecordingRepositoryFactory.ets`
  Responsibility: persist and read the new columns from the RDB store, including add-column migration for existing databases.
- Modify: `entry/src/main/ets/services/recording/RecordingSessionService.ets`
  Responsibility: stop constructing the device backend directly, use the recognizer factory, preserve audio on mid-session ASR failure, and persist cloud ASR metadata.
- Modify: `entry/src/main/ets/services/recording/RecordingRetryTranscriptionService.ets`
  Responsibility: re-run transcription through the cloud backend factory instead of replaying into CoreSpeechKit.
- Modify: `entry/src/main/ets/pages/Settings.ets`
  Responsibility: add a separate Chinese ASR settings section for Alibaba workspace ID and API key.
- Modify: `entry/src/main/ets/pages/RecordingCapturePage.ets`
  Responsibility: surface missing-config, connecting, streaming, and mid-session ASR failure states without dropping the recording flow.
- Modify: `entry/src/main/ets/pages/RecordingDetailPage.ets`
  Responsibility: show cloud transcription status, manual retry, and transcript-dependent AI actions.
- Modify: `entry/src/main/ets/pages/RecordingLibraryPage.ets`
  Responsibility: expose the new transcription status in the list so failed items are easy to retry.
- Modify: `entry/src/main/ets/services/recording/RecordingUiText.ets`
  Responsibility: add Chinese copy for ASR settings and cloud transcription states.
- Create: `entry/src/test/services/asr/AsrSettingsService.test.ets`
- Create: `entry/src/test/services/asr/AlibabaRealtimeSpeechRecognizerBackend.test.ets`
- Modify: `entry/src/test/services/recording/RecordingRepository.test.ets`
- Modify: `entry/src/test/services/recording/RecordingSessionService.test.ets`
- Modify: `entry/src/test/services/recording/RecordingRetryTranscriptionService.test.ets`
- Modify: `entry/src/test/services/recording/RecordingUiText.test.ets`
- Modify: `entry/src/test/List.test.ets`

### Task 1: ASR settings domain and startup initialization

**Files:**
- Create: `entry/src/main/ets/services/asr/AsrConfig.ets`
- Create: `entry/src/main/ets/services/asr/AsrSettingsCodec.ets`
- Create: `entry/src/main/ets/services/asr/AsrSettingsService.ets`
- Create: `entry/src/test/services/asr/AsrSettingsService.test.ets`
- Modify: `entry/src/main/ets/entryability/EntryAbility.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing tests**

```ts
import { describe, expect, it } from '@ohos/hypium'
import {
  AlibabaAsrConfig,
  createEmptyAlibabaAsrConfig
} from '../../../main/ets/services/asr/AsrConfig'
import {
  AsrSettingsPreferences,
  AsrSettingsService
} from '../../../main/ets/services/asr/AsrSettingsService'

class InMemoryAsrPreferences implements AsrSettingsPreferences {
  private store: Map<string, string> = new Map()

  getSync(key: string, defaultValue: string): string {
    return this.store.get(key) ?? defaultValue
  }

  async put(key: string, value: string): Promise<void> {
    this.store.set(key, value)
  }

  async delete(key: string): Promise<void> {
    this.store.delete(key)
  }

  async flush(): Promise<void> {}
}

export default function asrSettingsServiceTest() {
  describe('AsrSettingsService', () => {
    it('stores and restores a complete Alibaba ASR config', 0, async () => {
      const prefs = new InMemoryAsrPreferences()
      const service = AsrSettingsService.createForTest(prefs)
      const config: AlibabaAsrConfig = {
        provider: 'alibaba',
        workspaceId: 'ws-cn-demo',
        apiKey: 'sk-demo-1234567890',
        language: 'zh-CN'
      }

      await service.saveConfig(config)
      const restored = service.getConfig()

      expect(restored.workspaceId).assertEqual('ws-cn-demo')
      expect(restored.apiKey).assertEqual('sk-demo-1234567890')
      expect(service.hasUsableConfig()).assertTrue()
    })

    it('returns a Chinese validation message when workspace id is missing', 0, () => {
      const prefs = new InMemoryAsrPreferences()
      const service = AsrSettingsService.createForTest(prefs)
      const invalid = createEmptyAlibabaAsrConfig()
      invalid.apiKey = 'sk-demo-1234567890'

      expect(service.validateConfig(invalid)).assertEqual('请先配置 ASR 工作空间 ID')
      expect(service.hasUsableConfig()).assertFalse()
    })
  })
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: FAIL because `services/asr` does not exist and `List.test.ets` does not import the new test.

- [ ] **Step 3: Write minimal implementation**

```ts
// AsrConfig.ets
export type AsrProvider = 'alibaba'

export interface AlibabaAsrConfig {
  provider: AsrProvider
  workspaceId: string
  apiKey: string
  language: 'zh-CN'
}

export function createEmptyAlibabaAsrConfig(): AlibabaAsrConfig {
  return {
    provider: 'alibaba',
    workspaceId: '',
    apiKey: '',
    language: 'zh-CN'
  }
}

// AsrSettingsService.ets
export interface AsrSettingsPreferences {
  getSync(key: string, defaultValue: string): string
  put(key: string, value: string): Promise<void>
  delete(key: string): Promise<void>
  flush(): Promise<void>
}

export class AsrSettingsService {
  validateConfig(config: AlibabaAsrConfig): string {
    if (config.workspaceId.trim().length === 0) {
      return '请先配置 ASR 工作空间 ID'
    }
    if (!config.apiKey.trim().startsWith('sk-')) {
      return '请先配置有效的 ASR API Key'
    }
    return ''
  }
}
```

```ts
// EntryAbility.ets
AsrSettingsService.getInstance().init(this.context).catch((error: Object) => {
  console.error(`Failed to init AsrSettingsService: ${JSON.stringify(error)}`)
})
```

- [ ] **Step 4: Run test to verify it passes**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: PASS for `AsrSettingsService` tests and existing suites.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/services/asr/AsrConfig.ets entry/src/main/ets/services/asr/AsrSettingsCodec.ets entry/src/main/ets/services/asr/AsrSettingsService.ets entry/src/main/ets/entryability/EntryAbility.ets entry/src/test/services/asr/AsrSettingsService.test.ets entry/src/test/List.test.ets
git commit -m "feat: add asr settings service"
```

### Task 2: Persist cloud transcription metadata in recordings

**Files:**
- Modify: `entry/src/main/ets/models/Recording.ets`
- Modify: `entry/src/main/ets/services/recording/RecordingRepository.ets`
- Modify: `entry/src/main/ets/services/recording/RecordingRepositoryFactory.ets`
- Modify: `entry/src/test/services/recording/RecordingRepository.test.ets`

- [ ] **Step 1: Write the failing tests**

```ts
it('persists transcription source and transcription status with each recording', 0, async () => {
  const repo = createInMemoryRecordingRepository()

  await repo.saveRecording({
    id: 'r-cloud-1',
    title: '周会录音',
    audioPath: 'recordings/r-cloud-1.wav',
    transcriptText: '确认 M2 主路径',
    durationMs: 180000,
    state: 'ready',
    transcriptionSource: 'cloudRealtime',
    transcriptionStatus: 'ready',
    createdAt: 1,
    updatedAt: 2,
    lastError: '',
    latestNoteId: ''
  })

  const loaded = await repo.getRecording('r-cloud-1')

  expect(loaded?.transcriptionSource).assertEqual('cloudRealtime')
  expect(loaded?.transcriptionStatus).assertEqual('ready')
})
```

- [ ] **Step 2: Run test to verify it fails**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: FAIL because `Recording` and repository rows do not yet contain `transcriptionSource` or `transcriptionStatus`.

- [ ] **Step 3: Write minimal implementation**

```ts
// Recording.ets
export type RecordingTranscriptionSource = 'cloudRealtime' | 'deviceFallback'
export type RecordingTranscriptionStatus = 'idle' | 'streaming' | 'ready' | 'failed'

export interface Recording {
  // existing fields...
  transcriptionSource: RecordingTranscriptionSource
  transcriptionStatus: RecordingTranscriptionStatus
}

export function createRecording(...): Recording {
  return {
    // existing fields...
    transcriptionSource: 'cloudRealtime',
    transcriptionStatus: 'idle'
  }
}
```

```ts
// RecordingRepositoryFactory.ets
const ADD_TRANSCRIPTION_SOURCE_SQL = `ALTER TABLE ${RECORDING_TABLE} ADD COLUMN transcriptionSource TEXT NOT NULL DEFAULT 'cloudRealtime'`
const ADD_TRANSCRIPTION_STATUS_SQL = `ALTER TABLE ${RECORDING_TABLE} ADD COLUMN transcriptionStatus TEXT NOT NULL DEFAULT 'idle'`

await safeAddColumn(this.store, ADD_TRANSCRIPTION_SOURCE_SQL)
await safeAddColumn(this.store, ADD_TRANSCRIPTION_STATUS_SQL)
```

- [ ] **Step 4: Run test to verify it passes**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: PASS for repository tests and no regression in existing recording suites.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/models/Recording.ets entry/src/main/ets/services/recording/RecordingRepository.ets entry/src/main/ets/services/recording/RecordingRepositoryFactory.ets entry/src/test/services/recording/RecordingRepository.test.ets
git commit -m "feat: persist cloud transcription metadata"
```

### Task 3: Alibaba real-time WebSocket backend and recognizer factory

**Files:**
- Create: `entry/src/main/ets/services/asr/AlibabaRealtimeSpeechRecognizerBackend.ets`
- Create: `entry/src/main/ets/services/asr/RecordingRecognizerFactory.ets`
- Create: `entry/src/test/services/asr/AlibabaRealtimeSpeechRecognizerBackend.test.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing tests**

```ts
import { describe, expect, it } from '@ohos/hypium'
import {
  AlibabaRealtimeSpeechRecognizerBackend,
  AlibabaSocketTransport,
  AlibabaSocketTransportListener
} from '../../../main/ets/services/asr/AlibabaRealtimeSpeechRecognizerBackend'
import { RecordingRecognizerListener } from '../../../main/ets/services/recording/RecordingTypes'

class FakeAlibabaSocketTransport implements AlibabaSocketTransport {
  listener: AlibabaSocketTransportListener | null = null
  sentTextFrames: string[] = []
  sentBinaryFrames: Uint8Array[] = []

  setListener(listener: AlibabaSocketTransportListener): void {
    this.listener = listener
  }

  async connect(_url: string, _headers: Record<string, string>): Promise<void> {}

  async sendText(message: string): Promise<void> {
    this.sentTextFrames.push(message)
  }

  async sendBinary(buffer: ArrayBuffer): Promise<void> {
    this.sentBinaryFrames.push(new Uint8Array(buffer.slice(0)))
  }

  async close(): Promise<void> {}

  emitOpen(): void {
    this.listener?.onOpen()
  }

  emitMessage(message: string): void {
    this.listener?.onMessage(message)
  }
}

class FakeRecordingListener implements RecordingRecognizerListener {
  results: string[] = []
  finalFlags: boolean[] = []
  completeCount: number = 0

  onResult(result: { result: string; isFinal: boolean; isLast: boolean }): void {
    this.results.push(result.result)
    this.finalFlags.push(result.isFinal)
  }

  onComplete(): void {
    this.completeCount += 1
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
      const backend = AlibabaRealtimeSpeechRecognizerBackend.createForTest({
        workspaceId: 'ws-cn-demo',
        apiKey: 'sk-demo-1234567890',
        language: 'zh-CN'
      }, transport)
      const listener = new FakeRecordingListener()

      await backend.start(listener)
      await backend.writeAudio(createPcmChunk(640))
      expect(transport.sentBinaryFrames.length).assertEqual(0)

      transport.emitOpen()
      transport.emitMessage(JSON.stringify({ header: { event: 'task-started' } }))
      transport.emitMessage(JSON.stringify({ header: { event: 'result-generated' }, payload: { output: { text: '今天先录音', sentence_end: false } } }))
      transport.emitMessage(JSON.stringify({ header: { event: 'result-generated' }, payload: { output: { text: '今天先录音再整理', sentence_end: true } } }))

      await backend.stop()
      transport.emitMessage(JSON.stringify({ header: { event: 'task-finished' } }))

      expect(transport.sentTextFrames[0]).assertContain('"event":"run-task"')
      expect(transport.sentBinaryFrames.length > 0).assertTrue()
      expect(listener.results[0]).assertEqual('今天先录音')
      expect(listener.finalFlags[0]).assertFalse()
      expect(listener.results[1]).assertEqual('今天先录音再整理')
      expect(listener.finalFlags[1]).assertTrue()
      expect(listener.completeCount).assertEqual(1)
    })
  })
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: FAIL because the Alibaba backend and recognizer factory do not exist yet.

- [ ] **Step 3: Write minimal implementation**

```ts
// AlibabaRealtimeSpeechRecognizerBackend.ets
import { webSocket } from '@kit.NetworkKit'

export interface AlibabaSocketTransportListener {
  onOpen(): void
  onMessage(message: string): void
  onError(error: Error): void
  onClose(code: number, reason: string): void
}

export interface AlibabaSocketTransport {
  setListener(listener: AlibabaSocketTransportListener): void
  connect(url: string, headers: Record<string, string>): Promise<void>
  sendText(message: string): Promise<void>
  sendBinary(buffer: ArrayBuffer): Promise<void>
  close(): Promise<void>
}

// RecordingRecognizerFactory.ets
export class RecordingRecognizerFactory {
  static create(): StreamingRecordingRecognizerBackend {
    const config = AsrSettingsService.getInstance().getConfig()
    const validation = AsrSettingsService.getInstance().validateConfig(config)
    if (validation.length > 0) {
      throw new Error(validation)
    }
    return new AlibabaRealtimeSpeechRecognizerBackend(config)
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: PASS for the Alibaba backend test and no regression in existing LLM or recording tests.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/services/asr/AlibabaRealtimeSpeechRecognizerBackend.ets entry/src/main/ets/services/asr/RecordingRecognizerFactory.ets entry/src/test/services/asr/AlibabaRealtimeSpeechRecognizerBackend.test.ets entry/src/test/List.test.ets
git commit -m "feat: add alibaba realtime asr backend"
```

### Task 4: Refactor recording session and retry flows to use cloud ASR

**Files:**
- Modify: `entry/src/main/ets/services/recording/RecordingSessionService.ets`
- Modify: `entry/src/main/ets/services/recording/RecordingRetryTranscriptionService.ets`
- Modify: `entry/src/test/services/recording/RecordingSessionService.test.ets`
- Modify: `entry/src/test/services/recording/RecordingRetryTranscriptionService.test.ets`

- [ ] **Step 1: Write the failing tests**

```ts
it('keeps the local audio path when cloud ASR disconnects after capture has started', 0, async () => {
  const capturer = new FakeRecordingCapturer()
  const recognizer = new FakeStreamingRecognizer()
  const repository = createInMemoryRecordingRepository()
  const writer = new FakeRecordingWriter('recordings/r-cloud-drop.wav')
  const service = RecordingSessionService.createForTest(capturer, recognizer, repository, writer)

  await service.start('r-cloud-drop')
  capturer.emitPcm(createPcmBuffer([1, 2, 3, 4]))
  recognizer.emitError('network unavailable')

  const summary = await service.stop()
  const persisted = await repository.getRecording('r-cloud-drop')

  expect(summary.audioPath).assertEqual('recordings/r-cloud-drop.wav')
  expect(summary.state).assertEqual('transcriptionFailed')
  expect(persisted?.transcriptionSource).assertEqual('cloudRealtime')
  expect(persisted?.transcriptionStatus).assertEqual('failed')
})
```

```ts
it('marks successful retry transcription as cloudRealtime ready', 0, async () => {
  const repository = createInMemoryRecordingRepository()
  const recording = createRecording('r-retry', '会议回补', 'recordings/r-retry.wav', 'transcriptionFailed')
  recording.transcriptionSource = 'cloudRealtime'
  recording.transcriptionStatus = 'failed'
  await repository.saveRecording(recording)

  const recognizer = new FakeRetryRecognizer()
  const reader = new FakeRetryAudioFileReader(createPcmBytes(1280))
  const service = RecordingRetryTranscriptionService.createForTest(repository, recognizer, reader)

  const retryPromise = service.retry('r-retry')
  await recognizer.waitUntilStarted()
  recognizer.emitResult({ result: '补转写成功', isFinal: true, isLast: true })
  recognizer.emitComplete()

  const summary = await retryPromise
  const saved = await repository.getRecording('r-retry')

  expect(summary.state).assertEqual('ready')
  expect(saved?.transcriptionSource).assertEqual('cloudRealtime')
  expect(saved?.transcriptionStatus).assertEqual('ready')
})
```

- [ ] **Step 2: Run test to verify it fails**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: FAIL because session and retry services do not yet persist the new cloud transcription metadata.

- [ ] **Step 3: Write minimal implementation**

```ts
// RecordingSessionService.ets
static create(context: Context, repository: RecordingRepository): RecordingSessionService {
  return new RecordingSessionService(
    new DefaultRecordingAudioCapturer(),
    RecordingRecognizerFactory.create(),
    repository,
    (recordingId: string) => WaveFileWriter.createForContext(context, recordingId)
  )
}

this.currentRecording = createRecording(
  recordingId,
  createRecordingTitle(now),
  this.writer.getFilePath(),
  'recording'
)
this.currentRecording.transcriptionSource = 'cloudRealtime'
this.currentRecording.transcriptionStatus = 'streaming'
```

```ts
// onError and stop paths
const finalRecording: Recording = {
  ...recording,
  transcriptText: finalTranscriptText,
  state: finalState,
  transcriptionSource: 'cloudRealtime',
  transcriptionStatus: finalState === 'ready' ? 'ready' : 'failed',
  lastError: finalState === 'ready' ? '' : finalErrorMessage
}
```

```ts
// RecordingRetryTranscriptionService.ets
static create(repository: RecordingRepository): RecordingRetryTranscriptionService {
  return new RecordingRetryTranscriptionService(
    repository,
    RecordingRecognizerFactory.create(),
    new DefaultRecordingRetryAudioFileReader()
  )
}

const pendingRecording = this.buildRecordingSnapshot(recording, '', 'pendingTranscription', '')
pendingRecording.transcriptionSource = 'cloudRealtime'
pendingRecording.transcriptionStatus = 'streaming'
```

- [ ] **Step 4: Run test to verify it passes**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: PASS for session and retry transcription tests, including the new cloud metadata assertions.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/services/recording/RecordingSessionService.ets entry/src/main/ets/services/recording/RecordingRetryTranscriptionService.ets entry/src/test/services/recording/RecordingSessionService.test.ets entry/src/test/services/recording/RecordingRetryTranscriptionService.test.ets
git commit -m "feat: switch recording flow to cloud asr metadata"
```

### Task 5: Add ASR settings UI and cloud-state recording pages

**Files:**
- Modify: `entry/src/main/ets/pages/Settings.ets`
- Modify: `entry/src/main/ets/pages/RecordingCapturePage.ets`
- Modify: `entry/src/main/ets/pages/RecordingDetailPage.ets`
- Modify: `entry/src/main/ets/pages/RecordingLibraryPage.ets`
- Modify: `entry/src/main/ets/services/recording/RecordingUiText.ets`
- Modify: `entry/src/test/services/recording/RecordingUiText.test.ets`

- [ ] **Step 1: Write the failing tests and manual acceptance target**

```ts
it('returns Chinese copy for missing ASR config and cloud retry states', 0, () => {
  expect(RECORDING_UI_TEXT.asrPrivacyNotice).assertEqual('实时转写会将语音流发送到你配置的 ASR 服务，仅用于转写。')
  expect(RECORDING_UI_TEXT.missingAsrConfig).assertEqual('请先在设置中配置 ASR 工作空间 ID 和 API Key')
  expect(RECORDING_UI_TEXT.asrDisconnectedButRecording).assertEqual('实时转写已断开，录音仍在继续')
  expect(RECORDING_UI_TEXT.retryTranscription).assertEqual('重新转写')
})
```

```ts
// Manual target:
// 1. 设置页有独立“实时语音转写”配置区，不与 DeepSeek Key 混在一起。
// 2. 未配置 ASR 时，点击主页面录音按钮会直接提示缺少 ASR 配置。
// 3. 配置完成后，录音页展示“连接中”再进入实时转写。
// 4. 断网后页面提示“实时转写已断开，录音仍在继续”，停止后详情页仍可播放音频。
// 5. 详情页可手动重试转写，成功后可继续 AI 整理。
```

- [ ] **Step 2: Run test to verify it fails**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: FAIL because the new Chinese UI strings do not exist yet.

- [ ] **Step 3: Write minimal implementation**

```ts
// Settings.ets
@Local asrWorkspaceIdInput: string = ''
@Local asrApiKeyInput: string = ''
@Local asrStatusMessage: string = ''
@Local showAsrInput: boolean = false

Text(RECORDING_UI_TEXT.asrPrivacyNotice)
  .fontSize(12)
  .fontColor(ThemeManager.getInstance().colors.textTertiary)

async saveAsrConfig() {
  const service = AsrSettingsService.getInstance()
  await service.saveConfig({
    provider: 'alibaba',
    workspaceId: this.asrWorkspaceIdInput.trim(),
    apiKey: this.asrApiKeyInput.trim(),
    language: 'zh-CN'
  })
  this.asrStatusMessage = '实时语音转写配置已保存'
}
```

```ts
// RecordingCapturePage.ets
@Local isConnectingAsr: boolean = true

if (!AsrSettingsService.getInstance().hasUsableConfig()) {
  this.errorMessage = RECORDING_UI_TEXT.missingAsrConfig
  this.recordingState = 'transcriptionFailed'
  return
}

await this.sessionService.start(this.recordingId, {
  onPartial: (text: string) => {
    this.isConnectingAsr = false
    this.transcriptText = text
  }
})
```

```ts
// RecordingDetailPage.ets
if (this.recording?.transcriptionStatus === 'failed') {
  Text(this.recording.lastError.trim().length > 0
    ? this.recording.lastError
    : RECORDING_UI_TEXT.transcriptionUnavailable)
}
```

- [ ] **Step 4: Re-run tests and manual acceptance**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: PASS for `RecordingUiText` tests.

Manual run in DevEco Studio:

- Open Settings and save a valid Alibaba workspace ID plus API key.
- Start recording from the middle microphone button and confirm live transcript appears while speaking.
- Turn off network during recording and confirm the page shows the disconnect message while recording continues.
- Stop and confirm the detail page still plays audio and offers retry transcription.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/pages/Settings.ets entry/src/main/ets/pages/RecordingCapturePage.ets entry/src/main/ets/pages/RecordingDetailPage.ets entry/src/main/ets/pages/RecordingLibraryPage.ets entry/src/main/ets/services/recording/RecordingUiText.ets entry/src/test/services/recording/RecordingUiText.test.ets
git commit -m "feat: add cloud asr settings and recording states"
```

### Task 6: Full verification and build proof

**Files:**
- Review all files above
- Optionally update: `docs/03-Roadmap.md` only if implementation naming or acceptance wording shifts

- [ ] **Step 1: Run the local unit suite from a clean state**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" clean --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: PASS for all unit tests, including the new `services/asr` suite and existing recording tests.

- [ ] **Step 2: Run a debug build**

Run:

```bash
node "E:\\2026spring\\homo\\homo6.0.2\\DevEco Studio\\tools\\hvigor\\hvigor\\bin\\hvigor.js" assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: debug HAP builds successfully with no new compile errors.

- [ ] **Step 3: Manual acceptance in DevEco Studio**

- Configure Alibaba ASR once in Settings.
- Start a recording and verify text appears while speaking, not only after stop.
- Record for longer than 10 minutes and confirm the previous timeout failure does not recur.
- Disconnect network during capture and confirm the audio still saves.
- Open the saved recording, retry transcription if needed, and generate an AI note that still links back to the recording.

- [ ] **Step 4: Commit**

```bash
git add entry/src/main/ets entry/src/test docs/superpowers/plans/2026-07-26-m2-network-streaming-asr.md
git commit -m "feat: complete m2 network streaming asr"
```
