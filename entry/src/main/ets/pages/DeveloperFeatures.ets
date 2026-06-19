import { ThemeManager } from '../theme/Theme'

@Entry
@ComponentV2
struct DeveloperFeatures {
  private uiContext: UIContext | null = null

  onPageShow() {
    this.uiContext = this.getUIContext()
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

        Text('开发者功能')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)
          .padding({ left: 12 })
      }
      .width('100%')
      .padding({ left: 20, bottom: 16, right: 20 })

      Column() {
        Row() {
          Text('DeepSeek云端大模型调用')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)

          Text('>')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 16, bottom: 16 })
        .onClick(() => {
          if (this.uiContext) {
            this.uiContext.getRouter().pushUrl({
              url: 'pages/DeepSeekChat'
            }).catch(() => {
            })
          }
        })

        Divider()
          .color(ThemeManager.getInstance().colors.border)
          .margin({ left: 20 })

        Row() {
          Text('Native C++ 计算（sqrt / cos）')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)

          Text('>')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textTertiary)
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 16, bottom: 16 })
        .onClick(() => {
          if (this.uiContext) {
            this.uiContext.getRouter().pushUrl({
              url: 'pages/NativeMathTest'
            }).catch(() => {
            })
          }
        })
      }
      .width('100%')
      .backgroundColor(ThemeManager.getInstance().colors.surface)
      .borderRadius(16)
      .border({ width: 1, color: ThemeManager.getInstance().colors.border })
      .margin({ left: 20, right: 20, top: 8 })

      Blank()
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
