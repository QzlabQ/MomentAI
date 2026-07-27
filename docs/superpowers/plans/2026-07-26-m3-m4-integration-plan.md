# M3 / M4 Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make M3 recording organization and M4 personal assistant official product paths inside the existing M2 recording flow, while removing duplicate user-facing entry points and keeping every generated note or assistant source traceable back to `recordingId`.

**Architecture:** Keep M2 as the owner of recording capture, ASR state, playback, repository storage, and raw transcript-note persistence. Integrate M3 and M4 only through three shared contracts: `OrganizationResult` for structured organization, `<recording-source>` for note source blocks, and `recordingId`-only routing for any recording jump. Add one reusable recording-organization sheet, one pure assistant route helper, and one pure recording-library section helper so the page files stay thin and the contract logic remains unit-testable.

**Tech Stack:** ArkTS, ArkUI `@Entry` / `@ComponentV2`, `DataService`, `RecordingOrganizeService`, `RecordingMaintenanceService`, `OrganizationHistoryStore`, `AssistantService`, Hypium, DevEco Studio build/test runner.

---

## Scope Check

This stays as one plan because the approved design couples M3 and M4 on the same product contracts:

- M3 and M4 both need recording-source jumps to use `recordingId`
- `RecordingDetailPage` and `NoteEditView` both need the same structured organization UI flow
- `RecordingLibraryPage` governance depends on M3 history but is driven by M2 recording state
- `AssistantPage` officialization is not complete until its recording sources open `RecordingDetailPage`

Each task below still produces a working increment that can be verified independently.

## File Structure

### Create

- `entry/src/main/ets/services/assistant/AssistantSourceRoute.ets`
  Pure route resolver from `RetrievedSource` to page url and params.
- `entry/src/test/services/assistant/AssistantSourceRoute.test.ets`
  Unit tests for note / todo / recording source routing.
- `entry/src/main/ets/services/recording/organize/RecordingLibrarySections.ets`
  Pure classifier that converts recordings, organization-history counts, and maintenance-plan output into `待整理 / 转写中 / 转写失败 / 已整理` buckets.
- `entry/src/test/services/recording/organize/RecordingLibrarySections.test.ets`
  Unit tests for the library classifier.
- `entry/src/main/ets/components/recording/RecordingOrganizationSheet.ets`
  Shared sheet component used by `RecordingDetailPage` and `NoteEditView` for template selection, preview, todo confirmation, and save.

### Modify

- `entry/src/main/ets/pages/AssistantPage.ets`
  Replace inline route branching with the new route helper.
- `entry/src/main/ets/pages/RecordingDetailPage.ets`
  Replace the old `RecordingOrganizer.createNoteFromRecording(...)` mainline with the M3 service flow.
- `entry/src/main/ets/components/NoteEditView.ets`
  Replace the old source-recording organize action with the M3 service flow and default “灵感整理”.
- `entry/src/main/ets/pages/RecordingLibraryPage.ets`
  Turn the page into the M3 governance entry with grouped sections and batch retry.
- `entry/src/main/ets/pages/Index.ets`
  Add a visible first-class home entry for `AssistantPage` without adding a new bottom tab and without replacing the center recording button.
- `entry/src/main/ets/pages/DeveloperFeatures.ets`
  Re-label `DeepSeekChat` as developer-only.
- `entry/src/main/ets/services/recording/RecordingUiText.ets`
  Centralize new organization and governance copy.
- `entry/src/test/List.test.ets`
  Register the two new test suites.
- `docs/06-M4实现说明.md`
  Mark `AssistantPage` as the official assistant path and `DeepSeekChat` as dev-only.
- `docs/07-M3录音整理实现与交接.md`
  Mark `RecordingDetailPage`, `NoteEditView`, and `RecordingLibraryPage` as the official M3 wiring points.

## Task 1: Lock The Assistant Source Route Contract

**Files:**
- Create: `entry/src/main/ets/services/assistant/AssistantSourceRoute.ets`
- Create: `entry/src/test/services/assistant/AssistantSourceRoute.test.ets`
- Modify: `entry/src/main/ets/pages/AssistantPage.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing route-helper test**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { RetrievedSource } from '../../../main/ets/models/Conversation';
import { resolveAssistantSourceRoute } from '../../../main/ets/services/assistant/AssistantSourceRoute';

function source(kind: 'note' | 'todo' | 'recording', id: string): RetrievedSource {
  return {
    kind,
    id,
    title: '',
    snippet: ''
  };
}

export default function assistantSourceRouteTest() {
  describe('AssistantSourceRoute', () => {
    it('routes note sources to NoteEdit', 0, () => {
      const route = resolveAssistantSourceRoute(source('note', 'n1'));
      expect(route.url).assertEqual('pages/NoteEdit');
      expect((route.params as Record<string, Object>)['noteId'] as string).assertEqual('n1');
    });

    it('routes todo sources to TodoEdit', 0, () => {
      const route = resolveAssistantSourceRoute(source('todo', 't1'));
      expect(route.url).assertEqual('pages/TodoEdit');
      expect((route.params as Record<string, Object>)['todoId'] as string).assertEqual('t1');
    });

    it('routes recording sources to RecordingDetailPage', 0, () => {
      const route = resolveAssistantSourceRoute(source('recording', 'r1'));
      expect(route.url).assertEqual('pages/RecordingDetailPage');
      expect((route.params as Record<string, Object>)['recordingId'] as string).assertEqual('r1');
    });
  });
}
```

- [ ] **Step 2: Register the new test in the suite list**

```ts
import assistantSourceRouteTest from './services/assistant/AssistantSourceRoute.test';
assistantSourceRouteTest();
```

