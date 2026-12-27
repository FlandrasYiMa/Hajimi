export type SoundCategory = 'all' | 'laowu' | 'hiss' | 'growl' | 'kitten' | 'custom';

export type CatMood = 'idle' | 'attack' | 'loop' | 'hiss';

export type SegmentStage = 'attack' | 'loop' | 'release' | 'oneshot';

export type PadTriggerMode = 'oneshot' | 'hold_loop';

export interface CategoryTab {
  id: SoundCategory;
  label: string;
}

export interface HoldLoopOption {
  soundId: string;
  label: string;
  onomatopoeia: string;
}

/**
 * 沉浸舞台手势预设（同时定义轻点 + 长按三段式绑定）
 */
export interface StageGesturePreset {
  id: string;
  name: string;
  tapSoundId: string;
  holdAttackSoundId: string; // 空字符串表示跳过起音，长按直接进循环
  holdLoopSoundId: string;
  holdReleaseSoundId: string; // 空字符串表示松手直接停止，无收尾爆发
  isCustom?: boolean;
}

export interface PersistedStageConfig {
  activePresetId: string;
  tapSoundId: string;
  holdAttackSoundId: string;
  holdLoopSoundId: string;
  holdReleaseSoundId: string;
  customPresets: StageGesturePreset[];
}

/**
 * 统一音源与分段配置模型（Single Source of Truth）
 * 哈气音板与分段素材页共享同一份 @ObservedV2 实例，
 * 在分段页调整 startMs / endMs / crossfadeMs / mode 后立即实装到音板与底层 PCM 引擎！
 */
@ObservedV2
export class SoundAssetItem {
  public readonly id: string;
  public readonly name: string;
  public readonly subtitle: string;
  public readonly tag: string;
  public readonly packName: string;
  public readonly stage: SegmentStage;
  public readonly category: SoundCategory;
  public readonly accentColor: string;
  public readonly mood: CatMood;
  public readonly onomatopoeia: string;
  public readonly segmentFile: string;
  public readonly totalDurationMs: number;
  public readonly defaultStartMs: number;
  public readonly defaultEndMs: number;
  public readonly defaultCrossfadeMs: number;
  public readonly defaultMode: PadTriggerMode;
  public readonly waveformPreview: number[];
  public readonly isUserCustom: boolean;
  public readonly customFilePath: string;
  public readonly isDirectEncoded: boolean;

  @Trace public startMs: number;
  @Trace public endMs: number;
  @Trace public crossfadeMs: number;
  @Trace public mode: PadTriggerMode;
  @Trace public isCustomTrimmed: boolean = false;
  @Trace public isAssetReady: boolean = true;

  constructor(
    id: string,
    name: string,
    subtitle: string,
    tag: string,
    packName: string,
    stage: SegmentStage,
    category: SoundCategory,
    accentColor: string,
    mood: CatMood,
    onomatopoeia: string,
    mode: PadTriggerMode,
    segmentFile: string,
    totalDurationMs: number,
    startMs: number,
    endMs: number,
    crossfadeMs: number,
    waveformPreview: number[],
    isUserCustom: boolean = false,
    customFilePath: string = '',
    isDirectEncoded: boolean = false
  ) {
    this.id = id;
    this.name = name;
    this.subtitle = subtitle;
    this.tag = tag;
    this.packName = packName;
    this.stage = stage;
    this.category = category;
    this.accentColor = accentColor;
    this.mood = mood;
    this.onomatopoeia = onomatopoeia;
    this.mode = mode;
    this.defaultMode = mode;
    this.segmentFile = segmentFile;
    this.totalDurationMs = totalDurationMs;
    this.startMs = startMs;
    this.endMs = endMs;
    this.crossfadeMs = crossfadeMs;
    this.defaultStartMs = startMs;
    this.defaultEndMs = endMs;
    this.defaultCrossfadeMs = crossfadeMs;
    this.waveformPreview = waveformPreview;
    this.isUserCustom = isUserCustom;
    this.customFilePath = customFilePath;
    this.isDirectEncoded = isDirectEncoded;
  }

  get effectiveDurationMs(): number {
    return Math.max(80, this.endMs - this.startMs);
  }
}

