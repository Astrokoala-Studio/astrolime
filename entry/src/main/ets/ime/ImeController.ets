import {
  inputMethod,
  InputMethodExtensionContext,
  inputMethodEngine
} from '@kit.IMEKit';
import { ASTROLIME_BUNDLE } from '../common/ImeListHelper';
import { display, window } from '@kit.ArkUI';
import { BusinessError, commonEventManager } from '@kit.BasicServicesKit';
import hilog from '@ohos.hilog';
import {
  createDefaultSettings,
  ImeSettings,
  loadSettings,
  parseSettingsJson,
  publishSettingsRequest,
  saveSettingsLocal,
  SETTINGS_CHANGED_EVENT
} from '../common/SettingsStore';
import { checkMicPermission, SpeechManager } from '../speech/SpeechManager';

const DOMAIN = 0x0000;
const TAG = 'AstroImeCtrl';

export const PANEL_SHADOW_INSET_VP = 16;
export const PANEL_WIDTH_VP = 520 + PANEL_SHADOW_INSET_VP * 2;
export const PANEL_HEIGHT_VP = 130 + PANEL_SHADOW_INSET_VP * 2;

export const KEY_IME_RECORDING = 'imeRecording';
export const KEY_IME_PROCESSING = 'imeProcessing';
export const KEY_IME_CANCEL_HOVER = 'imeCancelHover';
export const KEY_IME_PREVIEW = 'imePreviewText';
export const KEY_IME_STATUS = 'imeStatusText';
export const KEY_IME_ERROR = 'imeErrorText';
export const KEY_IME_LEVEL = 'imeAudioLevel';
export const KEY_IME_SECURITY_BASIC = 'imeSecurityBasic';
export const KEY_IME_MIC_GRANTED = 'imeMicGranted';
export const KEY_IME_ENGINE_TYPE = 'imeEngineType';
export const KEY_IME_ENTER_LABEL = 'imeEnterLabel';
export const KEY_IME_DELETE_HINT = 'imeDeleteHint';
export const KEY_IME_DELETE_ACTIVE = 'imeDeleteActive';
export const KEY_IME_DELETE_RESTORING = 'imeDeleteRestoring';
export const KEY_IME_THEME = 'imePanelTheme';

const IDLE_STATUS_TEXT = '按住麦克风说话';

export class ImeController {
  private static instance?: ImeController;

  static getInstance(): ImeController {
    if (!ImeController.instance) {
      ImeController.instance = new ImeController();
    }
    return ImeController.instance;
  }

  private context?: InputMethodExtensionContext;
  private imeAbility?: inputMethodEngine.InputMethodAbility;
  private kbDelegate?: inputMethodEngine.KeyboardDelegate;
  private panel?: inputMethodEngine.Panel;
  private kbController?: inputMethodEngine.KeyboardController;
  private inputClient?: inputMethodEngine.InputClient;
  private speechManager?: SpeechManager;
  private settings: ImeSettings = createDefaultSettings();

  private density: number = 1.5;
  private screenWidthPx: number = 1920;
  private screenHeightPx: number = 1200;
  private panelWidthPx: number = 774;
  private panelHeightPx: number = 186;
  private currentPanelX: number = -1;
  private currentPanelY: number = -1;
  private dragStartX: number = 0;
  private dragStartY: number = 0;
  private userDraggedInSession: boolean = false;
  private anchoredForSession: boolean = false;
  private anchorCursorX: number = 0;
  private anchorCursorY: number = 0;
  private enterKeyType: number = inputMethodEngine.ENTER_KEY_TYPE_UNSPECIFIED;
  private recordingActive: boolean = false;
  private cancelHover: boolean = false;
  private initialized: boolean = false;
  private transientStatusTimer: number = -1;
  private hasReceivedLiveSettings: boolean = false;
  private settingsSubscriber?: commonEventManager.CommonEventSubscriber;

  // Smart swipe-delete state (Huawei-style left-delete / right-restore)
  private smartDeleteRemaining: string[] = [];
  private smartDeleteRemoved: string[] = [];
  private smartDeleteCount: number = 0;
  private smartDeleteBlindMode: boolean = false;

  private constructor() {
    this.initAppStorage();
  }

