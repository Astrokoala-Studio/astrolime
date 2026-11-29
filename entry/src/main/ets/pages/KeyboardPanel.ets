import { InputMethodListDialog } from '@kit.IMEKit';
import { uiMaterial } from '@kit.ArkUI';
import hilog from '@ohos.hilog';
import {
  ImeController,
  KEY_IME_CANCEL_HOVER,
  KEY_IME_DELETE_ACTIVE,
  KEY_IME_DELETE_HINT,
  KEY_IME_DELETE_RESTORING,
  KEY_IME_ENGINE_TYPE,
  KEY_IME_ENTER_LABEL,
  KEY_IME_ERROR,
  KEY_IME_LEVEL,
  KEY_IME_MIC_GRANTED,
  KEY_IME_PREVIEW,
  KEY_IME_PROCESSING,
  KEY_IME_RECORDING,
  KEY_IME_SECURITY_BASIC,
  KEY_IME_STATUS,
  KEY_IME_THEME,
  PANEL_SHADOW_INSET_VP
} from '../ime/ImeController';

@Component
struct AstroImePanelBody {
  @Prop panelTheme: string = 'immersive';
  @Prop isLightGlassMode: boolean = true;

  @StorageLink(KEY_IME_RECORDING) isRecording: boolean = false;
  @StorageLink(KEY_IME_PROCESSING) isProcessing: boolean = false;
  @StorageLink(KEY_IME_CANCEL_HOVER) isCancelHover: boolean = false;
  @StorageLink(KEY_IME_PREVIEW) previewText: string = '';
  @StorageLink(KEY_IME_STATUS) statusText: string = '按住麦克风说话';
  @StorageLink(KEY_IME_ERROR) errorText: string = '';
  @StorageLink(KEY_IME_LEVEL) audioLevel: number = 0;
  @StorageLink(KEY_IME_SECURITY_BASIC) isBasicMode: boolean = false;
  @StorageLink(KEY_IME_MIC_GRANTED) isMicGranted: boolean = true;
  @StorageLink(KEY_IME_ENGINE_TYPE) engineType: string = 'core_speech';
  @StorageLink(KEY_IME_ENTER_LABEL) enterLabel: string = '换行';
  @StorageLink(KEY_IME_DELETE_HINT) deleteHint: string = '';
  @StorageLink(KEY_IME_DELETE_ACTIVE) isDeleteActive: boolean = false;
  @StorageLink(KEY_IME_DELETE_RESTORING) isDeleteRestoring: boolean = false;

  private controller: ImeController = ImeController.getInstance();

  // Screen-absolute 1:1 drag state
  private dragStartPxX: number = 0;
  private dragStartPxY: number = 0;

  // Mic hold + slide-up cancel state
  private micStartDisplayY: number = 0;

  // Huawei-style smart delete swipe state
  private delStartDisplayX: number = 0;
  private delSwiping: boolean = false;

  private imeListDialogController: CustomDialogController = new CustomDialogController({
    builder: InputMethodListDialog({}),
    showInSubWindow: false,
    alignment: DialogAlignment.Center
  });

  private getPrimaryTextColor(): ResourceColor {
    return this.isLightGlassMode ? $r('sys.color.font_primary') : '#F5F5F7';
  }

  private getSecondaryTextColor(): ResourceColor {
    if (this.isLightGlassMode) {
      return $r('sys.color.font_secondary');
    }
    return this.panelTheme === 'minimal' ? '#9CA3AF' : '#A8ACB8';
  }

  private getPrimaryIconColor(): ResourceColor {
    return this.isLightGlassMode ? $r('sys.color.icon_primary') : '#F5F5F7';
  }

  private getSecondaryIconColor(): ResourceColor {
    if (this.isLightGlassMode) {
      return $r('sys.color.icon_secondary');
    }
    return this.panelTheme === 'minimal' ? '#9CA3AF' : '#A8ACB8';
  }

  private getKeyBgColor(): ResourceColor {
    if (this.isLightGlassMode) {
      return '#14FFFFFF';
    }
    return this.panelTheme === 'minimal' ? '#242730' : '#22FFFFFF';
  }

