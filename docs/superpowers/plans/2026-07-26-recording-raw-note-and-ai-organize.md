# Recording Raw Note And AI Organize Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Save a recording transcript as a raw linked note immediately after recording stops, while keeping AI organize as a separate note-generation action from both recording detail and note editing.

**Architecture:** Extend the existing `RecordingOrganizer` with a non-AI raw-transcript note path and keep the current AI note-generation path as a second, separate action. Trigger the raw note creation after a successful recording stop, then expose the AI organize action inside `NoteEditView` only for notes that already carry a recording source link.

**Tech Stack:** ArkTS, ArkUI, Hypium, existing `DataService` / `RecordingRepository` / `RecordingOrganizer`

---

### Task 1: Add organizer regression coverage

**Files:**
- Modify: `entry/src/test/services/recording/RecordingOrganizer.test.ets`

- [ ] **Step 1: Write the failing test**

Add a test for a new organizer method that saves the raw transcript unchanged:

```ts
it('creates a raw transcript note without rewriting the transcript', 0, async () => {
  const aiService: AIService = AIService.createForTest(new FakeRecordingOrganizerClient())
  const repository: RecordingRepository = createInMemoryRecordingRepository()
  const noteStore = new MemoryNoteStore()
  const organizer = RecordingOrganizer.createForTest(aiService, repository, noteStore)

  const note: Note = await organizer.createTranscriptNoteFromRecording({
    recordingId: 'r-raw',
    title: 'recording title',
    transcriptText: 'raw transcript body'
  })

  expect(note.title).assertEqual('recording title')
  expect(stripRecordingSourceBlock(note.content)).assertEqual('raw transcript body')
})
```

- [ ] **Step 2: Run test to verify it fails**

Run: `node "E:\2026spring\homo\homo6.0.2\DevEco Studio\tools\hvigor\hvigor\bin\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`

Expected: FAIL because `createTranscriptNoteFromRecording` does not exist yet.

- [ ] **Step 3: Write minimal implementation**

Extend `RecordingOrganizer` with:
- a shared helper that builds a note with the `<recording-source>` block
- `createTranscriptNoteFromRecording(...)`
- keep `createNoteFromRecording(...)` as the AI-structured variant

- [ ] **Step 4: Run test to verify it passes**

Run the same `hvigor test` command.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/services/recording/RecordingOrganizer.ets entry/src/test/services/recording/RecordingOrganizer.test.ets
git commit -m "feat: support raw transcript notes for recordings"
```

### Task 2: Auto-create raw notes after recording stops

**Files:**
- Modify: `entry/src/main/ets/pages/RecordingCapturePage.ets`

- [ ] **Step 1: Add the integration call**

After `sessionService.stop()` succeeds and before routing to `RecordingDetailPage`, fetch the recording and create a raw note when:
- `summary.state === 'ready'`
- transcript is non-empty
- there is no linked note yet

- [ ] **Step 2: Keep failure isolated**

If raw note creation fails, keep navigation working and surface a non-fatal error message instead of discarding the recording.

- [ ] **Step 3: Verify**

Run: `node "E:\2026spring\homo\homo6.0.2\DevEco Studio\tools\hvigor\hvigor\bin\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`

- [ ] **Step 4: Commit**

```bash
git add entry/src/main/ets/pages/RecordingCapturePage.ets
git commit -m "feat: auto-save recording transcript as raw note"
```

### Task 3: Add AI organize entry to NoteEditView

**Files:**
- Modify: `entry/src/main/ets/components/NoteEditView.ets`

- [ ] **Step 1: Add a source-recording-only AI action**

Show a new AI menu item only when `sourceRecordingId` exists, for example `整理录音笔记`.

- [ ] **Step 2: Reuse existing organizer**

Build the current visible note body from `title`, `content`, and `todoTexts`, then call `RecordingOrganizer.createNoteFromRecording(...)` so AI organize creates a new linked note instead of mutating the current one.

- [ ] **Step 3: Navigate to the organized note**

On success, open the newly generated note. On failure, show a toast.

- [ ] **Step 4: Verify**

Run:
- `node "E:\2026spring\homo\homo6.0.2\DevEco Studio\tools\hvigor\hvigor\bin\hvigor.js" test --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`
- `node "E:\2026spring\homo\homo6.0.2\DevEco Studio\tools\hvigor\hvigor\bin\hvigor.js" assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon`

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/components/NoteEditView.ets docs/superpowers/plans/2026-07-26-recording-raw-note-and-ai-organize.md
git commit -m "feat: add recording organize entry to note ai menu"
```
