@Entry
@ComponentV2
struct About {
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

        Text('关于')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#182033')
          .layoutWeight(1)
          .padding({ left: 12 })
      }
      .width('100%')
      .padding({ left: 20, bottom: 16, right: 20 })

      Column() {
        Text('Moment')
          .fontSize(32)
          .fontWeight(FontWeight.Bold)
          .fontColor('#182033')
          .margin({ bottom: 8 })

        Text('Moment 0.2')
          .fontSize(15)
          .fontColor('#5E6677')
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: 28, bottom: 28 })
      .backgroundColor('#FFFFFF')
      .borderRadius(16)
      .border({ width: 1, color: '#E3E7EF' })
      .margin({ left: 20, right: 20, top: 8 })

      Blank()
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F6F7FB')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
