import { StreamingRecordingRecognizerBackend } from '../recording/RecordingTypes'
import { AlibabaAsrConfig } from './AsrConfig'
import { AlibabaRealtimeSpeechRecognizerBackend, AlibabaSocketTransport } from './AlibabaRealtimeSpeechRecognizerBackend'
import { AsrSettingsService } from './AsrSettingsService'

export class RecordingRecognizerFactory {
  static create(): StreamingRecordingRecognizerBackend {
    const service: AsrSettingsService = AsrSettingsService.getInstance()
    const config: AlibabaAsrConfig = service.getConfig()
    const validationMessage: string = service.validateConfig(config)
    if (validationMessage.length > 0) {
      throw new Error(validationMessage)
    }
    return new AlibabaRealtimeSpeechRecognizerBackend(config)
  }

  static createForConfig(
    config: AlibabaAsrConfig,
    transport?: AlibabaSocketTransport
  ): StreamingRecordingRecognizerBackend {
    if (transport !== undefined) {
      return AlibabaRealtimeSpeechRecognizerBackend.createForTest(config, transport)
    }
    return new AlibabaRealtimeSpeechRecognizerBackend(config)
  }
}
