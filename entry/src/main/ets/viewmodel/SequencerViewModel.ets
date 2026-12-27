import {
  ComboPreset,
  ComboStep,
  SoundAssetItem
} from '../model/SoundModels';
import { createDefaultComboPresets } from '../data/DefaultSoundLibrary';
import { sharedSoundEngine } from '../engine/SoundEngine';

/**
 * MVVM ViewModel：自定义连招编排业务逻辑
 */
@ObservedV2
export class SequencerViewModel {
  @Trace public presets: ComboPreset[] = createDefaultComboPresets();
  @Trace public selectedPresetId: string = '';
  @Trace public steps: ComboStep[] = [];
  @Trace public loopCombo: boolean = false;

  private uidCounter: number = 100;

  constructor() {
    if (this.presets.length > 0) {
      this.selectedPresetId = this.presets[0].id;
      this.steps = this.cloneStepList(this.presets[0].steps);
    }
  }

  private cloneStepList(list: ComboStep[]): ComboStep[] {
    const result: ComboStep[] = [];
    for (let i = 0; i < list.length; i++) {
      this.uidCounter += 1;
      result.push(list[i].cloneWithUid(`step_${this.uidCounter}`));
    }
    return result;
  }

  @Computed
  get currentPresetDescription(): string {
    for (let i = 0; i < this.presets.length; i++) {
      if (this.presets[i].id === this.selectedPresetId) {
        return this.presets[i].description;
      }
    }
    return '点击下方素材自由拼装专属猫咪哈气连招';
  }

  selectPreset(preset: ComboPreset): void {
    sharedSoundEngine.stopAll();
    this.selectedPresetId = preset.id;
    this.steps = this.cloneStepList(preset.steps);
  }

  appendSoundStep(asset: SoundAssetItem): void {
    this.uidCounter += 1;
    this.steps.push(new ComboStep(
      `step_${this.uidCounter}`,
      asset.id,
      asset.name,
      asset.accentColor,
      asset.mood,
      asset.onomatopoeia,
      false,
      asset.mode === 'hold_loop' ? 2 : 1,
      asset.mode === 'hold_loop' ? 40 : 120,
      1.0
    ));
  }

  appendPauseStep(): void {
    this.uidCounter += 1;
    this.steps.push(new ComboStep(
      `pause_${this.uidCounter}`,
      'pause',
      '静音蓄力停顿',
      '#64748B',
      'idle',
      '……',
      true,
      1,
      350,
      1.0
    ));
  }

  adjustStepCount(step: ComboStep, delta: number): void {
    if (step.isPause) {
      step.gapMs = Math.min(2000, Math.max(100, step.gapMs + delta * 100));
    } else {
      step.repeatCount = Math.min(20, Math.max(1, step.repeatCount + delta));
    }
  }

  cycleStepRate(step: ComboStep): void {
    if (step.rate < 0.9) {
      step.rate = 1.0;
    } else if (step.rate < 1.2) {
      step.rate = 1.3;
    } else if (step.rate < 1.55) {
      step.rate = 1.6;
    } else {
      step.rate = 0.75;
    }
  }

  moveStepUp(index: number): void {
    this.reorderStep(index, index - 1);
  }

  reorderStep(from: number, to: number): void {
    if (
      from === to ||
      from < 0 ||
      to < 0 ||
      from >= this.steps.length ||
      to >= this.steps.length
    ) {
      return;
    }
    const removed = this.steps.splice(from, 1);
    if (removed.length > 0) {
      this.steps.splice(to, 0, removed[0]);
    }
  }

  removeStep(index: number): void {
    if (index < 0 || index >= this.steps.length) {
      return;
    }
    this.steps.splice(index, 1);
  }

  clearSteps(): void {
    sharedSoundEngine.stopAll();
    this.steps.splice(0, this.steps.length);
  }

  saveCurrentAsPreset(): string | null {
    if (this.steps.length === 0) {
      return null;
    }
    const customIndex = this.presets.length - 4 + 1;
    const newId = `custom_preset_${Date.now()}`;
    const name = `我的哈气连招 #${Math.max(1, customIndex)}`;
    const newPreset: ComboPreset = {
      id: newId,
      name: name,
      description: `自定义编排 · 共 ${this.steps.length} 个音块`,
      steps: this.cloneStepList(this.steps)
    };
    this.presets.push(newPreset);
    this.selectedPresetId = newId;
    return name;
  }

  togglePlayback(): void {
    if (sharedSoundEngine.comboState.isPlaying) {
      sharedSoundEngine.stopAll();
    } else {
      sharedSoundEngine.playCombo(this.steps, this.loopCombo);
    }
  }
}
