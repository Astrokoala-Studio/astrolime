import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { inputMethod } from '@kit.IMEKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError, commonEventManager } from '@kit.BasicServicesKit';
import {
  ImeSettings,
  PanelThemeType,
  SETTINGS_REQUEST_EVENT,
  SpeechEngineType,
  createDefaultSettings,
  loadSettings,
  publishSettingsChanged,
  saveSettings
} from '../common/SettingsStore';
import { ImeOptionItem, queryAvailableOtherImes } from '../common/ImeListHelper';
import { checkMicPermission, SpeechManager } from '../speech/SpeechManager';

type NavTabId = 'overview' | 'appearance' | 'speech' | 'sandbox';

interface NavTabItem {
  id: NavTabId;
  label: string;
  symbol: Resource;
}

const NAV_TABS: NavTabItem[] = [
  { id: 'overview', label: '概览与权限', symbol: $r('sys.symbol.checkmark_shield') },
  { id: 'appearance', label: '外观与交互', symbol: $r('sys.symbol.paintbrush') },
  { id: 'speech', label: '语音引擎', symbol: $r('sys.symbol.mic_fill') },
  { id: 'sandbox', label: '测试沙盒', symbol: $r('sys.symbol.keyboard') }
];

@Entry
@Component
struct Index {
  @State activeTab: NavTabId = 'overview';
  @State isWideLayout: boolean = true;

  @State micGranted: boolean = false;
  @State imeState: inputMethod.EnabledState = inputMethod.EnabledState.DISABLED;
  @State showGuideImage: boolean = true;

  @State engine: SpeechEngineType = 'core_speech';
  @State panelTheme: PanelThemeType = 'immersive';
  @State cloudEndpoint: string = '';
  @State cloudApiKey: string = '';
  @State cloudModel: string = '';
  @State cloudLanguage: string = '';
  @State cloudPrompt: string = '';
  @State followCursor: boolean = true;
  @State autoEnter: boolean = false;
  @State lastPanelX: number = -1;
  @State lastPanelY: number = -1;
  @State quickSwitchImeName: string = '';
  @State quickSwitchImeId: string = '';
  @State quickSwitchImeLabel: string = '';

  @State availableImes: ImeOptionItem[] = [];
  @State statusNotice: string = '';
  @State testingVoice: boolean = false;
  @State testingProcessing: boolean = false;
  @State testVoiceResult: string = '';
  @State testSandboxText: string = '';
  @State testSingleLineText: string = '';
  @State testSubmitLog: string = '';

  private speechManager?: SpeechManager;
  private requestSubscriber?: commonEventManager.CommonEventSubscriber;
  private noticeTimer: number = -1;

  aboutToAppear(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const loaded = loadSettings(ctx);
    this.applySettingsToState(loaded);
    publishSettingsChanged(loaded);
    this.subscribeSettingsRequests();
    this.speechManager = new SpeechManager(loaded);
    this.refreshSystemStatus().catch(() => {});
  }

  onPageShow(): void {
    this.refreshSystemStatus().catch(() => {});
  }

  aboutToDisappear(): void {
    if (this.noticeTimer !== -1) {
      clearTimeout(this.noticeTimer);
      this.noticeTimer = -1;
    }
    if (this.requestSubscriber) {
      const sub = this.requestSubscriber;
      this.requestSubscriber = undefined;
      try {
        commonEventManager.unsubscribe(sub, () => {});
      } catch (_) {}
    }
    this.speechManager?.destroy().catch(() => {});
  }

  private subscribeSettingsRequests(): void {
    try {
      const info: commonEventManager.CommonEventSubscribeInfo = {
        events: [SETTINGS_REQUEST_EVENT]
      };
      commonEventManager.createSubscriber(info, (err: BusinessError, subscriber: commonEventManager.CommonEventSubscriber) => {
        if (err || !subscriber) {
          return;
        }
        this.requestSubscriber = subscriber;
        commonEventManager.subscribe(subscriber, (subErr: BusinessError) => {
          if (!subErr) {
            publishSettingsChanged(this.collectSettingsFromState());
          }
        });
      });
    } catch (_) {}
  }

  private applySettingsToState(s: ImeSettings): void {
    this.engine = s.engine;
    this.panelTheme = s.panelTheme;
    this.cloudEndpoint = s.cloudEndpoint;
    this.cloudApiKey = s.cloudApiKey;
    this.cloudModel = s.cloudModel;
    this.cloudLanguage = s.cloudLanguage;
    this.cloudPrompt = s.cloudPrompt;
    this.followCursor = s.followCursor;
    this.autoEnter = s.autoEnter;
    this.lastPanelX = s.lastPanelX;
    this.lastPanelY = s.lastPanelY;
    this.quickSwitchImeName = s.quickSwitchImeName;
    this.quickSwitchImeId = s.quickSwitchImeId;
    this.quickSwitchImeLabel = s.quickSwitchImeLabel;
  }

