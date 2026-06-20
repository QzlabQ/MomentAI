import { NoteEditView } from '../components/NoteEditView'
import { KeyboardAvoidMode } from '@kit.ArkUI'

@Entry
@ComponentV2
struct NoteEdit {
  @Local noteId: string = ''
  @Local isPreviewMode: boolean = false
  private uiContext: UIContext | null = null

  onPageShow() {
    this.uiContext = this.getUIContext()
    if (this.uiContext) {
      this.uiContext.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
    }
    const params = this.uiContext?.getRouter().getParams() as Record<string, Object>
    if (params) {
      this.noteId = (params['noteId'] as string) || ''
      this.isPreviewMode = (params['isPreview'] as boolean) || false
    }
  }

  build() {
    Column() {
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
    .width('100%')
    .height('100%')
  }
}
