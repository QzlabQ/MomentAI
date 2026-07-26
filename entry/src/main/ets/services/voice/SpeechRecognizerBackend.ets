import { speechRecognizer } from '@kit.CoreSpeechKit'
import { VoiceRecognitionBackend, VoiceRecognitionListener } from './VoiceRecognitionTypes'
import { VoiceRecognitionResultPayload } from './VoiceTranscriptReducer'

function createSessionId(): string {
  const raw: string = Math.abs(Date.now()).toString(36)
  return raw.slice(-4).padStart(4, '0')
}

export class SpeechRecognizerBackend implements VoiceRecognitionBackend {
  private engine: speechRecognizer.SpeechRecognitionEngine | null = null
  private sessionId: string = ''
  private listener: VoiceRecognitionListener | null = null

  async start(listener: VoiceRecognitionListener): Promise<void> {
    this.listener = listener
    this.sessionId = createSessionId()

    if (this.engine !== null) {
      this.engine.shutdown()
      this.engine = null
    }

    const createEngineParams: speechRecognizer.CreateEngineParams = {
      language: 'zh-CN',
      online: 1,
      extraParams: {
        locate: 'CN',
        recognizerMode: 'long',
        recognizerOption: {
          enablePartialResult: true
        }
      }
    }

    this.engine = await speechRecognizer.createEngine(createEngineParams)
    this.engine.setListener({
      onStart: (_sessionId: string, _eventMessage: string) => {},
      onEvent: (_sessionId: string, _eventCode: number, _eventMessage: string) => {},
      onResult: (_sessionId: string, result: speechRecognizer.SpeechRecognitionResult) => {
        const payload: VoiceRecognitionResultPayload = {
          isFinal: result.isFinal,
          isLast: result.isLast,
          result: result.result
        }
        this.listener?.onResult(payload)
      },
      onComplete: (_sessionId: string, _eventMessage: string) => {
        this.listener?.onComplete?.()
      },
      onError: (_sessionId: string, errorCode: number, errorMessage: string) => {
        this.listener?.onError?.(new Error(`${errorCode}: ${errorMessage}`))
      }
    })

    this.engine.startListening({
      sessionId: this.sessionId,
      audioInfo: {
        audioType: 'pcm',
        sampleRate: 16000,
        soundChannel: 1,
        sampleBit: 16
      }
    })
  }

  async stop(): Promise<void> {
    this.engine?.finish(this.sessionId)
  }

  async cancel(): Promise<void> {
    this.engine?.cancel(this.sessionId)
  }

  async shutdown(): Promise<void> {
    this.engine?.shutdown()
    this.engine = null
    this.sessionId = ''
    this.listener = null
  }
}
