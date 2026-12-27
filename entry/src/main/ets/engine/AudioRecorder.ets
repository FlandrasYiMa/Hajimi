import { audio } from '@kit.AudioKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0003;
const TAG = 'CatAudioRecorder';
const RECORD_SAMPLE_RATE = 44100;
const MAX_RECORD_MS = 15000;
const MAX_RECORD_SAMPLES = Math.round((MAX_RECORD_MS / 1000) * RECORD_SAMPLE_RATE);

export interface RecordedPcmResult {
  pcm: Int16Array;
  durationMs: number;
  waveformPreview: number[];
}

export function computeWaveformPreview(pcm: Int16Array, barCount: number = 24): number[] {
  const bars: number[] = [];
  if (pcm.length === 0) {
    for (let i = 0; i < barCount; i++) {
      bars.push(28);
    }
    return bars;
  }
  const chunkSize = Math.max(1, Math.floor(pcm.length / barCount));
  let maxPeak = 1;
  const peaks: number[] = [];
  for (let i = 0; i < barCount; i++) {
    const start = i * chunkSize;
    const end = Math.min(pcm.length, start + chunkSize);
    let peak = 0;
    for (let j = start; j < end; j += 4) {
      const absVal = Math.abs(pcm[j]);
      if (absVal > peak) {
        peak = absVal;
      }
    }
    peaks.push(peak);
    if (peak > maxPeak) {
      maxPeak = peak;
    }
  }
  for (let i = 0; i < peaks.length; i++) {
    const norm = Math.round(16 + (peaks[i] / maxPeak) * 80);
    bars.push(Math.max(14, Math.min(96, norm)));
  }
  return bars;
}

export function encodePcmToWav(pcm: Int16Array, sampleRate: number = RECORD_SAMPLE_RATE): ArrayBuffer {
  const dataBytes = pcm.length * 2;
  const wavBuf = new ArrayBuffer(44 + dataBytes);
  const view = new DataView(wavBuf);

  // 'RIFF'
  view.setUint8(0, 82);
  view.setUint8(1, 73);
  view.setUint8(2, 70);
  view.setUint8(3, 70);
  view.setUint32(4, 36 + dataBytes, true);
  // 'WAVE'
  view.setUint8(8, 87);
  view.setUint8(9, 65);
  view.setUint8(10, 86);
  view.setUint8(11, 69);
  // 'fmt '
  view.setUint8(12, 102);
  view.setUint8(13, 109);
  view.setUint8(14, 116);
  view.setUint8(15, 32);
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, 1, true);
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * 2, true);
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  // 'data'
  view.setUint8(36, 100);
  view.setUint8(37, 97);
  view.setUint8(38, 116);
  view.setUint8(39, 97);
  view.setUint32(40, dataBytes, true);

  const dst = new Int16Array(wavBuf, 44, pcm.length);
  dst.set(pcm);
  return wavBuf;
}

/**
 * 鸿蒙原生 AudioCapturer 现场录音器：
 * - 运行时动态申请 ohos.permission.MICROPHONE；
 * - 实时采集 44.1kHz 16-bit 单声道 PCM，回调音量电平与时长；
 * - 停止时自动裁除首尾静音并峰值归一化，输出可直接烘焙切片的标准猫声 PCM。
 */
export class CatAudioRecorder {
  private capturer: audio.AudioCapturer | undefined = undefined;
  private chunks: Int16Array[] = [];
  private totalSamples: number = 0;
  private isCapturing: boolean = false;
  private onProgressCb: ((durationMs: number, level: number) => void) | undefined = undefined;
  private onAutoMaxCb: (() => void) | undefined = undefined;
  private autoMaxTriggered: boolean = false;

