import { Note } from '../models/Note'
import { DataService } from '../services/DataService'
import { AIService } from '../services/AIService'
import { BusinessError } from '@kit.BasicServicesKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { KeyboardAvoidMode } from '@kit.ArkUI'
import { pasteboard } from '@kit.BasicServicesKit'
import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'
import { MarkdownRenderer } from './MarkdownRenderer'
import { VoiceDictationResult, VoiceDictationService } from '../services/voice/VoiceDictationService'
import { VoiceTextRange, insertTextAtRange } from '../services/voice/VoiceTextUtils'
import { VoiceDictationState } from '../services/voice/VoiceRecognitionTypes'
import { OrganizationResult, OrganizationTemplateId } from '../models/RecordingOrganization'
import {
  NOTE_BACKGROUND_PRESETS,
  NoteBackgroundDescriptor,
  NoteBackgroundPreset,
  buildImageBackgroundValue,
  buildPresetBackgroundValue,
  isPresetSelected,
  parseNoteBackground
} from '../models/NoteBackground'
import {
  buildRecordingSourceBlock,
  parseRecordingSourceBlock,
  RecordingOrganizer,
  RecordingSourceLink,
  stripRecordingSourceBlock
} from '../services/recording/RecordingOrganizer'
import { OrganizationHistoryStore } from '../services/recording/organize/OrganizationHistoryStore'
import { RecordingOrganizeService } from '../services/recording/organize/RecordingOrganizeService'
import { RECORDING_UI_TEXT } from '../services/recording/RecordingUiText'
import { RecordingOrganizationSheet } from './recording/RecordingOrganizationSheet'

@ComponentV2
export struct NoteEditView {
  @Require @Param noteId: string = ''
  @Require @Param isPreviewMode: boolean = false
  // 大屏分屏相关
  @Param showSplitButton: boolean = false
  @Param isSplitActive: boolean = false
  @Param compactTop: boolean = false
  // 只读模式（用于分屏下方与上方为同一条笔记时，禁止编辑）
  @Param readOnly: boolean = false
  // 弹出键盘时是否覆盖而不顶起内容（分屏上方为 true）
  @Param keyboardOverlay: boolean = false
  @Event onToggleSplit: () => void = () => {}
  @Event onBack: () => void = () => {}
  @Event onSaved: () => void = () => {}

  @Local note: Note = new Note()
  @Local isNew: boolean = true
  @Local isPreview: boolean = false
  @Local title: string = ''
  @Local content: string = ''
  @Local images: string[] = []
  @Local tags: string[] = []
  @Local showToast: boolean = false
  @Local toastMessage: string = ''
  @Local isSaving: boolean = false
  @Local showTagManager: boolean = false
  @Local newTagName: string = ''
  @Local showAddTagInput: boolean = false

  @Local todoTexts: string[] = []
  @Local todoChecked: boolean[] = []
  private uiContext: UIContext | null = null
  private saveTimer: number = -1
  private originalTitle: string = ''
  private originalContent: string = ''
  private originalImages: string[] = []
  private originalTags: string[] = []
  private originalTodoTexts: string[] = []
  private originalTodoChecked: boolean[] = []
  @Local predefinedTags: string[] = []
  @Local showMenu: boolean = false
  @Local showAIMenu: boolean = false
  @Local showTagConfirmation: boolean = false
  @Local suggestedTags: string[] = []
  @Local selectedTagsToAdd: boolean[] = []
  @Local isAIAnalyzing: boolean = false
  @Local hasTriedGenerateTags: boolean = false
  @Local showTextAnalysis: boolean = false
  @Local textToAnalyze: string = ''
  @Local analysisResult: string = ''
  @Local analysisMode: 'summarize' | 'polish' | 'expand' = 'summarize'
  @Local isAnalyzing: boolean = false
  @Local polishRequirement: string = ''
  @Local expandRequirement: string = ''
  @Local showTodoGeneration: boolean = false
  @Local suggestedTodos: string[] = []
  @Local selectedTodosToAdd: boolean[] = []
  @Local isGeneratingTodos: boolean = false
  @Local hasTriedGenerateTodos: boolean = false
  @Local isRecordingSourceOrganizing: boolean = false
  @Local showRecordingSourceOrganizeSheet: boolean = false
  @Local sourceOrganizeTemplateId: OrganizationTemplateId = 'ideaDigest'
  @Local sourceOrganizeResult: OrganizationResult | null = null
  @Local sourceOrganizeDraftTitle: string = ''
  @Local sourceOrganizeSelectedTodoIds: string[] = []
  @Local showVoiceDictation: boolean = false
  @Local voiceState: VoiceDictationState = 'idle'
  @Local voiceTranscript: string = ''
  @Local voiceDetectedTodoCommand: boolean = false
  @Local voiceTodoItems: string[] = []
  @Local voiceActionLoading: boolean = false
  @Local voiceErrorMessage: string = ''

  @Local showImageViewer: boolean = false
  @Local selectedImageUri: string = ''
  @Local isFavorite: boolean = false
  @Local isMarkdownPreview: boolean = false
  @Local noteBackground: string = ''
  @Local showBackgroundPicker: boolean = false
  @Local sourceRecordingId: string = ''
  @Local sourceRecordingTitle: string = ''
  private contentController: TextAreaController = new TextAreaController()
  private voiceDictationService: VoiceDictationService = new VoiceDictationService()
  private voiceDictationResult: VoiceDictationResult | null = null
  private organizeHistoryStore: OrganizationHistoryStore = new OrganizationHistoryStore()

  async aboutToAppear() {
    this.uiContext = this.getUIContext()
    // 根据所在窗口设置键盘避让模式
    this.applyKeyboardAvoidMode()

    // 从 DataService 加载标签
    this.predefinedTags = await DataService.getInstance().getAllTags()
    const hostContext = this.uiContext?.getHostContext()
    if (hostContext) {
      await this.organizeHistoryStore.init(hostContext)
    }

    await this.loadNote()

    // 如果新笔记，自动聚焦到内容输入框
    if (this.isNew && this.uiContext && !this.isPreview) {
      this.uiContext.getFocusController().requestFocus('contentInput')
    }
  }

  /**
   * 分屏下方分栏切换笔记时，noteId 会变化但组件不会重建，
   * 此处监听 noteId 变化：先保存旧笔记，再加载新笔记。
   */
  /**
   * 设置键盘避让模式。
   * keyboardOverlay 为 true（分屏上方）时用 NONE：键盘覆盖内容、不顶起；
   * 否则用 RESIZE：内容被顶起以保证光标可见。
   */
  applyKeyboardAvoidMode() {
    if (this.uiContext) {
      this.uiContext.setKeyboardAvoidMode(
        this.keyboardOverlay ? KeyboardAvoidMode.NONE : KeyboardAvoidMode.RESIZE
      )
    }
  }

  @Monitor('noteId', 'readOnly')
  async onNoteIdChanged(monitor: IMonitor) {
    if (!this.isPreview) {
      if (this.saveTimer !== -1) {
        clearTimeout(this.saveTimer)
      }
      await this.saveNote()
    }
    await this.loadNote()
  }

  /** 根据 noteId 加载笔记内容 */
  async loadNote() {
    // 只读：回收站预览，或分屏下方与上方为同一条笔记
    this.isPreview = this.isPreviewMode || this.readOnly

    if (this.noteId) {
      const noteId = this.noteId

      // 数据来源仅由 isPreviewMode 决定（回收站预览读回收站，其余读正常笔记）
      let foundNote: Note | undefined
      if (!this.isPreviewMode) {
        const notes = await DataService.getInstance().getNotes()
        foundNote = notes.find(n => n.id === noteId)
      } else {
        const trashedNotes = await DataService.getInstance().getTrashedNotes()
        foundNote = trashedNotes.find(n => n.id === noteId)
      }

      if (foundNote) {
        this.note = foundNote
        this.isNew = false
        this.title = this.note.title
        this.content = this.applySourceRecordingLink(this.note.content)
        await this.restoreSourceRecordingLinkFromRepository(this.note.id)
        this.images = [...(this.note.images || [])]
        this.tags = [...(this.note.tags || [])]
        this.isFavorite = this.note.isFavorite || false
        this.noteBackground = this.note.background || ''

        const todoLines = this.content.split('\n').filter(line => line.startsWith('[ ]') || line.startsWith('[x]'))
        this.todoTexts = todoLines.map(line => line.substring(3).trim())
        this.todoChecked = todoLines.map(line => line.startsWith('[x]'))

        this.content = this.content.split('\n').filter(line => !line.startsWith('[ ]') && !line.startsWith('[x]')).join('\n')

        // 保存原始内容用于比较
        this.originalTitle = this.title
        this.originalContent = this.content
        this.originalImages = [...this.images]
        this.originalTags = [...this.tags]
        this.originalTodoTexts = [...this.todoTexts]
        this.originalTodoChecked = [...this.todoChecked]
      }
    } else {
      this.note = new Note()
      this.isNew = true
      this.isPreview = false
      this.title = ''
      this.content = ''
      this.images = []
      this.tags = []
      this.todoTexts = []
      this.todoChecked = []
      this.isFavorite = false
      this.noteBackground = ''
      this.sourceRecordingId = ''
      this.sourceRecordingTitle = ''

    }
  }

  async aboutToDisappear() {
    // 页面消失前立即保存笔记（仅在非预览模式下）
    if (!this.isPreview) {
      if (this.saveTimer !== -1) {
        clearTimeout(this.saveTimer)
      }
      await this.saveNote()
    }
    if (this.showVoiceDictation) {
      await this.voiceDictationService.cancel()
      this.showVoiceDictation = false
      this.voiceState = 'idle'
      this.resetVoiceDictationState()
    }
  }

