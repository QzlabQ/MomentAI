import { Note, Todo, TodoStatus, RepeatType } from '../models/Note'
import { DataService } from '../services/DataService'
import { DateTimeFormatter } from '../utils/DateTimeFormatter'
import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'
import { NoteEditView } from '../components/NoteEditView'
import { TodoEditView } from '../components/TodoEditView'
import { buildNoteDisplayTitle, buildNotePreviewText } from '../services/NotePreviewText'

interface NoteEditParam {
  noteId: string
}

interface TodoEditParam {
  todoId: string
}

@Entry
@ComponentV2
struct Index {
  @Local currentIndex: number = 0
  @Local notes: Note[] = []
  @Local todos: Todo[] = []
  @Local tags: string[] = []
  @Local isLoading: boolean = true
  @Local isNotesEditMode: boolean = false
  @Local selectedNoteIds: string[] = []
  @Local showNotesMenu: boolean = false
  @Local showTodoDeleteConfirm: boolean = false
  @Local todoToDelete: Todo | null = null
  private uiContext: UIContext | null = null
  private tabsController: TabsController = new TabsController()
  @Local isLargeScreen: boolean = false
  // 大屏笔记分屏：上下同时显示两条笔记
  @Local isNoteSplit: boolean = false
  @Local splitSecondNoteId: string = ''
  private navPathStack: NavPathStack = new NavPathStack()

  onBackPress(): boolean {
    // 处理笔记页面的编辑模式和菜单
    if (this.currentIndex === 0) {
      if (this.isNotesEditMode) {
        this.isNotesEditMode = false
        this.selectedNoteIds = []
        return true
      }
      if (this.showNotesMenu) {
        this.showNotesMenu = false
        return true
      }
    }
    // 处理待办页面的删除确认
    if (this.currentIndex === 1 && this.showTodoDeleteConfirm) {
      this.showTodoDeleteConfirm = false
      this.todoToDelete = null
      return true
    }
    return false
  }

  async aboutToAppear() {
    this.uiContext = this.getUIContext()
    this.isLargeScreen = DeviceUtils.isLargeScreen()
    const hostContext = this.uiContext?.getHostContext()
    if (hostContext) {
      await DataService.getInstance().init(hostContext)
    }
    // 恢复保存的 tab 索引
    const savedTab = await DataService.getInstance().getCurrentTab()
    this.currentIndex = savedTab
    await this.loadData(true) // 首次加载时使用强制刷新
    await this.loadTags()
  }

  async onPageShow() {
    // 仅在从其他页面返回时重新加载（aboutToAppear 已处理首次加载）
    if (!this.isLoading) {
      await this.loadData(true)
      await this.loadTags()
    }
  }

  async loadTags() {
    this.tags = await DataService.getInstance().getAllTags()
  }

  async loadData(forceRefresh: boolean = false): Promise<void> {
    this.isLoading = true
    
    // DataService.getNotes/getTodos 已通过 UIUtils.makeObserved 包装，可直接使用
    this.notes = await DataService.getInstance().getNotes()
    this.todos = await DataService.getInstance().getTodos()
    
    this.isLoading = false
  }

  async refreshAfterNoteSaved(): Promise<void> {
    await this.loadData(true)
    await this.loadTags()
  }

  async refreshAfterTodoSaved(): Promise<void> {
    await this.loadData(true)
  }

  handleFabClick(): void {
    if (this.currentIndex === 0) {
      this.navigateToNewNote()
    } else {
      this.navigateToNewTodo()
    }
  }

  openRecordingCapture(): void {
    if (this.uiContext) {
      this.uiContext.getRouter().pushUrl({
        url: 'pages/RecordingCapturePage'
      }).catch(() => {})
    }
  }

  openRecordingLibrary(): void {
    if (this.uiContext) {
      this.uiContext.getRouter().pushUrl({
        url: 'pages/RecordingLibraryPage'
      }).catch(() => {})
    }
  }

  openAssistantPage(focusText: string = ''): void {
    if (!this.uiContext) {
      return
    }

    const params: Record<string, Object> = {}
    const normalizedFocusText = focusText.trim()
    if (normalizedFocusText.length > 0) {
      params['focusText'] = normalizedFocusText
    }

    this.uiContext.getRouter().pushUrl({
      url: 'pages/AssistantPage',
      params
    }).catch(() => {})
  }

  openTrashPage(): void {
    if (this.uiContext) {
      this.uiContext.getRouter().pushUrl({
        url: 'pages/TrashPage'
      }).catch(() => {
        // TODO: Implement error handling.
      })
    }
  }

  openTrashPageWithTodoTab(): void {
    if (this.uiContext) {
      this.uiContext.getRouter().pushUrl({
        url: 'pages/TrashPage',
        params: { initialTab: 1 }
      }).catch(() => {
        // TODO: Implement error handling.
      })
    }
  }

  /**
   * 大屏分栏模式下打开二级页面。
   * 若右侧已有详情页，则替换而非压栈，保证详情层级始终只有一层，
   * 这样新建/打开其他笔记后只需一次返回即可回到列表。
   */
  pushDetail(name: string, param: object): void {
    const info = new NavPathInfo(name, param)
    if (this.navPathStack.size() > 0) {
      this.navPathStack.replacePath(info)
    } else {
      this.navPathStack.pushPath(info)
    }
  }

  navigateToNote(noteId: string): void {
    if (this.isLargeScreen && this.isNoteSplit) {
      // 分屏模式下，决定笔记放入哪个窗口
      this.placeNoteInSplit(noteId)
    } else if (this.isLargeScreen && this.navPathStack) {
      const param: NoteEditParam = { noteId: noteId }
      this.pushDetail('NoteEdit', param)
    } else if (this.uiContext) {
      const params: NoteEditParam = { noteId: noteId }
      this.uiContext.getRouter().pushUrl({
        url: 'pages/NoteEdit',
        params: params
      }).catch(() => {})
    }
  }

  /**
   * 分屏模式下决定笔记放入哪个窗口：
   * - 下方为空：直接放入下方。
   * - 上下都已有笔记：询问用户放入上方还是下方。
   */
  placeNoteInSplit(noteId: string): void {
    if (this.splitSecondNoteId === '') {
      this.splitSecondNoteId = noteId
      return
    }
    if (!this.uiContext) {
      this.splitSecondNoteId = noteId
      return
    }
    this.uiContext.showAlertDialog({
      title: '在哪个窗口打开',
      message: '右侧已显示两条笔记，请选择放入的窗口',
      autoCancel: true,
      buttons: [
        {
          value: '上方',
          action: () => {
            const param: NoteEditParam = { noteId: noteId }
            this.pushDetail('NoteEdit', param)
          }
        },
        {
          value: '下方',
          action: () => {
            this.splitSecondNoteId = noteId
          }
        }
      ],
      cancel: () => {
      }
    })
  }

  navigateToNewNote(): void {
    if (this.isLargeScreen && this.navPathStack) {
      const param: NoteEditParam = { noteId: '' }
      this.pushDetail('NoteEdit', param)
    } else if (this.uiContext) {
      this.uiContext.getRouter().pushUrl({ url: 'pages/NoteEdit' }).catch(() => {})
    }
  }

  navigateToTodo(todoId: string): void {
    if (this.isLargeScreen && this.navPathStack) {
      const param: TodoEditParam = { todoId: todoId }
      this.pushDetail('TodoEdit', param)
    } else if (this.uiContext) {
      const params: TodoEditParam = { todoId: todoId }
      this.uiContext.getRouter().pushUrl({
        url: 'pages/TodoEdit',
        params: params
      }).catch(() => {})
    }
  }

  navigateToNewTodo(): void {
    if (this.isLargeScreen && this.navPathStack) {
      const param: TodoEditParam = { todoId: '' }
      this.pushDetail('TodoEdit', param)
    } else if (this.uiContext) {
      this.uiContext.getRouter().pushUrl({ url: 'pages/TodoEdit' }).catch(() => {})
    }
  }

  getNoteIdFromParam(param: object): string {
    const p = param as NoteEditParam
    return p?.noteId ?? ''
  }

  getTodoIdFromParam(param: object): string {
    const p = param as TodoEditParam
    return p?.todoId ?? ''
  }

