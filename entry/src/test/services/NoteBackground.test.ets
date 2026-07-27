import { describe, it, expect } from '@ohos/hypium'
import {
  NOTE_BACKGROUND_PRESETS,
  buildImageBackgroundValue,
  buildPresetBackgroundValue,
  findNoteBackgroundPreset,
  isPresetSelected,
  parseNoteBackground
} from '../../main/ets/models/NoteBackground'

export default function noteBackgroundTest() {
  describe('NoteBackground', () => {
    it('parses empty value as default', 0, () => {
      const descriptor = parseNoteBackground('')
      expect(descriptor.kind).assertEqual('default')
      expect(descriptor.colors.length).assertEqual(0)
      expect(descriptor.imageUri).assertEqual('')
    })

    it('parses a solid preset value', 0, () => {
      const descriptor = parseNoteBackground(buildPresetBackgroundValue('warmSand'))
      expect(descriptor.kind).assertEqual('solid')
      expect(descriptor.colors.length).assertEqual(1)
    })

    it('parses a gradient preset value with two color stops', 0, () => {
      const descriptor = parseNoteBackground(buildPresetBackgroundValue('sunrise'))
      expect(descriptor.kind).assertEqual('gradient')
      expect(descriptor.colors.length).assertEqual(2)
    })

    it('parses an image value and keeps the uri', 0, () => {
      const descriptor = parseNoteBackground(buildImageBackgroundValue('file://media/1.jpg'))
      expect(descriptor.kind).assertEqual('image')
      expect(descriptor.imageUri).assertEqual('file://media/1.jpg')
    })

    it('falls back to default for an unknown preset id', 0, () => {
      const descriptor = parseNoteBackground(buildPresetBackgroundValue('does-not-exist'))
      expect(descriptor.kind).assertEqual('default')
    })

    it('falls back to default for an empty image uri', 0, () => {
      const descriptor = parseNoteBackground(buildImageBackgroundValue('   '))
      expect(descriptor.kind).assertEqual('default')
    })

    it('falls back to default for a malformed value', 0, () => {
      expect(parseNoteBackground('garbage').kind).assertEqual('default')
    })

    it('detects the selected preset', 0, () => {
      const value = buildPresetBackgroundValue('skyMist')
      expect(isPresetSelected(value, 'skyMist')).assertTrue()
      expect(isPresetSelected(value, 'ocean')).assertFalse()
    })

    it('finds a known preset and returns null otherwise', 0, () => {
      expect(findNoteBackgroundPreset('warmSand') !== null).assertTrue()
      expect(findNoteBackgroundPreset('nope')).assertNull()
    })

    it('ships presets with non-empty color stops', 0, () => {
      for (const preset of NOTE_BACKGROUND_PRESETS) {
        const expectedStops: number = preset.kind === 'gradient' ? 2 : 1
        expect(preset.colors.length).assertEqual(expectedStops)
      }
    })
  })
}
