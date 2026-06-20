import { TodoEditView } from '../components/TodoEditView'

@Entry
@ComponentV2
struct TodoEdit {
  @Local todoId: string = ''
  private uiContext: UIContext | null = null

  onPageShow() {
    this.uiContext = this.getUIContext()
    const params = this.uiContext?.getRouter().getParams() as Record<string, Object>
    if (params && params['todoId']) {
      this.todoId = params['todoId'] as string
    }
  }

  build() {
    Column() {
      TodoEditView({
        todoId: this.todoId,
        onBack: () => {
          if (this.uiContext) {
            this.uiContext.getRouter().back()
          }
        }
      })
    }
    .width('100%')
    .height('100%')
  }
}