  @Builder
  PageMap(name: string, param: object) {
    if (name === 'NoteEdit') {
      NavDestination() {
        if (this.isLargeScreen && this.isNoteSplit) {
          Column() {
            NoteEditView({
              noteId: this.getNoteIdFromParam(param),
              isPreviewMode: false,
              showSplitButton: true,
              isSplitActive: true,
              keyboardOverlay: true,
              onToggleSplit: () => {
                this.isNoteSplit = false
                this.splitSecondNoteId = ''
              },
              onSaved: () => { this.refreshAfterNoteSaved() },
              onBack: () => { this.navPathStack.pop() }
            })
              .layoutWeight(1)

            Divider()
              .strokeWidth(6)
              .color(ThemeManager.getInstance().colors.surfaceSoft)

            if (this.splitSecondNoteId === '') {
              Column() {
                Text('点击左侧笔记在此打开')
                  .fontSize(15)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
              }
              .layoutWeight(1)
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .backgroundColor(ThemeManager.getInstance().colors.bg)
            } else {
              NoteEditView({
                noteId: this.splitSecondNoteId,
                isPreviewMode: false,
                compactTop: true,
                readOnly: this.getNoteIdFromParam(param) === this.splitSecondNoteId,
                onSaved: () => { this.refreshAfterNoteSaved() },
                onBack: () => {
                  this.isNoteSplit = false
                  this.splitSecondNoteId = ''
                }
              })
                .layoutWeight(1)
            }
          }
          .width('100%')
          .height('100%')
        } else {
          NoteEditView({
            noteId: this.getNoteIdFromParam(param),
            isPreviewMode: false,
            showSplitButton: this.isLargeScreen,
            isSplitActive: false,
            onToggleSplit: () => {
              this.splitSecondNoteId = ''
              this.isNoteSplit = true
            },
            onSaved: () => {
              this.refreshAfterNoteSaved()
            },
            onBack: () => {
              this.navPathStack.pop()
            }
          })
        }
      }
      .hideTitleBar(true)
    } else if (name === 'TodoEdit') {
      NavDestination() {
        TodoEditView({
          todoId: this.getTodoIdFromParam(param),
          onSaved: () => {
            this.refreshAfterTodoSaved()
          },
          onBack: () => {
            this.navPathStack.pop()
          }
        })
      }
      .hideTitleBar(true)
    }
  }

  /** 多选编辑状态下的删除悬浮按钮 */
  @Builder
  NotesDeleteFab() {
    Button() {
      Image($r('app.media.delete_white'))
        .width(24)
        .height(24)
    }
    .width(56)
    .height(56)
    .type(ButtonType.Circle)
    .backgroundColor(this.selectedNoteIds.length > 0 ? ThemeManager.getInstance().colors.danger : ThemeManager.getInstance().colors.border)
    .margin({ right: 24, bottom: 112 })
    .enabled(this.selectedNoteIds.length > 0)
    .transition(TransitionEffect.scale({ x: 0, y: 0 }).combine(
      TransitionEffect.rotate({ angle: -90 })
    ).animation({ duration: 300, curve: Curve.EaseInOut }))
    .onClick(() => {
      if (this.selectedNoteIds.length > 0 && this.uiContext) {
        this.uiContext.showAlertDialog(
          {
            title: '确认删除',
            message: `确定要删除选中的 ${this.selectedNoteIds.length} 条笔记吗？`,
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
                action: () => {
                  this.getUIContext().animateTo({ duration: 300, curve: Curve.EaseInOut }, async () => {
                    for (const noteId of this.selectedNoteIds) {
                      await DataService.getInstance().moveNoteToTrash(noteId)
                    }
                    const updatedNotes = await DataService.getInstance().getNotes()
                    this.notes = updatedNotes.filter(note => !this.selectedNoteIds.includes(note.id))
                    this.selectedNoteIds = []
                    this.isNotesEditMode = false
                  })
                }
              }
            ],
            cancel: () => {
            }
          }
        )
      }
    })
  }

  /** 普通状态下的新建悬浮按钮 */
  @Builder
  AddFab() {
    Button() {
      Text('+')
        .fontSize(24)
        .fontWeight(FontWeight.Medium)
    }
    .width(56)
    .height(56)
    .type(ButtonType.Circle)
    .backgroundColor(ThemeManager.getInstance().colors.primary)
    .margin({ right: 24, bottom: 112 })
    .transition(TransitionEffect.scale({ x: 0, y: 0 }).combine(
      TransitionEffect.rotate({ angle: 90 })
    ).animation({ duration: 300, curve: Curve.EaseInOut }))
    .onClick(() => {
      this.handleFabClick()
    })
  }

  build() {
    if (this.isLargeScreen) {
      // 大屏：Navigation 多栏模式
      Navigation(this.navPathStack) {
        Stack({ alignContent: Alignment.BottomEnd }) {
        // 左侧：Notion 风格侧边栏 + 列表区域
        Row() {
          this.SideBar()

          Tabs({ barPosition: BarPosition.Start, controller: this.tabsController, index: this.currentIndex }) {
            TabContent() {
              NotesPage({
                notes: this.notes,
                tags: this.tags,
                isLoading: this.isLoading,
                isEditMode: this.isNotesEditMode,
                selectedNoteIds: this.selectedNoteIds,
                showMenu: this.showNotesMenu,
                onNotesChange: (newNotes) => { this.notes = newNotes },
                onEditModeChange: (isEditMode) => { this.isNotesEditMode = isEditMode },
                onSelectedNoteIdsChange: (ids) => { this.selectedNoteIds = ids },
                onShowMenuChange: (show) => { this.showNotesMenu = show },
                onOpenTrash: () => { this.openTrashPage() },
                onOpenAssistant: () => { this.openAssistantPage() },
                onNavigateToNote: (noteId: string) => { this.navigateToNote(noteId) }
              })
            }
            TabContent() {
              TodoPage({
                todos: this.todos,
                showDeleteConfirm: this.showTodoDeleteConfirm,
                todoToDelete: this.todoToDelete,
                onTodosChange: (newTodos) => { this.todos = newTodos },
                onShowDeleteConfirmChange: (show) => { this.showTodoDeleteConfirm = show },
                onTodoToDeleteChange: (todo) => { this.todoToDelete = todo },
                onOpenTrash: () => { this.openTrashPageWithTodoTab() },
                onNavigateToTodo: (todoId: string) => { this.navigateToTodo(todoId) }
              })
            }
          }
          .onChange((index: number) => {
            this.currentIndex = index
            DataService.getInstance().saveCurrentTab(index)
          })
          .layoutWeight(1)
          .height('100%')
          .barMode(BarMode.Fixed)
          .barHeight(0)
          .scrollable(false)
          .animationDuration(150)
        }
        .width('100%')
        .height('100%')
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
          if (this.currentIndex === 0 && this.isNotesEditMode) {
            this.NotesDeleteFab()
          } else {
            this.AddFab()
          }
        }
        .width('100%')
        .height('100%')
      }
      .navDestination(this.PageMap)
      .mode(NavigationMode.Split)
      .navBarWidthRange([580, 760])
      .minContentWidth(420)
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    } else {
      // 小屏：原有布局
      Stack({ alignContent: Alignment.BottomEnd }) {
        Column() {
          Tabs({ barPosition: BarPosition.Start, controller: this.tabsController, index: this.currentIndex }) {
            TabContent() {
              NotesPage({
                notes: this.notes,
                tags: this.tags,
                isLoading: this.isLoading,
                isEditMode: this.isNotesEditMode,
                selectedNoteIds: this.selectedNoteIds,
                showMenu: this.showNotesMenu,
                onNotesChange: (newNotes) => {
                  this.notes = newNotes
                },
                onEditModeChange: (isEditMode) => {
                  this.isNotesEditMode = isEditMode
                },
                onSelectedNoteIdsChange: (ids) => {
                  this.selectedNoteIds = ids
                },
                onShowMenuChange: (show) => {
                  this.showNotesMenu = show
                },
                onOpenTrash: () => {
                  this.openTrashPage()
                },
                onOpenAssistant: () => {
                  this.openAssistantPage()
                },
                onNavigateToNote: (noteId: string) => {
                  this.navigateToNote(noteId)
                }
              })
            }

            TabContent() {
              TodoPage({
                todos: this.todos,
                showDeleteConfirm: this.showTodoDeleteConfirm,
                todoToDelete: this.todoToDelete,
                onTodosChange: (newTodos) => {
                  this.todos = newTodos
                },
                onShowDeleteConfirmChange: (show) => {
                  this.showTodoDeleteConfirm = show
                },
                onTodoToDeleteChange: (todo) => {
                  this.todoToDelete = todo
                },
                onOpenTrash: () => {
                  this.openTrashPageWithTodoTab()
                },
                onNavigateToTodo: (todoId: string) => {
                  this.navigateToTodo(todoId)
                }
              })
            }
          }
          .onChange((index: number) => {
            this.currentIndex = index
            DataService.getInstance().saveCurrentTab(index)
          })
          .width('100%')
          .layoutWeight(1)
          .barMode(BarMode.Fixed)
          .barHeight(0)
          .scrollable(true)
          .animationDuration(300)

          Divider()
            .color(ThemeManager.getInstance().colors.border)
            .strokeWidth(1)

          Row() {
            this.TabBarBuilder(0, '笔记', $r('app.media.note'))
            this.CenterRecordingButton()
            this.TabBarBuilder(1, '待办', $r('app.media.to_do'))
          }
          .width('100%')
          .height(76)
          .backgroundColor(ThemeManager.getInstance().colors.surface)
          .borderRadius({ topLeft: 12, topRight: 12 })
          
        }
        .width('100%')
        .height('100%')
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])

        // 编辑状态显示删除按钮，普通状态显示加号按钮
        if (this.currentIndex === 0 && this.isNotesEditMode) {
          this.NotesDeleteFab()
        } else {
          this.AddFab()
        }
      }
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
  }

  @Builder
  TabBarBuilder(index: number, title: string, icon: Resource) {
    Column({ space: 4 }) {
      Image(icon)
        .width(24)
        .height(24)
        .animation({ duration: 200, curve: Curve.EaseInOut })

      Text(title)
        .fontSize(13)
        .fontColor(this.currentIndex === index ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.textTertiary)
        .fontWeight(this.currentIndex === index ? FontWeight.Medium : FontWeight.Normal)
        .animation({ duration: 200, curve: Curve.EaseInOut })
    }
    .layoutWeight(1)
    .height(64)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.tabsController.changeIndex(index)
    })
  }

  @Builder
  CenterRecordingButton() {
    Column() {
      Button() {
        Image($r('app.media.microphone'))
          .width(22)
          .height(22)
      }
      .width(56)
      .height(56)
      .type(ButtonType.Circle)
      .backgroundColor(ThemeManager.getInstance().colors.primary)
      .shadow({
        radius: 18,
        color: ThemeManager.getInstance().colors.overlayLight,
        offsetX: 0,
        offsetY: 8
      })
      .onClick(() => {
        this.openRecordingCapture()
      })

      Text('录音')
        .fontSize(11)
        .fontColor(ThemeManager.getInstance().colors.textTertiary)
        .margin({ top: 4 })
    }
    .width(88)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .margin({ top: -18 })
  }

  /** Notion 风格侧边栏（仅大屏使用） */
  @Builder
  SideBar() {
    Column() {
      Row() {
        Text('Moment')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
      }
      .width('100%')
      .padding({ left: 12, top: 8, bottom: 16 })

      this.SideBarItem(0, '笔记', $r('app.media.note'))
      this.SideBarItem(1, '待办', $r('app.media.to_do'))

      this.SideBarAction('AI 助手', $r('app.media.ai'), () => {
        this.openAssistantPage()
      })
      Blank()
        .layoutWeight(1)

      Divider()
        .color(ThemeManager.getInstance().colors.border)
        .margin({ left: 12, right: 12, bottom: 6 })

      this.SideBarAction('回收站', $r('app.media.delete'), () => {
        if (this.currentIndex === 1) {
          this.openTrashPageWithTodoTab()
        } else {
          this.openTrashPage()
        }
      })
      this.SideBarAction('录音', $r('app.media.microphone'), () => {
        this.openRecordingCapture()
      })
      this.SideBarAction('录音库', $r('app.media.top'), () => {
        this.openRecordingLibrary()
      })
      this.SideBarAction('设置', $r('app.media.menu'), () => {
        this.getUIContext().getRouter().pushUrl({
          url: 'pages/Settings'
        }).catch(() => {
          // TODO: Implement error handling.
        })
      })
    }
    .width(180)
    .height('100%')
    .padding({ left: 8, right: 8, top: 48, bottom: 12 })
    .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
    .border({ width: { right: 1 }, color: { right: ThemeManager.getInstance().colors.border } })
  }

  /** 侧边栏主导航项（笔记 / 待办） */
  @Builder
  SideBarItem(index: number, title: string, icon: Resource) {
    Row({ space: 10 }) {
      Image(icon)
        .width(20)
        .height(20)
      Text(title)
        .fontSize(15)
        .fontColor(this.currentIndex === index ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.textPrimary)
        .fontWeight(this.currentIndex === index ? FontWeight.Medium : FontWeight.Normal)
        .layoutWeight(1)
    }
    .width('100%')
    .height(44)
    .padding({ left: 12, right: 12 })
    .borderRadius(10)
    .backgroundColor(this.currentIndex === index ? ThemeManager.getInstance().colors.primarySoft : Color.Transparent)
    .margin({ bottom: 4 })
    .onClick(() => {
      this.tabsController.changeIndex(index)
    })
  }

  /** 侧边栏工具项（回收站 / 设置） */
  @Builder
  SideBarAction(title: string, icon: Resource, action: () => void) {
    Row({ space: 10 }) {
      Image(icon)
        .width(20)
        .height(20)
      Text(title)
        .fontSize(15)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
        .layoutWeight(1)
    }
    .width('100%')
    .height(44)
    .padding({ left: 12, right: 12 })
    .borderRadius(10)
    .margin({ bottom: 4 })
    .onClick(() => {
      action()
    })
  }
}

