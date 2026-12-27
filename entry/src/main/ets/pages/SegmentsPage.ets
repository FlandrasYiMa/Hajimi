import { curves, LengthMetrics } from '@kit.ArkUI';
import {
  AppSettingsState,
  CategoryTab,
  SoundAssetItem,
  SoundCategory,
  StageStatusState
} from '../model/SoundModels';
import { CATEGORY_TABS } from '../data/DefaultSoundLibrary';
import { sharedSoundEngine } from '../engine/SoundEngine';
import { SegmentsViewModel } from '../viewmodel/SegmentsViewModel';
import { LightEffectCache } from '../utils/LightEffects';
import { MiniCatStatusBar } from '../components/CatStageCard';

const SCROLL_CANCEL_SLOP_VP = 12;

/**
 * 音库与分段一体化音块卡片：
 * - 轻点直接播放，可长按音源支持按住无缝循环（内置防误触滑动阈值）；
 * - 右上角独立「剪辑」图标按钮一键展开该音源的波形分段编辑器，不与播放手势冲突。
 */
@ComponentV2
struct LibrarySoundPadItem {
  @Require @Param asset: SoundAssetItem;
  @Param isPressed: boolean = false;
  @Param isSelectedForTrim: boolean = false;
  @Param lightEnabled: boolean = true;
  @Event onVisualPress: (assetId: string) => void = () => {};
  @Event onVisualRelease: () => void = () => {};
  @Event onClickPlay: (asset: SoundAssetItem) => void = () => {};
  @Event onHoldStart: (asset: SoundAssetItem) => void = () => {};
  @Event onHoldEnd: (asset: SoundAssetItem, cancelled: boolean) => void = () => {};
  @Event onOpenTrim: (asset: SoundAssetItem) => void = () => {};

  private touchStartX: number = 0;
  private touchStartY: number = 0;
  private movedAsScroll: boolean = false;
  private holdActive: boolean = false;
  private holdDelayTimer: number = -1;

  private clearHoldTimer(): void {
    if (this.holdDelayTimer !== -1) {
      clearTimeout(this.holdDelayTimer);
      this.holdDelayTimer = -1;
    }
  }

  aboutToDisappear(): void {
    this.clearHoldTimer();
  }

