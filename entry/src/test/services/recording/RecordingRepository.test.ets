import { describe, it, expect } from '@ohos/hypium'
import { Recording, createRecording } from '../../../main/ets/models/Recording'
import {
  createInMemoryRecordingRepository,
  RecordingRepository
} from '../../../main/ets/services/recording/RecordingRepository'

export default function recordingRepositoryTest() {
  describe('RecordingRepository', () => {
    it('persists recordings, transcript text, and note links independently', 0, async () => {
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const recording: Recording = createRecording('r1', 'sync recap', 'recordings/r1.wav', 'ready')
      recording.transcriptText = 'discuss M2'
      recording.durationMs = 1200
      recording.createdAt = 1
      recording.updatedAt = 2

      await repository.saveRecording(recording)
      await repository.linkNote('r1', 'n1')

      const savedRecording = await repository.getRecording('r1')
      const linkedNotes = await repository.listLinkedNoteIds('r1')
      const reverseLinks = await repository.listRecordingIdsForNote('n1')

      expect(savedRecording?.transcriptText).assertEqual('discuss M2')
      expect(linkedNotes.length).assertEqual(1)
      expect(linkedNotes[0]).assertEqual('n1')
      expect(reverseLinks[0]).assertEqual('r1')
    })

    it('persists transcription source and transcription status with each recording', 0, async () => {
      const repository: RecordingRepository = createInMemoryRecordingRepository()
      const recording: Recording = createRecording('r-cloud-1', 'meeting note', 'recordings/r-cloud-1.wav', 'ready')
      recording.transcriptText = 'confirm M2 direction'
      recording.transcriptionSource = 'cloudRealtime'
      recording.transcriptionStatus = 'ready'
      recording.createdAt = 1
      recording.updatedAt = 2

      await repository.saveRecording(recording)

      const loaded = await repository.getRecording('r-cloud-1')

      expect(loaded?.transcriptionSource).assertEqual('cloudRealtime')
      expect(loaded?.transcriptionStatus).assertEqual('ready')
    })
  })
}
