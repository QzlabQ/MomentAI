import { Todo, TodoStatus } from '../models/Note'
import { DataService } from '../services/DataService'
import { DateTimeFormatter } from '../utils/DateTimeFormatter'
import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'

@Entry
@ComponentV2
struct CompletedTodos {
  @Local todos: Todo[] = []
  @Local isLoading: boolean = true
  @Local restoringTodoId: string = ''
  private uiContext: UIContext | null = null

  async onPageShow() {
    this.uiContext = this.getUIContext()
    await this.loadCompletedTodos()
  }

  async loadCompletedTodos(): Promise<void> {
    this.isLoading = true
    const allTodos = await DataService.getInstance().getTodos()
    this.todos = allTodos.filter(todo => todo.status === TodoStatus.COMPLETED)
    this.isLoading = false
  }

  restoreTodo(todo: Todo): void {
    if (this.restoringTodoId !== '') {
      return
    }

    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseInOut }, () => {
      this.restoringTodoId = todo.id
    })

    setTimeout(() => {
      this.todos = this.todos.filter(item => item.id !== todo.id)
      this.restoringTodoId = ''
      DataService.getInstance().updateTodoStatus(todo.id, TodoStatus.PENDING)
    }, 260)
  }

  formatDate(timestamp: number): string {
    return DateTimeFormatter.formatFullDateTime(new Date(timestamp))
  }

  @Builder
  CompletedIcon(isRestoring: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      Circle()
        .width(24)
        .height(24)
        .fill(ThemeManager.getInstance().colors.success)

      Polyline({ width: 14, height: 10 })
        .points([[1.5, 5.2], [5.5, 8.8], [12.8, 1.4]])
        .fillOpacity(0)
        .stroke(ThemeManager.getInstance().colors.textOnPrimary)
        .strokeWidth(2.6)
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .width(14)
        .height(10)
        .translate({ x: 0, y: 0.5 })
    }
    .width(24)
    .height(24)
    .scale({ x: isRestoring ? 0.2 : 1, y: isRestoring ? 0.2 : 1 })
    .opacity(isRestoring ? 0 : 1)
    .animation({ duration: 220, curve: Curve.EaseInOut })
  }

  @Builder
  EmptyState() {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(76)
          .height(76)
          .fill(ThemeManager.getInstance().colors.successSoft)
        this.CompletedIcon(false)
      }
      .width(76)
      .height(76)
      .margin({ bottom: 18 })

      Text('暂无已完成待办')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)

      Text('完成待办后，它会自动出现在这里')
        .fontSize(14)
        .fontColor(ThemeManager.getInstance().colors.textSecondary)
        .margin({ top: 6 })
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 24, right: 24 })
  }

  @Builder
  TodoCard(todo: Todo) {
    Row() {
      Button() {
        this.CompletedIcon(this.restoringTodoId === todo.id)
      }
      .type(ButtonType.Normal)
      .width(40)
      .height(40)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .onClick(() => {
        this.restoreTodo(todo)
      })

      Column() {
        Row() {
          Text(todo.title)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .decoration({ type: TextDecorationType.LineThrough, color: ThemeManager.getInstance().colors.textTertiary })
            .layoutWeight(1)

          Text('已完成')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeManager.getInstance().colors.success)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(ThemeManager.getInstance().colors.successSoft)
            .borderRadius(8)
            .margin({ left: 10 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (todo.description) {
          Text(todo.description)
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 6 })
            .decoration({ type: TextDecorationType.LineThrough, color: ThemeManager.getInstance().colors.textTertiary })
        }

        Text(`完成于 ${this.formatDate(todo.updatedAt)}`)
          .fontSize(12)
          .fontColor(ThemeManager.getInstance().colors.textTertiary)
          .width('100%')
          .margin({ top: 8 })
      }
      .layoutWeight(1)
      .padding({ left: 8 })
      .onClick(() => {
        this.getUIContext().getRouter().pushUrl({
          url: 'pages/TodoEdit',
          params: { todoId: todo.id }
        }).catch(() => {
          // TODO: Implement error handling.
        })
      })
    }
    .width('100%')
    .padding({ left: 12, right: 16, top: 14, bottom: 14 })
    .backgroundColor(ThemeManager.getInstance().colors.surface)
    .borderRadius(14)
    .border({ width: 1, color: ThemeManager.getInstance().colors.border })
    .margin({ bottom: 10 })
    .opacity(this.restoringTodoId === todo.id ? 0.32 : 1)
    .scale({ x: this.restoringTodoId === todo.id ? 0.98 : 1, y: this.restoringTodoId === todo.id ? 0.98 : 1 })
    .animation({ duration: 220, curve: Curve.EaseInOut })
  }

  build() {
    Column() {
      Blank()
        .height(60)

      Row() {
        Button() {
          Image($r('app.media.return'))
            .width(22)
            .height(22)
        }
        .type(ButtonType.Normal)
        .backgroundColor(Color.Transparent)
        .width(42)
        .height(42)
        .padding(0)
        .onClick(() => {
          if (this.uiContext) {
            this.uiContext.getRouter().back()
          }
        })

        Column() {
          Text('已完成')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .width('100%')

          Text(`${this.todos.length} 条已完成待办`)
            .fontSize(13)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .width('100%')
            .margin({ top: 3 })
        }
        .layoutWeight(1)
        .padding({ left: 14 })
      }
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
      .padding({ left: DeviceUtils.getPageSidePadding(), right: DeviceUtils.getPageSidePadding(), bottom: 18 })
      .alignItems(VerticalAlign.Center)

      if (this.isLoading) {
        Column() {
          LoadingProgress()
            .width(42)
            .height(42)
            .color(ThemeManager.getInstance().colors.primary)
          Text('加载中...')
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .margin({ top: 12 })
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.todos.length === 0) {
        this.EmptyState()
      } else {
        List({ space: 0 }) {
          ForEach(this.todos, (todo: Todo) => {
            ListItem() {
              this.TodoCard(todo)
            }
            .backgroundColor(Color.Transparent)
          }, (todo: Todo) => `${todo.id}_${todo.updatedAt}`)
        }
        .layoutWeight(1)
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
        .padding({ left: DeviceUtils.getListSidePadding(), right: DeviceUtils.getListSidePadding() })
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