- [ ] **Step 3: Run the new test and confirm it fails before the helper exists**

Run: `DevEco Studio -> entry/src/test/services/assistant/AssistantSourceRoute.test.ets -> Run`

Expected: compile fails because `AssistantSourceRoute.ets` does not exist yet.

- [ ] **Step 4: Implement the pure helper**

```ts
import { RetrievedSource } from '../../models/Conversation';

export interface AssistantSourceRouteTarget {
  url: string
  params: Record<string, Object>
}

export function resolveAssistantSourceRoute(source: RetrievedSource): AssistantSourceRouteTarget {
  if (source.kind === 'note') {
    return {
      url: 'pages/NoteEdit',
      params: { noteId: source.id }
    };
  }

  if (source.kind === 'todo') {
    return {
      url: 'pages/TodoEdit',
      params: { todoId: source.id }
    };
  }

  return {
    url: 'pages/RecordingDetailPage',
    params: { recordingId: source.id }
  };
}
```

- [ ] **Step 5: Route `AssistantPage` through the helper**

```ts
import { resolveAssistantSourceRoute } from '../services/assistant/AssistantSourceRoute';

private openSource(source: RetrievedSource): void {
  if (!this.uiContext) {
    return;
  }
  const target = resolveAssistantSourceRoute(source);
  this.uiContext.getRouter().pushUrl({
    url: target.url,
    params: target.params
  }).catch(() => {});
}
```

- [ ] **Step 6: Re-run the route test**

Run: `DevEco Studio -> entry/src/test/services/assistant/AssistantSourceRoute.test.ets -> Run`

Expected: all 3 cases PASS.

- [ ] **Step 7: Commit**

```bash
git add entry/src/main/ets/services/assistant/AssistantSourceRoute.ets entry/src/main/ets/pages/AssistantPage.ets entry/src/test/services/assistant/AssistantSourceRoute.test.ets entry/src/test/List.test.ets
git commit -m "feat: lock assistant source routing contract"
```

## Task 2: Add A Pure Library Section Classifier For M3 Governance

**Files:**
- Create: `entry/src/main/ets/services/recording/organize/RecordingLibrarySections.ets`
- Create: `entry/src/test/services/recording/organize/RecordingLibrarySections.test.ets`
- Modify: `entry/src/test/List.test.ets`

- [ ] **Step 1: Write the failing classifier test**

```ts
import { describe, it, expect } from '@ohos/hypium';
import { Recording, createRecording } from '../../../../main/ets/models/Recording';
import { MaintenancePlan } from '../../../../main/ets/services/recording/organize/RecordingMaintenanceService';
import {
  buildRecordingLibrarySections,
  RecordingLibrarySections
} from '../../../../main/ets/services/recording/organize/RecordingLibrarySections';

function readyRecording(id: string, updatedAt: number): Recording {
  const recording = createRecording(id, `录音-${id}`, `${id}.wav`, 'ready');
  recording.transcriptText = '可整理转写';
  recording.transcriptionStatus = 'ready';
  recording.updatedAt = updatedAt;
  return recording;
}

export default function recordingLibrarySectionsTest() {
  describe('RecordingLibrarySections', () => {
    it('places ready recordings without organization history into toOrganize', 0, () => {
      const sections: RecordingLibrarySections = buildRecordingLibrarySections(
        [readyRecording('r1', 200)],
        {},
        { retryable: [], cleanable: [] } as MaintenancePlan
      );
      expect(sections.toOrganize.length).assertEqual(1);
      expect(sections.toOrganize[0].recording.id).assertEqual('r1');
    });

    it('places pending-transcription recordings into pending', 0, () => {
      const sections: RecordingLibrarySections = buildRecordingLibrarySections(
        [readyRecording('r1', 200)],
        {},
        {
          retryable: [
            {
              recordingId: 'r1',
              title: '录音-r1',
              state: 'pendingTranscription',
              reason: 'pendingTranscription'
            }
          ],
          cleanable: []
        } as MaintenancePlan
      );
      expect(sections.pending.length).assertEqual(1);
      expect(sections.pending[0].recording.id).assertEqual('r1');
    });

    it('places failed recordings into failed', 0, () => {
      const sections: RecordingLibrarySections = buildRecordingLibrarySections(
        [readyRecording('r3', 90)],
        {},
        {
          retryable: [
            {
              recordingId: 'r3',
              title: '录音-r3',
              state: 'transcriptionFailed',
              reason: 'transcriptionFailed'
            }
          ],
          cleanable: []
        } as MaintenancePlan
      );
      expect(sections.failed.length).assertEqual(1);
      expect(sections.failed[0].recording.id).assertEqual('r3');
    });

    it('places recordings with history into organized', 0, () => {
      const sections: RecordingLibrarySections = buildRecordingLibrarySections(
        [readyRecording('r2', 100)],
        { r2: 2 },
        { retryable: [], cleanable: [] } as MaintenancePlan
      );
      expect(sections.organized.length).assertEqual(1);
      expect(sections.organized[0].historyCount).assertEqual(2);
    });
  });
}
```

- [ ] **Step 2: Register the new test in the suite list**

```ts
import recordingLibrarySectionsTest from './services/recording/organize/RecordingLibrarySections.test';
recordingLibrarySectionsTest();
```

- [ ] **Step 3: Run the new test and confirm it fails before the helper exists**

Run: `DevEco Studio -> entry/src/test/services/recording/organize/RecordingLibrarySections.test.ets -> Run`

Expected: compile fails because `RecordingLibrarySections.ets` does not exist yet.

- [ ] **Step 4: Implement the pure classifier**

