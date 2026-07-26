import { Note } from '../models/Note'
import { DataService } from '../services/DataService'
import { buildNoteDisplayTitle, buildNotePreviewText } from '../services/NotePreviewText'
import { DateTimeFormatter } from '../utils/DateTimeFormatter'
import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'
import search from 'libsearch.so'

interface NoteSearchItem {
  id: string
  title: string
  content: string
}

@Entry
@ComponentV2
struct SearchPage {
  @Local notes: Note[] = []
  @Local searchKeyword: string = ''
  @Local isLoading: boolean = true
  @Local showFilterPanel: boolean = false
  @Local startDate: Date = new Date(2000, 0, 1)
  @Local endDate: Date = new Date(2100, 0, 1)
  @Local useDateFilter: boolean = false
  @Local cppSearchResults: string[] = []
  private uiContext: UIContext | null = null

  async aboutToAppear() {
    this.uiContext = this.getUIContext()
    await this.loadNotes()
    // 让搜索框自动获得焦点
    setTimeout(() => {
      if (this.uiContext) {
        this.uiContext.getFocusController().requestFocus('searchInput')
      }
    }, 100)
  }

  async onPageShow() {
    await this.loadNotes()
  }

  async loadNotes() {
    this.isLoading = true
    this.notes = await DataService.getInstance().getNotes()
    this.isLoading = false
  }

  formatDate(timestamp: number): string {
    const date = new Date(timestamp)
    const now = new Date()
    const diff = now.getTime() - date.getTime()
    const day = 24 * 60 * 60 * 1000

    if (diff < day && date.getDate() === now.getDate()) {
      return DateTimeFormatter.formatTime(date)
    } else if (diff < 2 * day) {
      return '昨天'
    } else {
      return DateTimeFormatter.formatShortDate(date)
    }
  }

  getFilteredNotes(): Note[] {
    if (!this.searchKeyword.trim()) {
      return []
    }
    const keyword = this.searchKeyword.trim()

    // 构建笔记 JSON 数组供 C++ 搜索
    const notesJsonArray: NoteSearchItem[] = this.notes.map(note => {
      const item: NoteSearchItem = {
        id: note.id,
        title: note.title,
        content: note.content
      }
      return item
    })
    const notesJson: string = JSON.stringify(notesJsonArray)

    // 调用 C++ 搜索模块
    const resultJson: string = search.searchNotes(notesJson, keyword)
    const matchedIds: string[] = JSON.parse(resultJson) as string[]

    // 根据匹配的 ID 过滤笔记
    let filtered = this.notes.filter(note => matchedIds.includes(note.id))

    if (this.useDateFilter) {
      const startTimestamp = this.startDate.getTime()
      const endTimestamp = this.endDate.getTime() + 24 * 60 * 60 * 1000 - 1
      filtered = filtered.filter(note => {
        const noteDate = note.updatedAt
        return noteDate >= startTimestamp && noteDate <= endTimestamp
      })
    }

    return filtered
  }

  getFilteredContent(content: string): string {
    return buildNotePreviewText(content)
  }

  resetFilters(): void {
    this.searchKeyword = ''
    this.useDateFilter = false
    this.startDate = new Date(2000, 0, 1)
    this.endDate = new Date(2100, 0, 1)
  }