  private collectSettingsFromState(): ImeSettings {
    return {
      engine: this.engine,
      panelTheme: this.panelTheme,
      cloudEndpoint: this.cloudEndpoint.trim() || createDefaultSettings().cloudEndpoint,
      cloudApiKey: this.cloudApiKey.trim(),
      cloudModel: this.cloudModel.trim() || 'whisper-1',
      cloudLanguage: this.cloudLanguage.trim(),
      cloudPrompt: this.cloudPrompt.trim(),
      followCursor: this.followCursor,
      autoEnter: this.autoEnter,
      lastPanelX: this.lastPanelX,
      lastPanelY: this.lastPanelY,
      quickSwitchImeName: this.quickSwitchImeName,
      quickSwitchImeId: this.quickSwitchImeId,
      quickSwitchImeLabel: this.quickSwitchImeLabel
    };
  }

  private showNotice(text: string): void {
    if (this.noticeTimer !== -1) {
      clearTimeout(this.noticeTimer);
      this.noticeTimer = -1;
    }
    this.statusNotice = text;
    this.noticeTimer = setTimeout(() => {
      this.noticeTimer = -1;
      this.statusNotice = '';
    }, 2400);
  }

  private persistSettings(notice: string): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const next = this.collectSettingsFromState();
    try {
      saveSettings(ctx, next);
      this.showNotice(notice);
    } catch (err) {
      const e = err as BusinessError;
      this.showNotice(`保存设置失败: ${e.message ?? e.code}`);
    }
  }

  private async refreshSystemStatus(): Promise<void> {
    this.micGranted = checkMicPermission();
    try {
      this.imeState = await inputMethod.getSetting().getInputMethodState();
    } catch (_) {
      this.imeState = inputMethod.EnabledState.DISABLED;
    }
    try {
      const cur = inputMethod.getCurrentInputMethod();
      const sub = inputMethod.getCurrentInputMethodSubtype();
      hilog.info(0x0000, 'AstrolimeUI', 'imeState=%{public}d cur=%{public}s sub=%{public}s',
        this.imeState, JSON.stringify(cur), JSON.stringify(sub));
    } catch (_) {}
    try {
      this.availableImes = await queryAvailableOtherImes();
    } catch (_) {
      this.availableImes = [];
    }
  }

  private requestMicPermission(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const atManager = abilityAccessCtrl.createAtManager();
    atManager.requestPermissionsFromUser(ctx, ['ohos.permission.MICROPHONE']).then((result) => {
      const granted = result.authResults.length > 0 && result.authResults[0] === 0;
      this.micGranted = granted;
      this.showNotice(
        granted
          ? '麦克风权限已授予'
          : '麦克风权限被拒绝，请在系统设置 -> 应用管理中手动开启'
      );
    }).catch((err: BusinessError) => {
      this.showNotice(`权限申请失败 (${err.code ?? -1}): ${err.message ?? ''}`);
    });
  }

  private openSystemSettings(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    ctx.startAbility({
      bundleName: 'com.huawei.hmos.settings',
      abilityName: 'com.huawei.hmos.settings.MainAbility'
    }).catch((err: BusinessError) => {
      this.showNotice(`无法打开系统设置 (${err.code ?? -1})，请手动前往 设置 → 键盘`);
    });
  }

  private startVoiceTest(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const settings = this.collectSettingsFromState();
    saveSettings(ctx, settings);

    if (!this.speechManager) {
      this.speechManager = new SpeechManager(settings);
    }
    this.testingVoice = true;
    this.testingProcessing = false;
    this.testVoiceResult = '正在聆听，请说话…';

    this.speechManager.start(ctx, settings, {
      onStart: () => {
        if (this.testingVoice) {
          this.testVoiceResult = '正在聆听，请说话…';
        }
      },
      onPartial: (text: string) => {
        if (this.testingVoice) {
          this.testVoiceResult = text;
        }
      },
      onFinal: (text: string) => {
        this.testingVoice = false;
        this.testingProcessing = false;
        this.testVoiceResult = text.length > 0 ? text : '未识别到有效语音';
      },
      onError: (msg: string) => {
        this.testingVoice = false;
        this.testingProcessing = false;
        this.testVoiceResult = `错误: ${msg}`;
      }
    }).catch(() => {});
  }

  private stopVoiceTest(): void {
    if (!this.testingVoice) {
      return;
    }
    this.testingVoice = false;
    this.testingProcessing = true;
    this.testVoiceResult = '正在完成识别…';
    this.speechManager?.stop().catch(() => {});
  }

  private isFullExperience(): boolean {
    return this.imeState === inputMethod.EnabledState.FULL_EXPERIENCE_MODE;
  }

  private isReady(): boolean {
    return this.micGranted && this.isFullExperience();
  }

  @Builder
  private SectionTitle(title: string, subtitle: string) {
    Column({ space: 4 }) {
      Text(title)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor('#F8FAFC')
      Text(subtitle)
        .fontSize(13)
        .fontColor('#94A3B8')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private OverviewTab() {
    Column({ space: 18 }) {
      this.SectionTitle('概览与权限', '只需完成以下两步配置，即可在平板模式下使用悬浮语音输入')

      // Hero Readiness Card
      Row({ space: 16 }) {
        Image($r('app.media.startIcon'))
          .width(52)
          .height(52)
          .borderRadius(13)

        Column({ space: 4 }) {
          Row({ space: 8 }) {
          Text(
            this.isReady()
              ? 'Astrolime 已准备就绪'
              : '完成以下两步即可启用'
          )
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#F8FAFC')
            Text(this.isReady() ? 'READY' : '2 STEPS')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.isReady() ? '#BEF264' : '#FCD34D')
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .backgroundColor(this.isReady() ? '#1EA3E635' : '#1EF59E0B')
              .borderRadius(6)
          }

          Text(
            this.isReady()
              ? '麦克风权限与完整体验模式均已开启，平板触控模式下点击任意输入框即可呼出悬浮语音面板。'
              : '授予麦克风录音权限，并在「设置 → 键盘」中启用 Astrolime 并开启「完整体验模式」。'
          )
            .fontSize(12)
            .fontColor('#94A3B8')
            .lineHeight(18)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding(18)
      .backgroundColor('#121723')
      .border({ width: 1, color: '#1E2738' })
      .borderRadius(16)

      // 2-Step Checklist Card
      Column({ space: 14 }) {
        // Step 1: Microphone Permission
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.micGranted) {
              SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                .fontSize(22)
                .fontColor(['#22C55E'])
            } else {
              Text('1')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor('#60A5FA')
            }
          }
          .width(26)
          .height(26)
          .borderRadius(13)
          .backgroundColor(this.micGranted ? Color.Transparent : '#16243C')
          .border({
            width: this.micGranted ? 0 : 1,
            color: this.micGranted ? Color.Transparent : '#284570'
          })

          Column({ space: 3 }) {
            Row({ space: 8 }) {
              Text('开启麦克风录音权限')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#F1F5F9')
              Text(this.micGranted ? '已授权' : '未授权')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.micGranted ? '#4ADE80' : '#FBBF24')
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                .backgroundColor(this.micGranted ? '#1622C55E' : '#1AF59E0B')
                .borderRadius(10)
            }
            Text('用于端侧 Core Speech Kit 与云端 Whisper 实时语音采集')
              .fontSize(12)
              .fontColor('#64748B')
              .lineHeight(17)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          if (!this.micGranted) {
            Button('申请麦克风权限')
              .type(ButtonType.Normal)
              .height(34)
              .padding({ left: 14, right: 14 })
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor('#0A84FF')
              .borderRadius(9)
              .onClick(() => {
                this.requestMicPermission();
              })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row().width('100%').height(0.5).backgroundColor('#1E2738')

        // Step 2: Enable Astrolime + Full Experience Mode
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.isFullExperience()) {
              SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                .fontSize(22)
                .fontColor(['#22C55E'])
            } else {
              Text('2')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor('#60A5FA')
            }
          }
          .width(26)
          .height(26)
          .borderRadius(13)
          .backgroundColor(this.isFullExperience() ? Color.Transparent : '#16243C')
          .border({
            width: this.isFullExperience() ? 0 : 1,
            color: this.isFullExperience() ? Color.Transparent : '#284570'
          })

          Column({ space: 3 }) {
            Row({ space: 8 }) {
              Text('启用 Astrolime 并开启「完整体验模式」')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#F1F5F9')
              Text(
                this.isFullExperience()
                  ? '已开启完整体验'
                  : (this.imeState === inputMethod.EnabledState.BASIC_MODE ? '当前为基础模式' : '未启用')
              )
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.isFullExperience() ? '#4ADE80' : '#FBBF24')
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                .backgroundColor(this.isFullExperience() ? '#1622C55E' : '#1AF59E0B')
                .borderRadius(10)
            }
            Text('打开「设置 → 键盘」，在「启用输入法」中点击「Astrolime 语音输入」并开启「完整体验模式」（否则系统会拦截麦克风与网络请求）。')
              .fontSize(12)
              .fontColor('#64748B')
              .lineHeight(18)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button('打开系统设置')
            .type(ButtonType.Normal)
            .height(34)
            .padding({ left: 14, right: 14 })
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#F8FAFC')
            .backgroundColor(this.micGranted && !this.isFullExperience() ? '#0A84FF' : '#1E293B')
            .border({
              width: 1,
              color: this.micGranted && !this.isFullExperience() ? '#0A84FF' : '#334155'
            })
            .borderRadius(9)
            .onClick(() => {
              this.openSystemSettings();
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // Visual Settings Guide
        Column({ space: 8 }) {
          Row() {
            Text('设置路径示意图（设置 → 键盘 → Astrolime 语音输入）')
              .fontSize(12)
              .fontColor('#94A3B8')
              .layoutWeight(1)
            Text(this.showGuideImage ? '收起' : '展开')
              .fontSize(12)
              .fontColor('#60A5FA')
              .padding({ left: 8, right: 4, top: 2, bottom: 2 })
              .onClick(() => {
                this.showGuideImage = !this.showGuideImage;
              })
          }
          .width('100%')

          if (this.showGuideImage) {
            Image($r('app.media.settings_keyboard_guide'))
              .width('100%')
              .constraintSize({ maxHeight: 190 })
              .objectFit(ImageFit.Contain)
              .borderRadius(10)
              .border({ width: 1, color: '#273449' })
          }
        }
        .width('100%')
        .padding(12)
        .backgroundColor('#0E131E')
        .border({ width: 1, color: '#1E2738' })
        .borderRadius(12)

        Row().width('100%').height(0.5).backgroundColor('#1E2738')

        Row() {
          Blank().layoutWeight(1)
          Button() {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                .fontSize(13)
                .fontColor(['#CBD5E1'])
              Text('刷新权限与模式状态')
                .fontSize(12)
                .fontColor('#CBD5E1')
            }
          }
          .type(ButtonType.Normal)
          .height(32)
          .padding({ left: 12, right: 12 })
          .backgroundColor('#182032')
          .border({ width: 1, color: '#273449' })
          .borderRadius(8)
          .onClick(() => {
            this.refreshSystemStatus().then(() => {
              this.showNotice('权限与体验模式状态已刷新');
            }).catch(() => {});
          })
        }
        .width('100%')
      }
      .width('100%')
      .padding(18)
      .backgroundColor('#121723')
      .border({ width: 1, color: '#1E2738' })
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private ThemePreviewCard(
    themeId: PanelThemeType,
    title: string,
    subtitle: string,
    bgColor: string,
    pillColor: string,
    pillBorder: string,
    accentColor: string
  ) {
    Column({ space: 10 }) {
      // Mini floating panel preview
      Stack({ alignContent: Alignment.Center }) {
        Row() {
          Blank().width('50%').height('100%').backgroundColor('#1E293B')
          Blank().width('50%').height('100%').backgroundColor('#38BDF8').opacity(0.35)
        }
        .width('100%')
        .height('100%')
        .borderRadius(10)
        .clip(true)

        Row({ space: 6 }) {
          Row().width(14).height(14).borderRadius(5).backgroundColor(accentColor).opacity(0.35)
          Blank().layoutWeight(1)
          Circle().width(16).height(16).fill(accentColor)
          Blank().layoutWeight(1)
          Row().width(22).height(14).borderRadius(7).backgroundColor('#0A84FF')
        }
        .width('84%')
        .height(28)
        .padding({ left: 6, right: 6 })
        .backgroundColor(pillColor)
        .border({ width: 0.8, color: pillBorder })
        .borderRadius(12)
      }
      .width('100%')
      .height(58)
      .backgroundColor(bgColor)
      .borderRadius(10)

      Row() {
        Column({ space: 2 }) {
          Text(title)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#F8FAFC')
          Text(subtitle)
            .fontSize(11)
            .fontColor('#94A3B8')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.panelTheme === themeId) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
            .fontSize(18)
            .fontColor(['#0A84FF'])
        }
      }
      .width('100%')
    }
    .layoutWeight(1)
    .padding(12)
    .backgroundColor(this.panelTheme === themeId ? '#16243C' : '#0E131E')
    .border({
      width: this.panelTheme === themeId ? 1.5 : 1,
      color: this.panelTheme === themeId ? '#0A84FF' : '#1E2738'
    })
    .borderRadius(14)
    .onClick(() => {
      this.panelTheme = themeId;
      this.persistSettings(`已切换为「${title}」主题`);
    })
  }

  @Builder
  private QuickSwitchRow(
    title: string,
    subtitle: string,
    badgeText: string,
    selected: boolean,
    onSelect: () => void
  ) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(14)
          .fontWeight(selected ? FontWeight.Medium : FontWeight.Normal)
          .fontColor('#F1F5F9')
        Text(subtitle)
          .fontSize(11)
          .fontColor('#64748B')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (badgeText.length > 0) {
        Text(badgeText)
          .fontSize(11)
          .fontColor('#94A3B8')
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor('#1E293B')
          .borderRadius(8)
      }

      if (selected) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(16)
          .fontColor(['#0A84FF'])
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .backgroundColor(selected ? '#16243C' : '#0E131E')
    .border({
      width: 1,
      color: selected ? '#0A84FF' : '#1E2738'
    })
    .borderRadius(12)
    .onClick(() => {
      onSelect();
    })
  }

  @Builder
  private GestureTile(symbol: Resource, title: string, detail: string) {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(symbol)
          .fontSize(16)
          .fontColor(['#60A5FA'])
      }
      .width(34)
      .height(34)
      .backgroundColor('#16243C')
      .borderRadius(10)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#F1F5F9')
        Text(detail)
          .fontSize(11)
          .fontColor('#94A3B8')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .padding(12)
    .backgroundColor('#0E131E')
    .border({ width: 1, color: '#1E2738' })
    .borderRadius(12)
  }

  @Builder
  private AppearanceTab() {
    Column({ space: 18 }) {
      this.SectionTitle('外观与交互', '定制悬浮面板视觉材质、一键切回的目标输入法及跟随行为')

      // Theme Gallery Card
      Column({ space: 14 }) {
        Text('面板材质主题')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F8FAFC')

        Row({ space: 12 }) {
          this.ThemePreviewCard(
            'immersive',
            '液态玻璃',
            '高通透原生光学折射',
            '#182438',
            '#40FFFFFF',
            '#B3FFFFFF',
            '#FFFFFF'
          )
          this.ThemePreviewCard(
            'frosted',
            '深色毛玻璃',
            '高半径烟熏高斯模糊',
            '#182438',
            '#B8141720',
            '#44FFFFFF',
            '#94A3B8'
          )
          this.ThemePreviewCard(
            'minimal',
            '极简暗黑',
            '纯黑曜石实体高对比',
            '#182438',
            '#FF14161B',
            '#2EFFFFFF',
            '#64748B'
          )
        }
        .width('100%')
      }
      .width('100%')
      .padding(18)
      .backgroundColor('#121723')
      .border({ width: 1, color: '#1E2738' })
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)

      // One-Tap IME Switch Card
      Column({ space: 12 }) {
        Row() {
          Column({ space: 3 }) {
            Text('一键切换目标输入法')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor('#F8FAFC')
            Text('轻点悬浮面板右上角键盘图标将直接切换至此输入法，长按仍可打开完整列表')
              .fontSize(12)
              .fontColor('#94A3B8')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button() {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(15)
              .fontColor(['#94A3B8'])
          }
          .type(ButtonType.Normal)
          .width(34)
          .height(34)
          .backgroundColor('#182032')
          .border({ width: 1, color: '#273449' })
          .borderRadius(10)
          .onClick(() => {
            this.refreshSystemStatus().then(() => {
              this.showNotice('输入法列表已刷新');
            }).catch(() => {});
          })
        }
        .width('100%')

        Column({ space: 8 }) {
          this.QuickSwitchRow(
            '自动选择（优先小艺输入法）',
            '优先切回系统小艺输入法，若不可用则切换至首个已启用的其他输入法',
            '推荐',
            this.quickSwitchImeName === '',
            () => {
              this.quickSwitchImeName = '';
              this.quickSwitchImeId = '';
              this.quickSwitchImeLabel = '';
              this.persistSettings('已设置为自动优先切回小艺输入法');
            }
          )

          ForEach(this.availableImes, (item: ImeOptionItem) => {
            this.QuickSwitchRow(
              item.label,
              item.name,
              item.enabled ? '已启用' : '未启用',
              this.quickSwitchImeName === item.name &&
                (this.quickSwitchImeId === '' || this.quickSwitchImeId === item.id),
              () => {
                this.quickSwitchImeName = item.name;
                this.quickSwitchImeId = item.id;
                this.quickSwitchImeLabel = item.label;
                this.persistSettings(`一键切换目标已设为「${item.label}」`);
              }
            )
          }, (item: ImeOptionItem) => `${item.name}/${item.id}`)
        }
        .width('100%')
      }
      .width('100%')
      .padding(18)
      .backgroundColor('#121723')
      .border({ width: 1, color: '#1E2738' })
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)

      // Floating Behavior Card
      Column({ space: 12 }) {
        Text('悬浮面板行为')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F8FAFC')

        Row() {
          Column({ space: 2 }) {
            Text('跟随光标弹出').fontSize(14).fontColor('#F1F5F9')
            Text('点击输入框时自动停靠在光标左下方，不遮挡当前输入行').fontSize(12).fontColor('#64748B')
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.followCursor })
            .onChange((isOn: boolean) => {
              this.followCursor = isOn;
              this.persistSettings(isOn ? '已开启跟随光标弹出' : '已关闭跟随光标弹出');
            })
        }
        .width('100%')
        .padding({ top: 4, bottom: 4 })

        Row().width('100%').height(0.5).backgroundColor('#1E2738')

        Row() {
          Column({ space: 2 }) {
            Text('语音识别后自动回车/发送').fontSize(14).fontColor('#F1F5F9')
            Text('松开识别上屏后自动触发当前输入框的提交或换行动作').fontSize(12).fontColor('#64748B')
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.autoEnter })
            .onChange((isOn: boolean) => {
              this.autoEnter = isOn;
              this.persistSettings(isOn ? '已开启识别后自动回车' : '已关闭识别后自动回车');
            })
        }
        .width('100%')
        .padding({ top: 4, bottom: 4 })

        Row().width('100%').height(0.5).backgroundColor('#1E2738')

        Row() {
          Column({ space: 2 }) {
            Text('重置保存的悬浮位置').fontSize(14).fontColor('#F1F5F9')
            Text('清除手动拖拽记忆的坐标，恢复默认底部居中停靠').fontSize(12).fontColor('#64748B')
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)

          Button('重置位置')
            .type(ButtonType.Normal)
            .height(34)
            .fontSize(12)
            .fontColor('#E2E8F0')
            .backgroundColor('#182032')
            .border({ width: 1, color: '#273449' })
            .borderRadius(9)
            .onClick(() => {
              this.lastPanelX = -1;
              this.lastPanelY = -1;
              this.persistSettings('已重置默认悬浮位置');
            })
        }
        .width('100%')
        .padding({ top: 4, bottom: 2 })
      }
      .width('100%')
      .padding(18)
      .backgroundColor('#121723')
      .border({ width: 1, color: '#1E2738' })
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private SpeechTab() {
    Column({ space: 18 }) {
      this.SectionTitle('语音识别引擎', '在端侧本地离线识别与云端 Whisper API 之间自由切换')

      // Engine Selector Cards
      Row({ space: 12 }) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.wand_and_stars'))
              .fontSize(18)
              .fontColor([this.engine === 'core_speech' ? '#60A5FA' : '#94A3B8'])
            Text('端侧离线 (Core Speech)')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#F8FAFC')
              .layoutWeight(1)
            if (this.engine === 'core_speech') {
              SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                .fontSize(18)
                .fontColor(['#0A84FF'])
            }
          }
          .width('100%')

          Text('系统内置离线识别（zh-CN），零配置、流式实时上屏，语音数据全程不出本机。')
            .fontSize(12)
            .fontColor('#94A3B8')
            .lineHeight(18)
        }
        .layoutWeight(1)
        .padding(16)
        .backgroundColor(this.engine === 'core_speech' ? '#16243C' : '#121723')
        .border({
          width: this.engine === 'core_speech' ? 1.5 : 1,
          color: this.engine === 'core_speech' ? '#0A84FF' : '#1E2738'
        })
        .borderRadius(16)
        .alignItems(HorizontalAlign.Start)
        .onClick(() => {
          this.engine = 'core_speech';
          this.persistSettings('已切换为端侧离线识别');
        })

        Column({ space: 8 }) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.cloud'))
              .fontSize(18)
              .fontColor([this.engine === 'cloud_api' ? '#60A5FA' : '#94A3B8'])
            Text('云端 API (Whisper)')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#F8FAFC')
              .layoutWeight(1)
            if (this.engine === 'cloud_api') {
              SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                .fontSize(18)
                .fontColor(['#0A84FF'])
            }
          }
          .width('100%')

          Text('兼容 OpenAI / Groq / 自建 Faster-Whisper 接口，适合中英混杂与长句高精度转写。')
            .fontSize(12)
            .fontColor('#94A3B8')
            .lineHeight(18)
        }
        .layoutWeight(1)
        .padding(16)
        .backgroundColor(this.engine === 'cloud_api' ? '#16243C' : '#121723')
        .border({
          width: this.engine === 'cloud_api' ? 1.5 : 1,
          color: this.engine === 'cloud_api' ? '#0A84FF' : '#1E2738'
        })
        .borderRadius(16)
        .alignItems(HorizontalAlign.Start)
        .onClick(() => {
          this.engine = 'cloud_api';
          this.persistSettings('已切换为云端 Whisper API');
        })
      }
      .width('100%')

      if (this.engine === 'cloud_api') {
        Column({ space: 12 }) {
          Text('云端接口参数')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#F8FAFC')

          Column({ space: 6 }) {
            Text('接口地址 (Endpoint URL)').fontSize(12).fontColor('#94A3B8')
            TextInput({ text: this.cloudEndpoint, placeholder: 'https://api.openai.com/v1/audio/transcriptions' })
              .height(40)
              .fontSize(13)
              .fontColor('#F8FAFC')
              .placeholderColor('#8B9BB4')
              .caretColor('#38BDF8')
              .backgroundColor('#0B101B')
              .border({ width: 1, color: '#1E2738' })
              .borderRadius(10)
              .onChange((val: string) => {
                this.cloudEndpoint = val;
              })
          }.width('100%').alignItems(HorizontalAlign.Start)

          Column({ space: 6 }) {
            Text('API Key (Bearer)').fontSize(12).fontColor('#94A3B8')
            TextInput({ text: this.cloudApiKey, placeholder: 'sk-...' })
              .type(InputType.Password)
              .height(40)
              .fontSize(13)
              .fontColor('#F8FAFC')
              .placeholderColor('#8B9BB4')
              .caretColor('#38BDF8')
              .backgroundColor('#0B101B')
              .border({ width: 1, color: '#1E2738' })
              .borderRadius(10)
              .onChange((val: string) => {
                this.cloudApiKey = val;
              })
          }.width('100%').alignItems(HorizontalAlign.Start)

          Row({ space: 12 }) {
            Column({ space: 6 }) {
              Text('模型 (Model)').fontSize(12).fontColor('#94A3B8')
              TextInput({ text: this.cloudModel, placeholder: 'whisper-1' })
                .height(40)
                .fontSize(13)
                .fontColor('#F8FAFC')
                .placeholderColor('#8B9BB4')
                .caretColor('#38BDF8')
                .backgroundColor('#0B101B')
                .border({ width: 1, color: '#1E2738' })
                .borderRadius(10)
                .onChange((val: string) => {
                  this.cloudModel = val;
                })
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)

            Column({ space: 6 }) {
              Text('语言 (可选，如 zh / en)').fontSize(12).fontColor('#94A3B8')
              TextInput({ text: this.cloudLanguage, placeholder: '留空自动检测' })
                .height(40)
                .fontSize(13)
                .fontColor('#F8FAFC')
                .placeholderColor('#8B9BB4')
                .caretColor('#38BDF8')
                .backgroundColor('#0B101B')
                .border({ width: 1, color: '#1E2738' })
                .borderRadius(10)
                .onChange((val: string) => {
                  this.cloudLanguage = val;
                })
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }.width('100%')

          Column({ space: 6 }) {
            Text('提示词 (Prompt，可选)').fontSize(12).fontColor('#94A3B8')
            TextInput({ text: this.cloudPrompt, placeholder: '用于改善专有名词、代码术语或中英混杂识别' })
              .height(40)
              .fontSize(13)
              .fontColor('#F8FAFC')
              .placeholderColor('#8B9BB4')
              .caretColor('#38BDF8')
              .backgroundColor('#0B101B')
              .border({ width: 1, color: '#1E2738' })
              .borderRadius(10)
              .onChange((val: string) => {
                this.cloudPrompt = val;
              })
          }.width('100%').alignItems(HorizontalAlign.Start)

          Button('保存云端配置')
            .type(ButtonType.Normal)
            .height(40)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor('#0A84FF')
            .borderRadius(10)
            .onClick(() => {
              this.persistSettings('云端配置已保存');
            })
        }
        .width('100%')
        .padding(18)
        .backgroundColor('#121723')
        .border({ width: 1, color: '#1E2738' })
        .borderRadius(16)
        .alignItems(HorizontalAlign.Start)
      }

      // Voice Diagnostic Card
      Column({ space: 12 }) {
        Text('麦克风与识别诊断')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F8FAFC')

        Row({ space: 12 }) {
          Button() {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.mic_fill'))
                .fontSize(16)
                .fontColor(['#FFFFFF'])
              Text(this.testingVoice ? '松开结束测试' : (this.testingProcessing ? '正在识别…' : '按住测试语音识别'))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
            }
          }
          .type(ButtonType.Normal)
          .height(42)
          .padding({ left: 18, right: 18 })
          .backgroundColor(this.testingVoice ? '#EF4444' : '#0A84FF')
          .borderRadius(21)
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.startVoiceTest();
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.stopVoiceTest();
            }
          })

          Text(this.testVoiceResult.length > 0 ? this.testVoiceResult : '按住左侧按钮说一句话，松开后查看当前引擎的实时转写结果')
            .fontSize(13)
            .fontColor(this.testVoiceResult.length > 0 ? '#F1F5F9' : '#64748B')
            .layoutWeight(1)
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#0E131E')
        .border({ width: 1, color: '#1E2738' })
        .borderRadius(12)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding(18)
      .backgroundColor('#121723')
      .border({ width: 1, color: '#1E2738' })
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private SandboxTab() {
    Column({ space: 18 }) {
      this.SectionTitle('测试沙盒', '在平板触控模式下点击下方输入框，实测悬浮面板交互与手势')

      // Gesture Reference Grid
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          this.GestureTile($r('sys.symbol.mic_fill'), '按住说话 · 上滑取消', '长按中央圆钮聆听，上滑超 44vp 取消')
          this.GestureTile($r('sys.symbol.delete_left'), '智能左滑删 · 右滑恢复', '轻点删 1 字，左滑连续删，不松右滑撤销')
        }.width('100%')

        Row({ space: 10 }) {
          this.GestureTile($r('sys.symbol.dot_grid_2x2'), '左侧手柄 1:1 拖拽', '拖动左侧网格手柄或状态栏自由移动面板')
          this.GestureTile($r('sys.symbol.keyboard_badge_globe'), '轻点一键切换输入法', '轻点直切目标输入法，长按呼出系统列表')
        }.width('100%')
      }
      .width('100%')

      // Input Test Card
      Column({ space: 12 }) {
        Text('单行发送框（测试动态「发送」键）')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#CBD5E1')

        TextInput({ text: this.testSingleLineText, placeholder: '点击此处唤起面板，输入后点蓝色「发送」键...' })
          .height(44)
          .fontSize(14)
          .fontColor('#F8FAFC')
          .placeholderColor('#8B9BB4')
          .placeholderFont({ size: 14 })
          .caretColor('#38BDF8')
          .backgroundColor('#0B101B')
          .border({ width: 1, color: '#1E2738' })
          .borderRadius(12)
          .enterKeyType(EnterKeyType.Send)
          .onChange((val: string) => {
            this.testSingleLineText = val;
          })
          .onSubmit(() => {
            this.testSubmitLog = `已触发发送: "${this.testSingleLineText}"`;
            this.testSingleLineText = '';
          })

        if (this.testSubmitLog.length > 0) {
          Text(this.testSubmitLog)
            .fontSize(12)
            .fontColor('#4ADE80')
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor('#1622C55E')
            .borderRadius(8)
        }

        Text('多行文本编辑区（测试语音上屏、复制粘贴、左滑删右滑恢复）')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor('#CBD5E1')
          .margin({ top: 4 })

        TextArea({
          text: this.testSandboxText,
          placeholder: '点击此处唤醒 Astrolime 悬浮面板，测试按住说话、复制、粘贴、左滑删除与右滑撤销…'
        })
          .height(150)
          .fontSize(14)
          .fontColor('#F8FAFC')
          .placeholderColor('#8B9BB4')
          .placeholderFont({ size: 14 })
          .caretColor('#38BDF8')
          .backgroundColor('#0B101B')
          .border({ width: 1, color: '#1E2738' })
          .borderRadius(12)
          .onChange((val: string) => {
            this.testSandboxText = val;
          })
      }
      .width('100%')
      .padding(18)
      .backgroundColor('#121723')
      .border({ width: 1, color: '#1E2738' })
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private SidebarRail() {
    Column() {
      // Brand Header
      Row({ space: 12 }) {
        Image($r('app.media.startIcon'))
          .width(42)
          .height(42)
          .borderRadius(11)

        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text('Astrolime')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor('#F8FAFC')
            Text('v1.0.0')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor('#BEF264')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor('#1EA3E635')
              .borderRadius(6)
          }
          Text('平板悬浮语音输入')
            .fontSize(11)
            .fontColor('#64748B')
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 6, right: 6, top: 4, bottom: 20 })

      // Navigation Items
      Column({ space: 6 }) {
        ForEach(NAV_TABS, (tab: NavTabItem) => {
          Row({ space: 10 }) {
            SymbolGlyph(tab.symbol)
              .fontSize(17)
              .fontColor([this.activeTab === tab.id ? '#60A5FA' : '#94A3B8'])
            Text(tab.label)
              .fontSize(14)
              .fontWeight(this.activeTab === tab.id ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.activeTab === tab.id ? '#F8FAFC' : '#94A3B8')
              .layoutWeight(1)
          }
          .width('100%')
          .height(42)
          .padding({ left: 12, right: 12 })
          .backgroundColor(this.activeTab === tab.id ? '#18253A' : Color.Transparent)
          .border({
            width: this.activeTab === tab.id ? 1 : 0,
            color: this.activeTab === tab.id ? '#284570' : Color.Transparent
          })
          .borderRadius(11)
          .onClick(() => {
            this.activeTab = tab.id;
          })
        }, (tab: NavTabItem) => tab.id)
      }
      .width('100%')

      Blank().layoutWeight(1)

      // Bottom Status Footer
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Circle()
            .width(8)
            .height(8)
            .fill(this.isReady() ? '#22C55E' : '#F59E0B')
          Text(this.isReady() ? '已就绪 · 完整体验' : (this.micGranted ? '待开启完整体验' : '待授权麦克风'))
            .fontSize(12)
            .fontColor('#CBD5E1')
            .layoutWeight(1)
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(14)
            .fontColor(['#94A3B8'])
            .onClick(() => {
              this.refreshSystemStatus().then(() => {
                this.showNotice('状态已刷新');
              }).catch(() => {});
            })
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .backgroundColor('#121723')
        .border({ width: 1, color: '#1E2738' })
        .borderRadius(11)

        Text('Astrokoala Studio')
          .fontSize(11)
          .fontColor('#475569')
          .padding({ left: 6 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width(224)
    .height('100%')
    .padding({ left: 16, right: 16, top: 20, bottom: 16 })
    .backgroundColor('#0D111B')
    .border({ width: { right: 1 }, color: '#1A2232' })
  }

  @Builder
  private NarrowTopNav() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Image($r('app.media.startIcon'))
          .width(30)
          .height(30)
          .borderRadius(8)
        Text('Astrolime')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F8FAFC')
        Text('v1.0.0')
          .fontSize(10)
          .fontColor('#BEF264')
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor('#1EA3E635')
          .borderRadius(6)
        Blank().layoutWeight(1)
      }
      .width('100%')
      .height(44)
      .padding({ right: 132 })

      Row({ space: 6 }) {
        ForEach(NAV_TABS, (tab: NavTabItem) => {
          Text(tab.label)
            .fontSize(12)
            .fontWeight(this.activeTab === tab.id ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.activeTab === tab.id ? '#FFFFFF' : '#94A3B8')
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height(34)
            .backgroundColor(this.activeTab === tab.id ? '#0A84FF' : '#121723')
            .borderRadius(9)
            .onClick(() => {
              this.activeTab = tab.id;
            })
        }, (tab: NavTabItem) => tab.id)
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 0, bottom: 12 })
    .backgroundColor('#0D111B')
    .border({ width: { bottom: 1 }, color: '#1A2232' })
  }

  @Builder
  private DetailContent() {
    Column() {
      if (this.isWideLayout) {
        // Seamless 44 vp top drag strip reserving right space for native window controls
        Row() {
          Blank().layoutWeight(1)
        }
        .width('100%')
        .height(44)
        .padding({ left: 24, right: 140 })
      }

      Scroll() {
        Column({ space: 16 }) {
          if (this.statusNotice.length > 0) {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                .fontSize(16)
                .fontColor(['#60A5FA'])
              Text(this.statusNotice)
                .fontSize(13)
                .fontColor('#DBEAFE')
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .backgroundColor('#172554')
            .border({ width: 1, color: '#1D4ED8' })
            .borderRadius(12)
          }

          if (this.activeTab === 'overview') {
            this.OverviewTab()
          } else if (this.activeTab === 'appearance') {
            this.AppearanceTab()
          } else if (this.activeTab === 'speech') {
            this.SpeechTab()
          } else {
            this.SandboxTab()
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 740 })
        .padding({ left: 24, right: 24, top: this.isWideLayout ? 8 : 20, bottom: 24 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
    }
    .layoutWeight(1)
    .height('100%')
  }

  build() {
    Column() {
      if (this.isWideLayout) {
        Row() {
          this.SidebarRail()
          this.DetailContent()
        }
        .width('100%')
        .height('100%')
      } else {
        Column() {
          this.NarrowTopNav()
          this.DetailContent()
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#090C12')
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      this.isWideLayout = Number(newVal.width) >= 720;
    })
  }
}
