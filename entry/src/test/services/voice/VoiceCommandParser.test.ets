import { describe, it, expect } from '@ohos/hypium'
import { parseVoiceCommand } from '../../../main/ets/services/voice/VoiceCommandParser'

export default function voiceCommandParserTest() {
  describe('VoiceCommandParser', () => {
    it('parses 新建待办 command text into todo items', 0, () => {
      const result = parseVoiceCommand('新建待办：写周报，发邮件；安排会议')

      expect(result.kind).assertEqual('todo')
      expect(result.todos.length).assertEqual(3)
      expect(result.todos[0]).assertEqual('写周报')
      expect(result.todos[1]).assertEqual('发邮件')
      expect(result.todos[2]).assertEqual('安排会议')
    })

    it('keeps ordinary dictation as plain text', 0, () => {
      const result = parseVoiceCommand('今天下午去开会')

      expect(result.kind).assertEqual('text')
      expect(result.text).assertEqual('今天下午去开会')
      expect(result.todos.length).assertEqual(0)
    })
  })
}