  private getKeyBorderColor(): ResourceColor {
    if (this.isLightGlassMode) {
      return '#22FFFFFF';
    }
    return this.panelTheme === 'minimal' ? '#343844' : '#24FFFFFF';
  }

  private getDividerColor(): ResourceColor {
    return this.isLightGlassMode ? '#18FFFFFF' : '#22FFFFFF';
  }

  private getTopBannerText(): string {
    if (this.errorText.length > 0) {
      return this.errorText;
    }
    if (this.isBasicMode) {
      return '基础模式受限 · 请在系统设置开启完整体验模式';
    }
    if (!this.isMicGranted) {
      return '未授予麦克风权限 · 点击右侧设置授权';
    }
    if (this.deleteHint.length > 0) {
      return this.deleteHint;
    }
    if (this.previewText.length > 0) {
      return this.previewText;
    }
    return this.statusText;
  }

  private getBannerColor(): ResourceColor {
    if (this.errorText.length > 0 || this.isBasicMode || !this.isMicGranted || this.isCancelHover) {
      return '#FF453A';
    }
    if (this.isDeleteActive) {
      return this.isDeleteRestoring ? '#30D158' : '#FF453A';
    }
    if (this.previewText.length > 0) {
      return this.getPrimaryTextColor();
    }
    return this.getSecondaryTextColor();
  }

  private handleDragTouch(event: TouchEvent): void {
    if (event.touches.length === 0) {
      return;
    }
    const t = event.touches[0];
    const uiCtx = this.getUIContext();
    const absX = uiCtx.vp2px(t.displayX);
    const absY = uiCtx.vp2px(t.displayY);
    if (event.type === TouchType.Down) {
      this.dragStartPxX = absX;
      this.dragStartPxY = absY;
      this.controller.beginPanelDrag();
    } else if (event.type === TouchType.Move) {
      this.controller.updatePanelDragPx(absX - this.dragStartPxX, absY - this.dragStartPxY);
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.controller.commitPanelDrag();
    }
  }

  private getMicFillColor(): ResourceColor {
    if (this.isCancelHover) {
      return '#FF453A';
    }
    if (this.isRecording || this.isProcessing) {
      return '#0A84FF';
    }
    if (this.isLightGlassMode) {
      return '#26FFFFFF';
    }
    return this.panelTheme === 'minimal' ? '#2A2D35' : '#28FFFFFF';
  }

  private getMicBorderColor(): ResourceColor {
    if (this.isCancelHover) {
      return '#FF6961';
    }
    if (this.isRecording) {
      return '#409CFF';
    }
    if (this.isLightGlassMode) {
      return '#59FFFFFF';
    }
    return '#40FFFFFF';
  }

  private getMicIconColor(): ResourceColor {
    if (this.isCancelHover || this.isRecording || this.isProcessing) {
      return '#FFFFFF';
    }
    return this.getPrimaryIconColor();
  }

