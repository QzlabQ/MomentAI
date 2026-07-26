import {
  RecordingLifecycleState,
  RecordingTranscriptResultPayload,
  RecordingTranscriptState
} from './RecordingTypes'

function normalizeTranscriptSegment(text: string): string {
  return text.trim()
}

function appendCommittedSegment(segments: string[], segment: string): string[] {
  if (segment.length === 0) {
    return segments
  }
  if (segments.length > 0 && segments[segments.length - 1] === segment) {
    return segments
  }
  return [...segments, segment]
}

export function createRecordingTranscriptState(
  status: RecordingLifecycleState = 'draft'
): RecordingTranscriptState {
  return {
    committedSegments: [],
    partialText: '',
    status
  }
}

export function getRecordingTranscriptText(state: RecordingTranscriptState): string {
  const parts: string[] = [...state.committedSegments]
  const partialText: string = normalizeTranscriptSegment(state.partialText)
  if (partialText.length > 0) {
    parts.push(partialText)
  }
  return parts.join('\n')
}

export function applyRecordingTranscriptResult(
  state: RecordingTranscriptState,
  result: RecordingTranscriptResultPayload
): RecordingTranscriptState {
  const nextSegment: string = normalizeTranscriptSegment(result.result)
  if (nextSegment.length === 0) {
    return result.isLast ? finalizeRecordingTranscript(state) : state
  }

  if (result.isFinal) {
    return {
      committedSegments: appendCommittedSegment(state.committedSegments, nextSegment),
      partialText: '',
      status: result.isLast ? 'ready' : 'recording'
    }
  }

  return {
    committedSegments: state.committedSegments,
    partialText: nextSegment,
    status: 'recording'
  }
}

export function finalizeRecordingTranscript(
  state: RecordingTranscriptState,
  status: RecordingLifecycleState = 'ready'
): RecordingTranscriptState {
  const partialText: string = normalizeTranscriptSegment(state.partialText)
  if (partialText.length === 0) {
    return {
      committedSegments: [...state.committedSegments],
      partialText: '',
      status
    }
  }

  return {
    committedSegments: appendCommittedSegment(state.committedSegments, partialText),
    partialText: '',
    status
  }
}
