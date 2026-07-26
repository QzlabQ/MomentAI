import { describe, it, expect } from '@ohos/hypium'
import {
  VoiceDictationService,
} from '../../../main/ets/services/voice/VoiceDictationService'
import {
  VoiceRecognitionBackend,
  VoiceRecognitionListener
} from '../../../main/ets/services/voice/VoiceRecognitionTypes'

class FakeVoiceBackend implements VoiceRecognitionBackend {
  private listener: VoiceRecognitionListener | null = null

  async start(listener: VoiceRecognitionListener): Promise<void> {
    this.listener = listener
  }

  async stop(): Promise<void> {}

  async cancel(): Promise<void> {}

  async shutdown(): Promise<void> {}

  emitResult(isFinal: boolean, isLast: boolean, text: string): void {
    this.listener?.onResult({
      isFinal,
      isLast,
      result: text
    })
  }
}

export default function voiceDictationServiceTest() {
  describe('VoiceDictationService', () => {
    it('streams partial transcript and finalizes on stop', 0, async () => {
      const backend = new FakeVoiceBackend()
      const service = VoiceDictationService.createForTest(backend)
      const partials: string[] = []

      await service.start({
        onPartial: (text: string) => {
          partials.push(text)
        }
      })

      backend.emitResult(false, false, '今天天气')
      backend.emitResult(true, true, '今天天气不错')

      const result = await service.stop()

      expect(partials.length).assertEqual(2)
      expect(partials[0]).assertEqual('今天天气')
      expect(partials[1]).assertEqual('今天天气不错')
      expect(result.text).assertEqual('今天天气不错')
    })

    it('detects todo commands from the final transcript', 0, async () => {
      const backend = new FakeVoiceBackend()
      const service = VoiceDictationService.createForTest(backend)

      await service.start({})
      backend.emitResult(true, true, '新建待办：写周报，发邮件')

      const result = await service.stop()

      expect(result.command?.kind).assertEqual('todo')
      expect(result.command?.todos.length).assertEqual(2)
      expect(result.command?.todos[0]).assertEqual('写周报')
      expect(result.command?.todos[1]).assertEqual('发邮件')
    })
  })
}
