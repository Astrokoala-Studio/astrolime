import { fileIo } from '@kit.CoreFileKit';
import { common, contextConstant } from '@kit.AbilityKit';
import { BusinessError, commonEventManager } from '@kit.BasicServicesKit';
import hilog from '@ohos.hilog';

export type SpeechEngineType = 'core_speech' | 'cloud_api';
export type PanelThemeType = 'immersive' | 'frosted' | 'minimal';

export const SETTINGS_CHANGED_EVENT = 'com.astrolime.harmony.SETTINGS_CHANGED';
export const SETTINGS_REQUEST_EVENT = 'com.astrolime.harmony.SETTINGS_REQUEST';

const SYNC_DOMAIN = 0x0000;
const SYNC_TAG = 'AstrolimeSync';

export interface ImeSettings {
  engine: SpeechEngineType;
  panelTheme: PanelThemeType;
  cloudEndpoint: string;
  cloudApiKey: string;
  cloudModel: string;
  cloudLanguage: string;
  cloudPrompt: string;
  followCursor: boolean;
  autoEnter: boolean;
  lastPanelX: number;
  lastPanelY: number;
  quickSwitchImeName: string;
  quickSwitchImeId: string;
  quickSwitchImeLabel: string;
}

const SETTINGS_FILE = 'astro_ime_settings.json';
const SETTINGS_TMP_FILE = 'astro_ime_settings.json.tmp';

export function createDefaultSettings(): ImeSettings {
  return {
    engine: 'core_speech',
    panelTheme: 'immersive',
    cloudEndpoint: 'https://api.openai.com/v1/audio/transcriptions',
    cloudApiKey: '',
    cloudModel: 'whisper-1',
    cloudLanguage: '',
    cloudPrompt: '',
    followCursor: true,
    autoEnter: false,
    lastPanelX: -1,
    lastPanelY: -1,
    quickSwitchImeName: '',
    quickSwitchImeId: '',
    quickSwitchImeLabel: ''
  };
}

function getSettingsPath(context: common.Context, fileName: string): string {
  const appCtx = context.getApplicationContext();
  const prevArea = appCtx.area;
  try {
    appCtx.area = contextConstant.AreaMode.EL2;
    return `${appCtx.filesDir}/${fileName}`;
  } finally {
    try {
      appCtx.area = prevArea;
    } catch (_) {}
  }
}

function getCandidateSettingsPaths(context: common.Context, fileName: string): string[] {
  const paths: string[] = [];
  const addUnique = (p: string) => {
    if (p.length > 0 && !paths.includes(p)) {
      paths.push(p);
    }
  };

  try {
    addUnique(getSettingsPath(context, fileName));
  } catch (_) {}

  try {
    const prevCtxArea = context.area;
    try {
      context.area = contextConstant.AreaMode.EL2;
      addUnique(`${context.filesDir}/${fileName}`);
    } finally {
      try {
        context.area = prevCtxArea;
      } catch (_) {}
    }
  } catch (_) {}

  addUnique(`/data/storage/el2/base/files/${fileName}`);
  return paths;
}

export function getSettingsMtime(context: common.Context): number {
  const candidates = getCandidateSettingsPaths(context, SETTINGS_FILE);
  for (let i = 0; i < candidates.length; i++) {
    try {
      if (fileIo.accessSync(candidates[i])) {
        return fileIo.statSync(candidates[i]).mtime;
      }
    } catch (_) {}
  }
  return 0;
}

export function parseSettingsJson(raw: string): ImeSettings {
  const defaults = createDefaultSettings();
  if (!raw || raw.trim().length === 0) {
    return defaults;
  }
  try {
    const parsed = JSON.parse(raw) as Partial<ImeSettings>;
    const theme: PanelThemeType = parsed.panelTheme === 'frosted' || parsed.panelTheme === 'minimal'
      ? parsed.panelTheme
      : 'immersive';
    return {
      engine: parsed.engine === 'cloud_api' ? 'cloud_api' : 'core_speech',
      panelTheme: theme,
      cloudEndpoint: typeof parsed.cloudEndpoint === 'string' && parsed.cloudEndpoint.trim().length > 0
        ? parsed.cloudEndpoint
        : defaults.cloudEndpoint,
      cloudApiKey: typeof parsed.cloudApiKey === 'string' ? parsed.cloudApiKey : defaults.cloudApiKey,
      cloudModel: typeof parsed.cloudModel === 'string' && parsed.cloudModel.trim().length > 0
        ? parsed.cloudModel
        : defaults.cloudModel,
      cloudLanguage: typeof parsed.cloudLanguage === 'string' ? parsed.cloudLanguage : defaults.cloudLanguage,
      cloudPrompt: typeof parsed.cloudPrompt === 'string' ? parsed.cloudPrompt : defaults.cloudPrompt,
      followCursor: typeof parsed.followCursor === 'boolean' ? parsed.followCursor : defaults.followCursor,
      autoEnter: typeof parsed.autoEnter === 'boolean' ? parsed.autoEnter : defaults.autoEnter,
      lastPanelX: typeof parsed.lastPanelX === 'number' ? parsed.lastPanelX : defaults.lastPanelX,
      lastPanelY: typeof parsed.lastPanelY === 'number' ? parsed.lastPanelY : defaults.lastPanelY,
      quickSwitchImeName: typeof parsed.quickSwitchImeName === 'string'
        ? parsed.quickSwitchImeName
        : defaults.quickSwitchImeName,
      quickSwitchImeId: typeof parsed.quickSwitchImeId === 'string'
        ? parsed.quickSwitchImeId
        : defaults.quickSwitchImeId,
      quickSwitchImeLabel: typeof parsed.quickSwitchImeLabel === 'string'
        ? parsed.quickSwitchImeLabel
        : defaults.quickSwitchImeLabel
    };
  } catch (err) {
    const e = err as BusinessError;
    hilog.error(SYNC_DOMAIN, SYNC_TAG, 'parseSettingsJson err=%{public}s', e.message ?? String(err));
    return defaults;
  }
}

