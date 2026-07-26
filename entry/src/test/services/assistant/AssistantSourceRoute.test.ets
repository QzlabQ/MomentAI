import { describe, it, expect } from '@ohos/hypium';
import { RetrievedSource, SourceKind } from '../../../main/ets/models/Conversation';
import {
  AssistantSourceRouteTarget,
  resolveAssistantSourceRoute
} from '../../../main/ets/services/assistant/AssistantSourceRoute';

function source(kind: SourceKind, id: string): RetrievedSource {
  return {
    kind,
    id,
    title: 'Source title',
    snippet: 'Source snippet'
  };
}

export default function assistantSourceRouteTest() {
  describe('AssistantSourceRoute', () => {
    it('routes note sources to NoteEdit with noteId', 0, () => {
      const target: AssistantSourceRouteTarget = resolveAssistantSourceRoute(source('note', 'note-1'));

      expect(target.url).assertEqual('pages/NoteEdit');
      expect(Object.keys(target.params).length).assertEqual(1);
      expect(target.params['noteId'] as string).assertEqual('note-1');
    });

    it('routes todo sources to TodoEdit with todoId', 0, () => {
      const target: AssistantSourceRouteTarget = resolveAssistantSourceRoute(source('todo', 'todo-1'));

      expect(target.url).assertEqual('pages/TodoEdit');
      expect(Object.keys(target.params).length).assertEqual(1);
      expect(target.params['todoId'] as string).assertEqual('todo-1');
    });

    it('routes recording sources to RecordingDetailPage with recordingId', 0, () => {
      const target: AssistantSourceRouteTarget = resolveAssistantSourceRoute(source('recording', 'recording-1'));

      expect(target.url).assertEqual('pages/RecordingDetailPage');
      expect(Object.keys(target.params).length).assertEqual(1);
      expect(target.params['recordingId'] as string).assertEqual('recording-1');
    });
  });
}