  formatDisplayDate(date: Date): string {
    return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`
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
        .backgroundColor(Color.Transparent)
        .margin({ right: 12 })
        .onClick(() => {
          if (this.uiContext) {
            this.uiContext.getRouter().back()
          }
        })

        TextInput({ text: this.searchKeyword, placeholder: '搜索笔记...' })
          .id('searchInput')
          .fontSize(16)
          .layoutWeight(1)
          .height(40)
          .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
          .borderRadius(4)
          .padding({ left: 16, right: 16 })
          .onChange((value: string) => {
            this.searchKeyword = value
          })

        Button() {
          Text('筛选')
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.primary)
        }
        .type(ButtonType.Normal)
        .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
        .borderRadius(4)
        .width(60)
        .height(40)
        .margin({ left: 8 })
        .onClick(() => {
          this.showFilterPanel = !this.showFilterPanel
        })
      }
      .width('100%')
      .height(56)
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
      .padding({ left: DeviceUtils.getListSidePadding(), right: DeviceUtils.getListSidePadding() })

      if (this.showFilterPanel) {
        Column() {
          Row() {
            Text('日期范围')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.useDateFilter })
              .width(50)
              .height(30)
              .onChange((isOn: boolean) => {
                this.useDateFilter = isOn
              })
          }
          .width('100%')
          .margin({ bottom: 8 })

          if (this.useDateFilter) {
            Row() {
              Column() {
                Text('开始日期')
                  .fontSize(12)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .margin({ bottom: 4 })
                DatePicker({
                  start: new Date('2000-01-01'),
                  end: new Date('2100-01-01'),
                  selected: this.startDate
                })
                  .width('100%')
                  .height(120)
                  .onChange((value: DatePickerResult) => {
                    this.startDate = new Date(value.year ?? 2000, value.month ?? 0, value.day ?? 1)
                  })
              }
              .layoutWeight(1)

              Column() {
                Text('结束日期')
                  .fontSize(12)
                  .fontColor(ThemeManager.getInstance().colors.textTertiary)
                  .margin({ bottom: 4 })
                DatePicker({
                  start: new Date('2000-01-01'),
                  end: new Date('2100-01-01'),
                  selected: this.endDate
                })
                  .width('100%')
                  .height(120)
                  .onChange((value: DatePickerResult) => {
                    this.endDate = new Date(value.year ?? 2100, value.month ?? 0, value.day ?? 1)
                  })
              }
              .layoutWeight(1)
            }
            .width('100%')
            .margin({ bottom: 8 })

            Row() {
              Text(`当前范围: ${this.formatDisplayDate(this.startDate)} ~ ${this.formatDisplayDate(this.endDate)}`)
                .fontSize(12)
                .fontColor(ThemeManager.getInstance().colors.primary)
            }
            .width('100%')
            .margin({ bottom: 8 })
          }

          Button('重置筛选')
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.primary)
            .type(ButtonType.Normal)
            .backgroundColor(Color.Transparent)
            .width('100%')
            .height(40)
            .onClick(() => {
              this.resetFilters()
            })
        }
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
        .padding(16)
        .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
        .borderRadius(4)
        .margin({ left: DeviceUtils.getListSidePadding(), right: DeviceUtils.getListSidePadding(), bottom: 8 })
      }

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
      } else if (!this.searchKeyword.trim()) {
        Column() {
          Image($r('app.media.search'))
            .width(64)
            .height(64)
            .margin({ bottom: 16 })
          Text('输入关键词搜索笔记')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.getFilteredNotes().length === 0) {
        Column() {
          Text('📭')
            .fontSize(64)
            .margin({ bottom: 16 })
          Text('未找到匹配的笔记')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 0 }) {
          ForEach(this.getFilteredNotes(), (note: Note, index: number) => {
            ListItem() {
              Column() {
                Column() {
                  Text(buildNoteDisplayTitle(note.title, note.content, '无标题'))
                    .fontSize(18)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeManager.getInstance().colors.textPrimary)
                    .width('100%')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  if (this.getFilteredContent(note.content)) {
                    Text(this.getFilteredContent(note.content))
                      .fontSize(14)
                      .fontColor(ThemeManager.getInstance().colors.textTertiary)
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
                          .backgroundColor(Color.Transparent)
                          .border({ width: 1, color: ThemeManager.getInstance().colors.primary })
                          .borderRadius(4)
                          .margin({ right: 4, top: 8 })
                      }, (tag: string) => tag)
                    }
                    .width('100%')
                  }

                  Text(this.formatDate(note.updatedAt))
                    .fontSize(12)
                    .fontColor(ThemeManager.getInstance().colors.textTertiary)
                    .width('100%')
                    .margin({ top: 8 })
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 16, bottom: 16 })
                .onClick(() => {
                  this.getUIContext().getRouter().pushUrl({
                    url: 'pages/NoteEdit',
                    params: { noteId: note.id }
                  }).catch(() => {
                    // TODO: Implement error handling.
                  })
                })

                if (index !== this.getFilteredNotes().length - 1) {
                  Divider()
                    .color(ThemeManager.getInstance().colors.border)
                    .margin({ left: 16, right: 16 })
                }
              }
              .width('100%')
            }
          }, (note: Note) => note.id)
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
