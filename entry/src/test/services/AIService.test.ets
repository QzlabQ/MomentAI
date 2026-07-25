import { describe, it, expect } from '@ohos/hypium';
import { AIService } from '../../main/ets/services/AIService';
import { LLMChatOptions, LLMClient, LLMMessage, LLMStreamListener } from '../../main/ets/services/llm/LLMClient';

class FakeLLMClient implements LLMClient {
  streamTokens: string[] = [];
  chatResponse: string = '';

  async chat(_messages: LLMMessage[], _options?: LLMChatOptions): Promise<string> {
    return this.chatResponse;
  }

  async streamChat(
    _messages: LLMMessage[],
    listener: LLMStreamListener,
    _options?: LLMChatOptions
  ): Promise<void> {
    for (let i = 0; i < this.streamTokens.length; i++) {
      const token: string = this.streamTokens[i];
      if (listener.onToken) {
        listener.onToken(token);
      }
    }

    if (listener.onComplete) {
      listener.onComplete(this.streamTokens.join(''));
    }
  }
}

export default function aiServiceTest() {
  describe('AIService', () => {
    it('passes streamed summary tokens to onChunk in order', 0, async () => {
      const client = new FakeLLMClient();
      client.streamTokens = ['总结', '分段', '输出'];
      const service: AIService = AIService.createForTest(client);
      const chunks: string[] = [];

      await service.summarizeText('原始文本', (chunk: string) => {
        chunks.push(chunk);
      });

      expect(chunks.length).assertEqual(3);
      expect(chunks[0]).assertEqual('总结');
      expect(chunks[1]).assertEqual('分段');
      expect(chunks[2]).assertEqual('输出');
    });

    it('splits comma-separated tags from chat output', 0, async () => {
      const client = new FakeLLMClient();
      client.chatResponse = '工作, 计划, 复盘';
      const service: AIService = AIService.createForTest(client);

      const tags: string[] = await service.generateAutoTags('标题', '内容', ['准备材料'], ['工作']);

      expect(tags.length).assertEqual(3);
      expect(tags[0]).assertEqual('工作');
      expect(tags[1]).assertEqual('计划');
      expect(tags[2]).assertEqual('复盘');
    });

    it('splits line-separated todos from chat output', 0, async () => {
      const client = new FakeLLMClient();
      client.chatResponse = '整理纪要\n发送邮件\n安排会议';
      const service: AIService = AIService.createForTest(client);

      const todos: string[] = await service.generateTodos('下周要推进项目同步');

      expect(todos.length).assertEqual(3);
      expect(todos[0]).assertEqual('整理纪要');
      expect(todos[1]).assertEqual('发送邮件');
      expect(todos[2]).assertEqual('安排会议');
    });
  });
}
