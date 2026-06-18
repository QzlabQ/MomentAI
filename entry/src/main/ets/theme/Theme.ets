/**
 * 集中管理应用所有颜色，支持蓝色/绿色/红色/橙色主题切换。
 * 使用 @ObservedV2 + @Trace 实现响应式：在 build 中访问 colors 的属性即可自动刷新。
 */

export enum ThemeType {
  BLUE = 'blue',
  GREEN = 'green',
  RED = 'red',
  ORANGE = 'orange'
}

/** 所有颜色令牌，@Trace 保证属性变更时触发 UI 刷新 */
@ObservedV2
export class ThemeColors {
  @Trace bg: string = ''
  @Trace surface: string = ''
  @Trace surfaceSoft: string = ''

  @Trace primary: string = ''
  @Trace primarySoft: string = ''

  @Trace textPrimary: string = ''
  @Trace textSecondary: string = ''
  @Trace textTertiary: string = ''
  @Trace textOnPrimary: string = ''

  @Trace border: string = ''

  @Trace danger: string = ''
  @Trace dangerSoft: string = ''
  @Trace success: string = ''
  @Trace successSoft: string = ''
  @Trace warning: string = ''

  @Trace toastBg: string = ''

  @Trace overlay: string = ''
  @Trace overlayLight: string = ''
  @Trace overlayStrong: string = ''

  @Trace dueOverdue: string = ''
  @Trace dueSoon: string = ''
  @Trace dueFuture: string = ''
  @Trace dueOverdueSoft: string = ''
  @Trace dueSoonSoft: string = ''
  @Trace dueFutureSoft: string = ''
}

interface Palette {
  bg: string
  surface: string
  surfaceSoft: string
  primary: string
  primarySoft: string
  textPrimary: string
  textSecondary: string
  textTertiary: string
  textOnPrimary: string
  border: string
  danger: string
  dangerSoft: string
  success: string
  successSoft: string
  warning: string
  toastBg: string
  overlay: string
  overlayLight: string
  overlayStrong: string
  dueOverdue: string
  dueSoon: string
  dueFuture: string
  dueOverdueSoft: string
  dueSoonSoft: string
  dueFutureSoft: string
}

const BLUE_PALETTE: Palette = {
  bg: '#F6F7FB',
  surface: '#FFFFFF',
  surfaceSoft: '#EEF2F7',
  primary: '#4267D6',
  primarySoft: '#EAF0FF',
  textPrimary: '#182033',
  textSecondary: '#5E6677',
  textTertiary: '#8A93A3',
  textOnPrimary: '#FFFFFF',
  border: '#E3E7EF',
  danger: '#C2413B',
  dangerSoft: '#FCE8E6',
  success: '#2E7D59',
  successSoft: '#E7F5EE',
  warning: '#B7791F',
  toastBg: '#323135',
  overlay: 'rgba(0, 0, 0, 0.5)',
  overlayLight: 'rgba(0, 0, 0, 0.42)',
  overlayStrong: 'rgba(0, 0, 0, 0.92)',
  dueOverdue: '#D32F2F',
  dueSoon: '#F57F17',
  dueFuture: '#0288D1',
  dueOverdueSoft: '#FFEBEE',
  dueSoonSoft: '#FFF8E1',
  dueFutureSoft: '#E1F5FE'
}

const GREEN_PALETTE: Palette = {
  bg: '#F4F7F5',
  surface: '#FFFFFF',
  surfaceSoft: '#E8EFE9',
  primary: '#2E7D59',
  primarySoft: '#E7F5EE',
  textPrimary: '#182033',
  textSecondary: '#5E6677',
  textTertiary: '#8A93A3',
  textOnPrimary: '#FFFFFF',
  border: '#E3E7EF',
  danger: '#C2413B',
  dangerSoft: '#FCE8E6',
  success: '#2E7D59',
  successSoft: '#E7F5EE',
  warning: '#B7791F',
  toastBg: '#323135',
  overlay: 'rgba(0, 0, 0, 0.5)',
  overlayLight: 'rgba(0, 0, 0, 0.42)',
  overlayStrong: 'rgba(0, 0, 0, 0.92)',
  dueOverdue: '#D32F2F',
  dueSoon: '#F57F17',
  dueFuture: '#0288D1',
  dueOverdueSoft: '#FFEBEE',
  dueSoonSoft: '#FFF8E1',
  dueFutureSoft: '#E1F5FE'
}

