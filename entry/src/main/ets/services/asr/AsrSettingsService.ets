import securestore from 'libsecurestore.so'
import { preferences } from '@kit.ArkData'
import { AlibabaAsrConfig, createEmptyAlibabaAsrConfig } from './AsrConfig'
import { AsrSettingsCodec } from './AsrSettingsCodec'

const PREFS_NAME: string = 'moment_asr'
const PREFS_KEY_PROVIDER: string = 'asr_provider'
const PREFS_KEY_WORKSPACE_ID: string = 'asr_workspace_id'
const PREFS_KEY_API_KEY: string = 'asr_api_key'
const PREFS_KEY_LANGUAGE: string = 'asr_language'
const DEFAULT_LANGUAGE: 'zh-CN' = 'zh-CN'
const ALIBABA_WS_HOST_SUFFIX: string = 'cn-beijing.maas.aliyuncs.com'
const ALIBABA_PROTOCOL_PREFIXES: string[] = ['wss://', 'ws://', 'https://', 'http://']

function normalizeWorkspaceIdInput(workspaceId: string): string {
  let normalized: string = workspaceId.trim()
  if (normalized.length === 0) {
    return ''
  }

  const lowerCased: string = normalized.toLowerCase()
  for (let index = 0; index < ALIBABA_PROTOCOL_PREFIXES.length; index++) {
    const prefix: string = ALIBABA_PROTOCOL_PREFIXES[index]
    if (lowerCased.startsWith(prefix)) {
      normalized = normalized.slice(prefix.length)
      break
    }
  }

  const delimiters: string[] = ['/', '?', '#']
  for (let index = 0; index < delimiters.length; index++) {
    const delimiterIndex: number = normalized.indexOf(delimiters[index])
    if (delimiterIndex >= 0) {
      normalized = normalized.slice(0, delimiterIndex)
    }
  }

  const hostSuffix: string = `.${ALIBABA_WS_HOST_SUFFIX}`
  const normalizedLowerCase: string = normalized.toLowerCase()
  if (normalizedLowerCase.endsWith(hostSuffix)) {
    normalized = normalized.slice(0, normalized.length - hostSuffix.length)
  }

  if (normalized.endsWith('.')) {
    normalized = normalized.slice(0, normalized.length - 1)
  }

  return normalized.trim().toLowerCase()
}

function isValidWorkspaceId(workspaceId: string): boolean {
  if (workspaceId.length === 0) {
    return false
  }

  return /^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$/.test(workspaceId)
}

function normalizeConfig(config: AlibabaAsrConfig): AlibabaAsrConfig {
  return {
    provider: 'alibaba',
    workspaceId: normalizeWorkspaceIdInput(config.workspaceId),
    apiKey: config.apiKey.trim(),
    language: DEFAULT_LANGUAGE
  }
}

class ArkPreferencesAdapter implements AsrSettingsPreferences {
  private readonly prefs: preferences.Preferences

  constructor(prefs: preferences.Preferences) {
    this.prefs = prefs
  }

  getSync(key: string, defaultValue: string): string {
    return this.prefs.getSync(key, defaultValue) as string
  }

  async put(key: string, value: string): Promise<void> {
    await this.prefs.put(key, value)
  }

  async delete(key: string): Promise<void> {
    await this.prefs.delete(key)
  }

  async flush(): Promise<void> {
    await this.prefs.flush()
  }
}

export interface AsrSettingsPreferences {
  getSync(key: string, defaultValue: string): string
  put(key: string, value: string): Promise<void>
  delete(key: string): Promise<void>
  flush(): Promise<void>
}

export class AsrSettingsService {
  private static instance: AsrSettingsService
  private prefs: AsrSettingsPreferences | null = null
  private config: AlibabaAsrConfig = createEmptyAlibabaAsrConfig()
  private initialized: boolean = false

  private constructor(prefs: AsrSettingsPreferences | null = null) {
    this.prefs = prefs
    if (prefs !== null) {
      this.config = this.loadConfigFromPreferences()
      this.initialized = true
    }
  }

  static getInstance(): AsrSettingsService {
    if (!AsrSettingsService.instance) {
      AsrSettingsService.instance = new AsrSettingsService()
    }
    return AsrSettingsService.instance
  }

  static createForTest(prefs: AsrSettingsPreferences): AsrSettingsService {
    return new AsrSettingsService(prefs)
  }

