import { describe, it, expect } from '@ohos/hypium';
import {
  DeepSeekLLMClient,
  DeepSeekLLMClientDeps,
  DeepSeekRequestContext,
  DeepSeekStreamRequestHandlers
} from '../../main/ets/services/llm/DeepSeekLLMClient';
import { LLMMessage } from '../../main/ets/services/llm/LLMClient';

function createMessages(): LLMMessage[] {
  return [
    { role: 'system', content: '你是助手' },
    { role: 'user', content: '请打招呼' }
  ];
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
          return '{"choices":[{"message":{"content":"完整回复"}}]}';
        }
      };
      const client = new DeepSeekLLMClient(deps);

      const text: string = await client.chat(createMessages());

      expect(text).assertEqual('完整回复');
    });

    it('streamChat streams tokens and completes with merged text', 0, async () => {
      const events: string[] = [];
      const tokens: string[] = [];
      let completedText: string = '';

      const deps: DeepSeekLLMClientDeps = {
        apiKey: 'test-key',
        sendStreamRequest: async (_request: DeepSeekRequestContext, handlers: DeepSeekStreamRequestHandlers): Promise<void> => {
          handlers.onData('data: {"choices":[{"delta":{"content":"流"}}]}\n');
          handlers.onData('data: {"choices":[{"delta":{"content":"式"}}]}\n');
          handlers.onData('data: {"choices":[{"delta":{"content":"输"}}]}\n');
          handlers.onData('data: {"choices":[{"delta":{"content":"出"}}]}');
          handlers.onEnd();
        }
      };
      const client = new DeepSeekLLMClient(deps);

      await client.streamChat(createMessages(), {
        onStart: () => {
          events.push('start');
        },
        onToken: (token: string) => {
          events.push(`token:${token}`);
          tokens.push(token);
        },
        onComplete: (fullText: string) => {
          events.push(`complete:${fullText}`);
          completedText = fullText;
        }
      });

      expect(events[0]).assertEqual('start');
      expect(tokens.join('')).assertEqual('流式输出');
      expect(completedText).assertEqual('流式输出');
      expect(events[events.length - 1]).assertEqual('complete:流式输出');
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

      expect(errorMessage).assertEqual('请先配置API_KEY');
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
          onError: (error: Error) => {
            errorMessage = error.message;
          }
        });
      } catch (error) {
        if (error instanceof Error) {
          thrownMessage = error.message;
        }
      }

      expect(errorMessage).assertEqual('请先配置API_KEY');
      expect(thrownMessage).assertEqual('请先配置API_KEY');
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
          onError: (error: Error) => {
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
