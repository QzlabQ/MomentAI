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
    it('chat returns full text for chat requests', 0, async () => {
      const client = new DeepSeekLLMClient({
        apiKey: 'test-key',
        sendJsonRequest: async (_request: DeepSeekRequestContext): Promise<string> => {
          return '{"choices":[{"message":{"content":"完整回复"}}]}';
        }
      });

      const text = await client.chat(createMessages());

      expect(text).assertEqual('完整回复');
    });

    it('streamChat streams tokens and completes with merged text', 0, async () => {
      const events: string[] = [];
      const tokens: string[] = [];
      let completedText = '';

      const client = new DeepSeekLLMClient({
        apiKey: 'test-key',
        sendStreamRequest: async (_request: DeepSeekRequestContext, handlers: DeepSeekStreamRequestHandlers): Promise<void> => {
          handlers.onData('data: {"choices":[{"delta":{"content":"流"}}]}\n');
          handlers.onData('data: {"choices":[{"delta":{"content":"式"}}]}\n');
          handlers.onData('data: {"choices":[{"delta":{"content":"输"}}]}\n');
          handlers.onData('data: {"choices":[{"delta":{"content":"出"}}]}\n');
          handlers.onData('data: [DONE]\n');
          handlers.onEnd();
        }
      });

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
      let errorMessage = '';

      const client = new DeepSeekLLMClient({
        apiKey: ''
      });

      try {
        await client.chat(createMessages());
      } catch (error) {
        if (error instanceof Error) {
          errorMessage = error.message;
        }
      }

      expect(errorMessage).assertEqual('请先配置API_KEY');
    });
  });
}
