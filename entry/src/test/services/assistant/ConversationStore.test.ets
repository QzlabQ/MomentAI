import { describe, it, expect } from '@ohos/hypium';
import {
  deserializeConversations,
  serializeConversations,
  sortAndCapConversations
} from '../../../main/ets/services/assistant/ConversationStore';
import {
  ChatMessage,
  Conversation,
  createChatMessage,
  createConversation,
  RetrievedSource
} from '../../../main/ets/models/Conversation';

function sampleConversation(): Conversation {
  const conversation: Conversation = createConversation('c1', 1000);
  conversation.title = '会议纪要';
  conversation.updatedAt = 2000;
  const source: RetrievedSource = { kind: 'recording', id: 'r1', title: '周会', snippet: '会议决定发布' };
  const userMsg: ChatMessage = createChatMessage('m1', 'user', '上周会议决定了什么', 1000);
  const assistantMsg: ChatMessage = createChatMessage('m2', 'assistant', '决定发布新版本 [1]', 1500, [source]);
  conversation.messages = [userMsg, assistantMsg];
  return conversation;
}

export default function conversationStoreTest() {
  describe('ConversationStore', () => {
    it('round-trips a conversation through serialize/deserialize', 0, () => {
      const original: Conversation[] = [sampleConversation()];
      const restored: Conversation[] = deserializeConversations(serializeConversations(original));

      expect(restored.length).assertEqual(1);
      const conversation: Conversation = restored[0];
      expect(conversation.id).assertEqual('c1');
      expect(conversation.title).assertEqual('会议纪要');
      expect(conversation.messages.length).assertEqual(2);
      expect(conversation.messages[0].role).assertEqual('user');
      expect(conversation.messages[1].role).assertEqual('assistant');
      expect(conversation.messages[1].sources.length).assertEqual(1);
      expect(conversation.messages[1].sources[0].kind).assertEqual('recording');
      expect(conversation.messages[1].sources[0].id).assertEqual('r1');
    });

    it('returns an empty list for blank or malformed input', 0, () => {
      expect(deserializeConversations('').length).assertEqual(0);
      expect(deserializeConversations('not json').length).assertEqual(0);
      expect(deserializeConversations('{}').length).assertEqual(0);
    });

    it('drops entries without an id', 0, () => {
      const restored: Conversation[] = deserializeConversations('[{"title":"x"},{"id":"ok"}]');
      expect(restored.length).assertEqual(1);
      expect(restored[0].id).assertEqual('ok');
    });

    it('sorts conversations by most recently updated', 0, () => {
      const older: Conversation = createConversation('old', 1);
      older.updatedAt = 10;
      const newer: Conversation = createConversation('new', 2);
      newer.updatedAt = 99;
      const sorted: Conversation[] = sortAndCapConversations([older, newer]);
      expect(sorted[0].id).assertEqual('new');
      expect(sorted[1].id).assertEqual('old');
    });
  });
}
