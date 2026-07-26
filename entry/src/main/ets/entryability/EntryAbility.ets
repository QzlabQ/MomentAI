import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit'
import { BusinessError } from '@kit.BasicServicesKit'
import { window } from '@kit.ArkUI'
import { notificationManager } from '@kit.NotificationKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { ApiKeyService } from '../services/ApiKeyService'
import { DataService } from '../services/DataService'
import { AsrSettingsService } from '../services/asr/AsrSettingsService'
import { ThemeManager } from '../theme/Theme'

const DOMAIN = 0x0000

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET)
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err))
    }
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate')

    ApiKeyService.getInstance().init(this.context).catch((error: Object) => {
      hilog.error(DOMAIN, 'testTag', 'Failed to initialize ApiKeyService. Cause: %{public}s', JSON.stringify(error))
    })

    AsrSettingsService.getInstance().init(this.context).catch((error: Object) => {
      hilog.error(DOMAIN, 'testTag', 'Failed to initialize AsrSettingsService. Cause: %{public}s', JSON.stringify(error))
    })

    DataService.getInstance().init(this.context).then(async () => {
      const theme = await DataService.getInstance().getTheme()
      ThemeManager.getInstance().applyTheme(theme)
    })
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy')
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate')

    windowStage.getMainWindow().then((windowClass) => {
      windowClass.setWindowLayoutFullScreen(true)
    })

    windowStage.loadContent('pages/Index', (err) => {
      if (err && err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err))
        return
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.')

      notificationManager.requestEnableNotification(this.context).then(() => {
        hilog.info(DOMAIN, 'testTag', 'Notification permission granted')
      }).catch((error: BusinessError) => {
        hilog.error(
          DOMAIN,
          'testTag',
          'Failed to request notification permission. Code: %{public}s, message: %{public}s',
          JSON.stringify(error.code),
          JSON.stringify(error.message)
        )
      })
    })
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy')
  }

  onForeground(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground')
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground')
  }
}
