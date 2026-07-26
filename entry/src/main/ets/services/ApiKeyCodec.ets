const OBFUSCATION_KEY: number[] = [
  0x4D, 0x6F, 0x6D, 0x65, 0x6E, 0x74, 0x5F, 0x53,
  0x65, 0x63, 0x72, 0x65, 0x74, 0x4B, 0x65, 0x79,
  0x5F, 0x32, 0x30, 0x32, 0x35, 0x5F, 0x48, 0x61,
  0x72, 0x6D, 0x6F, 0x6E, 0x79, 0x4F, 0x53, 0x21
]

const BASE64_CHARS: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'

export class ApiKeyCodec {
  static validate(apiKey: string): boolean {
    const trimmed: string = apiKey.trim()
    return trimmed.length > 10 && trimmed.startsWith('sk-')
  }

  static encrypt(apiKey: string): string {
    const trimmed: string = apiKey.trim()
    const encryptedBytes: number[] = []

    for (let index = 0; index < trimmed.length; index++) {
      encryptedBytes.push(trimmed.charCodeAt(index) ^ OBFUSCATION_KEY[index % OBFUSCATION_KEY.length])
    }

    return ApiKeyCodec.base64Encode(encryptedBytes)
  }

  static decrypt(encryptedKey: string): string {
    const decodedBytes: number[] = ApiKeyCodec.base64Decode(encryptedKey)
    let result: string = ''

    for (let index = 0; index < decodedBytes.length; index++) {
      result += String.fromCharCode(decodedBytes[index] ^ OBFUSCATION_KEY[index % OBFUSCATION_KEY.length])
    }

    return result
  }

  private static base64Encode(bytes: number[]): string {
    let result: string = ''
    let index: number = 0

    while (index < bytes.length) {
      const byte1: number = bytes[index++]
      const byte2: number = index < bytes.length ? bytes[index++] : -1
      const byte3: number = index < bytes.length ? bytes[index++] : -1

      const char1: number = byte1 >> 2
      const char2: number = ((byte1 & 0x03) << 4) | (byte2 >= 0 ? (byte2 >> 4) : 0)
      const char3: number = byte2 >= 0 ? (((byte2 & 0x0f) << 2) | (byte3 >= 0 ? (byte3 >> 6) : 0)) : 64
      const char4: number = byte3 >= 0 ? (byte3 & 0x3f) : 64

      result += BASE64_CHARS.charAt(char1)
      result += BASE64_CHARS.charAt(char2)
      result += char3 === 64 ? '=' : BASE64_CHARS.charAt(char3)
      result += char4 === 64 ? '=' : BASE64_CHARS.charAt(char4)
    }

    return result
  }

  private static base64Decode(encoded: string): number[] {
    const sanitized: string = encoded.trim()
    const result: number[] = []
    let index: number = 0

    while (index < sanitized.length) {
      const char1: number = ApiKeyCodec.base64IndexOf(sanitized.charAt(index++))
      const char2: number = ApiKeyCodec.base64IndexOf(sanitized.charAt(index++))
      const rawChar3: string = index < sanitized.length ? sanitized.charAt(index++) : '='
      const rawChar4: string = index < sanitized.length ? sanitized.charAt(index++) : '='
      const char3: number = rawChar3 === '=' ? 64 : ApiKeyCodec.base64IndexOf(rawChar3)
      const char4: number = rawChar4 === '=' ? 64 : ApiKeyCodec.base64IndexOf(rawChar4)

      if (char1 < 0 || char2 < 0 || (char3 < 0 && char3 !== 64) || (char4 < 0 && char4 !== 64)) {
        continue
      }

      result.push((char1 << 2) | (char2 >> 4))
      if (char3 !== 64) {
        result.push(((char2 & 0x0f) << 4) | (char3 >> 2))
      }
      if (char4 !== 64 && char3 !== 64) {
        result.push(((char3 & 0x03) << 6) | char4)
      }
    }

    return result
  }

  private static base64IndexOf(char: string): number {
    return BASE64_CHARS.indexOf(char)
  }
}
