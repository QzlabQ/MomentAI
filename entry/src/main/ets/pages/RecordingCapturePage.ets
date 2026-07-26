import { ThemeManager } from '../theme/Theme'
import { DataService } from '../services/DataService'
import { AsrSettingsService } from '../services/asr/AsrSettingsService'
import { RecordingPermissionService } from '../services/recording/RecordingPermissionService'
import { RecordingOrganizer } from '../services/recording/RecordingOrganizer'
import { RecordingSessionService } from '../services/recording/RecordingSessionService'
import { RecordingLifecycleState } from '../services/recording/RecordingTypes'
import {
  getRecordingCaptureStateText,
  RECORDING_UI_TEXT
} from '../services/recording/RecordingUiText'

const RECORDING_TIMER_INTERVAL_MS: number = 250

function padDurationUnit(value: number): string {
  return value.toString().padStart(2, '0')
}

function formatRecordingDuration(durationMs: number): string {
  const totalSeconds: number = Math.max(0, Math.floor(durationMs / 1000))
  const hours: number = Math.floor(totalSeconds / 3600)
  const minutes: number = Math.floor((totalSeconds % 3600) / 60)
  const seconds: number = totalSeconds % 60

  if (hours > 0) {
    return `${padDurationUnit(hours)}:${padDurationUnit(minutes)}:${padDurationUnit(seconds)}`
  }

  return `${padDurationUnit(minutes)}:${padDurationUnit(seconds)}`
}

@Entry
@ComponentV2
struct RecordingCapturePage {
  @Local recordingId: string = ''
  @Local transcriptText: string = ''
  @Local recordingState: RecordingLifecycleState = 'draft'
  @Local errorMessage: string = ''
  @Local isStopping: boolean = false
  @Local startSucceeded: boolean = false
  @Local isAsrConnecting: boolean = false
  @Local isPaused: boolean = false
  @Local isPauseSwitching: boolean = false
  @Local elapsedMs: number = 0
  private uiContext: UIContext | null = null
  private sessionService: RecordingSessionService | null = null
  private completed: boolean = false
  private elapsedBeforePauseMs: number = 0
  private activeSegmentStartedAtMs: number = 0
  private durationTimer: number = -1

  async aboutToAppear() {
    this.uiContext = this.getUIContext()
    this.recordingId = Date.now().toString()
    const context = this.uiContext?.getHostContext()
    if (!context) {
      this.errorMessage = RECORDING_UI_TEXT.missingAbilityContext
      this.recordingState = 'transcriptionFailed'
      return
    }

    if (!AsrSettingsService.getInstance().hasUsableConfig()) {
      this.errorMessage = RECORDING_UI_TEXT.missingAsrConfig
      this.recordingState = 'transcriptionFailed'
      return
    }

    try {
      await RecordingPermissionService.create().ensureMicrophoneReady(context)
    } catch (error) {
      this.errorMessage = error instanceof Error ? error.message : RECORDING_UI_TEXT.failedStartRecording
      this.recordingState = 'transcriptionFailed'
      return
    }

    try {
      this.isAsrConnecting = true
      this.isPaused = false
      this.isPauseSwitching = false
      this.elapsedBeforePauseMs = 0
      this.elapsedMs = 0
      this.sessionService = RecordingSessionService.create(
        context,
        DataService.getInstance().getRecordingRepository()
      )
      await this.sessionService.start(this.recordingId, {
        onPartial: (text: string) => {
          this.transcriptText = text
          this.isAsrConnecting = false
        },
        onStateChange: (state: RecordingLifecycleState) => {
          this.recordingState = state
          if (state === 'pendingTranscription' || state === 'ready') {
            this.isAsrConnecting = false
          }
        },
        onError: (message: string) => {
          this.errorMessage = message
        }
      })
      this.startSucceeded = true
      this.recordingState = 'recording'
      this.activeSegmentStartedAtMs = Date.now()
      this.startDurationTimer()
    } catch (error) {
      this.recordingState = 'transcriptionFailed'
      this.errorMessage = error instanceof Error ? error.message : RECORDING_UI_TEXT.failedStartRecording
    }
  }

  async aboutToDisappear() {
    this.stopDurationTimer()
    if (this.sessionService === null) {
      return
    }

    if (!this.completed && this.startSucceeded) {
      await this.sessionService.cancel()
    }
    await this.sessionService.shutdown()
  }

  private async ensureTranscriptNote(recordingId: string, transcriptText: string): Promise<void> {
    if (transcriptText.trim().length === 0) {
      return
    }

    const repository = DataService.getInstance().getRecordingRepository()
    const linkedNoteIds: string[] = await repository.listLinkedNoteIds(recordingId)
    if (linkedNoteIds.length > 0) {
      return
    }

    const recording = await repository.getRecording(recordingId)
    if (recording === null) {
      return
    }

    await RecordingOrganizer.createDefault().createTranscriptNoteFromRecording({
      recordingId: recording.id,
      title: recording.title,
      transcriptText: recording.transcriptText
    })
  }

