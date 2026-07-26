import { describe, it, expect } from '@ohos/hypium';
import { Recording, createRecording } from '../../../../main/ets/models/Recording';
import {
  MaintenanceCandidate,
  MaintenancePlan
} from '../../../../main/ets/services/recording/organize/RecordingMaintenanceService';
import {
  buildRecordingLibrarySections,
  RecordingLibrarySections
} from '../../../../main/ets/services/recording/organize/RecordingLibrarySections';

interface RecordingHistoryCounts extends Record<string, number> {
  r2: number
}

function readyRecording(id: string, updatedAt: number): Recording {
  const recording: Recording = createRecording(id, `褰曢煶-${id}`, `${id}.wav`, 'ready');
  recording.transcriptText = 'ready transcript';
  recording.transcriptionStatus = 'ready';
  recording.updatedAt = updatedAt;
  return recording;
}

function emptyPlan(): MaintenancePlan {
  const plan: MaintenancePlan = {
    retryable: [],
    cleanable: []
  };
  return plan;
}

function retryCandidate(
  recordingId: string,
  state: 'pendingTranscription' | 'transcriptionFailed',
  reason: 'pendingTranscription' | 'transcriptionFailed'
): MaintenanceCandidate {
  const candidate: MaintenanceCandidate = {
    recordingId,
    title: `褰曢煶-${recordingId}`,
    state,
    reason
  };
  return candidate;
}

export default function recordingLibrarySectionsTest() {
  describe('RecordingLibrarySections', () => {
    it('places ready recordings without organization history into toOrganize', 0, () => {
      const sections: RecordingLibrarySections = buildRecordingLibrarySections(
        [readyRecording('r1', 200)],
        {},
        emptyPlan()
      );

      expect(sections.toOrganize.length).assertEqual(1);
      expect(sections.toOrganize[0].recording.id).assertEqual('r1');
    });

    it('places pending-transcription recordings into pending', 0, () => {
      const plan: MaintenancePlan = {
        retryable: [
          retryCandidate('r1', 'pendingTranscription', 'pendingTranscription')
        ],
        cleanable: []
      };
      const sections: RecordingLibrarySections = buildRecordingLibrarySections(
        [readyRecording('r1', 200)],
        {},
        plan
      );

      expect(sections.pending.length).assertEqual(1);
      expect(sections.pending[0].recording.id).assertEqual('r1');
    });

    it('places failed recordings into failed', 0, () => {
      const plan: MaintenancePlan = {
        retryable: [
          retryCandidate('r3', 'transcriptionFailed', 'transcriptionFailed')
        ],
        cleanable: []
      };
      const sections: RecordingLibrarySections = buildRecordingLibrarySections(
        [readyRecording('r3', 90)],
        {},
        plan
      );

      expect(sections.failed.length).assertEqual(1);
      expect(sections.failed[0].recording.id).assertEqual('r3');
    });

    it('places recordings with history into organized', 0, () => {
      const historyCounts: RecordingHistoryCounts = {
        r2: 2
      };
      const sections: RecordingLibrarySections = buildRecordingLibrarySections(
        [readyRecording('r2', 100)],
        historyCounts,
        emptyPlan()
      );

      expect(sections.organized.length).assertEqual(1);
      expect(sections.organized[0].historyCount).assertEqual(2);
    });
  });
}