const RED_PALETTE: Palette = {
  bg: '#F8F5F6',
  surface: '#FFFFFF',
  surfaceSoft: '#F2E9EA',
  primary: '#D32F2F',
  primarySoft: '#FFEBEE',
  textPrimary: '#182033',
  textSecondary: '#5E6677',
  textTertiary: '#8A93A3',
  textOnPrimary: '#FFFFFF',
  border: '#E3E7EF',
  danger: '#C2413B',
  dangerSoft: '#FCE8E6',
  success: '#2E7D59',
  successSoft: '#E7F5EE',
  warning: '#B7791F',
  toastBg: '#323135',
  overlay: 'rgba(0, 0, 0, 0.5)',
  overlayLight: 'rgba(0, 0, 0, 0.42)',
  overlayStrong: 'rgba(0, 0, 0, 0.92)',
  dueOverdue: '#D32F2F',
  dueSoon: '#F57F17',
  dueFuture: '#0288D1',
  dueOverdueSoft: '#FFEBEE',
  dueSoonSoft: '#FFF8E1',
  dueFutureSoft: '#E1F5FE'
}

const ORANGE_PALETTE: Palette = {
  bg: '#F8F6F4',
  surface: '#FFFFFF',
  surfaceSoft: '#F2EDE8',
  primary: '#E65100',
  primarySoft: '#FFF3E0',
  textPrimary: '#182033',
  textSecondary: '#5E6677',
  textTertiary: '#8A93A3',
  textOnPrimary: '#FFFFFF',
  border: '#E3E7EF',
  danger: '#C2413B',
  dangerSoft: '#FCE8E6',
  success: '#2E7D59',
  successSoft: '#E7F5EE',
  warning: '#B7791F',
  toastBg: '#323135',
  overlay: 'rgba(0, 0, 0, 0.5)',
  overlayLight: 'rgba(0, 0, 0, 0.42)',
  overlayStrong: 'rgba(0, 0, 0, 0.92)',
  dueOverdue: '#D32F2F',
  dueSoon: '#F57F17',
  dueFuture: '#0288D1',
  dueOverdueSoft: '#FFEBEE',
  dueSoonSoft: '#FFF8E1',
  dueFutureSoft: '#E1F5FE'
}

function getPalette(type: ThemeType): Palette {
  switch (type) {
    case ThemeType.GREEN: return GREEN_PALETTE
    case ThemeType.RED: return RED_PALETTE
    case ThemeType.ORANGE: return ORANGE_PALETTE
    default: return BLUE_PALETTE
  }
}

/** 获取指定主题的主色（用于设置页预览圆圈，不改变当前主题） */
export function getThemePrimaryColor(type: ThemeType): string {
  return getPalette(type).primary
}

/** 主题管理单例，全局共享同一份 ThemeColors 实例 */
@ObservedV2
export class ThemeManager {
  private static instance: ThemeManager
  private currentType: ThemeType = ThemeType.BLUE
  readonly colors: ThemeColors = new ThemeColors()

  private constructor() {
    this.applyTheme(ThemeType.BLUE)
  }

  static getInstance(): ThemeManager {
    if (!ThemeManager.instance) {
      ThemeManager.instance = new ThemeManager()
    }
    return ThemeManager.instance
  }

  getType(): ThemeType {
    return this.currentType
  }

  /** 就地更新 colors 的 @Trace 属性，所有引用处自动刷新 */
  applyTheme(type: ThemeType): void {
    this.currentType = type
    const p = getPalette(type)
    const c = this.colors
    c.bg = p.bg
    c.surface = p.surface
    c.surfaceSoft = p.surfaceSoft
    c.primary = p.primary
    c.primarySoft = p.primarySoft
    c.textPrimary = p.textPrimary
    c.textSecondary = p.textSecondary
    c.textTertiary = p.textTertiary
    c.textOnPrimary = p.textOnPrimary
    c.border = p.border
    c.danger = p.danger
    c.dangerSoft = p.dangerSoft
    c.success = p.success
    c.successSoft = p.successSoft
    c.warning = p.warning
    c.toastBg = p.toastBg
    c.overlay = p.overlay
    c.overlayLight = p.overlayLight
    c.overlayStrong = p.overlayStrong
    c.dueOverdue = p.dueOverdue
    c.dueSoon = p.dueSoon
    c.dueFuture = p.dueFuture
    c.dueOverdueSoft = p.dueOverdueSoft
    c.dueSoonSoft = p.dueSoonSoft
    c.dueFutureSoft = p.dueFutureSoft
  }
}