```ts
import { Recording } from '../../../models/Recording';
import { MaintenancePlan } from './RecordingMaintenanceService';

export interface RecordingLibraryItem {
  recording: Recording
  historyCount: number
  retryReason: '' | 'pendingTranscription' | 'transcriptionFailed' | 'organizationFailed'
}

export interface RecordingLibrarySections {
  toOrganize: RecordingLibraryItem[]
  pending: RecordingLibraryItem[]
  failed: RecordingLibraryItem[]
  organized: RecordingLibraryItem[]
}

function buildRetryMap(
  plan: MaintenancePlan
): Record<string, 'pendingTranscription' | 'transcriptionFailed' | 'organizationFailed'> {
  const map: Record<string, 'pendingTranscription' | 'transcriptionFailed' | 'organizationFailed'> = {};
  for (const candidate of plan.retryable) {
    map[candidate.recordingId] = candidate.reason;
  }
  return map;
}

export function buildRecordingLibrarySections(
  recordings: Recording[],
  historyCounts: Record<string, number>,
  plan: MaintenancePlan
): RecordingLibrarySections {
  const retryMap = buildRetryMap(plan);
  const toOrganize: RecordingLibraryItem[] = [];
  const pending: RecordingLibraryItem[] = [];
  const failed: RecordingLibraryItem[] = [];
  const organized: RecordingLibraryItem[] = [];

  for (const recording of recordings) {
    const historyCount = historyCounts[recording.id] ?? 0;
    const item: RecordingLibraryItem = {
      recording,
      historyCount,
      retryReason: retryMap[recording.id] ?? ''
    };

    if (item.retryReason === 'pendingTranscription') {
      pending.push(item);
      continue;
    }

    if (item.retryReason === 'transcriptionFailed' || item.retryReason === 'organizationFailed') {
      failed.push(item);
      continue;
    }

    if (recording.transcriptionStatus !== 'ready') {
      continue;
    }

    if (recording.transcriptText.trim().length === 0) {
      continue;
    }

    if (historyCount > 0) {
      organized.push(item);
    } else {
      toOrganize.push(item);
    }
  }

  return { toOrganize, pending, failed, organized };
}
```

- [ ] **Step 5: Re-run the classifier test**

Run: `DevEco Studio -> entry/src/test/services/recording/organize/RecordingLibrarySections.test.ets -> Run`

Expected: all 3 cases PASS.

- [ ] **Step 6: Commit**

```bash
git add entry/src/main/ets/services/recording/organize/RecordingLibrarySections.ets entry/src/test/services/recording/organize/RecordingLibrarySections.test.ets entry/src/test/List.test.ets
git commit -m "feat: add recording library section classifier"
```

## Task 3: Replace `RecordingDetailPage` With The Official M3 Organization Flow

**Files:**
- Create: `entry/src/main/ets/components/recording/RecordingOrganizationSheet.ets`
- Modify: `entry/src/main/ets/pages/RecordingDetailPage.ets`
- Modify: `entry/src/main/ets/services/recording/RecordingUiText.ets`

- [ ] **Step 1: Add organization strings to `RecordingUiText`**

```ts
organizeTemplateTitle: string
organizeRunButton: string
organizeSaveButton: string
organizePreviewTitle: string
organizeTitleLabel: string
organizeSummaryTitle: string
organizeDecisionsTitle: string
organizeQuestionsTitle: string
organizeTodoTitle: string
organizeTemplateMeeting: string
organizeTemplateIdea: string
organizeTemplateCall: string
organizeSaveSuccess: string
```

```ts
organizeTemplateTitle: '整理模板',
organizeRunButton: '开始整理',
organizeSaveButton: '保存整理结果',
organizePreviewTitle: '整理预览',
organizeTitleLabel: '笔记标题',
organizeSummaryTitle: '摘要',
organizeDecisionsTitle: '决策',
organizeQuestionsTitle: '未决问题',
organizeTodoTitle: '待办建议',
organizeTemplateMeeting: '会议纪要',
organizeTemplateIdea: '灵感整理',
organizeTemplateCall: '通话要点',
organizeSaveSuccess: '录音整理已保存'
```

- [ ] **Step 2: Create the shared `RecordingOrganizationSheet` component**

