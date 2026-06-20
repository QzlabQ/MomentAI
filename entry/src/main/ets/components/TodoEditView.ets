import { Todo, TodoStatus, RepeatType, RepeatConfig } from '../models/Note';
import { DataService } from '../services/DataService';
import { notificationManager } from '@kit.NotificationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { DateTimeFormatter } from '../utils/DateTimeFormatter';
import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'

interface GeneratedObjectLiteralInterface_1 {
  valid: boolean;
  dueWarnings: string[];
}

interface GeneratedTypeLiteralInterface_1 {
  valid: boolean;
  dueWarnings: string[];
}

@ComponentV2
export struct TodoEditView {
  @Require @Param todoId: string = ''
  @Event onBack: () => void = () => {}
  @Event onSaved: () => void = () => {}

  @Local todo: Todo = new Todo()
  @Local isNew: boolean = true
  @Local title: string = ''
  @Local description: string = ''
  @Local isRepeating: boolean = false
  @Local repeatType: RepeatType = RepeatType.NONE
  @Local dueDate: Date = new Date()
  @Local dueHour: number = 23
  @Local dueMinute: number = 59
  @Local dayOfWeek: number = 1
  @Local dueDayOfMonth: number = 1
  @Local dueMonth: number = 1
  @Local showToast: boolean = false
  @Local toastMessage: string = ''
  @Local showWarning: boolean = false
  @Local warningMessage: string = ''
  @Local warningTitle: string = ''
  @Local showConfirmDialog: boolean = false
  @Local confirmMessage: string = ''
  @Local isSaving: boolean = false
  @Local isDeleting: boolean = false
  @Local showDueTimePicker: boolean = false
  @Local enableReminder: boolean = false
  private uiContext: UIContext | null = null

  async aboutToAppear() {
    this.uiContext = this.getUIContext()
    if (this.todoId) {
      const todoId = this.todoId
      const todos = await DataService.getInstance().getTodos()
      const foundTodo = todos.find(t => t.id === todoId)
      if (foundTodo) {
        this.todo = foundTodo
        this.isNew = false
        this.title = this.todo.title
        this.description = this.todo.description
        this.isRepeating = this.todo.repeatConfig.type !== RepeatType.NONE
        this.repeatType = this.todo.repeatConfig.type
        if (this.todo.dueDate) {
          const dueDateTime = new Date(this.todo.dueDate)
          this.dueDate = dueDateTime
          this.dueHour = dueDateTime.getHours()
          this.dueMinute = dueDateTime.getMinutes()
        }
        if (this.todo.repeatConfig.dayOfWeek !== undefined) {
          this.dayOfWeek = this.todo.repeatConfig.dayOfWeek
        }
        if (this.todo.repeatConfig.dueDayOfMonth !== undefined) {
          this.dueDayOfMonth = this.todo.repeatConfig.dueDayOfMonth
        }
        if (this.todo.repeatConfig.dueMonth !== undefined) {
          this.dueMonth = this.todo.repeatConfig.dueMonth
        }
        this.enableReminder = this.todo.enableReminder
      }
    }

    if (this.enableReminder) {
      DataService.getInstance().checkNotificationPermission().then((hasPermission: boolean) => {
        if (!hasPermission) {
          this.enableReminder = false
        }
      })
    }
  }

  isDateValid(month: number, day: number): boolean {
    const daysInMonth = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    if (month < 1 || month > 12) {
      return false
    }
    if (day < 1 || day > daysInMonth[month - 1]) {
      return false
    }
    return true
  }

  getInvalidMonthsForDay(day: number): string[] {
    const months: string[] = []
    const monthNames = ['1月', '2月', '3月', '4月', '5月', '6月', '7月', '8月', '9月', '10月', '11月', '12月']
    const daysInMonth = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

    for (let i = 0; i < 12; i++) {
      if (day > daysInMonth[i]) {
        months.push(`${monthNames[i]}没有${day}号`)
      }
    }
    return months
  }