  onBackPress(): boolean {
    if (this.showImageViewer) {
      this.showImageViewer = false
      return true
    }
    if (this.showVoiceDictation) {
      void this.closeVoiceDictationSheet()
      return true
    }
    return false
  }

  checkIsModified(): boolean {
    if (this.isNew) {
      return true
    }

    if (this.title !== this.originalTitle) {
      return true
    }

    if (this.content !== this.originalContent) {
      return true
    }

    // 比较图片数组
    if (this.images.length !== this.originalImages.length) {
      return true
    }
    for (let i = 0; i < this.images.length; i++) {
      if (this.images[i] !== this.originalImages[i]) {
        return true
      }
    }

    // 比较标签数组
    if (this.tags.length !== this.originalTags.length) {
      return true
    }
    for (let i = 0; i < this.tags.length; i++) {
      if (this.tags[i] !== this.originalTags[i]) {
        return true
      }
    }

    // 比较待办文本数组
    if (this.todoTexts.length !== this.originalTodoTexts.length) {
      return true
    }
    for (let i = 0; i < this.todoTexts.length; i++) {
      if (this.todoTexts[i] !== this.originalTodoTexts[i]) {
        return true
      }
    }

    // 比较待办状态数组
    if (this.todoChecked.length !== this.originalTodoChecked.length) {
      return true
    }
    for (let i = 0; i < this.todoChecked.length; i++) {
      if (this.todoChecked[i] !== this.originalTodoChecked[i]) {
        return true
      }
    }

    return false
  }

  debounceSave() {
    if (this.saveTimer !== -1) {
      clearTimeout(this.saveTimer)
    }
    this.saveTimer = setTimeout(() => {
      this.saveNote()
    }, 1000)
  }

  showToastMessage(message: string, duration: number = 2000) {
    this.toastMessage = message
    this.showToast = true
    setTimeout(() => {
      this.showToast = false
    }, duration)
  }

  async saveNote() {
    if (this.isSaving) {
      return
    }

    // 检查是否有修改，没有修改则直接返回
    if (!this.isNew && !this.checkIsModified()) {
      return
    }

    // 如果是新笔记且标题和内容都为空，则不保存
    if (this.isNew && !this.title.trim() && !this.content.trim()) {
      return
    }

    // 如果是已有笔记且标题和内容都被清空，则移入回收站（保留原始内容）
    if (!this.isNew && !this.title.trim() && !this.content.trim()) {
      await DataService.getInstance().moveNoteToTrash(this.note.id)
      this.onSaved()
      return
    }

    this.isSaving = true

    const contentLines = this.content.split('\n').filter(line => !line.startsWith('[ ]') && !line.startsWith('[x]'))
    const todoContent = this.todoTexts
      .filter((text, i) => text.trim())
      .map((text, i) => `${this.todoChecked[i] ? '[x]' : '[ ]'} ${text}`)
      .join('\n')

    const finalContent = this.buildPersistedContent(
      [...contentLines, todoContent].filter(Boolean).join('\n')
    )

    const noteToSave = new Note(this.title, finalContent, [...this.images], [...this.tags])
    noteToSave.background = this.noteBackground
    if (!this.isNew) {
      noteToSave.id = this.note.id
      noteToSave.createdAt = this.note.createdAt
      noteToSave.isFavorite = this.isFavorite
    } else {
      this.isNew = false
      this.note = noteToSave
    }

    await DataService.getInstance().saveNote(noteToSave)

    // 保存成功后，更新原始内容，避免重复保存
    if (!this.isNew) {
      this.originalTitle = this.title
      this.originalContent = this.content
      this.originalImages = [...this.images]
      this.originalTags = [...this.tags]
      this.originalTodoTexts = [...this.todoTexts]
      this.originalTodoChecked = [...this.todoChecked]
    }

    this.isSaving = false
    this.onSaved()
  }

  toggleTag(tag: string): void {
    const index = this.tags.findIndex(t => t === tag)
    if (index === -1) {
      this.tags = [...this.tags, tag]
    } else {
      const newTags = [...this.tags]
      newTags.splice(index, 1)
      this.tags = newTags
    }
    this.debounceSave()
  }

  async addNewTag(tagName: string): Promise<void> {
    const trimmedTag = tagName.trim()
    if (!trimmedTag) {
      return
    }
    if (trimmedTag.length > 20) {
      this.showToastMessage('标签长度不能超过20个字符')
      return
    }
    if (this.tags.includes(trimmedTag)) {
      return
    }
    this.tags = [...this.tags, trimmedTag]
    // 确保新标签添加到 DataService 的标签列表中
    await DataService.getInstance().addTag(trimmedTag)
    // 重新加载标签列表
    this.predefinedTags = await DataService.getInstance().getAllTags()
    this.newTagName = ''
    this.showAddTagInput = false
    this.debounceSave()
  }

  removeTag(index: number): void {
    const newTags = [...this.tags]
    newTags.splice(index, 1)
    this.tags = newTags
    this.debounceSave()
  }

  async deleteNote() {
    if (!this.isNew) {
      await DataService.getInstance().moveNoteToTrash(this.note.id)
      this.onSaved()
      this.toastMessage = '笔记已移入回收站'
      this.showToast = true
      setTimeout(() => {
        this.onBack()
      }, 1000)
    }
  }

  async toggleFavorite() {
    if (this.isNew) {
      return
    }
    this.isFavorite = !this.isFavorite
    this.note.isFavorite = this.isFavorite
    await DataService.getInstance().setNoteFavorite(this.note.id, this.isFavorite)
    this.showToastMessage(this.isFavorite ? '已加入收藏夹' : '已取消收藏')
  }

  private async applyBackground(value: string): Promise<void> {
    this.noteBackground = value
    if (!this.isNew) {
      this.note.background = value
      await DataService.getInstance().setNoteBackground(this.note.id, value)
    } else {
      this.debounceSave()
    }
  }

  private selectPresetBackground(id: string): void {
    void this.applyBackground(buildPresetBackgroundValue(id))
  }

  private clearBackground(): void {
    void this.applyBackground('')
  }

  private async selectCustomBackgroundImage(): Promise<void> {
    try {
      const photoSelectOptions = new photoAccessHelper.PhotoSelectOptions()
      photoSelectOptions.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
      photoSelectOptions.maxSelectNumber = 1

      const photoPicker = new photoAccessHelper.PhotoViewPicker()
      const photoSelectResult = await photoPicker.select(photoSelectOptions)

      if (photoSelectResult && photoSelectResult.photoUris && photoSelectResult.photoUris.length > 0) {
        await this.applyBackground(buildImageBackgroundValue(photoSelectResult.photoUris[0]))
      }
    } catch (err) {
      const error = err as BusinessError
      if (error.code !== 201) {
        this.showToastMessage('选择背景图片失败')
      }
    }
  }

  addTodoItem(): void {
    this.todoTexts = [...this.todoTexts, '']
    this.todoChecked = [...this.todoChecked, false]
    this.debounceSave()
  }

  updateTodoItem(index: number, text: string): void {
    const newTexts = [...this.todoTexts]
    newTexts[index] = text
    this.todoTexts = newTexts
    this.debounceSave()
  }

  toggleTodoItem(index: number): void {
    const newChecked = [...this.todoChecked]
    newChecked[index] = !newChecked[index]
    this.todoChecked = newChecked
    this.debounceSave()
  }

  removeTodoItem(index: number): void {
    const newTexts = [...this.todoTexts]
    newTexts.splice(index, 1)
    this.todoTexts = newTexts
    const newChecked = [...this.todoChecked]
    newChecked.splice(index, 1)
    this.todoChecked = newChecked
    this.debounceSave()
  }

  async selectImages() {
    try {
      const photoSelectOptions = new photoAccessHelper.PhotoSelectOptions()
      photoSelectOptions.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
      photoSelectOptions.maxSelectNumber = 9 - this.images.length

      const photoPicker = new photoAccessHelper.PhotoViewPicker()
      const photoSelectResult = await photoPicker.select(photoSelectOptions)

      if (photoSelectResult && photoSelectResult.photoUris && photoSelectResult.photoUris.length > 0) {
        const newImages = [...this.images, ...photoSelectResult.photoUris]
        this.images = newImages
        this.debounceSave()
      }
    } catch (err) {
      const error = err as BusinessError
      if (error.code !== 201) {
        this.showToastMessage('选择图片失败')
      }
    }
  }

  removeImage(index: number) {
    const newImages = [...this.images]
    newImages.splice(index, 1)
    this.images = newImages
    this.debounceSave()
  }

  private resetVoiceDictationState(): void {
    this.voiceDictationResult = null
    this.voiceTranscript = ''
    this.voiceDetectedTodoCommand = false
    this.voiceTodoItems = []
    this.voiceErrorMessage = ''
    this.voiceActionLoading = false
  }

  private getVoiceSelectionRange(): VoiceTextRange {
    const selection = this.contentController.getSelection()
    if (selection) {
      const start: number = selection.start ?? this.content.length
      const end: number = selection.end ?? this.content.length
      return {
        start,
        end
      }
    }

    return {
      start: this.content.length,
      end: this.content.length
    }
  }

  private insertVoiceTextAtCaret(text: string): void {
    const selection = this.getVoiceSelectionRange()
    const normalizedStart = Math.min(selection.start, selection.end)
    const normalizedEnd = Math.max(selection.start, selection.end)
    const result = insertTextAtRange(this.content, selection, text)

    if (normalizedStart !== normalizedEnd) {
      this.contentController.deleteText({ start: normalizedStart, end: normalizedEnd })
    }
    this.contentController.addText(text, { offset: normalizedStart })

    this.content = result.text
    this.debounceSave()
  }