```ts
import {
  OrganizationResult,
  OrganizationTemplateId
} from '../../models/RecordingOrganization';
import { RECORDING_UI_TEXT } from '../../services/recording/RecordingUiText';
import { ThemeManager } from '../../theme/Theme';

@ComponentV2
export struct RecordingOrganizationSheet {
  @Param titleText: string = ''
  @Param templateId: OrganizationTemplateId = 'meetingMinutes'
  @Param draftTitle: string = ''
  @Param isRunning: boolean = false
  @Param result: OrganizationResult | null = null
  @Param selectedTodoIds: string[] = []
  @Event onTemplateIdChange: (value: OrganizationTemplateId) => void = () => {}
  @Event onDraftTitleChange: (value: string) => void = () => {}
  @Event onToggleTodo: (todoId: string) => void = () => {}
  @Event onRun: () => void = () => {}
  @Event onSave: () => void = () => {}
  @Event onClose: () => void = () => {}

  private isSelected(todoId: string): boolean {
    return this.selectedTodoIds.includes(todoId);
  }

  @Builder
  private templateChip(id: OrganizationTemplateId, label: string) {
    Text(label)
      .fontSize(14)
      .fontColor(this.templateId === id
        ? ThemeManager.getInstance().colors.textOnPrimary
        : ThemeManager.getInstance().colors.textPrimary)
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .backgroundColor(this.templateId === id
        ? ThemeManager.getInstance().colors.primary
        : ThemeManager.getInstance().colors.surfaceSoft)
      .borderRadius(10)
      .onClick(() => {
        this.onTemplateIdChange(id);
      });
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text(this.titleText)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .width('100%');

        Row({ space: 8 }) {
          this.templateChip('meetingMinutes', RECORDING_UI_TEXT.organizeTemplateMeeting);
          this.templateChip('ideaDigest', RECORDING_UI_TEXT.organizeTemplateIdea);
          this.templateChip('callHighlights', RECORDING_UI_TEXT.organizeTemplateCall);
        }
        .width('100%');

        Button(this.isRunning ? RECORDING_UI_TEXT.aiOrganizing : RECORDING_UI_TEXT.organizeRunButton)
          .width('100%')
          .height(44)
          .enabled(!this.isRunning)
          .onClick(() => {
            this.onRun();
          });

        if (this.result !== null) {
          Column({ space: 10 }) {
            Text(RECORDING_UI_TEXT.organizePreviewTitle)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .width('100%');

            Text(RECORDING_UI_TEXT.organizeTitleLabel)
              .fontSize(13)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .width('100%');

            TextInput({ text: this.draftTitle, placeholder: '输入整理后笔记标题' })
              .width('100%')
              .height(44)
              .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
              .borderRadius(10)
              .padding({ left: 12, right: 12 })
              .onChange((value: string) => {
                this.onDraftTitleChange(value);
              });

            Text(RECORDING_UI_TEXT.organizeSummaryTitle)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .width('100%');
            Text(this.result.summary)
              .fontSize(14)
              .lineHeight(22)
              .width('100%');

            Text(RECORDING_UI_TEXT.organizeDecisionsTitle)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .width('100%');
            ForEach(this.result.decisions, (decision: string, index: number) => {
              Text(`${index + 1}. ${decision}`)
                .fontSize(14)
                .width('100%');
            }, (decision: string, index: number) => `${decision}-${index}`);

            Text(RECORDING_UI_TEXT.organizeQuestionsTitle)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .width('100%');
            ForEach(this.result.openQuestions, (question: string, index: number) => {
              Text(`${index + 1}. ${question}`)
                .fontSize(14)
                .width('100%');
            }, (question: string, index: number) => `${question}-${index}`);

            Text(RECORDING_UI_TEXT.organizeTodoTitle)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .width('100%');
            ForEach(this.result.todoSuggestions, (todo, index: number) => {
              Row({ space: 8 }) {
                Checkbox()
                  .select(this.isSelected(todo.id))
                  .onChange(() => {
                    this.onToggleTodo(todo.id);
                  });
                Text(todo.title)
                  .fontSize(14)
                  .layoutWeight(1);
              }
              .width('100%');
            }, (todo, index: number) => `${todo.id}-${index}`);

            Button(RECORDING_UI_TEXT.organizeSaveButton)
              .width('100%')
              .height(44)
              .enabled(!this.isRunning && this.draftTitle.trim().length > 0)
              .onClick(() => {
                this.onSave();
              });
          }
          .width('100%');
        }

        Button(RECORDING_UI_TEXT.cancelButton)
          .type(ButtonType.Normal)
          .width('100%')
          .height(40)
          .onClick(() => {
            this.onClose();
          });
      }
      .width('100%')
      .padding(20)
      .backgroundColor(ThemeManager.getInstance().colors.surface);
    }
  }
}
```

- [ ] **Step 3: Add M3 state to `RecordingDetailPage`**

```ts
import {
  OrganizationResult,
  OrganizationTemplateId
} from '../models/RecordingOrganization';
import { RecordingOrganizeService } from '../services/recording/organize/RecordingOrganizeService';
import { OrganizationHistoryStore } from '../services/recording/organize/OrganizationHistoryStore';
import { RecordingOrganizationSheet } from '../components/recording/RecordingOrganizationSheet';

@Local showOrganizeSheet: boolean = false
@Local organizeTemplateId: OrganizationTemplateId = 'meetingMinutes'
@Local organizeResult: OrganizationResult | null = null
@Local organizeDraftTitle: string = ''
@Local selectedTodoIds: string[] = []
private historyStore: OrganizationHistoryStore = new OrganizationHistoryStore()
```

- [ ] **Step 4: Initialize the history store and add the M3 service actions**

```ts
async aboutToAppear() {
  this.uiContext = this.getUIContext();
  const hostContext = this.uiContext?.getHostContext();
  if (hostContext) {
    await this.historyStore.init(hostContext);
  }
  const params = this.uiContext?.getRouter().getParams() as Record<string, Object>;
  this.recordingId = (params?.['recordingId'] as string) || '';
  await this.loadRecording();
}

private openOrganizationSheet(): void {
  this.organizeTemplateId = 'meetingMinutes';
  this.organizeResult = null;
  this.organizeDraftTitle = '';
  this.selectedTodoIds = [];
  this.showOrganizeSheet = true;
}

private async runOrganization(): Promise<void> {
  if (this.recording === null) {
    return;
  }
  this.isOrganizing = true;
  this.errorMessage = '';
  try {
    const service = RecordingOrganizeService.createWithRepository(
      DataService.getInstance().getRecordingRepository()
    );
    const result = await service.organize({
      recordingId: this.recording.id,
      recordingTitle: this.recording.title,
      transcriptText: this.recording.transcriptText,
      templateId: this.organizeTemplateId
    });
    this.organizeResult = result;
    this.organizeDraftTitle = result.title;
    this.selectedTodoIds = result.todoSuggestions.map(todo => todo.id);
  } catch (error) {
    this.errorMessage = error instanceof Error ? error.message : '录音整理失败';
  } finally {
    this.isOrganizing = false;
  }
}

private async saveOrganization(): Promise<void> {
  if (this.organizeResult === null) {
    return;
  }
  this.isOrganizing = true;
  this.errorMessage = '';
  try {
    const service = RecordingOrganizeService.createWithRepository(
      DataService.getInstance().getRecordingRepository()
    );
    this.organizeResult.title = this.organizeDraftTitle.trim();
    const savedNote = await service.saveAsNote(this.organizeResult);
    await service.confirmTodos(this.organizeResult, this.selectedTodoIds);
    await this.historyStore.save(this.organizeResult);
    this.showOrganizeSheet = false;
    await this.loadRecording();
    this.openLinkedNote(savedNote.id);
  } catch (error) {
    this.errorMessage = error instanceof Error ? error.message : '录音整理保存失败';
  } finally {
    this.isOrganizing = false;
  }
}
```