export function loadSettingsRaw(context: common.Context): string {
  const candidates = getCandidateSettingsPaths(context, SETTINGS_FILE);
  for (let i = 0; i < candidates.length; i++) {
    const filePath = candidates[i];
    try {
      if (!fileIo.accessSync(filePath)) {
        continue;
      }
      const raw = fileIo.readTextSync(filePath);
      if (raw && raw.trim().length > 0) {
        hilog.info(SYNC_DOMAIN, SYNC_TAG, 'loadSettingsRaw hit path=%{public}s len=%{public}d', filePath, raw.length);
        return raw;
      }
    } catch (err) {
      const e = err as BusinessError;
      hilog.error(
        SYNC_DOMAIN,
        SYNC_TAG,
        'loadSettingsRaw err path=%{public}s msg=%{public}s',
        filePath,
        e.message ?? String(err)
      );
    }
  }
  return '';
}

export function loadSettings(context: common.Context): ImeSettings {
  const raw = loadSettingsRaw(context);
  return parseSettingsJson(raw);
}

export function publishSettingsChanged(settings: ImeSettings): void {
  try {
    const payload = JSON.stringify(settings);
    commonEventManager.publish(
      SETTINGS_CHANGED_EVENT,
      {
        bundleName: 'com.astrolime.harmony',
        data: payload
      },
      (err: BusinessError) => {
        if (err) {
          hilog.error(
            SYNC_DOMAIN,
            SYNC_TAG,
            'publishSettingsChanged err=%{public}d %{public}s',
            err.code ?? -1,
            err.message ?? ''
          );
        } else {
          hilog.info(SYNC_DOMAIN, SYNC_TAG, 'publishSettingsChanged ok theme=%{public}s', settings.panelTheme);
        }
      }
    );
  } catch (err) {
    const e = err as BusinessError;
    hilog.error(SYNC_DOMAIN, SYNC_TAG, 'publishSettingsChanged throw=%{public}s', e.message ?? String(err));
  }
}

export function publishSettingsRequest(): void {
  try {
    commonEventManager.publish(
      SETTINGS_REQUEST_EVENT,
      {
        bundleName: 'com.astrolime.harmony'
      },
      (err: BusinessError) => {
        if (err) {
          hilog.error(
            SYNC_DOMAIN,
            SYNC_TAG,
            'publishSettingsRequest err=%{public}d %{public}s',
            err.code ?? -1,
            err.message ?? ''
          );
        } else {
          hilog.info(SYNC_DOMAIN, SYNC_TAG, 'publishSettingsRequest ok');
        }
      }
    );
  } catch (err) {
    const e = err as BusinessError;
    hilog.error(SYNC_DOMAIN, SYNC_TAG, 'publishSettingsRequest throw=%{public}s', e.message ?? String(err));
  }
}

export function saveSettingsLocal(context: common.Context, settings: ImeSettings): void {
  const tmpPath = getSettingsPath(context, SETTINGS_TMP_FILE);
  const finalPath = getSettingsPath(context, SETTINGS_FILE);
  const payload = JSON.stringify(settings);
  let file: fileIo.File | undefined = undefined;
  try {
    file = fileIo.openSync(tmpPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY);
    fileIo.writeSync(file.fd, payload);
  } finally {
    if (file !== undefined) {
      try {
        fileIo.closeSync(file);
      } catch (_) {}
    }
  }
  fileIo.renameSync(tmpPath, finalPath);
  hilog.info(SYNC_DOMAIN, SYNC_TAG, 'saveSettingsLocal path=%{public}s theme=%{public}s', finalPath, settings.panelTheme);
}

export function saveSettings(context: common.Context, settings: ImeSettings): void {
  saveSettingsLocal(context, settings);
  publishSettingsChanged(settings);
}