  getValidDaysForMonth(month: number): number[] {
    const daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    if (month < 1 || month > 12) {
      return []
    }
    const days: number[] = []
    for (let i = 1; i <= daysInMonth[month - 1]; i++) {
      days.push(i)
    }
    return days
  }

  checkDateValidation(): GeneratedTypeLiteralInterface_1 {
    const result: GeneratedObjectLiteralInterface_1 = { valid: true, dueWarnings: [] as string[] }

    if (!this.isRepeating) {
      return result
    }

    const startDate = new Date(this.dueDate)

    if (this.repeatType === RepeatType.WEEKLY) {
      const selectedDayOfWeek = startDate.getDay()
      const targetDayOfWeek = this.dayOfWeek === 7 ? 0 : this.dayOfWeek
      if (selectedDayOfWeek !== targetDayOfWeek) {
        result.dueWarnings.push('起始日期必须和设定的星期几相同')
      }
    } else if (this.repeatType === RepeatType.MONTHLY) {
      if (startDate.getDate() !== this.dueDayOfMonth) {
        result.dueWarnings.push('起始日期必须是设定的每月日期')
      }
    } else if (this.repeatType === RepeatType.YEARLY) {
      if (!this.isDateValid(this.dueMonth, this.dueDayOfMonth)) {
        result.dueWarnings = ['所选月份没有对应的日期']
      }
      if (startDate.getMonth() + 1 !== this.dueMonth || startDate.getDate() !== this.dueDayOfMonth) {
        result.dueWarnings.push('起始日期必须是设定的每年日期')
      }
    }

    result.valid = result.dueWarnings.length === 0
    return result
  }

  async saveTodo() {
    if (this.isSaving) {
      return
    }

    if (!this.title.trim()) {
      if (this.uiContext) {
        this.uiContext.showAlertDialog({
          title: '提示',
          message: '请输入标题',
          autoCancel: true,
          confirm: {
            value: '我知道了',
            action: () => {
            }
          }
        })
      }
      return
    }

    const validation = this.checkDateValidation()

    if (!validation.valid) {
      if (this.uiContext) {
        this.uiContext.showAlertDialog({
          title: '日期不符合重复规则',
          message: validation.dueWarnings.join('\n'),
          autoCancel: true,
          confirm: {
            value: '我知道了',
            action: () => {
            }
          }
        })
      }
      return
    }

    this.isSaving = true

    const repeatConfig = new RepeatConfig(this.repeatType)

    if (this.repeatType === RepeatType.WEEKLY) {
      repeatConfig.dayOfWeek = this.dayOfWeek
    } else if (this.repeatType === RepeatType.MONTHLY) {
      repeatConfig.dueDayOfMonth = this.dueDayOfMonth
    } else if (this.repeatType === RepeatType.YEARLY) {
      repeatConfig.dueMonth = this.dueMonth
      repeatConfig.dueDayOfMonth = this.dueDayOfMonth
    }

    const todoToSave = new Todo(this.title, this.description, this.todo.status, undefined, repeatConfig)

    const dueDateTime = new Date(this.dueDate)

    dueDateTime.setHours(this.dueHour, this.dueMinute, 0, 0)
    todoToSave.dueDate = dueDateTime.getTime()

    todoToSave.repeatConfig = repeatConfig
    todoToSave.enableReminder = this.enableReminder

    if (!this.isNew) {
      todoToSave.id = this.todo.id
      todoToSave.createdAt = this.todo.createdAt
    }

    await DataService.getInstance().saveTodo(todoToSave)

    this.onSaved()
    this.onBack()
  }

