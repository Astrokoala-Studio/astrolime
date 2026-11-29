function writeAscii(view: DataView, offset: number, text: string): void {
  for (let i = 0; i < text.length; i++) {
    view.setUint8(offset + i, text.charCodeAt(i));
  }
}

export function encodePcmToWav(
  chunks: ArrayBuffer[],
  sampleRate: number,
  channels: number,
  bitsPerSample: number
): ArrayBuffer {
  let dataLength = 0;
  for (let i = 0; i < chunks.length; i++) {
    dataLength += chunks[i].byteLength;
  }

  const headerSize = 44;
  const wavBuffer = new ArrayBuffer(headerSize + dataLength);
  const view = new DataView(wavBuffer);
  const byteRate = sampleRate * channels * (bitsPerSample / 8);
  const blockAlign = channels * (bitsPerSample / 8);

  writeAscii(view, 0, 'RIFF');
  view.setUint32(4, 36 + dataLength, true);
  writeAscii(view, 8, 'WAVE');
  writeAscii(view, 12, 'fmt ');
  view.setUint32(16, 16, true); // PCM subchunk size
  view.setUint16(20, 1, true); // PCM format
  view.setUint16(22, channels, true);
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, byteRate, true);
  view.setUint16(32, blockAlign, true);
  view.setUint16(34, bitsPerSample, true);
  writeAscii(view, 36, 'data');
  view.setUint32(40, dataLength, true);

  const outBytes = new Uint8Array(wavBuffer, headerSize);
  let offset = 0;
  for (let i = 0; i < chunks.length; i++) {
    const chunkBytes = new Uint8Array(chunks[i]);
    outBytes.set(chunkBytes, offset);
    offset += chunkBytes.byteLength;
  }

  return wavBuffer;
}

export function computeRmsLevel(chunk: ArrayBuffer): number {
  const sampleCount = Math.floor(chunk.byteLength / 2);
  if (sampleCount <= 0) {
    return 0;
  }
  const view = new DataView(chunk);
  let sumSq = 0;
  const step = sampleCount > 256 ? Math.floor(sampleCount / 256) : 1;
  let counted = 0;
  for (let i = 0; i < sampleCount; i += step) {
    const sample = view.getInt16(i * 2, true) / 32768.0;
    sumSq += sample * sample;
    counted++;
  }
  if (counted === 0) {
    return 0;
  }
  const rms = Math.sqrt(sumSq / counted);
  // Boost slightly for visual responsiveness, clamp to [0, 1]
  return Math.min(1, Math.max(0, rms * 3.2));
}
