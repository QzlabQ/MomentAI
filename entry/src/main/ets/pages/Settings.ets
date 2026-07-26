import { DataService } from '../services/DataService'
import { ApiKeyService } from '../services/ApiKeyService'
import { AsrSettingsService } from '../services/asr/AsrSettingsService'
import { RECORDING_UI_TEXT } from '../services/recording/RecordingUiText'
import { ThemeManager, ThemeType, getThemePrimaryColor } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'

@Entry
@ComponentV2
struct Settings {
  private uiContext: UIContext | null = null
  @Local selectedTheme: ThemeType = ThemeType.BLUE
  @Local showApiKeyInput: boolean = false
  @Local apiKeyInput: string = ''
  @Local hasCustomApiKey: boolean = false
  @Local apiKeyStatusMessage: string = ''
  @Local apiKeyStatusIsError: boolean = false
  @Local showAsrInput: boolean = false
  @Local asrWorkspaceIdInput: string = ''
  @Local asrApiKeyInput: string = ''
  @Local hasAsrConfig: boolean = false
  @Local asrStatusMessage: string = ''
  @Local asrStatusIsError: boolean = false
  @Local isLargeScreen: boolean = false
  @Local is2in1: boolean = false

  onPageShow() {
    this.uiContext = this.getUIContext()
    this.selectedTheme = ThemeManager.getInstance().getType()
    this.hasCustomApiKey = ApiKeyService.getInstance().hasCustomKey()
    this.apiKeyStatusIsError = false
    this.syncAsrSettings()
    this.isLargeScreen = DeviceUtils.isLargeScreen()
    this.is2in1 = DeviceUtils.is2in1()
  }

  getContentMaxWidth(): number {
    return DeviceUtils.getPageMaxWidth('default')
  }

  getPageSidePadding(): number {
    return DeviceUtils.getPageSidePadding()
  }

  async selectTheme(theme: ThemeType) {
    if (theme === this.selectedTheme) {
      return
    }
    this.selectedTheme = theme
    ThemeManager.getInstance().applyTheme(theme)
    await DataService.getInstance().saveTheme(theme)
  }

  private clearApiKeyStatusSoon() {
    setTimeout(() => {
      this.apiKeyStatusMessage = ''
      this.apiKeyStatusIsError = false
    }, 2000)
  }

  private clearAsrStatusSoon() {
    setTimeout(() => {
      this.asrStatusMessage = ''
      this.asrStatusIsError = false
    }, 2000)
  }

  private syncAsrSettings() {
    const config = AsrSettingsService.getInstance().getConfig()
    this.asrWorkspaceIdInput = config.workspaceId
    this.asrApiKeyInput = config.apiKey
    this.hasAsrConfig = AsrSettingsService.getInstance().hasUsableConfig()
    this.asrStatusMessage = ''
    this.asrStatusIsError = false
  }

  async saveApiKey() {
    const key = this.apiKeyInput.trim()
    if (!key) {
      this.apiKeyStatusMessage = '请输入 API Key'
      this.apiKeyStatusIsError = true
      return
    }
    if (!ApiKeyService.getInstance().validateApiKey(key)) {
      this.apiKeyStatusMessage = 'API Key 格式不正确，仅支持以 sk- 开头的 DeepSeek 官方 Key'
      this.apiKeyStatusIsError = true
      return
    }

    await ApiKeyService.getInstance().saveApiKey(key)
    this.hasCustomApiKey = true
    this.showApiKeyInput = false
    this.apiKeyInput = ''
    this.apiKeyStatusMessage = 'API Key 已保存'
    this.apiKeyStatusIsError = false
    this.clearApiKeyStatusSoon()
  }

  async clearApiKey() {
    await ApiKeyService.getInstance().clearApiKey()
    this.hasCustomApiKey = false
    this.showApiKeyInput = false
    this.apiKeyInput = ''
    this.apiKeyStatusMessage = '已清除自定义 API Key，将使用默认 Key'
    this.apiKeyStatusIsError = false
    this.clearApiKeyStatusSoon()
  }

