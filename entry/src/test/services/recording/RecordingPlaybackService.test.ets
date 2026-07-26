import { describe, expect, it } from '@ohos/hypium'
import {
  RecordingPlaybackBackend,
  RecordingPlaybackFileAccess,
  RecordingPlaybackFileHandle,
  RecordingPlaybackService
} from '../../../main/ets/services/recording/RecordingPlaybackService'

class FakeRecordingPlaybackBackend implements RecordingPlaybackBackend {
  private stateChangeListener: ((state: string) => void) | null = null
  private errorListener: ((message: string) => void) | null = null
  sourceFd: number = -1
  prepareCalls: number = 0
  playCalls: number = 0
  pauseCalls: number = 0
  releaseCalls: number = 0
  seekToStartCalls: number = 0
  state: string = 'idle'
  durationMs: number = 3210
  currentTimeMs: number = 0
  asyncSourceInitialization: boolean = false

  async setSourceFromFd(fd: number): Promise<void> {
    this.sourceFd = fd
    if (this.asyncSourceInitialization) {
      this.state = 'idle'
      await Promise.resolve()
    }
    this.state = 'initialized'
    this.stateChangeListener?.('initialized')
  }

  onStateChange(listener: (state: string) => void): void {
    this.stateChangeListener = listener
  }

  onError(listener: (message: string) => void): void {
    this.errorListener = listener
  }

  async prepare(): Promise<void> {
    this.prepareCalls += 1
    if (this.state !== 'initialized' && this.state !== 'stopped') {
      throw new Error('current state is not stopped or initialized, unsupport prepare operation')
    }
    this.state = 'prepared'
    this.stateChangeListener?.('prepared')
  }

  async play(): Promise<void> {
    this.playCalls += 1
    this.state = 'playing'
    this.stateChangeListener?.('playing')
  }

  async pause(): Promise<void> {
    this.pauseCalls += 1
    this.state = 'paused'
    this.stateChangeListener?.('paused')
  }

  async release(): Promise<void> {
    this.releaseCalls += 1
    this.state = 'released'
    this.stateChangeListener?.('released')
  }

  seekToStart(): void {
    this.seekToStartCalls += 1
    this.currentTimeMs = 0
  }

  getState(): string {
    return this.state
  }

  getCurrentTimeMs(): number {
    return this.currentTimeMs
  }

  getDurationMs(): number {
    return this.durationMs
  }

  emitCompleted(currentTimeMs: number = this.durationMs): void {
    this.currentTimeMs = currentTimeMs
    this.state = 'completed'
    this.stateChangeListener?.('completed')
  }

  emitError(message: string): void {
    this.state = 'error'
    this.errorListener?.(message)
  }
}

class FakeRecordingPlaybackFileAccess implements RecordingPlaybackFileAccess {
  openedPath: string = ''
  closeCalls: number = 0
  readonly handle: RecordingPlaybackFileHandle = { fd: 42 }

  openRead(path: string): RecordingPlaybackFileHandle {
    this.openedPath = path
    return this.handle
  }

  close(_handle: RecordingPlaybackFileHandle): void {
    this.closeCalls += 1
  }
}

export default function recordingPlaybackServiceTest() {
  describe('RecordingPlaybackService', () => {
    it('prepares fd-backed audio playback and exposes a ready snapshot', 0, async () => {
      const backend = new FakeRecordingPlaybackBackend()
      const fileAccess = new FakeRecordingPlaybackFileAccess()
      const service = RecordingPlaybackService.createForTest(() => backend, fileAccess)

      await service.prepare('recordings/r1.wav')

      const snapshot = service.getSnapshot()

      expect(fileAccess.openedPath).assertEqual('recordings/r1.wav')
      expect(backend.sourceFd).assertEqual(42)
      expect(snapshot.audioPath).assertEqual('recordings/r1.wav')
      expect(snapshot.durationMs).assertEqual(3210)
      expect(snapshot.state).assertEqual('ready')
    })

    it('restarts completed playback from the beginning before playing again', 0, async () => {
      const backend = new FakeRecordingPlaybackBackend()
      const fileAccess = new FakeRecordingPlaybackFileAccess()
      const service = RecordingPlaybackService.createForTest(() => backend, fileAccess)

      await service.prepare('recordings/r2.wav')
      backend.emitCompleted()

      await service.restart()

      expect(backend.seekToStartCalls).assertEqual(1)
      expect(backend.playCalls).assertEqual(1)
      expect(service.getSnapshot().state).assertEqual('playing')
    })

    it('releases the player and closes the opened file handle', 0, async () => {
      const backend = new FakeRecordingPlaybackBackend()
      const fileAccess = new FakeRecordingPlaybackFileAccess()
      const service = RecordingPlaybackService.createForTest(() => backend, fileAccess)

      await service.prepare('recordings/r3.wav')
      await service.release()

      expect(backend.releaseCalls).assertEqual(1)
      expect(fileAccess.closeCalls).assertEqual(1)
      expect(service.getSnapshot().state).assertEqual('idle')
    })

    it('waits for fd-backed audio to finish entering initialized state before preparing playback', 0, async () => {
      const backend = new FakeRecordingPlaybackBackend()
      backend.asyncSourceInitialization = true
      const fileAccess = new FakeRecordingPlaybackFileAccess()
      const service = RecordingPlaybackService.createForTest(() => backend, fileAccess)

      await service.prepare('recordings/r4.wav')

      expect(backend.prepareCalls).assertEqual(1)
      expect(service.getSnapshot().state).assertEqual('ready')
    })
  })
}
