import { InputMethodExtensionAbility } from '@kit.IMEKit';
import Want from '@ohos.app.ability.Want';
import { ImeController } from './ImeController';

export default class AstroImeExtAbility extends InputMethodExtensionAbility {
  onCreate(_want: Want): void {
    ImeController.getInstance().init(this.context);
  }

  onDestroy(): void {
    ImeController.getInstance().destroy();
  }
}
