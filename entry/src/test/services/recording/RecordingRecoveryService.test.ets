import { describe, it, expect } from '@ohos/hypium'
import { Note } from '../../../main/ets/models/Note'
import { Recording, createRecording } from '../../../main/ets/models/Recording'
import {
  createInMemoryRecordingRepository,
  RecordingRepository
} from '../../../main/ets/services/recording/RecordingRepository'
import {
  RecordingRecoveryService,
  RecordingRecoverySummary
} from '../../../main/ets/services/recording/RecordingRecoveryService'

function createLinkedNote(recordingId: string, title: string, body: string): Note {
  const note = new Note(
    title,
    [
      '<recording-source>',
      `recordingId: ${recordingId}`,
      `recordingTitle: ${title}`,
      '</recording-source>',
      '',
      body
    ].join('\n')
  )
  return note
}

export default function recordingRecoveryServiceTest() {
  describe('RecordingRecoveryService', () => {
    it('backfills historical note links and normalizes failed recordings that already have transcript text', 0, async () => {
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const recording: Recording = createRecording('r-legacy', '会议录音', 'recordings/r-legacy.wav', 'transcriptionFailed')
      recording.transcriptText = '已经转写成功'
      recording.transcriptionStatus = 'failed'
      recording.lastError = 'legacy failure'
      recording.latestNoteId = 'n-latest'
      await repository.saveRecording(recording)

      const sourceNote: Note = createLinkedNote('r-legacy', '会议录音', '转写笔记')
      sourceNote.id = 'n-source'

      const service: RecordingRecoveryService = new RecordingRecoveryService(repository, async (): Promise<Note[]> => {
        return [sourceNote]
      })

      const summary: RecordingRecoverySummary = await service.recover()
      const linkedNoteIds: string[] = await repository.listLinkedNoteIds('r-legacy')
      const recovered: Recording | null = await repository.getRecording('r-legacy')

      expect(summary.linkedFromLatestNote).assertEqual(1)
      expect(summary.linkedFromSourceBlock).assertEqual(1)
      expect(summary.normalizedRecordings).assertEqual(1)
      expect(linkedNoteIds.length).assertEqual(2)
      expect(linkedNoteIds.includes('n-latest')).assertTrue()
      expect(linkedNoteIds.includes('n-source')).assertTrue()
      expect(recovered?.state).assertEqual('ready')
      expect(recovered?.transcriptionStatus).assertEqual('ready')
      expect(recovered?.lastError).assertEqual('')
    })

    it('leaves truly empty failed recordings unchanged', 0, async () => {
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const recording: Recording = createRecording('r-empty', '空录音', 'recordings/r-empty.wav', 'transcriptionFailed')
      recording.transcriptionStatus = 'failed'
      recording.lastError = '未检测到有效转写'
      await repository.saveRecording(recording)

      const service: RecordingRecoveryService = new RecordingRecoveryService(repository, async (): Promise<Note[]> => {
        return [new Note('普通笔记', '没有录音来源')]
      })

      const summary: RecordingRecoverySummary = await service.recover()
      const recovered: Recording | null = await repository.getRecording('r-empty')

      expect(summary.linkedFromLatestNote).assertEqual(0)
      expect(summary.linkedFromSourceBlock).assertEqual(0)
      expect(summary.normalizedRecordings).assertEqual(0)
      expect(recovered?.state).assertEqual('transcriptionFailed')
      expect(recovered?.transcriptionStatus).assertEqual('failed')
      expect(recovered?.lastError).assertEqual('未检测到有效转写')
    })
  })
}
