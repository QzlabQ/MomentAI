import { Recording } from '../../../models/Recording';
import { MaintenanceCandidate, MaintenancePlan } from './RecordingMaintenanceService';

export type RecordingLibraryRetryReason =
  | ''
  | 'pendingTranscription'
  | 'transcriptionFailed'
  | 'organizationFailed';

type ActiveRetryReason =
  | 'pendingTranscription'
  | 'transcriptionFailed'
  | 'organizationFailed';

export interface RecordingLibraryItem {
  recording: Recording
  historyCount: number
  retryReason: RecordingLibraryRetryReason
}

export interface RecordingLibrarySections {
  toOrganize: RecordingLibraryItem[]
  pending: RecordingLibraryItem[]
  failed: RecordingLibraryItem[]
  organized: RecordingLibraryItem[]
}

type RetryReasonMap = Record<string, ActiveRetryReason>;

function buildRetryMap(plan: MaintenancePlan): RetryReasonMap {
  const map: RetryReasonMap = {};
  for (const candidate of plan.retryable) {
    map[candidate.recordingId] = candidate.reason;
  }
  return map;
}

function createLibraryItem(
  recording: Recording,
  historyCount: number,
  retryMap: RetryReasonMap
): RecordingLibraryItem {
  const item: RecordingLibraryItem = {
    recording,
    historyCount,
    retryReason: retryMap[recording.id] ?? ''
  };
  return item;
}

function isFailedReason(reason: RecordingLibraryRetryReason): boolean {
  return reason === 'transcriptionFailed' || reason === 'organizationFailed';
}

export function buildRecordingLibrarySections(
  recordings: Recording[],
  historyCounts: Record<string, number>,
  plan: MaintenancePlan
): RecordingLibrarySections {
  const retryMap: RetryReasonMap = buildRetryMap(plan);
  const toOrganize: RecordingLibraryItem[] = [];
  const pending: RecordingLibraryItem[] = [];
  const failed: RecordingLibraryItem[] = [];
  const organized: RecordingLibraryItem[] = [];

  for (const recording of recordings) {
    const historyCount: number = historyCounts[recording.id] ?? 0;
    const item: RecordingLibraryItem = createLibraryItem(recording, historyCount, retryMap);

    if (item.retryReason === 'pendingTranscription') {
      pending.push(item);
      continue;
    }

    if (isFailedReason(item.retryReason)) {
      failed.push(item);
      continue;
    }

    if (recording.transcriptionStatus !== 'ready') {
      continue;
    }

    if (recording.transcriptText.trim().length === 0) {
      continue;
    }

    if (historyCount > 0) {
      organized.push(item);
    } else {
      toOrganize.push(item);
    }
  }

  const sections: RecordingLibrarySections = {
    toOrganize,
    pending,
    failed,
    organized
  };
  return sections;
}
