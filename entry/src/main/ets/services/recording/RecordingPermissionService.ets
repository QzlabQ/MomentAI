import { abilityAccessCtrl, Context, PermissionRequestResult, Permissions } from '@kit.AbilityKit'
import { BusinessError } from '@kit.BasicServicesKit'

const MICROPHONE_PERMISSION: Permissions = 'ohos.permission.MICROPHONE'
const MICROPHONE_PERMISSION_REQUIRED_MESSAGE: string = '请先允许使用麦克风权限'
const MICROPHONE_PERMISSION_REQUEST_FAILED_MESSAGE: string = '暂时无法请求麦克风权限，请稍后再试'

export abstract class RecordingPermissionGateway {
  abstract requestPermissionsFromUser(
    context: Context,
    permissions: Array<Permissions>
  ): Promise<PermissionRequestResult>

  abstract requestGlobalSwitch(context: Context, type: abilityAccessCtrl.SwitchType): Promise<boolean>
}

class AtManagerRecordingPermissionGateway extends RecordingPermissionGateway {
  private readonly atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager()

  async requestPermissionsFromUser(
    context: Context,
    permissions: Array<Permissions>
  ): Promise<PermissionRequestResult> {
    return this.atManager.requestPermissionsFromUser(context, permissions)
  }

  async requestGlobalSwitch(context: Context, type: abilityAccessCtrl.SwitchType): Promise<boolean> {
    return this.atManager.requestGlobalSwitch(context, type)
  }
}

function getBusinessErrorMessage(error: Object, fallback: string): string {
  const businessError: BusinessError = error as BusinessError
  const message: string = businessError.message ?? ''
  if (message.length > 0) {
    return message
  }
  return fallback
}

export class RecordingPermissionService {
  private readonly gateway: RecordingPermissionGateway

  private constructor(gateway: RecordingPermissionGateway) {
    this.gateway = gateway
  }

  static create(): RecordingPermissionService {
    return new RecordingPermissionService(new AtManagerRecordingPermissionGateway())
  }

  static createForTest(gateway: RecordingPermissionGateway): RecordingPermissionService {
    return new RecordingPermissionService(gateway)
  }

  async ensureMicrophoneReady(context: Context): Promise<void> {
    let requestResult: PermissionRequestResult
    try {
      requestResult = await this.gateway.requestPermissionsFromUser(context, [MICROPHONE_PERMISSION])
    } catch (error) {
      const message: string = getBusinessErrorMessage(error as Object, MICROPHONE_PERMISSION_REQUEST_FAILED_MESSAGE)
      throw new Error(message)
    }

    if (!this.isMicrophoneGranted(requestResult)) {
      throw new Error(MICROPHONE_PERMISSION_REQUIRED_MESSAGE)
    }

  }

  private isMicrophoneGranted(result: PermissionRequestResult): boolean {
    return result.authResults.length > 0
      && result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED
  }
}