  build() {
    Column() {
      // Top Candidate / Status Bar (36 vp) + borderless floating utility icons
      Row({ space: 8 }) {
        // Localized engine badge
        Text(this.engineType === 'cloud_api' ? '云端' : '本地')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.getSecondaryTextColor())
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(this.isLightGlassMode ? '#14FFFFFF' : this.getKeyBgColor())
          .border(this.isLightGlassMode ? { width: 0 } : { width: 0.5, color: this.getKeyBorderColor() })
          .borderRadius(10)

        // Candidate / status text (15 fp, draggable)
        Text(this.getTopBannerText())
          .fontSize(15)
          .fontWeight(this.previewText.length > 0 ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.getBannerColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .height('100%')
          .onTouch((event: TouchEvent) => {
            this.handleDragTouch(event);
          })

        // Top-right 3 floating utility buttons (34 x 32 vp)
        Button() {
          SymbolGlyph($r('sys.symbol.gearshape'))
            .fontSize(18)
            .fontColor([this.getPrimaryIconColor()])
        }
        .type(ButtonType.Normal)
        .width(34)
        .height(32)
        .backgroundColor(this.isLightGlassMode ? Color.Transparent : this.getKeyBgColor())
        .border(this.isLightGlassMode ? { width: 0 } : { width: 0.5, color: this.getKeyBorderColor() })
        .borderRadius(16)
        .onClick(() => {
          this.controller.openSettings();
        })

        Button() {
          SymbolGlyph($r('sys.symbol.keyboard_badge_globe'))
            .fontSize(18)
            .fontColor([this.getPrimaryIconColor()])
        }
        .type(ButtonType.Normal)
        .width(34)
        .height(32)
        .backgroundColor(this.isLightGlassMode ? Color.Transparent : this.getKeyBgColor())
        .border(this.isLightGlassMode ? { width: 0 } : { width: 0.5, color: this.getKeyBorderColor() })
        .borderRadius(16)
        .onClick(() => {
          this.controller.switchToPreferredIme().then((ok: boolean) => {
            if (!ok) {
              try {
                this.imeListDialogController.open();
              } catch (_) {}
            }
          }).catch(() => {
            try {
              this.imeListDialogController.open();
            } catch (_) {}
          });
        })
        .gesture(
          LongPressGesture({ repeat: false, duration: 420 })
            .onAction(() => {
              try {
                this.imeListDialogController.open();
              } catch (_) {}
            })
        )

        Button() {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(18)
            .fontColor([this.getPrimaryIconColor()])
        }
        .type(ButtonType.Normal)
        .width(34)
        .height(32)
        .backgroundColor(this.isLightGlassMode ? Color.Transparent : this.getKeyBgColor())
        .border(this.isLightGlassMode ? { width: 0 } : { width: 0.5, color: this.getKeyBorderColor() })
        .borderRadius(16)
        .onClick(() => {
          this.controller.hidePanel();
        })
      }
      .width('100%')
      .height(36)
      .alignItems(VerticalAlign.Center)

      // Whisper-thin hairline divider
      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor(this.getDividerColor())
        .margin({ top: 4, bottom: 8, left: 4, right: 4 })

      // Bottom Tactile Action Row (58 vp)
      Row({ space: 8 }) {
        // 1. Move Handle (40 x 48 vp) using native SymbolGlyph for auto colorInvert
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.dot_grid_2x2'))
            .fontSize(18)
            .fontColor([this.getSecondaryIconColor()])
        }
        .width(40)
        .height(48)
        .backgroundColor(this.getKeyBgColor())
        .border({ width: 0.5, color: this.getKeyBorderColor() })
        .borderRadius(16)
        .onTouch((event: TouchEvent) => {
          this.handleDragTouch(event);
        })

        // 2. Copy quick key (48 x 48 vp)
        Button() {
          Column({ space: 2 }) {
            SymbolGlyph($r('sys.symbol.square_on_square_fill'))
              .fontSize(15)
              .fontColor([this.getPrimaryIconColor()])
            Text('复制')
              .fontSize(10)
              .fontColor(this.getSecondaryTextColor())
          }
          .justifyContent(FlexAlign.Center)
        }
        .type(ButtonType.Normal)
        .width(48)
        .height(48)
        .backgroundColor(this.getKeyBgColor())
        .border({ width: 0.5, color: this.getKeyBorderColor() })
        .borderRadius(16)
        .onClick(() => {
          this.controller.copySelection();
        })

        // 3. Paste quick key (48 x 48 vp)
        Button() {
          Column({ space: 2 }) {
            SymbolGlyph($r('sys.symbol.text_clipboard'))
              .fontSize(15)
              .fontColor([this.getPrimaryIconColor()])
            Text('粘贴')
              .fontSize(10)
              .fontColor(this.getSecondaryTextColor())
          }
          .justifyContent(FlexAlign.Center)
        }
        .type(ButtonType.Normal)
        .width(48)
        .height(48)
        .backgroundColor(this.getKeyBgColor())
        .border({ width: 0.5, color: this.getKeyBorderColor() })
        .borderRadius(16)
        .onClick(() => {
          this.controller.pasteClipboard();
        })

        Blank().layoutWeight(1)

        // 4. Hero Circular Hold-to-Talk Mic Orb (56 x 56 vp)
        Stack({ alignContent: Alignment.Center }) {
          if (this.isRecording) {
            Circle()
              .width(Math.round(56 + this.audioLevel * 12))
              .height(Math.round(56 + this.audioLevel * 12))
              .fill(this.isCancelHover ? '#33FF453A' : '#330A84FF')
          }

          Stack({ alignContent: Alignment.Center }) {
            if (this.isProcessing) {
              LoadingProgress()
                .width(24)
                .height(24)
                .color('#FFFFFF')
            } else if (this.isCancelHover) {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(24)
                .fontColor(['#FFFFFF'])
            } else {
              SymbolGlyph($r('sys.symbol.mic_fill'))
                .fontSize(25)
                .fontColor([this.getMicIconColor()])
            }
          }
          .width(56)
          .height(56)
          .borderRadius(28)
          .backgroundColor(this.getMicFillColor())
          .border({ width: 0.8, color: this.getMicBorderColor() })
          .shadow(
            this.isLightGlassMode && !this.isRecording && !this.isProcessing && !this.isCancelHover
              ? { radius: 10, color: '#26000000', offsetX: 0, offsetY: 3 }
              : { radius: 0, color: Color.Transparent }
          )
        }
        .width(60)
        .height(60)
        .onTouch((event: TouchEvent) => {
          if (event.touches.length === 0) {
            return;
          }
          const y = event.touches[0].displayY;
          if (event.type === TouchType.Down) {
            this.micStartDisplayY = y;
            this.controller.startVoice().catch(() => {});
          } else if (event.type === TouchType.Move) {
            this.controller.setCancelHover((y - this.micStartDisplayY) < -44);
          } else if (event.type === TouchType.Up) {
            this.controller.finishVoice().catch(() => {});
          } else if (event.type === TouchType.Cancel) {
            this.controller.cancelVoice().catch(() => {});
          }
        })

        Blank().layoutWeight(1)

        // 5. Huawei-style Smart Delete (58 x 48 vp)
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.delete_left'))
            .fontSize(21)
            .fontColor([this.isDeleteActive ? '#FFFFFF' : this.getPrimaryIconColor()])
        }
        .width(58)
        .height(48)
        .backgroundColor(
          this.isDeleteActive
            ? (this.isDeleteRestoring ? '#CC30D158' : '#CCFF453A')
            : this.getKeyBgColor()
        )
        .border({
          width: 0.5,
          color: this.isDeleteActive
            ? (this.isDeleteRestoring ? '#30D158' : '#FF453A')
            : this.getKeyBorderColor()
        })
        .borderRadius(16)
        .onTouch((event: TouchEvent) => {
          if (event.touches.length === 0) {
            return;
          }
          const x = event.touches[0].displayX;
          if (event.type === TouchType.Down) {
            this.delStartDisplayX = x;
            this.delSwiping = false;
            this.controller.beginSmartDelete();
          } else if (event.type === TouchType.Move) {
            const dragLeft = this.delStartDisplayX - x;
            if (!this.delSwiping && dragLeft > 12) {
              this.delSwiping = true;
            }
            if (this.delSwiping) {
              this.controller.updateSmartDelete(Math.max(0, dragLeft - 12));
            }
          } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
            this.controller.endSmartDelete(this.delSwiping);
            this.delSwiping = false;
          }
        })

