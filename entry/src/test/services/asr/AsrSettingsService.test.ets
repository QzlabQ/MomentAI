import { describe, expect, it } from '@ohos/hypium'
import {
  AlibabaAsrConfig,
  createEmptyAlibabaAsrConfig
} from '../../../main/ets/services/asr/AsrConfig'
import {
  AsrSettingsPreferences,
  AsrSettingsService
} from '../../../main/ets/services/asr/AsrSettingsService'

class InMemoryAsrPreferences implements AsrSettingsPreferences {
  private store: Map<string, string> = new Map()

  getSync(key: string, defaultValue: string): string {
    return this.store.get(key) ?? defaultValue
  }

  async put(key: string, value: string): Promise<void> {
    this.store.set(key, value)
  }

  async delete(key: string): Promise<void> {
    this.store.delete(key)
  }

  async flush(): Promise<void> {}
}

export default function asrSettingsServiceTest() {
  describe('AsrSettingsService', () => {
    it('stores and restores a complete Alibaba ASR config', 0, async () => {
      const prefs = new InMemoryAsrPreferences()
      const service = AsrSettingsService.createForTest(prefs)
      const config: AlibabaAsrConfig = {
        provider: 'alibaba',
        workspaceId: 'ws-cn-demo',
        apiKey: 'sk-demo-1234567890',
        language: 'zh-CN'
      }

      await service.saveConfig(config)
      const restored = service.getConfig()

      expect(restored.workspaceId).assertEqual('ws-cn-demo')
      expect(restored.apiKey).assertEqual('sk-demo-1234567890')
      expect(service.hasUsableConfig()).assertTrue()
    })

    it('returns a Chinese validation message when workspace id is missing', 0, () => {
      const prefs = new InMemoryAsrPreferences()
      const service = AsrSettingsService.createForTest(prefs)
      const invalid = createEmptyAlibabaAsrConfig()
      invalid.apiKey = 'sk-demo-1234567890'

      expect(service.validateConfig(invalid)).assertEqual('璇峰厛閰嶇疆 ASR 宸ヤ綔绌洪棿 ID')
      expect(service.hasUsableConfig()).assertFalse()
    })
  })
}
