import { curves, LengthMetrics } from '@kit.ArkUI';
import {
  AppSettingsState,
  SoundAssetItem,
  StageGesturePreset,
  StageStatusState
} from '../model/SoundModels';
import { sharedSoundEngine, StageGestureSlot } from '../engine/SoundEngine';
import { LightEffectCache } from '../utils/LightEffects';
import { HeroCatStage } from '../components/CatStageCard';

interface SlotTabDef {
  id: StageGestureSlot;
  shortTitle: string;
  fullTitle: string;
  index: number;
}

const SLOT_TABS: SlotTabDef[] = [
  { id: 'tap', shortTitle: '轻点', fullTitle: '轻点播放', index: 0 },
  { id: 'attack', shortTitle: '起音', fullTitle: '长按起音', index: 1 },
  { id: 'loop', shortTitle: '循环', fullTitle: '长按循环', index: 2 },
  { id: 'release', shortTitle: '收尾', fullTitle: '松手收尾', index: 3 }
];

/**
 * 纯净沉浸式主舞台页：
 * - 移除顶部冗余分段标签栏（音效库与分段已统一整合至「音库」页）；
 * - 居中超大互动猫咪舞台 + 轻点/长按快捷配置 + 边缘渐隐预设条；
 * - 点击轻点/长按/自定按钮时，大猫咪一镜到底连续缩小至顶部，下方原地平滑展开自定义配置面板。
 */
@ComponentV2
export struct SoundboardPage {
  @Require @Param stageState: StageStatusState;
  @Require @Param settings: AppSettingsState;
  @Param breakpoint: string = 'sm';

  @Local editingSlot: StageGestureSlot = 'tap';
  @Local viewportHeight: number = 680;

  @Computed
  get isEditingGestures(): boolean {
    return this.stageState.isStageEditorOpen;
  }

  @Computed
  get adaptiveStageHeight(): number {
    if (this.viewportHeight >= 560) {
      return 368;
    }
    return Math.max(248, Math.min(368, Math.round(this.viewportHeight - 196)));
  }

  @Computed
  get adaptiveTopSpacer(): number {
    if (this.isEditingGestures || this.viewportHeight < 560) {
      return 0;
    }
    return this.isWideLayout ? 24 : 40;
  }

  @Computed
  get isWideLayout(): boolean {
    return this.breakpoint === 'md' || this.breakpoint === 'lg';
  }

  @Computed
  get allAvailableAssets(): SoundAssetItem[] {
    const _v = this.stageState.libraryVersion;
    return sharedSoundEngine.soundAssets.slice(0);
  }

  @Computed
  get currentTapLabel(): string {
    const asset = sharedSoundEngine.findAsset(this.stageState.tapSoundId);
    return asset !== undefined ? asset.name : '哈气纯享爆发';
  }

  @Computed
  get currentHoldLoopLabel(): string {
    const asset = sharedSoundEngine.findAsset(this.stageState.holdLoopSoundId);
    return asset !== undefined ? asset.name : '哦~内个内个';
  }

  @Computed
  get customPresetsList(): StageGesturePreset[] {
    return this.stageState.stagePresets.filter((p: StageGesturePreset) => p.isCustom === true);
  }

  @Computed
  get editingSlotIndex(): number {
    for (let i = 0; i < SLOT_TABS.length; i++) {
      if (SLOT_TABS[i].id === this.editingSlot) {
        return i;
      }
    }
    return 0;
  }

  @Computed
  get editingSlotFullTitle(): string {
    for (let i = 0; i < SLOT_TABS.length; i++) {
      if (SLOT_TABS[i].id === this.editingSlot) {
        return SLOT_TABS[i].fullTitle;
      }
    }
    return '轻点播放';
  }

  private getSlotBoundSoundId(slot: StageGestureSlot): string {
    if (slot === 'tap') {
      return this.stageState.tapSoundId;
    }
    if (slot === 'attack') {
      return this.stageState.holdAttackSoundId;
    }
    if (slot === 'loop') {
      return this.stageState.holdLoopSoundId;
    }
    return this.stageState.holdReleaseSoundId;
  }

