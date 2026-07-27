import { Recording } from '../models/Recording'
import { OrganizationResult, OrganizationTemplateId } from '../models/RecordingOrganization'
import { RecordingOrganizationSheet } from '../components/recording/RecordingOrganizationSheet'
import { DataService } from '../services/DataService'
import {
  RecordingPlaybackService,
  RecordingPlaybackSnapshot,
  RecordingPlaybackState
} from '../services/recording/RecordingPlaybackService'
import { OrganizationHistoryStore } from '../services/recording/organize/OrganizationHistoryStore'
import { RecordingOrganizeService } from '../services/recording/organize/RecordingOrganizeService'
import { RecordingRetryTranscriptionService } from '../services/recording/RecordingRetryTranscriptionService'
import { RecordingLifecycleState } from '../services/recording/RecordingTypes'
import {
  canRecordingUseAi,
  getRecordingLifecycleStateText,
  getRecordingPlaybackStatusText,
  getRecordingTranscriptionSourceText,
  getRecordingTranscriptionStatusText,
  RECORDING_UI_TEXT
} from '../services/recording/RecordingUiText'
import { ThemeManager } from '../theme/Theme'

function formatDetailDuration(durationMs: number): string {
  const totalSeconds: number = Math.floor(durationMs / 1000)
  const minutes: string = Math.floor(totalSeconds / 60).toString().padStart(2, '0')
  const seconds: string = (totalSeconds % 60).toString().padStart(2, '0')
  return `${minutes}:${seconds}`
}

function getPlaybackProgressWidth(currentTimeMs: number, durationMs: number): string {
  if (durationMs <= 0) {
    return '0%'
  }

  const progress: number = Math.max(0, Math.min(100, Math.floor((currentTimeMs * 100) / durationMs)))
  return `${progress}%`
}

@Entry
@ComponentV2
struct RecordingDetailPage {
  @Local recordingId: string = ''
  @Local recording: Recording | null = null
  @Local linkedNoteIds: string[] = []
  @Local isLoading: boolean = true
  @Local isOrganizing: boolean = false
  @Local isRetryingTranscription: boolean = false
  @Local errorMessage: string = ''
  @Local playbackState: RecordingPlaybackState = 'idle'
  @Local playbackCurrentTimeMs: number = 0
  @Local playbackDurationMs: number = 0
  @Local playbackErrorMessage: string = ''
  @Local showOrganizeSheet: boolean = false
  @Local organizeTemplateId: OrganizationTemplateId = 'meetingMinutes'
  @Local organizeResult: OrganizationResult | null = null
  @Local organizeDraftTitle: string = ''
  @Local organizeSelectedTodoIds: string[] = []
  private uiContext: UIContext | null = null
  private playbackService: RecordingPlaybackService = RecordingPlaybackService.create()
  private historyStore: OrganizationHistoryStore = new OrganizationHistoryStore()

  async aboutToAppear() {
    this.uiContext = this.getUIContext()
    const hostContext = this.uiContext?.getHostContext()
    if (hostContext) {
      await this.historyStore.init(hostContext)
    }
    const params = this.uiContext?.getRouter().getParams() as Record<string, Object>
    this.recordingId = (params?.['recordingId'] as string) || ''
    await this.loadRecording()
  }

  async onPageShow() {
    await this.loadRecording()
  }

  async aboutToDisappear() {
    await this.playbackService.release()
  }

  private async loadRecording(): Promise<void> {
    if (this.recordingId.length === 0) {
      return
    }

    this.isLoading = true
    const repository = DataService.getInstance().getRecordingRepository()
    this.recording = await repository.getRecording(this.recordingId)
    this.linkedNoteIds = await repository.listLinkedNoteIds(this.recordingId)
    await this.preparePlayback()
    this.isLoading = false
  }

  private openLibrary(): void {
    if (this.uiContext) {
      this.uiContext.getRouter().pushUrl({
        url: 'pages/RecordingLibraryPage'
      }).catch(() => {})
    }
  }

  private openLinkedNote(noteId: string): void {
    if (this.uiContext) {
      this.uiContext.getRouter().pushUrl({
        url: 'pages/NoteEdit',
        params: {
          noteId
        }
      }).catch(() => {})
    }
  }

  private openOrganizeSheet(): void {
    this.organizeTemplateId = 'meetingMinutes'
    this.organizeResult = null
    this.organizeDraftTitle = ''
    this.organizeSelectedTodoIds = []
    this.showOrganizeSheet = true
  }

  private toggleOrganizeTodo(todoId: string): void {
    if (this.organizeSelectedTodoIds.includes(todoId)) {
      this.organizeSelectedTodoIds = this.organizeSelectedTodoIds.filter((id: string) => id !== todoId)
    } else {
      this.organizeSelectedTodoIds = [...this.organizeSelectedTodoIds, todoId]
    }
  }

