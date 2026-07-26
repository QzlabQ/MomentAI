import { abilityAccessCtrl, Context, PermissionRequestResult, Permissions } from '@kit.AbilityKit'
import { describe, expect, it } from '@ohos/hypium'
import {
  RecordingPermissionGateway,
  RecordingPermissionService
} from '../../../main/ets/services/recording/RecordingPermissionService'

class FakePermissionManager extends RecordingPermissionGateway {
  permissionResult: PermissionRequestResult = {
    permissions: ['ohos.permission.MICROPHONE'],
    authResults: [abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED],
    dialogShownResults: [false],
    errorReasons: []
  }
  requestPermissionsCount: number = 0
  requestGlobalSwitchCount: number = 0

  async requestPermissionsFromUser(
    _context: Context,
    _permissions: Array<Permissions>
  ): Promise<PermissionRequestResult> {
    this.requestPermissionsCount += 1
    return this.permissionResult
  }

  async requestGlobalSwitch(_context: Context, _type: abilityAccessCtrl.SwitchType): Promise<boolean> {
    this.requestGlobalSwitchCount += 1
    return true
  }
}

export default function recordingPermissionServiceTest() {
  describe('RecordingPermissionService', () => {
    it('requests microphone permission before recording starts without blocking on global switch checks', 0, async () => {
      const manager = new FakePermissionManager()
      const service = RecordingPermissionService.createForTest(manager)

      await service.ensureMicrophoneReady({} as Context)

      expect(manager.requestPermissionsCount).assertEqual(1)
      expect(manager.requestGlobalSwitchCount).assertEqual(0)
    })

    it('throws a readable error when microphone permission is denied', 0, async () => {
      const manager = new FakePermissionManager()
      manager.permissionResult = {
        permissions: ['ohos.permission.MICROPHONE'],
        authResults: [abilityAccessCtrl.GrantStatus.PERMISSION_DENIED],
        dialogShownResults: [true],
        errorReasons: []
      }
      const service = RecordingPermissionService.createForTest(manager)

      let message: string = ''
      try {
        await service.ensureMicrophoneReady({} as Context)
      } catch (error) {
        message = (error as Error).message
      }

      expect(message.length > 0).assertTrue()
      expect(manager.requestPermissionsCount).assertEqual(1)
      expect(manager.requestGlobalSwitchCount).assertEqual(0)
    })
  })
}
