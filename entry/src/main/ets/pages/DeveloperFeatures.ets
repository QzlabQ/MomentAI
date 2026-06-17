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
        .backgroundColor(Color.Transparent)
        .width(44)
        .height(44)
        .borderRadius(4)
        .onClick(() => {
          if (this.uiContext) {
            this.uiContext.getRouter().back()
          }
        })
    }
    .width('100%')

    Column() {
      Column() {
        Text('开发者功能')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1C1B1F')
          .layoutWeight(1)
          .padding({ left: 12 })
      }
      .width('100%')
      .padding({ left: 20, bottom: 16, right: 20 })

      Column() {
        Row() {
          Text('DeepSeek云端大模型调用')
            .fontSize(16)
            .fontColor('#1C1B1F')
            .layoutWeight(1)

          Text('>')
            .fontSize(16)
            .fontColor('#79747E')
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 16, bottom: 16 })
        .backgroundColor('#FFFFFF')
        .onClick(() => {
          if (this.uiContext) {
            this.uiContext.getRouter().pushUrl({
              url: 'pages/DeepSeekChat'
            }).catch(() => {
            })
          }
        })
      }
      .width('100%')
      .borderRadius(4)
      .margin({ left: 16, right: 16, top: 8 })
    }

    Blank()
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F8F5FF')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
