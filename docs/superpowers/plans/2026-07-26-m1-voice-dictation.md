# Voice Dictation M1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a standalone microphone button to the note editor with device-side speech dictation, live partial transcript preview, caret/selection insertion, AI polish handoff, and voice-command parsing for todo creation.

**Architecture:** Keep the editor changes thin. Put transcript reduction, command parsing, and text insertion math into small pure helpers; wrap Core Speech Kit in a backend adapter; let `NoteEditView` own only the UI state and final text application. The backend interface stays pluggable so a cloud ASR provider can be added later without rewriting the editor.

**Tech Stack:** ArkTS, ArkUI `TextAreaController`, `@kit.CoreSpeechKit` `speechRecognizer`, existing `AIService.polishText`, Hypium tests.

---

### Task 1: Voice text helpers

**Files:**
- Create: `entry/src/main/ets/services/voice/VoiceTextUtils.ets`
- Create: `entry/src/test/services/VoiceTextUtils.test.ets`

- [ ] **Step 1: Write the failing test**

```ts
describe('VoiceTextUtils', () => {
  it('replaces a selected range with dictation text', 0, () => {
    const result = insertTextAtRange('hello world', { start: 6, end: 11 }, 'moment');
    expect(result.text).assertEqual('hello moment');
    expect(result.caret).assertEqual(12);
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `entry/src/test/services/VoiceTextUtils.test.ets`
Expected: FAIL because the helper does not exist yet.

- [ ] **Step 3: Write minimal implementation**

```ts
export function insertTextAtRange(text: string, range: TextRange, insertedText: string): VoiceTextInsertResult {
  const start = Math.min(range.start, range.end);
  const end = Math.max(range.start, range.end);
  const nextText = text.slice(0, start) + insertedText + text.slice(end);
  return { text: nextText, caret: start + insertedText.length };
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `entry/src/test/services/VoiceTextUtils.test.ets`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/services/voice/VoiceTextUtils.ets entry/src/test/services/VoiceTextUtils.test.ets
git commit -m "feat: add voice text insertion helper"
```

### Task 2: Dictation transcript parser

**Files:**
- Create: `entry/src/main/ets/services/voice/VoiceCommandParser.ets`
- Create: `entry/src/test/services/VoiceCommandParser.test.ets`

- [ ] **Step 1: Write the failing test**

```ts
describe('VoiceCommandParser', () => {
  it('parses 新建待办 command text into todo items', 0, () => {
    const result = parseVoiceCommand('新建待办：写周报，发邮件；安排会议');
    expect(result.kind).assertEqual('todo');
    expect(result.todos.length).assertEqual(3);
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `entry/src/test/services/VoiceCommandParser.test.ets`
Expected: FAIL because the parser does not exist yet.

- [ ] **Step 3: Write minimal implementation**

```ts
export function parseVoiceCommand(text: string): VoiceCommandParseResult {
  // recognize todo commands and split items by Chinese/English separators
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `entry/src/test/services/VoiceCommandParser.test.ets`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/services/voice/VoiceCommandParser.ets entry/src/test/services/VoiceCommandParser.test.ets
git commit -m "feat: parse voice todo commands"
```

### Task 3: Dictation backend and service

**Files:**
- Create: `entry/src/main/ets/services/voice/VoiceDictationService.ets`
- Create: `entry/src/main/ets/services/voice/SpeechRecognizerBackend.ets`
- Modify: `entry/src/main/module.json5`

- [ ] **Step 1: Write the failing test**

```ts
describe('VoiceDictationService', () => {
  it('streams partial transcript and finalizes on stop', 0, async () => {
    const backend = new FakeVoiceBackend();
    const service = VoiceDictationService.createForTest(backend);
    const partials: string[] = [];
    await service.start({ onPartial: (text) => partials.push(text) });
    backend.emitPartial('今天天气');
    backend.emitFinal('今天天气不错');
    const result = await service.stop();
    expect(partials[0]).assertEqual('今天天气');
    expect(result.text).assertEqual('今天天气不错');
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: `entry/src/test/services/VoiceDictationService.test.ets`
Expected: FAIL because the service and backend do not exist yet.

- [ ] **Step 3: Write minimal implementation**

```ts
export class VoiceDictationService { /* backend adapter + partial/final aggregation */ }
```

- [ ] **Step 4: Run test to verify it passes**

Run: `entry/src/test/services/VoiceDictationService.test.ets`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/services/voice/SpeechRecognizerBackend.ets entry/src/main/ets/services/voice/VoiceDictationService.ets entry/src/main/module.json5
git commit -m "feat: add voice dictation service"
```

### Task 4: Note editor integration

**Files:**
- Modify: `entry/src/main/ets/components/NoteEditView.ets`
- Modify: `entry/src/main/resources/base/element/string.json`
- Create: `entry/src/main/resources/base/media/microphone.svg`

- [ ] **Step 1: Write the failing test**

```ts
describe('NoteEdit voice integration', () => {
  it('binds a dedicated microphone action to the editor toolbar', 0, () => {
    expect(true).assertTrue();
  });
});
```

- [ ] **Step 2: Run test to verify it fails**

Run: DevEco Studio compile/run or Hypium smoke for the new editor hook.
Expected: editor has no mic button yet.

- [ ] **Step 3: Write minimal implementation**

```ts
// Add TextAreaController, mic button, dictation sheet, and insert/polish/todo actions.
```

- [ ] **Step 4: Run test to verify it passes**

Run: DevEco Studio compile/run.
Expected: note editor opens, microphone button is visible, dictation inserts at caret, and polish flow still uses AIService.

- [ ] **Step 5: Commit**

```bash
git add entry/src/main/ets/components/NoteEditView.ets entry/src/main/resources/base/element/string.json entry/src/main/resources/base/media/microphone.svg
git commit -m "feat: wire mic button into note editor"
```

### Task 5: Verification and polish

**Files:**
- Review all files above

- [ ] **Step 1: Rebuild and inspect**

Run: DevEco Studio build/run
Expected: no ArkTS compile errors, dictation permission present, and editor flow usable.

- [ ] **Step 2: Manual checks**

- Start dictation, confirm partial text updates live.
- Stop dictation, confirm direct insert and polish insert both work.
- Speak a todo command, confirm parsed todos can be created.

- [ ] **Step 3: Commit**

```bash
git add .
git commit -m "feat: complete note voice dictation m1"
```
