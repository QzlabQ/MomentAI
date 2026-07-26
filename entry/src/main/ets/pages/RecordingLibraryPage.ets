import { Recording } from '../models/Recording'
import { DataService } from '../services/DataService'
import { ThemeManager } from '../theme/Theme'
import {
  getRecordingLifecycleStateText,
  getRecordingTranscriptionStatusText,
  RECORDING_UI_TEXT
} from '../services/recording/RecordingUiText'

function formatRecordingDuration(durationMs: number): string {
  const totalSeconds: number = Math.floor(durationMs / 1000)
  const minutes: string = Math.floor(totalSeconds / 60).toString().padStart(2, '0')
  const seconds: string = (totalSeconds % 60).toString().padStart(2, '0')
  return `${minutes}:${seconds}`
}

@Entry
@ComponentV2
struct RecordingLibraryPage {
  @Local recordings: Recording[] = []
  @Local isLoading: boolean = true
  private uiContext: UIContext | null = null

  async aboutToAppear() {
    this.uiContext = this.getUIContext()
    await this.loadRecordings()
  }

  async onPageShow() {
    await this.loadRecordings()
  }

  private async loadRecordings(): Promise<void> {
    this.isLoading = true
    this.recordings = await DataService.getInstance().getRecordingRepository().listRecordings()
    this.isLoading = false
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
        List({ space: 12 }) {
          ForEach(this.recordings, (recording: Recording) => {
            ListItem() {
              Column({ space: 8 }) {
                Row() {
                  Text(recording.title)
                    .fontSize(17)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeManager.getInstance().colors.textPrimary)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  Text(formatRecordingDuration(recording.durationMs))
                    .fontSize(12)
                    .fontColor(ThemeManager.getInstance().colors.textSecondary)
                }
                .width('100%')

                Text(getRecordingLifecycleStateText(recording.state))
                  .fontSize(12)
                  .fontColor(ThemeManager.getInstance().colors.primary)

                Text(getRecordingTranscriptionStatusText(recording.transcriptionStatus))
                  .fontSize(12)
                  .fontColor(recording.transcriptionStatus === 'failed'
                    ? ThemeManager.getInstance().colors.danger
                    : ThemeManager.getInstance().colors.textSecondary)

                Text(recording.transcriptText.trim().length > 0 ? recording.transcriptText : RECORDING_UI_TEXT.transcriptPending)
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
                this.openRecording(recording.id)
              })
            }
          }, (recording: Recording) => `${recording.id}_${recording.updatedAt}`)
        }
        .layoutWeight(1)
        .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .padding(20)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
  }
}
