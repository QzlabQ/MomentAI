import { fileIo as fs } from '@kit.CoreFileKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { media } from '@kit.MediaKit'

const PLAYBACK_PROGRESS_INTERVAL_MS: number = 250
const PLAYBACK_STATE_POLL_INTERVAL_MS: number = 20
const PLAYBACK_SOURCE_READY_TIMEOUT_MS: number = 1500

export type RecordingPlaybackState =
  | 'idle'
  | 'preparing'
  | 'ready'
  | 'playing'
  | 'paused'
  | 'completed'
  | 'error'

export interface RecordingPlaybackSnapshot {
  audioPath: string
  state: RecordingPlaybackState
  durationMs: number
  currentTimeMs: number
  errorMessage: string
}

export interface RecordingPlaybackCallbacks {
  onChange?: (snapshot: RecordingPlaybackSnapshot) => void
  onError?: (message: string) => void
}

export interface RecordingPlaybackFileHandle {
  fd: number
}

export interface RecordingPlaybackFileAccess {
  openRead(path: string): RecordingPlaybackFileHandle
  close(handle: RecordingPlaybackFileHandle): void
}

export interface RecordingPlaybackBackend {
  setSourceFromFd(fd: number): Promise<void>
  onStateChange(listener: (state: string) => void): void
  onError(listener: (message: string) => void): void
  prepare(): Promise<void>
  play(): Promise<void>
  pause(): Promise<void>
  release(): Promise<void>
  seekToStart(): void
  getState(): string
  getCurrentTimeMs(): number
  getDurationMs(): number
}

type RecordingPlaybackBackendFactory = () => RecordingPlaybackBackend | Promise<RecordingPlaybackBackend>

function normalizePlaybackError(error: Object | undefined, fallback: string): string {
  if (error instanceof Error && error.message.length > 0) {
    return error.message
  }
  return fallback
}

function delay(ms: number): Promise<void> {
  return new Promise((resolve: () => void) => {
    setTimeout(() => resolve(), ms)
  })
}

class DefaultRecordingPlaybackFileAccess implements RecordingPlaybackFileAccess {
  private readonly files: Map<number, fs.File> = new Map<number, fs.File>()

  openRead(path: string): RecordingPlaybackFileHandle {
    const file: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY)
    this.files.set(file.fd, file)
    return {
      fd: file.fd
    }
  }

  close(handle: RecordingPlaybackFileHandle): void {
    const file: fs.File | undefined = this.files.get(handle.fd)
    if (!file) {
      return
    }

    fs.closeSync(file)
    this.files.delete(handle.fd)
  }
}

class DefaultRecordingPlaybackBackend implements RecordingPlaybackBackend {
  private stateChangeListener: (state: string) => void = (_state: string) => {}
  private errorListener: (message: string) => void = (_message: string) => {}
  private readonly player: media.AVPlayer

  private constructor(player: media.AVPlayer) {
    this.player = player
    this.player.on('stateChange', (state: string, _reason: media.StateChangeReason) => {
      this.stateChangeListener(state)
    })
    this.player.on('error', (error: BusinessError) => {
      this.errorListener(error.message.length > 0 ? error.message : 'Audio playback failed')
    })
  }

  static async create(): Promise<RecordingPlaybackBackend> {
    const player: media.AVPlayer = await media.createAVPlayer()
    return new DefaultRecordingPlaybackBackend(player)
  }

  async setSourceFromFd(fd: number): Promise<void> {
    this.player.url = `fd://${fd}`
    await this.waitForPlayerState(['initialized', 'stopped'])
  }

  onStateChange(listener: (state: string) => void): void {
    this.stateChangeListener = listener
  }

  onError(listener: (message: string) => void): void {
    this.errorListener = listener
  }

  async prepare(): Promise<void> {
    await this.player.prepare()
  }

  async play(): Promise<void> {
    await this.player.play()
  }

  async pause(): Promise<void> {
    await this.player.pause()
  }

  async release(): Promise<void> {
    await this.player.release()
  }

  seekToStart(): void {
    this.player.seek(0, media.SeekMode.SEEK_PREV_SYNC)
  }

