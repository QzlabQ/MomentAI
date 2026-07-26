import { Note, Todo, TodoStatus } from '../models/Note'
import { DataService } from '../services/DataService'
import { buildNoteDisplayTitle, buildNotePreviewText } from '../services/NotePreviewText'
import { DateTimeFormatter } from '../utils/DateTimeFormatter'
import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'

@Entry
@ComponentV2
struct TrashPage {
  @Local notes: Note[] = []
  @Local todos: Todo[] = []
  @Local isLoading: boolean = true
  @Local currentTab: number = 0 // 0 笔记，1 待办
  @Local isNotesEditMode: boolean = false
  @Local isTodosEditMode: boolean = false
  @Local selectedNoteIds: string[] = []
  @Local selectedTodoIds: string[] = []
  @Local pressedEditButton: string = ''
  @Local pressedTab: number = -1
  private tabsController: TabsController = new TabsController()
  private uiContext: UIContext | null = null
  private hasInitialized: boolean = false

  async onPageShow() {
    this.uiContext = this.getUIContext()
    if (!this.hasInitialized) {
      const params = this.uiContext?.getRouter().getParams() as Record<string, Object>
      if (params && params['initialTab'] !== undefined) {
        this.currentTab = params['initialTab'] as number
      }
      this.hasInitialized = true
    }
    await this.loadTrash()
  }

  async loadTrash(): Promise<void> {
    this.isLoading = true
    const trashedNotes = await DataService.getInstance().getTrashedNotes()
    const trashedTodos = await DataService.getInstance().getTrashedTodos()
    this.notes = trashedNotes
    this.todos = trashedTodos
    this.isLoading = false
  }

  async restoreNote(noteId: string): Promise<void> {
    if (this.uiContext) {
      this.uiContext.showAlertDialog({
        title: '恢复笔记',
        message: '确定要恢复这条笔记吗？',
        autoCancel: true,
        buttons: [
          {
            value: '取消',
            action: () => {
            }
          },
          {
            value: '恢复',
            style: DialogButtonStyle.HIGHLIGHT,
            action: async () => {
              await DataService.getInstance().restoreNoteFromTrash(noteId)
              await this.loadTrash()
            }
          }
        ],
        cancel: () => {
        }
      })
    }
  }