  build() {
    Column({ space: 7 }) {
      Row({ space: 6 }) {
        Text(this.asset.mode === 'hold_loop' ? '可长按' : this.asset.tag)
          .fontSize($r('app.float.font_micro'))
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor(this.asset.accentColor)
          .padding({ left: 7, right: 7, top: 2, bottom: 2 })
          .borderRadius($r('app.float.radius_xs'))

        if (this.asset.isCustomTrimmed) {
          Text('已分段')
            .fontSize($r('app.float.font_micro'))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.brand_accent_cyan'))
            .backgroundColor($r('app.color.chip_cyan_bg'))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius($r('app.float.radius_xs'))
        }

        Blank()

        // 独立剪辑入口按钮（阻止事件冒泡至卡片播放触控 + 40vp 舒适触控热区）
        Row() {
          SymbolGlyph($r('sys.symbol.waveform_cut'))
            .fontSize(13)
            .fontColor([
              this.isSelectedForTrim ? '#FFFFFF' : $r('app.color.text_secondary')
            ])
        }
        .width(26)
        .height(26)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .borderRadius(13)
        .backgroundColor(
          this.isSelectedForTrim
            ? this.asset.accentColor
            : $r('app.color.surface_inset')
        )
        .border({
          width: 0.8,
          color: this.isSelectedForTrim ? '#55FFFFFF' : $r('app.color.border_subtle')
        })
        .responseRegion({ x: -7, y: -7, width: 40, height: 40 })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText(`剪辑 ${this.asset.name} 分段`)
        .onTouch((event: TouchEvent) => {
          event.stopPropagation();
        })
        .onClick(() => {
          this.onOpenTrim(this.asset);
        })
      }
      .width('100%')

      Text(this.asset.name)
        .fontSize($r('app.float.font_body'))
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .enableAutoSpacing(true)
        .width('100%')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Row({ space: 6 }) {
        Text(this.asset.onomatopoeia)
          .fontSize($r('app.float.font_micro'))
          .fontColor($r('app.color.text_secondary'))
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Text(`${(this.asset.effectiveDurationMs / 1000).toFixed(1)}s`)
          .fontSize($r('app.float.font_micro'))
          .fontFeature('"tnum" on')
          .fontColor(
            this.asset.isCustomTrimmed
              ? $r('app.color.brand_accent_cyan')
              : $r('app.color.text_tertiary')
          )
      }
      .width('100%')
    }
    .width('100%')
    .padding(12)
    .linearGradient({
      angle: 180,
      colors: this.isPressed
        ? [[$r('app.color.surface_card_pressed'), 0.0], [$r('app.color.surface_card_elevated'), 1.0]]
        : [[$r('app.color.surface_pill_top'), 0.0], [$r('app.color.surface_pill_bottom'), 1.0]]
    })
    .borderRadius($r('app.float.radius_md'))
    .border({
      width: this.isPressed || this.isSelectedForTrim ? 1.2 : 0.8,
      color: this.isPressed || this.isSelectedForTrim ? this.asset.accentColor : $r('app.color.border_subtle')
    })
    .shadow({
      radius: this.isPressed ? 16 : (this.isSelectedForTrim ? 10 : 6),
      color: this.isPressed
        ? this.asset.accentColor
        : $r('app.color.shadow_ambient'),
      offsetX: 0,
      offsetY: this.isPressed ? 0 : 2
    })
    .visualEffect(
      this.isPressed
        ? LightEffectCache.activeEmitter(this.asset.accentColor, 1.5, this.lightEnabled)
        : LightEffectCache.featherBorder(this.lightEnabled)
    )
    .scale({ x: this.isPressed ? 0.96 : 1.0, y: this.isPressed ? 0.96 : 1.0 })
    .animation({ duration: 90, curve: Curve.EaseOut })
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText(`${this.asset.name}，时长 ${(this.asset.effectiveDurationMs / 1000).toFixed(1)} 秒`)
    .accessibilityDescription(this.asset.mode === 'hold_loop' ? '轻点单放，按住持续循环播放，松手停止' : '点击触发播放')
    .onTouch((event: TouchEvent) => {
      if (event.touches.length === 0) {
        return;
      }
      const pt = event.touches[0];
      if (event.type === TouchType.Down) {
        this.touchStartX = pt.windowX;
        this.touchStartY = pt.windowY;
        this.movedAsScroll = false;
        this.holdActive = false;
        this.clearHoldTimer();
        this.onVisualPress(this.asset.id);

        if (this.asset.mode === 'hold_loop') {
          this.holdDelayTimer = setTimeout(() => {
            if (!this.movedAsScroll) {
              this.holdActive = true;
              this.onHoldStart(this.asset);
            }
          }, 120);
        }
      } else if (event.type === TouchType.Move) {
        const dx = Math.abs(pt.windowX - this.touchStartX);
        const dy = Math.abs(pt.windowY - this.touchStartY);
        if (dx > SCROLL_CANCEL_SLOP_VP || dy > SCROLL_CANCEL_SLOP_VP) {
          this.movedAsScroll = true;
          this.clearHoldTimer();
          this.onVisualRelease();
          if (this.holdActive) {
            this.holdActive = false;
            this.onHoldEnd(this.asset, true);
          }
        }
      } else if (event.type === TouchType.Up) {
        this.clearHoldTimer();
        this.onVisualRelease();
        if (this.holdActive) {
          this.holdActive = false;
          this.onHoldEnd(this.asset, false);
        } else if (!this.movedAsScroll) {
          this.onClickPlay(this.asset);
        }
      } else if (event.type === TouchType.Cancel) {
        this.movedAsScroll = true;
        this.clearHoldTimer();
        this.onVisualRelease();
        if (this.holdActive) {
          this.holdActive = false;
          this.onHoldEnd(this.asset, true);
        }
      }
    })
  }
}