  getState(): string {
    return this.player.state
  }

  getCurrentTimeMs(): number {
    const currentTime: number = this.player.currentTime
    return currentTime >= 0 ? currentTime : 0
  }

  getDurationMs(): number {
    const duration: number = this.player.duration
    return duration >= 0 ? duration : 0
  }

  private async waitForPlayerState(states: string[]): Promise<void> {
    if (states.includes(this.player.state)) {
      return
    }

    const deadline: number = Date.now() + PLAYBACK_SOURCE_READY_TIMEOUT_MS
    while (Date.now() <= deadline) {
      const currentState: string = this.player.state
      if (states.includes(currentState)) {
        return
      }
      if (currentState === 'error' || currentState === 'released') {
        throw new Error(`Audio player entered ${currentState} before playback could be prepared`)
      }
      await delay(PLAYBACK_STATE_POLL_INTERVAL_MS)
    }

    throw new Error('Timed out while waiting for the audio player to finish source initialization')
  }
}

export class RecordingPlaybackService {
  private readonly backendFactory: RecordingPlaybackBackendFactory
  private readonly fileAccess: RecordingPlaybackFileAccess
  private backend: RecordingPlaybackBackend | null = null
  private fileHandle: RecordingPlaybackFileHandle | null = null
  private callbacks: RecordingPlaybackCallbacks = {}
  private progressTimer: number = -1
  private snapshot: RecordingPlaybackSnapshot = {
    audioPath: '',
    state: 'idle',
    durationMs: 0,
    currentTimeMs: 0,
    errorMessage: ''
  }

  private constructor(
    backendFactory: RecordingPlaybackBackendFactory,
    fileAccess: RecordingPlaybackFileAccess
  ) {
    this.backendFactory = backendFactory
    this.fileAccess = fileAccess
  }

  static create(): RecordingPlaybackService {
    return new RecordingPlaybackService(
      () => DefaultRecordingPlaybackBackend.create(),
      new DefaultRecordingPlaybackFileAccess()
    )
  }

  static createForTest(
    backendFactory: RecordingPlaybackBackendFactory,
    fileAccess: RecordingPlaybackFileAccess
  ): RecordingPlaybackService {
    return new RecordingPlaybackService(backendFactory, fileAccess)
  }

  getSnapshot(): RecordingPlaybackSnapshot {
    return this.createSnapshot(
      this.snapshot.audioPath,
      this.snapshot.state,
      this.snapshot.durationMs,
      this.snapshot.currentTimeMs,
      this.snapshot.errorMessage
    )
  }

  async prepare(audioPath: string, callbacks: RecordingPlaybackCallbacks = {}): Promise<void> {
    if (audioPath.trim().length === 0) {
      await this.release()
      return
    }

    if (this.snapshot.audioPath === audioPath && this.backend !== null) {
      this.callbacks = callbacks
      this.syncSnapshotFromBackend(this.snapshot.state)
      return
    }

    await this.release()
    this.callbacks = callbacks
    this.publishSnapshot({
      audioPath,
      state: 'preparing',
      durationMs: 0,
      currentTimeMs: 0,
      errorMessage: ''
    })

    let backend: RecordingPlaybackBackend | null = null
    let fileHandle: RecordingPlaybackFileHandle | null = null

    try {
      fileHandle = this.fileAccess.openRead(audioPath)
      backend = await this.backendFactory()
      this.attachBackend(backend)
      await backend.setSourceFromFd(fileHandle.fd)

      this.backend = backend
      this.fileHandle = fileHandle

      await backend.prepare()
      this.syncSnapshotFromBackend('ready')
    } catch (error) {
      if (backend !== null) {
        try {
          await backend.release()
        } catch (_releaseError) {}
      }
      if (fileHandle !== null) {
        this.fileAccess.close(fileHandle)
      }
      this.backend = null
      this.fileHandle = null
      const errorMessage: string = normalizePlaybackError(error as Object, 'Failed to prepare audio playback')
      this.handleError(errorMessage)
      throw new Error(errorMessage)
    }
  }

