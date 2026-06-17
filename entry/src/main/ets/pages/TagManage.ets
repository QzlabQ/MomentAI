import { DataService } from '../services/DataService'

class AppStyle {
  static readonly bg: string = '#F6F7FB'
  static readonly surface: string = '#FFFFFF'
  static readonly surfaceSoft: string = '#EEF2F7'
  static readonly primary: string = '#4267D6'
  static readonly primarySoft: string = '#EAF0FF'
  static readonly textPrimary: string = '#182033'
  static readonly textSecondary: string = '#5E6677'
  static readonly textTertiary: string = '#8A93A3'
  static readonly border: string = '#E3E7EF'
  static readonly danger: string = '#C2413B'
  static readonly success: string = '#2E7D59'
  static readonly warning: string = '#B7791F'
}

@Entry
@ComponentV2
struct TagManage {
  @Local tags: string[] = []
  @Local newTag: string = ''
  @Local isLoading: boolean = true
  @Local showDeleteConfirm: boolean = false
  @Local tagToDelete: string = ''
  private uiContext: UIContext | null = null

  async aboutToAppear() {
    this.uiContext = this.getUIContext()
    await this.loadTags()
  }

  async loadTags() {
    this.isLoading = true
    this.tags = await DataService.getInstance().getAllTags()
    this.isLoading = false
  }

  async addTag() {
    const trimmedTag = this.newTag.trim()
    if (trimmedTag === '') {
      return
    }
    if (trimmedTag.length > 20) {
      this.showDuplicateTagAlert('标签长度不能超过20个字符')
      return
    }
    if (this.tags.includes(trimmedTag)) {
      this.showDuplicateTagAlert('标签已存在')
      return
    }
    await DataService.getInstance().addTag(trimmedTag)
    this.newTag = ''
    await this.loadTags()
  }

  showDuplicateTagAlert(message: string) {
    if (this.uiContext) {
      this.uiContext.showAlertDialog({
        title: '提示',
        message: message,
        confirm: {
          value: '确定',
          action: () => {
            console.info('User clicked OK')
          }
        },
        autoCancel: true
      })
    }
  }

  confirmDeleteTag(tag: string) {
    this.tagToDelete = tag
    this.showDeleteConfirm = true
  }

  async deleteTag() {
    if (this.tagToDelete) {
      await DataService.getInstance().deleteTag(this.tagToDelete)
      this.tagToDelete = ''
      this.showDeleteConfirm = false
      await this.loadTags()
    }
  }

  cancelDeleteTag() {
    this.tagToDelete = ''
    this.showDeleteConfirm = false
  }

  build() {
    Stack() {
      Column() {
        // 安全区域占位
        Blank()
          .height(48)
        
        Row() {
          Button() {
            Image($r('app.media.return'))
              .width(24)
              .height(24)
              // .fillColor(AppStyle.textPrimary)
          }
          .type(ButtonType.Normal)
          .backgroundColor(Color.Transparent)
          .width(44)
          .height(44)
          .borderRadius(22)
          .onClick(() => {
            if (this.uiContext) {
              this.uiContext.getRouter().back()
            }
          })

          Text('标签管理')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppStyle.textPrimary)
            .layoutWeight(1)
            .margin({ left: 4 })
        }
        .width('100%')
        .padding({ left: 20, bottom: 16, right: 20 })

        Column() {
          Row() {
            TextInput({ text: this.newTag, placeholder: '输入新标签' })
              .layoutWeight(1)
              .height(48)
              .maxLength(20)
              .backgroundColor(AppStyle.surface)
              .borderRadius(12)
              .border({ width: 1, color: AppStyle.border })
              .padding({ left: 16, right: 16 })
              .fontColor(AppStyle.textPrimary)
              .placeholderColor(AppStyle.textTertiary)
              .onChange((value: string) => {
                this.newTag = value
              })
              .onSubmit(() => {
                this.addTag()
              })

            Button() {
              Text('+')
                .fontSize(24)
                .fontColor('#FFFFFF')
            }
            .type(ButtonType.Normal)
            .backgroundColor(AppStyle.primary)
            .width(48)
            .height(48)
            .borderRadius(12)
            .margin({ left: 12 })
            .onClick(() => {
              this.addTag()
            })
          }
          .width('100%')

          Row() {
            Text(`${this.newTag.trim().length}/20`)
              .fontSize(12)
              .fontColor(this.newTag.trim().length > 20 ? AppStyle.danger : AppStyle.textTertiary)
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .padding({ right: 60, top: 6 })
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 16 })

        if (this.isLoading) {
          Column() {
            LoadingProgress()
              .width(40)
              .height(40)
              .color(AppStyle.primary)
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.tags.length === 0) {
          Column() {
            Column() {
              Text('暂无标签')
                .fontSize(16)
                .fontColor(AppStyle.textSecondary)
                .margin({ bottom: 4 })
              Text('在笔记中添加标签后会显示在这里')
                .fontSize(14)
                .fontColor(AppStyle.textTertiary)
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)
          }
          .layoutWeight(1)
          .width('100%')
        } else {
          WaterFlow() {
            ForEach(this.tags, (tag: string) => {
              FlowItem() {
                Row() {
                  Text(tag)
                    .fontSize(14)
                    .fontColor(AppStyle.textSecondary)
                    .layoutWeight(1)
                  Button() {
                    Image($r('app.media.delete'))
                      .width(16)
                      .height(16)
                      .fillColor(AppStyle.textTertiary)
                  }
                  .type(ButtonType.Normal)
                  .backgroundColor(Color.Transparent)
                  .width(32)
                  .height(32)
                  .alignSelf(ItemAlign.Center)
                  .onClick(() => {
                    this.confirmDeleteTag(tag)
                  })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                .padding({ left: 16, right: 8, top: 4, bottom: 4 })
                .backgroundColor(AppStyle.surface)
                .border({ width: 1, color: AppStyle.border })
                .borderRadius(10)
              }
            }, (tag: string) => tag)
          }
          .columnsTemplate('1fr 1fr')
          .columnsGap(8)
          .rowsGap(8)
          .padding({ left: 20, right: 20, bottom: 20 })
          .layoutWeight(1)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(AppStyle.bg)
      
      if (this.showDeleteConfirm) {
        Column() {
          Column() {
            Text('确认删除标签')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(AppStyle.textPrimary)
              .margin({ bottom: 8 })
            
            Text(`删除标签「${this.tagToDelete}」后，该标签将从所有笔记中移除。`)
              .fontSize(14)
              .fontColor(AppStyle.textSecondary)
              .margin({ bottom: 24 })
            
            Row() {
              Button('取消')
                .type(ButtonType.Normal)
                .backgroundColor(AppStyle.surfaceSoft)
                .fontColor(AppStyle.primary)
                .layoutWeight(1)
                .height(44)
                .borderRadius(12)
                .onClick(() => {
                  this.cancelDeleteTag()
                })
              
              Button('删除')
                .type(ButtonType.Normal)
                .backgroundColor(AppStyle.danger)
                .fontColor('#FFFFFF')
                .layoutWeight(1)
                .height(44)
                .borderRadius(12)
                .margin({ left: 12 })
                .onClick(() => {
                  this.deleteTag()
                })
            }
            .width('100%')
          }
          .width('85%')
          .padding(24)
          .backgroundColor(AppStyle.surface)
          .borderRadius(16)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('rgba(0, 0, 0, 0.5)')
      }
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
