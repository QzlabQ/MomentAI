import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'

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
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('default') })
      .padding({ left: DeviceUtils.getPageSidePadding(), bottom: 16, right: DeviceUtils.getPageSidePadding() })

      Column() {
        Row() {
          Text('DeepSeekChat 调试入口（仅开发排障使用）')
            .fontSize(16)
            .fontColor(ThemeManager.getInstance().colors.textPrimary)
            .layoutWeight(1)

          this.RightArrow()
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

          this.RightArrow()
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
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('default') })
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
}
