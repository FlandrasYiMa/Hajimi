import { common } from '@kit.AbilityKit';
import { curves, SymbolGlyphModifier } from '@kit.ArkUI';
import { hdsMaterial, HdsTabs, HdsTabsController } from '@kit.UIDesignKit';
import { sharedSoundEngine } from '../engine/SoundEngine';
import { SequencerViewModel } from '../viewmodel/SequencerViewModel';
import { SegmentsViewModel } from '../viewmodel/SegmentsViewModel';
import { AmbientLightBackdrop } from '../components/AmbientLightBackdrop';
import { SoundboardPage } from './SoundboardPage';
import { SequencerPage } from './SequencerPage';
import { SegmentsPage } from './SegmentsPage';
import { SettingsPage } from './SettingsPage';

@Entry
@ComponentV2
struct Index {
  @Local currentTabIndex: number = 0;
  @Local currentBreakpoint: string = 'sm';
  @Local materialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.EXQUISITE;

  private tabsController: HdsTabsController = new HdsTabsController();
  private sequencerVM: SequencerViewModel = new SequencerViewModel();
  private segmentsVM: SegmentsViewModel = new SegmentsViewModel();

  private createTabIcon(symbolRes: Resource, selected: boolean): SymbolGlyphModifier {
    return new SymbolGlyphModifier(symbolRes)
      .fontSize(24)
      .renderingStrategy(SymbolRenderingStrategy.MULTIPLE_OPACITY)
      .fontColor([selected ? $r('app.color.brand_primary') : $r('app.color.text_secondary')])
      .symbolEffect(
        new BounceSymbolEffect(EffectScope.WHOLE, EffectDirection.DOWN),
        selected
      );
  }

  @Computed
  get isWideScreen(): boolean {
    return this.currentBreakpoint === 'lg';
  }

  @Computed
  get isAnythingPlaying(): boolean {
    return sharedSoundEngine.stageState.mood !== 'idle' || sharedSoundEngine.comboState.isPlaying;
  }

  @Computed
  get currentPageTitle(): Resource {
    if (this.currentTabIndex === 1) {
      return $r('app.string.tab_sequencer');
    }
    if (this.currentTabIndex === 2) {
      return $r('app.string.tab_segments_header');
    }
    if (this.currentTabIndex === 3) {
      return $r('app.string.tab_settings');
    }
    return $r('app.string.app_header_title');
  }

  aboutToAppear(): void {
    try {
      const supported: Array<hdsMaterial.MaterialType> = hdsMaterial.getSystemMaterialTypes();
      if (supported.indexOf(hdsMaterial.MaterialType.IMMERSIVE) < 0) {
        this.materialLevel = hdsMaterial.MaterialLevel.SMOOTH;
      } else {
        this.materialLevel = hdsMaterial.MaterialLevel.EXQUISITE;
      }
    } catch (_err) {
      this.materialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
    }

    const ctx = this.getUIContext().getHostContext() as common.Context;
    if (ctx !== undefined) {
      sharedSoundEngine.init(ctx);
    }
  }

  aboutToDisappear(): void {
    sharedSoundEngine.release();
  }