  private applySourceRecordingLink(content: string): string {
    const sourceLink: RecordingSourceLink | null = parseRecordingSourceBlock(content)
    if (sourceLink === null) {
      this.sourceRecordingId = ''
      this.sourceRecordingTitle = ''
      return content
    }

    this.sourceRecordingId = sourceLink.recordingId
    this.sourceRecordingTitle = sourceLink.recordingTitle
    return stripRecordingSourceBlock(content)
  }

  private async restoreSourceRecordingLinkFromRepository(noteId: string): Promise<void> {
    if (noteId.trim().length === 0 || this.sourceRecordingId.length > 0) {
      return
    }

    const repository = DataService.getInstance().getRecordingRepository()
    const recordingIds: string[] = await repository.listRecordingIdsForNote(noteId)
    if (recordingIds.length === 0) {
      return
    }

    this.sourceRecordingId = recordingIds[0]
    const recording = await repository.getRecording(this.sourceRecordingId)
    this.sourceRecordingTitle = recording?.title ?? ''
  }

  private buildPersistedContent(content: string): string {
    if (this.sourceRecordingId.length === 0) {
      return content
    }

    const sourceBlock: string = buildRecordingSourceBlock({
      recordingId: this.sourceRecordingId,
      recordingTitle: this.sourceRecordingTitle
    })
    return [sourceBlock, content].filter((part: string) => part.trim().length > 0).join('\n\n')
  }

  private openSourceRecordingDetail(): void {
    if (this.sourceRecordingId.length === 0) {
      return
    }

    this.getUIContext().getRouter().pushUrl({
      url: 'pages/RecordingDetailPage',
      params: {
        recordingId: this.sourceRecordingId
      }
    }).catch(() => {})
  }

  private openGeneratedNoteDetail(noteId: string): void {
    if (noteId.trim().length === 0) {
      return
    }

    this.getUIContext().getRouter().pushUrl({
      url: 'pages/NoteEdit',
      params: {
        noteId
      }
    }).catch(() => {})
  }

  private buildRecordingOrganizeTranscriptText(): string {
    const parts: string[] = []
    if (this.content.trim().length > 0) {
      parts.push(this.content.trim())
    }

    const todoText: string = this.todoTexts
      .filter((text: string) => text.trim().length > 0)
      .map((text: string, index: number) => `${this.todoChecked[index] ? '[x]' : '[ ]'} ${text.trim()}`)
      .join('\n')
    if (todoText.length > 0) {
      parts.push(todoText)
    }

    return parts.join('\n\n').trim()
  }

  private openSourceRecordingOrganizationSheet(): void {
    this.sourceOrganizeTemplateId = 'ideaDigest'
    this.sourceOrganizeResult = null
    this.sourceOrganizeDraftTitle = ''
    this.sourceOrganizeSelectedTodoIds = []
    this.showRecordingSourceOrganizeSheet = true
  }

  private toggleSourceOrganizeTodo(todoId: string): void {
    if (this.sourceOrganizeSelectedTodoIds.includes(todoId)) {
      this.sourceOrganizeSelectedTodoIds = this.sourceOrganizeSelectedTodoIds.filter((id: string) => id !== todoId)
    } else {
      this.sourceOrganizeSelectedTodoIds = [...this.sourceOrganizeSelectedTodoIds, todoId]
    }
  }

  private async organizeSourceRecordingNote(): Promise<void> {
    if (this.sourceRecordingId.length === 0 || this.isRecordingSourceOrganizing) {
      return
    }

    const transcriptText: string = this.buildRecordingOrganizeTranscriptText()
    if (transcriptText.length === 0) {
      this.showToastMessage('当前笔记内容为空，无法整理录音')
      return
    }

    this.isRecordingSourceOrganizing = true
    try {
      const organizer: RecordingOrganizer = RecordingOrganizer.createDefault()
      const note: Note = await organizer.createNoteFromRecording({
        recordingId: this.sourceRecordingId,
        title: this.sourceRecordingTitle.trim().length > 0 ? this.sourceRecordingTitle : this.title,
        transcriptText
      })
      this.showToastMessage('AI整理完成')
      this.openGeneratedNoteDetail(note.id)
    } catch (error) {
      this.showToastMessage(error instanceof Error ? error.message : 'AI整理录音失败，请稍后重试')
    } finally {
      this.isRecordingSourceOrganizing = false
    }
  }

  private async runSourceRecordingOrganization(): Promise<void> {
    if (this.sourceRecordingId.length === 0 || this.isRecordingSourceOrganizing) {
      return
    }

    const transcriptText: string = this.buildRecordingOrganizeTranscriptText()
    if (transcriptText.length === 0) {
      this.showToastMessage('当前笔记内容为空，无法整理录音')
      return
    }

    this.isRecordingSourceOrganizing = true
    try {
      const service = RecordingOrganizeService.createWithRepository(
        DataService.getInstance().getRecordingRepository()
      )
      const result = await service.organize({
        recordingId: this.sourceRecordingId,
        recordingTitle: this.sourceRecordingTitle.trim().length > 0 ? this.sourceRecordingTitle : this.title,
        transcriptText,
        templateId: this.sourceOrganizeTemplateId
      })
      this.sourceOrganizeResult = result
      this.sourceOrganizeDraftTitle = result.title
      this.sourceOrganizeSelectedTodoIds = result.todoSuggestions.map((todo) => todo.id)
      this.showRecordingSourceOrganizeSheet = true
    } catch (error) {
      this.showToastMessage(error instanceof Error ? error.message : '录音整理失败，请稍后重试')
    } finally {
      this.isRecordingSourceOrganizing = false
    }
  }

  private async saveSourceOrganization(): Promise<void> {
    if (this.sourceOrganizeResult === null || this.isRecordingSourceOrganizing) {
      return
    }

    this.isRecordingSourceOrganizing = true
    try {
      const service = RecordingOrganizeService.createWithRepository(
        DataService.getInstance().getRecordingRepository()
      )
      this.sourceOrganizeResult.title = this.sourceOrganizeDraftTitle.trim()
      const savedNote = await service.saveAsNote(this.sourceOrganizeResult)
      await service.confirmTodos(this.sourceOrganizeResult, this.sourceOrganizeSelectedTodoIds)
      await this.organizeHistoryStore.save(this.sourceOrganizeResult)
      this.showRecordingSourceOrganizeSheet = false
      this.showToastMessage('AI 整理完成')
      this.openGeneratedNoteDetail(savedNote.id)
    } catch (error) {
      this.showToastMessage(error instanceof Error ? error.message : '录音整理保存失败')
    } finally {
      this.isRecordingSourceOrganizing = false
    }
  }

  private async startVoiceDictation(): Promise<void> {
    if (this.isPreview || this.voiceActionLoading) {
      return
    }

    this.resetVoiceDictationState()
    this.showVoiceDictation = true
    this.voiceState = 'starting'

    try {
      await this.voiceDictationService.start({
        onPartial: (text: string) => {
          this.voiceTranscript = text
        },
        onFinal: (text: string) => {
          this.voiceTranscript = text
        },
        onStateChange: (state: VoiceDictationState) => {
          this.voiceState = state
        },
        onError: (message: string) => {
          this.voiceErrorMessage = message
          this.voiceState = 'error'
        }
      })
    } catch (_error) {
      this.voiceErrorMessage = '语音识别启动失败'
      this.voiceState = 'error'
      this.showToastMessage('语音识别启动失败')
    }
  }

  private async stopVoiceDictation(): Promise<void> {
    if (this.voiceState !== 'recording' && this.voiceState !== 'starting') {
      return
    }

    this.voiceActionLoading = true
    try {
      const result = await this.voiceDictationService.stop()
      this.voiceDictationResult = result
      this.voiceTranscript = result.text
      this.voiceDetectedTodoCommand = result.command?.kind === 'todo'
      this.voiceTodoItems = result.command?.todos ?? []
      this.voiceState = this.voiceDictationService.getState()
    } catch (_error) {
      this.voiceState = 'error'
      this.voiceErrorMessage = '语音识别结束失败'
      this.showToastMessage('语音识别结束失败')
    } finally {
      this.voiceActionLoading = false
    }
  }

  private async closeVoiceDictationSheet(): Promise<void> {
    if (this.voiceState === 'recording' || this.voiceState === 'starting' || this.voiceState === 'stopping') {
      await this.voiceDictationService.cancel()
    }

    await this.voiceDictationService.shutdown()

    this.showVoiceDictation = false
    this.voiceState = 'idle'
    this.resetVoiceDictationState()
  }

  private async toggleVoiceDictation(): Promise<void> {
    if (this.voiceState === 'recording' || this.voiceState === 'starting') {
      await this.stopVoiceDictation()
      return
    }

    await this.startVoiceDictation()
  }

  private applyVoiceDictationText(): void {
    if (!this.voiceTranscript.trim()) {
      this.showToastMessage('没有可插入的语音内容')
      return
    }

    this.insertVoiceTextAtCaret(this.voiceTranscript.trim())
    this.showVoiceDictation = false
    this.voiceState = 'idle'
    this.resetVoiceDictationState()
  }

  private async applyVoiceDictationPolish(): Promise<void> {
    if (!this.voiceTranscript.trim()) {
      this.showToastMessage('没有可润色的语音内容')
      return
    }

    this.voiceActionLoading = true
    try {
      let polishedText: string = ''
      await AIService.getInstance().polishText(this.voiceTranscript.trim(), '', (chunk: string) => {
        polishedText += chunk
      })

      if (!polishedText.trim()) {
        this.showToastMessage('润色结果为空')
        return
      }

      this.insertVoiceTextAtCaret(polishedText.trim())
      this.showVoiceDictation = false
      this.voiceState = 'idle'
      this.resetVoiceDictationState()
    } catch (_error) {
      this.showToastMessage('AI润色失败，请稍后重试')
    } finally {
      this.voiceActionLoading = false
    }
  }

