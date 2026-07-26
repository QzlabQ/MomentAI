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

    it('normalizes a pasted Alibaba websocket url to a workspace id', 0, async () => {
      const prefs = new InMemoryAsrPreferences()
      const service = AsrSettingsService.createForTest(prefs)
      const config: AlibabaAsrConfig = {
        provider: 'alibaba',
        workspaceId: 'wss://ws-cn-demo.cn-beijing.maas.aliyuncs.com/api-ws/v1/inference/',
        apiKey: 'sk-demo-1234567890',
        language: 'zh-CN'
      }

      await service.saveConfig(config)
      const restored = service.getConfig()

      expect(restored.workspaceId).assertEqual('ws-cn-demo')
      expect(service.hasUsableConfig()).assertTrue()
    })

    it('returns a Chinese validation message when workspace id is missing', 0, () => {
      const prefs = new InMemoryAsrPreferences()
      const service = AsrSettingsService.createForTest(prefs)
      const invalid = createEmptyAlibabaAsrConfig()
      invalid.apiKey = 'sk-demo-1234567890'

      expect(service.validateConfig(invalid)).assertEqual('请先配置 ASR 工作空间 ID')
      expect(service.hasUsableConfig()).assertFalse()
    })

    it('returns a Chinese validation message when api key is invalid', 0, () => {
      const prefs = new InMemoryAsrPreferences()
      const service = AsrSettingsService.createForTest(prefs)
      const invalid = createEmptyAlibabaAsrConfig()
      invalid.workspaceId = 'ws-cn-demo'
      invalid.apiKey = 'demo-key'

      expect(service.validateConfig(invalid)).assertEqual('请先配置有效的 ASR API Key')
      expect(service.hasUsableConfig()).assertFalse()
    })

    it('returns a Chinese validation message when workspace id is malformed', 0, () => {
      const prefs = new InMemoryAsrPreferences()
      const service = AsrSettingsService.createForTest(prefs)
      const invalid = createEmptyAlibabaAsrConfig()
      invalid.workspaceId = 'bad workspace id'
      invalid.apiKey = 'sk-demo-1234567890'

      expect(service.validateConfig(invalid)).assertEqual('请填写正确的 ASR 工作空间 ID（例如 ws-cn-demo）')
      expect(service.hasUsableConfig()).assertFalse()
    })
  })
}
