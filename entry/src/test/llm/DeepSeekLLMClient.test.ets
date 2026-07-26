import { describe, it, expect } from '@ohos/hypium';
import { http } from '@kit.NetworkKit';
import {
  DeepSeekLLMClient,
  DeepSeekLLMClientDeps,
  DeepSeekRequestContext,
  DeepSeekStreamHttpRequest,
  DeepSeekTextDecoder,
  DeepSeekStreamRequestHandlers
} from '../../main/ets/services/llm/DeepSeekLLMClient';
import { LLMChatOptions, LLMMessage, LLMStreamListener } from '../../main/ets/services/llm/LLMClient';

function createMessages(): LLMMessage[] {
  return [
    { role: 'system', content: 'You are a helper' },
    { role: 'user', content: 'Say hello' }
  ];
}

function waitForResult<T>(promise: Promise<T>, timeoutValue: T, timeoutMs: number): Promise<T> {
  return Promise.race([
    promise,
    new Promise<T>((resolve: (value: T) => void) => {
      setTimeout((): void => {
        resolve(timeoutValue);
      }, timeoutMs);
    })
  ]);
}

function encodeAscii(text: string): ArrayBuffer {
  const bytes: Uint8Array = new Uint8Array(text.length);
  for (let index = 0; index < text.length; index++) {
    bytes[index] = text.charCodeAt(index);
  }
  return bytes.buffer;
}

function decodeAscii(bytes: Uint8Array): string {
  let text: string = '';
  for (let index = 0; index < bytes.length; index++) {
    text += String.fromCharCode(bytes[index]);
  }
  return text;
}

class FakeStreamHttpRequest implements DeepSeekStreamHttpRequest {
  private readonly onRequestInStream: ((request: FakeStreamHttpRequest) => void) | null;
  private dataReceiveHandler: ((buffer: ArrayBuffer) => void) | null = null;
  private dataEndHandler: (() => void) | null = null;
  callbackError: Error | null = null;

  constructor(onRequestInStream?: (request: FakeStreamHttpRequest) => void) {
    this.onRequestInStream = onRequestInStream ?? null;
  }

  async requestInStream(_url: string, _options: http.HttpRequestOptions): Promise<number> {
    this.onRequestInStream?.(this);
    return 200;
  }

  on(event: 'dataReceive' | 'dataEnd', callback: ((buffer: ArrayBuffer) => void) | (() => void)): void {
    if (event === 'dataReceive') {
      this.dataReceiveHandler = callback as (buffer: ArrayBuffer) => void;
    } else {
      this.dataEndHandler = callback as () => void;
    }
  }

  off(event: 'dataReceive' | 'dataEnd', callback: ((buffer: ArrayBuffer) => void) | (() => void)): void {
    if (event === 'dataReceive' && this.dataReceiveHandler === callback) {
      this.dataReceiveHandler = null;
      return;
    }
    if (event === 'dataEnd' && this.dataEndHandler === callback) {
      this.dataEndHandler = null;
    }
  }

  destroy(): void {
  }

  emitData(chunk: string): void {
    if (this.dataReceiveHandler === null) {
      return;
    }
    try {
      this.dataReceiveHandler(encodeAscii(chunk));
    } catch (error) {
      this.callbackError = error instanceof Error ? error : new Error(String(error));
    }
  }

  emitEnd(): void {
    if (this.dataEndHandler === null) {
      return;
    }
    try {
      this.dataEndHandler();
    } catch (error) {
      this.callbackError = error instanceof Error ? error : new Error(String(error));
    }
  }
}

