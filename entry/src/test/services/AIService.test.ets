import { describe, it, expect } from '@ohos/hypium';
import { AIService } from '../../main/ets/services/AIService';
import { setClientForTesting } from '../../main/ets/services/llm/LLMFactory';
import { LLMChatOptions, LLMClient, LLMMessage, LLMStreamListener } from '../../main/ets/services/llm/LLMClient';

class FakeLLMClient implements LLMClient {
  streamTokens: string[] = [];
  chatResponse: string = '';
  lastChatOptions: LLMChatOptions | undefined = undefined;
  lastStreamOptions: LLMChatOptions | undefined = undefined;

  async chat(_messages: LLMMessage[], options?: LLMChatOptions): Promise<string> {
    this.lastChatOptions = options;
    return this.chatResponse;
  }

  async streamChat(
    _messages: LLMMessage[],
    listener: LLMStreamListener,
    options?: LLMChatOptions
  ): Promise<void> {
    this.lastStreamOptions = options;

    for (let i = 0; i < this.streamTokens.length; i++) {
      const token: string = this.streamTokens[i];
      listener.onToken?.(token);
    }

    listener.onComplete?.(this.streamTokens.join(''));
  }
}

export default function aiServiceTest() {
  describe('AIService', () => {
    it('passes streamed summary tokens to onChunk in order', 0, async () => {
      const client = new FakeLLMClient();
      client.streamTokens = ['sum', 'mary', ' text'];
      const service: AIService = AIService.createForTest(client);
      const chunks: string[] = [];

      await service.summarizeText('source text', (chunk: string) => {
        chunks.push(chunk);
      });

      expect(chunks.length).assertEqual(3);
      expect(chunks[0]).assertEqual('sum');
      expect(chunks[1]).assertEqual('mary');
      expect(chunks[2]).assertEqual(' text');
    });

    it('uses long-form stream timeouts for summarizeText', 0, async () => {
      const client = new FakeLLMClient();
      const service: AIService = AIService.createForTest(client);

      await service.summarizeText('source text', (_chunk: string) => {});

      expect(client.lastStreamOptions?.readTimeout).assertEqual(120000);
      expect(client.lastStreamOptions?.connectTimeout).assertEqual(60000);
    });

    it('splits comma-separated tags from chat output', 0, async () => {
      const client = new FakeLLMClient();
      client.chatResponse = 'work, planning, review';
      const service: AIService = AIService.createForTest(client);

      const tags: string[] = await service.generateAutoTags('title', 'content', ['draft notes'], ['work']);

      expect(tags.length).assertEqual(3);
      expect(tags[0]).assertEqual('work');
      expect(tags[1]).assertEqual('planning');
      expect(tags[2]).assertEqual('review');
    });

    it('uses short-form chat timeouts for generateAutoTags', 0, async () => {
      const client = new FakeLLMClient();
      client.chatResponse = 'work, planning';
      const service: AIService = AIService.createForTest(client);

      await service.generateAutoTags('title', 'content', [], []);

      expect(client.lastChatOptions?.readTimeout).assertEqual(60000);
      expect(client.lastChatOptions?.connectTimeout).assertEqual(60000);
    });

    it('splits line-separated todos from chat output', 0, async () => {
      const client = new FakeLLMClient();
      client.chatResponse = 'draft summary\nsend email\nbook meeting';
      const service: AIService = AIService.createForTest(client);

      const todos: string[] = await service.generateTodos('project sync next week');

      expect(todos.length).assertEqual(3);
      expect(todos[0]).assertEqual('draft summary');
      expect(todos[1]).assertEqual('send email');
      expect(todos[2]).assertEqual('book meeting');
    });

    it('uses long-form chat timeouts for generateTodos', 0, async () => {
      const client = new FakeLLMClient();
      client.chatResponse = 'draft summary';
      const service: AIService = AIService.createForTest(client);

      await service.generateTodos('project sync next week');

      expect(client.lastChatOptions?.readTimeout).assertEqual(120000);
      expect(client.lastChatOptions?.connectTimeout).assertEqual(60000);
    });

    it('parses structured note title and body from transcript organization output', 0, async () => {
      const client = new FakeLLMClient();
      client.chatResponse = 'TITLE: Weekly Sync\nBODY:\nSummary paragraph\n\nKey Points\n- point a';
      const service: AIService = AIService.createForTest(client);

      const result = await service.generateStructuredNoteFromTranscript('Weekly Sync Recording', 'raw transcript');

      expect(result.title).assertEqual('Weekly Sync');
      expect(result.content).assertContain('Summary paragraph');
      expect(result.content).assertContain('Key Points');
      expect(client.lastChatOptions?.readTimeout).assertEqual(120000);
    });

    it('getInstance uses the factory-provided client through the singleton path', 0, async () => {
      const client = new FakeLLMClient();
      client.chatResponse = 'factory, singleton';

      AIService.resetForTest();
      setClientForTesting(client);

      const service: AIService = AIService.getInstance();
      const tags: string[] = await service.generateAutoTags('title', 'content', [], []);

      expect(tags.length).assertEqual(2);
      expect(tags[0]).assertEqual('factory');
      expect(tags[1]).assertEqual('singleton');

      AIService.resetForTest();
      setClientForTesting(null);
    });
  });
}