  private async runOrganization(): Promise<void> {
    if (this.recording === null || this.isOrganizing) {
      return
    }

    this.isOrganizing = true
    this.errorMessage = ''
    try {
      const service = RecordingOrganizeService.createWithRepository(
        DataService.getInstance().getRecordingRepository()
      )
      const result = await service.organize({
        recordingId: this.recording.id,
        recordingTitle: this.recording.title,
        transcriptText: this.recording.transcriptText,
        templateId: this.organizeTemplateId
      })
      this.organizeResult = result
      this.organizeDraftTitle = result.title
      this.organizeSelectedTodoIds = result.todoSuggestions.map((todo) => todo.id)
    } catch (error) {
      this.errorMessage = error instanceof Error ? error.message : 'AI整理录音失败'
    } finally {
      this.isOrganizing = false
    }
  }

  private async saveOrganization(): Promise<void> {
    if (this.organizeResult === null || this.isOrganizing) {
      return
    }

    this.isOrganizing = true
    this.errorMessage = ''
    try {
      const service = RecordingOrganizeService.createWithRepository(
        DataService.getInstance().getRecordingRepository()
      )
      this.organizeResult.title = this.organizeDraftTitle.trim()
      const savedNote = await service.saveAsNote(this.organizeResult)
      await service.confirmTodos(this.organizeResult, this.organizeSelectedTodoIds)
      await this.historyStore.save(this.organizeResult)
      await this.loadRecording()
      this.showOrganizeSheet = false
      this.openLinkedNote(savedNote.id)
    } catch (error) {
      this.errorMessage = error instanceof Error ? error.message : '褰曢煶鏁寸悊淇濆瓨澶辫触'
    } finally {
      this.isOrganizing = false
    }
  }

  private async retryTranscription(): Promise<void> {
    if (this.recording === null || this.isRetryingTranscription) {
      return
    }

    this.isRetryingTranscription = true
    this.errorMessage = ''

    try {
      const service = RecordingRetryTranscriptionService.create(
        DataService.getInstance().getRecordingRepository()
      )
      const summary = await service.retry(this.recording.id, {
        onPartial: (text: string) => {
          this.patchRecording(text, this.recording?.state ?? 'pendingTranscription', '', 'streaming')
        },
        onStateChange: (state: RecordingLifecycleState) => {
          const status = state === 'ready'
            ? 'ready'
            : state === 'transcriptionFailed'
              ? 'failed'
              : 'streaming'
          this.patchRecording(this.recording?.transcriptText ?? '', state, '', status)
        },
        onError: (message: string) => {
          this.errorMessage = message
          this.patchRecording(this.recording?.transcriptText ?? '', 'transcriptionFailed', message, 'failed')
        }
      })
      this.patchRecording(
        summary.transcriptText,
        summary.state,
        summary.lastError,
        summary.state === 'ready' ? 'ready' : 'failed'
      )
      await this.loadRecording()
    } catch (error) {
      this.errorMessage = error instanceof Error ? error.message : '重新转写失败'
    } finally {
      this.isRetryingTranscription = false
    }
  }

  private async preparePlayback(): Promise<void> {
    if (this.recording === null || this.recording.audioPath.trim().length === 0) {
      await this.playbackService.release()
      this.playbackState = 'idle'
      this.playbackCurrentTimeMs = 0
      this.playbackDurationMs = 0
      this.playbackErrorMessage = ''
      return
    }

    try {
      await this.playbackService.prepare(this.recording.audioPath, {
        onChange: (snapshot: RecordingPlaybackSnapshot) => {
          this.applyPlaybackSnapshot(snapshot)
        },
        onError: (message: string) => {
          this.playbackErrorMessage = message
        }
      })
    } catch (_error) {}
  }

  private applyPlaybackSnapshot(snapshot: RecordingPlaybackSnapshot): void {
    this.playbackState = snapshot.state
    this.playbackCurrentTimeMs = snapshot.currentTimeMs
    this.playbackDurationMs = snapshot.durationMs > 0
      ? snapshot.durationMs
      : (this.recording?.durationMs ?? 0)
    this.playbackErrorMessage = snapshot.errorMessage
  }

  private getDisplayedPlaybackDurationMs(): number {
    if (this.playbackDurationMs > 0) {
      return this.playbackDurationMs
    }
    return this.recording?.durationMs ?? 0
  }

  private getLatestLinkedNoteId(): string {
    if (this.recording !== null && this.recording.latestNoteId.trim().length > 0) {
      return this.recording.latestNoteId
    }
    if (this.linkedNoteIds.length === 0) {
      return ''
    }
    return this.linkedNoteIds[this.linkedNoteIds.length - 1]
  }

  private getPlaybackStatusText(): string {
    return getRecordingPlaybackStatusText(this.playbackState)
  }

