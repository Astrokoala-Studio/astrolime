import UIAbility from '@ohos.app.ability.UIAbility';
import Want from '@ohos.app.ability.Want';
import AbilityConstant from '@ohos.app.ability.AbilityConstant';
import ConfigurationConstant from '@ohos.app.ability.ConfigurationConstant';
import window from '@ohos.window';

export default class EntryAbility extends UIAbility {
  onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } catch (_) {}
    AppStorage.setOrCreate('abilityReady', true);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        return;
      }
      windowStage.getMainWindow((winErr, win) => {
        if (winErr.code || !win) {
          return;
        }
        try {
          win.setWindowDecorVisible(false);
          win.setWindowDecorHeight(44);
          win.setWindowTitleButtonVisible(true, true, true);
          win.setWindowBackgroundColor('#090C12');
        } catch (_) {}
      });
    });
  }
}
