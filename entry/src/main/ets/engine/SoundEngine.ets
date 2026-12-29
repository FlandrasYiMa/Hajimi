import { audio } from '@kit.AudioKit';
import { media } from '@kit.MediaKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AppSettingsState,
  ComboPlaybackState,
  ComboStep,
  PersistedCustomAsset,
  PersistedSegmentPatch,
  PersistedStageConfig,
  SoundAssetItem,
  StageGesturePreset,
  StageStatusState
} from '../model/SoundModels';
import { createDefaultSoundAssets, createDefaultStagePresets } from '../data/DefaultSoundLibrary';
import { HapticFeedback } from './HapticFeedback';
import { CatAudioRecorder, computeWaveformPreview, encodePcmToWav } from './AudioRecorder';

const DOMAIN = 0x0002;
const TAG = 'NativeSoundPoolEngine';
const BASE_SAMPLE_RATE = 44100;
const BAR_COUNT = 10;
const MAX_SOUNDPOOL_PCM_BYTES = 860000; // 安全低于 SoundPool 1MB 解码上限
const PREF_STORE_NAME = 'hajimi_sound_prefs';
const KEY_SEGMENT_PATCHES = 'segment_patches_v1';
const KEY_STAGE_CONFIG = 'stage_config_v1';
const KEY_CUSTOM_ASSETS = 'custom_assets_v1';

export type StageGestureSlot = 'tap' | 'attack' | 'loop' | 'release';

interface BakedWavResult {
  buffer: ArrayBuffer;
  effectiveMs: number;
}

export interface ISoundPlaybackEngine {
  readonly soundAssets: SoundAssetItem[];
  readonly stageState: StageStatusState;
  readonly comboState: ComboPlaybackState;
  readonly settingsState: AppSettingsState;

  init(context: common.Context): Promise<void>;
  release(): Promise<void>;
  findAsset(soundId: string): SoundAssetItem | undefined;
  setHoldLoopSound(soundId: string): void;
  setStageSlotSound(slot: StageGestureSlot, soundId: string): void;
  applyStagePreset(preset: StageGesturePreset): void;
  saveCurrentAsStagePreset(): string;
  deleteCustomStagePreset(presetId: string): void;
  playStageTap(): void;
  applyAssetSegmentChange(asset: SoundAssetItem): Promise<void>;
  onPlaybackRateChanged(): void;
  saveSegmentPatches(): void;
  resetAllSegmentsToDefault(): Promise<void>;
  resetStageConfigToDefault(): void;
  importLocalAudio(context: common.UIAbilityContext): Promise<string>;
  startRecording(context: common.UIAbilityContext): Promise<boolean>;
  stopRecordingAndSave(): Promise<string>;
  cancelRecording(): Promise<void>;
  deleteCustomAsset(assetId: string): Promise<boolean>;
  clearBakedCache(): Promise<number>;
  refreshStorageStats(): void;
  previewSegmentLoop(asset: SoundAssetItem): Promise<void>;
  playPadOnce(asset: SoundAssetItem): void;
  startHoldLaoWu(): void;
  releaseHoldLaoWu(cancelled: boolean): void;
  startHoldPad(asset: SoundAssetItem): void;
  releaseHoldPad(asset: SoundAssetItem, cancelled: boolean): void;
  playCombo(steps: ComboStep[], loopCombo: boolean): void;
  stopAll(): void;
}

function createIdleBars(): number[] {
  const arr: number[] = [];
  for (let i = 0; i < BAR_COUNT; i++) {
    arr.push(12 + (i % 3) * 3);
  }
  return arr;
}

function parseWavToInt16(rawBytes: Uint8Array): Int16Array {
  if (rawBytes.byteLength < 44) {
    return new Int16Array(0);
  }
  const view = new DataView(rawBytes.buffer, rawBytes.byteOffset, rawBytes.byteLength);
  let channels = 1;
  let sampleRate = BASE_SAMPLE_RATE;
  let bitsPerSample = 16;
  let dataStart = -1;
  let dataSize = 0;

  let offset = 12;
  while (offset + 8 <= rawBytes.byteLength) {
    const c0 = view.getUint8(offset);
    const c1 = view.getUint8(offset + 1);
    const c2 = view.getUint8(offset + 2);
    const c3 = view.getUint8(offset + 3);
    const chunkSize = view.getUint32(offset + 4, true);

    // 'fmt '
    if (c0 === 102 && c1 === 109 && c2 === 116 && c3 === 32 && offset + 24 <= rawBytes.byteLength) {
      channels = Math.max(1, view.getUint16(offset + 10, true));
      sampleRate = Math.max(8000, view.getUint32(offset + 12, true));
      bitsPerSample = view.getUint16(offset + 22, true);
    }
    // 'data'
    if (c0 === 100 && c1 === 97 && c2 === 116 && c3 === 97) {
      dataStart = offset + 8;
      dataSize = Math.min(chunkSize, rawBytes.byteLength - dataStart);
      break;
    }
    offset += 8 + chunkSize + (chunkSize % 2);
  }

  if (dataStart < 0) {
    dataStart = 44;
    dataSize = rawBytes.byteLength - 44;
  }
  if (bitsPerSample !== 16 || dataSize < 2) {
    return new Int16Array(0);
  }

  const totalFrames = Math.floor(dataSize / (2 * channels));
  if (totalFrames <= 0) {
    return new Int16Array(0);
  }

  // 下混为单声道 Int16Array
  const mono = new Int16Array(totalFrames);
  if (channels === 1) {
    const copied = rawBytes.slice(dataStart, dataStart + totalFrames * 2);
    mono.set(new Int16Array(copied.buffer));
  } else {
    for (let f = 0; f < totalFrames; f++) {
      const base = dataStart + f * channels * 2;
      let sum = 0;
      for (let ch = 0; ch < channels; ch++) {
        sum += view.getInt16(base + ch * 2, true);
      }
      mono[f] = Math.round(sum / channels);
    }
  }

  // 若外部导入 WAV 采样率非 44100Hz，自动线性重采样至 44100Hz 供烘焙器统一精准切片
  if (sampleRate === BASE_SAMPLE_RATE) {
    return mono;
  }
  const targetLen = Math.max(441, Math.round((mono.length * BASE_SAMPLE_RATE) / sampleRate));
  const resampled = new Int16Array(targetLen);
  const step = (mono.length - 1) / Math.max(1, targetLen - 1);
  for (let i = 0; i < targetLen; i++) {
    const pos = i * step;
    const idx = pos | 0;
    const nextIdx = idx + 1 < mono.length ? idx + 1 : idx;
    const frac = pos - idx;
    resampled[i] = Math.round(mono[idx] + (mono[nextIdx] - mono[idx]) * frac);
  }
  return resampled;
}

/**
 * 离线 WAV 烘焙器（耗时 < 2ms）：
 * 1. 按用户 startMs / endMs 精准裁剪；
 * 2. 若为循环模式，在头尾做等权重 Crossfade 交叉淡化，生成物理零缝隙循环 WAV；
 * 3. 若为单发模式，头尾各做 12ms 柔和淡入淡出消除爆音；
 * 4. 若倍速 != 1.0x，离线高质量线性重采样，并在超过 860KB 时自动降为 22050Hz 确保 SoundPool 零报错。
 */
