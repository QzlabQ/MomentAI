@Entry
@ComponentV2
struct Settings {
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
        .backgroundColor('#FFFFFF')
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
          .fontColor('#182033')
          .layoutWeight(1)
          .padding({ left: 12 })
      }
      .width('100%')
      .padding({ left: 20, bottom: 16, right: 20 })

      Column() {
        Row() {
          Text('关于')
            .fontSize(16)
            .fontColor('#182033')
            .layoutWeight(1)

          Text('>')
            .fontSize(16)
            .fontColor('#8A93A3')
        }
        .width('100%')
        .height(56)
        .padding({ left: 20, right: 20 })
        .backgroundColor('#FFFFFF')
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
      .border({ width: 1, color: '#E3E7EF' })
      .margin({ left: 20, right: 20, top: 8 })

    Column() {
      Row() {
        Text('开发者功能')
            .fontSize(16)
            .fontColor('#182033')
            .layoutWeight(1)

          Text('>')
            .fontSize(16)
            .fontColor('#8A93A3')
        }
        .width('100%')
        .height(56)
        .padding({ left: 20, right: 20 })
        .backgroundColor('#FFFFFF')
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
      .border({ width: 1, color: '#E3E7EF' })
      .margin({ left: 20, right: 20, top: 10 })

    Blank()
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F7FB')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
