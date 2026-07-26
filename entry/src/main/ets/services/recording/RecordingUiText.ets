import {
  Recording,
  RecordingTranscriptionSource,
  RecordingTranscriptionStatus
} from '../../models/Recording'
import { RecordingPlaybackState } from './RecordingPlaybackService'
import { RecordingLifecycleState } from './RecordingTypes'

interface RecordingUiTextBundle {
  recordingTitlePrefix: string
  captureTitle: string
  libraryTitle: string
  detailTitle: string
  backButton: string
  exitButton: string
  cancelButton: string
  stopButton: string
  stoppingButton: string
  pauseButton: string
  resumeButton: string
  loadingRecordings: string
  emptyLibraryTitle: string
  emptyLibraryDescription: string
  transcriptPending: string
  loadingRecording: string
  recordingNotFound: string
  stateLabel: string
  durationLabel: string
  audioFileLabel: string
  transcriptSectionTitle: string
  transcriptUnavailable: string
  retryTranscription: string
  retryingTranscription: string
  aiOrganize: string
  aiOrganizing: string
  openLatestNote: string
  linkedNotes: string
  openButton: string
  sourceRecordingLabel: string
  playButton: string
  replayButton: string
  liveTranscriptPlaceholder: string
  missingAbilityContext: string
  failedStartRecording: string
  failedFinishRecording: string
  preparingAudio: string
  playingAudio: string
  playbackPaused: string
  playbackCompleted: string
  playbackUnavailable: string
  playbackReady: string
  playbackIdle: string
  missingAsrConfig: string
  asrConnecting: string
  asrDisconnectedButRecording: string
  recordingPausedStatus: string
  transcriptionSourceLabel: string
  transcriptionStatusLabel: string
  asrPrivacyNotice: string
  asrConfigured: string
  asrSaveSuccess: string
  asrWorkspaceIdLabel: string
  asrWorkspaceIdPlaceholder: string
  asrApiKeyLabel: string
  asrApiKeyPlaceholder: string
  asrSectionTitle: string
}

export const RECORDING_UI_TEXT: RecordingUiTextBundle = {
  recordingTitlePrefix: '录音',
  captureTitle: '录音中',
  libraryTitle: '录音库',
  detailTitle: '录音详情',
  backButton: '返回',
  exitButton: '退出',
  cancelButton: '取消',
  stopButton: '结束',
  stoppingButton: '结束中...',
  pauseButton: '暂停',
  resumeButton: '继续',
  loadingRecordings: '正在加载录音...',
  emptyLibraryTitle: '还没有录音',
  emptyLibraryDescription: '点击首页中间的麦克风按钮开始录音',
  transcriptPending: '暂未生成可用转写',
  loadingRecording: '正在加载录音...',
  recordingNotFound: '未找到录音',
  stateLabel: '状态',
  durationLabel: '时长',
  audioFileLabel: '音频文件',
  transcriptSectionTitle: '转写内容',
  transcriptUnavailable: '暂未生成转写内容',
  retryTranscription: '重新转写',
  retryingTranscription: '重新转写中...',
  aiOrganize: 'AI 整理',
  aiOrganizing: 'AI 整理中...',
  openLatestNote: '打开最新笔记',
  linkedNotes: '关联笔记',
  openButton: '打开',
  sourceRecordingLabel: '来源录音',
  playButton: '播放',
  replayButton: '重播',
  liveTranscriptPlaceholder: '实时转写会显示在这里',
  missingAbilityContext: '缺少页面上下文，无法开始录音',
  failedStartRecording: '启动录音失败',
  failedFinishRecording: '结束录音失败',
  preparingAudio: '正在准备本地音频...',
  playingAudio: '正在播放录音',
  playbackPaused: '播放已暂停',
  playbackCompleted: '播放已结束',
  playbackUnavailable: '暂时无法播放录音',
  playbackReady: '可以开始播放',
  playbackIdle: '音频播放器空闲中',
  missingAsrConfig: '请先在设置中配置实时语音转写的工作空间 ID 和 API Key',
  asrConnecting: '实时转写连接中...',
  asrDisconnectedButRecording: '实时转写已断开，录音仍在继续',
  recordingPausedStatus: '录音已暂停，可继续录音',
  transcriptionSourceLabel: '转写来源',
  transcriptionStatusLabel: '转写状态',
  asrPrivacyNotice: '实时语音转写会将音频流发送到你配置的 ASR 服务，仅用于当前转写。',
  asrConfigured: '已配置',
  asrSaveSuccess: '实时语音转写配置已保存',
  asrWorkspaceIdLabel: '工作空间 ID',
  asrWorkspaceIdPlaceholder: '输入阿里云工作空间 ID',
  asrApiKeyLabel: 'ASR API Key',
  asrApiKeyPlaceholder: '输入 ASR API Key（sk-...）',
  asrSectionTitle: '实时语音转写'
}

export function getRecordingCaptureStateText(state: RecordingLifecycleState): string {
  switch (state) {
    case 'recording':
      return '正在录音...'
    case 'pendingTranscription':
      return '正在整理转写...'
    case 'transcriptionFailed':
      return '转写失败，请稍后重试'
    case 'ready':
      return '录音已完成'
    case 'organizationFailed':
      return '整理失败'
    case 'draft':
    default:
      return '准备开始录音...'
  }
}

export function getRecordingLifecycleStateText(state: RecordingLifecycleState): string {
  switch (state) {
    case 'recording':
      return '录音中'
    case 'pendingTranscription':
      return '转写整理中'
    case 'transcriptionFailed':
      return '转写失败'
    case 'ready':
      return '已完成'
    case 'organizationFailed':
      return '整理失败'
    case 'draft':
    default:
      return '草稿'
  }
}

export function getRecordingTranscriptionStatusText(status: RecordingTranscriptionStatus): string {
  switch (status) {
    case 'streaming':
      return '转写进行中'
    case 'ready':
      return '转写完成'
    case 'failed':
      return '转写失败'
    case 'idle':
    default:
      return '等待转写'
  }
}

export function getRecordingTranscriptionSourceText(source: RecordingTranscriptionSource): string {
  switch (source) {
    case 'deviceFallback':
      return '设备端识别'
    case 'cloudRealtime':
    default:
      return '云端实时转写'
  }
}

export function getRecordingPlaybackStatusText(state: RecordingPlaybackState): string {
  switch (state) {
    case 'preparing':
      return RECORDING_UI_TEXT.preparingAudio
    case 'playing':
      return RECORDING_UI_TEXT.playingAudio
    case 'paused':
      return RECORDING_UI_TEXT.playbackPaused
    case 'completed':
      return RECORDING_UI_TEXT.playbackCompleted
    case 'error':
      return RECORDING_UI_TEXT.playbackUnavailable
    case 'ready':
      return RECORDING_UI_TEXT.playbackReady
    case 'idle':
    default:
      return RECORDING_UI_TEXT.playbackIdle
  }
}

export function canRecordingUseAi(recording: Recording | null): boolean {
  if (recording === null) {
    return false
  }
  return recording.transcriptText.trim().length > 0 && recording.transcriptionStatus === 'ready'
}