  private async stopRecording(): Promise<void> {
    if (this.sessionService === null || this.isStopping || !this.startSucceeded) {
      return
    }

    this.isStopping = true
    this.freezeElapsedDuration()
    this.stopDurationTimer()
    try {
      const summary = await this.sessionService.stop()
      this.completed = true
      this.isPaused = false
      this.transcriptText = summary.transcriptText
      this.recordingState = summary.state
      this.errorMessage = summary.lastError
      if (summary.state === 'ready') {
        try {
          await this.ensureTranscriptNote(summary.recordingId, summary.transcriptText)
        } catch (error) {
          console.error(`RecordingCapturePage: transcript note save failed. ${(error as Error).message}`)
        }
      }
      if (this.uiContext) {
        this.uiContext.getRouter().replaceUrl({
          url: 'pages/RecordingDetailPage',
          params: {
            recordingId: summary.recordingId
          }
        }).catch(() => {})
      }
    } catch (error) {
      this.recordingState = 'transcriptionFailed'
      this.errorMessage = error instanceof Error ? error.message : RECORDING_UI_TEXT.failedFinishRecording
    } finally {
      this.isStopping = false
    }
  }

  private async cancelRecording(): Promise<void> {
    this.stopDurationTimer()
    if (this.sessionService !== null && this.startSucceeded) {
      await this.sessionService.cancel()
    }
    this.completed = true
    if (this.uiContext) {
      this.uiContext.getRouter().back()
    }
  }

  private async togglePauseRecording(): Promise<void> {
    if (this.sessionService === null || !this.startSucceeded || this.completed || this.isStopping || this.isPauseSwitching) {
      return
    }

    this.isPauseSwitching = true
    try {
      if (this.isPaused) {
        await this.sessionService.resume()
        this.activeSegmentStartedAtMs = Date.now()
        this.isPaused = false
        this.startDurationTimer()
      } else {
        const pausedElapsedMs: number = this.getCurrentElapsedMs()
        await this.sessionService.pause()
        this.elapsedBeforePauseMs = pausedElapsedMs
        this.elapsedMs = pausedElapsedMs
        this.isPaused = true
        this.stopDurationTimer()
      }
    } catch (error) {
      this.errorMessage = error instanceof Error ? error.message : RECORDING_UI_TEXT.failedStartRecording
    } finally {
      this.isPauseSwitching = false
    }
  }

  private getCurrentElapsedMs(): number {
    if (!this.startSucceeded) {
      return 0
    }

    if (this.isPaused || this.completed || this.isStopping) {
      return this.elapsedBeforePauseMs
    }

    return this.elapsedBeforePauseMs + Math.max(0, Date.now() - this.activeSegmentStartedAtMs)
  }

  private freezeElapsedDuration(): void {
    const currentElapsedMs: number = this.getCurrentElapsedMs()
    this.elapsedBeforePauseMs = currentElapsedMs
    this.elapsedMs = currentElapsedMs
  }

  private startDurationTimer(): void {
    if (this.durationTimer !== -1) {
      return
    }

    this.durationTimer = setInterval(() => {
      this.elapsedMs = this.getCurrentElapsedMs()
    }, RECORDING_TIMER_INTERVAL_MS)
  }

  private stopDurationTimer(): void {
    if (this.durationTimer === -1) {
      return
    }

    clearInterval(this.durationTimer)
    this.durationTimer = -1
  }

  private getCaptureStatusText(): string {
    if (this.isPaused) {
      return RECORDING_UI_TEXT.recordingPausedStatus
    }

    if (this.startSucceeded && !this.completed && !this.isStopping) {
      if (this.recordingState === 'transcriptionFailed') {
        return RECORDING_UI_TEXT.asrDisconnectedButRecording
      }
      if (this.isAsrConnecting) {
        return RECORDING_UI_TEXT.asrConnecting
      }
    }

    return getRecordingCaptureStateText(this.recordingState)
  }

  private getPauseButtonLabel(): string {
    return this.isPaused ? RECORDING_UI_TEXT.resumeButton : RECORDING_UI_TEXT.pauseButton
  }

  private getPauseButtonIcon(): string {
    if (this.isPauseSwitching) {
      return '...'
    }
    return this.isPaused ? '>' : '||'
  }

