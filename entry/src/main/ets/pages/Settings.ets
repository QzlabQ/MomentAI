import { DataService } from '../services/DataService'
import { ApiKeyService } from '../services/ApiKeyService'
import { ThemeManager, ThemeType, getThemePrimaryColor } from '../theme/Theme'

@Entry
@ComponentV2
struct Settings {
  private uiContext: UIContext | null = null
  @Local selectedTheme: ThemeType = ThemeType.BLUE
  @Local showApiKeyInput: boolean = false
  @Local apiKeyInput: string = ''
  @Local hasCustomApiKey: boolean = false
  @Local apiKeyStatusMessage: string = ''

  onPageShow() {
    this.uiContext = this.getUIContext()
    this.selectedTheme = ThemeManager.getInstance().getType()
    this.hasCustomApiKey = ApiKeyService.getInstance().hasCustomKey()
  }

  async selectTheme(theme: ThemeType) {
    if (theme === this.selectedTheme) {
      return
    }
    this.selectedTheme = theme
    ThemeManager.getInstance().applyTheme(theme)
    await DataService.getInstance().saveTheme(theme)
  }

  async saveApiKey() {
    const key = this.apiKeyInput.trim()
    if (!key) {
      this.apiKeyStatusMessage = '请输入API Key'
      return
    }
    if (!ApiKeyService.getInstance().validateApiKey(key)) {
      this.apiKeyStatusMessage = 'API Key格式不正确（应以sk-开头）'
      return
    }
    await ApiKeyService.getInstance().saveApiKey(key)
    this.hasCustomApiKey = true
    this.showApiKeyInput = false
    this.apiKeyInput = ''
    this.apiKeyStatusMessage = 'API Key已保存'
    setTimeout(() => { this.apiKeyStatusMessage = '' }, 2000)
  }

  async clearApiKey() {
    await ApiKeyService.getInstance().clearApiKey()
    this.hasCustomApiKey = false
    this.showApiKeyInput = false
    this.apiKeyInput = ''
    this.apiKeyStatusMessage = '已清除自定义API Key，将使用默认Key'
    setTimeout(() => { this.apiKeyStatusMessage = '' }, 2000)
  }

  build() {
    Column() {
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

        Text('设置')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)
          .padding({ left: 12 })
      }
      .width('100%')
      .padding({ left: 20, bottom: 16, right: 20 })

      // 主题颜色
      Column() {
        Row() {
          Text('主题颜色')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 4, bottom: 8 })

