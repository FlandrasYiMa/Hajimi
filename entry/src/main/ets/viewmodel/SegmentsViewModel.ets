import { PadTriggerMode, SoundAssetItem } from '../model/SoundModels';
import { sharedSoundEngine } from '../engine/SoundEngine';

/**
 * MVVM ViewModel：直接操作统一数据源 sharedSoundEngine.soundAssets，
 * 拖动滑块带轻量防抖自动热烘焙 SoundPool，并支持一键实装持久化！
 */
@ObservedV2
export class SegmentsViewModel {
  public readonly assets: SoundAssetItem[] = sharedSoundEngine.soundAssets;
  @Trace public selectedIndex: number = 1;

  private rebakeTimer: number = -1;

  @Computed
  get selectedAsset(): SoundAssetItem {
    const _v = sharedSoundEngine.stageState.libraryVersion;
    if (this.assets.length === 0) {
      return this.assets[0];
    }
    const safeIdx = Math.max(0, Math.min(this.selectedIndex, this.assets.length - 1));
    return this.assets[safeIdx];
  }

  @Computed
  get customCount(): number {
    const _v = sharedSoundEngine.stageState.libraryVersion;
    let count = 0;
    for (let i = 0; i < this.assets.length; i++) {
      if (this.assets[i].isCustomTrimmed) {
        count += 1;
      }
    }
    return count;
  }

  selectAsset(index: number): void {
    if (index >= 0 && index < this.assets.length) {
      this.selectedIndex = index;
    }
  }

  selectAssetById(assetId: string): void {
    for (let i = 0; i < this.assets.length; i++) {
      if (this.assets[i].id === assetId) {
        this.selectedIndex = i;
        return;
      }
    }
  }

  private scheduleRebake(asset: SoundAssetItem): void {
    asset.isCustomTrimmed = (
      asset.startMs !== asset.defaultStartMs ||
      asset.endMs !== asset.defaultEndMs ||
      asset.crossfadeMs !== asset.defaultCrossfadeMs ||
      asset.mode !== asset.defaultMode
    );
    if (this.rebakeTimer !== -1) {
      clearTimeout(this.rebakeTimer);
    }
    this.rebakeTimer = setTimeout(() => {
      sharedSoundEngine.applyAssetSegmentChange(asset);
    }, 180);
  }

  updateStartMs(val: number): void {
    const asset = this.selectedAsset;
    const safeVal = Math.min(Math.round(val), asset.endMs - 80);
    asset.startMs = Math.max(0, safeVal);
    this.scheduleRebake(asset);
  }

  updateEndMs(val: number): void {
    const asset = this.selectedAsset;
    const safeVal = Math.max(Math.round(val), asset.startMs + 80);
    asset.endMs = Math.min(asset.totalDurationMs, safeVal);
    this.scheduleRebake(asset);
  }

  updateCrossfadeMs(val: number): void {
    const asset = this.selectedAsset;
    asset.crossfadeMs = Math.round(val);
    this.scheduleRebake(asset);
  }

  updateTriggerMode(mode: PadTriggerMode): void {
    const asset = this.selectedAsset;
    asset.mode = mode;
    this.scheduleRebake(asset);
  }

  applyAndSaveSelected(): void {
    if (this.rebakeTimer !== -1) {
      clearTimeout(this.rebakeTimer);
      this.rebakeTimer = -1;
    }
    const asset = this.selectedAsset;
    sharedSoundEngine.applyAssetSegmentChange(asset).then(() => {
      sharedSoundEngine.saveSegmentPatches();
    });
  }

  resetSelectedToDefault(): void {
    if (this.rebakeTimer !== -1) {
      clearTimeout(this.rebakeTimer);
      this.rebakeTimer = -1;
    }
    const asset = this.selectedAsset;
    asset.startMs = asset.defaultStartMs;
    asset.endMs = asset.defaultEndMs;
    asset.crossfadeMs = asset.defaultCrossfadeMs;
    asset.mode = asset.defaultMode;
    sharedSoundEngine.applyAssetSegmentChange(asset).then(() => {
      sharedSoundEngine.saveSegmentPatches();
    });
  }

  togglePreviewSelected(): void {
    sharedSoundEngine.previewSegmentLoop(this.selectedAsset);
  }
}
