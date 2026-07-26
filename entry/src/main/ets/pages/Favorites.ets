import { Note } from '../models/Note'
import { DataService } from '../services/DataService'
import { buildNoteDisplayTitle, buildNotePreviewText } from '../services/NotePreviewText'
import { DateTimeFormatter } from '../utils/DateTimeFormatter'
import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'

@Entry
@ComponentV2
struct Favorites {
  @Local notes: Note[] = []
  @Local isLoading: boolean = true
  @Local longPressNoteId: string = ''
  @Local noteToRemove: Note | null = null
  @Local showRemoveConfirm: boolean = false
  private uiContext: UIContext | null = null

  async onPageShow() {
    this.uiContext = this.getUIContext()
    await this.loadFavorites()
  }

  async loadFavorites(): Promise<void> {
    this.isLoading = true
    this.notes = await DataService.getInstance().getFavoriteNotes()
    this.isLoading = false
  }

  formatDate(timestamp: number): string {
    const date = new Date(timestamp)
    const now = new Date()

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

  async removeFromFavorites(noteId: string): Promise<void> {
    await DataService.getInstance().setNoteFavorite(noteId, false)
    this.notes = this.notes.filter(n => n.id !== noteId)
  }

  showRemoveDialog(note: Note): void {
    if (this.uiContext) {
      this.uiContext.showAlertDialog({
        title: '取消收藏',
        message: '确定要将这条笔记移出收藏夹吗？',
        autoCancel: true,
        buttons: [
          {
            value: '取消',
            action: () => {
            }
          },
          {
            value: '确定',
            style: DialogButtonStyle.HIGHLIGHT,
            action: async () => {
              await this.removeFromFavorites(note.id)
            }
          }
        ],
        cancel: () => {
        }
      })
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column() {
        // 安全区域占位
        Blank()
          .height(48)

        Row() {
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
            Text('收藏夹')
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .width('100%')

            Text(`${this.notes.length} 条收藏`)
              .fontSize(13)
              .fontColor(ThemeManager.getInstance().colors.textTertiary)
              .width('100%')
              .margin({ top: 3 })
          }
          .layoutWeight(1)
          .padding({ left: 12 })
        }
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
        .alignItems(VerticalAlign.Center)
        .padding({ left: DeviceUtils.getPageSidePadding(), bottom: 14, right: DeviceUtils.getPageSidePadding() })

        Divider()
          .color(ThemeManager.getInstance().colors.border)
          .strokeWidth(1)
          .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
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
        } else if (this.notes.length === 0) {
          Column() {
            Column() {
              Text('★')
                .fontSize(64)
                .fontColor(ThemeManager.getInstance().colors.warning)
                .margin({ bottom: 16 })
              Text('收藏夹暂无笔记')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.textSecondary)
                .fontWeight(FontWeight.Medium)
              Text('在笔记编辑页点击星形图标即可收藏')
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
            ForEach(this.notes, (note: Note) => {
              ListItem() {
                Column() {
                  Row() {
                    Column() {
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

                        Text(this.formatDate(note.updatedAt))
                          .fontSize(12)
                          .fontColor(ThemeManager.getInstance().colors.textTertiary)
                          .width('100%')
                          .margin({ top: 8 })
                      }
                      .width('100%')
                      .onClick(() => {
                        if (this.uiContext) {
                          this.uiContext.getRouter().pushUrl({
                            url: 'pages/NoteEdit',
                            params: { noteId: note.id }
                          }).catch(() => {
                            // TODO: Implement error handling.
                          })
                        }
                      })
                    }
                    .layoutWeight(1)
                  }
                  .width('100%')
                  .padding({ left: 16, right: 16, top: 16, bottom: 16 })
                }
                .width('100%')
                .backgroundColor(this.longPressNoteId === note.id ? ThemeManager.getInstance().colors.surfaceSoft : ThemeManager.getInstance().colors.surface)
                .border({ width: 1, color: ThemeManager.getInstance().colors.border })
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
                      this.showRemoveDialog(note)
                      this.longPressNoteId = ''
                    })
                )
              }
              .width('100%')
            }, (note: Note) => `${note.id}_${note.updatedAt}_${note.isFavorite}`)
          }
          .layoutWeight(1)
          .width('100%')
          .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('list') })
          .padding({ left: DeviceUtils.getListSidePadding(), right: DeviceUtils.getListSidePadding() })
          .scrollBar(BarState.Auto)
        }
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(ThemeManager.getInstance().colors.bg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
    .width('100%')
    .height('100%')
  }
}