@ComponentV2
struct NotesPage {
  @Param @Require notes: Note[]
  @Param @Require tags: string[]
  @Param @Require isLoading: boolean
  @Param @Require isEditMode: boolean
  @Param @Require selectedNoteIds: string[]
  @Param @Require showMenu: boolean
  @Event onNotesChange: (newNotes: Note[]) => void
  @Event onEditModeChange: (isEditMode: boolean) => void
  @Event onSelectedNoteIdsChange: (ids: string[]) => void
  @Event onShowMenuChange: (show: boolean) => void
  @Event onOpenTrash: () => void
  @Event onOpenAssistant: () => void
  @Event onNavigateToNote: (noteId: string) => void
  @Local selectedTags: string[] = []
  @Local sortBy: 'createdAt' | 'updatedAt' = 'updatedAt'
  @Local longPressNoteId: string = ''
  @Local pressedTag: string = ''
  @Local showTagFilter: boolean = false
  private uiContext: UIContext | null = null
  private noteScroller: Scroller = new Scroller()

  async aboutToAppear() {
    this.uiContext = this.getUIContext()
  }

  toggleEditMode(): void {
    const newMode = !this.isEditMode
    this.getUIContext().animateTo({ duration: 300, curve: Curve.EaseInOut }, () => {
      this.onEditModeChange(newMode)
      if (!newMode) {
        this.onSelectedNoteIdsChange([])
      }
      this.onShowMenuChange(false)
    })
  }

  toggleNoteSelection(noteId: string): void {
    const index = this.selectedNoteIds.indexOf(noteId)
    let newIds: string[]
    if (index !== -1) {
      newIds = [...this.selectedNoteIds]
      newIds.splice(index, 1)
    } else {
      newIds = [...this.selectedNoteIds, noteId]
    }
    this.onSelectedNoteIdsChange(newIds)
  }

  selectAllNotes(): void {
    const filteredNotes = this.getFilteredNotes()
    let newIds: string[]
    if (this.selectedNoteIds.length === filteredNotes.length) {
      newIds = []
    } else {
      newIds = filteredNotes.map(note => note.id)
    }
    this.onSelectedNoteIdsChange(newIds)
  }

  formatDate(timestamp: number): string {
    const date = new Date(timestamp)
    const now = new Date()
    
    // 清除时间部分，只比较日期
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
    const dateOnly = new Date(date.getFullYear(), date.getMonth(), date.getDate())
    const dayDiff = today.getTime() - dateOnly.getTime()
    const day = 24 * 60 * 60 * 1000

    if (dayDiff === 0) {
      return DateTimeFormatter.formatTime(date)
    } else if (dayDiff === day) {
      return '昨天'
    } else {
      return DateTimeFormatter.formatShortDate(date)
    }
  }

