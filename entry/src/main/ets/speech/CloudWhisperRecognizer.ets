import { audio } from '@kit.AudioKit';
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import hilog from '@ohos.hilog';
import { ImeSettings } from '../common/SettingsStore';
import { VoiceCallbacks, VoiceRecognizer } from './SpeechTypes';
import { computeRmsLevel, encodePcmToWav } from './WavEncoder';

const DOMAIN = 0x0000;
const TAG = 'AstroCloudWhisper';
const MAX_RECORD_MS = 60000;

interface WhisperJsonResponse {
  text?: string;
  error?: WhisperErrorBody;
}

interface WhisperErrorBody {
  message?: string;
}

export class CloudWhisperRecognizer implements VoiceRecognizer {
  private settings: ImeSettings;
  private capturer?: audio.AudioCapturer;
  private chunks: ArrayBuffer[] = [];
  private callbacks?: VoiceCallbacks;
  private recording: boolean = false;
  private cancelled: boolean = false;
  private maxTimer: number = -1;

  constructor(settings: ImeSettings) {
    this.settings = settings;
  }

  updateSettings(settings: ImeSettings): void {
    this.settings = settings;
  }

  async start(callbacks: VoiceCallbacks): Promise<void> {
    await this.cleanupCapturer();
    this.callbacks = callbacks;
    this.chunks = [];
    this.cancelled = false;
    this.recording = false;

    const endpoint = this.settings.cloudEndpoint.trim();
    if (endpoint.length === 0) {
      callbacks.onError('请先在设置中填写云端 ASR 接口地址');
      return;
    }

    try {
      const capturer = await this.createCapturer();
      this.capturer = capturer;

      capturer.on('readData', (buffer: ArrayBuffer) => {
        if (!this.recording || this.cancelled) {
          return;
        }
        const copy = buffer.slice(0);
        this.chunks.push(copy);
        this.callbacks?.onLevel?.(computeRmsLevel(copy));
      });

      await capturer.start();
      this.recording = true;
      callbacks.onStart();

      this.maxTimer = setTimeout(() => {
        if (this.recording) {
          this.stop().catch(() => {});
        }
      }, MAX_RECORD_MS);
    } catch (err) {
      const e = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'start capture failed: %{public}d %{public}s', e.code ?? -1, e.message ?? '');
      await this.cleanupCapturer();
      callbacks.onError(`麦克风采集失败 (${e.code ?? -1}): ${e.message ?? '请检查权限或完整体验模式'}`);
    }
  }

  async stop(): Promise<void> {
    if (!this.recording) {
      return;
    }
    this.recording = false;
    this.clearMaxTimer();
    this.callbacks?.onLevel?.(0);

    const captured = this.chunks.slice();
    this.chunks = [];
    await this.cleanupCapturer();

    if (this.cancelled) {
      return;
    }

    let totalBytes = 0;
    for (let i = 0; i < captured.length; i++) {
      totalBytes += captured[i].byteLength;
    }
    if (totalBytes < 1600) {
      this.callbacks?.onFinal('');
      return;
    }

    const wavBuffer = encodePcmToWav(captured, 16000, 1, 16);
    await this.uploadWav(wavBuffer);
  }

  async cancel(): Promise<void> {
    this.cancelled = true;
    this.recording = false;
    this.clearMaxTimer();
    this.chunks = [];
    this.callbacks?.onLevel?.(0);
    await this.cleanupCapturer();
  }

  async destroy(): Promise<void> {
    await this.cancel();
  }

  private async createCapturer(): Promise<audio.AudioCapturer> {
    const streamInfo: audio.AudioStreamInfo = {
      samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
      channels: audio.AudioChannel.CHANNEL_1,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
    };
    try {
      return await audio.createAudioCapturer({
        streamInfo: streamInfo,
        capturerInfo: {
          source: audio.SourceType.SOURCE_TYPE_VOICE_RECOGNITION,
          capturerFlags: 0
        }
      });
    } catch (_) {
      return await audio.createAudioCapturer({
        streamInfo: streamInfo,
        capturerInfo: {
          source: audio.SourceType.SOURCE_TYPE_MIC,
          capturerFlags: 0
        }
      });
    }
  }

  private async cleanupCapturer(): Promise<void> {
    if (!this.capturer) {
      return;
    }
    const cap = this.capturer;
    this.capturer = undefined;
    try {
      await cap.stop();
    } catch (_) {}
    try {
      await cap.release();
    } catch (_) {}
  }

  private clearMaxTimer(): void {
    if (this.maxTimer !== -1) {
      clearTimeout(this.maxTimer);
      this.maxTimer = -1;
    }
  }

  private async uploadWav(wavBuffer: ArrayBuffer): Promise<void> {
    const client = http.createHttp();
    try {
      const formList: Array<http.MultiFormData> = [
        {
          name: 'file',
          contentType: 'audio/wav',
          remoteFileName: 'audio.wav',
          data: wavBuffer
        },
        {
          name: 'model',
          contentType: 'text/plain',
          data: this.settings.cloudModel.trim() || 'whisper-1'
        }
      ];

      const lang = this.settings.cloudLanguage.trim();
      if (lang.length > 0) {
        formList.push({
          name: 'language',
          contentType: 'text/plain',
          data: lang
        });
      }
      const prompt = this.settings.cloudPrompt.trim();
      if (prompt.length > 0) {
        formList.push({
          name: 'prompt',
          contentType: 'text/plain',
          data: prompt
        });
      }

      const headers: Record<string, string> = {
        'Content-Type': 'multipart/form-data'
      };
      const apiKey = this.settings.cloudApiKey.trim();
      if (apiKey.length > 0) {
        headers['Authorization'] = `Bearer ${apiKey}`;
      }

      const response = await client.request(this.settings.cloudEndpoint.trim(), {
        method: http.RequestMethod.POST,
        header: headers,
        multiFormDataList: formList,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 45000
      });

      if (this.cancelled) {
        return;
      }

      const bodyText = typeof response.result === 'string'
        ? response.result
        : JSON.stringify(response.result ?? '');

      if (response.responseCode < 200 || response.responseCode >= 300) {
        let msg = `云端识别错误 HTTP ${response.responseCode}`;
        try {
          const errJson = JSON.parse(bodyText) as WhisperJsonResponse;
          if (errJson.error?.message) {
            msg = `${msg}: ${errJson.error.message}`;
          }
        } catch (_) {}
        this.callbacks?.onError(msg);
        return;
      }

      let parsedText = '';
      try {
        const parsed = JSON.parse(bodyText) as WhisperJsonResponse;
        parsedText = (parsed.text ?? '').trim();
      } catch (_) {
        parsedText = bodyText.trim();
      }

      this.callbacks?.onFinal(parsedText);
    } catch (err) {
      const e = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'upload failed: %{public}d %{public}s', e.code ?? -1, e.message ?? '');
      if (!this.cancelled) {
        this.callbacks?.onError(`网络请求失败 (${e.code ?? -1}): ${e.message ?? ''}`);
      }
    } finally {
      client.destroy();
    }
  }
}