        Row({ space: 12 }) {
          this.ThemeOptionBuilder(ThemeType.BLUE, '蓝色')
          this.ThemeOptionBuilder(ThemeType.GREEN, '绿色')
          this.ThemeOptionBuilder(ThemeType.RED, '红色')
          this.ThemeOptionBuilder(ThemeType.ORANGE, '橙色')
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 16 })
      }
      .width('100%')
      .borderRadius(14)
      .border({ width: 1, color: ThemeManager.getInstance().colors.border })
      .backgroundColor(ThemeManager.getInstance().colors.surface)
      .margin({ left: 20, right: 20, top: 8 })

      // DeepSeek API Key 配置
      Column() {
        Row() {
          Text('DeepSeek API Key')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)

          if (this.hasCustomApiKey) {
            Text('已配置')
              .fontSize(13)
              .fontColor(ThemeManager.getInstance().colors.primary)
              .margin({ right: 8 })
          }

          Text(this.showApiKeyInput ? '▼' : '▶')
            .fontSize(14)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
        }
        .width('100%')
        .height(56)
        .padding({ left: 20, right: 20 })
        .onClick(() => {
          this.showApiKeyInput = !this.showApiKeyInput
        })

        if (this.showApiKeyInput) {
          Divider()
            .color(ThemeManager.getInstance().colors.border)
            .margin({ left: 20, right: 20 })

          Column({ space: 12 }) {
            Text('配置自定义API Key后，所有AI功能将使用您的Key。未配置时使用默认Key。')
              .fontSize(13)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .width('100%')

            TextInput({ text: this.apiKeyInput, placeholder: '输入API Key (sk-...)' })
              .fontSize(15)
              .width('100%')
              .height(44)
              .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
              .borderRadius(8)
              .padding({ left: 12, right: 12 })
              .type(InputType.Normal)
              .onChange((value: string) => {
                this.apiKeyInput = value
              })

            Row({ space: 12 }) {
              Button('保存')
                .fontSize(15)
                .fontColor(Color.White)
                .backgroundColor(ThemeManager.getInstance().colors.primary)
                .borderRadius(8)
                .height(40)
                .layoutWeight(1)
                .onClick(() => {
                  this.saveApiKey()
                })

              if (this.hasCustomApiKey) {
                Button('清除')
                  .fontSize(15)
                  .fontColor(ThemeManager.getInstance().colors.danger)
                  .backgroundColor(Color.Transparent)
                  .border({ width: 1, color: ThemeManager.getInstance().colors.danger })
                  .borderRadius(8)
                  .height(40)
                  .layoutWeight(1)
                  .onClick(() => {
                    this.clearApiKey()
                  })
              }
            }
            .width('100%')

            if (this.apiKeyStatusMessage) {
              Text(this.apiKeyStatusMessage)
                .fontSize(13)
                .fontColor(ThemeManager.getInstance().colors.primary)
                .width('100%')
            }
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 16, bottom: 16 })
        }
      }
      .width('100%')
      .borderRadius(14)
      .border({ width: 1, color: ThemeManager.getInstance().colors.border })
      .backgroundColor(ThemeManager.getInstance().colors.surface)
      .margin({ left: 20, right: 20, top: 10 })

      Column() {
        Row() {
          Text('关于')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)

          Text('>')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
        }
        .width('100%')
        .height(56)
        .padding({ left: 20, right: 20 })
        .backgroundColor(ThemeManager.getInstance().colors.surface)
        .onClick(() => {
          if (this.uiContext) {
            this.uiContext.getRouter().pushUrl({
              url: 'pages/About'
            }).catch(() => {
              // TODO: Implement error handling.
            })
          }
        })
      }
      .width('100%')
      .borderRadius(14)
      .border({ width: 1, color: ThemeManager.getInstance().colors.border })
      .margin({ left: 20, right: 20, top: 10 })

    Column() {
      Row() {
        Text('开发者功能')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)

          Text('>')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
        }
        .width('100%')
        .height(56)
        .padding({ left: 20, right: 20 })
        .backgroundColor(ThemeManager.getInstance().colors.surface)
        .onClick(() => {
          if (this.uiContext) {
            this.uiContext.getRouter().pushUrl({
              url: 'pages/DeveloperFeatures'
            }).catch(() => {
              // TODO: Implement error handling.
            })
          }
        })
      }
      .width('100%')
      .borderRadius(14)
      .border({ width: 1, color: ThemeManager.getInstance().colors.border })
      .margin({ left: 20, right: 20, top: 10 })

    Blank()
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  ThemeOptionBuilder(theme: ThemeType, label: string) {
    Column({ space: 8 }) {
      Stack() {
        Circle()
          .width(40)
          .height(40)
          .fill(getThemePrimaryColor(theme))
        if (this.selectedTheme === theme) {
          Circle()
            .width(48)
            .height(48)
            .fill(Color.Transparent)
            .stroke(ThemeManager.getInstance().colors.primary)
            .strokeWidth(2)
        }
      }
      .width(48)
      .height(48)

      Text(label)
        .fontSize(13)
        .fontColor(this.selectedTheme === theme ?
          ThemeManager.getInstance().colors.primary :
          ThemeManager.getInstance().colors.textSecondary)
    }
    .layoutWeight(1)
    .padding({ top: 12, bottom: 12 })
    .borderRadius(12)
    .backgroundColor(this.selectedTheme === theme ?
      ThemeManager.getInstance().colors.primarySoft :
      ThemeManager.getInstance().colors.surfaceSoft)
    .onClick(() => {
      this.selectTheme(theme)
    })
  }
}
