import { speechRecognizer } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';
import hilog from '@ohos.hilog';
import { VoiceCallbacks, VoiceRecognizer } from './SpeechTypes';

const DOMAIN = 0x0000;
const TAG = 'AstroCoreSpeech';

export class CoreSpeechRecognizer implements VoiceRecognizer {
  private engine?: speechRecognizer.SpeechRecognitionEngine;
  private activeSessionId: string = '';
  private sessionSeq: number = 0;
  private callbacks?: VoiceCallbacks;
  private committedText: string = '';
  private partialText: string = '';
  private cancelled: boolean = false;
  private finishing: boolean = false;
  private finishTimer: number = -1;
  private levelTimer: number = -1;
  private levelPhase: number = 0;

  async start(callbacks: VoiceCallbacks): Promise<void> {
    this.clearTimers();
    this.callbacks = callbacks;
    this.committedText = '';
    this.partialText = '';
    this.cancelled = false;
    this.finishing = false;

    try {
      await this.ensureEngine();
      if (!this.engine) {
        callbacks.onError('离线语音引擎初始化失败');
        return;
      }

      if (this.activeSessionId.length > 0) {
        try {
          this.engine.cancel(this.activeSessionId);
        } catch (_) {}
      }

      this.sessionSeq++;
      this.activeSessionId = `astro_ime_${Date.now()}_${this.sessionSeq}`;

      const startParams: speechRecognizer.StartParams = {
        sessionId: this.activeSessionId,
        audioInfo: {
          audioType: 'pcm',
          sampleRate: 16000,
          soundChannel: 1,
          sampleBit: 16
        },
        extraParams: {
          'recognitionMode': 0,
          'vadBegin': 10000,
          'vadEnd': 10000,
          'maxAudioDuration': 60000
        }
      };

      this.engine.startListening(startParams);
      this.startPulseLevel();
    } catch (err) {
      const e = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'start failed: %{public}d %{public}s', e.code ?? -1, e.message ?? '');
      this.activeSessionId = '';
      callbacks.onError(this.formatError(e));
    }
  }

  async stop(): Promise<void> {
    this.stopPulseLevel();
    if (!this.engine || this.activeSessionId.length === 0 || this.cancelled || this.finishing) {
      return;
    }
    this.finishing = true;
    const sessionId = this.activeSessionId;

    try {
      this.engine.finish(sessionId);
    } catch (err) {
      const e = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'finish failed: %{public}d %{public}s', e.code ?? -1, e.message ?? '');
      this.emitFinalAndReset();
      return;
    }

    this.finishTimer = setTimeout(() => {
      if (this.finishing && this.activeSessionId === sessionId) {
        hilog.warn(DOMAIN, TAG, 'finish timeout fallback emitting latest text');
        this.emitFinalAndReset();
      }
    }, 1500);
  }

  async cancel(): Promise<void> {
    this.clearTimers();
    this.cancelled = true;
    this.finishing = false;
    const sessionId = this.activeSessionId;
    this.activeSessionId = '';
    this.committedText = '';
    this.partialText = '';

    if (this.engine && sessionId.length > 0) {
      try {
        this.engine.cancel(sessionId);
      } catch (_) {}
    }
  }

  async destroy(): Promise<void> {
    await this.cancel();
    if (this.engine) {
      try {
        this.engine.shutdown();
      } catch (_) {}
      this.engine = undefined;
    }
  }

  private async ensureEngine(): Promise<void> {
    if (this.engine) {
      return;
    }
    const createParams: speechRecognizer.CreateEngineParams = {
      language: 'zh-CN',
      online: 1, // 1 = offline mode in @hms.ai.speechRecognizer.d.ts
      extraParams: {
        'locate': 'CN',
        'recognizerMode': 'long'
      }
    };

    const engine = await speechRecognizer.createEngine(createParams);
    const listener: speechRecognizer.RecognitionListener = {
      onStart: (sessionId: string, _eventMessage: string) => {
        if (sessionId !== this.activeSessionId || this.cancelled) {
          return;
        }
        this.callbacks?.onStart();
      },
      onEvent: (_sessionId: string, _eventCode: number, _eventMessage: string) => {},
      onResult: (sessionId: string, result: speechRecognizer.SpeechRecognitionResult) => {
        if (sessionId !== this.activeSessionId || this.cancelled) {
          return;
        }
        const chunk = (result.result ?? '').trim();
        if (result.isFinal) {
          if (chunk.length > 0) {
            this.committedText = this.committedText.length > 0 ? `${this.committedText}${chunk}` : chunk;
          }
          this.partialText = '';
        } else {
          this.partialText = chunk;
        }
        const combined = `${this.committedText}${this.partialText}`;
        if (combined.length > 0) {
          this.callbacks?.onPartial(combined);
        }
      },
      onComplete: (sessionId: string, _eventMessage: string) => {
        if (sessionId !== this.activeSessionId || this.cancelled) {
          return;
        }
        this.emitFinalAndReset();
      },
      onError: (sessionId: string, errorCode: number, errorMessage: string) => {
        hilog.error(DOMAIN, TAG, 'onError %{public}d: %{public}s', errorCode, errorMessage);
        if (sessionId !== this.activeSessionId) {
          return;
        }
        this.clearTimers();
        const wasCancelled = this.cancelled;
        this.activeSessionId = '';
        this.finishing = false;
        if (wasCancelled) {
          return;
        }
        const combined = `${this.committedText}${this.partialText}`.trim();
        if (combined.length > 0) {
          this.callbacks?.onFinal(combined);
        } else {
          this.callbacks?.onError(this.formatCode(errorCode, errorMessage));
        }
      }
    };

    engine.setListener(listener);
    this.engine = engine;
  }

  private emitFinalAndReset(): void {
    this.clearTimers();
    const text = `${this.committedText}${this.partialText}`.trim();
    this.activeSessionId = '';
    this.finishing = false;
    this.committedText = '';
    this.partialText = '';
    if (!this.cancelled) {
      this.callbacks?.onFinal(text);
    }
  }

  private startPulseLevel(): void {
    this.stopPulseLevel();
    this.levelPhase = 0;
    this.levelTimer = setInterval(() => {
      this.levelPhase += 0.45;
      const level = 0.25 + 0.35 * Math.abs(Math.sin(this.levelPhase));
      this.callbacks?.onLevel?.(level);
    }, 90);
  }

  private stopPulseLevel(): void {
    if (this.levelTimer !== -1) {
      clearInterval(this.levelTimer);
      this.levelTimer = -1;
    }
    this.callbacks?.onLevel?.(0);
  }

  private clearTimers(): void {
    this.stopPulseLevel();
    if (this.finishTimer !== -1) {
      clearTimeout(this.finishTimer);
      this.finishTimer = -1;
    }
  }

  private formatError(err: BusinessError): string {
    return this.formatCode(err.code ?? -1, err.message ?? '未知错误');
  }

  private formatCode(code: number, message: string): string {
    if (code === 1002200001) {
      return '离线语音引擎不可用，请尝试切换云端 API';
    }
    if (code === 1002200006) {
      return '语音引擎正忙，请稍后再试';
    }
    return `语音识别失败 (${code}): ${message}`;
  }
}