  private async applyVoiceDictationTodos(): Promise<void> {
    const transcript: string = this.voiceTranscript.trim()
    if (!transcript) {
      this.showToastMessage('没有可转换的语音内容')
      return
    }

    this.voiceActionLoading = true
    try {
      const todos: string[] = this.voiceDetectedTodoCommand && this.voiceTodoItems.length > 0
        ? this.voiceTodoItems
        : await AIService.getInstance().generateTodos(transcript)

      const uniqueTodos: string[] = todos
        .map((todo: string) => todo.trim())
        .filter((todo: string) => todo.length > 0 && !this.todoTexts.includes(todo))

      let addedCount: number = 0
      for (const todo of uniqueTodos) {
        this.todoTexts = [...this.todoTexts, todo]
        this.todoChecked = [...this.todoChecked, false]
        addedCount++
      }

      if (addedCount === 0) {
        this.showToastMessage('没有可添加的待办')
        return
      }

      this.debounceSave()
      this.showToastMessage(`已添加 ${addedCount} 个待办`)
      this.showVoiceDictation = false
      this.voiceState = 'idle'
      this.resetVoiceDictationState()
    } catch (_error) {
      this.showToastMessage('转为待办失败，请稍后重试')
    } finally {
      this.voiceActionLoading = false
    }
  }

