import { NoteEditView } from '../components/NoteEditView'
import { KeyboardAvoidMode } from '@kit.ArkUI'

@Entry
@ComponentV2
struct NoteEdit {
  @Local noteId: string = ''
  @Local isPreviewMode: boolean = false
  @Local paramsLoaded: boolean = false
  private uiContext: UIContext | null = null

  aboutToAppear() {
    this.uiContext = this.getUIContext()
    if (this.uiContext) {
      this.uiContext.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
    }
    this.loadRouteParams()
  }

  onPageShow() {
    this.uiContext = this.getUIContext()
    if (this.uiContext) {
      this.uiContext.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
    }
    this.loadRouteParams()
  }

  loadRouteParams(): void {
    const params = this.uiContext?.getRouter().getParams() as Record<string, Object>
    if (params) {
      this.noteId = (params['noteId'] as string) || ''
      this.isPreviewMode = (params['isPreview'] as boolean) || false
    }
    this.paramsLoaded = true
  }

  build() {
    Column() {
      if (this.paramsLoaded) {
        NoteEditView({
          noteId: this.noteId,
          isPreviewMode: this.isPreviewMode,
          onBack: () => {
            if (this.uiContext) {
              this.uiContext.getRouter().back()
            }
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