  async init(context: Context): Promise<void> {
    if (this.initialized) {
      return
    }

    const rawPrefs: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREFS_NAME })
    this.prefs = new ArkPreferencesAdapter(rawPrefs)
    this.config = this.loadConfigFromPreferences()
    this.initialized = true
  }

  getConfig(): AlibabaAsrConfig {
    return normalizeConfig(this.config)
  }

  async saveConfig(config: AlibabaAsrConfig): Promise<boolean> {
    const normalized: AlibabaAsrConfig = normalizeConfig(config)
    if (normalized.workspaceId.length === 0 && normalized.apiKey.length === 0) {
      return this.clearConfig()
    }

    if (this.validateConfig(normalized).length > 0) {
      return false
    }

    this.config = normalized
    const encryptedApiKey: string = this.encryptForStorage(normalized.apiKey)

    if (this.prefs !== null) {
      await this.prefs.put(PREFS_KEY_PROVIDER, normalized.provider)
      await this.prefs.put(PREFS_KEY_WORKSPACE_ID, normalized.workspaceId)
      await this.prefs.put(PREFS_KEY_API_KEY, encryptedApiKey)
      await this.prefs.put(PREFS_KEY_LANGUAGE, normalized.language)
      await this.prefs.flush()
    }

    return true
  }

  async clearConfig(): Promise<boolean> {
    this.config = createEmptyAlibabaAsrConfig()

    if (this.prefs !== null) {
      await this.prefs.delete(PREFS_KEY_PROVIDER)
      await this.prefs.delete(PREFS_KEY_WORKSPACE_ID)
      await this.prefs.delete(PREFS_KEY_API_KEY)
      await this.prefs.delete(PREFS_KEY_LANGUAGE)
      await this.prefs.flush()
    }

    return true
  }

  validateConfig(config: AlibabaAsrConfig): string {
    const normalized: AlibabaAsrConfig = normalizeConfig(config)

    if (normalized.workspaceId.length === 0) {
      return '请先配置 ASR 工作空间 ID'
    }

    if (!isValidWorkspaceId(normalized.workspaceId)) {
      return '请填写正确的 ASR 工作空间 ID（例如 ws-cn-demo）'
    }

    if (!this.validateApiKey(normalized.apiKey)) {
      return '请先配置有效的 ASR API Key'
    }

    return ''
  }

  hasUsableConfig(): boolean {
    return this.validateConfig(this.config).length === 0
  }

  private loadConfigFromPreferences(): AlibabaAsrConfig {
    if (this.prefs === null) {
      return createEmptyAlibabaAsrConfig()
    }

    const storedProvider: string = this.prefs.getSync(PREFS_KEY_PROVIDER, 'alibaba')
    const workspaceId: string = this.prefs.getSync(PREFS_KEY_WORKSPACE_ID, '')
    const encryptedApiKey: string = this.prefs.getSync(PREFS_KEY_API_KEY, '')
    const storedLanguage: string = this.prefs.getSync(PREFS_KEY_LANGUAGE, DEFAULT_LANGUAGE)

    const config: AlibabaAsrConfig = {
      provider: storedProvider === 'alibaba' ? 'alibaba' : 'alibaba',
      workspaceId,
      apiKey: encryptedApiKey.length > 0 ? this.decryptStoredApiKey(encryptedApiKey) : '',
      language: storedLanguage === DEFAULT_LANGUAGE ? DEFAULT_LANGUAGE : DEFAULT_LANGUAGE
    }

    return normalizeConfig(config)
  }

  private validateApiKey(apiKey: string): boolean {
    try {
      return securestore.validateApiKey(apiKey)
    } catch (_error) {
      return AsrSettingsCodec.validate(apiKey)
    }
  }

  private encryptForStorage(apiKey: string): string {
    try {
      return securestore.encryptApiKey(apiKey)
    } catch (_error) {
      return AsrSettingsCodec.encrypt(apiKey)
    }
  }

  private decryptStoredApiKey(encryptedApiKey: string): string {
    try {
      return securestore.decryptApiKey(encryptedApiKey)
    } catch (_error) {
      try {
        return AsrSettingsCodec.decrypt(encryptedApiKey)
      } catch (_fallbackError) {
        return ''
      }
    }
  }
}