function bakeWavBuffer(
  rawPcm: Int16Array,
  startMs: number,
  endMs: number,
  crossfadeMs: number,
  forLoop: boolean,
  rate: number
): BakedWavResult {
  const totalSamples = rawPcm.length;
  const s0 = Math.max(0, Math.min(totalSamples - 441, Math.round((startMs / 1000) * BASE_SAMPLE_RATE)));
  const s1 = Math.max(s0 + 441, Math.min(totalSamples, Math.round((endMs / 1000) * BASE_SAMPLE_RATE)));
  let sliceLen = s1 - s0;

  // 1. 提取切片并应用循环 Crossfade 或单发淡入淡出
  let processed: Int16Array;
  if (forLoop) {
    const cfSamples = Math.min(
      Math.floor(sliceLen / 3),
      Math.max(0, Math.round((crossfadeMs / 1000) * BASE_SAMPLE_RATE))
    );
    const outLen = Math.max(441, sliceLen - cfSamples);
    processed = new Int16Array(outLen);
    for (let i = 0; i < outLen; i++) {
      processed[i] = rawPcm[s0 + i];
    }
    // 把末尾 cfSamples 线性淡出叠加到开头 cfSamples（淡入），实现首尾零接缝无缝循环
    if (cfSamples > 0) {
      for (let k = 0; k < cfSamples; k++) {
        const t = k / cfSamples;
        const headVal = rawPcm[s0 + k];
        const tailVal = rawPcm[s0 + outLen + k];
        const mixed = Math.round(headVal * t + tailVal * (1 - t));
        processed[k] = Math.max(-32767, Math.min(32767, mixed));
      }
    }
  } else {
    processed = new Int16Array(sliceLen);
    for (let i = 0; i < sliceLen; i++) {
      processed[i] = rawPcm[s0 + i];
    }
    const fadeLen = Math.min(Math.floor(sliceLen / 6), Math.round(BASE_SAMPLE_RATE * 0.012));
    for (let k = 0; k < fadeLen; k++) {
      const ratio = k / fadeLen;
      processed[k] = Math.round(processed[k] * ratio);
      const tailIdx = sliceLen - 1 - k;
      processed[tailIdx] = Math.round(processed[tailIdx] * ratio);
    }
  }

  // 2. 离线按倍速重采样 + 体积安全守卫（低于 SoundPool 1MB 限制）
  const safeRate = Math.max(0.5, Math.min(2.0, rate));
  let targetSampleRate = BASE_SAMPLE_RATE;
  let targetLen = Math.max(441, Math.round(processed.length / safeRate));

  if (targetLen * 2 > MAX_SOUNDPOOL_PCM_BYTES) {
    targetSampleRate = 22050;
    targetLen = Math.max(220, Math.round(targetLen / 2));
  }

  let finalPcm: Int16Array;
  if (Math.abs(safeRate - 1.0) < 0.02 && targetSampleRate === BASE_SAMPLE_RATE) {
    finalPcm = processed;
  } else {
    finalPcm = new Int16Array(targetLen);
    const srcLen = processed.length;
    const step = (srcLen - 1) / Math.max(1, targetLen - 1);
    for (let i = 0; i < targetLen; i++) {
      const pos = i * step;
      const idx = pos | 0;
      const nextIdx = idx + 1 < srcLen ? idx + 1 : idx;
      const frac = pos - idx;
      finalPcm[i] = Math.round(processed[idx] + (processed[nextIdx] - processed[idx]) * frac);
    }
  }

  // 3. 封装标准 44 字节 RIFF/WAVE 文件头
  const dataBytes = finalPcm.length * 2;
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
  view.setUint16(20, 1, true); // PCM
  view.setUint16(22, 1, true); // Mono
  view.setUint32(24, targetSampleRate, true);
  view.setUint32(28, targetSampleRate * 2, true);
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  // 'data'
  view.setUint8(36, 100);
  view.setUint8(37, 97);
  view.setUint8(38, 116);
  view.setUint8(39, 97);
  view.setUint32(40, dataBytes, true);

  const dstSamples = new Int16Array(wavBuf, 44, finalPcm.length);
  dstSamples.set(finalPcm);

  return {
    buffer: wavBuf,
    effectiveMs: Math.round((finalPcm.length * 1000) / targetSampleRate)
  };
}

/**
 * 鸿蒙原生 C++ SoundPool + 离线 WAV 烘焙切片音频引擎：
 * - 播放完全运行在系统 Native 音频服务线程，100% 脱离 ArkTS 主线程，彻底杜绝卡顿与电子音！
 * - 严格基于 loadComplete 同步映射 soundId，严格追踪 streamId，彻底杜绝串音与错放！
 * - 分段参数与倍速变更时离线烘焙新 WAV 并热替换到 SoundPool，实时实装且持久化保存！
 */
export class NativeSoundPoolEngine implements ISoundPlaybackEngine {
  public readonly soundAssets: SoundAssetItem[] = createDefaultSoundAssets();
  public readonly stageState: StageStatusState = new StageStatusState();
  public readonly comboState: ComboPlaybackState = new ComboPlaybackState();
  public readonly settingsState: AppSettingsState = new AppSettingsState();

  private rawPcmBank: Map<string, Int16Array> = new Map<string, Int16Array>();
  private assetMap: Map<string, SoundAssetItem> = new Map<string, SoundAssetItem>();
  private soundIdMap: Map<string, number> = new Map<string, number>();
  private bakedPathMap: Map<string, string> = new Map<string, string>();
  private bakedDurMsMap: Map<string, number> = new Map<string, number>();
  private loadResolvers: Map<number, () => void> = new Map<number, () => void>();
  private alreadyLoadedIds: Set<number> = new Set<number>();

  private activeStreamIds: Set<number> = new Set<number>();
  private holdStreamIds: Set<number> = new Set<number>();

  private soundPool: media.SoundPool | undefined = undefined;
  private hostContext: common.Context | undefined = undefined;
  private prefStore: preferences.Preferences | undefined = undefined;
  private bakeSerial: number = 1;
  private isInitializing: boolean = false;
  private initPromise: Promise<void> | undefined = undefined;
  private poolReadyPromise: Promise<void> | undefined = undefined;
  private resolvePoolReady: (() => void) | undefined = undefined;
  private assetLoadingPromises: Map<string, Promise<boolean>> = new Map<string, Promise<boolean>>();
  private playbackEpoch: number = 0;
  private holdSessionId: number = 0;
  private rateRebakeTimer: number = -1;
  private isRebakingRate: boolean = false;
  private recorder: CatAudioRecorder = new CatAudioRecorder();

  private holdAttackTimer: number = -1;
  private holdPulseInterval: number = -1;
  private oneshotResetTimer: number = -1;
  private meterAnimTimer: number = -1;
  private comboTimer: number = -1;
  private comboSessionId: number = 0;
  private activePadHold: SoundAssetItem | null = null;

  constructor() {
    for (let i = 0; i < this.soundAssets.length; i++) {
      this.assetMap.set(this.soundAssets[i].id, this.soundAssets[i]);
    }
    this.stageState.stagePresets = createDefaultStagePresets();
  }

  findAsset(soundId: string): SoundAssetItem | undefined {
    return this.assetMap.get(soundId);
  }

  async init(context: common.Context): Promise<void> {
    if (this.stageState.engineReady) {
      return;
    }
    if (this.initPromise !== undefined) {
      return this.initPromise;
    }
    this.isInitializing = true;
    this.hostContext = context;
    this.poolReadyPromise = new Promise<void>((resolve) => {
      this.resolvePoolReady = resolve;
    });

    this.initPromise = this.runInitPipeline(context);
    return this.initPromise;
  }

  private buildPriorityAssetOrder(): SoundAssetItem[] {
    const priorityIds: string[] = [
      this.stageState.tapSoundId,
      this.stageState.holdAttackSoundId,
      this.stageState.holdLoopSoundId,
      this.stageState.holdReleaseSoundId,
      'hiss_pure_burst',
      'wao_laowu_attack',
      'neige_loop'
    ];
    const seen: Set<string> = new Set<string>();
    const ordered: SoundAssetItem[] = [];

    for (let i = 0; i < priorityIds.length; i++) {
      const id = priorityIds[i];
      if (id.length > 0 && !seen.has(id)) {
        const asset = this.assetMap.get(id);
        if (asset !== undefined) {
          seen.add(id);
          ordered.push(asset);
        }
      }
    }
    for (let i = 0; i < this.soundAssets.length; i++) {
      const asset = this.soundAssets[i];
      if (!seen.has(asset.id)) {
        seen.add(asset.id);
        ordered.push(asset);
      }
    }
    return ordered;
  }

  private async loadRawPcmForAsset(context: common.Context, asset: SoundAssetItem): Promise<void> {
    if (this.rawPcmBank.has(asset.id) || asset.isDirectEncoded) {
      return;
    }
    try {
      if (asset.isUserCustom && asset.customFilePath.length > 0) {
        const stat = fileIo.statSync(asset.customFilePath);
        const f = fileIo.openSync(asset.customFilePath, fileIo.OpenMode.READ_ONLY);
        try {
          const buf = new ArrayBuffer(stat.size);
          fileIo.readSync(f.fd, buf);
          const pcm = parseWavToInt16(new Uint8Array(buf));
          if (pcm.length > 0) {
            this.rawPcmBank.set(asset.id, pcm);
          }
        } finally {
          fileIo.closeSync(f.fd);
        }
        return;
      }
      const bytes = await context.resourceManager.getRawFileContent(`sounds/${asset.segmentFile}`);
      const pcm = parseWavToInt16(bytes);
      if (pcm.length > 0) {
        this.rawPcmBank.set(asset.id, pcm);
      }
    } catch (fileErr) {
      hilog.warn(DOMAIN, TAG, 'Read rawfile failed %{public}s: %{public}s', asset.segmentFile, JSON.stringify(fileErr));
    }
  }