  async saveAsrConfig() {
    const service = AsrSettingsService.getInstance()
    const validationMessage = service.validateConfig({
      provider: 'alibaba',
      workspaceId: this.asrWorkspaceIdInput,
      apiKey: this.asrApiKeyInput,
      language: 'zh-CN'
    })
    if (validationMessage.length > 0) {
      this.asrStatusMessage = validationMessage
      this.asrStatusIsError = true
      return
    }

    const saved = await service.saveConfig({
      provider: 'alibaba',
      workspaceId: this.asrWorkspaceIdInput,
      apiKey: this.asrApiKeyInput,
      language: 'zh-CN'
    })
    if (!saved) {
      this.asrStatusMessage = '实时语音转写配置保存失败'
      this.asrStatusIsError = true
      return
    }

    this.hasAsrConfig = true
    this.showAsrInput = false
    this.asrStatusMessage = RECORDING_UI_TEXT.asrSaveSuccess
    this.asrStatusIsError = false
    this.clearAsrStatusSoon()
  }

  async clearAsrConfig() {
    await AsrSettingsService.getInstance().clearConfig()
    this.hasAsrConfig = false
    this.showAsrInput = false
    this.asrWorkspaceIdInput = ''
    this.asrApiKeyInput = ''
    this.asrStatusMessage = '实时语音转写配置已清除'
    this.asrStatusIsError = false
    this.clearAsrStatusSoon()
  }

  openPage(url: string): void {
    if (this.uiContext) {
      this.uiContext.getRouter().pushUrl({ url: url }).catch(() => {
        // TODO: Implement error handling.
      })
    }
  }

