import { describe, it, expect } from '@ohos/hypium';
import {
  BatchCleanupOutcome,
  BatchRetryOutcome,
  MaintenanceCandidate,
  MaintenancePlan,
  planMaintenance,
  RecordingMaintenanceService
} from '../../../../main/ets/services/recording/organize/RecordingMaintenanceService';
import { RecordingRepository, createInMemoryRecordingRepository } from '../../../../main/ets/services/recording/RecordingRepository';
import { Recording, createRecording } from '../../../../main/ets/models/Recording';
import { RecordingLifecycleState, RecordingSessionSummary } from '../../../../main/ets/services/recording/RecordingTypes';

function recording(
  id: string,
  state: RecordingLifecycleState,
  audioPath: string,
  transcript: string
): Recording {
  const base: Recording = createRecording(id, `录音-${id}`, audioPath, state);
  base.transcriptText = transcript;
  return base;
}

function summary(id: string, state: RecordingLifecycleState, lastError: string): RecordingSessionSummary {
  return { recordingId: id, transcriptText: '', audioPath: 'a.wav', durationMs: 0, state, lastError };
}

export default function recordingMaintenanceServiceTest() {
  describe('RecordingMaintenanceService', () => {
    it('classifies recordings into retryable and cleanable', 0, () => {
      const plan: MaintenancePlan = planMaintenance([
        recording('a', 'pendingTranscription', 'a.wav', ''),
        recording('b', 'transcriptionFailed', 'b.wav', ''),
        recording('c', 'transcriptionFailed', '', ''),
        recording('d', 'ready', 'd.wav', '完整转写'),
        recording('e', 'organizationFailed', 'e.wav', '有转写')
      ]);

      expect(plan.retryable.length).assertEqual(2);
      expect(plan.cleanable.length).assertEqual(1);
      expect(plan.cleanable[0].recordingId).assertEqual('c');
      // organizationFailed with audio+transcript is neither retryable (transcription
      // already succeeded) nor cleanable (there is recoverable content).
      const ids: string[] = plan.retryable.map((c: MaintenanceCandidate) => c.recordingId);
      expect(ids.includes('a')).assertTrue();
      expect(ids.includes('b')).assertTrue();
    });

    it('retries all candidates and counts successes without aborting on failure', 0, async () => {
      const repo: RecordingRepository = createInMemoryRecordingRepository();
      const service: RecordingMaintenanceService = RecordingMaintenanceService.create(
        repo,
        async (id: string): Promise<RecordingSessionSummary> => {
          if (id === 'bad') {
            throw new Error('转写服务不可用');
          }
          if (id === 'stillfail') {
            return summary(id, 'transcriptionFailed', '仍然失败');
          }
          return summary(id, 'ready', '');
        }
      );

      const candidates: MaintenanceCandidate[] = [
        { recordingId: 'ok', title: 't', state: 'pendingTranscription', reason: 'pendingTranscription' },
        { recordingId: 'bad', title: 't', state: 'transcriptionFailed', reason: 'transcriptionFailed' },
        { recordingId: 'stillfail', title: 't', state: 'transcriptionFailed', reason: 'transcriptionFailed' }
      ];
      const outcome: BatchRetryOutcome = await service.retryAll(candidates);

      expect(outcome.attempted).assertEqual(3);
      expect(outcome.succeeded).assertEqual(1);
      expect(outcome.results.length).assertEqual(3);
      expect(outcome.results[0].ok).assertTrue();
      expect(outcome.results[1].ok).assertFalse();
      expect(outcome.results[1].message).assertEqual('转写服务不可用');
      expect(outcome.results[2].ok).assertFalse();
    });

    it('cleans up via the injected deleter', 0, async () => {
      const repo: RecordingRepository = createInMemoryRecordingRepository();
      const deleted: string[] = [];
      const service: RecordingMaintenanceService = RecordingMaintenanceService.create(
        repo,
        async (id: string): Promise<RecordingSessionSummary> => summary(id, 'ready', ''),
        async (id: string): Promise<void> => {
          deleted.push(id);
        }
      );

      const outcome: BatchCleanupOutcome = await service.cleanupAll([
        { recordingId: 'x', title: 't', state: 'transcriptionFailed', reason: 'transcriptionFailed' }
      ]);
      expect(outcome.deleted).assertEqual(1);
      expect(deleted[0]).assertEqual('x');
    });

    it('is a no-op cleanup when no deleter is injected', 0, async () => {
      const repo: RecordingRepository = createInMemoryRecordingRepository();
      const service: RecordingMaintenanceService = RecordingMaintenanceService.create(
        repo,
        async (id: string): Promise<RecordingSessionSummary> => summary(id, 'ready', '')
      );
      const outcome: BatchCleanupOutcome = await service.cleanupAll([
        { recordingId: 'x', title: 't', state: 'transcriptionFailed', reason: 'transcriptionFailed' }
      ]);
      expect(outcome.deleted).assertEqual(0);
    });

    it('plans from the repository contents', 0, async () => {
      const repo: RecordingRepository = createInMemoryRecordingRepository();
      await repo.saveRecording(recording('p', 'pendingTranscription', 'p.wav', ''));
      await repo.saveRecording(recording('r', 'ready', 'r.wav', '转写'));
      const service: RecordingMaintenanceService = RecordingMaintenanceService.create(
        repo,
        async (id: string): Promise<RecordingSessionSummary> => summary(id, 'ready', '')
      );
      const plan: MaintenancePlan = await service.plan();
      expect(plan.retryable.length).assertEqual(1);
      expect(plan.retryable[0].recordingId).assertEqual('p');
    });
  });
}