  async confirmSave() {
    this.showConfirmDialog = false
    this.isSaving = true

    const repeatConfig = new RepeatConfig(this.repeatType)

    if (this.repeatType === RepeatType.WEEKLY) {
      repeatConfig.dayOfWeek = this.dayOfWeek
    } else if (this.repeatType === RepeatType.MONTHLY) {
      repeatConfig.dueDayOfMonth = this.dueDayOfMonth
    } else if (this.repeatType === RepeatType.YEARLY) {
      repeatConfig.dueMonth = this.dueMonth
      repeatConfig.dueDayOfMonth = this.dueDayOfMonth
    }

    const todoToSave = new Todo(this.title, this.description, this.todo.status, undefined, repeatConfig)

    const dueDateTime = new Date(this.dueDate)

    dueDateTime.setHours(this.dueHour, this.dueMinute, 0, 0)
    todoToSave.dueDate = dueDateTime.getTime()

    todoToSave.repeatConfig = repeatConfig
    todoToSave.enableReminder = this.enableReminder

    if (!this.isNew) {
      todoToSave.id = this.todo.id
      todoToSave.createdAt = this.todo.createdAt
    }

    await DataService.getInstance().saveTodo(todoToSave)

    this.onSaved()
    this.onBack()
  }

  async deleteTodo() {
    if (this.isNew || this.isDeleting) {
      return
    }

    if (this.uiContext) {
      this.uiContext.showAlertDialog({
        title: '删除待办',
        message: '确定要删除这条待办吗？删除后可在回收站中恢复。',
        autoCancel: true,
        buttons: [
          {
            value: '取消',
            action: () => {
            }
          },
          {
            value: '删除',
            style: DialogButtonStyle.HIGHLIGHT,
            action: async () => {
              this.isDeleting = true
              try {
                await DataService.getInstance().moveTodoToTrash(this.todo.id)
                this.onSaved()
              } catch (err) {
                let error = err as BusinessError
                console.error(`Failed to delete todo. Code: ${error.code}, message: ${error.message}`)
              } finally {
                this.isDeleting = false
                this.onBack()
              }
            }
          }
        ],
        cancel: () => {
        }
      })
    }
  }

  async handleReminderToggle() {
    try {
      const hasPermission = await DataService.getInstance().checkNotificationPermission()
      if (hasPermission) {
        return
      }
      const hostContext = this.uiContext?.getHostContext() as common.UIAbilityContext | undefined
      if (hostContext) {
        await notificationManager.requestEnableNotification(hostContext)
      }
    } catch (err) {
      let error = err as BusinessError;
      if (error.code === 1600004) {
        try {
          const hostContext = this.uiContext?.getHostContext() as common.UIAbilityContext | undefined
          if (hostContext) {
            await notificationManager.openNotificationSettings(hostContext);
          }
          const hasPermission = await DataService.getInstance().checkNotificationPermission()
          if (!hasPermission) {
            this.enableReminder = false
          }
          return
        } catch (settingsErr) {
          console.error(`Failed to open notification settings. Code: ${(settingsErr as BusinessError).code}`);
        }
      } else {
        console.error(`Failed to request notification permission. Code: ${error.code}, message: ${error.message}`)
      }
      this.enableReminder = false
    }
  }

  formatDate(date: Date): string {
    return DateTimeFormatter.formatInputDate(date)
  }

  getWeekdayText(date: Date): string {
    const names = ['周日', '周一', '周二', '周三', '周四', '周五', '周六']
    return names[date.getDay()]
  }

