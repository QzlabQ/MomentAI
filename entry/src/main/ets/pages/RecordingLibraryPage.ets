import { Recording } from '../models/Recording'
import { DataService } from '../services/DataService'
import { RecordingRetryTranscriptionService } from '../services/recording/RecordingRetryTranscriptionService'
import {
  getRecordingLifecycleStateText,
  getRecordingTranscriptionStatusText,
  RECORDING_UI_TEXT
} from '../services/recording/RecordingUiText'
import { MaintenancePlan, RecordingMaintenanceService } from '../services/recording/organize/RecordingMaintenanceService'
import { OrganizationHistoryStore } from '../services/recording/organize/OrganizationHistoryStore'
import {
  buildRecordingLibrarySections,
  RecordingLibraryItem,
  RecordingLibrarySections
} from '../services/recording/organize/RecordingLibrarySections'
import { ThemeManager } from '../theme/Theme'

const LIBRARY_TO_ORGANIZE_TITLE: string = '待整理'
const LIBRARY_PENDING_TITLE: string = '转写中'
const LIBRARY_FAILED_TITLE: string = '转写失败'
const LIBRARY_ORGANIZED_TITLE: string = '已整理'
const LIBRARY_BATCH_RETRY: string = '批量重试'
const LIBRARY_RETRYING_BATCH: string = '批量重试中...'
const LIBRARY_HISTORY_COUNT_SUFFIX: string = '次整理'
const LIBRARY_BATCH_RETRY_FAILED: string = '批量重试失败，请稍后重试'
const LIBRARY_BATCH_RETRY_RESULT_PREFIX: string = '批量重试完成'

function formatRecordingDuration(durationMs: number): string {
  const totalSeconds: number = Math.floor(durationMs / 1000)
  const minutes: string = Math.floor(totalSeconds / 60).toString().padStart(2, '0')
  const seconds: string = (totalSeconds % 60).toString().padStart(2, '0')
  return `${minutes}:${seconds}`
}

function createEmptySections(): RecordingLibrarySections {
  return {
    toOrganize: [],
    pending: [],
    failed: [],
    organized: []
  }
}

function createEmptyMaintenancePlan(): MaintenancePlan {
  return {
    retryable: [],
    cleanable: []
  }
}

@Entry
@ComponentV2
struct RecordingLibraryPage {
  @Local recordings: Recording[] = []
  @Local sections: RecordingLibrarySections = createEmptySections()
  @Local isLoading: boolean = true
  @Local isBatchRetrying: boolean = false
  @Local batchStatusMessage: string = ''
  private uiContext: UIContext | null = null
  private historyStore: OrganizationHistoryStore = new OrganizationHistoryStore()
  private maintenancePlan: MaintenancePlan = createEmptyMaintenancePlan()

  async aboutToAppear() {
    this.uiContext = this.getUIContext()
    const hostContext = this.uiContext?.getHostContext()
    if (hostContext) {
      await this.historyStore.init(hostContext)
    }
    await this.loadRecordings()
  }

  async onPageShow() {
    await this.loadRecordings()
  }

  private async loadRecordings(): Promise<void> {
    this.isLoading = true
    try {
      const repository = DataService.getInstance().getRecordingRepository()
      const recordings: Recording[] = await repository.listRecordings()
      this.recordings = recordings

      const allHistory = await this.historyStore.loadAll()
      const historyCounts: Record<string, number> = {}
      for (const result of allHistory) {
        historyCounts[result.recordingId] = (historyCounts[result.recordingId] ?? 0) + 1
      }

      const retryService = RecordingRetryTranscriptionService.create(repository)
      const maintenance = RecordingMaintenanceService.create(
        repository,
        (recordingId: string) => retryService.retry(recordingId)
      )
      this.maintenancePlan = await maintenance.plan()
      this.sections = buildRecordingLibrarySections(recordings, historyCounts, this.maintenancePlan)
    } finally {
      this.isLoading = false
    }
  }

  private async retryAll(): Promise<void> {
    if (this.isBatchRetrying || this.maintenancePlan.retryable.length === 0) {
      return
    }

    this.isBatchRetrying = true
    try {
      const repository = DataService.getInstance().getRecordingRepository()
      const retryService = RecordingRetryTranscriptionService.create(repository)
      const maintenance = RecordingMaintenanceService.create(
        repository,
        (recordingId: string) => retryService.retry(recordingId)
      )
      const outcome = await maintenance.retryAll(this.maintenancePlan.retryable)
      this.batchStatusMessage = `${LIBRARY_BATCH_RETRY_RESULT_PREFIX} ${outcome.succeeded}/${outcome.attempted}`
      await this.loadRecordings()
    } catch (_error) {
      this.batchStatusMessage = LIBRARY_BATCH_RETRY_FAILED
    } finally {
      this.isBatchRetrying = false
    }
  }

