import { curves, LengthMetrics } from '@kit.ArkUI';
import {
  AppSettingsState,
  ComboPlaybackState,
  ComboPreset,
  ComboStep,
  SoundAssetItem
} from '../model/SoundModels';
import { sharedSoundEngine } from '../engine/SoundEngine';
import { HapticFeedback } from '../engine/HapticFeedback';
import { SequencerViewModel } from '../viewmodel/SequencerViewModel';
import { LightEffectCache } from '../utils/LightEffects';

@ComponentV2
struct ComboStepItem {
  @Require @Param step: ComboStep;
  @Require @Param index: number;
  @Param isActive: boolean = false;
  @Param isDragging: boolean = false;
  @Param anyDragging: boolean = false;
  @Param lightEnabled: boolean = true;

  @Event onAdjustCount: (delta: number) => void = () => {};
  @Event onCycleRate: () => void = () => {};
  @Event onRemove: () => void = () => {};

  build() {
    Column({ space: 10 }) {
      // 顶部沉浸流光棱线（拖动浮起或执行中亮起专属高光）
      if (this.isDragging || this.isActive) {
        Column()
          .width('68%')
          .height(1.5)
          .linearGradient({
            angle: 90,
            colors: [
              ['#00FFFFFF', 0.0],
              [this.isDragging ? '#FFFF9F43' : this.step.accentColor, 0.5],
              ['#00FFFFFF', 1.0]
            ]
          })
          .margin({ top: -13, bottom: 1 })
      }

      // 第一行：拖拽把手 + 序号 + 完整标题 + 删除按钮
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.line_3_horizontal'))
          .fontSize(16)
          .fontColor([this.isDragging ? $r('app.color.brand_primary') : $r('app.color.text_tertiary')])
          .accessibilityLevel('no')

        Column() {
          Text(`${this.index + 1}`)
            .fontSize($r('app.float.font_caption'))
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .fontFeature('"tnum" on')
        }
        .width(24)
        .height(24)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.step.accentColor)
        .borderRadius($r('app.float.radius_sm'))
        .shadow({
          radius: this.isDragging || this.isActive ? 10 : 0,
          color: this.step.accentColor,
          offsetX: 0,
          offsetY: 0
        })

        Text(this.step.soundName)
          .fontSize($r('app.float.font_body'))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .enableAutoSpacing(true)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Row() {
          SymbolGlyph($r('sys.symbol.trash'))
            .fontSize(14)
            .fontColor([$r('app.color.status_danger')])
        }
        .width(28)
        .height(28)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.surface_inset'))
        .borderRadius($r('app.float.radius_sm'))
        .responseRegion({ x: -6, y: -6, width: 40, height: 40 })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('删除当前步骤')
        .onClick(() => {
          this.onRemove();
        })
      }
      .width('100%')