/**
 * 统一「音库与分段」工作室：
 * 整合全量 12 段可玩音板库（分类筛选 + 点按/长按即放）与精细波形分段剪辑器，
 * 点击任意音块的剪辑图标或顶部「展开分段」即可在同一页面原地展开调校并即时在下方音块实测！
 */
@ComponentV2
export struct SegmentsPage {
  @Require @Param viewModel: SegmentsViewModel;
  @Require @Param stageState: StageStatusState;
  @Require @Param settings: AppSettingsState;

  @Local selectedCategory: SoundCategory = 'all';
  @Local activePadId: string = '';

  private pageScroller: Scroller = new Scroller();

  @Computed
  get isTrimmerExpanded(): boolean {
    return this.stageState.isTrimmerOpen;
  }

  private getStageBadgeColor(stage: string): string {
    if (stage === 'attack') {
      return '#7C5CFF';
    }
    if (stage === 'loop') {
      return '#FF8A2B';
    }
    if (stage === 'release') {
      return '#FF3B5C';
    }
    return '#22D3EE';
  }

  private isBarInActiveRegion(barIndex: number, asset: SoundAssetItem): boolean {
    const count = asset.waveformPreview.length;
    const barMs = ((barIndex + 0.5) / count) * asset.totalDurationMs;
    return barMs >= asset.startMs && barMs <= asset.endMs;
  }