  build() {
    Column() {
      // 安全区域占位
      Blank()
        .height(48)

      Row() {
        Button() {
          Text('←')
            .fontSize(24)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
        }
        .type(ButtonType.Normal)
        .backgroundColor(ThemeManager.getInstance().colors.surface)
        .width(44)
        .height(44)
        .borderRadius(12)
        .onClick(() => {
          this.onBack()
        })

        Text(this.isNew ? '新建待办' : '编辑待办')
          .fontSize(20)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)

        if (!this.isNew) {
          Button('删除')
            .fontSize(16)
            .fontColor(this.isDeleting ? ThemeManager.getInstance().colors.textTertiary : ThemeManager.getInstance().colors.danger)
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .enabled(!this.isDeleting)
            .onClick(() => {
              this.deleteTodo()
            })
        }

        Button('保存')
          .fontSize(16)
          .fontColor(this.isSaving ? ThemeManager.getInstance().colors.textTertiary : ThemeManager.getInstance().colors.primary)
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .enabled(!this.isSaving)
          .onClick(() => {
            this.saveTodo()
          })
      }
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
      .height(56)
      .padding({ left: DeviceUtils.getListSidePadding(), right: DeviceUtils.getListSidePadding() })

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 8 }) {
            Text('标题')
              .fontSize(14)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .width('100%')
            TextInput({ text: this.title, placeholder: '输入待办标题（必填）' })
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
              .borderRadius(12)
              .padding(12)
              .maxLength(20)
              .showCounter(true)
              .onChange((value: string) => {
                this.title = value
              })
          }
          .width('100%')

          Column({ space: 8 }) {
            Text('描述')
              .fontSize(14)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .width('100%')
            TextArea({ text: this.description, placeholder: '输入待办描述' })
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
              .borderRadius(12)
              .padding(12)
              .height(100)
              .maxLength(50)
              .showCounter(true)
              .onChange((value: string) => {
                this.description = value
              })
          }
          .width('100%')

          Column({ space: 12 }) {
            Text('是否重复')
              .fontSize(14)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .width('100%')
            Row({ space: 12 }) {
              Button('不重复')
                .fontSize(15)
                .fontColor(this.isRepeating ? ThemeManager.getInstance().colors.textSecondary : ThemeManager.getInstance().colors.textOnPrimary)
                .backgroundColor(this.isRepeating ? ThemeManager.getInstance().colors.surfaceSoft : ThemeManager.getInstance().colors.primary)
                .borderRadius(12)
                .border({ width: 0 })
                .layoutWeight(1)
                .height(48)
                .onClick(() => {
                  this.isRepeating = false
                  this.repeatType = RepeatType.NONE
                })
              Button('重复')
                .fontSize(15)
                .fontColor(this.isRepeating ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
                .backgroundColor(this.isRepeating ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surfaceSoft)
                .borderRadius(12)
                .border({ width: 0 })
                .layoutWeight(1)
                .height(48)
                .onClick(() => {
                  this.isRepeating = true
                  if (this.repeatType === RepeatType.NONE) {
                    this.repeatType = RepeatType.DAILY
                  }
                })
            }
            .width('100%')
          }
          .width('100%')

          if (this.isRepeating) {
            Column({ space: 12 }) {
              Text('重复周期')
                .fontSize(14)
                .fontColor(ThemeManager.getInstance().colors.textSecondary)
                .width('100%')
              Column({ space: 12 }) {
                Row({ space: 12 }) {
                  Button('每天')
                    .fontSize(15)
                    .fontColor(this.repeatType === RepeatType.DAILY ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
                    .backgroundColor(this.repeatType === RepeatType.DAILY ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surfaceSoft)
                    .borderRadius(12)
                    .border({ width: 0 })
                    .layoutWeight(1)
                    .height(48)
                    .onClick(() => {
                      this.repeatType = RepeatType.DAILY
                    })
                  Button('每周')
                    .fontSize(15)
                    .fontColor(this.repeatType === RepeatType.WEEKLY ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
                    .backgroundColor(this.repeatType === RepeatType.WEEKLY ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surfaceSoft)
                    .borderRadius(12)
                    .border({ width: 0 })
                    .layoutWeight(1)
                    .height(48)
                    .onClick(() => {
                      this.repeatType = RepeatType.WEEKLY
                    })
                }
                .width('100%')
                Row({ space: 12 }) {
                  Button('每月')
                    .fontSize(15)
                    .fontColor(this.repeatType === RepeatType.MONTHLY ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
                    .backgroundColor(this.repeatType === RepeatType.MONTHLY ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surfaceSoft)
                    .borderRadius(12)
                    .border({ width: 0 })
                    .layoutWeight(1)
                    .height(48)
                    .onClick(() => {
                      this.repeatType = RepeatType.MONTHLY
                    })
                  Button('每年')
                    .fontSize(15)
                    .fontColor(this.repeatType === RepeatType.YEARLY ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
                    .backgroundColor(this.repeatType === RepeatType.YEARLY ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surfaceSoft)
                    .borderRadius(12)
                    .border({ width: 0 })
                    .layoutWeight(1)
                    .height(48)
                    .onClick(() => {
                      this.repeatType = RepeatType.YEARLY
                    })
                }
                .width('100%')
              }
              .width('100%')
            }
            .width('100%')

            if (this.repeatType === RepeatType.WEEKLY) {
              Column({ space: 8 }) {
                Text('选择星期')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.textSecondary)
                  .width('100%')
                Row() {
                  ForEach(['一', '二', '三', '四', '五', '六', '日'], (day: string, index: number) => {
                    Text(`周${day}`)
                      .fontSize(14)
                      .fontColor(this.dayOfWeek === index + 1 ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textTertiary)
                      .width(40)
                      .height(40)
                      .textAlign(TextAlign.Center)
                      .borderRadius(10)
                      .backgroundColor(this.dayOfWeek === index + 1 ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surface)
                      .onClick(() => {
                        this.dayOfWeek = index + 1
                      })
                  })
                }
                .width('100%')
                .justifyContent(FlexAlign.SpaceBetween)
                .padding(12)
                .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
                .borderRadius(14)
              }
              .width('100%')
            }

            if (this.repeatType === RepeatType.MONTHLY) {
              Column({ space: 16 }) {
                Column({ space: 12 }) {
                  Row() {
                    Text('📅')
                      .fontSize(20)
                      .margin({ right: 8 })
                    Text('时间')
                      .fontSize(16)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeManager.getInstance().colors.primary)
                  }
                  .width('100%')

                  Column({ space: 8 }) {
                    Text('选择日期')
                      .fontSize(14)
                      .fontColor(ThemeManager.getInstance().colors.textSecondary)
                      .width('100%')
                    GridRow({ columns: 7, gutter: 8 }) {
                      ForEach(this.getValidDaysForMonth(1),
                        (day: number) => {
                          GridCol() {
                            Text(`${day}`)
                              .fontSize(14)
                              .fontColor(this.dueDayOfMonth === day ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textPrimary)
                              .textAlign(TextAlign.Center)
                              .width('100%')
                              .height(40)
                              .borderRadius(10)
                              .backgroundColor(this.dueDayOfMonth === day ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surfaceSoft)
                              .onClick(() => {
                                this.dueDayOfMonth = day
                              })
                          }
                        })
                    }
                    .width('100%')
                    .padding(8)
                    .backgroundColor(ThemeManager.getInstance().colors.surface)
                    .borderRadius(12)
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(16)
                .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
                .borderRadius(14)
              }
              .width('100%')
            }

            if (this.repeatType === RepeatType.YEARLY) {
              Column({ space: 16 }) {
                Column({ space: 12 }) {
                  Row() {
                    Text('📅')
                      .fontSize(20)
                      .margin({ right: 8 })
                    Text('时间')
                      .fontSize(16)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeManager.getInstance().colors.primary)
                  }
                  .width('100%')

                  Column({ space: 8 }) {
                    Text('选择月份')
                      .fontSize(14)
                      .fontColor(ThemeManager.getInstance().colors.textSecondary)
                      .width('100%')
                    GridRow({ columns: 4, gutter: 8 }) {
                      ForEach([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
                        (month: number) => {
                          GridCol() {
                            Text(`${month}月`)
                              .fontSize(14)
                              .fontColor(this.dueMonth === month ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textPrimary)
                              .textAlign(TextAlign.Center)
                              .width('100%')
                              .height(40)
                              .borderRadius(10)
                              .backgroundColor(this.dueMonth === month ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surfaceSoft)
                              .onClick(() => {
                                this.dueMonth = month
                              })
                          }
                        })
                    }
                    .width('100%')
                    .padding(8)
                    .backgroundColor(ThemeManager.getInstance().colors.surface)
                    .borderRadius(12)

                    Text('选择日期')
                      .fontSize(14)
                      .fontColor(ThemeManager.getInstance().colors.textSecondary)
                      .width('100%')
                    GridRow({ columns: 7, gutter: 8 }) {
                      ForEach(this.getValidDaysForMonth(this.dueMonth),
                        (day: number) => {
                          GridCol() {
                            Text(`${day}`)
                              .fontSize(14)
                              .fontColor(this.dueDayOfMonth === day ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textPrimary)
                              .textAlign(TextAlign.Center)
                              .width('100%')
                              .height(40)
                              .borderRadius(10)
                              .backgroundColor(this.dueDayOfMonth === day ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surfaceSoft)
                              .onClick(() => {
                                this.dueDayOfMonth = day
                              })
                          }
                        })
                    }
                    .width('100%')
                    .padding(8)
                    .backgroundColor(ThemeManager.getInstance().colors.surface)
                    .borderRadius(12)
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(16)
                .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
                .borderRadius(14)
              }
              .width('100%')
            }
          }

          Column({ space: 12 }) {
              Text(this.isRepeating ? '起始时间' : '时间')
                .fontSize(14)
                .fontColor(ThemeManager.getInstance().colors.textSecondary)
                .width('100%')
              Row() {
                Text(`${this.formatDate(this.dueDate)}  ${this.getWeekdayText(this.dueDate)}`)
                  .fontSize(16)
                  .fontColor(ThemeManager.getInstance().colors.textPrimary)
                Blank()
                Text('选择日期')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.primary)
              }
              .width('100%')
              .height(48)
              .padding({ left: 16, right: 16 })
              .backgroundColor(ThemeManager.getInstance().colors.surface)
              .border({ width: 1, color: ThemeManager.getInstance().colors.border })
              .borderRadius(12)
              .onClick(() => {
                this.showDueDatePickerDialog()
              })
              Row() {
                Text(`${String(this.dueHour).padStart(2, '0')}:${String(this.dueMinute).padStart(2, '0')}`)
                  .fontSize(16)
                  .fontColor(ThemeManager.getInstance().colors.textPrimary)
                Blank()
                Text('选择时间')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.primary)
              }
              .width('100%')
              .height(48)
              .padding({ left: 16, right: 16 })
              .backgroundColor(ThemeManager.getInstance().colors.surface)
              .border({ width: 1, color: ThemeManager.getInstance().colors.border })
              .borderRadius(12)
              .onClick(() => {
                this.showDueTimePickerDialog()
              })
            }
          .width('100%')

          // 提醒开关
          Column({ space: 8 }) {
            Row() {
              Text('提醒')
                .fontSize(14)
                .fontColor(ThemeManager.getInstance().colors.textSecondary)
              Blank()
              Toggle({ type: ToggleType.Switch, isOn: this.enableReminder })
                .onChange((value: boolean) => {
                  this.enableReminder = value
                  if (value) {
                    this.handleReminderToggle()
                  }
                })
            }
            .width('100%')
          }
          .width('100%')
        }
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
        .padding({ left: DeviceUtils.getPageSidePadding(), right: DeviceUtils.getPageSidePadding(), top: 16, bottom: 24 })
      }
      .layoutWeight(1)
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
      .backgroundColor(ThemeManager.getInstance().colors.bg)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .bindSheet(this.showToast, this.buildToastSheet(), {
      height: 60,
      dragBar: false,
      onDisappear: () => {
        this.showToast = false
      }
    })
    .bindSheet(this.showWarning, this.buildWarningSheet(), {
      height: 200,
      dragBar: true,
      onDisappear: () => {
        this.showWarning = false
      }
    })
    .bindSheet(this.showConfirmDialog, this.buildConfirmDialogSheet(), {
      height: 300,
      dragBar: true,
      onDisappear: () => {
        this.showConfirmDialog = false
      }
    })
    .bindSheet(this.showDueTimePicker, this.buildDueTimePickerSheet(), {
      height: 300,
      dragBar: true,
      onDisappear: () => {
        this.showDueTimePicker = false
      }
    })
  }

  showDueDatePickerDialog() {
    // 使用日历选择器（可直接看到星期几），替代易误触的轮盘选择
    CalendarPickerDialog.show({
      selected: this.dueDate,
      onAccept: (value: Date) => {
        this.dueDate = value
      }
    })
  }

  showDueTimePickerDialog() {
    this.showDueTimePicker = true
  }

  @Builder
  buildToastSheet() {
    Column() {
      Text(this.toastMessage)
        .fontSize(16)
        .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(ThemeManager.getInstance().colors.toastBg)
    .borderRadius(4)
  }

  @Builder
  buildWarningSheet() {
    Column() {
      Text('警告')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeManager.getInstance().colors.danger)
        .margin({ bottom: 16 })
      Text(this.warningMessage)
        .fontSize(14)
        .fontColor(ThemeManager.getInstance().colors.textSecondary)
        .textAlign(TextAlign.Center)
      Button('我知道了')
        .fontSize(16)
        .fontColor(ThemeManager.getInstance().colors.primary)
        .type(ButtonType.Normal)
        .backgroundColor(Color.Transparent)
        .margin({ top: 24 })
        .onClick(() => {
          this.showWarning = false
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(24)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .borderRadius(16)
  }

  @Builder
  buildConfirmDialogSheet() {
    Column() {
      Text(this.warningTitle)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
        .margin({ bottom: 16 })
      Text(this.confirmMessage)
        .fontSize(14)
        .fontColor(ThemeManager.getInstance().colors.textSecondary)
        .textAlign(TextAlign.Start)
        .lineHeight(20)
        .layoutWeight(1)
      Row() {
        Button('取消')
          .fontSize(16)
          .fontColor(ThemeManager.getInstance().colors.primary)
          .type(ButtonType.Normal)
          .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
          .borderRadius(12)
          .layoutWeight(1)
          .height(48)
          .onClick(() => {
            this.showConfirmDialog = false
          })
        Button('确定')
          .fontSize(16)
          .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
          .type(ButtonType.Normal)
          .backgroundColor(ThemeManager.getInstance().colors.primary)
          .borderRadius(12)
          .layoutWeight(1)
          .height(48)
          .margin({ left: 12 })
          .onClick(() => {
            this.confirmSave()
          })
      }
      .width('100%')
      .margin({ top: 24 })
    }
    .width('100%')
    .height('100%')
    .padding(24)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .borderRadius(16)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  buildDueTimePickerSheet() {
    Column() {
      Text('选择时间')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
        .margin({ bottom: 20 })

      TimePicker({
        selected: new Date(0, 0, 0, this.dueHour, this.dueMinute),
        format: TimePickerFormat.HOUR_MINUTE
      })
        .useMilitaryTime(true)
        .width('100%')
        .layoutWeight(1)
        .onChange((value: TimePickerResult) => {
          this.dueHour = value.hour
          this.dueMinute = value.minute
        })

      Button('确定')
        .fontSize(16)
        .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
        .type(ButtonType.Normal)
        .backgroundColor(ThemeManager.getInstance().colors.primary)
        .borderRadius(12)
        .width('100%')
        .height(48)
        .margin({ top: 20 })
        .onClick(() => {
          this.showDueTimePicker = false
        })
    }
    .width('100%')
    .height('100%')
    .padding(24)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .borderRadius(16)
  }

}
