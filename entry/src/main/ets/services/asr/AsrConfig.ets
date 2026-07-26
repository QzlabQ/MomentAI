export type AsrProvider = 'alibaba'
export type AlibabaAsrLanguage = 'zh-CN'

export interface AlibabaAsrConfig {
  provider: AsrProvider
  workspaceId: string
  apiKey: string
  language: AlibabaAsrLanguage
}

export function createEmptyAlibabaAsrConfig(): AlibabaAsrConfig {
  return {
    provider: 'alibaba',
    workspaceId: '',
    apiKey: '',
    language: 'zh-CN'
  }
}
