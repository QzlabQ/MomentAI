import { DataService } from '../services/DataService'
import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'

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
              // .fillColor(ThemeManager.getInstance().colors.textPrimary)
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
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)
            .margin({ left: 4 })
        }
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('default') })
        .padding({ left: DeviceUtils.getPageSidePadding(), bottom: 16, right: DeviceUtils.getPageSidePadding() })

        Column() {
          Row() {
            TextInput({ text: this.newTag, placeholder: '输入新标签' })
              .layoutWeight(1)
              .height(48)
              .maxLength(20)
              .backgroundColor(ThemeManager.getInstance().colors.surface)
              .borderRadius(12)
              .border({ width: 1, color: ThemeManager.getInstance().colors.border })
              .padding({ left: 16, right: 16 })
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .placeholderColor(ThemeManager.getInstance().colors.textTertiary)
              .onChange((value: string) => {
                this.newTag = value
              })
              .onSubmit(() => {
                this.addTag()
              })

            Button() {
              Text('+')
                .fontSize(24)
                .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
            }
            .type(ButtonType.Normal)
            .backgroundColor(ThemeManager.getInstance().colors.primary)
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
              .fontColor(this.newTag.trim().length > 20 ? ThemeManager.getInstance().colors.danger : ThemeManager.getInstance().colors.textTertiary)
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .padding({ right: 60, top: 6 })
        }
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('default') })
        .padding({ left: DeviceUtils.getPageSidePadding(), right: DeviceUtils.getPageSidePadding(), bottom: 16 })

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
        } else if (this.tags.length === 0) {
          Column() {
            Column() {
              Text('暂无标签')
                .fontSize(16)
                .fontColor(ThemeManager.getInstance().colors.textSecondary)
                .margin({ bottom: 4 })
              Text('在笔记中添加标签后会显示在这里')
                .fontSize(14)
                .fontColor(ThemeManager.getInstance().colors.textTertiary)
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
                    .fontColor(ThemeManager.getInstance().colors.textSecondary)
                    .layoutWeight(1)
                  Button() {
                    Image($r('app.media.delete'))
                      .width(16)
                      .height(16)
                      .fillColor(ThemeManager.getInstance().colors.textTertiary)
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
                .backgroundColor(ThemeManager.getInstance().colors.surface)
                .border({ width: 1, color: ThemeManager.getInstance().colors.border })
                .borderRadius(10)
              }
            }, (tag: string) => tag)
          }
          .columnsTemplate(DeviceUtils.isLargeScreen() ? '1fr 1fr 1fr' : '1fr 1fr')
          .columnsGap(8)
          .rowsGap(8)
          .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('default') })
          .padding({ left: DeviceUtils.getPageSidePadding(), right: DeviceUtils.getPageSidePadding(), bottom: 20 })
          .layoutWeight(1)
        }
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(ThemeManager.getInstance().colors.bg)
      
      if (this.showDeleteConfirm) {
        Column() {
          Column() {
            Text('确认删除标签')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .margin({ bottom: 8 })
            
            Text(`删除标签「${this.tagToDelete}」后，该标签将从所有笔记中移除。`)
              .fontSize(14)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .margin({ bottom: 24 })
            
            Row() {
              Button('取消')
                .type(ButtonType.Normal)
                .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
                .fontColor(ThemeManager.getInstance().colors.primary)
                .layoutWeight(1)
                .height(44)
                .borderRadius(12)
                .onClick(() => {
                  this.cancelDeleteTag()
                })
              
              Button('删除')
                .type(ButtonType.Normal)
                .backgroundColor(ThemeManager.getInstance().colors.danger)
                .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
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
          .width(DeviceUtils.getDialogWidthPercent())
          .constraintSize({ maxWidth: 520 })
          .padding(24)
          .backgroundColor(ThemeManager.getInstance().colors.surface)
          .borderRadius(16)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(ThemeManager.getInstance().colors.overlay)
      }
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
