import { describe, it, expect } from '@ohos/hypium';
import {
  ConfirmTodosOutcome,
  OrganizeNoteLinker,
  OrganizeNoteWriter,
  OrganizeTodoWriter,
  RecordingOrganizeService
} from '../../../../main/ets/services/recording/organize/RecordingOrganizeService';
import { OrganizationResult } from '../../../../main/ets/models/RecordingOrganization';
import { Note, Todo } from '../../../../main/ets/models/Note';
import { LLMChatOptions, LLMClient, LLMMessage, LLMStreamListener } from '../../../../main/ets/services/llm/LLMClient';

const RESPONSE: string = [
  'TITLE: 会议纪要',
  'SUMMARY:',
  '讨论了发布计划。',
  'DECISIONS:',
  '- 下周发布',
  'TODOS:',
  '- 编写发布说明',
  '- 通知客服',
  'QUESTIONS:',
  '- 是否灰度'
].join('\n');

class FakeLLMClient implements LLMClient {
  response: string = RESPONSE;
  lastMessages: LLMMessage[] = [];

  async chat(messages: LLMMessage[], _options?: LLMChatOptions): Promise<string> {
    this.lastMessages = messages;
    return this.response;
  }

  async streamChat(_messages: LLMMessage[], listener: LLMStreamListener, _options?: LLMChatOptions): Promise<void> {
    listener.onComplete?.(this.response);
  }
}

class FakeNoteWriter implements OrganizeNoteWriter {
  saved: Note[] = [];
  async saveNote(note: Note): Promise<void> {
    this.saved.push(note);
  }
}

class FakeTodoWriter implements OrganizeTodoWriter {
  saved: Todo[] = [];
  async saveTodo(todo: Todo): Promise<void> {
    this.saved.push(todo);
  }
}

class FakeLinker implements OrganizeNoteLinker {
  links: string[] = [];
  async linkNote(recordingId: string, noteId: string): Promise<void> {
    this.links.push(`${recordingId}:${noteId}`);
  }
}

export default function recordingOrganizeServiceTest() {
  describe('RecordingOrganizeService', () => {
    it('organizes a transcript into a structured result with unconfirmed todos', 0, async () => {
      const client = new FakeLLMClient();
      const service: RecordingOrganizeService = RecordingOrganizeService.createForTest(
        client, new FakeNoteWriter(), new FakeTodoWriter()
      );

      const result: OrganizationResult = await service.organize({
        recordingId: 'r1',
        recordingTitle: '产品周会',
        transcriptText: '我们决定下周发布，需要写发布说明并通知客服。',
        templateId: 'meetingMinutes'
      });

      expect(result.title).assertEqual('会议纪要');
      expect(result.templateId).assertEqual('meetingMinutes');
      expect(result.decisions.length).assertEqual(1);
      expect(result.todoSuggestions.length).assertEqual(2);
      // Nothing is confirmed until the user acts.
      expect(result.todoSuggestions[0].confirmed).assertFalse();
      expect(result.savedNoteId).assertEqual('');
    });

    it('rejects an empty transcript', 0, async () => {
      const service: RecordingOrganizeService = RecordingOrganizeService.createForTest(
        new FakeLLMClient(), new FakeNoteWriter(), new FakeTodoWriter()
      );
      let threw: boolean = false;
      try {
        await service.organize({ recordingId: 'r1', recordingTitle: 't', transcriptText: '   ', templateId: 'ideaDigest' });
      } catch (_err) {
        threw = true;
      }
      expect(threw).assertTrue();
    });

    it('saves a note with a traceable source block and links it', 0, async () => {
      const noteWriter = new FakeNoteWriter();
      const linker = new FakeLinker();
      const service: RecordingOrganizeService = RecordingOrganizeService.createForTest(
        new FakeLLMClient(), noteWriter, new FakeTodoWriter(), linker
      );

      const result: OrganizationResult = await service.organize({
        recordingId: 'r42',
        recordingTitle: '通话',
        transcriptText: '通话内容',
        templateId: 'callHighlights'
      });
      const note: Note = await service.saveAsNote(result);

      expect(noteWriter.saved.length).assertEqual(1);
      expect(note.content.includes('<recording-source>')).assertTrue();
      expect(note.content.includes('r42')).assertTrue();
      expect(result.savedNoteId).assertEqual(note.id);
      expect(linker.links.length).assertEqual(1);
      expect(linker.links[0]).assertEqual(`r42:${note.id}`);
    });

    it('writes ONLY confirmed todos to the todo system', 0, async () => {
      const todoWriter = new FakeTodoWriter();
      const service: RecordingOrganizeService = RecordingOrganizeService.createForTest(
        new FakeLLMClient(), new FakeNoteWriter(), todoWriter
      );

      const result: OrganizationResult = await service.organize({
        recordingId: 'r1',
        recordingTitle: '周会',
        transcriptText: '内容',
        templateId: 'meetingMinutes'
      });
      const confirmedId: string = result.todoSuggestions[0].id;

      const outcome: ConfirmTodosOutcome = await service.confirmTodos(result, [confirmedId]);

      expect(outcome.written).assertEqual(1);
      expect(todoWriter.saved.length).assertEqual(1);
      expect(todoWriter.saved[0].title).assertEqual('编写发布说明');
      expect(todoWriter.saved[0].description.includes('周会')).assertTrue();
      expect(result.todoSuggestions[0].confirmed).assertTrue();
      expect(result.todoSuggestions[1].confirmed).assertFalse();
    });

    it('writes nothing when no todos are confirmed', 0, async () => {
      const todoWriter = new FakeTodoWriter();
      const service: RecordingOrganizeService = RecordingOrganizeService.createForTest(
        new FakeLLMClient(), new FakeNoteWriter(), todoWriter
      );
      const result: OrganizationResult = await service.organize({
        recordingId: 'r1', recordingTitle: 't', transcriptText: '内容', templateId: 'meetingMinutes'
      });

      const outcome: ConfirmTodosOutcome = await service.confirmTodos(result, []);
      expect(outcome.written).assertEqual(0);
      expect(todoWriter.saved.length).assertEqual(0);
    });
  });
}