- [ ] **Step 5: Replace the old button behavior with the shared sheet**

```ts
Button(this.isOrganizing ? RECORDING_UI_TEXT.aiOrganizing : RECORDING_UI_TEXT.aiOrganize)
  .backgroundColor(ThemeManager.getInstance().colors.primary)
  .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
  .layoutWeight(1)
  .height(44)
  .borderRadius(14)
  .enabled(!this.isOrganizing && canRecordingUseAi(this.recording))
  .onClick(() => {
    this.openOrganizationSheet();
  });

if (this.showOrganizeSheet) {
  RecordingOrganizationSheet({
    titleText: '整理录音',
    templateId: this.organizeTemplateId,
    draftTitle: this.organizeDraftTitle,
    isRunning: this.isOrganizing,
    result: this.organizeResult,
    selectedTodoIds: this.selectedTodoIds,
    onTemplateIdChange: (value: OrganizationTemplateId) => {
      this.organizeTemplateId = value;
    },
    onDraftTitleChange: (value: string) => {
      this.organizeDraftTitle = value;
    },
    onToggleTodo: (todoId: string) => {
      if (this.selectedTodoIds.includes(todoId)) {
        this.selectedTodoIds = this.selectedTodoIds.filter(id => id !== todoId);
      } else {
        this.selectedTodoIds = [...this.selectedTodoIds, todoId];
      }
    },
    onRun: () => {
      void this.runOrganization();
    },
    onSave: () => {
      void this.saveOrganization();
    },
    onClose: () => {
      this.showOrganizeSheet = false;
    }
  });
}
```

- [ ] **Step 6: Build and manually verify the detail-page path**

Run: `DevEco Studio -> Build > Build Hap(s)/APP(s)`

Expected: build succeeds in the Build tab.

Manual acceptance:
- Open a ready recording in `RecordingDetailPage`
- Tap `AI 整理`
- Keep the default “会议纪要” template and tap `开始整理`
- Verify the sheet shows title, summary, decisions, open questions, and todo suggestions
- Save the result and verify a new structured note opens
- Re-open the recording and confirm the original transcript is unchanged

- [ ] **Step 7: Commit**

```bash
git add entry/src/main/ets/components/recording/RecordingOrganizationSheet.ets entry/src/main/ets/pages/RecordingDetailPage.ets entry/src/main/ets/services/recording/RecordingUiText.ets
git commit -m "feat: wire recording detail page to M3 organization flow"
```

## Task 4: Replace The Note-Page Source-Recording Organize Path

**Files:**
- Modify: `entry/src/main/ets/components/NoteEditView.ets`
- Reuse: `entry/src/main/ets/components/recording/RecordingOrganizationSheet.ets`

- [ ] **Step 1: Replace the old imports with M3 service imports**

```ts
import {
  buildRecordingSourceBlock,
  parseRecordingSourceBlock,
  RecordingSourceLink,
  stripRecordingSourceBlock
} from '../services/recording/RecordingOrganizer';
import {
  OrganizationResult,
  OrganizationTemplateId
} from '../models/RecordingOrganization';
import { RecordingOrganizeService } from '../services/recording/organize/RecordingOrganizeService';
import { OrganizationHistoryStore } from '../services/recording/organize/OrganizationHistoryStore';
import { RecordingOrganizationSheet } from './recording/RecordingOrganizationSheet';
```

- [ ] **Step 2: Add note-page organization state**

```ts
@Local showRecordingSourceOrganizeSheet: boolean = false
@Local sourceOrganizeTemplateId: OrganizationTemplateId = 'ideaDigest'
@Local sourceOrganizeResult: OrganizationResult | null = null
@Local sourceOrganizeDraftTitle: string = ''
@Local sourceOrganizeSelectedTodoIds: string[] = []
private organizeHistoryStore: OrganizationHistoryStore = new OrganizationHistoryStore()
```

- [ ] **Step 3: Initialize the history store in `aboutToAppear`**

```ts
async aboutToAppear() {
  this.uiContext = this.getUIContext();
  this.applyKeyboardAvoidMode();
  this.predefinedTags = await DataService.getInstance().getAllTags();
  const hostContext = this.uiContext?.getHostContext();
  if (hostContext) {
    await this.organizeHistoryStore.init(hostContext);
  }
  await this.loadNote();
  if (this.isNew && this.uiContext && !this.isPreview) {
    this.uiContext.getFocusController().requestFocus('contentInput');
  }
}
```

- [ ] **Step 4: Replace `organizeSourceRecordingNote()` with the M3 organization flow**

