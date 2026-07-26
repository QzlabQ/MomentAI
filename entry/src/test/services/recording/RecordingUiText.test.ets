import { describe, expect, it } from '@ohos/hypium'
import {
  getRecordingCaptureStateText,
  getRecordingLifecycleStateText,
  getRecordingPlaybackStatusText,
  getRecordingTranscriptionSourceText,
  getRecordingTranscriptionStatusText,
  RECORDING_UI_TEXT
} from '../../../main/ets/services/recording/RecordingUiText'

export default function recordingUiTextTest() {
  describe('RecordingUiText', () => {
    it('returns Chinese labels for recording flow states and cloud ASR copy', 0, () => {
      expect(RECORDING_UI_TEXT.captureTitle).assertEqual('录音中')
      expect(RECORDING_UI_TEXT.libraryTitle).assertEqual('录音库')
      expect(RECORDING_UI_TEXT.missingAsrConfig).assertEqual('请先在设置中配置实时语音转写的工作空间 ID 和 API Key')
      expect(RECORDING_UI_TEXT.asrDisconnectedButRecording).assertEqual('实时转写已断开，录音仍在继续')
      expect(RECORDING_UI_TEXT.pauseButton).assertEqual('暂停')
      expect(RECORDING_UI_TEXT.resumeButton).assertEqual('继续')
      expect(RECORDING_UI_TEXT.recordingPausedStatus).assertEqual('录音已暂停，可继续录音')
      expect(RECORDING_UI_TEXT.retryTranscription).assertEqual('重新转写')
      expect(getRecordingCaptureStateText('recording')).assertEqual('正在录音...')
      expect(getRecordingCaptureStateText('pendingTranscription')).assertEqual('正在整理转写...')
      expect(getRecordingLifecycleStateText('transcriptionFailed')).assertEqual('转写失败')
      expect(getRecordingTranscriptionStatusText('ready')).assertEqual('转写完成')
      expect(getRecordingTranscriptionStatusText('failed')).assertEqual('转写失败')
      expect(getRecordingTranscriptionSourceText('cloudRealtime')).assertEqual('云端实时转写')
      expect(getRecordingPlaybackStatusText('playing')).assertEqual('正在播放录音')
    })
  })
}