  private getSlotBoundShortName(slot: StageGestureSlot): string {
    const id = this.getSlotBoundSoundId(slot);
    if (id.length === 0) {
      return '无（跳过）';
    }
    const asset = sharedSoundEngine.findAsset(id);
    return asset !== undefined ? asset.name : '未设置';
  }

  private toggleInlineEditor(targetSlot?: StageGestureSlot): void {
    const springCurve = curves.springMotion(0.42, 0.88);
    if (targetSlot !== undefined) {
      if (this.stageState.isStageEditorOpen && this.editingSlot === targetSlot) {
        this.getUIContext().animateTo({ curve: springCurve }, () => {
          this.stageState.isStageEditorOpen = false;
        });
      } else {
        this.getUIContext().animateTo({ curve: springCurve }, () => {
          this.editingSlot = targetSlot;
          this.stageState.isStageEditorOpen = true;
        });
      }
    } else {
      this.getUIContext().animateTo({ curve: springCurve }, () => {
        this.stageState.isStageEditorOpen = !this.stageState.isStageEditorOpen;
      });
    }
  }

  private showToast(msg: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1500 });
    } catch (_err) {
      // 忽略异常环境
    }
  }

  build() {
    Column() {
      Column() {
        this.ImmersionStagePanel(!this.isWideLayout)
      }
      .width('100%')
      .constraintSize({ maxWidth: this.isWideLayout ? 560 : 1000 })
      .height('100%')
      .padding({ left: 16, right: 16, top: 8 })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
  }

  /**
   * 一镜到底沉浸舞台（永久 FlexAlign.Start + 连续高度插值，彻底消除布局跳变）
   */
  @Builder
  ImmersionStagePanel(isCompactPhone: boolean) {
    Column() {
      // 顶部连续弹性呼吸留白（支持分屏/悬浮窗动态自适应）
      Column()
        .width('100%')
        .height(this.adaptiveTopSpacer)
        .animation({ curve: curves.springMotion(0.42, 0.88) })

      // 1. 一镜到底连续缩放的大猫咪主舞台（始终为同一节点，支持分屏自适应高度）
      HeroCatStage({
        stageState: this.stageState,
        lightEnabled: this.settings.immersiveLightEnabled,
        compact: this.isEditingGestures,
        expandedHeight: this.adaptiveStageHeight,
        tapLabel: this.currentTapLabel,
        holdLoopLabel: this.currentHoldLoopLabel,
        onTapHiss: () => {
          sharedSoundEngine.playStageTap();
        },
        onHoldStart: () => {
          sharedSoundEngine.startHoldLaoWu();
        },
        onHoldEnd: (cancelled: boolean) => {
          sharedSoundEngine.releaseHoldLaoWu(cancelled);
        }
      })

      Column()
        .width('100%')
        .height(this.isEditingGestures ? 10 : 18)
        .animation({ curve: curves.springMotion(0.42, 0.88) })

      // 2. 轻点 / 长按柔光胶囊栏 + 高亮突出「自定 / 收起」选项胶囊（40vp 必选人因热区）
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          Column()
            .width(6)
            .height(6)
            .borderRadius(3)
            .backgroundColor($r('app.color.status_danger'))
          Text('轻点')
            .fontSize($r('app.float.font_micro'))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.status_danger'))
          Text(this.currentTapLabel)
            .fontSize($r('app.float.font_caption'))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .layoutWeight(1)
        .height(40)
        .padding({ left: 10, right: 10 })
        .linearGradient({
          angle: 180,
          colors: this.isEditingGestures && this.editingSlot === 'tap'
            ? [[$r('app.color.chip_tap_active_top'), 0.0], [$r('app.color.chip_tap_active_bottom'), 1.0]]
            : [[$r('app.color.surface_pill_top'), 0.0], [$r('app.color.surface_pill_bottom'), 1.0]]
        })
        .borderRadius($r('app.float.radius_lg'))
        .border({
          width: 0.8,
          color: this.isEditingGestures && this.editingSlot === 'tap'
            ? $r('app.color.status_danger')
            : $r('app.color.border_subtle')
        })
        .shadow({
          radius: this.isEditingGestures && this.editingSlot === 'tap' ? 12 : 6,
          color: this.isEditingGestures && this.editingSlot === 'tap'
            ? '#38E84026'
            : $r('app.color.shadow_ambient'),
          offsetX: 0,
          offsetY: 2
        })
        .visualEffect(LightEffectCache.featherBorder(this.settings.immersiveLightEnabled))
        .animation({ curve: curves.springMotion(0.42, 0.88) })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('展开或收起轻点播放设置')
        .onClick(() => {
          this.toggleInlineEditor('tap');
        })

        Row({ space: 6 }) {
          Column()
            .width(6)
            .height(6)
            .borderRadius(3)
            .backgroundColor($r('app.color.brand_primary'))
          Text('长按')
            .fontSize($r('app.float.font_micro'))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.brand_accent_orange'))
          Text(this.currentHoldLoopLabel)
            .fontSize($r('app.float.font_caption'))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .layoutWeight(1)
        .height(40)
        .padding({ left: 10, right: 10 })
        .linearGradient({
          angle: 180,
          colors: this.isEditingGestures && this.editingSlot !== 'tap'
            ? [[$r('app.color.chip_hold_active_top'), 0.0], [$r('app.color.chip_hold_active_bottom'), 1.0]]
            : [[$r('app.color.surface_pill_top'), 0.0], [$r('app.color.surface_pill_bottom'), 1.0]]
        })
        .borderRadius($r('app.float.radius_lg'))
        .border({
          width: 0.8,
          color: this.isEditingGestures && this.editingSlot !== 'tap'
            ? $r('app.color.brand_primary')
            : $r('app.color.border_subtle')
        })
        .shadow({
          radius: this.isEditingGestures && this.editingSlot !== 'tap' ? 12 : 6,
          color: this.isEditingGestures && this.editingSlot !== 'tap'
            ? '#38FF6B2C'
            : $r('app.color.shadow_ambient'),
          offsetX: 0,
          offsetY: 2
        })
        .visualEffect(LightEffectCache.featherBorder(this.settings.immersiveLightEnabled))
        .animation({ curve: curves.springMotion(0.42, 0.88) })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText('展开或收起长按循环设置')
        .onClick(() => {
          this.toggleInlineEditor('loop');
        })

        // 醒目高亮全圆角选项胶囊（40vp 高度满足热区规范，深浅模式双态高对比）
        Row({ space: 4 }) {
          SymbolGlyph(this.isEditingGestures ? $r('sys.symbol.chevron_up') : $r('sys.symbol.slider_horizontal_2'))
            .fontSize(15)
            .fontColor([this.isEditingGestures ? $r('app.color.text_primary') : '#FFFFFF'])
          Text(this.isEditingGestures ? '收起' : '自定')
            .fontSize($r('app.float.font_caption'))
            .fontWeight(FontWeight.Bold)
            .fontColor(this.isEditingGestures ? $r('app.color.text_primary') : '#FFFFFF')
        }
        .width(70)
        .height(40)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .linearGradient({
          angle: 135,
          colors: this.isEditingGestures
            ? [[$r('app.color.surface_card_elevated'), 0.0], [$r('app.color.surface_card'), 1.0]]
            : [['#FF8E3C', 0.0], ['#E84F1C', 1.0]]
        })
        .borderRadius($r('app.float.radius_lg'))
        .border({
          width: 0.8,
          color: this.isEditingGestures ? $r('app.color.border_glass_highlight') : '#4DFFE2C6'
        })
        .shadow({
          radius: this.isEditingGestures ? 8 : 14,
          color: this.isEditingGestures ? $r('app.color.shadow_ambient') : '#66FF6B2C',
          offsetX: 0,
          offsetY: this.isEditingGestures ? 2 : 3
        })
        .visualEffect(
          this.isEditingGestures
            ? LightEffectCache.featherBorder(this.settings.immersiveLightEnabled)
            : LightEffectCache.activeEmitter('#FF7A38', 1.2, this.settings.immersiveLightEnabled)
        )
        .animation({ curve: curves.springMotion(0.42, 0.88) })
        .accessibilityRole(AccessibilityRoleType.BUTTON)
        .accessibilityText(this.isEditingGestures ? '收起自定义面板' : '展开轻点与长按自定义面板')
        .onClick(() => {
          this.toggleInlineEditor();
        })
      }
      .width('100%')

      Column()
        .width('100%')
        .height(this.isEditingGestures ? 4 : 8)
        .animation({ curve: curves.springMotion(0.42, 0.88) })

      // 3. 舞台预设快选条（原生边缘渐隐 fadingEdge + 深浅双态卡片色 + 40vp 触控热区）
      Scroll() {
        Row({ space: 8 }) {
          Repeat<StageGesturePreset>(this.stageState.stagePresets)
            .each((obj: RepeatItem<StageGesturePreset>) => {
              Text(obj.item.name)
                .fontSize($r('app.float.font_caption'))
                .fontWeight(
                  this.stageState.activeStagePresetId === obj.item.id
                    ? FontWeight.Bold
                    : FontWeight.Medium
                )
                .fontColor(
                  this.stageState.activeStagePresetId === obj.item.id
                    ? '#FFFFFF'
                    : $r('app.color.text_secondary')
                )
                .linearGradient({
                  angle: 135,
                  colors: this.stageState.activeStagePresetId === obj.item.id
                    ? [['#FF8E3C', 0.0], ['#E84F1C', 1.0]]
                    : [[$r('app.color.surface_pill_top'), 0.0], [$r('app.color.surface_pill_bottom'), 1.0]]
                })
                .padding({ left: 14, right: 14, top: 9, bottom: 9 })
                .borderRadius($r('app.float.radius_lg'))
                .border({
                  width: 0.8,
                  color: this.stageState.activeStagePresetId === obj.item.id
                    ? '#36FFE0C2'
                    : $r('app.color.border_subtle')
                })
                .shadow({
                  radius: this.stageState.activeStagePresetId === obj.item.id ? 10 : 4,
                  color: this.stageState.activeStagePresetId === obj.item.id
                    ? '#4DFF6B2C'
                    : $r('app.color.shadow_ambient'),
                  offsetX: 0,
                  offsetY: 2
                })
                .visualEffect(LightEffectCache.featherBorder(this.settings.immersiveLightEnabled))
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .accessibilityText(`应用舞台预设：${obj.item.name}`)
                .onClick(() => {
                  sharedSoundEngine.applyStagePreset(obj.item);
                  this.showToast(`已切换预设「${obj.item.name}」`);
                })
            })
            .key((item: StageGesturePreset) => item.id)
        }
        .padding({ left: 4, right: 20, top: 4, bottom: 6 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(26) })
      .width('100%')

      Column()
        .width('100%')
        .height(this.isEditingGestures ? 6 : 0)
        .animation({ curve: curves.springMotion(0.42, 0.88) })

      // 4. 常驻挂载的内嵌自定义工作区（随上方大猫咪连续缩小自然露出，首帧零卡顿）
      Column() {
        this.InlineGestureEditorPanel(isCompactPhone)
      }
      .width('100%')
      .layoutWeight(1)
      .clip(true)
      .opacity(this.isEditingGestures ? 1 : 0)
      .translate({ y: this.isEditingGestures ? 0 : 28 })
      .scale({
        x: this.isEditingGestures ? 1.0 : 0.96,
        y: this.isEditingGestures ? 1.0 : 0.96,
        centerX: '50%',
        centerY: '0%'
      })
      .animation({ curve: curves.springMotion(0.42, 0.88) })
      .hitTestBehavior(this.isEditingGestures ? HitTestMode.Default : HitTestMode.None)
      .enabled(this.isEditingGestures)
      .accessibilityLevel(this.isEditingGestures ? 'auto' : 'no-hide-descendants')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Start)
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const h = Number(newArea.height);
      if (h > 200 && Math.abs(h - this.viewportHeight) > 2) {
        this.viewportHeight = h;
      }
    })
  }

  /**
   * 原地内嵌的轻点 / 长按三段自定义面板
   */
  @Builder
  InlineGestureEditorPanel(isCompactPhone: boolean) {
    Column({ space: 10 }) {
      // 4 动作槽位弹簧滑块切换器（36vp 内高度 + 3vp 内距 = 42vp 舒适热区）
      Stack({ alignContent: Alignment.Start }) {
        Column()
          .width('25%')
          .height(36)
          .borderRadius($r('app.float.radius_md'))
          .backgroundColor($r('app.color.brand_primary'))
          .translate({ x: `${this.editingSlotIndex * 100}%` })
          .animation({ curve: curves.springMotion(0.32, 0.86) })

        Row() {
          ForEach(SLOT_TABS, (tab: SlotTabDef) => {
            Text(tab.shortTitle)
              .layoutWeight(1)
              .height(36)
              .textAlign(TextAlign.Center)
              .fontSize($r('app.float.font_caption'))
              .fontWeight(this.editingSlot === tab.id ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.editingSlot === tab.id ? '#FFFFFF' : $r('app.color.text_secondary'))
              .onClick(() => {
                this.editingSlot = tab.id;
              })
          }, (tab: SlotTabDef) => tab.id)
        }
        .width('100%')
      }
      .width('100%')
      .padding(3)
      .backgroundColor($r('app.color.surface_inset'))
      .borderRadius($r('app.float.radius_lg'))
      .border({ width: 0.8, color: $r('app.color.border_subtle') })

      // 当前槽位状态说明（左）+ 存为预设按钮（右，40vp 热区）
      Row({ space: 8 }) {
        Text(`${this.editingSlotFullTitle}：${this.getSlotBoundShortName(this.editingSlot)}`)
          .fontSize($r('app.float.font_caption'))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Button({ type: ButtonType.Capsule }) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(12)
              .fontColor([$r('app.color.brand_accent_orange')])
            Text('存为预设')
              .fontSize($r('app.float.font_micro'))
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.brand_accent_orange'))
          }
          .padding({ left: 10, right: 10 })
        }
        .height(32)
        .backgroundColor($r('app.color.chip_orange_bg'))
        .border({ width: 0.8, color: '#38FF8A2B' })
        .responseRegion({ x: -4, y: -4, width: 96, height: 40 })
        .onClick(() => {
          const savedName = sharedSoundEngine.saveCurrentAsStagePreset();
          this.showToast(`已保存「${savedName}」`);
        })
      }
      .width('100%')

      // 音源列表滚动区
      Scroll() {
        Column({ space: 10 }) {
          if (this.editingSlot === 'attack' || this.editingSlot === 'release') {
            Row({ space: 8 }) {
              Text(this.editingSlot === 'attack' ? '无起音（长按直接进入循环）' : '无收尾（松手立即干净停止）')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .layoutWeight(1)
              if (this.getSlotBoundSoundId(this.editingSlot).length === 0) {
                SymbolGlyph($r('sys.symbol.checkmark_circle_fill_1'))
                  .fontSize(16)
                  .fontColor([$r('app.color.brand_primary')])
              }
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
            .backgroundColor(
              this.getSlotBoundSoundId(this.editingSlot).length === 0
                ? $r('app.color.chip_orange_bg')
                : $r('app.color.surface_card_elevated')
            )
            .borderRadius($r('app.float.radius_md'))
            .border({
              width: this.getSlotBoundSoundId(this.editingSlot).length === 0 ? 1.2 : 0.8,
              color: this.getSlotBoundSoundId(this.editingSlot).length === 0
                ? $r('app.color.brand_primary')
                : $r('app.color.border_subtle')
            })
            .onClick(() => {
              sharedSoundEngine.setStageSlotSound(this.editingSlot, '');
              this.showToast('已设为跳过该阶段');
            })
          }

          GridRow({
            columns: 2,
            gutter: { x: 8, y: 8 }
          }) {
            Repeat<SoundAssetItem>(this.allAvailableAssets)
              .each((obj: RepeatItem<SoundAssetItem>) => {
                GridCol() {
                  Row({ space: 8 }) {
                    Column()
                      .width(4)
                      .height(28)
                      .borderRadius(2)
                      .backgroundColor(obj.item.accentColor)

                    Column({ space: 2 }) {
                      Text(obj.item.name)
                        .fontSize(12)
                        .fontWeight(FontWeight.Bold)
                        .fontColor($r('app.color.text_primary'))
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(`${(obj.item.effectiveDurationMs / 1000).toFixed(1)}s · ${obj.item.tag}`)
                        .fontSize($r('app.float.font_micro'))
                        .fontColor($r('app.color.text_secondary'))
                        .fontFeature('"tnum" on')
                        .enableAutoSpacing(true)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)

                    if (this.getSlotBoundSoundId(this.editingSlot) === obj.item.id) {
                      SymbolGlyph($r('sys.symbol.checkmark_circle_fill_1'))
                        .fontSize(16)
                        .fontColor([obj.item.accentColor])
                    }
                  }
                  .width('100%')
                  .padding(10)
                  .backgroundColor(
                    this.getSlotBoundSoundId(this.editingSlot) === obj.item.id
                      ? $r('app.color.surface_card_pressed')
                      : $r('app.color.surface_card_elevated')
                  )
                  .borderRadius($r('app.float.radius_md'))
                  .border({
                    width: this.getSlotBoundSoundId(this.editingSlot) === obj.item.id ? 1.2 : 0.8,
                    color: this.getSlotBoundSoundId(this.editingSlot) === obj.item.id
                      ? obj.item.accentColor
                      : '#18FFFFFF'
                  })
                  .onClick(() => {
                    sharedSoundEngine.setStageSlotSound(this.editingSlot, obj.item.id);
                    sharedSoundEngine.playPadOnce(obj.item);
                  })
                }
              })
              .key((item: SoundAssetItem) => `inline_${item.id}`)
          }
          .width('100%')

          if (this.customPresetsList.length > 0) {
            Column({ space: 6 }) {
              Text('已保存的自建预设')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_secondary'))
                .width('100%')

              Repeat<StageGesturePreset>(this.customPresetsList)
                .each((obj: RepeatItem<StageGesturePreset>) => {
                  Row({ space: 8 }) {
                    Text(obj.item.name)
                      .fontSize(12)
                      .fontWeight(FontWeight.Bold)
                      .fontColor($r('app.color.text_primary'))
                      .layoutWeight(1)

                    Button('应用')
                      .height(32)
                      .fontSize($r('app.float.font_micro'))
                      .fontColor(
                        this.stageState.activeStagePresetId === obj.item.id
                          ? '#FFFFFF'
                          : $r('app.color.text_primary')
                      )
                      .backgroundColor(
                        this.stageState.activeStagePresetId === obj.item.id
                          ? $r('app.color.brand_primary')
                          : $r('app.color.surface_inset')
                      )
                      .responseRegion({ x: -6, y: -4, width: 64, height: 40 })
                      .onClick(() => {
                        sharedSoundEngine.applyStagePreset(obj.item);
                        this.showToast(`已应用「${obj.item.name}」`);
                      })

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
                    .accessibilityText(`删除预设 ${obj.item.name}`)
                    .onClick(() => {
                      sharedSoundEngine.deleteCustomStagePreset(obj.item.id);
                      this.showToast(`已删除「${obj.item.name}」`);
                    })
                  }
                  .width('100%')
                  .padding({ left: 12, right: 10, top: 8, bottom: 8 })
                  .backgroundColor($r('app.color.surface_card_elevated'))
                  .borderRadius($r('app.float.radius_md'))
                  .border({ width: 0.8, color: $r('app.color.border_subtle') })
                })
                .key((item: StageGesturePreset) => `custom_${item.id}`)
            }
            .width('100%')
            .padding({ top: 4 })
          }
        }
        .width('100%')
        .padding({ bottom: isCompactPhone ? 104 : 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 0 })
    .backgroundColor($r('app.color.surface_card'))
    .borderRadius($r('app.float.radius_lg'))
    .border({ width: 0.8, color: $r('app.color.border_subtle') })
    .clip(true)
  }
}