  private async runInitPipeline(context: common.Context): Promise<void> {
    try {
      // 1. 并行恢复持久化配置与创建 Native C++ SoundPool，缩短冷启动阻塞路径
      const rendererInfo: audio.AudioRendererInfo = {
        usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
        rendererFlags: 0
      };
      const poolPromise = media.createSoundPool(8, rendererInfo);
      await this.loadPersistedPatches(context);
      const pool = await poolPromise;

      pool.on('loadComplete', (loadedSoundId: number) => {
        const resolver = this.loadResolvers.get(loadedSoundId);
        if (resolver !== undefined) {
          this.loadResolvers.delete(loadedSoundId);
          resolver();
        } else {
          this.alreadyLoadedIds.add(loadedSoundId);
        }
      });
      pool.on('playFinishedWithStreamId', (streamId: number) => {
        this.activeStreamIds.delete(streamId);
        this.holdStreamIds.delete(streamId);
        if (this.activeStreamIds.size === 0 && !this.stageState.isHolding && !this.comboState.isPlaying) {
          this.stopMeterAnimation();
        }
      });
      pool.on('error', (err) => {
        hilog.error(DOMAIN, TAG, 'SoundPool error: %{public}s', JSON.stringify(err));
      });
      this.soundPool = pool;
      if (this.resolvePoolReady !== undefined) {
        this.resolvePoolReady();
        this.resolvePoolReady = undefined;
      }

      // 2. 优先并发加载主舞台轻点/长按绑定的首屏核心音源（<60ms 首音就绪），再加载其余音库
      const orderedAssets = this.buildPriorityAssetOrder();
      const fastBatchCount = Math.min(4, orderedAssets.length);
      const fastReadTasks: Promise<void>[] = [];
      for (let i = 0; i < fastBatchCount; i++) {
        fastReadTasks.push(this.loadRawPcmForAsset(context, orderedAssets[i]));
      }
      await Promise.all(fastReadTasks);

      let readyCount = 0;
      for (let i = 0; i < fastBatchCount; i++) {
        const ok = await this.ensureAssetLoaded(orderedAssets[i].id);
        if (ok) {
          readyCount += 1;
          this.stageState.loadedAssetCount = readyCount;
        }
      }

      // 3. 后台补齐剩余音源（不阻塞用户已经可以秒播的首屏核心音）
      const restReadTasks: Promise<void>[] = [];
      for (let i = fastBatchCount; i < orderedAssets.length; i++) {
        restReadTasks.push(this.loadRawPcmForAsset(context, orderedAssets[i]));
      }
      await Promise.all(restReadTasks);

      for (let i = fastBatchCount; i < orderedAssets.length; i++) {
        const ok = await this.ensureAssetLoaded(orderedAssets[i].id);
        if (ok) {
          readyCount += 1;
          this.stageState.loadedAssetCount = readyCount;
        }
      }

      this.stageState.loadedAssetCount = readyCount;
      this.stageState.engineReady = true;
      this.refreshStorageStats();
      if (this.stageState.mood === 'idle') {
        this.stageState.activeTitle = `已就绪 · ${readyCount} 段真猫原声`;
        this.stageState.bubbleText = '轻点哈气 · 长按蓄力';
      }
      hilog.info(DOMAIN, TAG, 'SoundPool ready with %{public}d baked assets', readyCount);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Init SoundPool failed: %{public}s', JSON.stringify(err));
      this.stageState.activeTitle = '音频初始化失败';
      if (this.resolvePoolReady !== undefined) {
        this.resolvePoolReady();
        this.resolvePoolReady = undefined;
      }
    } finally {
      this.isInitializing = false;
      this.initPromise = undefined;
    }
  }

  /**
   * 按需保证指定音源已读取、烘焙并完成 SoundPool Native 解码（防重复并发加载）
   */
  private async ensureAssetLoaded(assetId: string): Promise<boolean> {
    if (this.soundIdMap.has(assetId)) {
      return true;
    }
    const existingTask = this.assetLoadingPromises.get(assetId);
    if (existingTask !== undefined) {
      return existingTask;
    }
    const asset = this.assetMap.get(assetId);
    if (asset === undefined) {
      return false;
    }

    const task: Promise<boolean> = (async () => {
      if (this.soundPool === undefined && this.poolReadyPromise !== undefined) {
        await this.poolReadyPromise;
      }
      if (this.soundPool === undefined || this.hostContext === undefined) {
        return false;
      }
      if (!this.rawPcmBank.has(asset.id)) {
        await this.loadRawPcmForAsset(this.hostContext, asset);
      }
      if (this.soundIdMap.has(asset.id)) {
        return true;
      }
      return await this.bakeAndLoadAsset(asset);
    })();

    this.assetLoadingPromises.set(assetId, task);
    try {
      return await task;
    } finally {
      this.assetLoadingPromises.delete(assetId);
    }
  }

  private async bakeAndLoadAsset(asset: SoundAssetItem, forceLoop?: boolean): Promise<boolean> {
    if (this.soundPool === undefined || this.hostContext === undefined) {
      return false;
    }

    // 非 WAV 外部导入压缩音频（MP3/M4A/AAC/OGG）：直接交给系统 SoundPool 原生解码加载
    if (asset.isDirectEncoded && asset.customFilePath.length > 0) {
      const pool: media.SoundPool = this.soundPool;
      try {
        const directFile: fileIo.File = await fileIo.open(asset.customFilePath, fileIo.OpenMode.READ_ONLY);
        let newSoundId: number;
        try {
          const stat: fileIo.Stat = await fileIo.stat(directFile.fd);
          if (this.soundPool !== pool || !this.assetMap.has(asset.id)) {
            return false;
          }
          newSoundId = await pool.load(directFile.fd, 0, stat.size);
          await this.waitForLoadComplete(newSoundId, 2500);
        } finally {
          await fileIo.close(directFile.fd);
        }

        if (this.soundPool !== pool) {
          return false;
        }
        if (!this.assetMap.has(asset.id)) {
          pool.unload(newSoundId).catch(() => {});
          return false;
        }

        const oldSoundId = this.soundIdMap.get(asset.id);
        this.soundIdMap.set(asset.id, newSoundId);
        this.bakedDurMsMap.set(asset.id, asset.effectiveDurationMs);
        if (oldSoundId !== undefined && oldSoundId !== newSoundId) {
          pool.unload(oldSoundId).catch(() => {});
        }
        return true;
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'Direct load %{public}s failed: %{public}s', asset.id, JSON.stringify(err));
        return false;
      }
    }

    const rawPcm = this.rawPcmBank.get(asset.id);
    if (!rawPcm || rawPcm.length === 0) {
      return false;
    }

    const forLoop = forceLoop !== undefined ? forceLoop : (asset.mode === 'hold_loop');
    const baked = bakeWavBuffer(
      rawPcm,
      asset.startMs,
      asset.endMs,
      asset.crossfadeMs,
      forLoop,
      this.settingsState.playbackRate
    );

    this.bakeSerial += 1;
    const newPath = `${this.hostContext.cacheDir}/sp_${asset.id}_${this.bakeSerial}.wav`;

    let writeFile: fileIo.File | undefined = undefined;
    let readFile: fileIo.File | undefined = undefined;
    try {
      writeFile = fileIo.openSync(
        newPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      fileIo.writeSync(writeFile.fd, baked.buffer);
      fileIo.closeSync(writeFile.fd);
      writeFile = undefined;

      readFile = fileIo.openSync(newPath, fileIo.OpenMode.READ_ONLY);
      const stat = fileIo.statSync(newPath);

      const newSoundId = await this.soundPool.load(readFile.fd, 0, stat.size);

      // 等待系统 Native 解码完成（loadComplete）后再关闭 fd 并替换映射
      await this.waitForLoadComplete(newSoundId, 2000);
      fileIo.closeSync(readFile.fd);
      readFile = undefined;

      const oldSoundId = this.soundIdMap.get(asset.id);
      const oldPath = this.bakedPathMap.get(asset.id);
      this.soundIdMap.set(asset.id, newSoundId);
      this.bakedPathMap.set(asset.id, newPath);
      this.bakedDurMsMap.set(asset.id, baked.effectiveMs);

      if (oldSoundId !== undefined && oldSoundId !== newSoundId) {
        this.soundPool.unload(oldSoundId).catch(() => {});
      }
      if (oldPath !== undefined && oldPath !== newPath) {
        try {
          fileIo.unlinkSync(oldPath);
        } catch (_e) {
          // 忽略旧临时文件清理异常
        }
      }
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Bake/Load %{public}s failed: %{public}s', asset.id, JSON.stringify(err));
      if (writeFile !== undefined) {
        try { fileIo.closeSync(writeFile.fd); } catch (_e) {}
      }
      if (readFile !== undefined) {
        try { fileIo.closeSync(readFile.fd); } catch (_e) {}
      }
      return false;
    }
  }

  private waitForLoadComplete(soundId: number, timeoutMs: number): Promise<void> {
    if (this.alreadyLoadedIds.has(soundId)) {
      this.alreadyLoadedIds.delete(soundId);
      return Promise.resolve();
    }
    return new Promise<void>((resolve) => {
      const timer = setTimeout(() => {
        this.loadResolvers.delete(soundId);
        resolve();
      }, timeoutMs);
      this.loadResolvers.set(soundId, () => {
        clearTimeout(timer);
        resolve();
      });
    });
  }

