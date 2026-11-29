import { abilityAccessCtrl, bundleManager, common } from '@kit.AbilityKit';
import { ImeSettings } from '../common/SettingsStore';
import { CoreSpeechRecognizer } from './CoreSpeechRecognizer';
import { CloudWhisperRecognizer } from './CloudWhisperRecognizer';
import { VoiceCallbacks, VoiceRecognizer } from './SpeechTypes';

export function checkMicPermission(): boolean {
  try {
    const bundleInfo = bundleManager.getBundleInfoForSelfSync(
      bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION
    );
    const tokenId = bundleInfo.appInfo.accessTokenId;
    const atManager = abilityAccessCtrl.createAtManager();
    const status = atManager.checkAccessTokenSync(tokenId, 'ohos.permission.MICROPHONE');
    return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
  } catch (_) {
    return false;
  }
}

export class SpeechManager {
  private coreSpeech: CoreSpeechRecognizer = new CoreSpeechRecognizer();
  private cloudWhisper: CloudWhisperRecognizer;
  private activeRecognizer?: VoiceRecognizer;

  constructor(settings: ImeSettings) {
    this.cloudWhisper = new CloudWhisperRecognizer(settings);
  }

  async start(
    _context: common.Context,
    settings: ImeSettings,
    callbacks: VoiceCallbacks
  ): Promise<void> {
    if (!checkMicPermission()) {
      callbacks.onError('未授予麦克风权限，请点击右上角⚙前往设置授权');
      return;
    }

    if (this.activeRecognizer) {
      await this.activeRecognizer.cancel();
      this.activeRecognizer = undefined;
    }

    this.cloudWhisper.updateSettings(settings);
    const recognizer: VoiceRecognizer = settings.engine === 'cloud_api'
      ? this.cloudWhisper
      : this.coreSpeech;
    this.activeRecognizer = recognizer;
    await recognizer.start(callbacks);
  }

  async stop(): Promise<void> {
    if (this.activeRecognizer) {
      await this.activeRecognizer.stop();
    }
  }

  async cancel(): Promise<void> {
    if (this.activeRecognizer) {
      await this.activeRecognizer.cancel();
      this.activeRecognizer = undefined;
    }
  }

  async destroy(): Promise<void> {
    this.activeRecognizer = undefined;
    await this.coreSpeech.destroy();
    await this.cloudWhisper.destroy();
  }
}