  private openRecording(recordingId: string): void {
    if (this.uiContext) {
      this.uiContext.getRouter().pushUrl({
        url: 'pages/RecordingDetailPage',
        params: {
          recordingId
        }
      }).catch(() => {})
    }
  }

  @Builder
  private RecordingCard(item: RecordingLibraryItem) {
    Column({ space: 8 }) {
      Row() {
        Text(item.recording.title)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (item.historyCount > 0) {
          Text(`${item.historyCount}${LIBRARY_HISTORY_COUNT_SUFFIX}`)
            .fontSize(12)
            .fontColor(ThemeManager.getInstance().colors.primary)
            .margin({ right: 8 })
        }

        Text(formatRecordingDuration(item.recording.durationMs))
          .fontSize(12)
          .fontColor(ThemeManager.getInstance().colors.textSecondary)
      }
      .width('100%')

      Text(getRecordingLifecycleStateText(item.recording.state))
        .fontSize(12)
        .fontColor(ThemeManager.getInstance().colors.primary)

      Text(getRecordingTranscriptionStatusText(item.recording.transcriptionStatus))
        .fontSize(12)
        .fontColor(item.recording.transcriptionStatus === 'failed'
          ? ThemeManager.getInstance().colors.danger
          : ThemeManager.getInstance().colors.textSecondary)

      Text(item.recording.transcriptText.trim().length > 0
        ? item.recording.transcriptText
        : RECORDING_UI_TEXT.transcriptPending)
        .fontSize(14)
        .lineHeight(20)
        .fontColor(ThemeManager.getInstance().colors.textSecondary)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(ThemeManager.getInstance().colors.surface)
    .borderRadius(16)
    .border({ width: 1, color: ThemeManager.getInstance().colors.border })
    .onClick(() => {
      this.openRecording(item.recording.id)
    })
  }

  @Builder
  private SectionBuilder(title: string, items: RecordingLibraryItem[]) {
    if (items.length > 0) {
      Column({ space: 12 }) {
        Text(title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .width('100%')

        ForEach(items, (item: RecordingLibraryItem) => {
          this.RecordingCard(item)
        }, (item: RecordingLibraryItem) => `${item.recording.id}_${item.historyCount}_${item.retryReason}`)
      }
      .width('100%')
    }
  }

  build() {
    Column({ space: 16 }) {
      Row() {
        Button(RECORDING_UI_TEXT.backButton)
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .fontColor(ThemeManager.getInstance().colors.textSecondary)
          .onClick(() => {
            this.uiContext?.getRouter().back()
          })

        Text(RECORDING_UI_TEXT.libraryTitle)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)

        Blank()
          .width(52)
      }
      .width('100%')

      if (this.isLoading) {
        Column() {
          Text(RECORDING_UI_TEXT.loadingRecordings)
            .fontSize(15)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.recordings.length === 0) {
        Column({ space: 8 }) {
          Text(RECORDING_UI_TEXT.emptyLibraryTitle)
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)

          Text(RECORDING_UI_TEXT.emptyLibraryDescription)
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .textAlign(TextAlign.Center)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 32, right: 32 })
      } else {
        Scroll() {
          Column({ space: 18 }) {
            if (this.sections.pending.length > 0 || this.sections.failed.length > 0) {
              Button(this.isBatchRetrying ? LIBRARY_RETRYING_BATCH : LIBRARY_BATCH_RETRY)
                .width('100%')
                .height(44)
                .borderRadius(14)
                .backgroundColor(ThemeManager.getInstance().colors.primary)
                .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                .enabled(!this.isBatchRetrying)
                .onClick(() => {
                  void this.retryAll()
                })
            }

            if (this.batchStatusMessage.trim().length > 0) {
              Text(this.batchStatusMessage)
                .fontSize(13)
                .fontColor(ThemeManager.getInstance().colors.primary)
                .width('100%')
            }

            this.SectionBuilder(LIBRARY_TO_ORGANIZE_TITLE, this.sections.toOrganize)
            this.SectionBuilder(LIBRARY_PENDING_TITLE, this.sections.pending)
            this.SectionBuilder(LIBRARY_FAILED_TITLE, this.sections.failed)
            this.SectionBuilder(LIBRARY_ORGANIZED_TITLE, this.sections.organized)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
    .padding(20)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
  }
}