  private patchRecording(
    transcriptText: string,
    state: RecordingLifecycleState,
    lastError: string,
    transcriptionStatus: 'idle' | 'streaming' | 'ready' | 'failed'
  ): void {
    if (this.recording === null) {
      return
    }

    this.recording = {
      id: this.recording.id,
      title: this.recording.title,
      audioPath: this.recording.audioPath,
      transcriptText,
      durationMs: this.recording.durationMs,
      state,
      transcriptionSource: this.recording.transcriptionSource,
      transcriptionStatus,
      createdAt: this.recording.createdAt,
      updatedAt: this.recording.updatedAt,
      lastError,
      latestNoteId: this.recording.latestNoteId
    }
  }

  private async handlePlaybackAction(): Promise<void> {
    if (this.playbackState === 'playing') {
      await this.playbackService.pause()
      return
    }

    if (this.playbackState === 'completed') {
      await this.playbackService.restart()
      return
    }

    await this.playbackService.play()
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column({ space: 16 }) {
        Row() {
          Button(RECORDING_UI_TEXT.backButton)
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .onClick(() => {
              this.uiContext?.getRouter().back()
            })

          Text(RECORDING_UI_TEXT.detailTitle)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)

          Button(RECORDING_UI_TEXT.libraryTitle)
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .fontColor(ThemeManager.getInstance().colors.primary)
            .onClick(() => {
              this.openLibrary()
            })
        }
        .width('100%')

      if (this.isLoading) {
        Column() {
          Text(RECORDING_UI_TEXT.loadingRecording)
            .fontSize(15)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.recording === null) {
        Column({ space: 8 }) {
          Text(RECORDING_UI_TEXT.recordingNotFound)
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Column({ space: 14 }) {
          Column({ space: 8 }) {
            Text(this.recording.title)
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .width('100%')

            Text(`${RECORDING_UI_TEXT.transcriptionStatusLabel}: ${getRecordingTranscriptionStatusText(this.recording.transcriptionStatus)}`)
              .fontSize(13)
              .fontColor(this.recording.transcriptionStatus === 'failed'
                ? ThemeManager.getInstance().colors.danger
                : ThemeManager.getInstance().colors.textSecondary)
              .width('100%')

            Text(`${RECORDING_UI_TEXT.transcriptionSourceLabel}: ${getRecordingTranscriptionSourceText(this.recording.transcriptionSource)}`)
              .fontSize(13)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .width('100%')

            Text(`${RECORDING_UI_TEXT.stateLabel}：${getRecordingLifecycleStateText(this.recording.state)}`)
              .fontSize(13)
              .fontColor(ThemeManager.getInstance().colors.primary)
              .width('100%')

            Text(`${RECORDING_UI_TEXT.durationLabel}：${formatDetailDuration(this.recording.durationMs)}`)
              .fontSize(13)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .width('100%')

            Text(`${RECORDING_UI_TEXT.audioFileLabel}：${this.recording.audioPath}`)
              .fontSize(12)
              .fontColor(ThemeManager.getInstance().colors.textTertiary)
              .width('100%')

            Row() {
              Button(
                this.playbackState === 'playing'
                  ? RECORDING_UI_TEXT.pauseButton
                  : this.playbackState === 'completed'
                    ? RECORDING_UI_TEXT.replayButton
                    : RECORDING_UI_TEXT.playButton
              )
                .backgroundColor(ThemeManager.getInstance().colors.primary)
                .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                .height(40)
                .padding({ left: 18, right: 18 })
                .borderRadius(12)
                .enabled(this.playbackState !== 'preparing' && this.playbackState !== 'error')
                .onClick(async () => {
                  await this.handlePlaybackAction()
                })

              Text(
                `${formatDetailDuration(this.playbackCurrentTimeMs)} / ` +
                `${formatDetailDuration(this.getDisplayedPlaybackDurationMs())}`
              )
                .fontSize(13)
                .fontColor(ThemeManager.getInstance().colors.textSecondary)
                .layoutWeight(1)
                .textAlign(TextAlign.End)
                .margin({ left: 12 })
            }
            .width('100%')
            .margin({ top: 4 })

            Stack({ alignContent: Alignment.Start }) {
              Row() {}
                .width('100%')
                .height(4)
                .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
                .borderRadius(999)

              Row() {}
                .width(getPlaybackProgressWidth(this.playbackCurrentTimeMs, this.getDisplayedPlaybackDurationMs()))
                .height(4)
                .backgroundColor(ThemeManager.getInstance().colors.primary)
                .borderRadius(999)
            }
            .width('100%')
            .margin({ top: 8, bottom: 2 })

            Text(this.getPlaybackStatusText())
              .fontSize(12)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeManager.getInstance().colors.surface)
          .borderRadius(16)
          .border({ width: 1, color: ThemeManager.getInstance().colors.border })

          Column({ space: 8 }) {
            Text(RECORDING_UI_TEXT.transcriptSectionTitle)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .width('100%')

            Text(this.recording.transcriptText.trim().length > 0
              ? this.recording.transcriptText
              : RECORDING_UI_TEXT.transcriptUnavailable)
              .fontSize(15)
              .lineHeight(23)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(ThemeManager.getInstance().colors.surface)
          .borderRadius(16)
          .border({ width: 1, color: ThemeManager.getInstance().colors.border })

          if (this.playbackErrorMessage.trim().length > 0) {
            Text(this.playbackErrorMessage)
              .fontSize(13)
              .fontColor(ThemeManager.getInstance().colors.danger)
              .width('100%')
          }

          if (this.errorMessage.trim().length > 0 || this.recording.lastError.trim().length > 0) {
            Text(this.errorMessage.trim().length > 0 ? this.errorMessage : this.recording.lastError)
              .fontSize(13)
              .fontColor(ThemeManager.getInstance().colors.danger)
              .width('100%')
          }

          if (this.recording.transcriptionStatus === 'failed' || this.recording.state === 'transcriptionFailed') {
            Button(this.isRetryingTranscription ? RECORDING_UI_TEXT.retryingTranscription : RECORDING_UI_TEXT.retryTranscription)
              .backgroundColor(ThemeManager.getInstance().colors.surface)
              .fontColor(ThemeManager.getInstance().colors.primary)
              .width('100%')
              .height(44)
              .borderRadius(14)
              .border({ width: 1, color: ThemeManager.getInstance().colors.primary })
              .enabled(!this.isRetryingTranscription)
              .onClick(async () => {
                await this.retryTranscription()
              })
          }

          Row() {
            Button(this.isOrganizing ? RECORDING_UI_TEXT.aiOrganizing : RECORDING_UI_TEXT.aiOrganize)
              .backgroundColor(ThemeManager.getInstance().colors.primary)
              .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
              .layoutWeight(1)
              .height(44)
              .borderRadius(14)
              .enabled(!this.isOrganizing && canRecordingUseAi(this.recording))
              .onClick(() => {
                this.openOrganizeSheet()
              })

            Button(RECORDING_UI_TEXT.openLatestNote)
              .type(ButtonType.Normal)
              .backgroundColor(ThemeManager.getInstance().colors.surface)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
              .height(44)
              .borderRadius(14)
              .margin({ left: 12 })
              .enabled(this.getLatestLinkedNoteId().length > 0)
              .onClick(() => {
                const latestNoteId: string = this.getLatestLinkedNoteId()
                if (latestNoteId.length > 0) {
                  this.openLinkedNote(latestNoteId)
                }
              })
          }
          .width('100%')

          if (this.linkedNoteIds.length > 0) {
            Column({ space: 8 }) {
              Text(RECORDING_UI_TEXT.linkedNotes)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .width('100%')

              ForEach(this.linkedNoteIds, (noteId: string) => {
                Row() {
                  Text(noteId)
                    .fontSize(14)
                    .fontColor(ThemeManager.getInstance().colors.primary)
                    .layoutWeight(1)

                  Button(RECORDING_UI_TEXT.openButton)
                    .type(ButtonType.Normal)
                    .backgroundColor(Color.Transparent)
                    .fontColor(ThemeManager.getInstance().colors.primary)
                    .onClick(() => {
                      this.openLinkedNote(noteId)
                    })
                }
                .width('100%')
                .padding(12)
                .backgroundColor(ThemeManager.getInstance().colors.surface)
                .borderRadius(12)
                .border({ width: 1, color: ThemeManager.getInstance().colors.border })
              }, (noteId: string) => noteId)
            }
            .width('100%')
          }
        }
        .layoutWeight(1)
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      }
      .width('100%')
      .height('100%')
      .padding(20)
      .backgroundColor(ThemeManager.getInstance().colors.bg)

      if (this.showOrganizeSheet) {
        RecordingOrganizationSheet({
          titleText: '整理录音',
          templateId: this.organizeTemplateId,
          draftTitle: this.organizeDraftTitle,
          isRunning: this.isOrganizing,
          result: this.organizeResult,
          selectedTodoIds: this.organizeSelectedTodoIds,
          onTemplateIdChange: (value: OrganizationTemplateId) => {
            this.organizeTemplateId = value
          },
          onDraftTitleChange: (value: string) => {
            this.organizeDraftTitle = value
          },
          onToggleTodo: (todoId: string) => {
            this.toggleOrganizeTodo(todoId)
          },
          onRun: () => {
            void this.runOrganization()
          },
          onSave: () => {
            void this.saveOrganization()
          },
          onClose: () => {
            this.showOrganizeSheet = false
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
