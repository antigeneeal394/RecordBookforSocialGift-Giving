import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { PrivacySettings } from '../model/SettingsModel';
import {
  APP_STORAGE_APP_LOCKED,
  APP_STORAGE_WIDGET_ROUTE,
  AppStateService
} from '../service/AppStateService';
import { PrivacyService } from '../service/PrivacyService';
import { Logger } from '../utils/Logger';

export default class EntryAbility extends UIAbility {
  private pendingWidgetRoute: string = '';

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    Logger.info('EntryAbility', `onCreate launchReason=${launchParam.launchReason}`);
    this.extractWidgetRoute(want);
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.warn('EntryAbility', `setColorMode ignored: code=${err.code}`);
    }
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    Logger.info('EntryAbility', `onNewWant launchReason=${launchParam.launchReason}`);
    this.extractWidgetRoute(want);
    if (this.pendingWidgetRoute.length > 0) {
      AppStorage.setOrCreate(APP_STORAGE_WIDGET_ROUTE, this.pendingWidgetRoute);
      this.pendingWidgetRoute = '';
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    Logger.info('EntryAbility', 'onWindowStageCreate');
    AppStateService.getInstance().init(this.context).then(() => {
      if (this.pendingWidgetRoute.length > 0) {
        AppStorage.setOrCreate(APP_STORAGE_WIDGET_ROUTE, this.pendingWidgetRoute);
        this.pendingWidgetRoute = '';
      }
      this.loadMainPage(windowStage);
    }).catch((err: Error) => {
      Logger.error('EntryAbility', `AppStateService init error: ${err.message}`);
      this.loadMainPage(windowStage);
    });
  }

  onForeground(): void {
    Logger.info('EntryAbility', 'onForeground');
  }

  onBackground(): void {
    Logger.info('EntryAbility', 'onBackground');
    const settings: PrivacySettings = PrivacyService.getInstance().getSettings();
    if (settings.privacyConsentAccepted && settings.appLockEnabled && settings.pinHash.length > 0) {
      const suppressRelock: boolean = AppStorage.get<boolean>('suppress_next_relock') ?? false;
      if (suppressRelock) {
        AppStorage.setOrCreate('suppress_next_relock', false);
      } else {
        AppStorage.setOrCreate(APP_STORAGE_APP_LOCKED, true);
      }
    }
  }

  onWindowStageDestroy(): void {
    Logger.info('EntryAbility', 'onWindowStageDestroy');
  }

  onDestroy(): void {
    Logger.info('EntryAbility', 'onDestroy');
  }

  private extractWidgetRoute(want: Want): void {
    if (want.parameters !== undefined) {
      const params: Record<string, Object> = want.parameters as Record<string, Object>;
      const directTarget: Object | undefined = params['targetPage'];
      if (typeof directTarget === 'string' && directTarget.length > 0) {
        this.pendingWidgetRoute = directTarget;
        return;
      }
      const nestedRaw: Object | undefined = params['params'];
      if (typeof nestedRaw === 'string' && nestedRaw.length > 0) {
        try {
          const parsed: Object | null = JSON.parse(nestedRaw) as Object | null;
          if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
            const nestedObj: Record<string, Object | null> = parsed as Record<string, Object | null>;
            const nestedTarget: Object | null | undefined = nestedObj['targetPage'];
            if (typeof nestedTarget === 'string' && nestedTarget.length > 0) {
              this.pendingWidgetRoute = nestedTarget;
            }
          }
        } catch (_parseErr) {
          Logger.warn('EntryAbility', 'Failed to parse widget router params JSON');
        }
      }
    }
  }

  private loadMainPage(windowStage: window.WindowStage): void {
    try {
      windowStage.loadContent('pages/Index', (err: BusinessError) => {
        if (err.code) {
          Logger.error('EntryAbility', `loadContent failed: code=${err.code}, msg=${err.message}`);
          return;
        }
        try {
          const mainWindow: window.Window = windowStage.getMainWindowSync();
          const barProps: window.SystemBarProperties = {
            statusBarColor: '#F8F4EC',
            statusBarContentColor: '#231A17',
            navigationBarColor: '#FFFFFF',
            navigationBarContentColor: '#231A17'
          };
          mainWindow.setWindowSystemBarProperties(barProps).catch((barReject: BusinessError) => {
            Logger.warn('EntryAbility', `setWindowSystemBarProperties rejected: code=${barReject.code}`);
          });
          mainWindow.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
        } catch (barErr) {
          const bErr: BusinessError = barErr as BusinessError;
          Logger.warn('EntryAbility', `window config ignored: code=${bErr.code}`);
        }
        Logger.info('EntryAbility', 'Loaded pages/Index successfully');
      });
    } catch (loadErr) {
      const lErr: BusinessError = loadErr as BusinessError;
      Logger.error('EntryAbility', `loadContent threw: code=${lErr.code}, msg=${lErr.message}`);
    }
  }
}