export interface PersistedSegmentPatch {
  id: string;
  startMs: number;
  endMs: number;
  crossfadeMs: number;
  mode: PadTriggerMode;
}

export interface PersistedCustomAsset {
  id: string;
  name: string;
  tag: string;
  filePath: string;
  totalDurationMs: number;
  startMs: number;
  endMs: number;
  crossfadeMs: number;
  mode: PadTriggerMode;
  waveformPreview: number[];
  isDirectEncoded: boolean;
}

@ObservedV2
export class ComboStep {
  public readonly uid: string;
  public readonly soundId: string;
  public readonly soundName: string;
  public readonly accentColor: string;
  public readonly mood: CatMood;
  public readonly onomatopoeia: string;
  public readonly isPause: boolean;

  @Trace public repeatCount: number;
  @Trace public gapMs: number;
  @Trace public rate: number;

  constructor(
    uid: string,
    soundId: string,
    soundName: string,
    accentColor: string,
    mood: CatMood,
    onomatopoeia: string,
    isPause: boolean,
    repeatCount: number,
    gapMs: number,
    rate: number
  ) {
    this.uid = uid;
    this.soundId = soundId;
    this.soundName = soundName;
    this.accentColor = accentColor;
    this.mood = mood;
    this.onomatopoeia = onomatopoeia;
    this.isPause = isPause;
    this.repeatCount = repeatCount;
    this.gapMs = gapMs;
    this.rate = rate;
  }

  cloneWithUid(newUid: string): ComboStep {
    return new ComboStep(
      newUid,
      this.soundId,
      this.soundName,
      this.accentColor,
      this.mood,
      this.onomatopoeia,
      this.isPause,
      this.repeatCount,
      this.gapMs,
      this.rate
    );
  }
}

export interface ComboPreset {
  id: string;
  name: string;
  description: string;
  steps: ComboStep[];
}

export type AppColorMode = 'auto' | 'light' | 'dark';

/**
 * 全局声学与交互设置状态（统一移入设置页管理）
 */
@ObservedV2
export class AppSettingsState {
  @Trace public playbackRate: number = 1.0;
  @Trace public naturalJitter: boolean = true;
  @Trace public hapticEnabled: boolean = true;
  @Trace public masterVolume: number = 0.92;
  @Trace public immersiveLightEnabled: boolean = true;
  @Trace public colorMode: AppColorMode = 'auto';
}

@ObservedV2
export class StageStatusState {
  @Trace public mood: CatMood = 'idle';
  @Trace public activeTitle: string = '正在加载真猫原声…';
  @Trace public bubbleText: string = '轻点哈气 · 长按蓄力';
  @Trace public nangCount: number = 0;
  @Trace public intensity: number = 0.12;
  @Trace public bars: number[] = [12, 16, 14, 18, 14, 16, 12, 15, 13, 14];
  @Trace public isHolding: boolean = false;
  @Trace public lastComboSummary: string = '';
  @Trace public engineReady: boolean = false;
  @Trace public loadedAssetCount: number = 0;
  @Trace public activeStagePresetId: string = 'stage_laowu_classic';
  @Trace public tapSoundId: string = 'hiss_pure_burst';
  @Trace public holdAttackSoundId: string = 'wao_laowu_attack';
  @Trace public holdLoopSoundId: string = 'neige_loop';
  @Trace public holdReleaseSoundId: string = 'hiss_pure_burst';
  @Trace public stagePresets: StageGesturePreset[] = [];
  @Trace public previewingSegmentId: string = '';
  @Trace public isStageEditorOpen: boolean = false;
  @Trace public isTrimmerOpen: boolean = false;
  @Trace public libraryVersion: number = 0;
  @Trace public customAssetCount: number = 0;
  @Trace public cacheSizeKb: number = 0;
  @Trace public customStorageKb: number = 0;
  @Trace public isRecording: boolean = false;
  @Trace public recordingDurationMs: number = 0;
  @Trace public recordingLevel: number = 0;
}

@ObservedV2
export class ComboPlaybackState {
  @Trace public isPlaying: boolean = false;
  @Trace public activeStepIndex: number = -1;
  @Trace public currentRepeat: number = 0;
  @Trace public totalRepeat: number = 0;
  @Trace public activeLabel: string = '';
}
