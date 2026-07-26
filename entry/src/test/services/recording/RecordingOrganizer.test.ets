import { describe, it, expect } from '@ohos/hypium'
import { Note } from '../../../main/ets/models/Note'
import { AIService } from '../../../main/ets/services/AIService'
import { LLMChatOptions, LLMClient, LLMMessage, LLMStreamListener } from '../../../main/ets/services/llm/LLMClient'
import { createInMemoryRecordingRepository, RecordingRepository } from '../../../main/ets/services/recording/RecordingRepository'
import {
  parseRecordingSourceBlock,
  RecordingSourceLink,
  RecordingOrganizer,
  RecordingOrganizerNoteStore,
  stripRecordingSourceBlock
} from '../../../main/ets/services/recording/RecordingOrganizer'

class FakeRecordingOrganizerClient implements LLMClient {
  chatResponse: string = ''

  async chat(_messages: LLMMessage[], _options?: LLMChatOptions): Promise<string> {
    return this.chatResponse
  }

  async streamChat(
    _messages: LLMMessage[],
    _listener: LLMStreamListener,
    _options?: LLMChatOptions
  ): Promise<void> {}
}

class MemoryNoteStore implements RecordingOrganizerNoteStore {
  savedNotes: Note[] = []

  async saveNote(note: Note): Promise<void> {
    this.savedNotes.push(note)
  }
}

export default function recordingOrganizerTest() {
  describe('RecordingOrganizer', () => {
    it('creates a raw transcript note without rewriting the transcript and persists the link', 0, async () => {
      const client = new FakeRecordingOrganizerClient()
      const aiService: AIService = AIService.createForTest(client)
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const noteStore = new MemoryNoteStore()
      const organizer = RecordingOrganizer.createForTest(aiService, repository, noteStore)

      const note: Note = await organizer.createTranscriptNoteFromRecording({
        recordingId: 'r-raw',
        title: 'weekly sync',
        transcriptText: 'raw transcript body'
      })

      const linkedNoteIds: string[] = await repository.listLinkedNoteIds('r-raw')
      const sourceLink: RecordingSourceLink | null = parseRecordingSourceBlock(note.content)

      expect(noteStore.savedNotes.length).assertEqual(1)
      expect(note.title).assertEqual('weekly sync')
      expect(stripRecordingSourceBlock(note.content)).assertEqual('raw transcript body')
      expect(sourceLink?.recordingId).assertEqual('r-raw')
      expect(sourceLink?.recordingTitle).assertEqual('weekly sync')
      expect(linkedNoteIds[0]).assertEqual(note.id)
    })

    it('creates a note with a visible source-recording block and persists the link', 0, async () => {
      const client = new FakeRecordingOrganizerClient()
      client.chatResponse = 'TITLE: Meeting recap\nBODY:\nSummary\n\nKey Points\n- confirm scope'
      const aiService: AIService = AIService.createForTest(client)
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const noteStore = new MemoryNoteStore()
      const organizer = RecordingOrganizer.createForTest(aiService, repository, noteStore)

      const note: Note = await organizer.createNoteFromRecording({
        recordingId: 'r1',
        title: 'weekly sync',
        transcriptText: 'we confirm scope and next steps'
      })

      const linkedNoteIds: string[] = await repository.listLinkedNoteIds('r1')
      const sourceLink: RecordingSourceLink | null = parseRecordingSourceBlock(note.content)

      expect(noteStore.savedNotes.length).assertEqual(1)
      expect(note.title).assertEqual('Meeting recap')
      expect(note.content).assertContain('<recording-source>')
      expect(sourceLink?.recordingId).assertEqual('r1')
      expect(sourceLink?.recordingTitle).assertEqual('weekly sync')
      expect(linkedNoteIds[0]).assertEqual(note.id)
    })

    it('strips the source-recording block without losing the note body', 0, () => {
      const content = [
        '<recording-source>',
        'recordingId: r1',
        'recordingTitle: weekly sync',
        '</recording-source>',
        '',
        'Summary line',
        '',
        'Action item'
      ].join('\n')

      const sourceLink: RecordingSourceLink | null = parseRecordingSourceBlock(content)
      const stripped: string = stripRecordingSourceBlock(content)

      expect(sourceLink?.recordingId).assertEqual('r1')
      expect(sourceLink?.recordingTitle).assertEqual('weekly sync')
      expect(stripped).assertEqual('Summary line\n\nAction item')
    })
  })
}