        // 6. Primary Enter / Send Pill (78 x 48 vp, full capsule)
        Button() {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.return_down_left'))
              .fontSize(15)
              .fontColor(['#FFFFFF'])
            Text(this.enterLabel)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
          }
          .justifyContent(FlexAlign.Center)
        }
        .type(ButtonType.Normal)
        .width(78)
        .height(48)
        .backgroundColor(this.isLightGlassMode ? '#E6007AFF' : '#0A84FF')
        .border(
          this.isLightGlassMode
            ? { width: 0.5, color: '#4DFFFFFF' }
            : { width: 0 }
        )
        .borderRadius(24)
        .shadow(
          this.isLightGlassMode
            ? { radius: 10, color: '#40007AFF', offsetX: 0, offsetY: 2 }
            : { radius: 0, color: Color.Transparent }
        )
        .onClick(() => {
          this.controller.pressEnter();
        })
      }
      .width('100%')
      .height(58)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('100%')
  }
}

@CustomDialog
struct LiquidGlassPanelDialog {
  controller?: CustomDialogController;

  build() {
    Column() {
      AstroImePanelBody({ panelTheme: 'immersive', isLightGlassMode: true })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 12 })
  }
}

@Entry
@Component
struct KeyboardPanel {
  @StorageLink(KEY_IME_THEME) @Watch('onThemeChanged') panelTheme: string = 'immersive';

