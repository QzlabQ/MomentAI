@ObservedV2
export class Note {
  @Trace id: string
  @Trace title: string
  @Trace content: string
  @Trace images: string[]
  @Trace tags: string[]
  @Trace createdAt: number
  @Trace updatedAt: number
  @Trace isDeleted: boolean
  @Trace deletedAt?: number
  @Trace isFavorite: boolean
  /** 背景标识：''=默认(跟随主题)，'preset:<id>'=预设，'image:<uri>'=自定义图片。 */
  @Trace background: string

  constructor(title: string = '', content: string = '', images: string[] = [], tags: string[] = []) {
    this.id = Date.now().toString()
    this.title = title
    this.content = content
    this.images = images
    this.tags = tags
    this.createdAt = Date.now()
    this.updatedAt = Date.now()
    this.isDeleted = false
    this.isFavorite = false
    this.background = ''
  }
}

export enum TodoStatus {
  PENDING = 'pending',
  COMPLETED = 'completed'
}

export enum RepeatType {
  NONE = 'none',
  DAILY = 'daily',
  WEEKLY = 'weekly',
  MONTHLY = 'monthly',
  YEARLY = 'yearly'
}

@ObservedV2
export class ReminderTime {
  @Trace hour: number
  @Trace minute: number

  constructor(hour: number = 9, minute: number = 0) {
    this.hour = hour
    this.minute = minute
  }
}

@ObservedV2
export class RepeatConfig {
  @Trace type: RepeatType
  @Trace dayOfWeek?: number
  @Trace dayOfMonth?: number
  @Trace month?: number
  @Trace dueDayOfMonth?: number
  @Trace dueMonth?: number

  constructor(type: RepeatType = RepeatType.NONE) {
    this.type = type
  }
}

@ObservedV2
export class Todo {
  @Trace id: string
  @Trace title: string
  @Trace description: string
  @Trace status: TodoStatus
  @Trace dueDate?: number
  @Trace repeatConfig: RepeatConfig
  @Trace createdAt: number
  @Trace updatedAt: number
  @Trace isDeleted: boolean
  @Trace deletedAt?: number
  @Trace reminderId?: number
  @Trace enableReminder: boolean = false

  constructor(title: string = '', description: string = '', status: TodoStatus = TodoStatus.PENDING, dueDate?: number, repeatConfig: RepeatConfig = new RepeatConfig()) {
    this.id = Date.now().toString()
    this.title = title
    this.description = description
    this.status = status
    this.dueDate = dueDate
    this.repeatConfig = repeatConfig
    this.createdAt = Date.now()
    this.updatedAt = Date.now()
    this.isDeleted = false
  }
}