      // 第二行：倍速胶囊/间隔信息（左）+ 步进器（右，40vp 人因触控热区）
      Row({ space: 8 }) {
        if (!this.step.isPause) {
          Text(`${this.step.rate.toFixed(2)}x`)
            .fontSize($r('app.float.font_micro'))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.brand_accent_orange'))
            .fontFeature('"tnum" on')
            .backgroundColor($r('app.color.chip_orange_bg'))
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius($r('app.float.radius_sm'))
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText(`切换当前步倍速，当前 ${this.step.rate.toFixed(2)} 倍`)
            .onClick(() => {
              this.onCycleRate();
            })

          Text(`间隔 ${this.step.gapMs}ms`)
            .fontSize($r('app.float.font_micro'))
            .fontColor($r('app.color.text_secondary'))
            .fontFeature('"tnum" on')
            .enableAutoSpacing(true)
        } else {
          Text('静音等待时长')
            .fontSize($r('app.float.font_micro'))
            .fontColor($r('app.color.text_secondary'))
        }

        Blank()

        Row({ space: 6 }) {
          Row() {
            SymbolGlyph($r('sys.symbol.minus'))
              .fontSize(13)
              .fontColor([$r('app.color.text_primary')])
          }
          .width(28)
          .height(28)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .backgroundColor($r('app.color.surface_card_elevated'))
          .borderRadius($r('app.float.radius_sm'))
          .border({ width: 0.8, color: $r('app.color.border_subtle') })
          .responseRegion({ x: -6, y: -6, width: 40, height: 40 })
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText(this.step.isPause ? '减少停顿时间' : '减少重复次数')
          .onClick(() => {
            this.onAdjustCount(-1);
          })

          Text(this.step.isPause ? `${this.step.gapMs}ms` : `×${this.step.repeatCount}`)
            .fontSize($r('app.float.font_caption'))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .fontFeature('"tnum" on')
            .constraintSize({ minWidth: 46 })
            .textAlign(TextAlign.Center)

          Row() {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(13)
              .fontColor([$r('app.color.text_primary')])
          }
          .width(28)
          .height(28)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .backgroundColor($r('app.color.surface_card_elevated'))
          .borderRadius($r('app.float.radius_sm'))
          .border({ width: 0.8, color: $r('app.color.border_subtle') })
          .responseRegion({ x: -6, y: -6, width: 40, height: 40 })
          .accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText(this.step.isPause ? '增加停顿时间' : '增加重复次数')
          .onClick(() => {
            this.onAdjustCount(1);
          })
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding(13)
    // 拖拽浮起时启用通透琉璃磨砂质感，其余卡片退后形成景深聚焦
    .backgroundColor(
      this.isDragging
        ? $r('app.color.surface_card_pressed')
        : (this.isActive ? $r('app.color.chip_orange_bg') : $r('app.color.surface_card'))
    )
    .backgroundBlurStyle(this.isDragging ? BlurStyle.COMPONENT_THICK : BlurStyle.NONE)
    .borderRadius($r('app.float.radius_md'))
    .border({
      width: this.isDragging || this.isActive ? 1.2 : 0.8,
      color: this.isDragging
        ? $r('app.color.brand_accent_orange')
        : (this.isActive ? this.step.accentColor : $r('app.color.border_subtle'))
    })
    .shadow({
      radius: this.isDragging ? 24 : 6,
      color: this.isDragging ? '#55FF6B2C' : $r('app.color.shadow_ambient'),
      offsetX: 0,
      offsetY: this.isDragging ? 8 : 2
    })
    .scale({
      x: this.isDragging ? 1.025 : (this.anyDragging ? 0.98 : 1.0),
      y: this.isDragging ? 1.025 : (this.anyDragging ? 0.98 : 1.0)
    })
    .opacity(this.anyDragging && !this.isDragging ? 0.72 : 1.0)
    .animation({
      curve: curves.springMotion(0.28, 0.8)
    })
    .visualEffect(
      this.isDragging
        ? LightEffectCache.activeEmitter(this.step.accentColor, 1.7, this.lightEnabled)
        : (this.isActive
          ? LightEffectCache.activeEmitter(this.step.accentColor, 1.5, this.lightEnabled)
          : LightEffectCache.featherBorder(this.lightEnabled))
    )
    .accessibilityDescription('长按上下拖动可自由调整连招顺序')
  }
}

@ComponentV2
export struct SequencerPage {
  @Require @Param comboState: ComboPlaybackState;
  @Require @Param viewModel: SequencerViewModel;
  @Require @Param settings: AppSettingsState;

  @Local draggingUid: string = '';

