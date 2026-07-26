# Recording Closed Loop M2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a durable recording workflow with local audio preservation, streaming transcription, a recording library/detail flow, and AI-generated notes that link back to their source recording.

**Architecture:** Keep the recording domain separate from the legacy note/todo preferences store. `preferences` continues to own notes, todos, and light settings; a new `relationalStore` slice owns recordings, transcripts, and note-recording links. Runtime recording uses `AudioCapturer` to stream PCM frames into both a sandbox audio file writer and a Core Speech Kit streaming recognizer so audio survives ASR or AI failure.

**Tech Stack:** ArkTS, ArkUI, `@kit.ArkData` `relationalStore`, `@kit.AudioKit` `audio.AudioCapturer`, `@kit.CoreSpeechKit` `speechRecognizer.writeAudio`, `@kit.CoreFileKit` file I/O, existing `AIService`, Hypium tests, DevEco Studio manual acceptance.

---

### Task 1: Recording domain primitives

**Files:**
- Create: `entry/src/main/ets/services/recording/RecordingTypes.ets`
- Create: `entry/src/main/ets/services/recording/RecordingTranscriptReducer.ets`
- Create: `entry/src/test/services/recording/RecordingTranscriptReducer.test.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing tests**

```ts
describe('RecordingTranscriptReducer', () => {
  it('keeps the latest partial text without losing committed final text', 0, () => {
    let state = createRecordingTranscriptState();
    state = applyRecordingTranscriptResult(state, { result: '今天讨论', isFinal: false, isLast: false });
    state = applyRecordingTranscriptResult(state, { result: '今天讨论路线图', isFinal: true, isLast: false });
    state = applyRecordingTranscriptResult(state, { result: '接下来做录音闭环', isFinal: true, isLast: true });

    expect(getRecordingTranscriptText(state)).assertEqual('今天讨论路线图\n接下来做录音闭环');
    expect(state.status).assertEqual('ready');
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`
Expected: FAIL because the recording transcript reducer files do not exist yet.

- [ ] **Step 3: Write minimal implementation**

```ts
export type RecordingLifecycleState = 'draft' | 'recording' | 'pendingTranscription' | 'transcriptionFailed' | 'ready' | 'organizationFailed';

export interface RecordingTranscriptState {
  committedSegments: string[];
  partialText: string;
  status: RecordingLifecycleState;
}
```

- [ ] **Step 4: Re-run the tests**

Run: `hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`
Expected: PASS for `RecordingTranscriptReducer` tests.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/services/recording/RecordingTypes.ets entry/src/main/ets/services/recording/RecordingTranscriptReducer.ets entry/src/test/services/recording/RecordingTranscriptReducer.test.ets entry/src/test/List.test.ets
git commit -m "feat: add recording transcript primitives"
```

### Task 2: RDB storage and repository

**Files:**
- Create: `entry/src/main/ets/models/Recording.ets`
- Create: `entry/src/main/ets/services/recording/RecordingRepository.ets`
- Create: `entry/src/main/ets/services/recording/RecordingRepositoryFactory.ets`
- Create: `entry/src/test/services/recording/RecordingRepository.test.ets`
- Modify: `entry/src/main/ets/services/DataService.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing tests**

```ts
describe('RecordingRepository', () => {
  it('persists recordings, transcript text, and note links independently', 0, async () => {
    const repo = new InMemoryRecordingRepository();
    await repo.saveRecording({ id: 'r1', title: '会后整理', state: 'ready', transcriptText: '讨论 M2', audioPath: 'recordings/r1.wav' });
    await repo.linkNote('r1', 'n1');

    const recording = await repo.getRecording('r1');
    const linkedNotes = await repo.listLinkedNoteIds('r1');

    expect(recording?.transcriptText).assertEqual('讨论 M2');
    expect(linkedNotes[0]).assertEqual('n1');
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`
Expected: FAIL because repository interfaces and test doubles do not exist yet.

- [ ] **Step 3: Write minimal implementation**

```ts
// RecordingRepository owns create tables, CRUD, and note-recording links.
// DataService keeps note/todo/preferences methods and exposes the repository init hook.
```

- [ ] **Step 4: Re-run the tests**

Run: `hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`
Expected: PASS for repository tests and Task 1 tests.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/models/Recording.ets entry/src/main/ets/services/recording/RecordingRepository.ets entry/src/main/ets/services/recording/RecordingRepositoryFactory.ets entry/src/main/ets/services/DataService.ets entry/src/test/services/recording/RecordingRepository.test.ets entry/src/test/List.test.ets
git commit -m "feat: add recording repository and rdb store"
```

### Task 3: Audio capture and streaming ASR session

**Files:**
- Create: `entry/src/main/ets/services/recording/StreamingSpeechRecognizerBackend.ets`
- Create: `entry/src/main/ets/services/recording/WaveFileWriter.ets`
- Create: `entry/src/main/ets/services/recording/RecordingSessionService.ets`
- Create: `entry/src/test/services/recording/WaveFileWriter.test.ets`
- Create: `entry/src/test/services/recording/RecordingSessionService.test.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing tests**

```ts
describe('RecordingSessionService', () => {
  it('streams partial transcript while preserving the audio asset path on stop', 0, async () => {
    const service = RecordingSessionService.createForTest(fakeCapturer, fakeRecognizer, fakeRepository, fakeWriter);
    await service.start('r1');
    fakeCapturer.emitPcm(new Uint8Array([1, 2, 3, 4]).buffer);
    fakeRecognizer.emitResult({ result: '灵感记录', isFinal: true, isLast: true });

    const summary = await service.stop();

    expect(summary.transcriptText).assertEqual('灵感记录');
    expect(summary.audioPath).assertEqual('recordings/r1.wav');
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`
Expected: FAIL because the session service and file writer do not exist yet.

- [ ] **Step 3: Write minimal implementation**

```ts
// AudioCapturer readData -> WaveFileWriter.append -> speechRecognizer.writeAudio
// stop() finalizes the wav header, calls finish(), and persists transcript status.
```

- [ ] **Step 4: Re-run the tests**

Run: `hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`
Expected: PASS for session and file writer tests.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/services/recording/StreamingSpeechRecognizerBackend.ets entry/src/main/ets/services/recording/WaveFileWriter.ets entry/src/main/ets/services/recording/RecordingSessionService.ets entry/src/test/services/recording/WaveFileWriter.test.ets entry/src/test/services/recording/RecordingSessionService.test.ets entry/src/test/List.test.ets
git commit -m "feat: add recording session pipeline"
```

### Task 4: Recording organization and source-linked notes

**Files:**
- Create: `entry/src/main/ets/services/recording/RecordingOrganizer.ets`
- Create: `entry/src/test/services/recording/RecordingOrganizer.test.ets`
- Modify: `entry/src/main/ets/services/AIService.ets`
- Modify: `entry/src/main/ets/services/DataService.ets`
- Modify: `entry/src/main/ets/components/NoteEditView.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing tests**

```ts
describe('RecordingOrganizer', () => {
  it('creates a note with a visible source-recording block and persists the link', 0, async () => {
    const note = await organizer.createNoteFromRecording({
      recordingId: 'r1',
      title: '周会录音',
      transcriptText: '我们确认 M2 主流程'
    });

    expect(note.content).assertContain('来源录音');
    expect(note.content).assertContain('周会录音');
    expect(linkedNoteIds[0]).assertEqual(note.id);
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`
Expected: FAIL because recording-note organization and source link creation do not exist yet.

- [ ] **Step 3: Write minimal implementation**

```ts
// Add AIService.generateStructuredNoteFromTranscript(...)
// RecordingOrganizer saves the Note through DataService and records a NoteRecordingLink row.
// NoteEditView renders a source-recording block when note content contains the recording marker.
```

- [ ] **Step 4: Re-run the tests**

Run: `hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`
Expected: PASS for organizer tests and earlier tests.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/services/recording/RecordingOrganizer.ets entry/src/main/ets/services/AIService.ets entry/src/main/ets/services/DataService.ets entry/src/main/ets/components/NoteEditView.ets entry/src/test/services/recording/RecordingOrganizer.test.ets entry/src/test/List.test.ets
git commit -m "feat: add source-linked recording notes"
```

### Task 5: Recording UI flow and navigation integration

**Files:**
- Create: `entry/src/main/ets/pages/RecordingCapturePage.ets`
- Create: `entry/src/main/ets/pages/RecordingLibraryPage.ets`
- Create: `entry/src/main/ets/pages/RecordingDetailPage.ets`
- Create: `entry/src/main/resources/base/media/microphone_center.svg`
- Modify: `entry/src/main/ets/pages/Index.ets`
- Modify: `entry/src/main/resources/base/profile/main_pages.json`
- Modify: `entry/src/main/module.json5`

- [ ] **Step 1: Write the failing/manual acceptance target**

```ts
// Manual target:
// 1. The phone home page shows a centered microphone action between Notes and Todos.
// 2. Tapping it opens RecordingCapturePage and starts recording immediately.
// 3. Stopping lands in RecordingDetailPage or RecordingLibraryPage with playable audio and transcript.
```

- [ ] **Step 2: Run the current app and verify the target is missing**

Run: DevEco Studio build/run
Expected: there is no middle microphone action or recording pages yet.

- [ ] **Step 3: Write minimal implementation**

```ts
// Index: split bottom bar into note button, center mic action, todo button.
// Capture page: duration, live transcript, stop/cancel, failure state.
// Library/detail pages: list recordings, playback controls, transcript, retry transcription, AI organize action.
```

- [ ] **Step 4: Re-run manual acceptance**

Run: DevEco Studio build/run
Expected: the recording closed loop is usable on device or emulator.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/pages/Index.ets entry/src/main/ets/pages/RecordingCapturePage.ets entry/src/main/ets/pages/RecordingLibraryPage.ets entry/src/main/ets/pages/RecordingDetailPage.ets entry/src/main/resources/base/profile/main_pages.json entry/src/main/resources/base/media/microphone_center.svg entry/src/main/module.json5
git commit -m "feat: add recording capture and library ui"
```

### Task 6: End-to-end verification and recovery polish

**Files:**
- Review all files above
- Optionally update: `docs/03-Roadmap.md` only if implementation scope shifts

- [ ] **Step 1: Run the local unit suite from a clean state**

Run:

```bash
hvigorw clean --no-daemon
hvigorw test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: PASS for all local unit tests, including the new recording tests.

- [ ] **Step 2: Run a debug build**

Run:

```bash
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```

Expected: debug HAP builds successfully.

- [ ] **Step 3: Manual checks in DevEco Studio**

- Start recording from the centered microphone on both Notes and Todos tabs.
- Verify live transcript updates while speaking.
- Stop and confirm the recording appears in the library with a playable file.
- Simulate AI failure or disconnect and verify the audio still remains.
- Generate a note and confirm the source-recording block navigates back to the detail page.

- [ ] **Step 4: Commit**

```bash
git add entry/src/main/ets entry/src/main/resources/base/profile/main_pages.json entry/src/test docs/superpowers/plans/2026-07-26-m2-recording-closed-loop.md
git commit -m "feat: complete m2 recording closed loop"
```
