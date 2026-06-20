import { ThemeManager } from '../theme/Theme'
import { DeviceUtils } from '../utils/DeviceUtils'
import mathcalc from 'libmathcalc.so'

/**
 * Native C++ 测试页（开发者模式）。
 * 通过 NAPI 调用 libmathcalc.so 中的 sqrt / cos 实现，验证 Native 模块可用性。
 */
@Entry
@ComponentV2
struct NativeMathTest {
  private uiContext: UIContext | null = null

  @Local inputValue: string = ''
  @Local sqrtResult: string = ''
  @Local cosResult: string = ''
  @Local errorMsg: string = ''

  onPageShow() {
    this.uiContext = this.getUIContext()
  }

  /**
   * 触发计算：调用 native C++ 的 sqrt 与 cos。
   */
  calculate(): void {
    this.errorMsg = ''
    this.sqrtResult = ''
    this.cosResult = ''

    const trimmed = this.inputValue.trim()
    if (trimmed.length === 0) {
      this.errorMsg = '请输入一个数字'
      return
    }

    const value = Number(trimmed)
    if (Number.isNaN(value)) {
      this.errorMsg = '输入不是合法数字'
      return
    }

    try {
      const sqrtValue = mathcalc.sqrt(value)
      const cosValue = mathcalc.cos(value)

      this.sqrtResult = this.formatNumber(sqrtValue)
      this.cosResult = this.formatNumber(cosValue)
    } catch (e) {
      this.errorMsg = `Native 调用失败: ${(e as Error).message ?? e}`
    }
  }

  /**
   * 格式化数字输出：NaN/Infinity 直接转字符串，其余保留 6 位小数。
   */
  formatNumber(value: number): string {
    if (Number.isNaN(value)) {
      return 'NaN'
    }
    if (!Number.isFinite(value)) {
      return value > 0 ? 'Infinity' : '-Infinity'
    }
    return value.toFixed(6)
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

        Text('Native C++ 测试')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeManager.getInstance().colors.textPrimary)
          .layoutWeight(1)
          .padding({ left: 12 })
      }
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('default') })
      .padding({ left: DeviceUtils.getPageSidePadding(), bottom: 16, right: DeviceUtils.getPageSidePadding() })

      Scroll() {
        Column() {
          // 说明卡片
          Column() {
            Text('说明')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .margin({ bottom: 8 })

            Text('本页用于验证 Native C++ 模块（libmathcalc.so）是否可正常工作。输入一个数字后点击「计算」，将通过 NAPI 调用 C++ 标准库的 sqrt 与 cos 函数。')
              .fontSize(14)
              .fontColor(ThemeManager.getInstance().colors.textSecondary)
              .lineHeight(22)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 20, bottom: 20 })
          .backgroundColor(ThemeManager.getInstance().colors.surface)
          .borderRadius(16)
          .border({ width: 1, color: ThemeManager.getInstance().colors.border })
          .margin({ left: 20, right: 20, top: 8 })

          // 输入区
          Column() {
            Text('输入数字')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .margin({ bottom: 10 })

            TextInput({ text: this.inputValue, placeholder: '例如 16 或 3.14' })
              .type(InputType.Number)
              .inputFilter('^[-]?\\d*\\.?\\d*$')
              .fontSize(16)
              .fontColor(ThemeManager.getInstance().colors.textPrimary)
              .backgroundColor(ThemeManager.getInstance().colors.bg)
              .borderRadius(12)
              .border({ width: 1, color: ThemeManager.getInstance().colors.border })
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              .onChange((value: string) => {
                this.inputValue = value
              })

            Button('计算')
              .type(ButtonType.Normal)
              .backgroundColor(ThemeManager.getInstance().colors.primary)
              .fontColor(ThemeManager.getInstance().colors.textOnPrimary)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .width('100%')
              .height(48)
              .borderRadius(12)
              .margin({ top: 16 })
              .onClick(() => {
                this.calculate()
              })
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 20, bottom: 20 })
          .backgroundColor(ThemeManager.getInstance().colors.surface)
          .borderRadius(16)
          .border({ width: 1, color: ThemeManager.getInstance().colors.border })
          .margin({ left: 20, right: 20, top: 12 })

          // 错误提示
          if (this.errorMsg.length > 0) {
            Text(this.errorMsg)
              .fontSize(14)
              .fontColor(ThemeManager.getInstance().colors.danger)
              .width('100%')
              .padding({ left: 20, right: 20, top: 12 })
          }

          // 结果区
          if (this.sqrtResult.length > 0 || this.cosResult.length > 0) {
            Column() {
              Text('计算结果（来自 C++ Native）')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeManager.getInstance().colors.textPrimary)
                .margin({ bottom: 14 })

              Row() {
                Text('平方根 sqrt(x)')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.textSecondary)
                  .layoutWeight(1)

                Text(this.sqrtResult)
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeManager.getInstance().colors.primary)
              }
              .width('100%')
              .padding({ top: 10, bottom: 10 })

              Divider()
                .color(ThemeManager.getInstance().colors.border)

              Row() {
                Text('余弦 cos(x) 弧度')
                  .fontSize(14)
                  .fontColor(ThemeManager.getInstance().colors.textSecondary)
                  .layoutWeight(1)

                Text(this.cosResult)
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeManager.getInstance().colors.primary)
              }
              .width('100%')
              .padding({ top: 10, bottom: 10 })
            }
            .width('100%')
            .padding({ left: 20, right: 20, top: 20, bottom: 20 })
            .backgroundColor(ThemeManager.getInstance().colors.surface)
            .borderRadius(16)
            .border({ width: 1, color: ThemeManager.getInstance().colors.border })
            .margin({ left: 20, right: 20, top: 12 })
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('default') })
        .padding({ bottom: 40 })
      }
      .layoutWeight(1)
      .width('100%')
      .constraintSize({ maxWidth: DeviceUtils.getPageMaxWidth('default') })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(ThemeManager.getInstance().colors.bg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