  /**
   * 遵循华为通用 UX 体验标准 2.1.1.1（系统返回）：
   * 侧滑返回优先收起当前展开的内嵌自定义面板或分段剪辑器，再退出应用。
   */
  onBackPress(): boolean {
    if (this.currentTabIndex === 0 && sharedSoundEngine.stageState.isStageEditorOpen) {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.42, 0.88) }, () => {
        sharedSoundEngine.stageState.isStageEditorOpen = false;
      });
      return true;
    }
    if (this.currentTabIndex === 2 && sharedSoundEngine.stageState.isTrimmerOpen) {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.4, 0.88) }, () => {
        sharedSoundEngine.stageState.isTrimmerOpen = false;
      });
      return true;
    }
    return false;
  }

  private handleEmergencyStop(): void {
    sharedSoundEngine.stopAll();
    try {
      this.getUIContext().getPromptAction().showToast({
        message: $r('app.string.toast_stopped'),
        duration: 1200
      });
    } catch (_err) {
      // 忽略异常环境
    }
  }

  build() {
    Stack() {
      // Layer 0：动态情绪极光光幕
      AmbientLightBackdrop({ stageState: sharedSoundEngine.stageState })

      // Layer 1：精简顶部栏 + 4 Tab 沉浸光感容器
      Column() {
        GridRow({
          breakpoints: { value: ['320vp', '600vp', '840vp'], reference: BreakpointsReference.WindowSize }
        })
          .height(0)
          .onBreakpointChange((bp: string) => {
            this.currentBreakpoint = bp;
          })

        // 鸿蒙 56vp 沉浸式通透标题栏（深浅双色自适应渐变蒙层 + 40vp+ 人因热区）
        Stack({ alignContent: Alignment.Top }) {
          Column()
            .width('100%')
            .height(76)
            .linearGradient({
              angle: 180,
              colors: [
                [$r('app.color.scrim_top_start'), 0.0],
                [$r('app.color.scrim_top_mid'), 0.58],
                [$r('app.color.scrim_clear'), 1.0]
              ]
            })
            .hitTestBehavior(HitTestMode.None)

          Row({ space: 8 }) {
            Text(this.currentPageTitle)
              .fontSize($r('app.float.font_title_lg'))
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .enableAutoSpacing(true)

            if (this.currentTabIndex === 0) {
              Text(`${sharedSoundEngine.settingsState.playbackRate.toFixed(2)}x`)
                .fontSize($r('app.float.font_micro'))
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.brand_accent_orange'))
                .fontFeature('"tnum" on')
                .backgroundColor($r('app.color.chip_orange_bg'))
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .borderRadius($r('app.float.radius_sm'))
                .border({ width: 0.8, color: '#2EFF8E47' })
                .responseRegion({ x: -8, y: -8, width: 68, height: 44 })
                .accessibilityRole(AccessibilityRoleType.BUTTON)
                .accessibilityText('点击进入设置调节倍速')
                .onClick(() => {
                  this.currentTabIndex = 3;
                  this.tabsController.changeIndex(3);
                })
            }

            Blank()

            Button({ type: ButtonType.Capsule }) {
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.stop_circle_fill'))
                  .fontSize(16)
                  .fontColor([this.isAnythingPlaying ? '#FFFFFF' : $r('app.color.text_primary')])
                Text($r('app.string.btn_emergency_stop'))
                  .fontSize($r('app.float.font_caption'))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.isAnythingPlaying ? '#FFFFFF' : $r('app.color.text_primary'))
              }
              .padding({ left: 14, right: 14 })
            }
            .height(40)
            .backgroundColor(
              this.isAnythingPlaying
                ? $r('app.color.status_danger')
                : $r('app.color.surface_card_elevated')
            )
            .border({
              width: 0.8,
              color: this.isAnythingPlaying ? '#44FFFFFF' : $r('app.color.border_subtle')
            })
            .shadow({
              radius: 8,
              color: $r('app.color.shadow_ambient'),
              offsetX: 0,
              offsetY: 2
            })
            .accessibilityText('一键急停，立即停止所有播放')
            .onClick(() => {
              this.handleEmergencyStop();
            })
          }
          .width('100%')
          .height(56)
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height(56)

        // 4 Tab 原生 HdsTabs 悬浮沉浸光感胶囊导航
        HdsTabs({
          barPosition: this.isWideScreen ? BarPosition.Start : BarPosition.End,
          index: this.currentTabIndex,
          controller: this.tabsController
        }) {
          TabContent() {
            SoundboardPage({
              stageState: sharedSoundEngine.stageState,
              settings: sharedSoundEngine.settingsState,
              breakpoint: this.currentBreakpoint
            })
          }
          .tabBar(
            new BottomTabBarStyle(
              {
                normal: this.createTabIcon($r('sys.symbol.speaker_wave_3'), false),
                selected: this.createTabIcon($r('sys.symbol.speaker_wave_3'), true)
              },
              $r('app.string.tab_soundboard')
            )
              .labelStyle({
                selectedColor: $r('app.color.brand_primary'),
                unselectedColor: $r('app.color.text_secondary')
              })
          )

          TabContent() {
            SequencerPage({
              comboState: sharedSoundEngine.comboState,
              viewModel: this.sequencerVM,
              settings: sharedSoundEngine.settingsState
            })
          }
          .tabBar(
            new BottomTabBarStyle(
              {
                normal: this.createTabIcon($r('sys.symbol.music_note_list'), false),
                selected: this.createTabIcon($r('sys.symbol.music_note_list'), true)
              },
              $r('app.string.tab_sequencer')
            )
              .labelStyle({
                selectedColor: $r('app.color.brand_primary'),
                unselectedColor: $r('app.color.text_secondary')
              })
          )

          TabContent() {
            SegmentsPage({
              viewModel: this.segmentsVM,
              stageState: sharedSoundEngine.stageState,
              settings: sharedSoundEngine.settingsState
            })
          }
          .tabBar(
            new BottomTabBarStyle(
              {
                normal: this.createTabIcon($r('sys.symbol.waveform_cut'), false),
                selected: this.createTabIcon($r('sys.symbol.waveform_cut'), true)
              },
              $r('app.string.tab_segments')
            )
              .labelStyle({
                selectedColor: $r('app.color.brand_primary'),
                unselectedColor: $r('app.color.text_secondary')
              })
          )

          TabContent() {
            SettingsPage({
              settings: sharedSoundEngine.settingsState,
              stageState: sharedSoundEngine.stageState
            })
          }
          .tabBar(
            new BottomTabBarStyle(
              {
                normal: this.createTabIcon($r('sys.symbol.gearshape'), false),
                selected: this.createTabIcon($r('sys.symbol.gearshape'), true)
              },
              $r('app.string.tab_settings')
            )
              .labelStyle({
                selectedColor: $r('app.color.brand_primary'),
                unselectedColor: $r('app.color.text_secondary')
              })
          )
        }
        .vertical(this.isWideScreen)
        .barOverlap(!this.isWideScreen)
        .barFloatingStyle(
          this.isWideScreen
            ? undefined
            : {
              barBottomMargin: 14,
              lightColor: '#FF8A2B',
              systemMaterialEffect: {
                materialType: hdsMaterial.MaterialType.ADAPTIVE,
                materialLevel: this.materialLevel
              }
            }
        )
        .scrollable(!sharedSoundEngine.stageState.isHolding)
        .animationDuration(220)
        .onChange((index: number) => {
          this.currentTabIndex = index;
        })
        .layoutWeight(1)
        .width('100%')
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
