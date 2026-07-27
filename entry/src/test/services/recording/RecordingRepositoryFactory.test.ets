import { describe, it, expect } from '@ohos/hypium'
import { buildMissingRecordingColumnSqls } from '../../../main/ets/services/recording/RecordingRepositoryFactory'

export default function recordingRepositoryFactoryTest() {
  describe('RecordingRepositoryFactory', () => {
    it('plans missing columns for historical recording schemas', 0, () => {
      const existingColumns: string[] = [
        'id',
        'title',
        'audioPath',
        'transcriptText',
        'durationMs',
        'state',
        'createdAt',
        'updatedAt'
      ]

      const sqls: string[] = buildMissingRecordingColumnSqls(existingColumns)

      expect(sqls.length).assertEqual(4)
      expect(sqls.includes(
        `ALTER TABLE recordings ADD COLUMN transcriptionSource TEXT NOT NULL DEFAULT 'cloudRealtime'`
      )).assertTrue()
      expect(sqls.includes(
        `ALTER TABLE recordings ADD COLUMN transcriptionStatus TEXT NOT NULL DEFAULT 'idle'`
      )).assertTrue()
      expect(sqls.includes(
        `ALTER TABLE recordings ADD COLUMN lastError TEXT NOT NULL DEFAULT ''`
      )).assertTrue()
      expect(sqls.includes(
        `ALTER TABLE recordings ADD COLUMN latestNoteId TEXT NOT NULL DEFAULT ''`
      )).assertTrue()
    })

    it('skips migrated columns that already exist regardless of case', 0, () => {
      const existingColumns: string[] = [
        'TranscriptionSource',
        'TRANSCRIPTIONSTATUS',
        'lastError',
        'latestnoteid'
      ]

      const sqls: string[] = buildMissingRecordingColumnSqls(existingColumns)

      expect(sqls.length).assertEqual(0)
    })
  })
}
