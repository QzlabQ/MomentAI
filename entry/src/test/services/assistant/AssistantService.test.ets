import { describe, it, expect } from '@ohos/hypium';
import {
  assembleMessages,
  AssistantService,
  buildContextBlock,
  buildSystemPrompt,
  hitsToSources,
  trimHistory
} from '../../../main/ets/services/assistant/AssistantService';
import { RetrievalDoc, RetrievalHit } from '../../../main/ets/services/assistant/PersonalRetrieval';
import { LLMChatOptions, LLMClient, LLMMessage, LLMStreamListener } from '../../../main/ets/services/llm/LLMClient';
import { RetrievedSource } from '../../../main/ets/models/Conversation';

class FakeLLMClient implements LLMClient {
  streamTokens: string[] = [];
  lastMessages: LLMMessage[] = [];

  async chat(_messages: LLMMessage[], _options?: LLMChatOptions): Promise<string> {
    return '';
  }

  async streamChat(
    messages: LLMMessage[],
    listener: LLMStreamListener,
    _options?: LLMChatOptions
  ): Promise<void> {
    this.lastMessages = messages;
    for (let i = 0; i < this.streamTokens.length; i++) {
      listener.onToken?.(this.streamTokens[i]);
    }
    listener.onComplete?.(this.streamTokens.join(''));
  }
}

function sampleDocs(): RetrievalDoc[] {
  return [
    { kind: 'note', id: 'n1', title: '周会纪要', text: '会议决定下周发布新版本', updatedAt: 100 },
    { kind: 'todo', id: 't1', title: '买牛奶', text: '晚上去超市', updatedAt: 90 }
  ];
}

function hit(id: string, title: string, snippet: string): RetrievalHit {
  return { doc: { kind: 'note', id, title, text: '', updatedAt: 0 }, score: 1, snippet };
}

export default function assistantServiceTest() {
  describe('AssistantService', () => {
    it('assembles system prompt, context and history in order', 0, () => {
      const history: LLMMessage[] = [
        { role: 'user', content: 'hi' },
        { role: 'assistant', content: 'hello' }
      ];
      const messages: LLMMessage[] = assembleMessages('[1] (笔记) 周会: 决定发布', '当前笔记内容', history, '问题');

      expect(messages[0].role).assertEqual('system');
      expect(messages[0].content).assertEqual(buildSystemPrompt());
      expect(messages[1].role).assertEqual('system');
      expect(messages[1].content.includes('当前笔记内容')).assertTrue();
      expect(messages[1].content.includes('资料：')).assertTrue();
      expect(messages[2].role).assertEqual('user');
      expect(messages[2].content).assertEqual('hi');
      expect(messages[messages.length - 1].role).assertEqual('user');
      expect(messages[messages.length - 1].content).assertEqual('问题');
    });

    it('omits the context message when there is nothing to ground on', 0, () => {
      const messages: LLMMessage[] = assembleMessages('', '', [], '你好');
      expect(messages.length).assertEqual(2);
      expect(messages[0].role).assertEqual('system');
      expect(messages[1].role).assertEqual('user');
    });

    it('builds a numbered context block with kind labels', 0, () => {
      const block: string = buildContextBlock([hit('n1', '周会', '会议决定发布')]);
      expect(block.includes('[1]')).assertTrue();
      expect(block.includes('笔记')).assertTrue();
      expect(block.includes('周会')).assertTrue();
    });

    it('trims history to the most recent messages', 0, () => {
      const history: LLMMessage[] = [];
      for (let i = 0; i < 10; i++) {
        history.push({ role: 'user', content: `m${i}` });
      }
      const trimmed: LLMMessage[] = trimHistory(history, 4);
      expect(trimmed.length).assertEqual(4);
      expect(trimmed[0].content).assertEqual('m6');
      expect(trimmed[3].content).assertEqual('m9');
    });

    it('maps hits to sources', 0, () => {
      const sources: RetrievedSource[] = hitsToSources([hit('n1', '周会', 'snippet text')]);
      expect(sources.length).assertEqual(1);
      expect(sources[0].kind).assertEqual('note');
      expect(sources[0].id).assertEqual('n1');
      expect(sources[0].snippet).assertEqual('snippet text');
    });

    it('streams tokens and returns retrieved sources when personal data is enabled', 0, async () => {
      const client = new FakeLLMClient();
      client.streamTokens = ['决定', '发布'];
      const service: AssistantService = AssistantService.createForTest(client, async () => sampleDocs());
      const received: string[] = [];

      const sources: RetrievedSource[] = await service.ask({
        query: '会议决定了什么',
        history: [],
        includePersonalData: true,
        onToken: (token: string): void => {
          received.push(token);
        }
      });

      expect(received.length).assertEqual(2);
      expect(received.join('')).assertEqual('决定发布');
      expect(sources.length > 0).assertTrue();
      expect(sources[0].id).assertEqual('n1');
    });

    it('skips retrieval and returns no sources when personal data is disabled', 0, async () => {
      const client = new FakeLLMClient();
      client.streamTokens = ['ok'];
      let providerCalled: boolean = false;
      const service: AssistantService = AssistantService.createForTest(client, async () => {
        providerCalled = true;
        return sampleDocs();
      });

      const sources: RetrievedSource[] = await service.ask({
        query: '会议决定了什么',
        history: [],
        includePersonalData: false,
        onToken: (_token: string): void => {}
      });

      expect(providerCalled).assertFalse();
      expect(sources.length).assertEqual(0);
      // No grounding context should be attached to the request.
      expect(client.lastMessages.length).assertEqual(2);
    });
  });
}
