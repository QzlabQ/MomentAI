import { DataService } from '../services/DataService'
import { ThemeManager, ThemeType, getThemePrimaryColor } from '../theme/Theme'

@Entry
@ComponentV2
struct Settings {
  private uiContext: UIContext | null = null
  @Local selectedTheme: ThemeType = ThemeType.BLUE

  onPageShow() {
    this.uiContext = this.getUIContext()
    this.selectedTheme = ThemeManager.getInstance().getType()
  }

  async selectTheme(theme: ThemeType) {
    if (theme === this.selectedTheme) {
      return
    }
    this.selectedTheme = theme
    ThemeManager.getInstance().applyTheme(theme)
    await DataService.getInstance().saveTheme(theme)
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