  private initAppStorage(): void {
    AppStorage.setOrCreate<boolean>(KEY_IME_RECORDING, false);
    AppStorage.setOrCreate<boolean>(KEY_IME_PROCESSING, false);
    AppStorage.setOrCreate<boolean>(KEY_IME_CANCEL_HOVER, false);
    AppStorage.setOrCreate<string>(KEY_IME_PREVIEW, '');
    AppStorage.setOrCreate<string>(KEY_IME_STATUS, IDLE_STATUS_TEXT);
    AppStorage.setOrCreate<string>(KEY_IME_ERROR, '');
    AppStorage.setOrCreate<number>(KEY_IME_LEVEL, 0);
    AppStorage.setOrCreate<boolean>(KEY_IME_SECURITY_BASIC, false);
    AppStorage.setOrCreate<boolean>(KEY_IME_MIC_GRANTED, false);
    AppStorage.setOrCreate<string>(KEY_IME_ENGINE_TYPE, 'core_speech');
    AppStorage.setOrCreate<string>(KEY_IME_ENTER_LABEL, '换行');
    AppStorage.setOrCreate<string>(KEY_IME_DELETE_HINT, '');
    AppStorage.setOrCreate<boolean>(KEY_IME_DELETE_ACTIVE, false);
    AppStorage.setOrCreate<boolean>(KEY_IME_DELETE_RESTORING, false);
    AppStorage.setOrCreate<string>(KEY_IME_THEME, 'immersive');
  }