```ts
private async organizeSourceRecordingNote(): Promise<void> {
  if (this.sourceRecordingId.length === 0 || this.isRecordingSourceOrganizing) {
    return;
  }

  const transcriptText: string = this.buildRecordingOrganizeTranscriptText();
  if (transcriptText.length === 0) {
    this.showToastMessage('当前笔记内容为空，无法整理录音');
    return;
  }

  this.isRecordingSourceOrganizing = true;
  try {
    const service = RecordingOrganizeService.createWithRepository(
      DataService.getInstance().getRecordingRepository()
    );
    const result = await service.organize({
      recordingId: this.sourceRecordingId,
      recordingTitle: this.sourceRecordingTitle.trim().length > 0 ? this.sourceRecordingTitle : this.title,
      transcriptText,
      templateId: this.sourceOrganizeTemplateId
    });
    this.sourceOrganizeResult = result;
    this.sourceOrganizeDraftTitle = result.title;
    this.sourceOrganizeSelectedTodoIds = result.todoSuggestions.map(todo => todo.id);
    this.showRecordingSourceOrganizeSheet = true;
  } catch (error) {
    this.showToastMessage(error instanceof Error ? error.message : '录音整理失败');
  } finally {
    this.isRecordingSourceOrganizing = false;
  }
}
```

- [ ] **Step 5: Save the M3 result as a new note**

```ts
private async saveSourceOrganization(): Promise<void> {
  if (this.sourceOrganizeResult === null) {
    return;
  }

  this.isRecordingSourceOrganizing = true;
  try {
    const service = RecordingOrganizeService.createWithRepository(
      DataService.getInstance().getRecordingRepository()
    );
    this.sourceOrganizeResult.title = this.sourceOrganizeDraftTitle.trim();
    const savedNote = await service.saveAsNote(this.sourceOrganizeResult);
    await service.confirmTodos(this.sourceOrganizeResult, this.sourceOrganizeSelectedTodoIds);
    await this.organizeHistoryStore.save(this.sourceOrganizeResult);
    this.showRecordingSourceOrganizeSheet = false;
    this.showToastMessage('AI 整理完成');
    this.openGeneratedNoteDetail(savedNote.id);
  } catch (error) {
    this.showToastMessage(error instanceof Error ? error.message : '录音整理保存失败');
  } finally {
    this.isRecordingSourceOrganizing = false;
  }
}
```

- [ ] **Step 6: Replace the AI menu action with the shared sheet**

```ts
Row() {
  Text(this.isRecordingSourceOrganizing ? '整理录音中...' : '整理录音笔记')
    .fontSize(16)
    .fontColor(ThemeManager.getInstance().colors.textPrimary)
    .layoutWeight(1);
}
.width('100%')
.padding(12)
.onClick(() => {
  this.showAIMenu = false;
  this.sourceOrganizeTemplateId = 'ideaDigest';
  void this.organizeSourceRecordingNote();
});

if (this.showRecordingSourceOrganizeSheet) {
  RecordingOrganizationSheet({
    titleText: '整理录音笔记',
    templateId: this.sourceOrganizeTemplateId,
    draftTitle: this.sourceOrganizeDraftTitle,
    isRunning: this.isRecordingSourceOrganizing,
    result: this.sourceOrganizeResult,
    selectedTodoIds: this.sourceOrganizeSelectedTodoIds,
    onTemplateIdChange: (value: OrganizationTemplateId) => {
      this.sourceOrganizeTemplateId = value;
    },
    onDraftTitleChange: (value: string) => {
      this.sourceOrganizeDraftTitle = value;
    },
    onToggleTodo: (todoId: string) => {
      if (this.sourceOrganizeSelectedTodoIds.includes(todoId)) {
        this.sourceOrganizeSelectedTodoIds = this.sourceOrganizeSelectedTodoIds.filter(id => id !== todoId);
      } else {
        this.sourceOrganizeSelectedTodoIds = [...this.sourceOrganizeSelectedTodoIds, todoId];
      }
    },
    onRun: () => {
      void this.organizeSourceRecordingNote();
    },
    onSave: () => {
      void this.saveSourceOrganization();
    },
    onClose: () => {
      this.showRecordingSourceOrganizeSheet = false;
    }
  });
}
```

- [ ] **Step 7: Build and manually verify the note-page path**

Run: `DevEco Studio -> Build > Build Hap(s)/APP(s)`

Expected: build succeeds.

Manual acceptance:
- Open a note that contains `<recording-source>`
- Open the AI menu and tap `整理录音笔记`
- Verify the default template is “灵感整理”
- Save the structured result
- Confirm the current note stays unchanged
- Confirm a new structured note opens
- Confirm only checked todo suggestions are written into the todo list

- [ ] **Step 8: Commit**

```bash
git add entry/src/main/ets/components/NoteEditView.ets entry/src/main/ets/components/recording/RecordingOrganizationSheet.ets
git commit -m "feat: route note recording organization through M3"
```

## Task 5: Turn `RecordingLibraryPage` Into The M3 Governance Entry

**Files:**
- Modify: `entry/src/main/ets/pages/RecordingLibraryPage.ets`
- Modify: `entry/src/main/ets/services/recording/RecordingUiText.ets`
- Reuse: `entry/src/main/ets/services/recording/organize/RecordingLibrarySections.ets`

- [ ] **Step 1: Add library governance strings to `RecordingUiText`**

```ts
libraryToOrganizeTitle: string
libraryPendingTitle: string
libraryFailedTitle: string
libraryOrganizedTitle: string
libraryBatchRetry: string
libraryRetryingBatch: string
libraryHistoryCountSuffix: string
```

```ts
libraryToOrganizeTitle: '待整理',
libraryPendingTitle: '转写中',
libraryFailedTitle: '转写失败',
libraryOrganizedTitle: '已整理',
libraryBatchRetry: '批量重试',
libraryRetryingBatch: '批量重试中...',
libraryHistoryCountSuffix: '次整理'
```

- [ ] **Step 2: Add history and maintenance state to `RecordingLibraryPage`**