  getFilteredNotes(): Note[] {
    let filtered = [...this.notes]

    if (this.selectedTags.length > 0) {
      filtered = filtered.filter(note => 
        this.selectedTags.some(tag => note.tags.includes(tag))
      )
    }

    filtered.sort((a, b) => {
      if (this.sortBy === 'createdAt') {
        return b.createdAt - a.createdAt
      } else {
        return b.updatedAt - a.updatedAt
      }
    })

    return filtered
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column() {
        // 安全区域占位
        Blank()
          .height(48)
        
        Row() {
          if (this.isEditMode) {
            Button() {
              Text('取消')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.primary)
            }
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              this.toggleEditMode()
            })

            Text(`已选 ${this.selectedNoteIds.length} 项`)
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
              this.selectAllNotes()
            })
          } else {
            Text('笔记')
              .fontSize(30)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)

            Row() {
              Button() {
                Row({ space: 6 }) {
                  Image($r('app.media.ai'))
                    .width(16)
                    .height(16)
                  Text('AI 助手')
                    .fontSize(14)
                    .fontColor(ThemeManager.getInstance().colors.primary)
                }
              }
              .type(ButtonType.Normal)
              .backgroundColor(ThemeManager.getInstance().colors.primarySoft)
              .borderRadius(10)
              .height(36)
              .padding({ left: 14, right: 14 })
              .margin({ right: 12 })
              .onClick(() => {
                this.onOpenAssistant()
              })

              Button() {
                Image($r('app.media.search'))
                  .width(24)
                  .height(24)
              }
              .type(ButtonType.Circle)
              .backgroundColor(ThemeManager.getInstance().colors.surface)
              .width(40)
              .height(40)
              .margin({ right: 12 })
              .onClick(() => {
                if (this.uiContext) {
                  this.uiContext.getRouter().pushUrl({
                    url: 'pages/SearchPage'
                  }).catch(() => {
                    // TODO: Implement error handling.
                  })
                }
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
              .id('menuButton')
              .onClick(() => {
                  this.onShowMenuChange(!this.showMenu)
                })
            }
          }
        }
        .width('100%')
        .height(76)
        .padding({ left: 24, bottom: 0, right: 20 })

        Row() {
          Button() {
            Row() {
              Image($r('app.media.label_setting'))
                .width(16)
                .height(16)
                .fillColor(ThemeManager.getInstance().colors.primary)
              Text('标签管理')
                .fontSize(14)
                .fontColor(ThemeManager.getInstance().colors.primary)
                .margin({ left: 6 })
            }
          }
          .type(ButtonType.Normal)
          .backgroundColor(ThemeManager.getInstance().colors.primarySoft)
          .borderRadius(10)
          .height(36)
          .padding({ left: 14, right: 14 })
          .margin({ right: 8 })
          .onClick(() => {
            if (this.uiContext) {
              this.uiContext.getRouter().pushUrl({
                url: 'pages/TagManage'
              }).catch(() => {
                // TODO: Implement error handling.
              })
            }
          })
          
          Row() {
            Text('全部')
              .fontSize(14)
              .fontColor(this.selectedTags.length === 0 ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
          }
          .height(36)
          .padding({ left: 16, right: 16 })
          .backgroundColor(this.selectedTags.length === 0 ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surface)
          .border({ width: 1, color: this.selectedTags.length === 0 ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.border })
          .borderRadius(10)
          .margin({ right: 8 })
          .scale({ x: this.pressedTag === '__all__' ? 0.95 : 1, y: this.pressedTag === '__all__' ? 0.95 : 1 })
          .animation({ duration: 150, curve: Curve.EaseInOut })
          .onTouch((event) => {
            if (event.type === TouchType.Down) {
              this.pressedTag = '__all__'
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.pressedTag = ''
            }
          })
          .onClick(() => {
            this.selectedTags = []
          })

          Button() {
            Row() {
              Image($r('app.media.filter'))
                .width(16)
                .height(16)
                .fillColor(this.selectedTags.length > 0 ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.primary)
              if (this.selectedTags.length > 0) {
                Text(this.selectedTags.length.toString())
                  .fontSize(12)
                  .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
                  .margin({ left: 4 })
              }
            }
          }
          .type(ButtonType.Normal)
          .backgroundColor(this.selectedTags.length > 0 ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.primarySoft)
          .borderRadius(10)
          .height(36)
          .padding({ left: 14, right: 14 })
          .onClick(() => {
            this.showTagFilter = true
          })

          Blank()
            .layoutWeight(1)

          Button() {
            Row() {
              Text('★')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.warning)
            }
          }
          .type(ButtonType.Normal)
          .backgroundColor(ThemeManager.getInstance().colors.surface)
          .border({ width: 1, color: ThemeManager.getInstance().colors.border })
          .borderRadius(10)
          .height(36)
          .padding({ left: 14, right: 14 })
          .onClick(() => {
            if (this.uiContext) {
              this.uiContext.getRouter().pushUrl({
                url: 'pages/Favorites'
              }).catch(() => {
                // TODO: Implement error handling.
              })
            }
          })
        }
        .width('100%')
        .padding({ left: 24, right: 24 })
        .margin({ bottom: 8 })

        Divider()
          .color(Color.Transparent)
          .margin({ bottom: 8 })

        if (this.isLoading) {
          Column() {
            LoadingProgress()
              .width(40)
              .height(40)
              .color(ThemeManager.getInstance().colors.primary)
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.getFilteredNotes().length === 0) {
          Column() {
            Column() {
              Text('📝')
                .fontSize(64)
                .margin({ bottom: 16 })
              Text(this.selectedTags.length > 0 ? '该标签组合下没有笔记' : '开始记录你的想法')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.textSecondary)
                .margin({ bottom: 4 })
              Text(this.selectedTags.length > 0 ? '请选择其他标签组合或创建新笔记' : '点击右下角按钮创建第一篇笔记')
                .fontSize(14)
                .fontColor(ThemeManager.getInstance().colors.textTertiary)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          Column() {
            List({ space: 0, scroller: this.noteScroller }) {
              ForEach(this.getFilteredNotes(), (note: Note, index: number) => {
                ListItem() {
                  Column() {
                    Row() {
                      if (this.isEditMode) {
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
                        Column() {
                          Text(buildNoteDisplayTitle(note.title, note.content, ''))
                            .fontSize(18)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(ThemeManager.getInstance().colors.textPrimary)
                            .width('100%')
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })

                          if (note.content) {
                            NoteContent({
                              note: note,
                              skipFirstLine: !note.title
                            })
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

                          Text(this.formatDate(this.sortBy === 'createdAt' ? note.createdAt : note.updatedAt))
                            .fontSize(12)
                            .fontColor(ThemeManager.getInstance().colors.textTertiary)
                            .width('100%')
                            .margin({ top: 8 })
                        }
                        .width('100%')
                        .onClick(() => {
                          if (this.isEditMode) {
                            this.toggleNoteSelection(note.id)
                          } else {
                            this.onNavigateToNote(note.id)
                          }
                        })
                      }
                      .layoutWeight(1)
                    }
                    .width('100%')
                    .padding({ left: 16, right: 16, top: 16, bottom: 16 })
                    .backgroundColor(this.longPressNoteId === note.id ? ThemeManager.getInstance().colors.surfaceSoft : ThemeManager.getInstance().colors.surface)
                    .border({ width: this.selectedNoteIds.includes(note.id) ? 2 : 1, color: this.selectedNoteIds.includes(note.id) ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.border })
                    .borderRadius(14)
                    .margin({ bottom: 10 })
                    .animation({
                      duration: 200,
                      curve: Curve.EaseInOut
                    })
                    .onTouch((event) => {
                      if (event.type === TouchType.Down) {
                        this.longPressNoteId = note.id
                      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
                        this.longPressNoteId = ''
                      }
                    })
                    .gesture(
                      LongPressGesture({ repeat: false, duration: 500 })
                        .onAction(() => {
                          if (!this.isEditMode) {
                            this.toggleEditMode()
                            this.toggleNoteSelection(note.id)
                            this.longPressNoteId = ''
                          }
                        })
                    )
                  }
                  .width('100%')
                }
                .width('100%')
              }, (note: Note) => `${note.id}_${note.updatedAt}`)
            }
            .layoutWeight(1)
            .width('100%')
            .padding({ left: 16, right: 16 })
          }
          .layoutWeight(1)
          .width('100%')
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeManager.getInstance().colors.bg)

      if (this.showMenu && !this.isEditMode) {
        Column() {}
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            this.onShowMenuChange(false)
          })

        Column() {
          Row() {
            Text('编辑')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .onClick(() => {
            this.toggleEditMode()
          })

          Divider()
            .color(ThemeManager.getInstance().colors.border)

          Row() {
            Text('按创建时间排序')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.sortBy === 'createdAt') {
              Text('✓')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.primary)
                .fontWeight(FontWeight.Bold)
            }
          }
          .width('100%')
          .padding(12)
          .onClick(() => {
            this.sortBy = 'createdAt'
            this.onShowMenuChange(false)
          })

          Row() {
            Text('按修改时间排序')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.sortBy === 'updatedAt') {
              Text('✓')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.primary)
                .fontWeight(FontWeight.Bold)
            }
          }
          .width('100%')
          .padding(12)
          .onClick(() => {
            this.sortBy = 'updatedAt'
            this.onShowMenuChange(false)
          })

          Divider()
            .color(ThemeManager.getInstance().colors.border)

          Row() {
            Text('回收站')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .onClick(() => {
            this.onShowMenuChange(false)
            this.onOpenTrash()
          })

          Divider()
            .color(ThemeManager.getInstance().colors.border)

          Row() {
            Text('设置')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .onClick(() => {
            this.onShowMenuChange(false)
            if (this.uiContext) {
              this.uiContext.getRouter().pushUrl({
                url: 'pages/Settings'
              }).catch(() => {
                // TODO: Implement error handling.
              })
            }
          })
        }
        .width(196)
        .backgroundColor(ThemeManager.getInstance().colors.surface)
        .borderRadius(14)
        .border({ width: 1, color: ThemeManager.getInstance().colors.border })
        .margin({ top: 96, right: 20 })
      }

      if (this.showTagFilter) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column() {}
            .width('100%')
            .height('100%')
            .backgroundColor(ThemeManager.getInstance().colors.overlay)
            .onClick(() => {
              this.showTagFilter = false
            })

          Column() {
            Row() {
              Text('选择标签')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .layoutWeight(1)

              Button('确定')
                .type(ButtonType.Normal)
                .backgroundColor(Color.Transparent)
                .fontColor(ThemeManager.getInstance().colors.primary)
                .fontSize(16)
                .onClick(() => {
                  this.showTagFilter = false
                })
            }
            .width('100%')
            .padding({ left: 24, right: 24, top: 20, bottom: 12 })

            Scroll() {
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
                if (this.tags.length > 0) {
                  ForEach(this.tags, (tag: string) => {
                    Row() {
                      Text(tag)
                        .fontSize(14)
                        .fontColor(this.selectedTags.includes(tag) ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textSecondary)
                    }
                    .height(36)
                    .padding({ left: 16, right: 16 })
                    .backgroundColor(this.selectedTags.includes(tag) ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surface)
                    .border({ width: 1, color: this.selectedTags.includes(tag) ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.border })
                    .borderRadius(10)
                    .margin({ right: 8, bottom: 8 })
                    .onClick(() => {
                      const index = this.selectedTags.indexOf(tag)
                      if (index === -1) {
                        this.selectedTags = [...this.selectedTags, tag]
                      } else {
                        const newTags = [...this.selectedTags]
                        newTags.splice(index, 1)
                        this.selectedTags = newTags
                      }
                    })
                  }, (tag: string) => tag)
                } else {
                  Text('暂无标签')
                    .fontSize(14)
                    .fontColor(ThemeManager.getInstance().colors.textTertiary)
                }
              }
              .width('100%')
              .padding({ left: 24, right: 24, top: 8, bottom: 24 })
            }
            .layoutWeight(1)
            .constraintSize({ maxHeight: 300 })
          }
          .width('100%')
          .backgroundColor(ThemeManager.getInstance().colors.bg)
          .borderRadius({ topLeft: 20, topRight: 20 })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}

