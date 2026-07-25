import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'
import { DeepSeekChatFlow, DeepSeekChatFlowCallbacks } from './chat/DeepSeekChatFlow'

@Entry
@ComponentV2
struct DeepSeekChat {
  private uiContext: UIContext | null = null
  @Local inputText: string = ''
  @Local responseText: string = ''
  @Local isLoading: boolean = false

  private SYSTEM_PROMPT: string = ''
  private chatFlow: DeepSeekChatFlow = new DeepSeekChatFlow()

  onPageShow() {
    this.uiContext = this.getUIContext()
  }

  async sendMessage() {
    const callbacks: DeepSeekChatFlowCallbacks = {
      onStart: (): void => {
        this.responseText = ''
        this.isLoading = true
      },
      onToken: (token: string): void => {
        this.responseText += token
      },
      onComplete: (): void => {
        this.isLoading = false
      },
      onError: (message: string): void => {
        this.responseText = message
        this.isLoading = false
      }
    }

    await this.chatFlow.sendMessage(this.inputText, this.SYSTEM_PROMPT, callbacks)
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
        .backgroundColor(Color.Transparent)
        .width(44)
        .height(44)
        .borderRadius(4)
        .onClick(() => {
          if (this.uiContext) {
            this.uiContext.getRouter().back()
          }
        })

        Text('DeepSeek大模型')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)
          .padding({ left: 12 })
      }
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
      .padding({ left: DeviceUtils.getPageSidePadding(), bottom: 16, right: DeviceUtils.getPageSidePadding() })

      Column() {
        if (this.responseText) {
          Scroll() {
            Text(this.responseText)
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .width('100%')
              .padding(20)
          }
          .layoutWeight(1)
          .width('100%')
          .backgroundColor(ThemeManager.getInstance().colors.surface)
        } else {
          Column() {
            Text('请输入问题并点击发送')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textTertiary)
          }
          .layoutWeight(1)
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .backgroundColor(ThemeManager.getInstance().colors.surface)
        }

        Row() {
          TextArea({ placeholder: '请输入问题...' })
            .layoutWeight(1)
            .height(40)
            .borderRadius(4)
            .backgroundColor(ThemeManager.getInstance().colors.surfaceSoft)
            .padding({ left: 16, right: 16 })
            .onChange((value: string) => {
              this.inputText = value
            })

          Button('发送')
            .width(80)
            .height(40)
            .borderRadius(4)
            .margin({ left: 12 })
            .enabled(!this.isLoading)
            .onClick(() => {
              this.sendMessage()
            })
        }
        .width('100%')
        .padding(16)
      }
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('editor') })
      .layoutWeight(1)
      .borderRadius(4)
      .margin({ left: DeviceUtils.getListSidePadding(), right: DeviceUtils.getListSidePadding(), top: 8 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