```ts
import { OrganizationHistoryStore } from '../services/recording/organize/OrganizationHistoryStore';
import { RecordingMaintenanceService, MaintenancePlan } from '../services/recording/organize/RecordingMaintenanceService';
import {
  buildRecordingLibrarySections,
  RecordingLibraryItem,
  RecordingLibrarySections
} from '../services/recording/organize/RecordingLibrarySections';
import { RecordingRetryTranscriptionService } from '../services/recording/RecordingRetryTranscriptionService';

@Local sections: RecordingLibrarySections = { toOrganize: [], pending: [], failed: [], organized: [] }
@Local isBatchRetrying: boolean = false
@Local batchStatusMessage: string = ''
private historyStore: OrganizationHistoryStore = new OrganizationHistoryStore()
private maintenancePlan: MaintenancePlan = { retryable: [], cleanable: [] }
```

- [ ] **Step 3: Initialize the history store and rebuild `loadRecordings()`**

```ts
async aboutToAppear() {
  this.uiContext = this.getUIContext();
  const hostContext = this.uiContext?.getHostContext();
  if (hostContext) {
    await this.historyStore.init(hostContext);
  }
  await this.loadRecordings();
}

private async loadRecordings(): Promise<void> {
  this.isLoading = true;
  const repository = DataService.getInstance().getRecordingRepository();
  const recordings = await repository.listRecordings();
  this.recordings = recordings;

  const allHistory = await this.historyStore.loadAll();
  const historyCounts: Record<string, number> = {};
  for (const result of allHistory) {
    historyCounts[result.recordingId] = (historyCounts[result.recordingId] ?? 0) + 1;
  }

  const retryService = RecordingRetryTranscriptionService.create(repository);
  const maintenance = RecordingMaintenanceService.create(
    repository,
    (recordingId: string) => retryService.retry(recordingId)
  );
  this.maintenancePlan = await maintenance.plan();
  this.sections = buildRecordingLibrarySections(recordings, historyCounts, this.maintenancePlan);
  this.isLoading = false;
}
```

- [ ] **Step 4: Add batch retry**

```ts
private async retryAll(): Promise<void> {
  if (this.isBatchRetrying || this.maintenancePlan.retryable.length === 0) {
    return;
  }

  this.isBatchRetrying = true;
  const repository = DataService.getInstance().getRecordingRepository();
  const retryService = RecordingRetryTranscriptionService.create(repository);
  const maintenance = RecordingMaintenanceService.create(
    repository,
    (recordingId: string) => retryService.retry(recordingId)
  );
  const outcome = await maintenance.retryAll(this.maintenancePlan.retryable);
  this.batchStatusMessage = `批量重试完成：${outcome.succeeded}/${outcome.attempted}`;
  this.isBatchRetrying = false;
  await this.loadRecordings();
}
```

- [ ] **Step 5: Replace the flat list with grouped governance sections**

```ts
@Builder
private SectionBuilder(title: string, items: RecordingLibraryItem[]) {
  if (items.length === 0) {
    return;
  }

  Column({ space: 8 }) {
    Text(title)
      .fontSize(16)
      .fontWeight(FontWeight.Medium)
      .width('100%');

    ForEach(items, (item: RecordingLibraryItem) => {
      Column({ space: 6 }) {
        Row() {
          Text(item.recording.title)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .layoutWeight(1);
          if (item.historyCount > 0) {
            Text(`${item.historyCount}${RECORDING_UI_TEXT.libraryHistoryCountSuffix}`)
              .fontSize(12)
              .fontColor(ThemeManager.getInstance().colors.primary);
          }
        }
        .width('100%');

        Text(item.recording.transcriptText)
          .fontSize(14)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');
      }
      .width('100%')
      .padding(16)
      .backgroundColor(ThemeManager.getInstance().colors.surface)
      .borderRadius(16)
      .border({ width: 1, color: ThemeManager.getInstance().colors.border })
      .onClick(() => {
        this.openRecording(item.recording.id);
      });
    }, (item: RecordingLibraryItem) => item.recording.id);
  }
  .width('100%');
}

if (this.sections.pending.length > 0 || this.sections.failed.length > 0) {
  Button(this.isBatchRetrying ? RECORDING_UI_TEXT.libraryRetryingBatch : RECORDING_UI_TEXT.libraryBatchRetry)
    .width('100%')
    .height(44)
    .enabled(!this.isBatchRetrying)
    .onClick(() => {
      void this.retryAll();
    });
}

if (this.batchStatusMessage.trim().length > 0) {
  Text(this.batchStatusMessage)
    .fontSize(13)
    .fontColor(ThemeManager.getInstance().colors.primary)
    .width('100%');
}

this.SectionBuilder(RECORDING_UI_TEXT.libraryToOrganizeTitle, this.sections.toOrganize);
this.SectionBuilder(RECORDING_UI_TEXT.libraryPendingTitle, this.sections.pending);
this.SectionBuilder(RECORDING_UI_TEXT.libraryFailedTitle, this.sections.failed);
this.SectionBuilder(RECORDING_UI_TEXT.libraryOrganizedTitle, this.sections.organized);
```

- [ ] **Step 6: Build and manually verify the governance page**

Run: `DevEco Studio -> Build > Build Hap(s)/APP(s)`

Expected: build succeeds.

Manual acceptance:
- Open `RecordingLibraryPage`
- Verify recordings are grouped into `待整理 / 转写中 / 转写失败 / 已整理`
- Verify a retryable recording can be batch retried
- Verify tapping any row still opens `RecordingDetailPage(recordingId)`
- Verify organized recordings show their organization-history count

- [ ] **Step 7: Commit**