@ComponentV2
struct NoteContent {
  @Param @Require note: Note
  @Param skipFirstLine: boolean = false

  getFilteredContent(): string {
    return buildNotePreviewText(this.note.content, this.skipFirstLine)
  }

  build() {
    if (this.getFilteredContent() !== '') {
      Text(this.getFilteredContent())
        .fontSize(14)
        .fontColor(ThemeManager.getInstance().colors.textSecondary)
        .width('100%')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 4 })
    }
  }
}

@ComponentV2
struct TodoPage {
  @Param @Require todos: Todo[]
  @Param @Require showDeleteConfirm: boolean
  @Param @Require todoToDelete: Todo | null
  @Event onTodosChange: (newTodos: Todo[]) => void
  @Event onShowDeleteConfirmChange: (show: boolean) => void
  @Event onTodoToDeleteChange: (todo: Todo | null) => void
  @Event onOpenTrash: () => void
  @Event onNavigateToTodo: (todoId: string) => void
  @Local showMenu: boolean = false
  @Local completingTodoId: string = ''
  @Local calendarMonth: Date = new Date(new Date().getFullYear(), new Date().getMonth(), 1)
  @Local selectedDateKey: string = ''
  @Local calendarSlideX: number = 0
  @Local calendarViewportWidth: number = 320
  @Local isCalendarSliding: boolean = false
  @Local showMonthPickerDialog: boolean = false
  @Local monthPickerYear: number = new Date().getFullYear()
  @Local showRepeatChoiceDialog: boolean = false
  @Local repeatChoiceTitle: string = ''
  @Local repeatChoiceMessage: string = ''
  @Local repeatChoiceFirstLabel: string = ''
  @Local repeatChoiceSecondLabel: string = ''
  @Local repeatChoiceFirstDueDate: number = 0
  @Local repeatChoiceSecondDueDate: number = 0
  @Local repeatChoiceTodo: Todo | null = null
  private todoScroller: Scroller = new Scroller()

  isRepeatingTodo(todo: Todo): boolean {
    return todo.repeatConfig.type !== RepeatType.NONE
  }

  getPendingTodos(): Todo[] {
    return [...this.todos].filter((todo: Todo) =>
      todo.status === TodoStatus.PENDING ||
        todo.id === this.completingTodoId
    )
  }

  getCompletedTodos(): Todo[] {
    return [...this.todos].filter((todo: Todo) =>
      todo.status === TodoStatus.COMPLETED &&
        todo.id !== this.completingTodoId
    )
  }

  getNormalTodos(): Todo[] {
    return this.getPendingTodos().filter((todo: Todo) => !this.isRepeatingTodo(todo))
  }

  getRepeatTodos(): Todo[] {
    return this.getPendingTodos().filter((todo: Todo) => this.isRepeatingTodo(todo))
  }

  getTodosOnDate(dateKey: string): Todo[] {
    return this.getPendingTodos()
      .filter((todo: Todo) => todo.dueDate && this.getTodoDateKey(todo) === dateKey)
      .sort((a: Todo, b: Todo) => (a.dueDate ?? 0) - (b.dueDate ?? 0))
  }

  getCompletedTodosOnDate(dateKey: string): Todo[] {
    return this.getCompletedTodos()
      .filter((todo: Todo) => todo.dueDate && this.getTodoDateKey(todo) === dateKey)
      .sort((a: Todo, b: Todo) => a.updatedAt - b.updatedAt)
  }

  getVisibleTodos(): Todo[] {
    const dateKey = this.getActiveSelectedDateKey()
    return [...this.getTodosOnDate(dateKey), ...this.getCompletedTodosOnDate(dateKey)]
  }

  getRepeatTodosOnDate(date: Date): Todo[] {
    const dateKey = this.getDateKey(date)
    return this.getRepeatTodos().filter((todo: Todo) =>
      todo.dueDate && this.getTodoDateKey(todo) === dateKey
    )
  }

  hasTodoOnDate(date: Date): boolean {
    const dateKey = this.getDateKey(date)
    return this.getPendingTodos().some((todo: Todo) =>
      todo.dueDate && this.getTodoDateKey(todo) === dateKey
    )
  }

  hasNormalTodoOnDate(date: Date): boolean {
    const dateKey = this.getDateKey(date)
    return this.getNormalTodos().some((todo: Todo) =>
      todo.dueDate && this.getTodoDateKey(todo) === dateKey
    )
  }

  hasRepeatTodoOnDate(date: Date): boolean {
    const dateKey = this.getDateKey(date)
    return this.getRepeatTodos().some((todo: Todo) =>
      todo.dueDate && this.getTodoDateKey(todo) === dateKey
    )
  }

  getDaysInMonth(year: number, month: number): number {
    return new Date(year, month + 1, 0).getDate()
  }

  formatMonthDay(date: Date): string {
    return `${date.getMonth() + 1}月${date.getDate()}日`
  }

  formatFullDate(date: Date): string {
    return `${date.getFullYear()}年${this.formatMonthDay(date)}`
  }

  getNextDateWithDay(sourceDate: Date, targetDay: number): Date {
    for (let offset = 1; offset <= 24; offset++) {
      const candidate = new Date(sourceDate.getFullYear(), sourceDate.getMonth() + offset, 1, sourceDate.getHours(), sourceDate.getMinutes(), 0, 0)
      if (targetDay <= this.getDaysInMonth(candidate.getFullYear(), candidate.getMonth())) {
        candidate.setDate(targetDay)
        return candidate
      }
    }
    return new Date(sourceDate.getFullYear(), sourceDate.getMonth() + 1, Math.min(targetDay, this.getDaysInMonth(sourceDate.getFullYear(), sourceDate.getMonth() + 1)), sourceDate.getHours(), sourceDate.getMinutes(), 0, 0)
  }

  getNextLeapFeb29(currentDate: Date): Date {
    for (let year = currentDate.getFullYear() + 1; year <= currentDate.getFullYear() + 8; year++) {
      if (this.getDaysInMonth(year, 1) === 29) {
        return new Date(year, 1, 29, currentDate.getHours(), currentDate.getMinutes(), 0, 0)
      }
    }
    return new Date(currentDate.getFullYear() + 4, 1, 29, currentDate.getHours(), currentDate.getMinutes(), 0, 0)
  }