  build() {
    Column() {
      Blank()
        .height(48)

      Scroll() {
        Row() {
          Column({ space: 10 }) {
            this.HeaderBuilder()
            this.SettingsContent()

            Blank()
              .height(24)
          }
          .width('100%')
          .constraintSize({ maxWidth: this.getContentMaxWidth() })
          .padding({ left: this.getPageSidePadding(), right: this.getPageSidePadding(), bottom: 24 })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  HeaderBuilder() {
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
    .padding({ bottom: 6 })
  }

  @Builder
  SettingsContent() {
    if (this.is2in1) {
      Row({ space: 16 }) {
        Column({ space: 10 }) {
          this.ThemeSection()
          this.NavigationRow('AI 助手', 'pages/AssistantPage')
          this.NavigationRow('关于', 'pages/About')
          this.NavigationRow('开发者功能', 'pages/DeveloperFeatures')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column() {
          this.ApiKeySection()
          Blank()
            .height(10)
          this.AsrSection()
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    } else if (this.isLargeScreen) {
      Column({ space: 12 }) {
        Row({ space: 12 }) {
          Column() {
            this.ThemeSection()
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Column({ space: 10 }) {
            this.NavigationRow('AI 助手', 'pages/AssistantPage')
            this.NavigationRow('关于', 'pages/About')
            this.NavigationRow('开发者功能', 'pages/DeveloperFeatures')
          }
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        this.ApiKeySection()
        this.AsrSection()
      }
      .width('100%')
    } else {
      Column({ space: 10 }) {
        this.ThemeSection()
        this.ApiKeySection()
        this.AsrSection()
        this.NavigationRow('AI 助手', 'pages/AssistantPage')
        this.NavigationRow('关于', 'pages/About')
        this.NavigationRow('开发者功能', 'pages/DeveloperFeatures')
      }
      .width('100%')
    }
  }

  @Builder
  ThemeSection() {
    Column() {
      Row() {
        Text('主题颜色')
          .fontSize(16)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 16, bottom: 8 })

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
  }

  @Builder
  ApiKeySection() {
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

        this.DisclosureArrow(this.showApiKeyInput)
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
          Text('配置自定义 DeepSeek API Key 后，所有 AI 功能将使用您的 Key。未配置时使用默认 Key。')
            .fontSize(13)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .width('100%')

          Text('仅支持 DeepSeek 官方 API Key，格式示例：sk-...')
            .fontSize(12)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
            .width('100%')

          TextInput({ text: this.apiKeyInput, placeholder: '输入 API Key (sk-...)' })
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
              .fontColor(this.apiKeyStatusIsError ?
                ThemeManager.getInstance().colors.danger :
                ThemeManager.getInstance().colors.primary)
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
  }

  @Builder
  AsrSection() {
    Column() {
      Row() {
        Text(RECORDING_UI_TEXT.asrSectionTitle)
          .fontSize(16)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)

        if (this.hasAsrConfig) {
          Text(RECORDING_UI_TEXT.asrConfigured)
            .fontSize(13)
            .fontColor(ThemeManager.getInstance().colors.primary)
            .margin({ right: 8 })
        }

        this.DisclosureArrow(this.showAsrInput)
      }
      .width('100%')
      .height(56)
      .padding({ left: 20, right: 20 })
      .onClick(() => {
        this.showAsrInput = !this.showAsrInput
      })

      if (this.showAsrInput) {
        Divider()
          .color(ThemeManager.getInstance().colors.border)
          .margin({ left: 20, right: 20 })

        Column({ space: 12 }) {
          Text(RECORDING_UI_TEXT.asrPrivacyNotice)
            .fontSize(13)
            .fontColor(ThemeManager.getInstance().colors.textSecondary)
            .width('100%')

          Text('当前仅支持阿里云实时语音转写，语言固定为中文。')
            .fontSize(12)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
            .width('100%')

          TextInput({
            text: this.asrWorkspaceIdInput,
            placeholder: RECORDING_UI_TEXT.asrWorkspaceIdPlaceholder
          })
            .fontSize(15)
            .width('100%')
            .height(44)
            .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
            .borderRadius(8)
            .padding({ left: 12, right: 12 })
            .type(InputType.Normal)
            .onChange((value: string) => {
              this.asrWorkspaceIdInput = value
            })

          TextInput({
            text: this.asrApiKeyInput,
            placeholder: RECORDING_UI_TEXT.asrApiKeyPlaceholder
          })
            .fontSize(15)
            .width('100%')
            .height(44)
            .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
            .borderRadius(8)
            .padding({ left: 12, right: 12 })
            .type(InputType.Normal)
            .onChange((value: string) => {
              this.asrApiKeyInput = value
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
                this.saveAsrConfig()
              })

            if (this.hasAsrConfig) {
              Button('清除')
                .fontSize(15)
                .fontColor(ThemeManager.getInstance().colors.danger)
                .backgroundColor(Color.Transparent)
                .border({ width: 1, color: ThemeManager.getInstance().colors.danger })
                .borderRadius(8)
                .height(40)
                .layoutWeight(1)
                .onClick(() => {
                  this.clearAsrConfig()
                })
            }
          }
          .width('100%')

          if (this.asrStatusMessage) {
            Text(this.asrStatusMessage)
              .fontSize(13)
              .fontColor(this.asrStatusIsError
                ? ThemeManager.getInstance().colors.danger
                : ThemeManager.getInstance().colors.primary)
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
  }

  @Builder
  NavigationRow(title: string, url: string) {
    Column() {
      Row() {
        Text(title)
          .fontSize(16)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)

        this.RightArrow()
      }
      .width('100%')
      .height(56)
      .padding({ left: 20, right: 20 })
      .onClick(() => {
        this.openPage(url)
      })
    }
    .width('100%')
    .borderRadius(14)
    .border({ width: 1, color: ThemeManager.getInstance().colors.border })
    .backgroundColor(ThemeManager.getInstance().colors.surface)
    .clip(true)
  }

  @Builder
  RightArrow() {
    Stack({ alignContent: Alignment.Center }) {
      Polyline({ width: 8, height: 14 })
        .points([[2, 2], [6, 7], [2, 12]])
        .fillOpacity(0)
        .stroke(ThemeManager.getInstance().colors.textTertiary)
        .strokeWidth(2)
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .width(8)
        .height(14)
    }
    .width(24)
    .height(24)
  }

  @Builder
  DisclosureArrow(expanded: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      Polyline({ width: 14, height: 8 })
        .points(expanded ? [[2, 6], [7, 2], [12, 6]] : [[2, 2], [7, 6], [12, 2]])
        .fillOpacity(0)
        .stroke(ThemeManager.getInstance().colors.textTertiary)
        .strokeWidth(2)
        .strokeLineCap(LineCapStyle.Round)
        .strokeLineJoin(LineJoinStyle.Round)
        .width(14)
        .height(8)
    }
    .width(24)
    .height(24)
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
