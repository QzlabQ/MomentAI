import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'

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
        .backgroundColor(ThemeManager.getInstance().colors.surface)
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
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)
          .padding({ left: 12 })
      }
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('default') })
      .padding({ left: DeviceUtils.getPageSidePadding(), bottom: 16, right: DeviceUtils.getPageSidePadding() })

      Column() {
        Text('Moment')
          .fontSize(32)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .margin({ bottom: 8 })

        Text('Moment 0.2')
          .fontSize(15)
          .fontColor(ThemeManager.getInstance().colors.textSecondary)
      }
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('default') })
      .padding({ left: 24, right: 24, top: 28, bottom: 28 })
      .backgroundColor(ThemeManager.getInstance().colors.surface)
      .borderRadius(16)
      .border({ width: 1, color: ThemeManager.getInstance().colors.border })
      .margin({ left: DeviceUtils.getPageSidePadding(), right: DeviceUtils.getPageSidePadding(), top: 8 })

      Blank()
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
