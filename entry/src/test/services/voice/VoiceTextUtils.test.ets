import { describe, it, expect } from '@ohos/hypium'
import { insertTextAtRange } from '../../../main/ets/services/voice/VoiceTextUtils'

export default function voiceTextUtilsTest() {
  describe('VoiceTextUtils', () => {
    it('replaces a selected range with dictation text', 0, () => {
      const result = insertTextAtRange('hello world', { start: 6, end: 11 }, 'moment')

      expect(result.text).assertEqual('hello moment')
      expect(result.caret).assertEqual(12)
    })

    it('inserts at the caret when the range is collapsed', 0, () => {
      const result = insertTextAtRange('hello world', { start: 5, end: 5 }, ', brave')

      expect(result.text).assertEqual('hello, brave world')
      expect(result.caret).assertEqual(12)
    })
  })
}