  async play(): Promise<void> {
    if (this.backend === null) {
      return
    }

    if (this.snapshot.state === 'completed') {
      this.backend.seekToStart()
      this.syncSnapshotFromBackend('ready')
    }
    await this.backend.play()
  }

  async pause(): Promise<void> {
    if (this.backend === null || this.snapshot.state !== 'playing') {
      return
    }

    await this.backend.pause()
  }

  async restart(): Promise<void> {
    if (this.backend === null) {
      return
    }

    this.backend.seekToStart()
    this.syncSnapshotFromBackend('ready')
    await this.backend.play()
  }

  async release(): Promise<void> {
    this.stopProgressTimer()

    if (this.backend !== null) {
      try {
        await this.backend.release()
      } catch (_error) {}
      this.backend = null
    }

    if (this.fileHandle !== null) {
      this.fileAccess.close(this.fileHandle)
      this.fileHandle = null
    }

    this.publishSnapshot({
      audioPath: '',
      state: 'idle',
      durationMs: 0,
      currentTimeMs: 0,
      errorMessage: ''
    })
  }

  private attachBackend(backend: RecordingPlaybackBackend): void {
    backend.onStateChange((state: string) => {
      const mappedState: RecordingPlaybackState = this.mapBackendState(state)
      if (mappedState === 'playing') {
        this.startProgressTimer()
      } else {
        this.stopProgressTimer()
      }
      this.syncSnapshotFromBackend(mappedState)
    })

    backend.onError((message: string) => {
      this.handleError(message)
    })
  }

  private mapBackendState(state: string): RecordingPlaybackState {
    switch (state) {
      case 'prepared':
      case 'stopped':
        return 'ready'
      case 'playing':
        return 'playing'
      case 'paused':
        return 'paused'
      case 'completed':
        return 'completed'
      case 'error':
        return 'error'
      case 'released':
        return 'idle'
      case 'initialized':
      case 'idle':
      default:
        return this.snapshot.audioPath.length > 0 ? 'preparing' : 'idle'
    }
  }

  private syncSnapshotFromBackend(state: RecordingPlaybackState): void {
    if (this.backend === null) {
      return
    }

    const durationMs: number = this.backend.getDurationMs()
    const currentTimeMs: number = this.backend.getCurrentTimeMs()

    this.publishSnapshot({
      audioPath: this.snapshot.audioPath,
      state,
      durationMs: durationMs > 0 ? durationMs : this.snapshot.durationMs,
      currentTimeMs: currentTimeMs >= 0 ? currentTimeMs : this.snapshot.currentTimeMs,
      errorMessage: state === 'error' ? this.snapshot.errorMessage : ''
    })
  }

  private handleError(message: string): void {
    this.stopProgressTimer()
    this.publishSnapshot({
      audioPath: this.snapshot.audioPath,
      state: 'error',
      durationMs: this.snapshot.durationMs,
      currentTimeMs: this.snapshot.currentTimeMs,
      errorMessage: message
    })
    this.callbacks.onError?.(message)
  }

  private startProgressTimer(): void {
    if (this.progressTimer !== -1) {
      return
    }

    this.progressTimer = setInterval(() => {
      this.syncSnapshotFromBackend(this.snapshot.state)
    }, PLAYBACK_PROGRESS_INTERVAL_MS)
  }

  private stopProgressTimer(): void {
    if (this.progressTimer === -1) {
      return
    }

    clearInterval(this.progressTimer)
    this.progressTimer = -1
  }

  private publishSnapshot(snapshot: RecordingPlaybackSnapshot): void {
    this.snapshot = this.createSnapshot(
      snapshot.audioPath,
      snapshot.state,
      snapshot.durationMs,
      snapshot.currentTimeMs,
      snapshot.errorMessage
    )
    this.callbacks.onChange?.(this.getSnapshot())
  }

  private createSnapshot(
    audioPath: string,
    state: RecordingPlaybackState,
    durationMs: number,
    currentTimeMs: number,
    errorMessage: string
  ): RecordingPlaybackSnapshot {
    return {
      audioPath,
      state,
      durationMs,
      currentTimeMs,
      errorMessage
    }
  }
}
