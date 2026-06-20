import { deviceInfo } from '@kit.BasicServicesKit'

/**
 * 设备类型检测工具
 * 用于判断当前设备是否为平板、2in1 或笔记本电脑，以启用多栏布局
 */
export class DeviceUtils {
  private static cachedIsLargeScreen: boolean | null = null

  /**
   * 获取设备类型字符串
   * 返回值: 'phone', 'tablet', '2in1', 'default' 等
   */
  static getDeviceType(): string {
    return deviceInfo.deviceType
  }

  /**
   * 判断是否为平板设备
   */
  static isTablet(): boolean {
    return deviceInfo.deviceType === 'tablet'
  }

  /**
   * 判断是否为 2in1 设备
   */
  static is2in1(): boolean {
    return deviceInfo.deviceType === '2in1'
  }

  /**
   * 判断是否为大屏设备（平板、2in1 或笔记本电脑）
   * 这些设备应使用 Navigation 多栏模式
   */
  static isLargeScreen(): boolean {
    if (DeviceUtils.cachedIsLargeScreen !== null) {
      return DeviceUtils.cachedIsLargeScreen
    }
    const type = deviceInfo.deviceType
    DeviceUtils.cachedIsLargeScreen = type === 'tablet' || type === '2in1'
    return DeviceUtils.cachedIsLargeScreen!
  }

  static getPageMaxWidth(layout: string = 'default'): number {
    if (DeviceUtils.is2in1()) {
      if (layout === 'editor') {
        return 1040
      }
      if (layout === 'list') {
        return 980
      }
      return 860
    }
    if (DeviceUtils.isTablet()) {
      if (layout === 'editor') {
        return 920
      }
      if (layout === 'list') {
        return 860
      }
      return 720
    }
    return 100000
  }

  static getPageSidePadding(): number {
    if (DeviceUtils.is2in1()) {
      return 40
    }
    if (DeviceUtils.isTablet()) {
      return 32
    }
    return 20
  }

  static getListSidePadding(): number {
    if (DeviceUtils.isLargeScreen()) {
      return 20
    }
    return 16
  }

  static getDialogWidthPercent(): string {
    if (DeviceUtils.isLargeScreen()) {
      return '52%'
    }
    return '85%'
  }
}