  async permanentlyDeleteNote(noteId: string): Promise<void> {
    if (this.uiContext) {
      this.uiContext.showAlertDialog({
        title: '永久删除',
        message: '确定要永久删除这条笔记吗？此操作不可恢复！',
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
              await DataService.getInstance().permanentlyDeleteNote(noteId)
              await this.loadTrash()
            }
          }
        ],
        cancel: () => {
        }
      })
    }
  }

  async restoreTodo(todoId: string): Promise<void> {
    if (this.uiContext) {
      this.uiContext.showAlertDialog({
        title: '恢复待办',
        message: '确定要恢复这条待办吗？',
        autoCancel: true,
        buttons: [
          {
            value: '取消',
            action: () => {
            }
          },
          {
            value: '恢复',
            style: DialogButtonStyle.HIGHLIGHT,
            action: async () => {
              await DataService.getInstance().restoreTodoFromTrash(todoId)
              await this.loadTrash()
            }
          }
        ],
        cancel: () => {
        }
      })
    }
  }

  async permanentlyDeleteTodo(todoId: string): Promise<void> {
    if (this.uiContext) {
      this.uiContext.showAlertDialog({
        title: '永久删除',
        message: '确定要永久删除这条待办吗？此操作不可恢复！',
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
              await DataService.getInstance().permanentlyDeleteTodo(todoId)
              await this.loadTrash()
            }
          }
        ],
        cancel: () => {
        }
      })
    }
  }

  toggleNotesEditMode(): void {
    const newMode = !this.isNotesEditMode
    this.getUIContext().animateTo({ duration: 300, curve: Curve.EaseInOut }, () => {
      this.isNotesEditMode = newMode
      if (!newMode) {
        this.selectedNoteIds = []
      }
    })
  }

  toggleTodosEditMode(): void {
    const newMode = !this.isTodosEditMode
    this.getUIContext().animateTo({ duration: 300, curve: Curve.EaseInOut }, () => {
      this.isTodosEditMode = newMode
      if (!newMode) {
        this.selectedTodoIds = []
      }
    })
  }

  toggleNoteSelection(noteId: string): void {
    const index = this.selectedNoteIds.indexOf(noteId)
    if (index !== -1) {
      const newIds = [...this.selectedNoteIds]
      newIds.splice(index, 1)
      this.selectedNoteIds = newIds
    } else {
      this.selectedNoteIds = [...this.selectedNoteIds, noteId]
    }
  }

  toggleTodoSelection(todoId: string): void {
    const index = this.selectedTodoIds.indexOf(todoId)
    if (index !== -1) {
      const newIds = [...this.selectedTodoIds]
      newIds.splice(index, 1)
      this.selectedTodoIds = newIds
    } else {
      this.selectedTodoIds = [...this.selectedTodoIds, todoId]
    }
  }

  selectAllNotes(): void {
    if (this.selectedNoteIds.length === this.notes.length) {
      this.selectedNoteIds = []
    } else {
      this.selectedNoteIds = this.notes.map(note => note.id)
    }
  }

  selectAllTodos(): void {
    if (this.selectedTodoIds.length === this.todos.length) {
      this.selectedTodoIds = []
    } else {
      this.selectedTodoIds = this.todos.map(todo => todo.id)
    }
  }

  async batchRestoreNotes(): Promise<void> {
    if (this.selectedNoteIds.length === 0 || !this.uiContext) {
      return
    }
    this.uiContext.showAlertDialog({
      title: '批量恢复',
      message: `确定要恢复选中的 ${this.selectedNoteIds.length} 条笔记吗？`,
      autoCancel: true,
      buttons: [
        {
          value: '取消',
          action: () => {
          }
        },
        {
          value: '恢复',
          style: DialogButtonStyle.HIGHLIGHT,
          action: async () => {
            for (const noteId of this.selectedNoteIds) {
              await DataService.getInstance().restoreNoteFromTrash(noteId)
            }
            this.selectedNoteIds = []
            this.isNotesEditMode = false
            await this.loadTrash()
          }
        }
      ],
      cancel: () => {
      }
    })
  }

  async batchRestoreTodos(): Promise<void> {
    if (this.selectedTodoIds.length === 0 || !this.uiContext) {
      return
    }
    this.uiContext.showAlertDialog({
      title: '批量恢复',
      message: `确定要恢复选中的 ${this.selectedTodoIds.length} 条待办吗？`,
      autoCancel: true,
      buttons: [
        {
          value: '取消',
          action: () => {
          }
        },
        {
          value: '恢复',
          style: DialogButtonStyle.HIGHLIGHT,
          action: async () => {
            for (const todoId of this.selectedTodoIds) {
              await DataService.getInstance().restoreTodoFromTrash(todoId)
            }
            this.selectedTodoIds = []
            this.isTodosEditMode = false
            await this.loadTrash()
          }
        }
      ],
      cancel: () => {
      }
    })
  }

  async batchDeleteNotes(): Promise<void> {
    if (this.selectedNoteIds.length === 0 || !this.uiContext) {
      return
    }
    this.uiContext.showAlertDialog({
      title: '永久删除',
      message: `确定要永久删除选中的 ${this.selectedNoteIds.length} 条笔记吗？此操作不可恢复！`,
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
            for (const noteId of this.selectedNoteIds) {
              await DataService.getInstance().permanentlyDeleteNote(noteId)
            }
            this.selectedNoteIds = []
            this.isNotesEditMode = false
            await this.loadTrash()
          }
        }
      ],
      cancel: () => {
      }
    })
  }

  async batchDeleteTodos(): Promise<void> {
    if (this.selectedTodoIds.length === 0 || !this.uiContext) {
      return
    }
    this.uiContext.showAlertDialog({
      title: '永久删除',
      message: `确定要永久删除选中的 ${this.selectedTodoIds.length} 条待办吗？此操作不可恢复！`,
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
            for (const todoId of this.selectedTodoIds) {
              await DataService.getInstance().permanentlyDeleteTodo(todoId)
            }
            this.selectedTodoIds = []
            this.isTodosEditMode = false
            await this.loadTrash()
          }
        }
      ],
      cancel: () => {
      }
    })
  }

  formatDate(timestamp: number): string {
    return DateTimeFormatter.formatFullDateTime(new Date(timestamp))
  }

  getStatusText(status: string): string {
    switch (status) {
      case 'completed':
        return '已完成'
      default:
        return '待处理'
    }
  }

  getStatusColor(status: string): string {
    switch (status) {
      case 'completed':
        return ThemeManager.getInstance().colors.success
      default:
        return ThemeManager.getInstance().colors.textSecondary
    }
  }

  getStatusBgColor(status: string): string {
    switch (status) {
      case 'completed':
        return ThemeManager.getInstance().colors.successSoft
      default:
        return ThemeManager.getInstance().colors.surfaceSoft
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Blank()
          .height(56)

        Row() {
          if ((this.currentTab === 0 && this.isNotesEditMode) || (this.currentTab === 1 && this.isTodosEditMode)) {
            Button() {
              Text('取消')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.primary)
            }
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              if (this.currentTab === 0) {
                this.toggleNotesEditMode()
              } else {
                this.toggleTodosEditMode()
              }
            })

            Text(`已选 ${this.currentTab === 0 ? this.selectedNoteIds.length : this.selectedTodoIds.length} 项`)
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
              .textAlign(TextAlign.Center)

            Button() {
              Text('全选')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.primary)
            }
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              if (this.currentTab === 0) {
                this.selectAllNotes()
              } else {
                this.selectAllTodos()
              }
            })
          } else {
            Button() {
              Image($r('app.media.return'))
                .width(24)
                .height(24)
            }
            .type(ButtonType.Normal)
            .backgroundColor(ThemeManager.getInstance().colors.surface)
            .width(44)
            .height(44)
            .borderRadius(12)
            .onClick(() => {
              if (this.uiContext) {
                this.uiContext.getRouter().back()
              }
            })

            Column() {
              Text('回收站')
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .width('100%')

              Text(this.currentTab === 0 ? `${this.notes.length} 条笔记待处理` : `${this.todos.length} 条待办待处理`)
                .fontSize(13)
                .fontColor(ThemeManager.getInstance().colors.textTertiary)
                .width('100%')
                .margin({ top: 3 })
            }
              .layoutWeight(1)
              .padding({ left: 12 })
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
        .alignItems(VerticalAlign.Center)
        .padding({ left: DeviceUtils.getPageSidePadding(), bottom: 14, right: DeviceUtils.getPageSidePadding() })

        if (!this.isNotesEditMode && !this.isTodosEditMode) {
          Row() {
            this.SegmentTabBuilder(0, '笔记')
            this.SegmentTabBuilder(1, '待办')
          }
          .width('auto')
          .height(42)
          .padding(4)
          .backgroundColor(ThemeManager.getInstance().colors.surface)
          .border({ width: 1, color: ThemeManager.getInstance().colors.border })
          .borderRadius(14)
          .margin({ left: DeviceUtils.getPageSidePadding(), bottom: 14 })
        }

        Tabs({ barPosition: BarPosition.Start, index: this.currentTab, controller: this.tabsController }) {
          TabContent() {
            if (this.isLoading) {
              Column() {
                LoadingProgress()
                  .width(48)
                  .height(48)
                  .color(ThemeManager.getInstance().colors.primary)
                Text('加载中...')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .margin({ top: 12 })
              }
              .layoutWeight(1)
              .width('100%')
              .justifyContent(FlexAlign.Center)
            } else if (this.notes.length === 0) {
              Column() {
                Column() {
                  Text('📝')
                    .fontSize(64)
                    .margin({ bottom: 16 })
                  Text('回收站暂无笔记')
                    .fontSize(16)
                    .fontColor(ThemeManager.getInstance().colors.textSecondary)
                    .fontWeight(FontWeight.Medium)
                  Text('删除的笔记会在这里保留')
                    .fontSize(14)
                    .fontColor(ThemeManager.getInstance().colors.textTertiary)
                    .margin({ top: 4 })
                }
                .width('100%')
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
              }
              .layoutWeight(1)
              .width('100%')
            } else {
              List({ space: 0 }) {
                ForEach(this.notes, (note: Note, index: number) => {
                  ListItem() {
                    Column() {
                      Row() {
                        if (this.isNotesEditMode) {
                          Stack() {
                            if (this.selectedNoteIds.includes(note.id)) {
                              Circle()
                                .width(24)
                                .height(24)
                                .fill(ThemeManager.getInstance().colors.primary)
                              Text('✓')
                                .fontSize(14)
                                .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                                .fontWeight(FontWeight.Bold)
                            } else {
                              Circle()
                                .width(24)
                                .height(24)
                                .fill(Color.Transparent)
                                .stroke(ThemeManager.getInstance().colors.textTertiary)
                                .strokeWidth(2)
                            }
                          }
                          .width(24)
                          .height(24)
                          .margin({ right: 12 })
                          .onClick(() => {
                            this.toggleNoteSelection(note.id)
                          })
                        }

                        Column() {
                          Text(buildNoteDisplayTitle(note.title, note.content, '无标题'))
                            .fontSize(18)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(ThemeManager.getInstance().colors.textPrimary)
                            .width('100%')
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })

                          if (buildNotePreviewText(note.content, !note.title)) {
                            Text(buildNotePreviewText(note.content, !note.title))
                              .fontSize(14)
                              .fontColor(ThemeManager.getInstance().colors.textSecondary)
                              .width('100%')
                              .maxLines(2)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                              .margin({ top: 4 })
                          }

                          if (note.tags.length > 0) {
                            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
                              ForEach(note.tags.slice(0, 3), (tag: string) => {
                                Text(tag)
                                  .fontSize(12)
                                  .fontColor(ThemeManager.getInstance().colors.primary)
                                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                                  .backgroundColor(ThemeManager.getInstance().colors.primarySoft)
                                  .borderRadius(8)
                                  .margin({ right: 6, top: 10 })
                              }, (tag: string) => tag)
                            }
                            .width('100%')
                          }

                          if (note.deletedAt) {
                            Text(`删除于 ${this.formatDate(note.deletedAt)}`)
                              .fontSize(12)
                              .fontColor(ThemeManager.getInstance().colors.textTertiary)
                              .width('100%')
                              .margin({ top: 8 })
                          }
                        }
                        .layoutWeight(1)
                        .onClick(() => {
                          if (this.isNotesEditMode) {
                            this.toggleNoteSelection(note.id)
                          } else {
                            if (this.uiContext) {
                              this.uiContext.getRouter().pushUrl({
                                url: 'pages/NoteEdit',
                                params: {
                                  noteId: note.id,
                                  isPreview: true
                                }
                              })
                            }
                          }
                        })
                      }
                      .width('100%')
                      .padding({ left: 16, right: 16, top: 16, bottom: 16 })
                    }
                    .width('100%')
                    .backgroundColor(ThemeManager.getInstance().colors.surface)
                    .border({ width: this.selectedNoteIds.includes(note.id) ? 2 : 1, color: this.selectedNoteIds.includes(note.id) ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.border })
                    .borderRadius(14)
                    .margin({ bottom: 10 })
                    .gesture(
                      LongPressGesture({ repeat: false, duration: 500 })
                        .onAction(() => {
                          if (this.currentTab === 0 && !this.isNotesEditMode) {
                            this.toggleNotesEditMode()
                            this.toggleNoteSelection(note.id)
                          }
                        })
                    )
                  }
                  .width('100%')
                }, (note: Note) => note.id)
              }
              .layoutWeight(1)
              .width('100%')
              .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
              .padding({ left: DeviceUtils.getListSidePadding(), right: DeviceUtils.getListSidePadding(), bottom: this.isNotesEditMode ? 68 : 0 })
            }
          }
          .tabBar(this.TabBarBuilder(0, '笔记'))

          TabContent() {
            if (this.isLoading) {
              Column() {
                LoadingProgress()
                  .width(48)
                  .height(48)
                  .color(ThemeManager.getInstance().colors.primary)
                Text('加载中...')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .margin({ top: 12 })
              }
              .layoutWeight(1)
              .width('100%')
              .justifyContent(FlexAlign.Center)
            } else if (this.todos.length === 0) {
              Column() {
                Column() {
                  Text('✅')
                    .fontSize(64)
                    .margin({ bottom: 16 })
                  Text('回收站暂无待办')
                    .fontSize(16)
                    .fontColor(ThemeManager.getInstance().colors.textSecondary)
                    .fontWeight(FontWeight.Medium)
                  Text('删除的待办会在这里保留')
                    .fontSize(14)
                    .fontColor(ThemeManager.getInstance().colors.textTertiary)
                    .margin({ top: 4 })
                }
                .width('100%')
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
              }
              .layoutWeight(1)
              .width('100%')
            } else {
              List({ space: 0 }) {
                ForEach(this.todos, (todo: Todo) => {
                  ListItem() {
                    Column() {
                      Row() {
                        if (this.isTodosEditMode) {
                          Stack() {
                            if (this.selectedTodoIds.includes(todo.id)) {
                              Circle()
                                .width(24)
                                .height(24)
                                .fill(ThemeManager.getInstance().colors.primary)
                              Text('✓')
                                .fontSize(14)
                                .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                                .fontWeight(FontWeight.Bold)
                            } else {
                              Circle()
                                .width(24)
                                .height(24)
                                .fill(Color.Transparent)
                                .stroke(ThemeManager.getInstance().colors.textTertiary)
                                .strokeWidth(2)
                            }
                          }
                          .width(24)
                          .height(24)
                          .margin({ right: 12 })
                          .onClick(() => {
                            this.toggleTodoSelection(todo.id)
                          })
                        }

                        Text(todo.title)
                          .fontSize(18)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(ThemeManager.getInstance().colors.textPrimary)
                          .layoutWeight(1)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })

                        Text(this.getStatusText(todo.status))
                          .fontSize(12)
                          .fontColor(this.getStatusColor(todo.status))
                          .fontWeight(FontWeight.Medium)
                          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                          .borderRadius(8)
                          .backgroundColor(this.getStatusBgColor(todo.status))
                          .margin({ left: 10 })
                      }
                      .width('100%')
                      .onClick(() => {
                        if (this.isTodosEditMode) {
                          this.toggleTodoSelection(todo.id)
                        }
                      })

                      if (todo.description) {
                        Text(todo.description)
                          .fontSize(14)
                          .fontColor(ThemeManager.getInstance().colors.textSecondary)
                          .width('100%')
                          .maxLines(2)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .margin({ top: 6 })
                          .lineHeight(20)
                      }

                      if (todo.deletedAt) {
                        Text(`删除于 ${this.formatDate(todo.deletedAt)}`)
                          .fontSize(12)
                          .fontColor(ThemeManager.getInstance().colors.textTertiary)
                          .width('100%')
                          .margin({ top: 10 })
                      }

                    }
                    .width('100%')
                    .padding({ left: 16, right: 16, top: 16, bottom: 16 })
                    .backgroundColor(ThemeManager.getInstance().colors.surface)
                    .border({ width: this.selectedTodoIds.includes(todo.id) ? 2 : 1, color: this.selectedTodoIds.includes(todo.id) ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.border })
                    .borderRadius(14)
                    .margin({ bottom: 10 })
                    .gesture(
                      LongPressGesture({ repeat: false, duration: 500 })
                        .onAction(() => {
                          if (this.currentTab === 1 && !this.isTodosEditMode) {
                            this.toggleTodosEditMode()
                            this.toggleTodoSelection(todo.id)
                          }
                        })
                    )
                  }
                }, (todo: Todo) => `${todo.id}-${todo.status}`)
              }
              .layoutWeight(1)
              .width('100%')
              .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
              .padding({ left: DeviceUtils.getListSidePadding(), right: DeviceUtils.getListSidePadding(), bottom: this.isTodosEditMode ? 68 : 0 })
              .scrollBar(BarState.Auto)
            }
          }
          .tabBar(this.TabBarBuilder(1, '待办'))
        }
        .onChange((index: number) => {
          this.currentTab = index
          this.isNotesEditMode = false
          this.isTodosEditMode = false
          this.selectedNoteIds = []
          this.selectedTodoIds = []
        })
        .barBackgroundColor(Color.Transparent)
        .barHeight(0)
        .animationDuration(300)
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(ThemeManager.getInstance().colors.bg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      if ((this.currentTab === 0 && this.isNotesEditMode) || (this.currentTab === 1 && this.isTodosEditMode)) {
        Column() {
          Divider()
            .color(ThemeManager.getInstance().colors.border)
            .strokeWidth(1)
          Row() {
            Column({ space: 4 }) {
              Image($r('app.media.restore'))
                .width(20)
                .height(20)
              Text('恢复')
                .fontSize(13)
                .fontColor((this.currentTab === 0 ? this.selectedNoteIds.length : this.selectedTodoIds.length) > 0 ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.textTertiary)
                .fontWeight((this.currentTab === 0 ? this.selectedNoteIds.length : this.selectedTodoIds.length) > 0 ? FontWeight.Medium : FontWeight.Normal)
            }
            .width('50%')
            .height(56)
            .justifyContent(FlexAlign.Center)
            .scale({ x: this.pressedEditButton === 'restore' ? 0.95 : 1, y: this.pressedEditButton === 'restore' ? 0.95 : 1 })
            .animation({ duration: 150, curve: Curve.EaseInOut })
            .onTouch((event) => {
              if (event.type === TouchType.Down) {
                this.pressedEditButton = 'restore'
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.pressedEditButton = ''
              }
            })
            .onClick(() => {
              if (this.currentTab === 0) {
                if (this.selectedNoteIds.length > 0) {
                  this.batchRestoreNotes()
                }
              } else {
                if (this.selectedTodoIds.length > 0) {
                  this.batchRestoreTodos()
                }
              }
            })

            Column({ space: 4 }) {
              Image($r('app.media.delete'))
                .width(20)
                .height(20)
              Text('删除')
                .fontSize(13)
                .fontColor((this.currentTab === 0 ? this.selectedNoteIds.length : this.selectedTodoIds.length) > 0 ? ThemeManager.getInstance().colors.danger : ThemeManager.getInstance().colors.textTertiary)
                .fontWeight((this.currentTab === 0 ? this.selectedNoteIds.length : this.selectedTodoIds.length) > 0 ? FontWeight.Medium : FontWeight.Normal)
            }
            .width('50%')
            .height(56)
            .justifyContent(FlexAlign.Center)
            .scale({ x: this.pressedEditButton === 'delete' ? 0.95 : 1, y: this.pressedEditButton === 'delete' ? 0.95 : 1 })
            .animation({ duration: 150, curve: Curve.EaseInOut })
            .onTouch((event) => {
              if (event.type === TouchType.Down) {
                this.pressedEditButton = 'delete'
              } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                this.pressedEditButton = ''
              }
            })
            .onClick(() => {
              if (this.currentTab === 0) {
                if (this.selectedNoteIds.length > 0) {
                  this.batchDeleteNotes()
                }
              } else {
                if (this.selectedTodoIds.length > 0) {
                  this.batchDeleteTodos()
                }
              }
            })
          }
          .width('100%')
          .height(64)
          .backgroundColor(ThemeManager.getInstance().colors.surface)
          .borderRadius({ topLeft: 12, topRight: 12 })
        }
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  SegmentTabBuilder(index: number, title: string) {
    Row() {
      Text(title)
        .fontSize(14)
        .fontWeight(this.currentTab === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.currentTab === index ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.textSecondary)

      Text(`${index === 0 ? this.notes.length : this.todos.length}`)
        .fontSize(12)
        .fontColor(this.currentTab === index ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.textTertiary)
        .margin({ left: 6 })
    }
    .height(34)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.currentTab === index ? ThemeManager.getInstance().colors.primarySoft : Color.Transparent)
    .borderRadius(10)
    .scale({ x: this.pressedTab === index ? 0.95 : 1, y: this.pressedTab === index ? 0.95 : 1 })
    .animation({ duration: 180, curve: Curve.EaseInOut })
    .onTouch((event) => {
      if (event.type === TouchType.Down) {
        this.pressedTab = index
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedTab = -1
      }
    })
    .onClick(() => {
      this.currentTab = index
      this.isNotesEditMode = false
      this.isTodosEditMode = false
      this.selectedNoteIds = []
      this.selectedTodoIds = []
      this.tabsController.changeIndex(index)
    })
    .animation({ duration: 220, curve: Curve.EaseInOut })
  }

  @Builder
  TabBarBuilder(index: number, title: string) {
    Column() {
      if (this.currentTab === index) {
        Text(title)
          .fontSize(16)
          .fontColor(ThemeManager.getInstance().colors.primary)
          .fontWeight(FontWeight.Medium)
      } else {
        Text(title)
          .fontSize(16)
          .fontColor(ThemeManager.getInstance().colors.textTertiary)
      }
    }
    .width('50%')
    .height(52)
    .justifyContent(FlexAlign.Center)
  }
}
