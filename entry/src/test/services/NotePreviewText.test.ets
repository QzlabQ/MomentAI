import { describe, it, expect } from '@ohos/hypium'
import { buildNoteDisplayTitle, buildNotePreviewText } from '../../main/ets/services/NotePreviewText'

export default function notePreviewTextTest() {
  describe('NotePreviewText', () => {
    it('builds note preview text without recording source metadata', 0, () => {
      const content = [
        '<recording-source>',
        'recordingId: r1',
        'recordingTitle: 录音 2026-07-26 23:29',
        '</recording-source>',
        '',
        '这是一段录音正文',
        '后面还有第二行'
      ].join('\n')

      expect(buildNotePreviewText(content)).assertEqual('这是一段录音正文\n后面还有第二行')
    })

    it('skips the first visible line and removes todo markers from preview text', 0, () => {
      const content = [
        '标题行',
        '正文第一段',
        '[ ] 待办一',
        '[x] 待办二',
        '正文第二段'
      ].join('\n')

      expect(buildNotePreviewText(content, true)).assertEqual('正文第一段\n正文第二段')
    })

    it('falls back to the first visible content line for display title', 0, () => {
      const content = [
        '<recording-source>',
        'recordingId: r1',
        'recordingTitle: 录音 2026-07-26 23:29',
        '</recording-source>',
        '',
        '真正的正文标题',
        '正文内容'
      ].join('\n')

      expect(buildNoteDisplayTitle('', content, '无标题')).assertEqual('真正的正文标题')
    })
  })
}
