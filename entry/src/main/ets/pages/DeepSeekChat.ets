import { http } from '@kit.NetworkKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { DeepSeekMessage, DeepSeekRequest, DeepSeekResponse, DeepSeekChoice } from '../models/DeepSeek'
import { ApiKeyService } from '../services/ApiKeyService'
import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'

@Entry
@ComponentV2
struct DeepSeekChat {
  private uiContext: UIContext | null = null
  @Local inputText: string = ''
  @Local responseText: string = ''
  @Local isLoading: boolean = false

  private SYSTEM_PROMPT: string = ''
  private MODEL: string = 'deepseek-v4-flash'
  private API_URL: string = 'https://api.deepseek.com/chat/completions'

  private get API_KEY(): string {
    return ApiKeyService.getInstance().getApiKey()
  }

  onPageShow() {
    this.uiContext = this.getUIContext()
  }

  async sendMessage() {
    if (!this.inputText.trim()) {
      return
    }

    if (!this.API_KEY) {
      this.responseText = '请先在设置中配置API_KEY'
      return
    }

    if (!this.MODEL) {
      this.responseText = '请先在代码中配置MODEL'
      return
    }

    this.isLoading = true
    this.responseText = '正在思考...'

    try {
      const httpRequest = http.createHttp()
      
      const messages: DeepSeekMessage[] = []
      if (this.SYSTEM_PROMPT) {
        messages.push(new DeepSeekMessage('system', this.SYSTEM_PROMPT))
      }
      messages.push(new DeepSeekMessage('user', this.inputText))

      const requestBody = new DeepSeekRequest(this.MODEL, messages, 0.7)

      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${this.API_KEY}`
        },
        extraData: JSON.stringify(requestBody),
        expectDataType: http.HttpDataType.STRING,
        readTimeout: 60000,
        connectTimeout: 60000
      }

      const data = await httpRequest.request(this.API_URL, options)
      
      if (data.responseCode === 200) {
        const result: DeepSeekResponse = this.parseDeepSeekResponse(data.result as string)
        if (result.choices && result.choices.length > 0) {
          this.responseText = result.choices[0].message.content
        } else {
          this.responseText = '未获取到有效响应'
        }
      } else {
        this.responseText = `请求失败，状态码: ${data.responseCode}`
      }
      
      httpRequest.destroy()
    } catch (error) {
      const err = error as BusinessError
      this.responseText = `错误: ${JSON.stringify(err)}`
    } finally {
      this.isLoading = false
    }
  }

  parseDeepSeekResponse(jsonString: string): DeepSeekResponse {
    const jsonObj = JSON.parse(jsonString) as Record<string, Object>
    const response = new DeepSeekResponse()
    
    if (jsonObj['id']) {
      response.id = jsonObj['id'] as string
    }
    if (jsonObj['object']) {
      response.object = jsonObj['object'] as string
    }
    if (jsonObj['created']) {
      response.created = jsonObj['created'] as number
    }
    if (jsonObj['model']) {
      response.model = jsonObj['model'] as string
    }
    if (jsonObj['choices']) {
      const choicesArray = jsonObj['choices'] as Record<string, Object>[]
      response.choices = choicesArray.map((choiceObj: Record<string, Object>) => {
        const choice = new DeepSeekChoice()
        if (choiceObj['index']) {
          choice.index = choiceObj['index'] as number
        }
        if (choiceObj['finish_reason']) {
          choice.finish_reason = choiceObj['finish_reason'] as string
        }
        if (choiceObj['message']) {
          const messageObj = choiceObj['message'] as Record<string, string>
          choice.message = new DeepSeekMessage(messageObj['role'] || '', messageObj['content'] || '')
        }
        return choice
      })
    }
    
    return response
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
