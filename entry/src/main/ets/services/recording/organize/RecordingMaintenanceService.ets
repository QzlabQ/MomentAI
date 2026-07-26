// M3 batch retry & cleanup for recordings stuck in pending / failed states.
//
// ISOLATION: the single-recording retry mechanism already exists in the M2-owned
// RecordingRetryTranscriptionService. We do NOT reimplement it — we classify the
// repository's recordings (pure, testable) and DELEGATE each retry to an injected
// retry function. Cleanup is likewise planned purely, then applied through an
// injected deleter, so batch policy lives here without touching M2 files.

import { Recording } from '../../../models/Recording'
import { RecordingRepository } from '../RecordingRepository'
import { RecordingLifecycleState, RecordingSessionSummary } from '../RecordingTypes'

/** A recording needing attention, plus why. */
export interface MaintenanceCandidate {
  recordingId: string
  title: string
  state: RecordingLifecycleState
  reason: 'pendingTranscription' | 'transcriptionFailed' | 'organizationFailed'
}

export interface MaintenancePlan {
  /** Retryable via re-transcription (pending or transcription-failed). */
  retryable: MaintenanceCandidate[]
  /** Failed and empty — candidates for cleanup. */
  cleanable: MaintenanceCandidate[]
}

export interface BatchRetryItemResult {
  recordingId: string
  ok: boolean
  message: string
}

export interface BatchRetryOutcome {
  attempted: number
  succeeded: number
  results: BatchRetryItemResult[]
}

export interface BatchCleanupOutcome {
  deleted: number
  recordingIds: string[]
}

/** Injected single-recording retry — normally RecordingRetryTranscriptionService.retry. */
export type RetryOne = (recordingId: string) => Promise<RecordingSessionSummary>

/** Injected deleter. The RDB repository interface (M2-owned) has no delete yet,
 *  so cleanup is opt-in via this hook rather than assumed. */
export type DeleteOne = (recordingId: string) => Promise<void>

function reasonForState(
  state: RecordingLifecycleState
): 'pendingTranscription' | 'transcriptionFailed' | 'organizationFailed' | null {
  if (state === 'pendingTranscription') {
    return 'pendingTranscription'
  }
  if (state === 'transcriptionFailed') {
    return 'transcriptionFailed'
  }
  if (state === 'organizationFailed') {
    return 'organizationFailed'
  }
  return null
}

/**
 * Classify recordings into a maintenance plan. Pure and testable.
 * - Retryable: pending or transcription-failed recordings that still have audio.
 * - Cleanable: failed recordings with neither usable audio nor transcript, i.e.
 *   nothing can be recovered from them.
 */
export function planMaintenance(recordings: Recording[]): MaintenancePlan {
  const retryable: MaintenanceCandidate[] = []
  const cleanable: MaintenanceCandidate[] = []

  for (const recording of recordings) {
    const reason: 'pendingTranscription' | 'transcriptionFailed' | 'organizationFailed' | null =
      reasonForState(recording.state)
    if (reason === null) {
      continue
    }

    const candidate: MaintenanceCandidate = {
      recordingId: recording.id,
      title: recording.title,
      state: recording.state,
      reason
    }

    const hasAudio: boolean = recording.audioPath.trim().length > 0
    const hasTranscript: boolean = recording.transcriptText.trim().length > 0

    if ((reason === 'pendingTranscription' || reason === 'transcriptionFailed') && hasAudio) {
      retryable.push(candidate)
    } else if (reason === 'transcriptionFailed' && !hasAudio && !hasTranscript) {
      cleanable.push(candidate)
    }
  }

  return { retryable, cleanable }
}

export class RecordingMaintenanceService {
  private readonly repository: RecordingRepository
  private readonly retryOne: RetryOne
  private readonly deleteOne: DeleteOne | null

  private constructor(repository: RecordingRepository, retryOne: RetryOne, deleteOne: DeleteOne | null) {
    this.repository = repository
    this.retryOne = retryOne
    this.deleteOne = deleteOne
  }

  static create(
    repository: RecordingRepository,
    retryOne: RetryOne,
    deleteOne: DeleteOne | null = null
  ): RecordingMaintenanceService {
    return new RecordingMaintenanceService(repository, retryOne, deleteOne)
  }

  async plan(): Promise<MaintenancePlan> {
    const recordings: Recording[] = await this.repository.listRecordings()
    return planMaintenance(recordings)
  }

  /**
   * Retry every retryable recording sequentially. Retries run one at a time on
   * purpose: each drives the shared ASR backend, so parallel runs would contend
   * for it. One failure never aborts the batch.
   */
  async retryAll(candidates: MaintenanceCandidate[]): Promise<BatchRetryOutcome> {
    const results: BatchRetryItemResult[] = []
    let succeeded: number = 0

    for (const candidate of candidates) {
      try {
        const summary: RecordingSessionSummary = await this.retryOne(candidate.recordingId)
        const ok: boolean = summary.state === 'ready'
        if (ok) {
          succeeded += 1
        }
        results.push({
          recordingId: candidate.recordingId,
          ok,
          message: ok ? '重新转写成功' : (summary.lastError.length > 0 ? summary.lastError : '重新转写未成功')
        })
      } catch (err) {
        results.push({
          recordingId: candidate.recordingId,
          ok: false,
          message: (err as Error).message.length > 0 ? (err as Error).message : '重新转写失败'
        })
      }
    }

    return { attempted: candidates.length, succeeded, results }
  }

  /** Delete cleanable recordings via the injected deleter. No-op (0 deleted) if
   *  no deleter was provided, so this never fails silently on a read-only repo. */
  async cleanupAll(candidates: MaintenanceCandidate[]): Promise<BatchCleanupOutcome> {
    if (!this.deleteOne) {
      return { deleted: 0, recordingIds: [] }
    }

    const deletedIds: string[] = []
    for (const candidate of candidates) {
      try {
        await this.deleteOne(candidate.recordingId)
        deletedIds.push(candidate.recordingId)
      } catch (err) {
        console.error(`RecordingMaintenanceService: cleanup failed for ${candidate.recordingId}. ${(err as Error).message}`)
      }
    }
    return { deleted: deletedIds.length, recordingIds: deletedIds }
  }
}
