import { fileIo as fs } from '@kit.CoreFileKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { RecordingAudioFileWriter } from './RecordingTypes'

const WAVE_HEADER_SIZE: number = 44
const PCM_SAMPLE_RATE: number = 16000
const PCM_CHANNEL_COUNT: number = 1
const PCM_BITS_PER_SAMPLE: number = 16
const PCM_BYTES_PER_SECOND: number = PCM_SAMPLE_RATE * PCM_CHANNEL_COUNT * (PCM_BITS_PER_SAMPLE / 8)
const DEFAULT_FILE_FLAGS: number = 0o100 | 0o1000 | 0o2
const DEFAULT_FILE_MODE: number = 0o666

export interface WaveFileWriteOptions {
  offset?: number
  length?: number
  position?: number
}

export interface WaveFileWriterDependencies {
  mkdirSync(path: string): void
  openSync(path: string, flags: number, mode: number): number
  writeSync(fd: number, buffer: ArrayBuffer, options?: WaveFileWriteOptions): number
  closeSync(fd: number): void
}

class DefaultWaveFileWriterDependencies implements WaveFileWriterDependencies {
  private readonly files: Map<number, fs.File> = new Map<number, fs.File>()
  private nextFd: number = 1

  mkdirSync(path: string): void {
    fs.mkdirSync(path, true)
  }

  openSync(path: string, flags: number, _mode: number): number {
    const file: fs.File = fs.openSync(path, flags)
    const fd: number = this.nextFd++
    this.files.set(fd, file)
    return fd
  }

  writeSync(fd: number, buffer: ArrayBuffer, options?: WaveFileWriteOptions): number {
    const file: fs.File = this.requireFile(fd)
    return fs.writeSync(file.fd, buffer, options)
  }

  closeSync(fd: number): void {
    const file: fs.File | undefined = this.files.get(fd)
    if (!file) {
      return
    }

    fs.closeSync(file)
    this.files.delete(fd)
  }

  private requireFile(fd: number): fs.File {
    const file: fs.File | undefined = this.files.get(fd)
    if (!file) {
      throw new Error('Wave file handle has been released')
    }
    return file
  }
}

function writeAscii(view: DataView, offset: number, value: string): void {
  for (let index = 0; index < value.length; index++) {
    view.setUint8(offset + index, value.charCodeAt(index))
  }
}

function createWaveHeader(dataByteLength: number): ArrayBuffer {
  const buffer: ArrayBuffer = new ArrayBuffer(WAVE_HEADER_SIZE)
  const view: DataView = new DataView(buffer)
  const blockAlign: number = PCM_CHANNEL_COUNT * (PCM_BITS_PER_SAMPLE / 8)

  writeAscii(view, 0, 'RIFF')
  view.setUint32(4, 36 + dataByteLength, true)
  writeAscii(view, 8, 'WAVE')
  writeAscii(view, 12, 'fmt ')
  view.setUint32(16, 16, true)
  view.setUint16(20, 1, true)
  view.setUint16(22, PCM_CHANNEL_COUNT, true)
  view.setUint32(24, PCM_SAMPLE_RATE, true)
  view.setUint32(28, PCM_BYTES_PER_SECOND, true)
  view.setUint16(32, blockAlign, true)
  view.setUint16(34, PCM_BITS_PER_SAMPLE, true)
  writeAscii(view, 36, 'data')
  view.setUint32(40, dataByteLength, true)

  return buffer
}

function normalizeDirectory(filePath: string): string {
  const normalized: string = filePath.replace(/\\/g, '/')
  const index: number = normalized.lastIndexOf('/')
  if (index <= 0) {
    return ''
  }
  return normalized.slice(0, index)
}

function isFileExistsError(error: Object | undefined): boolean {
  if (error === undefined) {
    return false
  }

  const businessError: BusinessError = error as BusinessError
  if (businessError.code === 13900015) {
    return true
  }

  if (error instanceof Error) {
    return error.message.toLowerCase().includes('file exists')
  }

  return false
}

export class WaveFileWriter implements RecordingAudioFileWriter {
  private readonly filePath: string
  private readonly dependencies: WaveFileWriterDependencies
  private readonly fd: number
  private byteLength: number = 0
  private closed: boolean = false
  private finalized: boolean = false

  private constructor(filePath: string, dependencies: WaveFileWriterDependencies) {
    this.filePath = filePath
    this.dependencies = dependencies

    const directoryPath: string = normalizeDirectory(filePath)
    if (directoryPath.length > 0) {
      try {
        this.dependencies.mkdirSync(directoryPath)
      } catch (error) {
        if (!isFileExistsError(error as Object)) {
          if (error instanceof Error) {
            throw error
          }
          throw new Error('Failed to create recording directory')
        }
      }
    }

    this.fd = this.dependencies.openSync(filePath, DEFAULT_FILE_FLAGS, DEFAULT_FILE_MODE)
    this.dependencies.writeSync(this.fd, createWaveHeader(0), { position: 0 })
  }

  static createForContext(context: Context, recordingId: string): WaveFileWriter {
    const directoryPath: string = `${context.filesDir}/recordings`
    const filePath: string = `${directoryPath}/${recordingId}.wav`
    return new WaveFileWriter(filePath, new DefaultWaveFileWriterDependencies())
  }

  static createForTest(filePath: string, dependencies: WaveFileWriterDependencies): WaveFileWriter {
    return new WaveFileWriter(filePath, dependencies)
  }

  getFilePath(): string {
    return this.filePath
  }

  getByteLength(): number {
    return this.byteLength
  }

  getDurationMs(): number {
    if (this.byteLength <= 0) {
      return 0
    }
    return Math.floor((this.byteLength * 1000) / PCM_BYTES_PER_SECOND)
  }

  append(buffer: ArrayBuffer): void {
    if (this.finalized || this.closed) {
      return
    }

    const chunk: ArrayBuffer = buffer.slice(0)
    this.dependencies.writeSync(this.fd, chunk, {
      position: WAVE_HEADER_SIZE + this.byteLength
    })
    this.byteLength += chunk.byteLength
  }

  finalize(): void {
    if (this.finalized) {
      return
    }

    this.dependencies.writeSync(this.fd, createWaveHeader(this.byteLength), {
      position: 0
    })

    this.finalized = true
    this.close()
  }

  discard(): void {
    if (this.closed) {
      return
    }

    this.finalized = true
    this.close()
  }

  private close(): void {
    if (this.closed) {
      return
    }

    this.dependencies.closeSync(this.fd)
    this.closed = true
  }
}
