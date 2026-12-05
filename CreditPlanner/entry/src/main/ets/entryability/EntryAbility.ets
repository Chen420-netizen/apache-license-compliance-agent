import { UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.getMainWindow().then((win: window.Window) => {
      const props = win.getWindowProperties();
      AppStorage.setOrCreate('winWidth', props.windowRect.width);
      AppStorage.setOrCreate('winHeight', props.windowRect.height);
      win.on('windowSizeChange', (size) => {
        AppStorage.setOrCreate('winWidth', size.width);
        AppStorage.setOrCreate('winHeight', size.height);
      });
    });

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        console.error('CreditPlanner: failed to load page.');
        return;
      }
      console.info('CreditPlanner: page loaded.');
    });
  }
}
