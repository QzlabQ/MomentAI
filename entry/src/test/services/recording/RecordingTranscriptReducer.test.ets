import { describe, it, expect } from '@ohos/hypium'
import {
  applyRecordingTranscriptResult,
  createRecordingTranscriptState,
  getRecordingTranscriptText
} from '../../../main/ets/services/recording/RecordingTranscriptReducer'
import { RecordingTranscriptState } from '../../../main/ets/services/recording/RecordingTypes'

export default function recordingTranscriptReducerTest() {
  describe('RecordingTranscriptReducer', () => {
    it('keeps the latest partial text without losing committed final text', 0, () => {
      let state: RecordingTranscriptState = createRecordingTranscriptState()

      state = applyRecordingTranscriptResult(state, {
        result: 'first partial',
        isFinal: false,
        isLast: false
      })
      state = applyRecordingTranscriptResult(state, {
        result: 'first final',
        isFinal: true,
        isLast: false
      })
      state = applyRecordingTranscriptResult(state, {
        result: 'second final',
        isFinal: true,
        isLast: true
      })

      expect(getRecordingTranscriptText(state)).assertEqual('first final\nsecond final')
      expect(state.status).assertEqual('ready')
    })
  })
}