```bash
git add entry/src/main/ets/pages/RecordingLibraryPage.ets entry/src/main/ets/services/recording/RecordingUiText.ets entry/src/main/ets/services/recording/organize/RecordingLibrarySections.ets
git commit -m "feat: upgrade recording library into governance entry"
```

## Task 6: Make `AssistantPage` The Official Home Assistant And Downgrade Legacy Chat

**Files:**
- Modify: `entry/src/main/ets/pages/Index.ets`
- Modify: `entry/src/main/ets/pages/DeveloperFeatures.ets`

- [ ] **Step 1: Add a home navigation method to `Index`**

```ts
openAssistantPage(focusText: string = ''): void {
  if (!this.uiContext) {
    return;
  }

  const params: Record<string, Object> = {};
  if (focusText.trim().length > 0) {
    params['focusText'] = focusText;
  }

  this.uiContext.getRouter().pushUrl({
    url: 'pages/AssistantPage',
    params
  }).catch(() => {});
}
```

- [ ] **Step 2: Add a visible `AI 助手` action to the notes header action row**

```ts
Button() {
  Row() {
    Text('AI 助手')
      .fontSize(14)
      .fontColor(ThemeManager.getInstance().colors.primary);
  }
}
.type(ButtonType.Normal)
.backgroundColor(ThemeManager.getInstance().colors.primarySoft)
.borderRadius(10)
.height(36)
.padding({ left: 14, right: 14 })
.margin({ right: 8 })
.onClick(() => {
  this.onOpenAssistant();
});
```

- [ ] **Step 3: Thread the callback through both `NotesPage` call sites and the large-screen sidebar**

```ts
@Event onOpenAssistant: () => void = () => {}
```

```ts
onOpenAssistant: () => {
  this.openAssistantPage();
}
```

```ts
this.SideBarAction('AI 助手', $r('app.media.menu'), () => {
  this.openAssistantPage();
});
```

- [ ] **Step 4: Re-label `DeepSeekChat` in `DeveloperFeatures.ets`**

```ts
Text('DeepSeek 单轮调试（开发者用）')
  .fontSize(16)
  .fontColor(ThemeManager.getInstance().colors.textPrimary)
  .layoutWeight(1);
```

- [ ] **Step 5: Build and manually verify assistant officialization**

Run: `DevEco Studio -> Build > Build Hap(s)/APP(s)`

Expected: build succeeds.

Manual acceptance:
- Open the home page and verify a visible `AI 助手` entry exists
- Verify the center recording button is unchanged
- Enter `AssistantPage` from home
- Ask a question that cites a recording source
- Verify the source tap opens `RecordingDetailPage` directly, not `RecordingLibraryPage`
- Open `DeveloperFeatures` and verify `DeepSeekChat` is clearly marked as a developer/debug path

- [ ] **Step 6: Commit**

```bash
git add entry/src/main/ets/pages/Index.ets entry/src/main/ets/pages/DeveloperFeatures.ets
git commit -m "feat: promote assistant page and downgrade legacy chat"
```

## Task 7: Update Handoff Docs And Run The Full Acceptance Sweep

**Files:**
- Modify: `docs/06-M4实现说明.md`
- Modify: `docs/07-M3录音整理实现与交接.md`

- [ ] **Step 1: Update the M3 handoff doc**

```md
## 已完成正式接线（2026-07-26）

- `RecordingDetailPage` 已切换到 `RecordingOrganizeService`
- `NoteEditView` 的“整理录音笔记”已切换到 M3，默认模板为“灵感整理”
- `RecordingLibraryPage` 已升级为录音治理入口，支持待整理 / 待重试 / 已整理分组与批量重试
- 旧 `RecordingOrganizer.createNoteFromRecording(...)` 仅保留兼容用途，不再是正式用户主路径
```

- [ ] **Step 2: Update the M4 handoff doc**

```md
## 已完成正式接线（2026-07-26）

- `AssistantPage` 现为正式个人 AI 助手入口
- 助手来源跳转契约已统一：
  note -> `NoteEdit`
  todo -> `TodoEdit`
  recording -> `RecordingDetailPage(recordingId)`
- `DeepSeekChat` 已降级为开发 / 调试入口
```

- [ ] **Step 3: Run the full unit suite**

Run: `DevEco Studio -> entry/src/test/List.test.ets -> Run 'testsuite'`

Expected: all Hypium cases PASS, including `AssistantSourceRoute.test.ets` and `RecordingLibrarySections.test.ets`.

- [ ] **Step 4: Build the full HAP after all integration changes**

Run: `DevEco Studio -> Build > Build Hap(s)/APP(s)`

Expected: full project build succeeds without new ArkTS compile errors.

- [ ] **Step 5: Execute the approved path-based acceptance checks**

Manual acceptance:
- Path 1: `recording -> raw note -> structured note`
  Start a recording, confirm the raw note exists, organize from detail, save the structured note, and jump back to the source recording.
- Path 2: `organization -> todo confirmation -> todo write`
  Confirm only checked todo suggestions are written into the real todo list.
- Path 3: `failed recording governance`
  Confirm `RecordingLibraryPage` shows retryable recordings and batch retry works without breaking other rows.
- Path 4: `assistant officialization`
  Enter the assistant from home, ask a retrieval question, and verify note / todo / recording source jumps land on the correct page.
- Path 5: `legacy downgrade without breakage`
  Confirm recording capture, playback, raw transcript persistence, and `DeepSeekChat` debug access still work.

- [ ] **Step 6: Commit**

```bash
git add docs/06-M4实现说明.md docs/07-M3录音整理实现与交接.md
git commit -m "docs: update M3 M4 integration handoff"
```
