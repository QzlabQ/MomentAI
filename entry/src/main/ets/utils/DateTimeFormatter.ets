export class DateTimeFormatter {
  static formatTime(date: Date): string {
    const hour = String(date.getHours()).padStart(2, '0')
    const minute = String(date.getMinutes()).padStart(2, '0')
    return `${hour}:${minute}`
  }

  static formatShortDate(date: Date): string {
    return new Intl.DateTimeFormat('zh-CN', {
      month: 'short',
      day: 'numeric'
    }).format(date)
  }

  static formatShortDateTime(date: Date): string {
    return `${DateTimeFormatter.formatShortDate(date)} ${DateTimeFormatter.formatTime(date)}`
  }

  static formatFullDateTime(date: Date): string {
    return `${DateTimeFormatter.formatInputDate(date)} ${DateTimeFormatter.formatTime(date)}`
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