  private async loadPersistedPatches(context: common.Context): Promise<void> {
    try {
      this.prefStore = await preferences.getPreferences(context, PREF_STORE_NAME);

      // 0. 优先恢复用户导入与现场录制的自建音源（确保后续切点与舞台绑定可命中自建音源 ID）
      const rawCustom = await this.prefStore.get(KEY_CUSTOM_ASSETS, '');
      let customLoaded = 0;
      if (typeof rawCustom === 'string' && rawCustom.length > 2) {
        const list = JSON.parse(rawCustom) as PersistedCustomAsset[];
        for (let i = 0; i < list.length; i++) {
          const item = list[i];
          if (!item.filePath || this.assetMap.has(item.id)) {
            continue;
          }
          try {
            const st = fileIo.statSync(item.filePath);
            if (st.size <= 0) {
              continue;
            }
          } catch (_e) {
            continue;
          }
          const asset = new SoundAssetItem(
            item.id,
            item.name,
            item.tag === '录音' ? '现场采集猫咪原声' : '本地导入自定义音频',
            item.tag,
            '用户自建音库',
            'oneshot',
            'custom',
            item.tag === '录音' ? '#FF3B5C' : '#22D3EE',
            item.tag === '录音' ? 'hiss' : 'loop',
            item.tag === '录音' ? `${item.name}～` : `播放 · ${item.name}`,
            item.mode === 'hold_loop' ? 'hold_loop' : 'oneshot',
            '',
            Math.max(200, item.totalDurationMs),
            Math.max(0, item.startMs),
            Math.max(120, item.endMs),
            Math.max(5, Math.min(80, item.crossfadeMs)),
            item.waveformPreview && item.waveformPreview.length > 0
              ? item.waveformPreview
              : [24, 48, 72, 56, 84, 62, 42, 76, 88, 52, 34, 60, 74, 48, 30, 54],
            true,
            item.filePath,
            item.isDirectEncoded === true
          );
          this.soundAssets.push(asset);
          this.assetMap.set(asset.id, asset);
          customLoaded += 1;
        }
      }
      this.stageState.customAssetCount = customLoaded;
      if (customLoaded > 0) {
        this.stageState.libraryVersion += 1;
      }

      const raw = await this.prefStore.get(KEY_SEGMENT_PATCHES, '');
      if (typeof raw === 'string' && raw.length > 2) {
        const patches = JSON.parse(raw) as PersistedSegmentPatch[];
        for (let i = 0; i < patches.length; i++) {
          const p = patches[i];
          const asset = this.assetMap.get(p.id);
          if (asset) {
            asset.startMs = Math.max(0, Math.min(asset.totalDurationMs - 100, p.startMs));
            asset.endMs = Math.max(asset.startMs + 80, Math.min(asset.totalDurationMs, p.endMs));
            asset.crossfadeMs = Math.max(5, Math.min(80, p.crossfadeMs));
            asset.mode = p.mode === 'hold_loop' ? 'hold_loop' : 'oneshot';
            asset.isCustomTrimmed = (
              asset.startMs !== asset.defaultStartMs ||
              asset.endMs !== asset.defaultEndMs ||
              asset.crossfadeMs !== asset.defaultCrossfadeMs ||
              asset.mode !== asset.defaultMode
            );
          }
        }
      }

      // 恢复沉浸舞台轻点/长按自定义绑定与自建预设
      const rawStage = await this.prefStore.get(KEY_STAGE_CONFIG, '');
      if (typeof rawStage === 'string' && rawStage.length > 2) {
        const cfg = JSON.parse(rawStage) as PersistedStageConfig;
        const defaults = createDefaultStagePresets();
        const merged: StageGesturePreset[] = [];
        for (let i = 0; i < defaults.length; i++) {
          merged.push(defaults[i]);
        }
        if (cfg.customPresets && cfg.customPresets.length > 0) {
          for (let i = 0; i < cfg.customPresets.length; i++) {
            merged.push(cfg.customPresets[i]);
          }
        }
        this.stageState.stagePresets = merged;
        if (cfg.tapSoundId && this.assetMap.has(cfg.tapSoundId)) {
          this.stageState.tapSoundId = cfg.tapSoundId;
        }
        if (cfg.holdAttackSoundId === '' || this.assetMap.has(cfg.holdAttackSoundId)) {
          this.stageState.holdAttackSoundId = cfg.holdAttackSoundId;
        }
        if (cfg.holdLoopSoundId && this.assetMap.has(cfg.holdLoopSoundId)) {
          this.stageState.holdLoopSoundId = cfg.holdLoopSoundId;
        }
        if (cfg.holdReleaseSoundId === '' || this.assetMap.has(cfg.holdReleaseSoundId)) {
          this.stageState.holdReleaseSoundId = cfg.holdReleaseSoundId;
        }
        this.stageState.activeStagePresetId = cfg.activePresetId ?? '';
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Load preferences warning: %{public}s', JSON.stringify(err));
    }
  }

  private persistCustomAssets(): void {
    if (this.prefStore === undefined) {
      return;
    }
    const persisted: PersistedCustomAsset[] = [];
    for (let i = 0; i < this.soundAssets.length; i++) {
      const a = this.soundAssets[i];
      if (a.isUserCustom) {
        persisted.push({
          id: a.id,
          name: a.name,
          tag: a.tag,
          filePath: a.customFilePath,
          totalDurationMs: a.totalDurationMs,
          startMs: a.startMs,
          endMs: a.endMs,
          crossfadeMs: a.crossfadeMs,
          mode: a.mode,
          waveformPreview: a.waveformPreview,
          isDirectEncoded: a.isDirectEncoded
        });
      }
    }
    try {
      this.prefStore.put(KEY_CUSTOM_ASSETS, JSON.stringify(persisted)).then(() => {
        if (this.prefStore !== undefined) {
          this.prefStore.flush().catch(() => {});
        }
      }).catch(() => {});
    } catch (_err) {
      // 忽略异常
    }
  }

  private ensureCustomDir(): string {
    if (this.hostContext === undefined) {
      return '';
    }
    const dir = `${this.hostContext.filesDir}/custom_sounds`;
    try {
      fileIo.mkdirSync(dir);
    } catch (_e) {
      // 目录已存在时忽略
    }
    return dir;
  }

  refreshStorageStats(): void {
    if (this.hostContext === undefined) {
      return;
    }
    let cacheBytes = 0;
    try {
      const cacheFiles = fileIo.listFileSync(this.hostContext.cacheDir);
      for (let i = 0; i < cacheFiles.length; i++) {
        if (cacheFiles[i].startsWith('sp_')) {
          try {
            const st = fileIo.statSync(`${this.hostContext.cacheDir}/${cacheFiles[i]}`);
            cacheBytes += st.size;
          } catch (_e) {}
        }
      }
    } catch (_e) {}

    let customBytes = 0;
    const customDir = `${this.hostContext.filesDir}/custom_sounds`;
    try {
      const customFiles = fileIo.listFileSync(customDir);
      for (let i = 0; i < customFiles.length; i++) {
        try {
          const st = fileIo.statSync(`${customDir}/${customFiles[i]}`);
          customBytes += st.size;
        } catch (_e) {}
      }
    } catch (_e) {}

    let customCount = 0;
    for (let i = 0; i < this.soundAssets.length; i++) {
      if (this.soundAssets[i].isUserCustom) {
        customCount += 1;
      }
    }
    this.stageState.customAssetCount = customCount;
    this.stageState.cacheSizeKb = Math.round(cacheBytes / 1024);
    this.stageState.customStorageKb = Math.round(customBytes / 1024);
  }

  async clearBakedCache(): Promise<number> {
    if (this.hostContext === undefined) {
      return 0;
    }
    const activePaths: Set<string> = new Set<string>();
    this.bakedPathMap.forEach((p: string) => {
      activePaths.add(p);
    });
    let freedBytes = 0;
    try {
      const files = fileIo.listFileSync(this.hostContext.cacheDir);
      for (let i = 0; i < files.length; i++) {
        if (!files[i].startsWith('sp_')) {
          continue;
        }
        const full = `${this.hostContext.cacheDir}/${files[i]}`;
        if (activePaths.has(full)) {
          continue;
        }
        try {
          const st = fileIo.statSync(full);
          fileIo.unlinkSync(full);
          freedBytes += st.size;
        } catch (_e) {}
      }
    } catch (_e) {}
    this.refreshStorageStats();
    return Math.round(freedBytes / 1024);
  }

  resetStageConfigToDefault(): void {
    const defaults = createDefaultStagePresets();
    this.stageState.stagePresets = defaults;
    if (defaults.length > 0) {
      const first = defaults[0];
      this.stageState.activeStagePresetId = first.id;
      this.stageState.tapSoundId = first.tapSoundId;
      this.stageState.holdAttackSoundId = first.holdAttackSoundId;
      this.stageState.holdLoopSoundId = first.holdLoopSoundId;
      this.stageState.holdReleaseSoundId = first.holdReleaseSoundId;
    }
    this.persistStageConfig();
  }

  private extractDisplayNameFromUri(uri: string, fallback: string): string {
    try {
      const decoded = decodeURIComponent(uri);
      const slashIdx = decoded.lastIndexOf('/');
      const rawName = slashIdx >= 0 ? decoded.substring(slashIdx + 1) : decoded;
      const dotIdx = rawName.lastIndexOf('.');
      const base = dotIdx > 0 ? rawName.substring(0, dotIdx) : rawName;
      const trimmed = base.trim();
      if (trimmed.length === 0) {
        return fallback;
      }
      return trimmed.length > 14 ? trimmed.substring(0, 14) : trimmed;
    } catch (_e) {
      return fallback;
    }
  }

  private extractExtensionFromUri(uri: string): string {
    const clean = uri.toLowerCase();
    if (clean.endsWith('.wav')) {
      return 'wav';
    }
    if (clean.endsWith('.mp3')) {
      return 'mp3';
    }
    if (clean.endsWith('.m4a')) {
      return 'm4a';
    }
    if (clean.endsWith('.aac')) {
      return 'aac';
    }
    if (clean.endsWith('.ogg')) {
      return 'ogg';
    }
    return 'wav';
  }

  async importLocalAudio(context: common.UIAbilityContext): Promise<string> {
    this.hostContext = context;
    if (!this.stageState.engineReady) {
      await this.init(context);
    }

    const selectOptions = new picker.DocumentSelectOptions();
    selectOptions.maxSelectNumber = 1;
    selectOptions.fileSuffixFilters = ['音频文件|.wav,.mp3,.m4a,.aac,.ogg'];

    const docPicker = new picker.DocumentViewPicker(context);
    let uris: Array<string> = [];
    try {
      uris = await docPicker.select(selectOptions);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'DocumentViewPicker cancelled/failed: %{public}s', JSON.stringify(err));
      return '';
    }
    if (uris.length === 0) {
      return '';
    }

    const uri = uris[0];
    const ext = this.extractExtensionFromUri(uri);
    const customDir = this.ensureCustomDir();
    const id = `custom_imp_${Date.now()}`;
    const destPath = `${customDir}/${id}.${ext}`;
    const displayName = this.extractDisplayNameFromUri(uri, `导入音频 #${this.stageState.customAssetCount + 1}`);

    let srcFile: fileIo.File | undefined = undefined;
    let dstFile: fileIo.File | undefined = undefined;
    let totalBytes = 0;
    const chunks: Uint8Array[] = [];
    try {
      srcFile = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      dstFile = fileIo.openSync(
        destPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      const readBuf = new ArrayBuffer(32768);
      while (true) {
        const readLen = fileIo.readSync(srcFile.fd, readBuf);
        if (readLen <= 0) {
          break;
        }
        const slice = readBuf.slice(0, readLen);
        fileIo.writeSync(dstFile.fd, slice);
        totalBytes += readLen;
        if (ext === 'wav' && totalBytes <= 12 * 1024 * 1024) {
          chunks.push(new Uint8Array(slice));
        }
        if (totalBytes > 12 * 1024 * 1024) {
          break;
        }
      }
      fileIo.closeSync(srcFile.fd);
      srcFile = undefined;
      fileIo.closeSync(dstFile.fd);
      dstFile = undefined;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Import copy failed: %{public}s', JSON.stringify(err));
      if (srcFile !== undefined) {
        try { fileIo.closeSync(srcFile.fd); } catch (_e) {}
      }
      if (dstFile !== undefined) {
        try { fileIo.closeSync(dstFile.fd); } catch (_e) {}
      }
      return '';
    }

    if (totalBytes <= 44) {
      try { fileIo.unlinkSync(destPath); } catch (_e) {}
      return '';
    }

    let isDirectEncoded = ext !== 'wav';
    let totalDurationMs = Math.max(600, Math.min(8000, Math.round((totalBytes / 16000) * 1000)));
    let waveform: number[] = [26, 48, 70, 56, 84, 62, 42, 76, 86, 54, 34, 64, 78, 52, 36, 58, 72, 46, 30, 50, 66, 44, 28, 38];

    if (ext === 'wav') {
      const mergedBytes = new Uint8Array(totalBytes);
      let pos = 0;
      for (let i = 0; i < chunks.length; i++) {
        mergedBytes.set(chunks[i], pos);
        pos += chunks[i].byteLength;
      }
      const pcm = parseWavToInt16(mergedBytes);
      if (pcm.length >= 441) {
        this.rawPcmBank.set(id, pcm);
        totalDurationMs = Math.max(150, Math.round((pcm.length * 1000) / BASE_SAMPLE_RATE));
        waveform = computeWaveformPreview(pcm, 24);
        isDirectEncoded = false;
      } else {
        isDirectEncoded = true;
      }
    }

    const asset = new SoundAssetItem(
      id,
      displayName,
      isDirectEncoded ? `外部 ${ext.toUpperCase()} 导入音频` : '本地 WAV 导入 · 支持波形精细分段',
      '导入',
      '用户自建音库',
      'oneshot',
      'custom',
      '#22D3EE',
      'loop',
      `导入 · ${displayName}`,
      'oneshot',
      '',
      totalDurationMs,
      0,
      totalDurationMs,
      25,
      waveform,
      true,
      destPath,
      isDirectEncoded
    );

    this.soundAssets.push(asset);
    this.assetMap.set(asset.id, asset);
    const loaded = await this.bakeAndLoadAsset(asset);
    if (!loaded) {
      // 加载失败回滚（例如压缩音频超 SoundPool 1MB 解码上限）
      this.assetMap.delete(asset.id);
      const idx = this.soundAssets.indexOf(asset);
      if (idx >= 0) {
        this.soundAssets.splice(idx, 1);
      }
      this.rawPcmBank.delete(asset.id);
      try { fileIo.unlinkSync(destPath); } catch (_e) {}
      return '__LOAD_FAIL__';
    }

    this.stageState.loadedAssetCount = this.soundAssets.length;
    this.stageState.libraryVersion += 1;
    this.persistCustomAssets();
    this.refreshStorageStats();
    this.playPadOnce(asset);
    return displayName;
  }

  async startRecording(context: common.UIAbilityContext): Promise<boolean> {
    this.hostContext = context;
    this.stopAll();
    if (!this.stageState.engineReady) {
      await this.init(context);
    }
    const ok = await this.recorder.start(
      context,
      (durationMs: number, level: number) => {
        this.stageState.recordingDurationMs = durationMs;
        this.stageState.recordingLevel = level;
      },
      () => {
        // 达到 15 秒上限自动停止并入库
        this.stopRecordingAndSave().catch(() => {});
      }
    );
    if (ok) {
      this.stageState.isRecording = true;
      this.stageState.recordingDurationMs = 0;
      this.stageState.recordingLevel = 0.08;
    }
    return ok;
  }

  async stopRecordingAndSave(): Promise<string> {
    if (!this.stageState.isRecording) {
      return '';
    }
    this.stageState.isRecording = false;
    this.stageState.recordingLevel = 0;
    const result = await this.recorder.stopAndFinalize();
    this.stageState.recordingDurationMs = 0;
    if (result === null || this.hostContext === undefined) {
      return '';
    }

    const customDir = this.ensureCustomDir();
    const id = `custom_rec_${Date.now()}`;
    const wavPath = `${customDir}/${id}.wav`;
    const recNum = this.stageState.customAssetCount + 1;
    const name = `现场猫声 #${recNum}`;

    try {
      const wavBuf = encodePcmToWav(result.pcm, BASE_SAMPLE_RATE);
      const f = fileIo.openSync(
        wavPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      fileIo.writeSync(f.fd, wavBuf);
      fileIo.closeSync(f.fd);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Save recorded wav failed: %{public}s', JSON.stringify(err));
      return '';
    }

    this.rawPcmBank.set(id, result.pcm);
    const asset = new SoundAssetItem(
      id,
      name,
      '现场麦克风采集 · 支持精细波形分段',
      '录音',
      '用户自建音库',
      'oneshot',
      'custom',
      '#FF3B5C',
      'hiss',
      `喵哈！(${name})`,
      'oneshot',
      '',
      result.durationMs,
      0,
      result.durationMs,
      25,
      result.waveformPreview,
      true,
      wavPath,
      false
    );

    this.soundAssets.push(asset);
    this.assetMap.set(asset.id, asset);
    await this.bakeAndLoadAsset(asset);

    this.stageState.loadedAssetCount = this.soundAssets.length;
    this.stageState.libraryVersion += 1;
    this.persistCustomAssets();
    this.refreshStorageStats();
    this.playPadOnce(asset);
    return name;
  }

  async cancelRecording(): Promise<void> {
    this.stageState.isRecording = false;
    this.stageState.recordingDurationMs = 0;
    this.stageState.recordingLevel = 0;
    await this.recorder.cancel();
  }

  async deleteCustomAsset(assetId: string): Promise<boolean> {
    const asset = this.assetMap.get(assetId);
    if (asset === undefined || !asset.isUserCustom) {
      return false;
    }
    this.stopAll();

    const idx = this.soundAssets.indexOf(asset);
    if (idx >= 0) {
      this.soundAssets.splice(idx, 1);
    }
    this.assetMap.delete(assetId);
    this.rawPcmBank.delete(assetId);

    const soundId = this.soundIdMap.get(assetId);
    if (soundId !== undefined && this.soundPool !== undefined) {
      this.soundPool.unload(soundId).catch(() => {});
      this.soundIdMap.delete(assetId);
    }
    const bakedPath = this.bakedPathMap.get(assetId);
    if (bakedPath !== undefined) {
      try { fileIo.unlinkSync(bakedPath); } catch (_e) {}
      this.bakedPathMap.delete(assetId);
    }
    if (asset.customFilePath.length > 0) {
      try { fileIo.unlinkSync(asset.customFilePath); } catch (_e) {}
    }

    // 若舞台手势槽位正绑定了被删音源，自动安全回退到默认内置音
    let stageDirty = false;
    if (this.stageState.tapSoundId === assetId) {
      this.stageState.tapSoundId = 'hiss_pure_burst';
      stageDirty = true;
    }
    if (this.stageState.holdAttackSoundId === assetId) {
      this.stageState.holdAttackSoundId = 'wao_laowu_attack';
      stageDirty = true;
    }
    if (this.stageState.holdLoopSoundId === assetId) {
      this.stageState.holdLoopSoundId = 'neige_loop';
      stageDirty = true;
    }
    if (this.stageState.holdReleaseSoundId === assetId) {
      this.stageState.holdReleaseSoundId = 'hiss_pure_burst';
      stageDirty = true;
    }
    if (stageDirty) {
      this.persistStageConfig();
    }

    this.stageState.loadedAssetCount = this.soundAssets.length;
    this.stageState.libraryVersion += 1;
    this.persistCustomAssets();
    this.saveSegmentPatches();
    this.refreshStorageStats();
    return true;
  }

  private persistStageConfig(): void {
    if (this.prefStore === undefined) {
      return;
    }
    const customList: StageGesturePreset[] = [];
    for (let i = 0; i < this.stageState.stagePresets.length; i++) {
      const p = this.stageState.stagePresets[i];
      if (p.isCustom) {
        customList.push(p);
      }
    }
    const cfg: PersistedStageConfig = {
      activePresetId: this.stageState.activeStagePresetId,
      tapSoundId: this.stageState.tapSoundId,
      holdAttackSoundId: this.stageState.holdAttackSoundId,
      holdLoopSoundId: this.stageState.holdLoopSoundId,
      holdReleaseSoundId: this.stageState.holdReleaseSoundId,
      customPresets: customList
    };
    try {
      this.prefStore.put(KEY_STAGE_CONFIG, JSON.stringify(cfg)).then(() => {
        if (this.prefStore !== undefined) {
          this.prefStore.flush().catch(() => {});
        }
      }).catch(() => {});
    } catch (_err) {
      // 忽略异常
    }
  }

  saveSegmentPatches(): void {
    this.persistCustomAssets();
    if (this.prefStore === undefined) {
      return;
    }
    const patches: PersistedSegmentPatch[] = [];
    for (let i = 0; i < this.soundAssets.length; i++) {
      const a = this.soundAssets[i];
      if (a.isCustomTrimmed) {
        patches.push({
          id: a.id,
          startMs: a.startMs,
          endMs: a.endMs,
          crossfadeMs: a.crossfadeMs,
          mode: a.mode
        });
      }
    }
    try {
      this.prefStore.put(KEY_SEGMENT_PATCHES, JSON.stringify(patches)).then(() => {
        if (this.prefStore !== undefined) {
          this.prefStore.flush().catch(() => {});
        }
      }).catch(() => {});
    } catch (_err) {
      // 忽略持久化异常
    }
  }

  async applyAssetSegmentChange(asset: SoundAssetItem): Promise<void> {
    asset.isCustomTrimmed = (
      asset.startMs !== asset.defaultStartMs ||
      asset.endMs !== asset.defaultEndMs ||
      asset.crossfadeMs !== asset.defaultCrossfadeMs ||
      asset.mode !== asset.defaultMode
    );
    await this.bakeAndLoadAsset(asset);
  }

  onPlaybackRateChanged(): void {
    if (this.rateRebakeTimer !== -1) {
      clearTimeout(this.rateRebakeTimer);
    }
    this.rateRebakeTimer = setTimeout(async () => {
      if (this.isRebakingRate || !this.stageState.engineReady) {
        return;
      }
      this.isRebakingRate = true;
      try {
        for (let i = 0; i < this.soundAssets.length; i++) {
          await this.bakeAndLoadAsset(this.soundAssets[i]);
        }
      } finally {
        this.isRebakingRate = false;
      }
    }, 260);
  }

  async resetAllSegmentsToDefault(): Promise<void> {
    this.stopAll();
    for (let i = 0; i < this.soundAssets.length; i++) {
      const a = this.soundAssets[i];
      a.startMs = a.defaultStartMs;
      a.endMs = a.defaultEndMs;
      a.crossfadeMs = a.defaultCrossfadeMs;
      a.mode = a.defaultMode;
      a.isCustomTrimmed = false;
      await this.bakeAndLoadAsset(a);
    }
    this.saveSegmentPatches();
  }

  async release(): Promise<void> {
    this.stopAll();
    await this.cancelRecording();
    if (this.rateRebakeTimer !== -1) {
      clearTimeout(this.rateRebakeTimer);
      this.rateRebakeTimer = -1;
    }
    this.stageState.engineReady = false;
    this.soundIdMap.clear();
    this.alreadyLoadedIds.clear();
    this.loadResolvers.clear();
    this.assetLoadingPromises.clear();
    if (this.soundPool !== undefined) {
      try {
        await this.soundPool.release();
      } catch (_err) {
        // 忽略释放异常
      }
      this.soundPool = undefined;
    }
  }

  private playNativeSound(
    assetId: string,
    loop: boolean,
    isHoldStream: boolean,
    expectedHoldSession?: number
  ): void {
    const captureEpoch = this.playbackEpoch;
    const captureHoldSession = expectedHoldSession !== undefined ? expectedHoldSession : this.holdSessionId;
    const requestedAt = Date.now();

    const triggerNow = (allowRetry: boolean): void => {
      if (this.soundPool === undefined) {
        return;
      }
      if (captureEpoch !== this.playbackEpoch) {
        return;
      }
      if (isHoldStream) {
        const stillHolding = this.stageState.isHolding && captureHoldSession === this.holdSessionId;
        const stillPreviewing = this.stageState.previewingSegmentId === assetId;
        if (!stillHolding && !stillPreviewing) {
          return;
        }
      } else if (Date.now() - requestedAt > 1500) {
        return;
      }

      const soundId = this.soundIdMap.get(assetId);
      if (soundId === undefined) {
        return;
      }
      const vol = Math.max(0.05, Math.min(1.0, this.settingsState.masterVolume));
      const params: media.PlayParameters = {
        loop: loop ? -1 : 0,
        rate: audio.AudioRendererRate.RENDER_RATE_NORMAL,
        leftVolume: vol,
        rightVolume: vol,
        priority: isHoldStream ? 2 : 1
      };
      this.soundPool.play(soundId, params).then((streamId: number) => {
        if (streamId > 0) {
          this.activeStreamIds.add(streamId);
          if (isHoldStream) {
            const stillHolding = this.stageState.isHolding && captureHoldSession === this.holdSessionId;
            const stillPreviewing = this.stageState.previewingSegmentId === assetId;
            if (!stillHolding && !stillPreviewing) {
              this.stopSingleStream(streamId);
              return;
            }
            this.holdStreamIds.add(streamId);
          }
        } else if (allowRetry) {
          setTimeout(() => {
            triggerNow(false);
          }, 45);
        }
      }).catch((err: Error) => {
        hilog.warn(DOMAIN, TAG, 'SoundPool play failed: %{public}s', JSON.stringify(err));
        if (allowRetry) {
          setTimeout(() => {
            triggerNow(false);
          }, 50);
        }
      });
    };

    // 若冷启动首帧目标音源尚未解码完成，不再静默丢弃！立即插队按需解码并在就绪瞬间自动补播！
    if (this.soundPool === undefined || !this.soundIdMap.has(assetId)) {
      this.ensureAssetLoaded(assetId).then((loaded: boolean) => {
        if (loaded) {
          triggerNow(true);
        }
      }).catch(() => {});
      return;
    }

    triggerNow(true);
  }

  private stopSingleStream(streamId: number): void {
    this.activeStreamIds.delete(streamId);
    this.holdStreamIds.delete(streamId);
    if (this.soundPool !== undefined) {
      this.soundPool.stop(streamId).catch(() => {});
    }
  }

  private stopHoldStreams(): void {
    const toStop: number[] = [];
    this.holdStreamIds.forEach((sid: number) => {
      toStop.push(sid);
    });
    for (let i = 0; i < toStop.length; i++) {
      this.stopSingleStream(toStop[i]);
    }
  }

  private stopAllStreams(): void {
    const toStop: number[] = [];
    this.activeStreamIds.forEach((sid: number) => {
      toStop.push(sid);
    });
    for (let i = 0; i < toStop.length; i++) {
      this.stopSingleStream(toStop[i]);
    }
  }

  private startMeterAnimation(asset: SoundAssetItem): void {
    this.stopMeterAnimation();
    const wave = asset.waveformPreview;
    let phase = 0;
    this.meterAnimTimer = setInterval(() => {
      const nextBars: number[] = new Array<number>(BAR_COUNT);
      for (let i = 0; i < BAR_COUNT; i++) {
        const wIdx = (i * 2 + phase) % wave.length;
        const jitter = ((i * 7 + phase * 13) % 15) - 7;
        nextBars[i] = Math.max(12, Math.min(98, wave[wIdx] + jitter));
      }
      phase = (phase + 1) % wave.length;
      this.stageState.bars = nextBars;
    }, 120);
  }

  private stopMeterAnimation(): void {
    if (this.meterAnimTimer !== -1) {
      clearInterval(this.meterAnimTimer);
      this.meterAnimTimer = -1;
    }
    this.stageState.bars = createIdleBars();
  }

  private clearControlTimers(): void {
    if (this.holdAttackTimer !== -1) {
      clearTimeout(this.holdAttackTimer);
      this.holdAttackTimer = -1;
    }
    if (this.holdPulseInterval !== -1) {
      clearInterval(this.holdPulseInterval);
      this.holdPulseInterval = -1;
    }
    if (this.oneshotResetTimer !== -1) {
      clearTimeout(this.oneshotResetTimer);
      this.oneshotResetTimer = -1;
    }
  }

  private scheduleIdleReset(delayMs: number, summaryText?: string): void {
    if (this.oneshotResetTimer !== -1) {
      clearTimeout(this.oneshotResetTimer);
    }
    this.oneshotResetTimer = setTimeout(() => {
      if (this.stageState.isHolding || this.comboState.isPlaying || this.stageState.previewingSegmentId.length > 0) {
        return;
      }
      this.stopMeterAnimation();
      this.stageState.mood = 'idle';
      this.stageState.activeTitle = this.stageState.engineReady
        ? `已就绪 · ${this.stageState.loadedAssetCount} 段原声`
        : '待机中';
      this.stageState.bubbleText = '轻点哈气 · 长按蓄力';
      this.stageState.intensity = 0.12;
      this.stageState.isHolding = false;
      if (summaryText !== undefined) {
        this.stageState.lastComboSummary = summaryText;
      }
    }, delayMs);
  }

  setHoldLoopSound(soundId: string): void {
    this.setStageSlotSound('loop', soundId);
  }

  setStageSlotSound(slot: StageGestureSlot, soundId: string): void {
    if (slot === 'tap') {
      this.stageState.tapSoundId = soundId;
    } else if (slot === 'attack') {
      this.stageState.holdAttackSoundId = soundId;
    } else if (slot === 'loop') {
      this.stageState.holdLoopSoundId = soundId;
    } else {
      this.stageState.holdReleaseSoundId = soundId;
    }
    this.stageState.activeStagePresetId = 'custom';
    this.persistStageConfig();
  }

  applyStagePreset(preset: StageGesturePreset): void {
    this.stageState.activeStagePresetId = preset.id;
    this.stageState.tapSoundId = preset.tapSoundId;
    this.stageState.holdAttackSoundId = preset.holdAttackSoundId;
    this.stageState.holdLoopSoundId = preset.holdLoopSoundId;
    this.stageState.holdReleaseSoundId = preset.holdReleaseSoundId;
    this.persistStageConfig();
  }

  saveCurrentAsStagePreset(): string {
    let customCount = 0;
    for (let i = 0; i < this.stageState.stagePresets.length; i++) {
      if (this.stageState.stagePresets[i].isCustom) {
        customCount += 1;
      }
    }
    const name = `我的预设 #${customCount + 1}`;
    const newPreset: StageGesturePreset = {
      id: `stage_custom_${Date.now()}`,
      name: name,
      tapSoundId: this.stageState.tapSoundId,
      holdAttackSoundId: this.stageState.holdAttackSoundId,
      holdLoopSoundId: this.stageState.holdLoopSoundId,
      holdReleaseSoundId: this.stageState.holdReleaseSoundId,
      isCustom: true
    };
    const nextList: StageGesturePreset[] = [];
    for (let i = 0; i < this.stageState.stagePresets.length; i++) {
      nextList.push(this.stageState.stagePresets[i]);
    }
    nextList.push(newPreset);
    this.stageState.stagePresets = nextList;
    this.stageState.activeStagePresetId = newPreset.id;
    this.persistStageConfig();
    return name;
  }

  deleteCustomStagePreset(presetId: string): void {
    const nextList: StageGesturePreset[] = [];
    for (let i = 0; i < this.stageState.stagePresets.length; i++) {
      if (this.stageState.stagePresets[i].id !== presetId) {
        nextList.push(this.stageState.stagePresets[i]);
      }
    }
    this.stageState.stagePresets = nextList;
    if (this.stageState.activeStagePresetId === presetId) {
      this.stageState.activeStagePresetId = 'custom';
    }
    this.persistStageConfig();
  }

  playStageTap(): void {
    const tapAsset = this.assetMap.get(this.stageState.tapSoundId) ?? this.assetMap.get('hiss_pure_burst');
    if (tapAsset !== undefined) {
      this.playPadOnce(tapAsset);
    }
  }

  async previewSegmentLoop(asset: SoundAssetItem): Promise<void> {
    if (this.stageState.previewingSegmentId === asset.id) {
      this.stopAll();
      return;
    }
    this.stopAll();
    // 临时烘焙一份循环版试听，确保试听的是当前滑块最新切点（不改动 @Trace mode）
    await this.bakeAndLoadAsset(asset, true);

    this.stageState.previewingSegmentId = asset.id;
    this.stageState.mood = asset.stage === 'release' ? 'hiss' : 'loop';
    this.stageState.activeTitle = `切点试听 · ${asset.name}`;
    this.stageState.bubbleText = `${asset.startMs}ms ~ ${asset.endMs}ms`;
    this.stageState.intensity = 0.85;
    this.playNativeSound(asset.id, true, true);
    this.startMeterAnimation(asset);
  }

  playPadOnce(asset: SoundAssetItem): void {
    this.stopComboOnly();
    this.stageState.previewingSegmentId = '';
    if (this.oneshotResetTimer !== -1) {
      clearTimeout(this.oneshotResetTimer);
      this.oneshotResetTimer = -1;
    }

    this.playNativeSound(asset.id, false, false);

    const playMs = this.bakedDurMsMap.get(asset.id) ?? asset.effectiveDurationMs;
    this.stageState.mood = asset.mood;
    this.stageState.activeTitle = `播放 · ${asset.name}`;
    this.stageState.bubbleText = asset.onomatopoeia;
    this.stageState.nangCount = 0;
    this.stageState.intensity = asset.mood === 'hiss' ? 1.0 : 0.82;
    this.stageState.isHolding = false;
    this.startMeterAnimation(asset);

    HapticFeedback.pulse(asset.mood === 'hiss' ? 45 : 22, this.settingsState.hapticEnabled);
    this.scheduleIdleReset(Math.max(260, playMs));
  }

  private getAssetName(soundId: string, fallback: string): string {
    const asset = this.assetMap.get(soundId);
    return asset !== undefined ? asset.name : fallback;
  }

  private getAssetOnomatopoeia(soundId: string, fallback: string): string {
    const asset = this.assetMap.get(soundId);
    return asset !== undefined ? asset.onomatopoeia : fallback;
  }

  private startLoopPhaseForHold(sessionId: number): void {
    if (!this.stageState.isHolding || sessionId !== this.holdSessionId) {
      return;
    }
    this.stopHoldStreams();
    const loopId = this.stageState.holdLoopSoundId;
    const loopAsset = this.assetMap.get(loopId);
    const loopLabel = this.getAssetName(loopId, '无限循环');
    const loopText = this.getAssetOnomatopoeia(loopId, '循环中…');
    const beatMs = Math.max(220, Math.round(350 / this.settingsState.playbackRate));

    if (loopAsset !== undefined) {
      this.playNativeSound(loopAsset.id, true, true, sessionId);
      this.startMeterAnimation(loopAsset);
    }
    this.stageState.mood = 'loop';
    this.stageState.activeTitle = `无限循环 · ${loopLabel}`;
    this.stageState.nangCount = 1;
    this.stageState.bubbleText = `${loopText} ×1`;
    this.stageState.intensity = 0.88;
    HapticFeedback.pulse(16, this.settingsState.hapticEnabled);

    this.holdPulseInterval = setInterval(() => {
      if (!this.stageState.isHolding || sessionId !== this.holdSessionId) {
        return;
      }
      this.stageState.nangCount += 1;
      this.stageState.bubbleText = `${loopText} ×${this.stageState.nangCount}`;
      HapticFeedback.pulse(10, this.settingsState.hapticEnabled);
    }, beatMs);
  }

  startHoldLaoWu(): void {
    this.stopComboOnly();
    this.clearControlTimers();
    this.stageState.previewingSegmentId = '';
    this.stopHoldStreams();
    this.activePadHold = null;

    this.holdSessionId += 1;
    const currentSession = this.holdSessionId;
    this.stageState.isHolding = true;
    this.stageState.nangCount = 0;

    const attackId = this.stageState.holdAttackSoundId;
    const attackAsset = attackId.length > 0 ? this.assetMap.get(attackId) : undefined;

    // 若用户将长按起音设为「无（跳过）」，直接秒进无限循环！
    if (attackAsset === undefined) {
      this.startLoopPhaseForHold(currentSession);
      return;
    }

    this.stageState.mood = 'attack';
    this.stageState.activeTitle = `起音 · ${attackAsset.name}`;
    this.stageState.bubbleText = attackAsset.onomatopoeia;
    this.stageState.intensity = 0.72;

    this.playNativeSound(attackAsset.id, false, true, currentSession);
    this.startMeterAnimation(attackAsset);
    HapticFeedback.pulse(28, this.settingsState.hapticEnabled);

    const bakedDur = this.bakedDurMsMap.get(attackAsset.id) ?? attackAsset.effectiveDurationMs;
    const attackHandoffMs = Math.max(380, Math.min(1150, Math.round(bakedDur * 0.82)));

    this.holdAttackTimer = setTimeout(() => {
      this.startLoopPhaseForHold(currentSession);
    }, attackHandoffMs);
  }

  releaseHoldLaoWu(cancelled: boolean): void {
    if (!this.stageState.isHolding) {
      return;
    }
    this.holdSessionId += 1;
    const totalNang = this.stageState.nangCount;
    const loopLabel = this.getAssetName(this.stageState.holdLoopSoundId, '循环');
    this.clearControlTimers();
    this.stopHoldStreams();
    this.stageState.isHolding = false;

    if (cancelled) {
      this.scheduleIdleReset(100);
      return;
    }

    const releaseId = this.stageState.holdReleaseSoundId;
    const releaseAsset = releaseId.length > 0 ? this.assetMap.get(releaseId) : undefined;

    // 若用户将松手收尾设为「无」，松手即干净停止！
    if (releaseAsset === undefined) {
      const cleanSummary = totalNang > 0 ? `已循环「${loopLabel}」×${totalNang}` : '已结束蓄力';
      this.scheduleIdleReset(150, cleanSummary);
      return;
    }

    this.stageState.mood = 'hiss';
    this.stageState.activeTitle = `收尾 · ${releaseAsset.name}`;
    this.stageState.bubbleText = releaseAsset.onomatopoeia;
    this.stageState.intensity = 1.0;

    this.playNativeSound(releaseAsset.id, false, false);
    this.startMeterAnimation(releaseAsset);
    HapticFeedback.pulse(70, this.settingsState.hapticEnabled);

    const summary = totalNang > 0
      ? `「${loopLabel}」×${totalNang} → ${releaseAsset.name}`
      : `瞬发 → ${releaseAsset.name}`;
    this.stageState.lastComboSummary = summary;
    const releaseMs = this.bakedDurMsMap.get(releaseAsset.id) ?? releaseAsset.effectiveDurationMs;
    this.scheduleIdleReset(Math.max(420, releaseMs), summary);
  }

  startHoldPad(asset: SoundAssetItem): void {
    this.stopComboOnly();
    this.clearControlTimers();
    this.stageState.previewingSegmentId = '';
    this.stopHoldStreams();
    this.activePadHold = asset;

    this.holdSessionId += 1;
    const currentSession = this.holdSessionId;
    this.stageState.mood = asset.mood;
    this.stageState.activeTitle = `无缝循环 · ${asset.name}`;
    this.stageState.bubbleText = asset.onomatopoeia;
    this.stageState.nangCount = 1;
    this.stageState.intensity = 0.88;
    this.stageState.isHolding = true;

    this.playNativeSound(asset.id, true, true, currentSession);
    this.startMeterAnimation(asset);
    HapticFeedback.pulse(18, this.settingsState.hapticEnabled);

    const beatMs = Math.max(240, Math.round(380 / this.settingsState.playbackRate));
    this.holdPulseInterval = setInterval(() => {
      if (!this.stageState.isHolding || !this.activePadHold || currentSession !== this.holdSessionId) {
        return;
      }
      this.stageState.nangCount += 1;
      this.stageState.bubbleText = `${this.activePadHold.onomatopoeia} ×${this.stageState.nangCount}`;
      HapticFeedback.pulse(10, this.settingsState.hapticEnabled);
    }, beatMs);
  }

  releaseHoldPad(asset: SoundAssetItem, cancelled: boolean): void {
    if (!this.stageState.isHolding) {
      return;
    }
    this.holdSessionId += 1;
    const count = this.stageState.nangCount;
    this.activePadHold = null;
    this.clearControlTimers();
    this.stopHoldStreams();
    this.stageState.isHolding = false;
    this.scheduleIdleReset(180, cancelled ? undefined : `${asset.name}（循环 ×${count}）`);
  }

  playCombo(steps: ComboStep[], loopCombo: boolean): void {
    this.stopAll();
    if (steps.length === 0) {
      return;
    }
    this.comboSessionId += 1;
    const sessionId = this.comboSessionId;
    this.comboState.isPlaying = true;

    const runStep = (stepIdx: number, repeatIdx: number): void => {
      if (sessionId !== this.comboSessionId) {
        return;
      }
      if (stepIdx >= steps.length) {
        if (loopCombo) {
          runStep(0, 1);
          return;
        }
        this.resetComboState();
        this.scheduleIdleReset(300, `已完成自定义连招（${steps.length} 步）`);
        return;
      }

      const step = steps[stepIdx];
      this.comboState.isPlaying = true;
      this.comboState.activeStepIndex = stepIdx;
      this.comboState.currentRepeat = repeatIdx;
      this.comboState.totalRepeat = step.repeatCount;
      this.comboState.activeLabel = step.isPause
        ? `静音停顿 ${step.gapMs}ms`
        : `${step.soundName} (${repeatIdx}/${step.repeatCount})`;

      let clipDurationMs = 0;
      if (step.isPause) {
        this.stopMeterAnimation();
        this.stageState.mood = 'idle';
        this.stageState.activeTitle = '连招 · 蓄力停顿';
        this.stageState.bubbleText = '……';
        this.stageState.intensity = 0.2;
      } else {
        const asset = this.assetMap.get(step.soundId);
        this.stageState.mood = step.mood;
        this.stageState.activeTitle = `连招 · ${step.soundName}`;
        this.stageState.bubbleText = `${step.onomatopoeia} (${repeatIdx}/${step.repeatCount})`;
        this.stageState.intensity = step.mood === 'hiss' ? 1.0 : 0.85;
        if (asset) {
          this.playNativeSound(asset.id, false, false);
          this.startMeterAnimation(asset);
          clipDurationMs = this.bakedDurMsMap.get(asset.id) ?? asset.effectiveDurationMs;
        } else {
          clipDurationMs = 800;
        }
        HapticFeedback.pulse(step.mood === 'hiss' ? 40 : 16, this.settingsState.hapticEnabled);
      }

      const waitMs = Math.max(120, clipDurationMs + step.gapMs);
      this.comboTimer = setTimeout(() => {
        if (sessionId !== this.comboSessionId) {
          return;
        }
        if (repeatIdx < step.repeatCount) {
          runStep(stepIdx, repeatIdx + 1);
        } else {
          runStep(stepIdx + 1, 1);
        }
      }, waitMs);
    };

    runStep(0, 1);
  }

  private resetComboState(): void {
    this.comboState.isPlaying = false;
    this.comboState.activeStepIndex = -1;
    this.comboState.currentRepeat = 0;
    this.comboState.totalRepeat = 0;
    this.comboState.activeLabel = '';
  }

  private stopComboOnly(): void {
    this.comboSessionId += 1;
    if (this.comboTimer !== -1) {
      clearTimeout(this.comboTimer);
      this.comboTimer = -1;
    }
    if (this.comboState.isPlaying) {
      this.resetComboState();
    }
  }

  stopAll(): void {
    this.playbackEpoch += 1;
    this.holdSessionId += 1;
    this.stopComboOnly();
    this.clearControlTimers();
    this.stopAllStreams();
    this.stopMeterAnimation();
    this.activePadHold = null;
    this.stageState.previewingSegmentId = '';
    this.stageState.mood = 'idle';
    this.stageState.activeTitle = this.stageState.engineReady
      ? `已停止 · ${this.stageState.loadedAssetCount} 段原声`
      : '已停止';
    this.stageState.bubbleText = '轻点哈气 · 长按蓄力';
    this.stageState.nangCount = 0;
    this.stageState.intensity = 0.12;
    this.stageState.isHolding = false;
  }
}

export const sharedSoundEngine: ISoundPlaybackEngine = new NativeSoundPoolEngine();