  private showToast(msg: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1500 });
    } catch (_err) {
      // 忽略异常环境
    }
  }

  private toggleTrimmer(forceExpand?: boolean): void {
    const next = forceExpand !== undefined ? forceExpand : !this.stageState.isTrimmerOpen;
    if (next === this.stageState.isTrimmerOpen) {
      return;
    }
    this.getUIContext().animateTo({ curve: curves.springMotion(0.4, 0.88) }, () => {
      this.stageState.isTrimmerOpen = next;
    });
  }

  @Computed
  get filteredAssets(): SoundAssetItem[] {
    const _v = this.stageState.libraryVersion;
    const all = this.viewModel.assets;
    if (this.selectedCategory === 'all') {
      return all.slice(0);
    }
    return all.filter((item: SoundAssetItem) => item.category === this.selectedCategory);
  }

  @Computed
  get isPreviewingCurrent(): boolean {
    return this.stageState.previewingSegmentId === this.viewModel.selectedAsset.id;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scroll(this.pageScroller) {
        Column({ space: 12 }) {
          // 1. 顶部实时情绪状态条
          MiniCatStatusBar({
            stageState: this.stageState,
            lightEnabled: this.settings.immersiveLightEnabled
          })

          // 2. 分段工作台控制头 + 可原地平滑展开/收起的波形切点编辑器
          Column({ space: 10 }) {
            Row({ space: 10 }) {
              Column()
                .width(4)
                .height(32)
                .borderRadius(2)
                .backgroundColor(this.viewModel.selectedAsset.accentColor)

              Column({ space: 2 }) {
                Row({ space: 6 }) {
                  Text(this.viewModel.selectedAsset.name)
                    .fontSize($r('app.float.font_body'))
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_primary'))
                    .enableAutoSpacing(true)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (this.viewModel.selectedAsset.isCustomTrimmed) {
                    Text('已分段')
                      .fontSize($r('app.float.font_micro'))
                      .fontWeight(FontWeight.Bold)
                      .fontColor($r('app.color.brand_accent_cyan'))
                      .backgroundColor($r('app.color.chip_cyan_bg'))
                      .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                      .borderRadius($r('app.float.radius_xs'))
                  }
                }

                Text(`${this.viewModel.selectedAsset.startMs}ms ~ ${this.viewModel.selectedAsset.endMs}ms · 有效 ${(this.viewModel.selectedAsset.effectiveDurationMs / 1000).toFixed(2)}s`)
                  .fontSize($r('app.float.font_micro'))
                  .fontColor($r('app.color.text_secondary'))
                  .fontFeature('"tnum" on')
                  .enableAutoSpacing(true)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

            // 醒目流光「剪辑 / 收起」切换胶囊（40vp 高度满足必选触控热区）
            Row({ space: 4 }) {
              SymbolGlyph(this.isTrimmerExpanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.waveform_cut'))
                .fontSize(14)
                .fontColor([this.isTrimmerExpanded ? $r('app.color.text_primary') : '#FFFFFF'])
              Text(this.isTrimmerExpanded ? '收起' : '剪辑')
                .fontSize($r('app.float.font_caption'))
                .fontWeight(FontWeight.Bold)
                .fontColor(this.isTrimmerExpanded ? $r('app.color.text_primary') : '#FFFFFF')
            }
            .height(40)
            .padding({ left: 14, right: 14 })
            .borderRadius($r('app.float.radius_lg'))
            .linearGradient({
              angle: 135,
              colors: this.isTrimmerExpanded
                ? [[$r('app.color.surface_card_elevated'), 0.0], [$r('app.color.surface_card'), 1.0]]
                : [['#FF8E3C', 0.0], ['#E84F1C', 1.0]]
            })
            .border({
              width: 0.8,
              color: this.isTrimmerExpanded ? $r('app.color.border_glass_highlight') : '#4DFFE2C6'
            })
            .shadow({
              radius: this.isTrimmerExpanded ? 6 : 12,
              color: this.isTrimmerExpanded ? $r('app.color.shadow_ambient') : '#59FF6B2C',
              offsetX: 0,
              offsetY: 2
            })
            .accessibilityRole(AccessibilityRoleType.BUTTON)
            .accessibilityText(this.isTrimmerExpanded ? '收起分段波形编辑器' : '展开分段波形编辑器')
            .onClick(() => {
              this.toggleTrimmer();
            })
          }
          .width('100%')

          if (this.isTrimmerExpanded) {
            Column({ space: 10 }) {
              // 触发模式切换（单发 / 长按循环，实时同步到下方音块与舞台）
              Row() {
                Text('触发模式')
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
                Blank()
                Row({ space: 4 }) {
                  Text('单发')
                    .fontSize(11)
                    .fontWeight(this.viewModel.selectedAsset.mode === 'oneshot' ? FontWeight.Bold : FontWeight.Medium)
                    .fontColor(this.viewModel.selectedAsset.mode === 'oneshot' ? '#FFFFFF' : $r('app.color.text_secondary'))
                    .backgroundColor(
                      this.viewModel.selectedAsset.mode === 'oneshot' ? $r('app.color.brand_primary') : Color.Transparent
                    )
                    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                    .borderRadius(9)
                    .onClick(() => {
                      this.viewModel.updateTriggerMode('oneshot');
                    })

                  Text('长按循环')
                    .fontSize(11)
                    .fontWeight(this.viewModel.selectedAsset.mode === 'hold_loop' ? FontWeight.Bold : FontWeight.Medium)
                    .fontColor(this.viewModel.selectedAsset.mode === 'hold_loop' ? '#FFFFFF' : $r('app.color.text_secondary'))
                    .backgroundColor(
                      this.viewModel.selectedAsset.mode === 'hold_loop' ? $r('app.color.brand_primary') : Color.Transparent
                    )
                    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                    .borderRadius(9)
                    .onClick(() => {
                      this.viewModel.updateTriggerMode('hold_loop');
                    })
                }
                .padding(2)
                .backgroundColor($r('app.color.surface_inset'))
                .borderRadius(11)
              }
              .width('100%')

              // 波形预览柱
              Row({ space: 4 }) {
                ForEach(this.viewModel.selectedAsset.waveformPreview, (amp: number, idx: number) => {
                  Column()
                    .layoutWeight(1)
                    .height(Math.max(8, Math.round(amp * 0.62)))
                    .backgroundColor(
                      this.isBarInActiveRegion(idx, this.viewModel.selectedAsset)
                        ? this.getStageBadgeColor(this.viewModel.selectedAsset.stage)
                        : $r('app.color.wave_bar_inactive')
                    )
                    .borderRadius(3)
                }, (_v: number, idx: number) => `wave_${this.viewModel.selectedIndex}_${idx}`)
              }
              .width('100%')
              .height(68)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .alignItems(VerticalAlign.Center)
              .backgroundColor($r('app.color.surface_waveform_well'))
              .borderRadius($r('app.float.radius_md'))
              .border({ width: 0.8, color: $r('app.color.border_subtle') })
              .accessibilityLevel('no')

              // 切点参数滑块（直通编码导入的 MP3/M4A 提示说明，WAV 与现场录音支持毫秒级切点微调）
              if (this.viewModel.selectedAsset.isDirectEncoded) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.info_circle'))
                    .fontSize(14)
                    .fontColor([$r('app.color.brand_accent_cyan')])
                  Text('外部压缩音频采用系统直通解码播放，暂支持切换「单发 / 长按循环」；WAV 导入与现场录音支持毫秒级波形分段。')
                    .fontSize($r('app.float.font_micro'))
                    .fontColor($r('app.color.text_secondary'))
                    .lineHeight(17)
                    .enableAutoSpacing(true)
                    .layoutWeight(1)
                }
                .width('100%')
                .padding(10)
                .backgroundColor($r('app.color.chip_cyan_bg'))
                .borderRadius($r('app.float.radius_sm'))
                .border({ width: 0.8, color: '#334DD6E8' })
              } else {
                Column({ space: 3 }) {
                  Row() {
                    Text('起音切点 Start')
                      .fontSize($r('app.float.font_caption'))
                      .fontColor($r('app.color.text_secondary'))
                      .enableAutoSpacing(true)
                    Blank()
                    Text(`${this.viewModel.selectedAsset.startMs} ms`)
                      .fontSize($r('app.float.font_caption'))
                      .fontColor($r('app.color.brand_accent_orange'))
                      .fontFeature('"tnum" on')
                  }
                  .width('100%')

                  Slider({
                    value: this.viewModel.selectedAsset.startMs,
                    min: 0,
                    max: Math.max(100, this.viewModel.selectedAsset.totalDurationMs - 100),
                    step: 20
                  })
                    .selectedColor($r('app.color.brand_accent_orange'))
                    .trackColor($r('app.color.slider_track'))
                    .onChange((v: number) => {
                      this.viewModel.updateStartMs(v);
                    })

                  Row() {
                    Text('截止切点 End')
                      .fontSize($r('app.float.font_caption'))
                      .fontColor($r('app.color.text_secondary'))
                      .enableAutoSpacing(true)
                    Blank()
                    Text(`${this.viewModel.selectedAsset.endMs} ms / ${this.viewModel.selectedAsset.totalDurationMs} ms`)
                      .fontSize($r('app.float.font_caption'))
                      .fontColor($r('app.color.brand_accent_orange'))
                      .fontFeature('"tnum" on')
                  }
                  .width('100%')

                  Slider({
                    value: this.viewModel.selectedAsset.endMs,
                    min: 100,
                    max: this.viewModel.selectedAsset.totalDurationMs,
                    step: 20
                  })
                    .selectedColor($r('app.color.status_danger'))
                    .trackColor($r('app.color.slider_track'))
                    .onChange((v: number) => {
                      this.viewModel.updateEndMs(v);
                    })

                  Row() {
                    Text('循环淡化 Crossfade')
                      .fontSize($r('app.float.font_caption'))
                      .fontColor($r('app.color.text_secondary'))
                      .enableAutoSpacing(true)
                    Blank()
                    Text(`${this.viewModel.selectedAsset.crossfadeMs} ms`)
                      .fontSize($r('app.float.font_caption'))
                      .fontColor($r('app.color.brand_accent_cyan'))
                      .fontFeature('"tnum" on')
                  }
                  .width('100%')

                  Slider({
                    value: this.viewModel.selectedAsset.crossfadeMs,
                    min: 5,
                    max: 80,
                    step: 5
                  })
                    .selectedColor($r('app.color.brand_accent_cyan'))
                    .trackColor($r('app.color.slider_track'))
                    .onChange((v: number) => {
                      this.viewModel.updateCrossfadeMs(v);
                    })
                }
                .width('100%')
              }

              // 操作栏：试听 / 实装保存 / 重置（40vp 必选人因热区 + 双态高对比文本）
              Row({ space: 8 }) {
                Button({ type: ButtonType.Capsule }) {
                  Row({ space: 5 }) {
                    SymbolGlyph(this.isPreviewingCurrent ? $r('sys.symbol.stop_circle_fill') : $r('sys.symbol.play_fill'))
                      .fontSize(15)
                      .fontColor([this.isPreviewingCurrent ? '#FFFFFF' : $r('app.color.text_primary')])
                    Text(this.isPreviewingCurrent ? '停止' : '试听循环')
                      .fontSize($r('app.float.font_caption'))
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.isPreviewingCurrent ? '#FFFFFF' : $r('app.color.text_primary'))
                  }
                }
                .layoutWeight(1)
                .height(40)
                .backgroundColor(
                  this.isPreviewingCurrent
                    ? $r('app.color.status_danger')
                    : $r('app.color.surface_card_elevated')
                )
                .border({ width: 0.8, color: $r('app.color.border_subtle') })
                .visualEffect(
                  this.isPreviewingCurrent
                    ? LightEffectCache.activeEmitter('#FF3B5C', 1.5, this.settings.immersiveLightEnabled)
                    : LightEffectCache.none()
                )
                .onClick(() => {
                  this.viewModel.togglePreviewSelected();
                })

                Button({ type: ButtonType.Capsule }) {
                  Row({ space: 5 }) {
                    SymbolGlyph($r('sys.symbol.checkmark_circle_fill_1'))
                      .fontSize(15)
                      .fontColor(['#FFFFFF'])
                    Text('实装保存')
                      .fontSize($r('app.float.font_caption'))
                      .fontWeight(FontWeight.Bold)
                      .fontColor('#FFFFFF')
                  }
                }
                .layoutWeight(1.15)
                .height(40)
                .backgroundColor($r('app.color.brand_primary'))
                .onClick(() => {
                  this.viewModel.applyAndSaveSelected();
                  this.showToast(`「${this.viewModel.selectedAsset.name}」分段已实装并保存`);
                })

                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph($r('sys.symbol.arrow_counterclockwise'))
                    .fontSize(16)
                    .fontColor([$r('app.color.text_secondary')])
                }
                .width(40)
                .height(40)
                .backgroundColor($r('app.color.surface_card_elevated'))
                .border({ width: 0.8, color: $r('app.color.border_subtle') })
                .accessibilityText('重置当前音源分段')
                .onClick(() => {
                  this.viewModel.resetSelectedToDefault();
                  this.showToast('已恢复该音源默认切点');
                })
              }
              .width('100%')
              .padding({ top: 2 })
            }
            .width('100%')
            .transition(
              TransitionEffect.OPACITY
                .combine(TransitionEffect.translate({ y: -8 }))
                .animation({ curve: curves.springMotion(0.4, 0.88) })
            )
          }
        }
        .width('100%')
        .padding(14)
        .linearGradient({
          angle: 180,
          colors: [[$r('app.color.surface_pill_top'), 0.0], [$r('app.color.surface_pill_bottom'), 1.0]]
        })
        .borderRadius($r('app.float.radius_lg'))
        .border({
          width: this.isPreviewingCurrent || this.isTrimmerExpanded ? 1.2 : 0.8,
          color: this.isPreviewingCurrent
            ? this.getStageBadgeColor(this.viewModel.selectedAsset.stage)
            : (this.isTrimmerExpanded ? $r('app.color.brand_primary') : $r('app.color.border_subtle'))
        })
        .shadow({
          radius: 10,
          color: $r('app.color.shadow_ambient'),
          offsetX: 0,
          offsetY: 2
        })
        .visualEffect(LightEffectCache.featherBorder(this.settings.immersiveLightEnabled))

        // 3. 分类筛选条（原生 fadingEdge 柔化边缘 + 已分段统计）
        Row({ space: 8 }) {
          Text(`全量音库 (${this.filteredAssets.length})`)
            .fontSize($r('app.float.font_body'))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .fontFeature('"tnum" on')
            .enableAutoSpacing(true)
          Blank()
          Text(`已自定义分段 ${this.viewModel.customCount} / ${this.viewModel.assets.length}`)
            .fontSize($r('app.float.font_micro'))
            .fontColor($r('app.color.brand_accent_cyan'))
            .fontFeature('"tnum" on')
            .enableAutoSpacing(true)
        }
        .width('100%')
        .padding({ left: 2, right: 2 })

        Scroll() {
          Row({ space: 8 }) {
            Repeat<CategoryTab>(CATEGORY_TABS)
              .each((item: RepeatItem<CategoryTab>) => {
                Text(item.item.label)
                  .fontSize(12)
                  .fontWeight(this.selectedCategory === item.item.id ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.selectedCategory === item.item.id ? '#FFFFFF' : $r('app.color.text_secondary'))
                  .linearGradient({
                    angle: 135,
                    colors: this.selectedCategory === item.item.id
                      ? [['#FF8E3C', 0.0], ['#E84F1C', 1.0]]
                      : [[$r('app.color.surface_pill_top'), 0.0], [$r('app.color.surface_pill_bottom'), 1.0]]
                  })
                  .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                  .borderRadius($r('app.float.radius_lg'))
                  .border({
                    width: 0.8,
                    color: this.selectedCategory === item.item.id ? '#36FFE0C2' : $r('app.color.border_subtle')
                  })
                  .shadow({
                    radius: this.selectedCategory === item.item.id ? 10 : 4,
                    color: this.selectedCategory === item.item.id ? '#4DFF6B2C' : $r('app.color.shadow_ambient'),
                    offsetX: 0,
                    offsetY: 2
                  })
                  .accessibilityRole(AccessibilityRoleType.BUTTON)
                  .accessibilityText(`筛选分类：${item.item.label}`)
                  .onClick(() => {
                    this.selectedCategory = item.item.id;
                  })
              })
              .key((item: CategoryTab) => item.id)
          }
          .padding({ left: 4, right: 20, top: 4, bottom: 5 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(24) })
        .width('100%')

        // 4. 统一可玩音板网格（点按即放 / 按住循环 / 点右上角剪辑图标原地调分段！）
        GridRow({
          columns: { xs: 2, sm: 2, md: 2, lg: 3 },
          gutter: { x: 10, y: 10 },
          breakpoints: { value: ['320vp', '600vp', '840vp'], reference: BreakpointsReference.WindowSize }
        }) {
          Repeat<SoundAssetItem>(this.filteredAssets)
            .each((obj: RepeatItem<SoundAssetItem>) => {
              GridCol() {
                LibrarySoundPadItem({
                  asset: obj.item,
                  isPressed: this.activePadId === obj.item.id,
                  isSelectedForTrim: this.viewModel.selectedAsset.id === obj.item.id,
                  lightEnabled: this.settings.immersiveLightEnabled,
                  onVisualPress: (id: string) => {
                    this.activePadId = id;
                  },
                  onVisualRelease: () => {
                    this.activePadId = '';
                  },
                  onClickPlay: (asset: SoundAssetItem) => {
                    this.viewModel.selectAssetById(asset.id);
                    sharedSoundEngine.playPadOnce(asset);
                  },
                  onHoldStart: (asset: SoundAssetItem) => {
                    this.viewModel.selectAssetById(asset.id);
                    sharedSoundEngine.startHoldPad(asset);
                  },
                  onHoldEnd: (asset: SoundAssetItem, cancelled: boolean) => {
                    sharedSoundEngine.releaseHoldPad(asset, cancelled);
                  },
                  onOpenTrim: (asset: SoundAssetItem) => {
                    this.viewModel.selectAssetById(asset.id);
                    this.toggleTrimmer(true);
                    this.pageScroller.scrollEdge(Edge.Top);
                  }
                })
              }
            })
            .key((item: SoundAssetItem) => item.id)
        }
        .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 112 })
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .height('100%')

      // 鸿蒙悬浮页签底部渐变衰减蒙层（深浅双色自适应）
      Column()
        .width('100%')
        .height(92)
        .linearGradient({
          angle: 180,
          colors: [
            [$r('app.color.scrim_clear'), 0.0],
            [$r('app.color.scrim_bottom_mid'), 0.62],
            [$r('app.color.scrim_bottom_end'), 1.0]
          ]
        })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
  }
}
