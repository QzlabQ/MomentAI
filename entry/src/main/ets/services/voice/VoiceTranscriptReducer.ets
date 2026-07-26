export interface VoiceTranscriptState {
  committedText: string
  activeSegment: string
}

export interface VoiceRecognitionResultPayload {
  isFinal: boolean
  isLast: boolean
  result: string
}

export function createVoiceTranscriptState(): VoiceTranscriptState {
  return {
    committedText: '',
    activeSegment: ''
  }
}

export function getVoiceTranscriptText(state: VoiceTranscriptState): string {
  return `${state.committedText}${state.activeSegment}`
}

export function applyVoiceRecognitionResult(
  state: VoiceTranscriptState,
  result: VoiceRecognitionResultPayload
): VoiceTranscriptState {
  const nextSegment: string = result.result.trim()
  if (nextSegment.length === 0) {
    return state
  }

  if (result.isFinal && !result.isLast) {
    return {
      committedText: `${state.committedText}${nextSegment}`,
      activeSegment: ''
    }
  }

  return {
    committedText: state.committedText,
    activeSegment: nextSegment
  }
}

export function finalizeVoiceTranscript(state: VoiceTranscriptState): VoiceTranscriptState {
  if (state.activeSegment.length === 0) {
    return state
  }

  return {
    committedText: `${state.committedText}${state.activeSegment}`,
    activeSegment: ''
  }
}