  @Builder
  HeaderSection() {
    Column({ space: 10 }) {
      Text(this.isPaused ? RECORDING_UI_TEXT.pauseButton : RECORDING_UI_TEXT.captureTitle)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeManager.getInstance().colors.textSecondary)
        .padding({ left: 14, right: 14, top: 7, bottom: 7 })
        .backgroundColor(ThemeManager.getInstance().colors.surface)
        .borderRadius(999)

      Text(formatRecordingDuration(this.elapsedMs))
        .fontSize(52)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)

      Text(this.getCaptureStatusText())
        .fontSize(15)
        .fontColor(ThemeManager.getInstance().colors.textSecondary)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 10, bottom: 6 })
  }

  @Builder
  TranscriptPanel() {
    Column({ space: 14 }) {
      Text(RECORDING_UI_TEXT.transcriptSectionTitle)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeManager.getInstance().colors.textSecondary)

      Scroll() {
        Column() {
          Text(this.transcriptText.trim().length > 0 ? this.transcriptText : RECORDING_UI_TEXT.liveTranscriptPlaceholder)
            .fontSize(17)
            .lineHeight(29)
            .fontColor(this.transcriptText.trim().length > 0
              ? ThemeManager.getInstance().colors.textPrimary
              : ThemeManager.getInstance().colors.textTertiary)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 22, right: 22, top: 20, bottom: 18 })
    .backgroundColor(ThemeManager.getInstance().colors.surface)
    .borderRadius(26)
    .border({ width: 1, color: ThemeManager.getInstance().colors.border })
  }

  @Builder
  ExitControl() {
    Column({ space: 8 }) {
      Button() {
        Text('x')
          .fontSize(22)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
      }
      .type(ButtonType.Circle)
      .width(54)
      .height(54)
      .backgroundColor(ThemeManager.getInstance().colors.surface)
      .border({ width: 1, color: ThemeManager.getInstance().colors.border })
      .shadow({
        radius: 10,
        color: ThemeManager.getInstance().colors.overlayLight,
        offsetX: 0,
        offsetY: 5
      })
      .enabled(!this.isStopping)
      .onClick(async () => {
        await this.cancelRecording()
      })

      Text(RECORDING_UI_TEXT.exitButton)
        .fontSize(12)
        .fontColor(ThemeManager.getInstance().colors.textSecondary)
    }
    .width(72)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  StopControl() {
    Column({ space: 8 }) {
      Button() {
        Row() {}
          .width(14)
          .height(14)
          .borderRadius(4)
          .backgroundColor(ThemeManager.getInstance().colors.danger)
      }
      .type(ButtonType.Circle)
      .width(62)
      .height(62)
      .backgroundColor(ThemeManager.getInstance().colors.surface)
      .border({ width: 1, color: ThemeManager.getInstance().colors.primarySoft })
      .shadow({
        radius: 12,
        color: ThemeManager.getInstance().colors.overlayLight,
        offsetX: 0,
        offsetY: 6
      })
      .enabled(this.startSucceeded && !this.isStopping && !this.completed)
      .onClick(async () => {
        await this.stopRecording()
      })

      Text(this.isStopping ? RECORDING_UI_TEXT.stoppingButton : RECORDING_UI_TEXT.stopButton)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
    }
    .width(84)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  PauseControl() {
    Column({ space: 8 }) {
      Button() {
        Text(this.getPauseButtonIcon())
          .fontSize(this.isPaused ? 24 : 16)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
      }
      .type(ButtonType.Circle)
      .width(54)
      .height(54)
      .backgroundColor(this.isPaused
        ? ThemeManager.getInstance().colors.primarySoft
        : ThemeManager.getInstance().colors.surface)
      .border({ width: 1, color: ThemeManager.getInstance().colors.border })
      .shadow({
        radius: 10,
        color: ThemeManager.getInstance().colors.overlayLight,
        offsetX: 0,
        offsetY: 5
      })
      .enabled(this.startSucceeded && !this.isStopping && !this.completed && !this.isPauseSwitching)
      .onClick(async () => {
        await this.togglePauseRecording()
      })

      Text(this.getPauseButtonLabel())
        .fontSize(12)
        .fontColor(ThemeManager.getInstance().colors.textSecondary)
    }
    .width(72)
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    Column({ space: 18 }) {
      this.HeaderSection()

      this.TranscriptPanel()

      if (this.errorMessage.trim().length > 0) {
        Text(this.errorMessage)
          .fontSize(13)
          .fontColor(ThemeManager.getInstance().colors.danger)
          .width('100%')
      }

      Row() {
        this.ExitControl()
        this.StopControl()
        this.PauseControl()
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Bottom)
      .padding({ left: 6, right: 6, top: 4, bottom: 8 })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 22, bottom: 22 })
    .backgroundColor(ThemeManager.getInstance().colors.bg)
  }
}
