import { describe, it, expect } from '@ohos/hypium';
import { DeepSeekChatFlow, DeepSeekChatFlowCallbacks } from '../../main/ets/pages/chat/DeepSeekChatFlow';
import { LLMClient, LLMChatOptions, LLMMessage, LLMStreamListener } from '../../main/ets/services/llm/LLMClient';

class FakeLLMClient implements LLMClient {
  streamTokens: string[] = [];
  streamError: Error | null = null;
  lastMessages: LLMMessage[] = [];
  lastOptions: LLMChatOptions | undefined = undefined;

  async chat(_messages: LLMMessage[], _options?: LLMChatOptions): Promise<string> {
    return '';
  }

  async streamChat(messages: LLMMessage[], listener: LLMStreamListener, options?: LLMChatOptions): Promise<void> {
    this.lastMessages = messages;
    this.lastOptions = options;
    listener.onStart?.();

    if (this.streamError !== null) {
      listener.onError?.(this.streamError);
      throw this.streamError;
    }

    for (let index = 0; index < this.streamTokens.length; index++) {
      listener.onToken?.(this.streamTokens[index]);
    }

    listener.onComplete?.(this.streamTokens.join(''));
  }
}

export default function deepSeekChatFlowTest() {
  describe('DeepSeekChatFlow', () => {
    it('returns early for blank input', 0, async () => {
      const client: FakeLLMClient = new FakeLLMClient();
      const flow: DeepSeekChatFlow = new DeepSeekChatFlow(client);
      let didStart: boolean = false;

      await flow.sendMessage('   ', '', {
        onStart: (): void => {
          didStart = true;
        }
      });

      expect(didStart).assertFalse();
      expect(client.lastMessages.length).assertEqual(0);
    });

    it('clears old response and accumulates streamed tokens through callbacks', 0, async () => {
      const client: FakeLLMClient = new FakeLLMClient();
      client.streamTokens = ['new ', 'reply'];
      const flow: DeepSeekChatFlow = new DeepSeekChatFlow(client);
      let responseText: string = 'old response';
      let isLoading: boolean = false;
      const events: string[] = [];

      const callbacks: DeepSeekChatFlowCallbacks = {
        onStart: (): void => {
          responseText = '';
          isLoading = true;
          events.push('start');
        },
        onToken: (token: string): void => {
          responseText += token;
          events.push(`token:${token}`);
        },
        onComplete: (): void => {
          isLoading = false;
          events.push('complete');
        },
        onError: (_message: string): void => {
          events.push('error');
        }
      };

      await flow.sendMessage('hello', '', callbacks);

      expect(responseText).assertEqual('new reply');
      expect(isLoading).assertFalse();
      expect(events[0]).assertEqual('start');
      expect(events[1]).assertEqual('token:new ');
      expect(events[2]).assertEqual('token:reply');
      expect(events[3]).assertEqual('complete');
      expect(client.lastMessages.length).assertEqual(1);
      expect(client.lastMessages[0].role).assertEqual('user');
      expect(client.lastMessages[0].content).assertEqual('hello');
    });

    it('trims user input before forwarding it to the model', 0, async () => {
      const client: FakeLLMClient = new FakeLLMClient();
      const flow: DeepSeekChatFlow = new DeepSeekChatFlow(client);

      await flow.sendMessage('  hello  ', '', {});

      expect(client.lastMessages.length).assertEqual(1);
      expect(client.lastMessages[0].role).assertEqual('user');
      expect(client.lastMessages[0].content).assertEqual('hello');
    });

    it('forwards readable error messages and ends loading through callbacks', 0, async () => {
      const client: FakeLLMClient = new FakeLLMClient();
      client.streamError = new Error('stream transport failed');
      const flow: DeepSeekChatFlow = new DeepSeekChatFlow(client);
      let responseText: string = 'old response';
      let isLoading: boolean = false;
      let errorMessage: string = '';

      const callbacks: DeepSeekChatFlowCallbacks = {
        onStart: (): void => {
          responseText = '';
          isLoading = true;
        },
        onToken: (token: string): void => {
          responseText += token;
        },
        onComplete: (): void => {
          isLoading = false;
        },
        onError: (message: string): void => {
          errorMessage = message;
          responseText = message;
          isLoading = false;
        }
      };

      await flow.sendMessage('hello', 'system prompt', callbacks);

      expect(responseText).assertEqual('stream transport failed');
      expect(errorMessage).assertEqual('stream transport failed');
      expect(isLoading).assertFalse();
      expect(client.lastMessages.length).assertEqual(2);
      expect(client.lastMessages[0].role).assertEqual('system');
      expect(client.lastMessages[0].content).assertEqual('system prompt');
      expect(client.lastMessages[1].role).assertEqual('user');
      expect(client.lastMessages[1].content).assertEqual('hello');
    });

    it('extracts message from object-shaped thrown errors', 0, async () => {
      const client: FakeLLMClient = new FakeLLMClient();
      client.streamError = { message: 'plain object failure' } as Error;
      const flow: DeepSeekChatFlow = new DeepSeekChatFlow(client);
      let errorMessage: string = '';

      await flow.sendMessage('hello', '', {
        onError: (message: string): void => {
          errorMessage = message;
        }
      });

      expect(errorMessage).assertEqual('plain object failure');
    });
  });
}
