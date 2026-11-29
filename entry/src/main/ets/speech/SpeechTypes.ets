export interface VoiceCallbacks {
  onStart: () => void;
  onPartial: (text: string) => void;
  onFinal: (text: string) => void;
  onError: (message: string) => void;
  onLevel?: (level: number) => void;
}

export interface VoiceRecognizer {
  start(callbacks: VoiceCallbacks): Promise<void>;
  stop(): Promise<void>;
  cancel(): Promise<void>;
  destroy(): Promise<void>;
}
