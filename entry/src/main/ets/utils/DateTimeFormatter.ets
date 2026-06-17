import { i18n } from '@kit.LocalizationKit'

export class DateTimeFormatter {
  private static shouldUse12Hour(): boolean {
    try {
      return !i18n.System.is24HourClock()
    } catch {
      const resolvedOptions = new Intl.DateTimeFormat('zh-CN', { hour: 'numeric' }).resolvedOptions()
      return resolvedOptions.hour12 === true
    }
  }

  static formatTime(date: Date): string {
    return new Intl.DateTimeFormat('zh-CN', {
      hour: '2-digit',
      minute: '2-digit',
      hour12: DateTimeFormatter.shouldUse12Hour()
    }).format(date)
  }

  static formatShortDate(date: Date): string {
    return new Intl.DateTimeFormat('zh-CN', {
      month: 'short',
      day: 'numeric'
    }).format(date)
  }

  static formatShortDateTime(date: Date): string {
    return new Intl.DateTimeFormat('zh-CN', {
      month: 'short',
      day: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
      hour12: DateTimeFormatter.shouldUse12Hour()
    }).format(date)
  }

  static formatFullDateTime(date: Date): string {
    return new Intl.DateTimeFormat('zh-CN', {
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      hour12: DateTimeFormatter.shouldUse12Hour()
    }).format(date)
  }

  static formatInputDate(date: Date): string {
    const year = date.getFullYear()
    const month = String(date.getMonth() + 1).padStart(2, '0')
    const day = String(date.getDate()).padStart(2, '0')
    return `${year}-${month}-${day}`
  }

  static formatInputDateTime(date: Date, hour: number, minute: number): string {
    const timeDate = new Date(date)
    timeDate.setHours(hour, minute, 0, 0)
    return `${DateTimeFormatter.formatInputDate(date)} ${DateTimeFormatter.formatTime(timeDate)}`
  }
}