  init(context: InputMethodExtensionContext): void {
    if (this.initialized) {
      return;
    }
    this.initialized = true;
    this.context = context;
    const initial = loadSettings(context);
    this.applySettings(initial, 'init');
    this.speechManager = new SpeechManager(this.settings);

    this.refreshDisplayMetrics();
    this.refreshPermissionAndSecurityState();
    this.subscribeSettingsEvent();
    publishSettingsRequest();

    const imeAbility = inputMethodEngine.getInputMethodAbility();
    const kbDelegate = inputMethodEngine.getKeyboardDelegate();
    this.imeAbility = imeAbility;
    this.kbDelegate = kbDelegate;

    imeAbility.on('inputStart', (kbController, inputClient) => {
      this.onInputStart(kbController, inputClient);
    });
    imeAbility.on('inputStop', () => {
      this.onInputStop();
    });
    imeAbility.on('keyboardShow', () => {
      this.refreshEnvironmentState();
    });
    imeAbility.on('keyboardHide', () => {
      this.cancelVoice().catch(() => {});
    });
    imeAbility.on('securityModeChange', (mode: inputMethodEngine.SecurityMode) => {
      AppStorage.setOrCreate<boolean>(
        KEY_IME_SECURITY_BASIC,
        mode === inputMethodEngine.SecurityMode.BASIC
      );
    });

    kbDelegate.on('editorAttributeChanged', (attr: inputMethodEngine.EditorAttribute) => {
      this.applyEditorAttribute(attr);
    });
    kbDelegate.on('cursorContextChange', (x: number, y: number, height: number) => {
      this.onCursorContextChange(x, y, height);
    });

    this.createFloatingPanel(context).catch((err: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'createFloatingPanel failed: %{public}d %{public}s', err.code ?? -1, err.message ?? '');
    });
  }

  destroy(): void {
    this.initialized = false;
    this.unsubscribeSettingsEvent();
    this.clearTransientStatusTimer();
    this.cancelVoice().catch(() => {});
    this.speechManager?.destroy().catch(() => {});
    this.speechManager = undefined;

    if (this.panel && this.imeAbility) {
      const p = this.panel;
      this.panel = undefined;
      this.imeAbility.destroyPanel(p).catch(() => {});
    }
    this.kbController = undefined;
    this.inputClient = undefined;
    this.context = undefined;
  }

  private refreshDisplayMetrics(): void {
    try {
      const d = display.getDefaultDisplaySync();
      this.density = d.densityPixels > 0 ? d.densityPixels : 1.5;
      this.screenWidthPx = d.width > 0 ? d.width : 1920;
      this.screenHeightPx = d.height > 0 ? d.height : 1200;
    } catch (_) {
      this.density = 1.5;
      this.screenWidthPx = 1920;
      this.screenHeightPx = 1200;
    }
    this.panelWidthPx = Math.min(Math.round(PANEL_WIDTH_VP * this.density), this.screenWidthPx - 16);
    this.panelHeightPx = Math.min(Math.round(PANEL_HEIGHT_VP * this.density), Math.round(this.screenHeightPx * 0.5));
  }

  private applySettings(next: ImeSettings, source: string): void {
    this.settings = next;
    AppStorage.setOrCreate<string>(KEY_IME_ENGINE_TYPE, next.engine);
    AppStorage.setOrCreate<string>(KEY_IME_THEME, next.panelTheme);
    hilog.info(
      DOMAIN,
      'AstrolimeSync',
      'applySettings source=%{public}s theme=%{public}s engine=%{public}s',
      source,
      next.panelTheme,
      next.engine
    );
  }

  private subscribeSettingsEvent(): void {
    this.unsubscribeSettingsEvent();
    try {
      const subscribeInfo: commonEventManager.CommonEventSubscribeInfo = {
        events: [SETTINGS_CHANGED_EVENT]
      };
      commonEventManager.createSubscriber(subscribeInfo, (err: BusinessError, subscriber: commonEventManager.CommonEventSubscriber) => {
        if (err || !subscriber) {
          hilog.error(
            DOMAIN,
            'AstrolimeSync',
            'createSubscriber err=%{public}d %{public}s',
            err?.code ?? -1,
            err?.message ?? ''
          );
          return;
        }
        this.settingsSubscriber = subscriber;
        commonEventManager.subscribe(subscriber, (subErr: BusinessError, data: commonEventManager.CommonEventData) => {
          if (subErr) {
            hilog.error(
              DOMAIN,
              'AstrolimeSync',
              'subscribe callback err=%{public}d %{public}s',
              subErr.code ?? -1,
              subErr.message ?? ''
            );
            return;
          }
          const payload = data?.data;
          if (typeof payload === 'string' && payload.trim().length > 0) {
            const next = parseSettingsJson(payload);
            this.hasReceivedLiveSettings = true;
            this.applySettings(next, 'commonEvent');
            if (this.context) {
              try {
                saveSettingsLocal(this.context, next);
              } catch (_) {}
            }
          }
        });
      });
    } catch (err) {
      const e = err as BusinessError;
      hilog.error(DOMAIN, 'AstrolimeSync', 'subscribeSettingsEvent throw=%{public}s', e.message ?? String(err));
    }
  }

  private unsubscribeSettingsEvent(): void {
    if (this.settingsSubscriber) {
      const sub = this.settingsSubscriber;
      this.settingsSubscriber = undefined;
      try {
        commonEventManager.unsubscribe(sub, () => {});
      } catch (_) {}
    }
  }

  private refreshEnvironmentState(): void {
    if (!this.hasReceivedLiveSettings && this.context) {
      this.applySettings(loadSettings(this.context), 'file');
      publishSettingsRequest();
    }
    this.refreshPermissionAndSecurityState();
  }

  private refreshPermissionAndSecurityState(): void {
    AppStorage.setOrCreate<boolean>(KEY_IME_MIC_GRANTED, checkMicPermission());

    if (this.imeAbility) {
      try {
        const mode = this.imeAbility.getSecurityMode();
        AppStorage.setOrCreate<boolean>(
          KEY_IME_SECURITY_BASIC,
          mode === inputMethodEngine.SecurityMode.BASIC
        );
      } catch (_) {}
    }
  }

  private async createFloatingPanel(context: InputMethodExtensionContext): Promise<void> {
    if (!this.imeAbility) {
      return;
    }
    const panelInfo: inputMethodEngine.PanelInfo = {
      type: inputMethodEngine.PanelType.SOFT_KEYBOARD,
      flag: inputMethodEngine.PanelFlag.FLG_FLOATING
    };
    const panel = await this.imeAbility.createPanel(context, panelInfo);
    this.panel = panel;
    await panel.resize(this.panelWidthPx, this.panelHeightPx);
    await panel.setUiContent('pages/KeyboardPanel');
    try {
      const win = window.findWindow('softKeyboard1');
      const props = win.getWindowProperties();
      hilog.warn(0x1234, 'AstrolimeGlass', 'softKeyboard1 isTransparent=%{public}s', String(props.isTransparent));
      win.setWindowBackgroundColor('#00000000');
    } catch (err) {
      const e = err as BusinessError;
      hilog.warn(0x1234, 'AstrolimeGlass', 'findWindow/setTransparent err=%{public}d %{public}s', e.code ?? -1, e.message ?? '');
    }
    this.moveToFallbackPosition();
  }

  private onInputStart(
    kbController: inputMethodEngine.KeyboardController,
    inputClient: inputMethodEngine.InputClient
  ): void {
    this.kbController = kbController;
    this.inputClient = inputClient;
    this.userDraggedInSession = false;
    this.anchoredForSession = false;
    this.anchorCursorX = 0;
    this.anchorCursorY = 0;
    this.resetSmartDeleteState();
    AppStorage.setOrCreate<string>(KEY_IME_ERROR, '');
    AppStorage.setOrCreate<string>(KEY_IME_PREVIEW, '');
    AppStorage.setOrCreate<string>(KEY_IME_STATUS, IDLE_STATUS_TEXT);

    this.refreshDisplayMetrics();
    this.refreshEnvironmentState();

    inputClient.getEditorAttribute().then((attr) => {
      this.applyEditorAttribute(attr);
    }).catch(() => {});

    this.moveToFallbackPosition();
    this.panel?.show().catch(() => {});
  }

  private onInputStop(): void {
    this.cancelVoice().catch(() => {});
    this.resetSmartDeleteState();
    this.anchoredForSession = false;
    this.kbController = undefined;
    this.inputClient = undefined;
  }

  private applyEditorAttribute(attr: inputMethodEngine.EditorAttribute): void {
    this.enterKeyType = attr.enterKeyType;
    AppStorage.setOrCreate<string>(KEY_IME_ENTER_LABEL, this.mapEnterLabel(attr.enterKeyType));
  }

  private mapEnterLabel(enterType: number): string {
    switch (enterType) {
      case inputMethodEngine.ENTER_KEY_TYPE_SEND:
        return '发送';
      case inputMethodEngine.ENTER_KEY_TYPE_SEARCH:
        return '搜索';
      case inputMethodEngine.ENTER_KEY_TYPE_GO:
        return '前往';
      case inputMethodEngine.ENTER_KEY_TYPE_DONE:
        return '完成';
      case inputMethodEngine.ENTER_KEY_TYPE_NEXT:
        return '下一项';
      default:
        return '换行';
    }
  }

  private onCursorContextChange(x: number, y: number, height: number): void {
    if (
      !this.panel ||
      !this.settings.followCursor ||
      this.userDraggedInSession ||
      this.recordingActive ||
      this.smartDeleteCount > 0
    ) {
      return;
    }
    if (x <= 0 && y <= 0) {
      return;
    }

    if (this.anchoredForSession) {
      const movedY = Math.abs(y - this.anchorCursorY) > Math.round(60 * this.density);
      const movedX = Math.abs(x - this.anchorCursorX) > Math.round(240 * this.density);
      if (!movedY && !movedX) {
        return;
      }
    }

    const margin = Math.round(12 * this.density);
    const insetPx = Math.round(PANEL_SHADOW_INSET_VP * this.density);
    const gapBelow = Math.round(32 * this.density);
    const gapAbove = Math.round(36 * this.density);

    // Anchor visible glass pill's top-left at the cursor's bottom-left, clearing the field box below
    let targetX = Math.round(x - insetPx);
    let targetY = Math.round(y + Math.max(height, Math.round(20 * this.density)) + gapBelow - insetPx);

    if (targetY + this.panelHeightPx - insetPx + margin > this.screenHeightPx) {
      targetY = Math.round(y - (this.panelHeightPx - insetPx) - gapAbove);
    }

    targetX = Math.max(margin - insetPx, Math.min(targetX, this.screenWidthPx - this.panelWidthPx + insetPx - margin));
    targetY = Math.max(margin - insetPx, Math.min(targetY, this.screenHeightPx - this.panelHeightPx + insetPx - margin));

    this.anchorCursorX = x;
    this.anchorCursorY = y;
    this.anchoredForSession = true;
    this.movePanelClamped(targetX, targetY);
  }

  private moveToFallbackPosition(): void {
    if (!this.panel) {
      return;
    }
    const margin = Math.round(16 * this.density);
    let x = this.settings.lastPanelX;
    let y = this.settings.lastPanelY;

    if (x < 0 || y < 0) {
      x = Math.round((this.screenWidthPx - this.panelWidthPx) / 2);
      y = Math.round(this.screenHeightPx - this.panelHeightPx - Math.round(48 * this.density));
    }

    x = Math.max(margin, Math.min(x, this.screenWidthPx - this.panelWidthPx - margin));
    y = Math.max(margin, Math.min(y, this.screenHeightPx - this.panelHeightPx - margin));
    this.movePanelClamped(x, y);
  }

  private movePanelClamped(x: number, y: number): void {
    if (!this.panel) {
      return;
    }
    this.currentPanelX = x;
    this.currentPanelY = y;
    this.panel.moveTo(x, y).catch(() => {});
  }

  beginPanelDrag(): void {
    this.userDraggedInSession = true;
    this.dragStartX = this.currentPanelX >= 0
      ? this.currentPanelX
      : Math.round((this.screenWidthPx - this.panelWidthPx) / 2);
    this.dragStartY = this.currentPanelY >= 0
      ? this.currentPanelY
      : Math.round(this.screenHeightPx - this.panelHeightPx - 64);
  }

  updatePanelDragPx(dxPx: number, dyPx: number): void {
    const margin = Math.round(8 * this.density);
    const nextX = Math.round(this.dragStartX + dxPx);
    const nextY = Math.round(this.dragStartY + dyPx);
    const clampedX = Math.max(margin, Math.min(nextX, this.screenWidthPx - this.panelWidthPx - margin));
    const clampedY = Math.max(margin, Math.min(nextY, this.screenHeightPx - this.panelHeightPx - margin));
    this.movePanelClamped(clampedX, clampedY);
  }

  commitPanelDrag(): void {
    if (!this.context || this.currentPanelX < 0 || this.currentPanelY < 0) {
      return;
    }
    this.settings.lastPanelX = this.currentPanelX;
    this.settings.lastPanelY = this.currentPanelY;
    try {
      saveSettingsLocal(this.context, this.settings);
    } catch (_) {}
  }

  // --- Huawei-style Smart Delete (Tap = 1 char, Swipe Left = delete N, Swipe Right = restore) ---

  beginSmartDelete(): void {
    this.smartDeleteRemaining = [];
    this.smartDeleteRemoved = [];
    this.smartDeleteCount = 0;
    this.smartDeleteBlindMode = false;

    if (!this.inputClient) {
      this.smartDeleteBlindMode = true;
      return;
    }

    let beforeText = '';
    try {
      beforeText = this.inputClient.getForwardSync(120) ?? '';
    } catch (_) {
      beforeText = '';
    }

    const chars = Array.from(beforeText);
    if (chars.length === 0) {
      this.smartDeleteBlindMode = true;
    } else {
      this.smartDeleteRemaining = chars;
      this.smartDeleteBlindMode = false;
    }
  }

  updateSmartDelete(dragLeftVp: number): void {
    if (!this.inputClient) {
      return;
    }
    const maxCap = this.smartDeleteBlindMode
      ? 40
      : (this.smartDeleteRemaining.length + this.smartDeleteRemoved.length);
    const rawTarget = dragLeftVp <= 0 ? 0 : Math.floor(dragLeftVp / 15) + 1;
    const target = Math.min(rawTarget, maxCap);

    if (target > this.smartDeleteCount) {
      const delta = target - this.smartDeleteCount;
      if (!this.smartDeleteBlindMode) {
        const startIdx = Math.max(0, this.smartDeleteRemaining.length - delta);
        const removedSlice = this.smartDeleteRemaining.splice(startIdx, delta);
        const removedStr = removedSlice.join('');
        // Prepend so smartDeleteRemoved remains in original left-to-right order
        this.smartDeleteRemoved = removedSlice.concat(this.smartDeleteRemoved);
        this.deleteCharsSyncOrAsync(removedStr.length);
      } else {
        this.deleteCharsSyncOrAsync(delta);
      }
      this.smartDeleteCount = target;
      AppStorage.setOrCreate<boolean>(KEY_IME_DELETE_ACTIVE, true);
      AppStorage.setOrCreate<boolean>(KEY_IME_DELETE_RESTORING, false);
      AppStorage.setOrCreate<string>(KEY_IME_DELETE_HINT, this.formatDeleteHint(target, false));
    } else if (target < this.smartDeleteCount) {
      if (!this.smartDeleteBlindMode) {
        const restoreCount = this.smartDeleteCount - target;
        const restoredSlice = this.smartDeleteRemoved.splice(0, restoreCount);
        const restoredStr = restoredSlice.join('');
        for (let i = 0; i < restoredSlice.length; i++) {
          this.smartDeleteRemaining.push(restoredSlice[i]);
        }
        this.insertTextSyncOrAsync(restoredStr);
        this.smartDeleteCount = target;
        AppStorage.setOrCreate<boolean>(KEY_IME_DELETE_ACTIVE, true);
        AppStorage.setOrCreate<boolean>(KEY_IME_DELETE_RESTORING, true);
        AppStorage.setOrCreate<string>(
          KEY_IME_DELETE_HINT,
          target === 0 ? '已全部恢复' : this.formatDeleteHint(target, true)
        );
      } else {
        this.smartDeleteCount = target;
      }
    }
  }

  endSmartDelete(wasDragged: boolean): void {
    if (!wasDragged) {
      this.deleteOneChar();
    }
    this.resetSmartDeleteState();
  }

  private resetSmartDeleteState(): void {
    this.smartDeleteRemaining = [];
    this.smartDeleteRemoved = [];
    this.smartDeleteCount = 0;
    this.smartDeleteBlindMode = false;
    AppStorage.setOrCreate<boolean>(KEY_IME_DELETE_ACTIVE, false);
    AppStorage.setOrCreate<boolean>(KEY_IME_DELETE_RESTORING, false);
    AppStorage.setOrCreate<string>(KEY_IME_DELETE_HINT, '');
  }

  private formatDeleteHint(count: number, restoring: boolean): string {
    if (this.smartDeleteBlindMode) {
      return `已删 ${count} 字`;
    }
    const tail = this.smartDeleteRemoved.slice(0, 8).join('').replace(/\n/g, '↵');
    const suffix = this.smartDeleteRemoved.length > 8 ? '…' : '';
    const action = restoring ? '右滑恢复中' : '右滑撤销';
    return `已删 ${count} 字「${tail}${suffix}」· ${action}`;
  }

  private deleteCharsSyncOrAsync(utf16Len: number): void {
    if (!this.inputClient || utf16Len <= 0) {
      return;
    }
    try {
      this.inputClient.deleteForwardSync(utf16Len);
    } catch (_) {
      this.inputClient.deleteForward(utf16Len).catch(() => {});
    }
  }

  private insertTextSyncOrAsync(text: string): void {
    if (!this.inputClient || text.length === 0) {
      return;
    }
    try {
      this.inputClient.insertTextSync(text);
    } catch (_) {
      this.inputClient.insertText(text).catch(() => {});
    }
  }

  // --- Voice Input ---

  async startVoice(): Promise<void> {
    if (!this.context || !this.speechManager || this.recordingActive) {
      return;
    }
    this.refreshEnvironmentState();

    if (AppStorage.get<boolean>(KEY_IME_SECURITY_BASIC)) {
      AppStorage.setOrCreate<string>(KEY_IME_ERROR, '基础模式受限：请在系统设置开启完整体验模式');
      return;
    }

    this.recordingActive = true;
    this.cancelHover = false;
    AppStorage.setOrCreate<boolean>(KEY_IME_RECORDING, true);
    AppStorage.setOrCreate<boolean>(KEY_IME_PROCESSING, false);
    AppStorage.setOrCreate<boolean>(KEY_IME_CANCEL_HOVER, false);
    AppStorage.setOrCreate<string>(KEY_IME_ERROR, '');
    AppStorage.setOrCreate<string>(KEY_IME_PREVIEW, '');
    AppStorage.setOrCreate<string>(KEY_IME_STATUS, '正在聆听 · 上滑取消');

    this.setKeepScreenOn(true);

    await this.speechManager.start(this.context, this.settings, {
      onStart: () => {
        if (this.recordingActive) {
          AppStorage.setOrCreate<string>(KEY_IME_STATUS, '正在聆听 · 上滑取消');
        }
      },
      onPartial: (text: string) => {
        if (this.recordingActive && !this.cancelHover) {
          AppStorage.setOrCreate<string>(KEY_IME_PREVIEW, text);
        }
      },
      onFinal: (text: string) => {
        this.recordingActive = false;
        this.setKeepScreenOn(false);
        AppStorage.setOrCreate<boolean>(KEY_IME_RECORDING, false);
        AppStorage.setOrCreate<boolean>(KEY_IME_PROCESSING, false);
        AppStorage.setOrCreate<number>(KEY_IME_LEVEL, 0);

        const clean = text.trim();
        if (clean.length > 0) {
          this.commitVoiceText(clean);
          AppStorage.setOrCreate<string>(KEY_IME_PREVIEW, '');
          AppStorage.setOrCreate<string>(KEY_IME_STATUS, IDLE_STATUS_TEXT);
        } else {
          AppStorage.setOrCreate<string>(KEY_IME_PREVIEW, '');
          this.showTransientStatus('未识别到语音');
        }
      },
      onError: (message: string) => {
        this.recordingActive = false;
        this.setKeepScreenOn(false);
        AppStorage.setOrCreate<boolean>(KEY_IME_RECORDING, false);
        AppStorage.setOrCreate<boolean>(KEY_IME_PROCESSING, false);
        AppStorage.setOrCreate<number>(KEY_IME_LEVEL, 0);
        AppStorage.setOrCreate<string>(KEY_IME_ERROR, message);
        AppStorage.setOrCreate<string>(KEY_IME_STATUS, IDLE_STATUS_TEXT);
      },
      onLevel: (level: number) => {
        if (this.recordingActive) {
          AppStorage.setOrCreate<number>(KEY_IME_LEVEL, level);
        }
      }
    });
  }

  setCancelHover(hover: boolean): void {
    if (!this.recordingActive || this.cancelHover === hover) {
      return;
    }
    this.cancelHover = hover;
    AppStorage.setOrCreate<boolean>(KEY_IME_CANCEL_HOVER, hover);
    AppStorage.setOrCreate<string>(KEY_IME_STATUS, hover ? '松开取消' : '正在聆听 · 上滑取消');
  }

  async finishVoice(): Promise<void> {
    if (!this.recordingActive) {
      return;
    }
    if (this.cancelHover) {
      await this.cancelVoice();
      return;
    }
    this.recordingActive = false;
    AppStorage.setOrCreate<boolean>(KEY_IME_RECORDING, false);
    AppStorage.setOrCreate<boolean>(KEY_IME_PROCESSING, true);
    AppStorage.setOrCreate<string>(KEY_IME_STATUS, '识别中…');
    await this.speechManager?.stop();
  }

  async cancelVoice(): Promise<void> {
    const wasActive = this.recordingActive || AppStorage.get<boolean>(KEY_IME_PROCESSING) === true;
    this.recordingActive = false;
    this.cancelHover = false;
    this.setKeepScreenOn(false);
    AppStorage.setOrCreate<boolean>(KEY_IME_RECORDING, false);
    AppStorage.setOrCreate<boolean>(KEY_IME_PROCESSING, false);
    AppStorage.setOrCreate<boolean>(KEY_IME_CANCEL_HOVER, false);
    AppStorage.setOrCreate<number>(KEY_IME_LEVEL, 0);
    AppStorage.setOrCreate<string>(KEY_IME_PREVIEW, '');
    if (wasActive) {
      this.showTransientStatus('已取消');
    }
    await this.speechManager?.cancel();
  }

  private commitVoiceText(text: string): void {
    if (!this.inputClient) {
      return;
    }
    this.inputClient.insertText(text).then((ok) => {
      if (ok && this.settings.autoEnter) {
        this.pressEnter();
      }
    }).catch(() => {});
  }

  // --- Quick Edit Actions ---

  deleteOneChar(): void {
    if (!this.inputClient) {
      return;
    }
    // In HarmonyOS InputClient, deleteForward(n) deletes text BEFORE the cursor (Backspace).
    this.inputClient.deleteForward(1).catch(() => {});
  }

  copySelection(): void {
    if (!this.inputClient) {
      return;
    }
    this.inputClient.sendExtendAction(inputMethodEngine.ExtendAction.COPY).then(() => {
      this.showTransientStatus('已复制');
    }).catch(() => {
      this.showTransientStatus('复制失败');
    });
  }

  pasteClipboard(): void {
    if (!this.inputClient) {
      return;
    }
    this.inputClient.sendExtendAction(inputMethodEngine.ExtendAction.PASTE).then(() => {
      this.showTransientStatus('已粘贴');
    }).catch(() => {
      this.showTransientStatus('粘贴失败');
    });
  }

  pressEnter(): void {
    if (!this.inputClient) {
      return;
    }
    const client = this.inputClient;
    if (
      this.enterKeyType === inputMethodEngine.ENTER_KEY_TYPE_UNSPECIFIED ||
      this.enterKeyType === inputMethodEngine.ENTER_KEY_TYPE_NEWLINE
    ) {
      client.insertText('\n').catch(() => {});
      return;
    }
    client.sendKeyFunction(this.enterKeyType).then((handled) => {
      if (!handled) {
        client.insertText('\n').catch(() => {});
      }
    }).catch(() => {
      client.insertText('\n').catch(() => {});
    });
  }

  hidePanel(): void {
    this.cancelVoice().catch(() => {});
    if (this.kbController) {
      this.kbController.hide().catch(() => {});
    } else {
      this.panel?.hide().catch(() => {});
    }
  }

  async switchToPreferredIme(): Promise<boolean> {
    try {
      const setting = inputMethod.getSetting();
      let candidates: Array<inputMethod.InputMethodProperty> = [];
      try {
        candidates = await setting.getInputMethods(true);
      } catch (_) {}
      if (candidates.length === 0) {
        try {
          candidates = await setting.getAllInputMethods();
        } catch (_) {}
      }

      const others: Array<inputMethod.InputMethodProperty> = [];
      for (let i = 0; i < candidates.length; i++) {
        if (candidates[i].name && candidates[i].name !== ASTROLIME_BUNDLE) {
          others.push(candidates[i]);
        }
      }
      if (others.length === 0) {
        return false;
      }

      let target: inputMethod.InputMethodProperty | undefined = undefined;
      const prefName = this.settings.quickSwitchImeName;
      const prefId = this.settings.quickSwitchImeId;

      if (prefName && prefName.length > 0) {
        if (prefId && prefId.length > 0) {
          target = others.find((item) => item.name === prefName && item.id === prefId);
        }
        if (!target) {
          target = others.find((item) => item.name === prefName);
        }
      }

      if (!target) {
        target = others.find(
          (item) => item.name === 'com.huawei.hmos.inputmethod' || item.name === 'com.huawei.ohos.inputmethod'
        );
      }
      if (!target) {
        target = others[0];
      }

      const ok = await inputMethod.switchInputMethod(target);
      hilog.info(DOMAIN, TAG, 'switchToPreferredIme target=%{public}s ok=%{public}s', target.name, String(ok));
      return ok === true;
    } catch (err) {
      const e = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'switchToPreferredIme err=%{public}d %{public}s', e.code ?? -1, e.message ?? '');
      return false;
    }
  }

  openSettings(): void {
    if (!this.context) {
      return;
    }
    if (AppStorage.get<boolean>(KEY_IME_SECURITY_BASIC)) {
      AppStorage.setOrCreate<string>(KEY_IME_ERROR, '基础模式禁止拉起设置页，请从桌面打开 Astrolime');
      return;
    }
    this.context.startAbility({
      bundleName: 'com.astrolime.harmony',
      abilityName: 'EntryAbility'
    }).catch((err: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'openSettings failed: %{public}d %{public}s', err.code ?? -1, err.message ?? '');
      AppStorage.setOrCreate<string>(KEY_IME_ERROR, '请从桌面打开 Astrolime 进行设置');
    });
  }

  private showTransientStatus(text: string): void {
    this.clearTransientStatusTimer();
    AppStorage.setOrCreate<string>(KEY_IME_STATUS, text);
    this.transientStatusTimer = setTimeout(() => {
      this.transientStatusTimer = -1;
      if (!this.recordingActive && !AppStorage.get<boolean>(KEY_IME_PROCESSING)) {
        AppStorage.setOrCreate<string>(KEY_IME_STATUS, IDLE_STATUS_TEXT);
      }
    }, 1200);
  }

  private clearTransientStatusTimer(): void {
    if (this.transientStatusTimer !== -1) {
      clearTimeout(this.transientStatusTimer);
      this.transientStatusTimer = -1;
    }
  }

  private setKeepScreenOn(keepOn: boolean): void {
    try {
      this.panel?.setKeepScreenOn(keepOn).catch(() => {});
    } catch (_) {}
  }
}
