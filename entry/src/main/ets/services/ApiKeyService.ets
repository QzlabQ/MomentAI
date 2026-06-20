import securestore from 'libsecurestore.so'
import { preferences } from '@kit.ArkData'
import { DEEPSEEK_API_KEY } from '../config/ApiConfig.generated'

const PREFS_NAME = 'moment_data'
const PREFS_KEY_API_KEY = 'encrypted_api_key'

/**
 * API Key 管理服务
 * 优先使用用户自定义的 API Key（通过 C++ 混淆加密存储）
 * 未配置时回退到编译时默认 Key
 */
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
    if (this.initialized) return
    this.prefs = preferences.getPreferencesSync(context, { name: PREFS_NAME })
    // 从 preferences 读取加密后的 key
    this.encryptedKey = this.prefs.getSync(PREFS_KEY_API_KEY, '') as string
    if (this.encryptedKey) {
      // 通过 C++ 解密
      try {
        this.decryptedKey = securestore.decryptApiKey(this.encryptedKey)
      } catch (e) {
        this.decryptedKey = ''
      }
    }
    this.initialized = true
  }

  /**
   * 保存用户自定义 API Key
   * 通过 C++ 混淆加密后存储到 preferences
   */
  async saveApiKey(apiKey: string): Promise<boolean> {
    if (!apiKey.trim()) {
      return this.clearApiKey()
    }

    // 通过 C++ 加密
    const encrypted: string = securestore.encryptApiKey(apiKey.trim())
    this.encryptedKey = encrypted
    this.decryptedKey = apiKey.trim()

    if (this.prefs) {
      await this.prefs.put(PREFS_KEY_API_KEY, encrypted)
      await this.prefs.flush()
    }
    return true
  }

  /**
   * 清除用户自定义 API Key
   */
  async clearApiKey(): Promise<boolean> {
    this.encryptedKey = ''
    this.decryptedKey = ''
    if (this.prefs) {
      await this.prefs.delete(PREFS_KEY_API_KEY)
      await this.prefs.flush()
    }
    return true
  }

  /**
   * 获取当前生效的 API Key
   * 优先使用用户自定义 Key，未配置时使用默认 Key
   */
  getApiKey(): string {
    if (this.decryptedKey) {
      return this.decryptedKey
    }
    return DEEPSEEK_API_KEY
  }

  /**
   * 是否有用户自定义 Key
   */
  hasCustomKey(): boolean {
    return this.decryptedKey.length > 0
  }

  /**
   * 校验 API Key 格式
   */
  validateApiKey(apiKey: string): boolean {
    return securestore.validateApiKey(apiKey)
  }
}