  @Computed
  get appendableAssets(): SoundAssetItem[] {
    const _v = sharedSoundEngine.stageState.libraryVersion;
    return sharedSoundEngine.soundAssets.slice(0);
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 1500 });
    } catch (_err) {
      // 忽略异常环境
    }
  }

  build() {
    Column({ space: 10 }) {
      // 1. 顶部固定区（左右 16vp 边距）
      Column({ space: 10 }) {
        Column({ space: 8 }) {
          Row() {
            Text('预设连招')
              .fontSize($r('app.float.font_body'))
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Blank()
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.plus'))
                  .fontSize(12)
                  .fontColor([$r('app.color.brand_accent_orange')])
                Text('保存当前')
                  .fontSize($r('app.float.font_caption'))
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.brand_accent_orange'))
              }
              .padding({ left: 10, right: 10, top: 3, bottom: 3 })
            }
            .height(32)
            .backgroundColor($r('app.color.chip_orange_bg'))
            .responseRegion({ x: -6, y: -4, width: 96, height: 40 })
            .onClick(() => {
              const savedName = this.viewModel.saveCurrentAsPreset();
              if (savedName !== null) {
                this.showToast(`已保存「${savedName}」`);
              } else {
                this.showToast('请先添加至少 1 个连招音块');
              }
            })
          }
          .width('100%')

          Scroll() {
            Row({ space: 8 }) {
              Repeat<ComboPreset>(this.viewModel.presets)
                .each((obj: RepeatItem<ComboPreset>) => {
                  Text(obj.item.name)
                    .fontSize($r('app.float.font_caption'))
                    .fontWeight(
                      this.viewModel.selectedPresetId === obj.item.id
                        ? FontWeight.Bold
                        : FontWeight.Medium
                    )
                    .fontColor(
                      this.viewModel.selectedPresetId === obj.item.id
                        ? '#FFFFFF'
                        : $r('app.color.text_secondary')
                    )
                    .linearGradient({
                      angle: 135,
                      colors: this.viewModel.selectedPresetId === obj.item.id
                        ? [['#FF8E3C', 0.0], ['#E84F1C', 1.0]]
                        : [[$r('app.color.surface_pill_top'), 0.0], [$r('app.color.surface_pill_bottom'), 1.0]]
                    })
                    .padding({ left: 13, right: 13, top: 8, bottom: 8 })
                    .borderRadius($r('app.float.radius_lg'))
                    .border({
                      width: 0.8,
                      color: this.viewModel.selectedPresetId === obj.item.id ? '#36FFE0C2' : $r('app.color.border_subtle')
                    })
                    .accessibilityRole(AccessibilityRoleType.BUTTON)
                    .accessibilityText(`载入预设：${obj.item.name}`)
                    .onClick(() => {
                      this.viewModel.selectPreset(obj.item);
                      this.showToast(`已载入「${obj.item.name}」`);
                    })
                })
                .key((item: ComboPreset) => item.id)
            }
            .padding({ left: 2, right: 18, top: 2, bottom: 2 })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(24) })
          .width('100%')
        }
        .width('100%')
        .padding(12)
        .backgroundColor($r('app.color.surface_card'))
        .borderRadius($r('app.float.radius_lg'))
        .border({ width: 0.8, color: $r('app.color.border_subtle') })
        .visualEffect(LightEffectCache.featherBorder(this.settings.immersiveLightEnabled))

        if (this.comboState.isPlaying) {
          Row({ space: 8 }) {
            Column()
              .width(8)
              .height(8)
              .borderRadius($r('app.float.radius_xs'))
              .backgroundColor($r('app.color.brand_primary'))
            Text(`连招执行中：${this.comboState.activeLabel}`)
              .fontSize($r('app.float.font_caption'))
              .fontColor($r('app.color.text_primary'))
              .enableAutoSpacing(true)
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 7, bottom: 7 })
          .backgroundColor($r('app.color.chip_orange_bg'))
          .borderRadius($r('app.float.radius_md'))
          .border({ width: 0.8, color: $r('app.color.brand_primary') })
        }

        Row({ space: 8 }) {
          Text(`连招序列 (${this.viewModel.steps.length} 步)`)
            .fontSize($r('app.float.font_body'))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .fontFeature('"tnum" on')
            .enableAutoSpacing(true)
          Text('长按卡片拖动排序')
            .fontSize($r('app.float.font_micro'))
            .fontColor($r('app.color.brand_accent_orange'))
            .backgroundColor($r('app.color.chip_orange_bg'))
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius($r('app.float.radius_xs'))
          Blank()
          if (this.viewModel.steps.length > 0) {
            Text('清空')
              .fontSize($r('app.float.font_caption'))
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.status_danger'))
              .responseRegion({ x: -10, y: -10, width: 48, height: 40 })
              .accessibilityRole(AccessibilityRoleType.BUTTON)
              .accessibilityText('清空全部连招步骤')
              .onClick(() => {
                this.viewModel.clearSteps();
                this.showToast('已清空连招队列');
              })
          }
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      // 2. 中部专属拖拽区：List 全宽铺开 + clip(false) + ListItem 内留 16vp 呼吸边距，
      //    彻底解决放大浮起和外发光被 List 裁切平边的问题！
      if (this.viewModel.steps.length === 0) {
        Column({ space: 6 }) {
          Text('连招队列为空')
            .fontSize($r('app.float.font_body'))
            .fontColor($r('app.color.text_primary'))
          Text('点击下方横滑音块芯片即可拼装专属连招')
            .fontSize($r('app.float.font_caption'))
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')
        .layoutWeight(1)
        .margin({ left: 16, right: 16 })
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.surface_inset'))
        .borderRadius(18)
        .border({ width: 1, style: BorderStyle.Dashed, color: $r('app.color.border_subtle') })
      } else {
        List({ space: 10 }) {
          ForEach(this.viewModel.steps, (step: ComboStep, index: number) => {
            ListItem() {
              ComboStepItem({
                step: step,
                index: index,
                isActive: this.comboState.isPlaying && this.comboState.activeStepIndex === index,
                isDragging: this.draggingUid === step.uid,
                anyDragging: this.draggingUid.length > 0,
                lightEnabled: this.settings.immersiveLightEnabled,
                onAdjustCount: (delta: number) => {
                  this.viewModel.adjustStepCount(step, delta);
                },
                onCycleRate: () => {
                  this.viewModel.cycleStepRate(step);
                },
                onRemove: () => {
                  this.viewModel.removeStep(index);
                }
              })
            }
            .padding({ left: 16, right: 16 })
            .zIndex(this.draggingUid === step.uid ? 10 : 1)
          }, (step: ComboStep) => step.uid)
            .onMove(
              (from: number, to: number) => {
                this.viewModel.reorderStep(from, to);
              },
              {
                onLongPress: (idx: number) => {
                  if (idx >= 0 && idx < this.viewModel.steps.length) {
                    this.draggingUid = this.viewModel.steps[idx].uid;
                  }
                  HapticFeedback.pulse(26, this.settings.hapticEnabled);
                },
                onMoveThrough: (_from: number, _to: number) => {
                  HapticFeedback.pulse(10, this.settings.hapticEnabled);
                },
                onDrop: (_idx: number) => {
                  this.draggingUid = '';
                }
              }
            )
        }
        .layoutWeight(1)
        .width('100%')
        .clip(true)
        .contentStartOffset(6)
        .contentEndOffset(14)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }

      // 3. 底部固定操作区（左右 16vp 边距，避让底部悬浮 HdsTabs 胶囊）
      Column({ space: 8 }) {
        Scroll() {
          Row({ space: 7 }) {
            Text('+ 停顿')
              .fontSize($r('app.float.font_caption'))
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .padding({ left: 11, right: 11, top: 6, bottom: 6 })
              .backgroundColor($r('app.color.surface_card_elevated'))
              .borderRadius($r('app.float.radius_md'))
              .border({ width: 0.8, color: $r('app.color.border_subtle') })
              .onClick(() => {
                this.viewModel.appendPauseStep();
                this.showToast('已插入 350ms 停顿');
              })

            Repeat<SoundAssetItem>(this.appendableAssets)
              .each((obj: RepeatItem<SoundAssetItem>) => {
                Row({ space: 5 }) {
                  Column()
                    .width(7)
                    .height(7)
                    .borderRadius($r('app.float.radius_xs'))
                    .backgroundColor(obj.item.accentColor)
                  Text(`+ ${obj.item.name}`)
                    .fontSize($r('app.float.font_caption'))
                    .fontColor($r('app.color.text_primary'))
                }
                .padding({ left: 11, right: 11, top: 6, bottom: 6 })
                .backgroundColor($r('app.color.surface_card_elevated'))
                .borderRadius($r('app.float.radius_md'))
                .border({ width: 0.8, color: $r('app.color.border_subtle') })
                .onClick(() => {
                  this.viewModel.appendSoundStep(obj.item);
                  this.showToast(`已追加「${obj.item.name}」`);
                })
              })
              .key((item: SoundAssetItem) => `add_${item.id}`)
          }
          .padding({ left: 2, right: 18 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(24) })
        .width('100%')

        Row({ space: 12 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.repeat'))
              .fontSize(16)
              .fontColor([this.viewModel.loopCombo ? $r('app.color.brand_primary') : $r('app.color.text_secondary')])
            Text('循环')
              .fontSize($r('app.float.font_caption'))
              .fontColor($r('app.color.text_secondary'))
            Toggle({ type: ToggleType.Switch, isOn: this.viewModel.loopCombo })
              .selectedColor($r('app.color.brand_primary'))
              .onChange((isOn: boolean) => {
                this.viewModel.loopCombo = isOn;
              })
          }

          Button({ type: ButtonType.Capsule }) {
            Row({ space: 6 }) {
              SymbolGlyph(this.comboState.isPlaying ? $r('sys.symbol.stop_circle_fill') : $r('sys.symbol.play_fill'))
                .fontSize(18)
                .fontColor(['#FFFFFF'])
              Text(this.comboState.isPlaying ? '停止连招' : '试听连招')
                .fontSize($r('app.float.font_body'))
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
            }
          }
          .layoutWeight(1)
          .height(40)
          .backgroundColor(this.comboState.isPlaying ? $r('app.color.status_danger') : $r('app.color.brand_primary'))
          .onClick(() => {
            if (this.viewModel.steps.length === 0 && !this.comboState.isPlaying) {
              this.showToast('请先添加至少 1 个音块');
              return;
            }
            this.viewModel.togglePlayback();
          })
        }
        .width('100%')
        .padding({ left: 14, right: 10, top: 8, bottom: 8 })
        .borderRadius($r('app.float.radius_xl'))
        .backgroundColor($r('app.color.surface_card'))
        .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
        .border({ width: 0.8, color: $r('app.color.border_glass_highlight') })
        .shadow({ radius: 16, color: $r('app.color.shadow_elevated'), offsetX: 0, offsetY: 6 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 92 })
    }
    .width('100%')
    .height('100%')
    .padding({ top: 6 })
  }
}