export default function deepSeekLLMClientTest() {
  describe('DeepSeekLLMClient', () => {
    it('looks up the api key for each request', 0, async () => {
      let currentApiKey: string = 'first-key';
      let capturedApiKey: string = '';

      const deps: DeepSeekLLMClientDeps = {
        getApiKey: (): string => {
          return currentApiKey;
        },
        sendJsonRequest: async (request: DeepSeekRequestContext): Promise<string> => {
          capturedApiKey = request.apiKey;
          return '{"choices":[{"message":{"content":"ok"}}]}';
        }
      };
      const client = new DeepSeekLLMClient(deps);

      currentApiKey = 'updated-key';
      await client.chat(createMessages());

      expect(capturedApiKey).assertEqual('updated-key');
    });

    it('chat returns full text for chat requests', 0, async () => {
      const deps: DeepSeekLLMClientDeps = {
        apiKey: 'test-key',
        sendJsonRequest: async (_request: DeepSeekRequestContext): Promise<string> => {
          return '{"choices":[{"message":{"content":"full reply"}}]}';
        }
      };
      const client = new DeepSeekLLMClient(deps);

      const text: string = await client.chat(createMessages());

      expect(text).assertEqual('full reply');
    });

    it('chat forwards timeout options to request handling', 0, async () => {
      let capturedReadTimeout: number = 0;
      let capturedConnectTimeout: number = 0;

      const deps: DeepSeekLLMClientDeps = {
        apiKey: 'test-key',
        sendJsonRequest: async (request: DeepSeekRequestContext): Promise<string> => {
          capturedReadTimeout = request.readTimeout;
          capturedConnectTimeout = request.connectTimeout;
          return '{"choices":[{"message":{"content":"ok"}}]}';
        }
      };
      const client = new DeepSeekLLMClient(deps);
      const options: LLMChatOptions = {
        readTimeout: 120000,
        connectTimeout: 60000
      };

      await client.chat(createMessages(), options);

      expect(capturedReadTimeout).assertEqual(120000);
      expect(capturedConnectTimeout).assertEqual(60000);
    });

    it('chat rejects empty model responses', 0, async () => {
      let errorMessage: string = '';

      const deps: DeepSeekLLMClientDeps = {
        apiKey: 'test-key',
        sendJsonRequest: async (_request: DeepSeekRequestContext): Promise<string> => {
          return '{"choices":[]}';
        }
      };
      const client = new DeepSeekLLMClient(deps);

      try {
        await client.chat(createMessages());
      } catch (error) {
        if (error instanceof Error) {
          errorMessage = error.message;
        }
      }

      expect(errorMessage).assertEqual('未获取到有效响应');
    });

    it('streamChat streams tokens and completes with merged text', 0, async () => {
      const events: string[] = [];
      const tokens: string[] = [];
      let completedText: string = '';

      const deps: DeepSeekLLMClientDeps = {
        apiKey: 'test-key',
        sendStreamRequest: async (_request: DeepSeekRequestContext, handlers: DeepSeekStreamRequestHandlers): Promise<void> => {
          handlers.onData('data: {"choices":[{"delta":{"content":"st"}}]}\n');
          handlers.onData('data: {"choices":[{"delta":{"content":"ream"}}]}\n');
          handlers.onData('data: {"choices":[{"delta":{"content":" out"}}]}');
          handlers.onEnd();
        }
      };
      const client = new DeepSeekLLMClient(deps);

      await client.streamChat(createMessages(), {
        onStart: (): void => {
          events.push('start');
        },
        onToken: (token: string): void => {
          events.push(`token:${token}`);
          tokens.push(token);
        },
        onComplete: (fullText: string): void => {
          events.push(`complete:${fullText}`);
          completedText = fullText;
        }
      });

      expect(events[0]).assertEqual('start');
      expect(tokens.join('')).assertEqual('stream out');
      expect(completedText).assertEqual('stream out');
      expect(events[events.length - 1]).assertEqual('complete:stream out');
    });

    it('streamChat forwards timeout options to request handling', 0, async () => {
      let capturedReadTimeout: number = 0;
      let capturedConnectTimeout: number = 0;

      const deps: DeepSeekLLMClientDeps = {
        apiKey: 'test-key',
        sendStreamRequest: async (
          request: DeepSeekRequestContext,
          handlers: DeepSeekStreamRequestHandlers
        ): Promise<void> => {
          capturedReadTimeout = request.readTimeout;
          capturedConnectTimeout = request.connectTimeout;
          handlers.onData('data: {"choices":[{"delta":{"content":"ok"}}]}');
          handlers.onEnd();
        }
      };
      const client = new DeepSeekLLMClient(deps);
      const listener: LLMStreamListener = {};
      const options: LLMChatOptions = {
        readTimeout: 120000,
        connectTimeout: 60000
      };

      await client.streamChat(createMessages(), listener, options);

      expect(capturedReadTimeout).assertEqual(120000);
      expect(capturedConnectTimeout).assertEqual(60000);
    });

    it('streamChat falls back to chat when the stream only yields reasoning tokens', 0, async () => {
      const tokens: string[] = [];
      let completedText: string = '';
      let fallbackCalls: number = 0;

      const deps: DeepSeekLLMClientDeps = {
        apiKey: 'test-key',
        sendJsonRequest: async (_request: DeepSeekRequestContext): Promise<string> => {
          fallbackCalls += 1;
          return '{"choices":[{"message":{"content":"fallback reply"}}]}';
        },
        sendStreamRequest: async (_request: DeepSeekRequestContext, handlers: DeepSeekStreamRequestHandlers): Promise<void> => {
          handlers.onData('data: {"choices":[{"delta":{"reasoning_content":"thinking"}}]}\n');
          handlers.onData('data: [DONE]\n');
          handlers.onEnd();
        }
      };
      const client = new DeepSeekLLMClient(deps);

      await client.streamChat(createMessages(), {
        onToken: (token: string): void => {
          tokens.push(token);
        },
        onComplete: (fullText: string): void => {
          completedText = fullText;
        }
      });

      expect(fallbackCalls).assertEqual(1);
      expect(tokens.length).assertEqual(1);
      expect(tokens[0]).assertEqual('fallback reply');
      expect(completedText).assertEqual('fallback reply');
    });

    it('streamChat reports empty response when both stream and fallback are empty', 0, async () => {
      let errorMessage: string = '';
      let thrownMessage: string = '';

      const deps: DeepSeekLLMClientDeps = {
        apiKey: 'test-key',
        sendJsonRequest: async (_request: DeepSeekRequestContext): Promise<string> => {
          return '{"choices":[]}';
        },
        sendStreamRequest: async (_request: DeepSeekRequestContext, handlers: DeepSeekStreamRequestHandlers): Promise<void> => {
          handlers.onData('data: [DONE]\n');
          handlers.onEnd();
        }
      };
      const client = new DeepSeekLLMClient(deps);

      try {
        await client.streamChat(createMessages(), {
          onError: (error: Error): void => {
            errorMessage = error.message;
          }
        });
      } catch (error) {
        if (error instanceof Error) {
          thrownMessage = error.message;
        }
      }

      expect(errorMessage).assertEqual('未获取到有效响应');
      expect(thrownMessage).assertEqual('未获取到有效响应');
    });

    it('streamChat rejects once when token listeners throw during transport callbacks', 0, async () => {
      const streamRequest: FakeStreamHttpRequest = new FakeStreamHttpRequest((request: FakeStreamHttpRequest): void => {
        request.emitData('data: {"choices":[{"delta":{"content":"boom"}}]}\n');
        request.emitEnd();
      });
      const errorMessages: string[] = [];
      let completedCount: number = 0;
      const client = new DeepSeekLLMClient({
        apiKey: 'test-key',
        createStreamRequest: (): DeepSeekStreamHttpRequest => {
          return streamRequest;
        },
        createTextDecoder: (): DeepSeekTextDecoder => {
          return {
            decodeToString: (input: Uint8Array): string => {
              return decodeAscii(input);
            }
          };
        }
      });

      const streamPromise: Promise<string> = client.streamChat(createMessages(), {
        onToken: (_token: string): void => {
          throw new Error('listener failed');
        },
        onComplete: (_fullText: string): void => {
          completedCount += 1;
        },
        onError: (error: Error): void => {
          errorMessages.push(error.message);
        }
      }).then((): string => {
        return 'resolved';
      }).catch((error: Error): string => {
        return `rejected:${error.message}`;
      });

      const outcome: string = await waitForResult(streamPromise, 'timeout', 50);

      expect(outcome).assertEqual('rejected:listener failed');
      expect(completedCount).assertEqual(0);
      expect(errorMessages.length).assertEqual(1);
      expect(errorMessages[0]).assertEqual('listener failed');
      expect(streamRequest.callbackError).assertNull();
    });

    it('streamChat rejects once when completion listeners throw during transport callbacks', 0, async () => {
      const streamRequest: FakeStreamHttpRequest = new FakeStreamHttpRequest((request: FakeStreamHttpRequest): void => {
        request.emitData('data: {"choices":[{"delta":{"content":"done"}}]}\n');
        request.emitEnd();
      });
      const errorMessages: string[] = [];
      const client = new DeepSeekLLMClient({
        apiKey: 'test-key',
        createStreamRequest: (): DeepSeekStreamHttpRequest => {
          return streamRequest;
        },
        createTextDecoder: (): DeepSeekTextDecoder => {
          return {
            decodeToString: (input: Uint8Array): string => {
              return decodeAscii(input);
            }
          };
        }
      });

      const streamPromise: Promise<string> = client.streamChat(createMessages(), {
        onComplete: (_fullText: string): void => {
          throw new Error('complete failed');
        },
        onError: (error: Error): void => {
          errorMessages.push(error.message);
        }
      }).then((): string => {
        return 'resolved';
      }).catch((error: Error): string => {
        return `rejected:${error.message}`;
      });

      const outcome: string = await waitForResult(streamPromise, 'timeout', 50);

      expect(outcome).assertEqual('rejected:complete failed');
      expect(errorMessages.length).assertEqual(1);
      expect(errorMessages[0]).assertEqual('complete failed');
      expect(streamRequest.callbackError).assertNull();
    });

    it('fails fast when api key is missing', 0, async () => {
      let errorMessage: string = '';

      const deps: DeepSeekLLMClientDeps = {
        apiKey: ''
      };
      const client = new DeepSeekLLMClient(deps);

      try {
        await client.chat(createMessages());
      } catch (error) {
        if (error instanceof Error) {
          errorMessage = error.message;
        }
      }

      expect(errorMessage).assertEqual('未检测到有效的 DeepSeek API Key，请在设置中填写以 sk- 开头的官方 Key');
    });

    it('streamChat reports preflight failures through onError', 0, async () => {
      let errorMessage: string = '';
      let thrownMessage: string = '';

      const deps: DeepSeekLLMClientDeps = {
        apiKey: ''
      };
      const client = new DeepSeekLLMClient(deps);

      try {
        await client.streamChat(createMessages(), {
          onError: (error: Error): void => {
            errorMessage = error.message;
          }
        });
      } catch (error) {
        if (error instanceof Error) {
          thrownMessage = error.message;
        }
      }

      expect(errorMessage).assertEqual('未检测到有效的 DeepSeek API Key，请在设置中填写以 sk- 开头的官方 Key');
      expect(thrownMessage).assertEqual('未检测到有效的 DeepSeek API Key，请在设置中填写以 sk- 开头的官方 Key');
    });

    it('streamChat reports transport failures through onError', 0, async () => {
      let errorMessage: string = '';
      let thrownMessage: string = '';

      const deps: DeepSeekLLMClientDeps = {
        apiKey: 'test-key',
        sendStreamRequest: async (
          _request: DeepSeekRequestContext,
          _handlers: DeepSeekStreamRequestHandlers
        ): Promise<void> => {
          throw new Error('stream transport failed');
        }
      };
      const client = new DeepSeekLLMClient(deps);

      try {
        await client.streamChat(createMessages(), {
          onError: (error: Error): void => {
            errorMessage = error.message;
          }
        });
      } catch (error) {
        if (error instanceof Error) {
          thrownMessage = error.message;
        }
      }

      expect(errorMessage).assertEqual('stream transport failed');
      expect(thrownMessage).assertEqual('stream transport failed');
    });
  });
}