  completeTodo(todo: Todo, nextDueDateOverride?: number): void {
    const index = this.todos.findIndex(t => t.id === todo.id)
    if (index === -1) {
      return
    }

    const completedTodo = new Todo(todo.title, todo.description, TodoStatus.COMPLETED, todo.dueDate, todo.repeatConfig)
    completedTodo.id = todo.id
    completedTodo.createdAt = todo.createdAt
    completedTodo.updatedAt = Date.now()

    const updatedTodos: Todo[] = []
    for (let i = 0; i < this.todos.length; i++) {
      updatedTodos.push(i === index ? completedTodo : this.todos[i])
    }

    this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseInOut }, () => {
      this.completingTodoId = todo.id
      this.onTodosChange(updatedTodos)
    })

    setTimeout(() => {
      // 完成动画播放后，让该待办落入已完成区（排序到底端），而不是淡出消失。
      this.getUIContext().animateTo({ duration: 400, curve: Curve.EaseInOut }, () => {
        this.completingTodoId = ''
      })
      DataService.getInstance().updateTodoStatus(todo.id, TodoStatus.COMPLETED, nextDueDateOverride).then(async () => {
        const refreshedTodos = await DataService.getInstance().getTodos()
        this.onTodosChange(refreshedTodos)
      })
    }, 600)
  }

  showRepeatChoice(title: string, message: string, firstLabel: string, firstDueDate: number, secondLabel: string, secondDueDate: number, todo: Todo): void {
    this.repeatChoiceTitle = title
    this.repeatChoiceMessage = message
    this.repeatChoiceFirstLabel = firstLabel
    this.repeatChoiceSecondLabel = secondLabel
    this.repeatChoiceFirstDueDate = firstDueDate
    this.repeatChoiceSecondDueDate = secondDueDate
    this.repeatChoiceTodo = todo
    this.showRepeatChoiceDialog = true
  }

  selectRepeatChoice(nextDueDate: number): void {
    const todo = this.repeatChoiceTodo
    this.showRepeatChoiceDialog = false
    this.repeatChoiceTodo = null
    if (todo) {
      this.completeTodo(todo, nextDueDate)
    }
  }

  tryShowMonthlyRepeatDialog(todo: Todo): boolean {
    if (!todo.dueDate || todo.repeatConfig.type !== RepeatType.MONTHLY) {
      return false
    }

    const targetDay = todo.repeatConfig.dueDayOfMonth ?? 0
    if (targetDay < 29) {
      return false
    }

    const currentDate = new Date(todo.dueDate)
    const nextMonth = new Date(currentDate.getFullYear(), currentDate.getMonth() + 1, 1, currentDate.getHours(), currentDate.getMinutes(), 0, 0)
    const daysInNextMonth = this.getDaysInMonth(nextMonth.getFullYear(), nextMonth.getMonth())
    const originalDateInNextValidMonth = this.getNextDateWithDay(currentDate, targetDay)

    if (targetDay > daysInNextMonth) {
      const changedDate = new Date(nextMonth.getFullYear(), nextMonth.getMonth(), daysInNextMonth, currentDate.getHours(), currentDate.getMinutes(), 0, 0)
      this.showRepeatChoice(
        '调整重复日期',
        `下个月没有 ${targetDay} 日。请选择下一次待办日期。`,
        `保持原日期，安排到 ${this.formatMonthDay(originalDateInNextValidMonth)}`,
        originalDateInNextValidMonth.getTime(),
        `更改日期，改为 ${this.formatMonthDay(changedDate)}`,
        changedDate.getTime(),
        todo
      )
      return true
    }

    if (currentDate.getDate() !== targetDay) {
      const restoredDate = new Date(nextMonth.getFullYear(), nextMonth.getMonth(), targetDay, currentDate.getHours(), currentDate.getMinutes(), 0, 0)
      const continuedDay = Math.min(currentDate.getDate(), daysInNextMonth)
      const continuedDate = new Date(nextMonth.getFullYear(), nextMonth.getMonth(), continuedDay, currentDate.getHours(), currentDate.getMinutes(), 0, 0)
      this.showRepeatChoice(
        '恢复重复日期',
        `下个月已有原始日期 ${targetDay} 日。请选择下一次待办日期。`,
        `继续当前日期，安排到 ${this.formatMonthDay(continuedDate)}`,
        continuedDate.getTime(),
        `恢复原日期，安排到 ${this.formatMonthDay(restoredDate)}`,
        restoredDate.getTime(),
        todo
      )
      return true
    }

    return false
  }

  tryShowYearlyLeapDialog(todo: Todo): boolean {
    if (!todo.dueDate || todo.repeatConfig.type !== RepeatType.YEARLY) {
      return false
    }
    if (todo.repeatConfig.dueMonth !== 2 || todo.repeatConfig.dueDayOfMonth !== 29) {
      return false
    }

    const currentDate = new Date(todo.dueDate)
    const nextYearFeb28 = new Date(currentDate.getFullYear() + 1, 1, 28, currentDate.getHours(), currentDate.getMinutes(), 0, 0)
    const nextLeapFeb29 = this.getNextLeapFeb29(currentDate)
    this.showRepeatChoice(
      '选择下一轮日期',
      '这个待办原始日期是 2 月 29 日。请选择下一轮待办时间。',
      `安排到 ${this.formatFullDate(nextYearFeb28)}`,
      nextYearFeb28.getTime(),
      `安排到 ${this.formatFullDate(nextLeapFeb29)}`,
      nextLeapFeb29.getTime(),
      todo
    )
    return true
  }

  showRepeatCompletionDialogIfNeeded(todo: Todo): boolean {
    return this.tryShowMonthlyRepeatDialog(todo) || this.tryShowYearlyLeapDialog(todo)
  }

  toggleTodoComplete(todo: Todo): void {
    if (todo.status === TodoStatus.COMPLETED) {
      const index = this.todos.findIndex(t => t.id === todo.id)
      if (index !== -1) {
        const updatedTodos: Todo[] = []
        for (let i = 0; i < this.todos.length; i++) {
          if (i === index) {
            const newTodo = new Todo(todo.title, todo.description, TodoStatus.PENDING, todo.dueDate, todo.repeatConfig)
            newTodo.id = todo.id
            newTodo.createdAt = todo.createdAt
            newTodo.updatedAt = Date.now()
            updatedTodos.push(newTodo)
          } else {
            updatedTodos.push(this.todos[i])
          }
        }
        this.onTodosChange(updatedTodos)
        DataService.getInstance().updateTodoStatus(todo.id, TodoStatus.PENDING)
      }
    } else {
      if (!this.showRepeatCompletionDialogIfNeeded(todo)) {
        this.completeTodo(todo)
      }
    }
  }

  formatDueDate(timestamp?: number): string {
    if (!timestamp) {
      return '无时间'
    }
    const date = new Date(timestamp)
    const now = new Date()
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
    const dueDateOnly = new Date(date.getFullYear(), date.getMonth(), date.getDate())
    const dayDiff = dueDateOnly.getTime() - today.getTime()
    const day = 24 * 60 * 60 * 1000

    if (dayDiff === 0) {
      return '今天 ' + DateTimeFormatter.formatTime(date)
    } else if (dayDiff === day) {
      return '明天 ' + DateTimeFormatter.formatTime(date)
    } else if (dayDiff === -day) {
      return '昨天 ' + DateTimeFormatter.formatTime(date)
    } else {
      return DateTimeFormatter.formatShortDateTime(date)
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

  getDueDateColor(timestamp?: number): string {
    if (!timestamp) {
      return ThemeManager.getInstance().colors.textTertiary
    }
    const date = new Date(timestamp)
    const now = new Date()
    const diff = date.getTime() - now.getTime()
    const day = 24 * 60 * 60 * 1000

    if (diff < 0) {
      return ThemeManager.getInstance().colors.dueOverdue
    } else if (diff < 3 * day) {
      return ThemeManager.getInstance().colors.dueSoon
    } else {
      return ThemeManager.getInstance().colors.dueFuture
    }
  }

  getDueDateBackgroundColor(timestamp?: number): string {
    if (!timestamp) {
      return 'transparent'
    }
    const date = new Date(timestamp)
    const now = new Date()
    const diff = date.getTime() - now.getTime()
    const day = 24 * 60 * 60 * 1000

    if (diff < 0) {
      return ThemeManager.getInstance().colors.dueOverdueSoft
    } else if (diff < 3 * day) {
      return ThemeManager.getInstance().colors.dueSoonSoft
    } else {
      return ThemeManager.getInstance().colors.dueFutureSoft
    }
  }

  getStatusText(status: string): string {
    switch (status) {
      case 'completed':
        return '已完成'
      default:
        return '待处理'
    }
  }

  getDateKey(date: Date): string {
    const year = date.getFullYear()
    const month = String(date.getMonth() + 1).padStart(2, '0')
    const day = String(date.getDate()).padStart(2, '0')
    return `${year}-${month}-${day}`
  }

  getTodoDateKey(todo: Todo): string {
    if (!todo.dueDate) {
      return ''
    }
    return this.getDateKey(new Date(todo.dueDate))
  }

  isSelectedDate(date: Date): boolean {
    return this.getDateKey(date) === this.getActiveSelectedDateKey()
  }

  getActiveSelectedDateKey(): string {
    return this.selectedDateKey === '' ? this.getDateKey(new Date()) : this.selectedDateKey
  }

  isToday(date: Date): boolean {
    return this.getDateKey(date) === this.getDateKey(new Date())
  }

  getCalendarTitle(): string {
    return `${this.calendarMonth.getFullYear()}年${this.calendarMonth.getMonth() + 1}月`
  }

  getMonthNumbers(): number[] {
    return [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
  }

  getCalendarDays(): Date[] {
    return this.getCalendarDaysForMonth(this.calendarMonth)
  }

  getCalendarDaysForMonth(monthDate: Date): Date[] {
    const year = monthDate.getFullYear()
    const month = monthDate.getMonth()
    const firstDay = new Date(year, month, 1)
    const startOffset = firstDay.getDay()
    const startDate = new Date(year, month, 1 - startOffset)
    const days: Date[] = []
    for (let i = 0; i < 42; i++) {
      days.push(new Date(startDate.getFullYear(), startDate.getMonth(), startDate.getDate() + i))
    }
    return days
  }

  isCurrentMonth(date: Date): boolean {
    return this.isMonthDate(date, this.calendarMonth)
  }

  isMonthDate(date: Date, monthDate: Date): boolean {
    return date.getFullYear() === monthDate.getFullYear() && date.getMonth() === monthDate.getMonth()
  }

  getCalendarSiblingMonth(offset: number): Date {
    return new Date(this.calendarMonth.getFullYear(), this.calendarMonth.getMonth() + offset, 1)
  }

  isCalendarSiblingMonth(date: Date, offset: number): boolean {
    return this.isMonthDate(date, this.getCalendarSiblingMonth(offset))
  }

  changeCalendarMonth(offset: number): void {
    if (this.isCalendarSliding) {
      return
    }

    const targetMonth = new Date(this.calendarMonth.getFullYear(), this.calendarMonth.getMonth() + offset, 1)
    this.isCalendarSliding = true
    this.getUIContext().animateTo({ duration: 0 }, () => {
      this.calendarMonth = targetMonth
      this.calendarSlideX = offset * this.calendarViewportWidth
    })

    setTimeout(() => {
      this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseInOut }, () => {
        this.calendarSlideX = 0
      })
    }, 16)

    setTimeout(() => {
      this.isCalendarSliding = false
    }, 236)
  }

  selectCalendarDate(day: Date): void {
    this.selectedDateKey = this.getDateKey(day)
  }

  openMonthPicker(): void {
    this.monthPickerYear = this.calendarMonth.getFullYear()
    this.showMonthPickerDialog = true
  }

  changeMonthPickerYear(offset: number): void {
    this.monthPickerYear += offset
  }

  selectCalendarMonth(month: number): void {
    this.calendarMonth = new Date(this.monthPickerYear, month - 1, 1)
    this.calendarSlideX = 0
    this.showMonthPickerDialog = false
  }

  @Builder
  TodoCheckboxBuilder(todo: Todo, isCompleting: boolean) {
    if (isCompleting || todo.status === TodoStatus.COMPLETED) {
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
          .scale({ x: isCompleting || todo.status === TodoStatus.COMPLETED ? 1 : 0.4, y: isCompleting || todo.status === TodoStatus.COMPLETED ? 1 : 0.4 })
          .opacity(1)
      }
      .width(24)
      .height(24)
      .scale({ x: isCompleting ? 1.12 : 1, y: isCompleting ? 1.12 : 1 })
      .animation({ duration: 220, curve: Curve.EaseInOut })
      .onClick(() => {
        this.toggleTodoComplete(todo)
      })
    } else {
      Circle()
        .width(24)
        .height(24)
        .fill(Color.Transparent)
        .stroke(ThemeManager.getInstance().colors.textTertiary)
        .strokeWidth(2)
        .onClick(() => {
          this.toggleTodoComplete(todo)
        })
    }
  }

  async confirmDeleteTodo() {
    if (this.todoToDelete) {
      await DataService.getInstance().moveTodoToTrash(this.todoToDelete.id)
      const newTodos = this.todos.filter(t => t.id !== this.todoToDelete!.id)
      this.onTodosChange(newTodos)
      this.onTodoToDeleteChange(null)
      this.onShowDeleteConfirmChange(false)
    }
  }

  cancelDeleteTodo() {
    this.onTodoToDeleteChange(null)
    this.onShowDeleteConfirmChange(false)
  }

  @Builder
  EmptyState(title: string, subtitle: string) {
    Column() {
      Text('✓')
        .fontSize(56)
        .fontColor(ThemeManager.getInstance().colors.primary)
        .margin({ bottom: 14 })
      Text(title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeManager.getInstance().colors.textPrimary)
        .margin({ bottom: 6 })
      Text(subtitle)
        .fontSize(14)
        .fontColor(ThemeManager.getInstance().colors.textTertiary)
        .textAlign(TextAlign.Center)
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 32, right: 32 })
  }

  @Builder
  TodoCard(todo: Todo) {
    Column() {
      Row() {
        this.TodoCheckboxBuilder(todo, this.completingTodoId === todo.id)

        Column() {
          Row() {
            Text(todo.title)
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(todo.status === TodoStatus.COMPLETED || this.completingTodoId === todo.id ? ThemeManager.getInstance().colors.textTertiary : ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .decoration({ type: todo.status === TodoStatus.COMPLETED || this.completingTodoId === todo.id ? TextDecorationType.LineThrough : TextDecorationType.None })

            if (todo.status !== TodoStatus.COMPLETED && this.completingTodoId !== todo.id) {
              Text(this.getStatusText(todo.status))
                .fontSize(12)
                .fontColor(this.getStatusColor(todo.status))
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(8)
                .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
            }
          }
          .width('100%')

          if (todo.description) {
            Text(todo.description)
              .fontSize(14)
              .fontColor(todo.status === TodoStatus.COMPLETED || this.completingTodoId === todo.id ? ThemeManager.getInstance().colors.textTertiary : ThemeManager.getInstance().colors.textSecondary)
              .width('100%')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 4 })
              .decoration({ type: todo.status === TodoStatus.COMPLETED || this.completingTodoId === todo.id ? TextDecorationType.LineThrough : TextDecorationType.None })
          }

          Row() {
            Row() {
              Text(this.formatDueDate(todo.dueDate))
                .fontSize(12)
                .fontColor(todo.status === TodoStatus.COMPLETED || this.completingTodoId === todo.id ? ThemeManager.getInstance().colors.textTertiary : this.getDueDateColor(todo.dueDate))
                .fontWeight(FontWeight.Bold)
            }
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(8)
            .backgroundColor(todo.status === TodoStatus.COMPLETED || this.completingTodoId === todo.id ? ThemeManager.getInstance().colors.surfaceSoft : this.getDueDateBackgroundColor(todo.dueDate))
            .layoutWeight(1)

          }
          .width('100%')
          .margin({ top: 8 })
        }
        .layoutWeight(1)
        .padding({ left: 12 })
        .onClick(() => {
          if (this.completingTodoId === '') {
            this.onNavigateToTodo(todo.id)
          }
        })
      }
      .width('100%')
      .padding(16)
      .backgroundColor(ThemeManager.getInstance().colors.surface)
      .border({ width: 1, color: ThemeManager.getInstance().colors.border })
      .borderRadius(14)
      .margin({ bottom: 10 })
      .opacity(todo.status === TodoStatus.COMPLETED && this.completingTodoId !== todo.id ? 0.7 : 1)
      .animation({
        duration: 500,
        curve: Curve.EaseInOut
      })
      .gesture(
        LongPressGesture({ repeat: false, duration: 1000 })
          .onAction(() => {
            if (this.completingTodoId === '') {
              this.onTodoToDeleteChange(todo)
              this.onShowDeleteConfirmChange(true)
            }
          })
      )
    }
    .width('100%')
  }

  @Builder
  TodoList() {
    if (this.getVisibleTodos().length === 0) {
      Column() {
        Text('✓')
          .fontSize(56)
          .fontColor(ThemeManager.getInstance().colors.primary)
          .margin({ bottom: 14 })
        Text('当天暂无任务')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .margin({ bottom: 6 })
        Text(`当前已选中日期：${this.getActiveSelectedDateKey()}，可点击日历选择其它日期`)
          .fontSize(14)
          .fontColor(ThemeManager.getInstance().colors.textTertiary)
          .textAlign(TextAlign.Center)
      }
      .layoutWeight(1)
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 32, right: 32 })
    } else {
      List({ space: 0, scroller: this.todoScroller }) {
        ForEach(this.getVisibleTodos(), (todo: Todo) => {
          ListItem() {
            this.TodoCard(todo)
          }
        }, (todo: Todo) => `${todo.id}_${todo.updatedAt}`)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
  }

  @Builder
  CalendarMonthGrid(monthOffset: number) {
    GridRow({ columns: 7, gutter: 4 }) {
      ForEach(this.getCalendarDaysForMonth(this.getCalendarSiblingMonth(monthOffset)), (day: Date) => {
        GridCol() {
          Stack({ alignContent: Alignment.Center }) {
            Text(`${day.getDate()}`)
              .fontSize(14)
              .fontWeight(this.isSelectedDate(day) || this.hasTodoOnDate(day) ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this.isSelectedDate(day) ? ThemeManager.getInstance().colors.textOnPrimary : (this.isCalendarSiblingMonth(day, monthOffset) ? ThemeManager.getInstance().colors.textPrimary : ThemeManager.getInstance().colors.textTertiary))

            if (this.hasTodoOnDate(day)) {
              Row({ space: 3 }) {
                if (this.hasNormalTodoOnDate(day)) {
                  Circle()
                    .width(5)
                    .height(5)
                    .fill(this.isSelectedDate(day) ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.primary)
                }
                if (this.hasRepeatTodoOnDate(day)) {
                  Circle()
                    .width(5)
                    .height(5)
                    .fill(this.isSelectedDate(day) ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.warning)
                }
              }
              .margin({ top: 24 })
            }
          }
          .width('100%')
          .height(34)
          .backgroundColor(this.isSelectedDate(day) ? ThemeManager.getInstance().colors.primary : (this.hasTodoOnDate(day) ? ThemeManager.getInstance().colors.primarySoft : Color.Transparent))
          .border({ width: this.isToday(day) && !this.isSelectedDate(day) ? 1 : 0, color: ThemeManager.getInstance().colors.primary })
          .borderRadius(12)
          .opacity(this.isCalendarSiblingMonth(day, monthOffset) ? 1 : 0.42)
          .animation({ duration: 200, curve: Curve.EaseInOut })
          .onClick(() => {
            this.selectCalendarDate(day)
          })
        }
      }, (day: Date) => `${monthOffset}_${this.getCalendarSiblingMonth(monthOffset).getFullYear()}_${this.getCalendarSiblingMonth(monthOffset).getMonth()}_${this.getDateKey(day)}`)
    }
    .width(this.calendarViewportWidth)
  }

  @Builder
  MonthPickerDialog() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {}
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeManager.getInstance().colors.overlayLight)
        .onClick(() => {
          this.showMonthPickerDialog = false
        })

      Column({ space: 14 }) {
        Row() {
          Button() {
            Image($r('app.media.leftarrow'))
              .width(20)
              .height(20)
          }
          .type(ButtonType.Normal)
          .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
          .width(40)
          .height(40)
          .borderRadius(12)
          .onClick(() => {
            this.changeMonthPickerYear(-1)
          })

          Text(`${this.monthPickerYear}年`)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)

          Button() {
            Image($r('app.media.rightarrow'))
              .width(20)
              .height(20)
          }
          .type(ButtonType.Normal)
          .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
          .width(40)
          .height(40)
          .borderRadius(12)
          .onClick(() => {
            this.changeMonthPickerYear(1)
          })
        }
        .width('100%')

        GridRow({ columns: 4, gutter: 8 }) {
          ForEach(this.getMonthNumbers(), (month: number) => {
            GridCol() {
              Text(`${month}月`)
                .fontSize(16)
                .fontWeight(this.calendarMonth.getFullYear() === this.monthPickerYear && this.calendarMonth.getMonth() + 1 === month ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.calendarMonth.getFullYear() === this.monthPickerYear && this.calendarMonth.getMonth() + 1 === month ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.textPrimary)
                .textAlign(TextAlign.Center)
                .width('100%')
                .height(44)
                .backgroundColor(this.calendarMonth.getFullYear() === this.monthPickerYear && this.calendarMonth.getMonth() + 1 === month ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.surfaceSoft)
                .borderRadius(12)
                .onClick(() => {
                  this.selectCalendarMonth(month)
                })
            }
          }, (month: number) => `${this.monthPickerYear}_${month}`)
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: 22, bottom: 28 })
      .backgroundColor(ThemeManager.getInstance().colors.surface)
      .borderRadius({ topLeft: 20, topRight: 20 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  CalendarView() {
    Column() {
      Row() {
        Button() {
          Image($r('app.media.leftarrow'))
            .width(20)
            .height(20)
        }
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .width(32)
          .height(32)
          .padding(0)
          .onClick(() => {
            this.changeCalendarMonth(-1)
          })

        Row() {
          Text(this.getCalendarTitle())
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .textAlign(TextAlign.Center)
        }
        .height(36)
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.openMonthPicker()
        })

        Button() {
          Image($r('app.media.rightarrow'))
            .width(20)
            .height(20)
        }
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .width(32)
          .height(32)
          .padding(0)
          .onClick(() => {
            this.changeCalendarMonth(1)
          })
      }
      .width('100%')
      .margin({ bottom: 8 })

      Row() {
        ForEach(['日', '一', '二', '三', '四', '五', '六'], (week: string) => {
          Text(week)
            .fontSize(12)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
        })
      }
      .width('100%')
      .margin({ bottom: 4 })

      // 日期网格
      Stack({ alignContent: Alignment.TopStart }) {
        Row() {
          this.CalendarMonthGrid(-1)
          this.CalendarMonthGrid(0)
          this.CalendarMonthGrid(1)
        }
        .width(this.calendarViewportWidth * 3)
        .translate({ x: -this.calendarViewportWidth + this.calendarSlideX })
      }
      .width('100%')
      .clip(true)
      .onAreaChange((oldValue: Area, newValue: Area) => {
        const width = newValue.width as number
        if (width > 0 && width !== this.calendarViewportWidth) {
          this.calendarViewportWidth = width
        }
      })

      // 图例
      Row({ space: 16 }) {
        Row({ space: 5 }) {
          Circle()
            .width(6)
            .height(6)
            .fill(ThemeManager.getInstance().colors.primary)
          Text('普通待办')
            .fontSize(11)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
        }
        Row({ space: 5 }) {
          Circle()
            .width(6)
            .height(6)
            .fill(ThemeManager.getInstance().colors.warning)
          Text('重复待办')
            .fontSize(11)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .margin({ top: 8 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .margin({ left: 16, right: 16, bottom: 8 })
  }

  @Builder
  RepeatChoiceButton(label: string, nextDueDate: number, isPrimary: boolean) {
    Button() {
      Text(label)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(isPrimary ? ThemeManager.getInstance().colors.textOnPrimary : ThemeManager.getInstance().colors.primary)
        .textAlign(TextAlign.Center)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Clip })
        .width('100%')
    }
    .type(ButtonType.Normal)
    .width('100%')
    .height(56)
    .padding({ left: 12, right: 12 })
    .backgroundColor(isPrimary ? ThemeManager.getInstance().colors.primary : ThemeManager.getInstance().colors.primarySoft)
    .borderRadius(12)
    .onClick(() => {
      this.selectRepeatChoice(nextDueDate)
    })
  }

  @Builder
  RepeatChoiceDialog() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {}
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeManager.getInstance().colors.overlayLight)

      Column({ space: 14 }) {
        Text(this.repeatChoiceTitle)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .width('100%')
          .textAlign(TextAlign.Center)

        Text(this.repeatChoiceMessage)
          .fontSize(14)
          .fontColor(ThemeManager.getInstance().colors.textSecondary)
          .lineHeight(20)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ bottom: 2 })

        this.RepeatChoiceButton(this.repeatChoiceFirstLabel, this.repeatChoiceFirstDueDate, false)
        this.RepeatChoiceButton(this.repeatChoiceSecondLabel, this.repeatChoiceSecondDueDate, true)
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: 22, bottom: 28 })
      .backgroundColor(ThemeManager.getInstance().colors.surface)
      .borderRadius({ topLeft: 20, topRight: 20 })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column() {
        Blank()
          .height(48)

        Row() {
          Text('待办')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)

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
        .width('100%')
        .height(76)
        .padding({ left: 24, bottom: 4, right: 20 })

        Column() {
          this.CalendarView()
          this.TodoList()
        }
        .width('100%')
        .layoutWeight(1)
        .clip(true)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeManager.getInstance().colors.bg)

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
            Text('回收站')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .onClick(() => {
            this.showMenu = false
            this.onOpenTrash()
          })

          Divider()
            .color(ThemeManager.getInstance().colors.border)

          Row() {
            Text('已完成')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .onClick(() => {
            this.showMenu = false
            this.getUIContext().getRouter().pushUrl({
              url: 'pages/CompletedTodos'
            }).catch(() => {
              // TODO: Implement error handling.
            })
          })

          Divider()
            .color(ThemeManager.getInstance().colors.border)

          Row() {
            Text('设置')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .layoutWeight(1)
          }
          .width('100%')
          .padding(12)
          .onClick(() => {
            this.showMenu = false
            this.getUIContext().getRouter().pushUrl({
              url: 'pages/Settings'
            }).catch(() => {
              // TODO: Implement error handling.
            })
          })
        }
        .width(196)
        .backgroundColor(ThemeManager.getInstance().colors.surface)
        .borderRadius(14)
        .border({ width: 1, color: ThemeManager.getInstance().colors.border })
        .margin({ top: 96, right: 20 })
      }

      if (this.showRepeatChoiceDialog) {
        this.RepeatChoiceDialog()
      }

      if (this.showMonthPickerDialog) {
        this.MonthPickerDialog()
      }
    }
    .width('100%')
    .height('100%')
  }
}