  private dialogOpened: boolean = false;

  private liquidGlassDialogController: CustomDialogController = new CustomDialogController({
    builder: LiquidGlassPanelDialog({}),
    customStyle: false,
    showInSubWindow: false,
    isModal: false,
    focusable: false,
    autoCancel: false,
    onWillDismiss: () => {},
    alignment: DialogAlignment.Center,
    width: 520,
    height: 130,
    cornerRadius: 30,
    backgroundColor: Color.Transparent,
    openAnimation: { duration: 0 },
    closeAnimation: { duration: 0 },
    systemMaterial: new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
      colorInvert: true,
      applyShadow: true,
      interactive: true,
      lightEffect: { color: Color.White }
    })
  });

  aboutToAppear(): void {
    hilog.info(0x0000, 'AstrolimeSync', 'KeyboardPanel aboutToAppear panelTheme=%{public}s', this.panelTheme);
    setTimeout(() => {
      this.syncLiquidDialog();
    }, 0);
  }

  aboutToDisappear(): void {
    if (this.dialogOpened) {
      try {
        this.liquidGlassDialogController.close();
      } catch (_) {}
      this.dialogOpened = false;
    }
  }

  private onThemeChanged(): void {
    hilog.info(0x0000, 'AstrolimeSync', 'KeyboardPanel panelTheme=%{public}s', this.panelTheme);
    this.syncLiquidDialog();
  }

  private syncLiquidDialog(): void {
    if (this.panelTheme === 'immersive') {
      if (!this.dialogOpened) {
        try {
          this.liquidGlassDialogController.open();
          this.dialogOpened = true;
        } catch (_) {}
      }
    } else if (this.dialogOpened) {
      try {
        this.liquidGlassDialogController.close();
      } catch (_) {}
      this.dialogOpened = false;
    }
  }

  build() {
    Stack() {
      if (this.panelTheme === 'immersive') {
        // LiquidGlassPanelDialog renders centered inside softKeyboard1 with native systemMaterial
      } else if (this.panelTheme === 'minimal') {
        // 3. 极简暗黑 (Solid Matte Obsidian)
        Column() {
          AstroImePanelBody({ panelTheme: 'minimal', isLightGlassMode: false })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 12 })
        .borderRadius(30)
        .backgroundColor('#FF14161B')
        .border({ width: 0.8, color: '#2EFFFFFF' })
        .shadow({
          radius: 20,
          color: '#66000000',
          offsetX: 0,
          offsetY: 8
        })
      } else {
        // 2. 深色毛玻璃 (Dark Smoked Glass)
        Column() {
          AstroImePanelBody({ panelTheme: 'frosted', isLightGlassMode: false })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 12 })
        .borderRadius(30)
        .backgroundEffect({
          radius: 48,
          saturation: 1.6,
          brightness: 0.90,
          color: '#AD141720',
          policy: BlurStyleActivePolicy.ALWAYS_ACTIVE
        })
        .border({
          width: 0.8,
          color: { top: '#55FFFFFF', left: '#38FFFFFF', right: '#22FFFFFF', bottom: '#2AFFFFFF' }
        })
        .shadow({
          radius: 24,
          color: '#60000000',
          offsetX: 0,
          offsetY: 8
        })
      }
    }
    .width('100%')
    .height('100%')
    .padding(PANEL_SHADOW_INSET_VP)
    .backgroundColor(Color.Transparent)
  }
}