  @Builder
  buildBackgroundLayer() {
    if (parseNoteBackground(this.noteBackground).kind === 'solid') {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(parseNoteBackground(this.noteBackground).colors[0])
    } else if (parseNoteBackground(this.noteBackground).kind === 'gradient') {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 160,
          colors: [
            [parseNoteBackground(this.noteBackground).colors[0], 0.0],
            [parseNoteBackground(this.noteBackground).colors[1], 1.0]
          ]
        })
    } else if (parseNoteBackground(this.noteBackground).kind === 'image') {
      Image(parseNoteBackground(this.noteBackground).imageUri)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      this.buildBackgroundLayer()

      Column() {
        // 安全区域占位
        Blank()
          .height(this.compactTop ? 8 : 48)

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
          .onClick(async () => {
            // 点击返回时立即保存笔记（仅在非预览模式下）
            if (!this.isPreview) {
              if (this.saveTimer !== -1) {
                clearTimeout(this.saveTimer)
              }
              await this.saveNote()
            }
            this.onBack()
          })

          Blank()
            .layoutWeight(1)

          if (this.showSplitButton && !this.isPreview) {
            Button() {
              Column({ space: 3 }) {
                Row()
                  .width(16)
                  .height(7)
                  .border({ width: 1.5, color: this.isSplitActive ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.textPrimary })
                  .borderRadius(2)
                Row()
                  .width(16)
                  .height(7)
                  .border({ width: 1.5, color: this.isSplitActive ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.textPrimary })
                  .borderRadius(2)
              }
              .justifyContent(FlexAlign.Center)
            }
            .type(ButtonType.Normal)
            .backgroundColor(this.isSplitActive ? ThemeManager.getInstance().colors.primarySoft : ThemeManager.getInstance().colors.surface)
            .width(40)
            .height(40)
            .borderRadius(20)
            .margin({ right: 8 })
            .onClick(() => {
              this.onToggleSplit()
            })
          }

          if (!this.isPreview && !this.isNew) {
            Button() {
              Text(this.isFavorite ? '★' : '☆')
                .fontSize(22)
                .fontColor(this.isFavorite ? ThemeManager.getInstance().colors.warning : ThemeManager.getInstance().colors.textPrimary)
            }
            .type(ButtonType.Normal)
            .backgroundColor(ThemeManager.getInstance().colors.surface)
            .width(40)
            .height(40)
            .borderRadius(20)
            .margin({ right: 8 })
            .onClick(() => {
              this.toggleFavorite()
            })

            Button() {
              Column() {
                Row() {}.width(18).height(2).backgroundColor(ThemeManager.getInstance().colors.textPrimary).borderRadius(1)
                Row() {}.width(18).height(2).backgroundColor(ThemeManager.getInstance().colors.textPrimary).borderRadius(1).margin({ top: 4, bottom: 4 })
                Row() {}.width(18).height(2).backgroundColor(ThemeManager.getInstance().colors.textPrimary).borderRadius(1)
              }
              .justifyContent(FlexAlign.Center)
            }
            .type(ButtonType.Normal)
            .backgroundColor(ThemeManager.getInstance().colors.surface)
            .width(40)
            .height(40)
            .borderRadius(20)
            .onClick(() => {
              this.showMenu = !this.showMenu
            })
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
        .height(56)
        .padding({ left: DeviceUtils.getListSidePadding(), right: DeviceUtils.getListSidePadding(), bottom: 4 })

        // Markdown 预览勾选框（编辑模式与分屏只读模式下显示，回收站预览不显示）
        if (!this.isPreviewMode) {
          Row() {
            Checkbox()
              .select(this.isMarkdownPreview)
              .selectedColor(ThemeManager.getInstance().colors.primary)
              .width(16)
              .height(16)
              .onChange((value: boolean) => {
                this.isMarkdownPreview = value
              })

            Text('Markdown预览')
              .fontSize(13)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .margin({ left: 6 })
          }
          .width('100%')
          .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
          .justifyContent(FlexAlign.End)
          .padding({ right: DeviceUtils.getListSidePadding(), bottom: 4 })
        }

        Scroll() {
          Column() {
            if (!this.isPreview) {
              TextInput({ text: this.title, placeholder: '输入标题' })
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .backgroundColor(Color.Transparent)
                .border({ width: 0 })
                .maxLength(20)
                .showCounter(true)
                .onFocus(() => {
                  this.applyKeyboardAvoidMode()
                })
                .onChange((value: string) => {
                  this.title = value
                  this.debounceSave()
                })
            } else {
              Text(this.title || '无标题')
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .width('100%')
                .padding({ left: 24, right: 24 })
            }

            if (!this.isPreview) {
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
                if (this.tags.length > 0) {
                  ForEach(this.tags, (tag: string, index: number) => {
                    Text(tag)
                      .fontSize(12)
                      .fontColor(ThemeManager.getInstance().colors.primary)
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .backgroundColor(ThemeManager.getInstance().colors.primarySoft)
                      .borderRadius(8)
                      .margin({ right: 8, bottom: 4 })
                  }, (tag: string, index: number) => tag)
                }

                Button('+')
                  .fontSize(16)
                  .fontColor(ThemeManager.getInstance().colors.primary)
                  .type(ButtonType.Normal)
                  .backgroundColor(ThemeManager.getInstance().colors.primarySoft)
                  .borderRadius(8)
                  .height(28)
                  .padding({ left: 10, right: 10 })
                  .margin({ right: 8, bottom: 4 })
                  .onClick(() => {
                    this.showTagManager = true
                  })
              }
              .padding({ left: 24, right: 24 })
              .width('100%')
              .margin({ top: 8, bottom: 8 })
            } else {
              if (this.tags.length > 0) {
                Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
                  ForEach(this.tags, (tag: string, index: number) => {
                    Text(tag)
                      .fontSize(12)
                      .fontColor(ThemeManager.getInstance().colors.primary)
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .backgroundColor(ThemeManager.getInstance().colors.primarySoft)
                      .borderRadius(8)
                      .margin({ right: 8, bottom: 4 })
                  }, (tag: string, index: number) => tag)
                }
                .padding({ left: 24, right: 24 })
                .width('100%')
                .margin({ top: 8, bottom: 8 })
              } else {
                Text('无标签')
                  .fontSize(12)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .width('100%')
                  .padding({ left: 24 })
                  .margin({ top: 8, bottom: 8 })
              }
            }

            Divider()
              .color(ThemeManager.getInstance().colors.border)
              .margin({ top: 8, bottom: 16 })

            if (this.todoTexts.length > 0) {
              Column() {
                ForEach(this.todoTexts, (text: string, index: number) => {
                  if (!this.isPreview) {
                    Row() {
                      Image(this.todoChecked[index] ? $r('app.media.finished_check_in_editor') : $r('app.media.empty_check_in_editor'))
                        .width(24)
                        .height(24)
                        .onClick(() => {
                          this.toggleTodoItem(index)
                        })

                      TextArea({ text: text, placeholder: '输入待办内容...' })
                        .fontSize(16)
                        .lineHeight(24)
                        .layoutWeight(1)
                        .backgroundColor(Color.Transparent)
                        .border({ width: 0 })
                        .margin({ left: 8 })
                        .onFocus(() => {
                          this.applyKeyboardAvoidMode()
                        })
                        .onChange((value: string) => {
                          this.updateTodoItem(index, value)
                        })

                      Text('×')
                        .fontSize(18)
                        .fontColor(ThemeManager.getInstance().colors.textTertiary)
                        .onClick(() => {
                          this.removeTodoItem(index)
                        })
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)
                    .padding({ top: 4, bottom: 4 })
                  } else {
                    Row() {
                      Image(this.todoChecked[index] ? $r('app.media.finished_check_in_editor') : $r('app.media.empty_check_in_editor'))
                        .width(24)
                        .height(24)

                      Text(text || '')
                        .fontSize(16)
                        .lineHeight(24)
                        .layoutWeight(1)
                        .margin({ left: 8 })
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)
                    .padding({ top: 4, bottom: 4 })
                  }
                }, (text: string, index: number) => `todo-${index}`)
              }
              .width('100%')
              .padding({ left: 8, right: 8 })
              .margin({ bottom: 8 })
            }

            if (this.sourceRecordingId.length > 0) {
              Row() {
                Column({ space: 4 }) {
                  Text(RECORDING_UI_TEXT.sourceRecordingLabel)
                    .fontSize(12)
                    .fontColor(ThemeManager.getInstance().colors.textTertiary)

                  Text(this.sourceRecordingTitle.length > 0 ? this.sourceRecordingTitle : this.sourceRecordingId)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeManager.getInstance().colors.textPrimary)

                  Text(`查看录音详情：${this.sourceRecordingId}`)
                    .fontSize(12)
                    .fontColor(ThemeManager.getInstance().colors.primary)
                }
                .layoutWeight(1)

                Button(RECORDING_UI_TEXT.openButton)
                  .type(ButtonType.Normal)
                  .fontSize(12)
                  .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                  .backgroundColor(ThemeManager.getInstance().colors.primary)
                  .height(32)
                  .padding({ left: 14, right: 14 })
                  .borderRadius(16)
                  .onClick(() => {
                    this.openSourceRecordingDetail()
                  })
              }
              .width('100%')
              .padding(16)
              .margin({ left: 8, right: 8, bottom: 12 })
              .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
              .borderRadius(14)
              .border({ width: 1, color: ThemeManager.getInstance().colors.border })
            }

            if (!this.isPreview && !this.isMarkdownPreview) {
              TextArea({ text: this.content, controller: this.contentController, placeholder: '记录你的想法...' })
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .lineHeight(24)
                .id('contentInput')
                .enableKeyboardOnFocus(true)
                .backgroundColor(Color.Transparent)
                .border({ width: 0 })
                .width('100%')
                .constraintSize({ minHeight: 300 })
                .onFocus(() => {
                  this.applyKeyboardAvoidMode()
                })
                .onChange((value: string) => {
                  this.content = value
                  this.debounceSave()
                })
            } else if (this.isMarkdownPreview) {
              // Markdown 预览模式：调用 C++ Native 引擎解析并渲染（只读模式也可用）
              Column() {
                MarkdownRenderer({ content: this.content })
              }
              .width('100%')
              .padding({ left: 16, right: 16 })
              .constraintSize({ minHeight: 300 })
            } else {
              Text(this.content || '')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .lineHeight(24)
                .width('100%')
                .padding({ left: 24, right: 24 })
            }
          }
          .width('100%')
          .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 8, right: 8, top: 16, bottom: 16 })
        }
        .layoutWeight(1)
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
        .scrollBar(BarState.Auto)
        .scrollable(ScrollDirection.Vertical)
        .align(Alignment.Top)

      // 图片缩略图栏
      if (this.images.length > 0) {
        Column() {
          Divider()
            .color(ThemeManager.getInstance().colors.border)

          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.images, (imageUri: string, index: number) => {
                if (!this.isPreview) {
                  Stack() {
                    Image(imageUri)
                      .width(72)
                      .height(72)
                      .objectFit(ImageFit.Cover)
                      .borderRadius(12)
                      .onClick(() => {
                        this.selectedImageUri = imageUri
                        this.showImageViewer = true
                      })

                    Button() {
                      Text('×')
                        .fontSize(14)
                        .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                        .fontWeight(FontWeight.Bold)
                    }
                    .width(20)
                    .height(20)
                    .type(ButtonType.Circle)
                    .backgroundColor(ThemeManager.getInstance().colors.overlay)
                    .position({ x: 2, y: 2 })
                    .onClick(() => {
                      this.removeImage(index)
                    })
                  }
                } else {
                  Image(imageUri)
                    .width(72)
                    .height(72)
                    .objectFit(ImageFit.Cover)
                    .borderRadius(12)
                    .onClick(() => {
                      this.selectedImageUri = imageUri
                      this.showImageViewer = true
                    })
                }
              }, (imageUri: string, index: number) => `${imageUri}-${index}`)
            }
            .height(80)
          }
          .scrollable(ScrollDirection.Horizontal)
          .padding({ left: 16, right: 16, bottom: 8, top: 8 })
        }
      }

      if (!this.isPreview && !this.isMarkdownPreview) {
        Divider()
          .color(ThemeManager.getInstance().colors.border)

        Row() {

          Button() {
            Image($r('app.media.check'))
              .width(32)
              .height(32)
              .renderMode(ImageRenderMode.Original)
          }
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.addTodoItem()
          })

          Blank()

          Button() {
            Image($r('app.media.microphone'))
              .width(32)
              .height(32)
              .renderMode(ImageRenderMode.Original)
          }
          .type(ButtonType.Normal)
          .backgroundColor(this.voiceState === 'recording' || this.voiceState === 'starting'
            ? ThemeManager.getInstance().colors.primarySoft
            : Color.Transparent)
          .onClick(async () => {
            await this.toggleVoiceDictation()
          })

          Blank()

          Button() {
            Image($r('app.media.ai'))
              .width(32)
              .height(32)
              .renderMode(ImageRenderMode.Original)
          }
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.showAIMenu = !this.showAIMenu
          })

          Blank()

          Button() {
            Image($r('app.media.image'))
              .width(32)
              .height(32)
              .renderMode(ImageRenderMode.Original)
          }
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .enabled(this.images.length < 9)
          .onClick(() => {
            this.selectImages()
          })
        }
        .width('100%')
        .height(56)
        .padding({ left: 24, right: 24 })
      }
    }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Center)
    .backgroundColor(parseNoteBackground(this.noteBackground).kind === 'default'
      ? ThemeManager.getInstance().colors.bg
      : Color.Transparent)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .bindSheet($$this.showTagManager, this.buildTagManagerSheet(), {
      height: 400,
      dragBar: true,
      onDisappear: () => {
        this.showTagManager = false
      }
    })

      if (this.showMenu) {
        Column() {}
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.showMenu = false
          })

        Column() {
          Row() {
            Text('设置背景')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .onClick(() => {
            this.showMenu = false
            this.showBackgroundPicker = true
          })

          if (!this.isNew) {
            Divider()
              .color(ThemeManager.getInstance().colors.border)

            Row() {
              Text('删除笔记')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.danger)
                .layoutWeight(1)
            }
            .width('100%')
            .padding(12)
            .onClick(() => {
              this.showMenu = false
              this.deleteNote()
            })
          }
        }
        .width(180)
        .backgroundColor(ThemeManager.getInstance().colors.surface)
        .borderRadius(12)
        .border({ width: 1, color: ThemeManager.getInstance().colors.border })
        .margin({ top: 72, right: 16 })
      }

      if (this.showAIMenu) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column() {}
            .width('100%')
            .height('100%')
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              this.showAIMenu = false
            })

          Column() {
            Row() {
              Text('自动标签')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .layoutWeight(1)
            }
            .width('100%')
            .padding(12)
            .onClick(() => {
              this.showAIMenu = false
              this.generateAutoTags()
            })

            Divider()
              .color(ThemeManager.getInstance().colors.border)

            Row() {
              Text('文本分析')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .layoutWeight(1)
            }
            .width('100%')
            .padding(12)
            .onClick(() => {
              this.showAIMenu = false
              this.openTextAnalysis()
            })

            if (this.sourceRecordingId.length > 0 && !this.isPreview) {
              Divider()
                .color(ThemeManager.getInstance().colors.border)

              Row() {
                Text(this.isRecordingSourceOrganizing ? '整理录音中...' : '整理录音笔记')
                  .fontSize(16)
                  .fontColor(ThemeManager.getInstance().colors.textPrimary)
                  .layoutWeight(1)
              }
              .width('100%')
              .padding(12)
              .onClick(() => {
                this.showAIMenu = false
                this.openSourceRecordingOrganizationSheet()
              })
            }

            Divider()
              .color(ThemeManager.getInstance().colors.border)

            Row() {
              Text('待办生成')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .layoutWeight(1)
            }
            .width('100%')
            .padding(12)
            .onClick(() => {
              this.showAIMenu = false
              this.openTodoGeneration()
            })
          }
          .width(180)
          .backgroundColor(ThemeManager.getInstance().colors.surface)
          .borderRadius(12)
          .border({ width: 1, color: ThemeManager.getInstance().colors.border })
          .margin({ bottom: 72 })
        }
        .width('100%')
        .height('100%')
      }

      // 自定义Toast组件，不使用bindSheet避免与分析面板冲突
      if (this.showRecordingSourceOrganizeSheet) {
        RecordingOrganizationSheet({
          titleText: '整理录音笔记',
          templateId: this.sourceOrganizeTemplateId,
          draftTitle: this.sourceOrganizeDraftTitle,
          isRunning: this.isRecordingSourceOrganizing,
          result: this.sourceOrganizeResult,
          selectedTodoIds: this.sourceOrganizeSelectedTodoIds,
          onTemplateIdChange: (value: OrganizationTemplateId) => {
            this.sourceOrganizeTemplateId = value
          },
          onDraftTitleChange: (value: string) => {
            this.sourceOrganizeDraftTitle = value
          },
          onToggleTodo: (todoId: string) => {
            this.toggleSourceOrganizeTodo(todoId)
          },
          onRun: () => {
            void this.runSourceRecordingOrganization()
          },
          onSave: () => {
            void this.saveSourceOrganization()
          },
          onClose: () => {
            this.showRecordingSourceOrganizeSheet = false
          }
        })
      }

      if (this.showToast) {
        Column() {
          Text(this.toastMessage)
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
        }
        .padding({ left: 24, right: 24, top: 12, bottom: 12 })
        .backgroundColor(ThemeManager.getInstance().colors.toastBg)
        .borderRadius(4)
        .position({ x: '50%', y: '80%' })
        .translate({ x: '-50%' })

      }

      // 标签确认界面
      if (this.showTagConfirmation) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column() {}
            .width('100%')
            .height('100%')
            .backgroundColor(ThemeManager.getInstance().colors.overlay)
            .onClick(() => {
              this.showTagConfirmation = false
            })

          Column() {
            Text('AI 建议的标签')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .width('100%')
              .padding({ left: 24, top: 24, bottom: 16 })

            if (this.isAIAnalyzing) {
              Column() {
                Text('AI 正在分析中...')
                  .fontSize(16)
                  .fontColor(ThemeManager.getInstance().colors.textSecondary)
              }
              .layoutWeight(1)
              .width('100%')
              .justifyContent(FlexAlign.Center)
            } else if (this.suggestedTags.length > 0) {
              Scroll() {
                Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
                  ForEach(this.suggestedTags, (tag: string, index: number) => {
                    Row() {
                      Text(tag)
                        .fontSize(14)
                        .fontColor(this.selectedTagsToAdd[index] ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
                    }
                    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                    .backgroundColor(this.selectedTagsToAdd[index] ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surface)
                    .border({ width: 1, color: this.selectedTagsToAdd[index] ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.border })
                    .borderRadius(10)
                    .margin({ right: 8, bottom: 8 })
                    .onClick(() => {
                      const newSelected = [...this.selectedTagsToAdd]
                      newSelected[index] = !newSelected[index]
                      this.selectedTagsToAdd = newSelected
                    })
                  }, (tag: string, index: number) => `${tag}-${index}`)
                }
                .width('100%')
                .padding({ left: 24, right: 24 })
              }
              .layoutWeight(1)

              Row() {
                Button('取消')
                  .type(ButtonType.Normal)
                  .backgroundColor(Color.Transparent)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .layoutWeight(1)
                  .onClick(() => {
                    this.showTagConfirmation = false
                  })

                Button('添加选中标签')
                  .backgroundColor(ThemeManager.getInstance().colors.primary)
                  .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                  .layoutWeight(1)
                  .onClick(async () => {
                    await this.addSelectedTags()
                    this.showTagConfirmation = false
                  })
              }
              .width('100%')
              .padding({ left: 24, right: 24, bottom: 24, top: 16 })
            } else if (this.hasTriedGenerateTags) {
              Column() {
                Text('没有合适的新标签')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.textSecondary)
                  .padding({ top: 20 })
              }
              .layoutWeight(1)
              .width('100%')
              .justifyContent(FlexAlign.Center)

              Row() {
                Button('取消')
                  .type(ButtonType.Normal)
                  .backgroundColor(Color.Transparent)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .layoutWeight(1)
                  .onClick(() => {
                    this.showTagConfirmation = false
                  })
              }
              .width('100%')
              .padding({ left: 24, right: 24, bottom: 24, top: 16 })
            } else {
              Column() {
                Text('点击下方按钮，让 AI 为您推荐标签')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.textSecondary)
                  .padding({ top: 20 })

                Button('开始生成标签')
                  .fontSize(14)
                  .backgroundColor(ThemeManager.getInstance().colors.primary)
                  .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                  .width('auto')
                  .height(36)
                  .padding({ left: 32, right: 32 })
                  .borderRadius(10)
                  .margin({ top: 20 })
                  .onClick(() => {
                    this.loadSuggestedTags()
                  })
              }
              .layoutWeight(1)
              .width('100%')
              .justifyContent(FlexAlign.Center)

              Row() {
                Button('取消')
                  .type(ButtonType.Normal)
                  .backgroundColor(Color.Transparent)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .layoutWeight(1)
                  .onClick(() => {
                    this.showTagConfirmation = false
                  })
              }
              .width('100%')
              .padding({ left: 24, right: 24, bottom: 24, top: 16 })
            }
          }
          .width('100%')
          .height(400)
          .backgroundColor(ThemeManager.getInstance().colors.bg)
          .borderRadius({ topLeft: 16, topRight: 16 })

        }
        .width('100%')
        .height('100%')
      }

      // 待办生成界面
      if (this.showTodoGeneration) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column() {}
            .width('100%')
            .height('100%')
            .backgroundColor(ThemeManager.getInstance().colors.overlay)
            .onClick(() => {
              this.showTodoGeneration = false
            })

          Column() {
            Text('AI 建议的待办项')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .width('100%')
              .padding({ left: 24, top: 24, bottom: 16 })

            if (this.isGeneratingTodos) {
              Column() {
                Text('AI 正在分析中...')
                  .fontSize(16)
                  .fontColor(ThemeManager.getInstance().colors.textSecondary)
              }
              .layoutWeight(1)
              .width('100%')
              .justifyContent(FlexAlign.Center)
            } else if (this.suggestedTodos.length > 0) {
              Scroll() {
                Column() {
                  ForEach(this.suggestedTodos, (todo: string, index: number) => {
                    Row() {
                      Image(this.selectedTodosToAdd[index] ? $r('app.media.finished_check_in_editor') : $r('app.media.empty_check_in_editor'))
                        .width(24)
                        .height(24)
                        .onClick(() => {
                          const newSelected = [...this.selectedTodosToAdd]
                          newSelected[index] = !newSelected[index]
                          this.selectedTodosToAdd = newSelected
                        })

                      Text(todo)
                        .fontSize(14)
                        .fontColor(ThemeManager.getInstance().colors.textPrimary)
                        .layoutWeight(1)
                        .padding({ left: 12 })
                    }
                    .width('100%')
                    .padding({ left: 24, right: 24, top: 12, bottom: 12 })
                  }, (todo: string, index: number) => `${todo}-${index}`)
                }
                .width('100%')
              }
              .layoutWeight(1)
              .constraintSize({ maxHeight: 400 })

              Row() {
                Button('取消')
                  .type(ButtonType.Normal)
                  .backgroundColor(Color.Transparent)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .layoutWeight(1)
                  .onClick(() => {
                    this.showTodoGeneration = false
                  })

                Button('添加选中待办')
                  .backgroundColor(ThemeManager.getInstance().colors.primary)
                  .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                  .layoutWeight(1)
                  .onClick(async () => {
                    await this.addSelectedTodos()
                    this.showTodoGeneration = false
                  })
              }
              .width('100%')
              .padding({ left: 24, right: 24, bottom: 24, top: 16 })
            } else if (this.hasTriedGenerateTodos) {
              Column() {
                Text('没有合适的新待办项')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.textSecondary)
                  .padding({ top: 20 })
              }
              .layoutWeight(1)
              .width('100%')
              .justifyContent(FlexAlign.Center)

              Row() {
                Button('取消')
                  .type(ButtonType.Normal)
                  .backgroundColor(Color.Transparent)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .layoutWeight(1)
                  .onClick(() => {
                    this.showTodoGeneration = false
                  })
              }
              .width('100%')
              .padding({ left: 24, right: 24, bottom: 24, top: 16 })
            } else {
              Column() {
                Text('点击下方按钮，让 AI 为您生成待办项')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.textSecondary)
                  .padding({ top: 20 })

                Button('开始生成待办')
                  .fontSize(14)
                  .backgroundColor(ThemeManager.getInstance().colors.primary)
                  .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                  .width('auto')
                  .height(36)
                  .padding({ left: 32, right: 32 })
                  .borderRadius(10)
                  .margin({ top: 20 })
                  .onClick(() => {
                    this.loadSuggestedTodos()
                  })
              }
              .layoutWeight(1)
              .width('100%')
              .justifyContent(FlexAlign.Center)

              Row() {
                Button('取消')
                  .type(ButtonType.Normal)
                  .backgroundColor(Color.Transparent)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .layoutWeight(1)
                  .onClick(() => {
                    this.showTodoGeneration = false
                  })
              }
              .width('100%')
              .padding({ left: 24, right: 24, bottom: 24, top: 16 })
            }
          }
          .width('100%')
          .height(400)
          .backgroundColor(ThemeManager.getInstance().colors.bg)
          .borderRadius({ topLeft: 16, topRight: 16 })
        }
        .width('100%')
        .height('100%')
      }

      // 图片查看器 - 全屏叠加
      if (this.showImageViewer) {
        Stack() {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(ThemeManager.getInstance().colors.overlayStrong)
            .onClick(() => {
              this.showImageViewer = false
            })

          Image(this.selectedImageUri)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .onClick(() => {
              this.showImageViewer = false
            })
        }
      }
    }
    .bindSheet($$this.showTextAnalysis, this.buildTextAnalysisSheet(), {
      height: 600,
      dragBar: true,
      onDisappear: () => {
        this.showTextAnalysis = false
      }
    })
    .bindSheet($$this.showVoiceDictation, this.buildVoiceDictationSheet(), {
      height: 460,
      dragBar: true,
      onDisappear: () => {
        void this.voiceDictationService.shutdown()
        this.showVoiceDictation = false
        this.voiceState = 'idle'
        this.resetVoiceDictationState()
      }
    })
    .bindSheet($$this.showBackgroundPicker, this.buildBackgroundPickerSheet(), {
      height: 460,
      dragBar: true,
      onDisappear: () => {
        this.showBackgroundPicker = false
      }
    })
  }

  @Builder
  buildBackgroundPickerSheet() {
    Column() {
      Text('设置背景')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
        .width('100%')
        .padding({ left: 24, top: 24, bottom: 16 })

      Scroll() {
        Column() {
          Text('预设背景')
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .width('100%')
            .padding({ left: 24, bottom: 12 })

          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            // 默认（跟随主题）
            Column() {
              Stack({ alignContent: Alignment.Center }) {
                Column()
                  .width('100%')
                  .height('100%')
                  .backgroundColor(ThemeManager.getInstance().colors.bg)
                  .borderRadius(12)
                Text('默认')
                  .fontSize(13)
                  .fontColor(ThemeManager.getInstance().colors.textSecondary)
              }
              .width(88)
              .height(64)
              .borderRadius(12)
              .border({
                width: parseNoteBackground(this.noteBackground).kind === 'default' ? 2 : 1,
                color: parseNoteBackground(this.noteBackground).kind === 'default'
                  ? ThemeManager.getInstance().colors.primary
                  : ThemeManager.getInstance().colors.border
              })
            }
            .margin({ right: 12, bottom: 12 })
            .onClick(() => {
              this.clearBackground()
            })

            ForEach(NOTE_BACKGROUND_PRESETS, (preset: NoteBackgroundPreset) => {
              Column() {
                if (preset.kind === 'gradient') {
                  Column()
                    .width('100%')
                    .height('100%')
                    .linearGradient({
                      angle: 160,
                      colors: [[preset.colors[0], 0.0], [preset.colors[1], 1.0]]
                    })
                    .borderRadius(12)
                    .border({
                      width: isPresetSelected(this.noteBackground, preset.id) ? 2 : 1,
                      color: isPresetSelected(this.noteBackground, preset.id)
                        ? ThemeManager.getInstance().colors.primary
                        : ThemeManager.getInstance().colors.border
                    })
                } else {
                  Column()
                    .width('100%')
                    .height('100%')
                    .backgroundColor(preset.colors[0])
                    .borderRadius(12)
                    .border({
                      width: isPresetSelected(this.noteBackground, preset.id) ? 2 : 1,
                      color: isPresetSelected(this.noteBackground, preset.id)
                        ? ThemeManager.getInstance().colors.primary
                        : ThemeManager.getInstance().colors.border
                    })
                }
              }
              .width(88)
              .height(64)
              .margin({ right: 12, bottom: 12 })
              .onClick(() => {
                this.selectPresetBackground(preset.id)
              })
            }, (preset: NoteBackgroundPreset) => preset.id)
          }
          .width('100%')
          .padding({ left: 24, right: 12 })

          Text('自定义背景')
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .width('100%')
            .padding({ left: 24, top: 12, bottom: 12 })

          Button('从相册选择图片')
            .type(ButtonType.Normal)
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
            .backgroundColor(ThemeManager.getInstance().colors.primary)
            .height(44)
            .borderRadius(12)
            .margin({ left: 24, right: 24 })
            .width('auto')
            .onClick(async () => {
              await this.selectCustomBackgroundImage()
            })

          if (parseNoteBackground(this.noteBackground).kind === 'image') {
            Row() {
              Text('当前使用自定义图片背景')
                .fontSize(13)
                .fontColor(ThemeManager.getInstance().colors.textSecondary)
                .layoutWeight(1)

              Button('移除')
                .type(ButtonType.Normal)
                .fontSize(13)
                .fontColor(ThemeManager.getInstance().colors.danger)
                .backgroundColor(Color.Transparent)
                .onClick(() => {
                  this.clearBackground()
                })
            }
            .width('100%')
            .padding({ left: 24, right: 24, top: 12 })
          }
        }
        .width('100%')
        .padding({ bottom: 24 })
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeManager.getInstance().colors.bg)
  }

  @Builder
  buildTagManagerSheet() {
    Column() {
      Text('选择标签')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
        .width('100%')
        .padding({ left: 24, top: 24, bottom: 16 })

      Scroll() {
        Column() {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach(this.predefinedTags, (tag: string) => {
              Row() {
                Text(tag)
                  .fontSize(14)
                  .fontColor(this.tags.includes(tag) ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
              }
              .padding({ left: 16, right: 16, top: 8, bottom: 8 })
              .backgroundColor(this.tags.includes(tag) ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surface)
              .border({ width: 1, color: this.tags.includes(tag) ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.border })
              .borderRadius(10)
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                this.toggleTag(tag)
              })
            }, (tag: string) => tag)
          }
          .width('100%')
          .padding({ left: 24, right: 24 })

          if (this.showAddTagInput) {
            Row() {
              Column() {
                TextInput({ text: this.newTagName, placeholder: '输入标签名称' })
                  .fontSize(14)
                  .width('100%')
                  .height(40)
                  .maxLength(20)
                  .onChange((value: string) => {
                    this.newTagName = value
                  })
                  .onSubmit(async () => {
                    await this.addNewTag(this.newTagName)
                  })
                Row() {
                  Text(`${this.newTagName.trim().length}/20`)
                    .fontSize(12)
                    .fontColor(this.newTagName.trim().length > 20 ? ThemeManager.getInstance().colors.danger : ThemeManager.getInstance().colors.textTertiary)
                }
                .width('100%')
                .justifyContent(FlexAlign.End)
              }
              .layoutWeight(1)
              Button('添加')
                .fontSize(14)
                .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                .backgroundColor(ThemeManager.getInstance().colors.primary)
                .height(40)
                .margin({ left: 8 })
                .onClick(async () => {
                  await this.addNewTag(this.newTagName)
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
            .padding({ left: 24, right: 24, top: 8 })
          } else {
            Button() {
              Text('+ 自定义标签')
                .fontSize(14)
                .fontColor(ThemeManager.getInstance().colors.primary)
            }
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .width('100%')
            .height(40)
            .margin({ left: 24, right: 24, top: 8 })
            .onClick(() => {
              this.showAddTagInput = true
            })
          }

        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeManager.getInstance().colors.bg)
  }

  generateAutoTags() {
    // 清空之前的标签数据
    this.suggestedTags = []
    this.selectedTagsToAdd = []
    this.isAIAnalyzing = false
    this.hasTriedGenerateTags = false
    // 显示界面
    this.showTagConfirmation = true
  }

  async loadSuggestedTags() {
    this.isAIAnalyzing = true
    this.hasTriedGenerateTags = true
    try {
      const tags = await AIService.getInstance().generateAutoTags(
        this.title,
        this.content,
        this.todoTexts,
        this.predefinedTags
      )

      // 去重：排除已经存在的标签
      const filteredTags = tags.filter(tag => !this.tags.includes(tag))

      this.suggestedTags = filteredTags
      this.selectedTagsToAdd = filteredTags.map(() => true)
    } catch (error) {
      this.showToastMessage('AI分析失败，请稍后重试')
    } finally {
      this.isAIAnalyzing = false
    }
  }

  async addSelectedTags() {
    const tagsToAdd = this.suggestedTags.filter((_, index) => this.selectedTagsToAdd[index])

    for (const tag of tagsToAdd) {
      if (!this.tags.includes(tag)) {
        this.tags = [...this.tags, tag]
        // 确保新标签添加到 DataService 的标签列表中
        await DataService.getInstance().addTag(tag)
      }
    }

    // 重新加载标签列表
    this.predefinedTags = await DataService.getInstance().getAllTags()
    this.debounceSave()

    this.showToastMessage('标签添加成功')
  }

  openTextAnalysis() {
    this.textToAnalyze = ''
    this.analysisResult = ''
    this.analysisMode = 'summarize'
    this.isAnalyzing = false
    this.polishRequirement = ''
    this.expandRequirement = ''
    this.showTextAnalysis = true
  }

  @Builder
  buildTextAnalysisSheet() {
    Column() {
      Text('文本分析')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
        .width('100%')
        .padding({ left: 24, top: 24, bottom: 16 })

      // 功能选择
      Row() {
        Button('总结')
          .type(ButtonType.Normal)
          .fontSize(14)
          .backgroundColor(this.analysisMode === 'summarize' ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surface)
          .fontColor(this.analysisMode === 'summarize' ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
          .border({ width: 1, color: this.analysisMode === 'summarize' ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.border })
          .borderRadius(10)
          .layoutWeight(1)
          .onClick(() => {
            this.analysisMode = 'summarize'
          })

        Button('润色')
          .type(ButtonType.Normal)
          .fontSize(14)
          .backgroundColor(this.analysisMode === 'polish' ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surface)
          .fontColor(this.analysisMode === 'polish' ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
          .border({ width: 1, color: this.analysisMode === 'polish' ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.border })
          .borderRadius(10)
          .layoutWeight(1)
          .margin({ left: 12 })
          .onClick(() => {
            this.analysisMode = 'polish'
          })

        Button('扩写')
          .type(ButtonType.Normal)
          .fontSize(14)
          .backgroundColor(this.analysisMode === 'expand' ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surface)
          .fontColor(this.analysisMode === 'expand' ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
          .border({ width: 1, color: this.analysisMode === 'expand' ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.border })
          .borderRadius(10)
          .layoutWeight(1)
          .margin({ left: 12 })
          .onClick(() => {
            this.analysisMode = 'expand'
          })
      }
      .width('100%')
      .padding({ left: 24, right: 24, bottom: 16 })

      // 输入文本区域
      Column() {
        Text('输入要分析的文本')
          .fontSize(14)
          .fontColor(ThemeManager.getInstance().colors.textSecondary)
          .width('100%')
          .margin({ bottom: 8 })

        TextArea({ text: this.textToAnalyze, placeholder: '请输入或粘贴要分析的文本...' })
          .fontSize(14)
          .width('100%')
          .constraintSize({ minHeight: 120, maxHeight: 120 })
          .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
          .borderRadius(12)
          .padding(12)
          .onChange((value: string) => {
            this.textToAnalyze = value
          })

        if (this.textToAnalyze.trim() === '') {
          Button('使用当前笔记内容')
            .type(ButtonType.Normal)
            .fontSize(12)
            .fontColor(ThemeManager.getInstance().colors.primary)
            .backgroundColor(Color.Transparent)
            .width('100%')
            .margin({ top: 8 })
            .onClick(() => {
              const fullContent = [this.title, this.content].filter(Boolean).join('\n\n')
              this.textToAnalyze = fullContent
            })
        }
      }
      .width('100%')
      .padding({ left: 24, right: 24, bottom: 16 })

      // 润色要求输入区域（仅在润色模式下显示）
      if (this.analysisMode === 'polish') {
        Column() {
          Text('润色要求（可选）')
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .width('100%')
            .margin({ bottom: 8 })

          TextArea({ text: this.polishRequirement, placeholder: '请输入润色要求，如：更正式、更简洁、增加细节等' })
            .fontSize(14)
            .width('100%')
            .constraintSize({ minHeight: 80, maxHeight: 80 })
            .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
            .borderRadius(12)
            .padding(12)
            .onChange((value: string) => {
              this.polishRequirement = value
            })
        }
        .width('100%')
        .padding({ left: 24, right: 24, bottom: 16 })
      }

      // 扩写要求输入区域（仅在扩写模式下显示）
      if (this.analysisMode === 'expand') {
        Column() {
          Text('扩写要求（可选）')
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .width('100%')
            .margin({ bottom: 8 })

          TextArea({ text: this.expandRequirement, placeholder: '请输入扩写要求，如：增加具体例子、扩展细节、丰富描述等' })
            .fontSize(14)
            .width('100%')
            .constraintSize({ minHeight: 80, maxHeight: 80 })
            .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
            .borderRadius(12)
            .padding(12)
            .onChange((value: string) => {
              this.expandRequirement = value
            })
        }
        .width('100%')
        .padding({ left: 24, right: 24, bottom: 16 })
      }

      // 分析按钮（减小尺寸）
      Button(this.isAnalyzing ? '分析中...' : '开始分析')
        .fontSize(14)
        .backgroundColor(ThemeManager.getInstance().colors.primary)
        .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
        .width('auto')
        .height(36)
        .padding({ left: 32, right: 32 })
        .borderRadius(10)
        .margin({ bottom: 16 })
        .enabled(!this.isAnalyzing && this.textToAnalyze.trim() !== '')
        .onClick(() => {
          this.startAnalysis()
        })

      // 结果区域
      if (this.analysisResult.trim() !== '' || this.isAnalyzing) {
        Column() {
          Row() {
            Text('分析结果')
              .fontSize(14)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .layoutWeight(1)

            if (this.analysisResult.trim() !== '') {
              Button('复制')
                .type(ButtonType.Normal)
                .fontSize(12)
                .fontColor(ThemeManager.getInstance().colors.primary)
                .backgroundColor(Color.Transparent)
                .onClick(() => {
                  // 只执行复制操作，不进行其他页面操作
                  this.copyResult()
                })
            }
          }
          .width('100%')
          .margin({ bottom: 8 })

          Scroll() {
            Text(this.isAnalyzing && this.analysisResult.trim() === '' ? '正在生成...' : this.analysisResult)
              .fontSize(14)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .width('100%')
              .padding(12)
          }
          .width('100%')
          .constraintSize({ maxHeight: 200 })
          .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
          .borderRadius(12)
        }
        .width('100%')
        .padding({ left: 24, right: 24 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeManager.getInstance().colors.bg)
  }

  @Builder
  buildVoiceDictationSheet() {
    Column() {
      Row() {
        Column() {
          Text('语音输入')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)

          Text(
            this.voiceState === 'starting'
              ? '正在准备麦克风...'
              : this.voiceState === 'recording'
                ? '正在听写...'
                : this.voiceState === 'stopping'
                  ? '正在结束识别...'
                  : this.voiceState === 'error'
                    ? '识别失败'
                    : '识别完成'
          )
            .fontSize(12)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .margin({ top: 4 })
        }
        .layoutWeight(1)

        if (this.voiceDetectedTodoCommand && this.voiceTodoItems.length > 0) {
          Text('待办指令')
            .fontSize(12)
            .fontColor(ThemeManager.getInstance().colors.primary)
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor(ThemeManager.getInstance().colors.primarySoft)
            .borderRadius(999)
        }
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: 20, bottom: 12 })

      Column() {
        Text(this.voiceTranscript.trim() ? this.voiceTranscript : '点击麦克风开始说话，停止后可直接插入、润色或转为待办')
          .fontSize(15)
          .fontColor(this.voiceTranscript.trim() ? ThemeManager.getInstance().colors.textPrimary : ThemeManager.getInstance().colors.textTertiary)
          .lineHeight(24)
          .width('100%')
          .padding(16)
      }
      .width('100%')
      .margin({ left: 24, right: 24 })
      .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
      .borderRadius(14)

      if (this.voiceDetectedTodoCommand && this.voiceTodoItems.length > 0) {
        Column() {
          Text('识别到的待办')
            .fontSize(13)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .margin({ bottom: 8 })

          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach(this.voiceTodoItems, (todo: string) => {
              Text(todo)
                .fontSize(13)
                .fontColor(ThemeManager.getInstance().colors.primary)
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(ThemeManager.getInstance().colors.primarySoft)
                .borderRadius(10)
                .margin({ right: 8, bottom: 8 })
            }, (todo: string, index: number) => `${todo}-${index}`)
          }
        }
        .width('100%')
        .padding({ left: 24, right: 24, top: 16 })
      }

      if (this.voiceErrorMessage.trim()) {
        Text(this.voiceErrorMessage)
          .fontSize(13)
          .fontColor(ThemeManager.getInstance().colors.danger)
          .padding({ left: 24, right: 24, top: 12 })
      }

      if (this.voiceState === 'recording' || this.voiceState === 'starting' || this.voiceState === 'stopping') {
        Row() {
          Button(this.voiceActionLoading ? '处理中...' : '结束识别')
            .fontSize(14)
            .backgroundColor(ThemeManager.getInstance().colors.primary)
            .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
            .layoutWeight(1)
            .height(40)
            .onClick(async () => {
              await this.stopVoiceDictation()
            })

          Button('取消')
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
            .layoutWeight(1)
            .height(40)
            .margin({ left: 12 })
            .onClick(async () => {
              await this.closeVoiceDictationSheet()
            })
        }
        .width('100%')
        .padding({ left: 24, right: 24, top: 20, bottom: 16 })
      } else {
        Row() {
          Button('重新识别')
            .type(ButtonType.Normal)
            .backgroundColor(ThemeManager.getInstance().colors.surface)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)
            .height(40)
            .onClick(async () => {
              await this.startVoiceDictation()
            })

          Button('取消')
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
            .layoutWeight(1)
            .height(40)
            .margin({ left: 12 })
            .onClick(async () => {
              await this.closeVoiceDictationSheet()
            })
        }
        .width('100%')
        .padding({ left: 24, right: 24, top: 20, bottom: 12 })

        if (this.voiceTranscript.trim()) {
          Row() {
            Button('直接插入')
              .backgroundColor(ThemeManager.getInstance().colors.primary)
              .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
              .layoutWeight(1)
              .height(40)
              .enabled(!this.voiceActionLoading)
              .onClick(() => {
                this.applyVoiceDictationText()
              })

            Button('润色后插入')
              .backgroundColor(ThemeManager.getInstance().colors.surface)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
              .height(40)
              .margin({ left: 12 })
              .enabled(!this.voiceActionLoading)
              .onClick(async () => {
                await this.applyVoiceDictationPolish()
              })
          }
          .width('100%')
          .padding({ left: 24, right: 24, bottom: 12 })

          Row() {
            Button('转为待办')
              .backgroundColor(ThemeManager.getInstance().colors.surface)
              .fontColor(ThemeManager.getInstance().colors.primary)
              .layoutWeight(1)
              .height(40)
              .enabled(!this.voiceActionLoading)
              .onClick(async () => {
                await this.applyVoiceDictationTodos()
              })
          }
          .width('100%')
          .padding({ left: 24, right: 24, bottom: 20 })
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeManager.getInstance().colors.bg)
  }

  async startAnalysis() {
    if (!this.textToAnalyze.trim()) {
      return
    }

    this.isAnalyzing = true
    this.analysisResult = ''

    try {
      if (this.analysisMode === 'summarize') {
        await AIService.getInstance().summarizeText(this.textToAnalyze, (chunk: string) => {
          this.analysisResult += chunk
        })
      } else if (this.analysisMode === 'polish') {
        await AIService.getInstance().polishText(this.textToAnalyze, this.polishRequirement, (chunk: string) => {
          this.analysisResult += chunk
        })
      } else {
        await AIService.getInstance().expandText(this.textToAnalyze, this.expandRequirement, (chunk: string) => {
          this.analysisResult += chunk
        })
      }
    } catch (error) {
      this.showToastMessage('分析失败，请稍后重试')
    } finally {
      this.isAnalyzing = false
    }
  }

  copyResult() {
    try {
      const pasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.analysisResult)
      const systemPasteboard = pasteboard.getSystemPasteboard()
      systemPasteboard.setData(pasteData, () => {
        this.showToastMessage('已复制到剪贴板')
      })
    } catch (error) {
      this.showToastMessage('复制失败')
    }
  }

  openTodoGeneration() {
    this.suggestedTodos = []
    this.selectedTodosToAdd = []
    this.isGeneratingTodos = false
    this.hasTriedGenerateTodos = false
    this.showTodoGeneration = true
  }

  async loadSuggestedTodos() {
    this.isGeneratingTodos = true
    this.hasTriedGenerateTodos = true
    try {
      const fullContent = [this.title, this.content].filter(Boolean).join('\n\n')
      const todos = await AIService.getInstance().generateTodos(fullContent)

      // 去重：排除已经存在的待办项
      const filteredTodos = todos.filter(todo => !this.todoTexts.includes(todo))

      this.suggestedTodos = filteredTodos
      this.selectedTodosToAdd = filteredTodos.map(() => true)
    } catch (error) {
      this.showToastMessage('AI分析失败，请稍后重试')
    } finally {
      this.isGeneratingTodos = false
    }
  }

  async addSelectedTodos() {
    const todosToAdd = this.suggestedTodos.filter((_, index) => this.selectedTodosToAdd[index])

    let addedCount = 0
    for (const todo of todosToAdd) {
      if (!this.todoTexts.includes(todo)) {
        this.todoTexts = [...this.todoTexts, todo]
        this.todoChecked = [...this.todoChecked, false]
        addedCount++
      }
    }

    this.debounceSave()

    if (addedCount > 0) {
      this.showToastMessage(`已添加 ${addedCount} 个待办项`)
    } else {
      this.showToastMessage('没有新增待办项')
    }
  }
}
