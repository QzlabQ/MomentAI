import { describe, it, expect } from '@ohos/hypium'
import {
  WaveFileWriteOptions,
  WaveFileWriter,
  WaveFileWriterDependencies
} from '../../../main/ets/services/recording/WaveFileWriter'

interface MemoryFile {
  path: string
  buffer: Uint8Array
}

class FakeFileExistsError extends Error {
  code: number = 13900015

  constructor() {
    super('File exists')
  }
}

class FakeWaveFileSystem implements WaveFileWriterDependencies {
  private files: Map<number, MemoryFile> = new Map<number, MemoryFile>()
  private directories: Set<string> = new Set<string>()
  private nextFd: number = 1

  mkdirSync(path: string): void {
    if (this.directories.has(path)) {
      throw new FakeFileExistsError()
    }
    this.directories.add(path)
  }

  openSync(path: string, _flags: number, _mode: number): number {
    const fd: number = this.nextFd++
    this.files.set(fd, {
      path,
      buffer: new Uint8Array(0)
    })
    return fd
  }

  writeSync(fd: number, buffer: ArrayBuffer, options?: WaveFileWriteOptions): number {
    const file: MemoryFile | undefined = this.files.get(fd)
    if (!file) {
      throw new Error('file not found')
    }

    const bytes: Uint8Array = new Uint8Array(buffer)
    const offset: number = options?.offset ?? 0
    const length: number = options?.length ?? bytes.byteLength
    const position: number = options?.position ?? file.buffer.length
    const end: number = position + length
    const next: Uint8Array = new Uint8Array(Math.max(file.buffer.length, end))
    next.set(file.buffer, 0)
    next.set(bytes.slice(offset, offset + length), position)
    file.buffer = next
    this.files.set(fd, file)
    return length
  }

  closeSync(_fd: number): void {}

  getFileBytes(path: string): Uint8Array {
    for (const file of this.files.values()) {
      if (file.path === path) {
        return file.buffer
      }
    }
    return new Uint8Array(0)
  }
}

function readAscii(bytes: Uint8Array, start: number, length: number): string {
  let value: string = ''
  for (let index = start; index < start + length; index++) {
    value += String.fromCharCode(bytes[index])
  }
  return value
}

function readUint32LE(bytes: Uint8Array, start: number): number {
  return bytes[start] |
    (bytes[start + 1] << 8) |
    (bytes[start + 2] << 16) |
    (bytes[start + 3] << 24)
}

function createPcmBuffer(values: number[]): ArrayBuffer {
  const buffer: ArrayBuffer = new ArrayBuffer(values.length)
  const bytes: Uint8Array = new Uint8Array(buffer)
  for (let index = 0; index < values.length; index++) {
    bytes[index] = values[index]
  }
  return buffer
}

export default function waveFileWriterTest() {
  describe('WaveFileWriter', () => {
    it('writes a wav header and preserves appended pcm bytes', 0, () => {
      const fileSystem = new FakeWaveFileSystem()
      const writer = WaveFileWriter.createForTest('recordings/r1.wav', fileSystem)

      writer.append(createPcmBuffer([1, 2, 3, 4]))
      writer.append(createPcmBuffer([5, 6, 7, 8]))
      writer.finalize()

      const bytes: Uint8Array = fileSystem.getFileBytes('recordings/r1.wav')

      expect(readAscii(bytes, 0, 4)).assertEqual('RIFF')
      expect(readAscii(bytes, 8, 4)).assertEqual('WAVE')
      expect(readAscii(bytes, 12, 4)).assertEqual('fmt ')
      expect(readAscii(bytes, 36, 4)).assertEqual('data')
      expect(readUint32LE(bytes, 40)).assertEqual(8)
      expect(bytes[44]).assertEqual(1)
      expect(bytes[51]).assertEqual(8)
      expect(writer.getByteLength()).assertEqual(8)
    })

    it('allows creating a new recording when the recordings directory already exists', 0, () => {
      const fileSystem = new FakeWaveFileSystem()
      const firstWriter = WaveFileWriter.createForTest('recordings/r1.wav', fileSystem)
      firstWriter.finalize()

      const secondWriter = WaveFileWriter.createForTest('recordings/r2.wav', fileSystem)
      secondWriter.append(createPcmBuffer([9, 8, 7, 6]))
      secondWriter.finalize()

      const bytes: Uint8Array = fileSystem.getFileBytes('recordings/r2.wav')
      expect(readAscii(bytes, 0, 4)).assertEqual('RIFF')
      expect(readUint32LE(bytes, 40)).assertEqual(4)
    })
  })
}