  async requestMicPermission(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const permissions: Array<Permissions> = ['ohos.permission.MICROPHONE'];
      const result = await atManager.requestPermissionsFromUser(context, permissions);
      if (result.authResults.length > 0 && result.authResults[0] === 0) {
        return true;
      }
      return false;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Request mic permission failed: %{public}s', JSON.stringify(err));
      return false;
    }
  }

  async start(
    context: common.UIAbilityContext,
    onProgress: (durationMs: number, level: number) => void,
    onAutoMaxReached: () => void
  ): Promise<boolean> {
    if (this.isCapturing) {
      return true;
    }
    const granted = await this.requestMicPermission(context);
    if (!granted) {
      return false;
    }

    this.chunks = [];
    this.totalSamples = 0;
    this.autoMaxTriggered = false;
    this.onProgressCb = onProgress;
    this.onAutoMaxCb = onAutoMaxReached;

    const streamInfo: audio.AudioStreamInfo = {
      samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_44100,
      channels: audio.AudioChannel.CHANNEL_1,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
    };
    const capturerInfo: audio.AudioCapturerInfo = {
      source: audio.SourceType.SOURCE_TYPE_MIC,
      capturerFlags: 0
    };
    const options: audio.AudioCapturerOptions = {
      streamInfo: streamInfo,
      capturerInfo: capturerInfo
    };

    try {
      const cap = await audio.createAudioCapturer(options);
      this.capturer = cap;
      this.isCapturing = true;

      cap.on('readData', (buffer: ArrayBuffer) => {
        if (!this.isCapturing || buffer.byteLength < 2) {
          return;
        }
        const sampleLen = Math.floor(buffer.byteLength / 2);
        const copied = new Int16Array(sampleLen);
        const src = new Int16Array(buffer, 0, sampleLen);
        copied.set(src);

        let peak = 0;
        for (let i = 0; i < sampleLen; i += 4) {
          const v = Math.abs(copied[i]);
          if (v > peak) {
            peak = v;
          }
        }

        const remaining = MAX_RECORD_SAMPLES - this.totalSamples;
        if (remaining > 0) {
          if (sampleLen <= remaining) {
            this.chunks.push(copied);
            this.totalSamples += sampleLen;
          } else {
            this.chunks.push(copied.slice(0, remaining));
            this.totalSamples += remaining;
          }
        }

        const durMs = Math.round((this.totalSamples * 1000) / RECORD_SAMPLE_RATE);
        const level = Math.min(1.0, peak / 18000);
        if (this.onProgressCb !== undefined) {
          this.onProgressCb(durMs, level);
        }

        if (this.totalSamples >= MAX_RECORD_SAMPLES && !this.autoMaxTriggered) {
          this.autoMaxTriggered = true;
          if (this.onAutoMaxCb !== undefined) {
            this.onAutoMaxCb();
          }
        }
      });

      await cap.start();
      hilog.info(DOMAIN, TAG, 'AudioCapturer started');
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Start AudioCapturer failed: %{public}s', JSON.stringify(err));
      await this.cleanupCapturer();
      return false;
    }
  }

  async stopAndFinalize(): Promise<RecordedPcmResult | null> {
    this.isCapturing = false;
    await this.cleanupCapturer();

    if (this.totalSamples < 4410) {
      this.chunks = [];
      this.totalSamples = 0;
      return null;
    }

    // 合并采集分块
    const merged = new Int16Array(this.totalSamples);
    let offset = 0;
    for (let i = 0; i < this.chunks.length; i++) {
      merged.set(this.chunks[i], offset);
      offset += this.chunks[i].length;
    }
    this.chunks = [];
    this.totalSamples = 0;

    // 计算全局峰值并自动裁除首尾静音（保留 45ms 自然呼吸边）
    let maxAbs = 0;
    for (let i = 0; i < merged.length; i++) {
      const a = Math.abs(merged[i]);
      if (a > maxAbs) {
        maxAbs = a;
      }
    }
    if (maxAbs < 120) {
      return null;
    }

    const silenceThresh = Math.max(240, Math.round(maxAbs * 0.045));
    let trimStart = 0;
    while (trimStart < merged.length - 1 && Math.abs(merged[trimStart]) < silenceThresh) {
      trimStart += 1;
    }
    let trimEnd = merged.length - 1;
    while (trimEnd > trimStart && Math.abs(merged[trimEnd]) < silenceThresh) {
      trimEnd -= 1;
    }

    const padSamples = Math.round(RECORD_SAMPLE_RATE * 0.045);
    const s0 = Math.max(0, trimStart - padSamples);
    const s1 = Math.min(merged.length, trimEnd + padSamples);
    const cleanLen = s1 - s0;
    const trimmed = cleanLen >= 4410 ? merged.slice(s0, s1) : merged;

    // 峰值归一化至 88% 满度，确保录音音量与内置猫声一致响亮
    const gain = Math.min(8.0, 28800 / maxAbs);
    const normalized = new Int16Array(trimmed.length);
    for (let i = 0; i < trimmed.length; i++) {
      const scaled = Math.round(trimmed[i] * gain);
      normalized[i] = Math.max(-32767, Math.min(32767, scaled));
    }

    return {
      pcm: normalized,
      durationMs: Math.round((normalized.length * 1000) / RECORD_SAMPLE_RATE),
      waveformPreview: computeWaveformPreview(normalized, 24)
    };
  }

  async cancel(): Promise<void> {
    this.isCapturing = false;
    this.chunks = [];
    this.totalSamples = 0;
    await this.cleanupCapturer();
  }

  private async cleanupCapturer(): Promise<void> {
    const cap = this.capturer;
    this.capturer = undefined;
    if (cap !== undefined) {
      try {
        await cap.stop();
      } catch (_e) {
        // 忽略重复停止异常
      }
      try {
        await cap.release();
      } catch (_e) {
        // 忽略释放异常
      }
    }
  }
}
