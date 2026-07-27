// 笔记背景：预设背景（纯色/渐变）与自定义图片。
//
// 背景以单个字符串存储在 Note.background 上，避免改动持久化结构：
//   ''              -> 默认（跟随主题背景）
//   'preset:<id>'   -> 预设背景（见 NOTE_BACKGROUND_PRESETS）
//   'image:<uri>'   -> 自定义图片背景（相册 URI）
// 解析/组装都是纯函数，便于单测且不依赖设备上下文。

export type NoteBackgroundKind = 'default' | 'solid' | 'gradient' | 'image'

/** 一个预设背景的定义。solid 用 colors[0]；gradient 用 colors 作为渐变色标。 */
export interface NoteBackgroundPreset {
  id: string
  name: string
  kind: 'solid' | 'gradient'
  colors: string[]
}

/** 解析后的背景描述，供 UI 直接渲染。 */
export interface NoteBackgroundDescriptor {
  kind: NoteBackgroundKind
  /** solid/gradient 时的颜色；image/default 时为空数组。 */
  colors: string[]
  /** image 时的图片 URI；其余为空串。 */
  imageUri: string
}

const PRESET_PREFIX: string = 'preset:'
const IMAGE_PREFIX: string = 'image:'

/** 内置预设：柔和浅色，确保深色正文可读。 */
export const NOTE_BACKGROUND_PRESETS: NoteBackgroundPreset[] = [
  { id: 'warmSand', name: '暖沙', kind: 'solid', colors: ['#FBF3E7'] },
  { id: 'mintPaper', name: '薄荷纸', kind: 'solid', colors: ['#EAF6EF'] },
  { id: 'skyMist', name: '天青', kind: 'solid', colors: ['#EAF1FB'] },
  { id: 'lavender', name: '雾紫', kind: 'solid', colors: ['#F1ECFA'] },
  { id: 'blushPink', name: '藕粉', kind: 'solid', colors: ['#FBECF0'] },
  { id: 'graphite', name: '云灰', kind: 'solid', colors: ['#ECEEF1'] },
  { id: 'sunrise', name: '晨曦', kind: 'gradient', colors: ['#FFF1E6', '#FDE7EF'] },
  { id: 'ocean', name: '海雾', kind: 'gradient', colors: ['#E6F3FB', '#E9ECFB'] },
  { id: 'forest', name: '林间', kind: 'gradient', colors: ['#E8F6EC', '#EFF6E6'] }
]

/** 按 id 查预设，未命中返回 null。 */
export function findNoteBackgroundPreset(id: string): NoteBackgroundPreset | null {
  for (const preset of NOTE_BACKGROUND_PRESETS) {
    if (preset.id === id) {
      return preset
    }
  }
  return null
}

/** 组装存储值。 */
export function buildPresetBackgroundValue(id: string): string {
  return `${PRESET_PREFIX}${id}`
}

export function buildImageBackgroundValue(uri: string): string {
  return `${IMAGE_PREFIX}${uri}`
}

const DEFAULT_DESCRIPTOR: NoteBackgroundDescriptor = { kind: 'default', colors: [], imageUri: '' }

/** 把存储值解析为可渲染的描述。无法识别时回退默认。 */
export function parseNoteBackground(value: string): NoteBackgroundDescriptor {
  const raw: string = value.trim()
  if (raw.length === 0) {
    return DEFAULT_DESCRIPTOR
  }

  if (raw.startsWith(IMAGE_PREFIX)) {
    const uri: string = raw.substring(IMAGE_PREFIX.length).trim()
    if (uri.length === 0) {
      return DEFAULT_DESCRIPTOR
    }
    return { kind: 'image', colors: [], imageUri: uri }
  }

  if (raw.startsWith(PRESET_PREFIX)) {
    const id: string = raw.substring(PRESET_PREFIX.length).trim()
    const preset: NoteBackgroundPreset | null = findNoteBackgroundPreset(id)
    if (preset === null) {
      return DEFAULT_DESCRIPTOR
    }
    return { kind: preset.kind, colors: [...preset.colors], imageUri: '' }
  }

  return DEFAULT_DESCRIPTOR
}

/** 当前存储值是否选中了给定预设（用于选中态高亮）。 */
export function isPresetSelected(value: string, id: string): boolean {
  return value.trim() === buildPresetBackgroundValue(id)
}
