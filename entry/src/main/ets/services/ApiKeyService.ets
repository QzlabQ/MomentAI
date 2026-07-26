import securestore from 'libsecurestore.so'
import { preferences } from '@kit.ArkData'
import { DEEPSEEK_API_KEY } from '../config/ApiConfig.generated'
import { ApiKeyCodec } from './ApiKeyCodec'

const PREFS_NAME = 'moment_data'
const PREFS_KEY_API_KEY = 'encrypted_api_key'

export class ApiKeyService {
  private static instance: ApiKeyService
  private encryptedKey: string = ''
  private decryptedKey: string = ''
  private prefs: preferences.Preferences | null = null
  private initialized: boolean = false

  private constructor() {}

  static getInstance(): ApiKeyService {
    if (!ApiKeyService.instance) {
      ApiKeyService.instance = new ApiKeyService()
    }
    return ApiKeyService.instance
  }

  async init(context: Context): Promise<void> {
    if (this.initialized) {
      return
    }

    this.prefs = preferences.getPreferencesSync(context, { name: PREFS_NAME })
    this.encryptedKey = this.prefs.getSync(PREFS_KEY_API_KEY, '') as string

    if (this.encryptedKey) {
      this.decryptedKey = this.decryptStoredKey(this.encryptedKey)
    }

    this.initialized = true
  }

  async saveApiKey(apiKey: string): Promise<boolean> {
    const trimmedKey: string = apiKey.trim()
    if (!trimmedKey) {
      return this.clearApiKey()
    }

    const encrypted: string = this.encryptForStorage(trimmedKey)
    this.encryptedKey = encrypted
    this.decryptedKey = trimmedKey

    if (this.prefs) {
      await this.prefs.put(PREFS_KEY_API_KEY, encrypted)
      await this.prefs.flush()
    }
    return true
  }

  async clearApiKey(): Promise<boolean> {
    this.encryptedKey = ''
    this.decryptedKey = ''

    if (this.prefs) {
      await this.prefs.delete(PREFS_KEY_API_KEY)
      await this.prefs.flush()
    }
    return true
  }

  getApiKey(): string {
    if (this.decryptedKey) {
      return this.decryptedKey
    }
    return DEEPSEEK_API_KEY
  }

  hasCustomKey(): boolean {
    return this.decryptedKey.length > 0
  }

  validateApiKey(apiKey: string): boolean {
    try {
      return securestore.validateApiKey(apiKey)
    } catch (_error) {
      return ApiKeyCodec.validate(apiKey)
    }
  }

  private encryptForStorage(apiKey: string): string {
    try {
      return securestore.encryptApiKey(apiKey)
    } catch (_error) {
      return ApiKeyCodec.encrypt(apiKey)
    }
  }

  private decryptStoredKey(encryptedKey: string): string {
    try {
      return securestore.decryptApiKey(encryptedKey)
    } catch (_error) {
      try {
        return ApiKeyCodec.decrypt(encryptedKey)
      } catch (_fallbackError) {
        return ''
      }
    }
  }
}
