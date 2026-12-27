import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { curves } from '@kit.ArkUI';
import {
  AppColorMode,
  AppSettingsState,
  SoundAssetItem,
  StageGesturePreset,
  StageStatusState
} from '../model/SoundModels';
import { sharedSoundEngine } from '../engine/SoundEngine';
import { LightEffectCache } from '../utils/LightEffects';

const REC_METER_WEIGHTS: number[] = [0.42, 0.68, 0.92, 1.0, 0.85, 0.96, 0.78, 0.94, 0.82, 0.64, 0.48, 0.36];

/**
 * 独立鸿蒙分组设置页：
 * - 分组一：声学调音台（倍速/变调、音量、自然防机械微扰）
 * - 分组二：外观与沉浸光感（跟随系统 / 浅色雪域 / 深色暗夜、点光源、触感、舞台预设）
 * - 分组三：完整「音源库与数据管理」（真实导入本地音频、AudioCapturer 现场录音、
 *   自建音源管理列表试听/绑定/删除、存储统计、清理烘焙缓存、分段与舞台重置）
 */
@ComponentV2
export struct SettingsPage {
  @Require @Param settings: AppSettingsState;
  @Require @Param stageState: StageStatusState;

  @Local isImporting: boolean = false;

  aboutToAppear(): void {
    sharedSoundEngine.refreshStorageStats();
  }

  @Computed
  get ratePresetLabel(): string {
    if (this.settings.playbackRate < 0.85) {
      return `${this.settings.playbackRate.toFixed(2)}x 沧桑水牛`;
    }
    if (this.settings.playbackRate > 1.25) {
      return `${this.settings.playbackRate.toFixed(2)}x 奶凶机关枪`;
    }
    return `${this.settings.playbackRate.toFixed(2)}x 标准原声`;
  }

  @Computed
  get customSegmentCount(): number {
    const _v = this.stageState.libraryVersion;
    let count = 0;
    const assets = sharedSoundEngine.soundAssets;
    for (let i = 0; i < assets.length; i++) {
      if (assets[i].isCustomTrimmed) {
        count += 1;
      }
    }
    return count;
  }

  @Computed
  get builtinAssetCount(): number {
    const _v = this.stageState.libraryVersion;
    let count = 0;
    const assets = sharedSoundEngine.soundAssets;
    for (let i = 0; i < assets.length; i++) {
      if (!assets[i].isUserCustom) {
        count += 1;
      }
    }
    return count;
  }

  @Computed
  get userCustomAssets(): SoundAssetItem[] {
    const _v = this.stageState.libraryVersion;
    const list: SoundAssetItem[] = [];
    const assets = sharedSoundEngine.soundAssets;
    for (let i = 0; i < assets.length; i++) {
      if (assets[i].isUserCustom) {
        list.push(assets[i]);
      }
    }
    return list;
  }

  @Computed
  get totalStorageLabel(): string {
    const totalKb = this.stageState.cacheSizeKb + this.stageState.customStorageKb;
    if (totalKb >= 1024) {
      return `${(totalKb / 1024).toFixed(2)} MB`;
    }
    return `${totalKb} KB`;
  }

  private showToast(msg: string | Resource): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: msg, duration: 1700 });
    } catch (_err) {
      // 忽略异常环境
    }
  }

  private getAbilityContext(): common.UIAbilityContext | undefined {
    try {
      return this.getUIContext().getHostContext() as common.UIAbilityContext;
    } catch (_e) {
      return undefined;
    }
  }

  private applyAppColorMode(mode: AppColorMode): void {
    this.settings.colorMode = mode;
    try {
      const ctx = this.getAbilityContext();
      if (ctx !== undefined) {
        let targetMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
        if (mode === 'light') {
          targetMode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
        } else if (mode === 'dark') {
          targetMode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
        }
        ctx.getApplicationContext().setColorMode(targetMode);
      }
    } catch (_err) {
      // 忽略异常环境
    }
    const label = mode === 'auto' ? '跟随系统' : (mode === 'light' ? '浅色雪域' : '深色暗夜');
    this.showToast(`外观模式已切换为「${label}」`);
  }

  private async handleImportAudio(): Promise<void> {
    if (this.isImporting || this.stageState.isRecording) {
      return;
    }
    const ctx = this.getAbilityContext();
    if (ctx === undefined) {
      this.showToast('当前环境无法拉起文件选择器');
      return;
    }
    this.isImporting = true;
    try {
      const importedName = await sharedSoundEngine.importLocalAudio(ctx);
      if (importedName === '__LOAD_FAIL__') {
        this.showToast('音频解码失败，请优先选择 10 秒内的 WAV / MP3 音频');
      } else if (importedName.length > 0) {
        this.showToast(`已导入「${importedName}」并加入音库与舞台！`);
      }
    } finally {
      this.isImporting = false;
    }
  }

  private async handleToggleRecording(): Promise<void> {
    if (this.stageState.isRecording) {
      const savedName = await sharedSoundEngine.stopRecordingAndSave();
      if (savedName.length > 0) {
        this.showToast(`录音已入库：「${savedName}」，可在音库精细分段`);
      } else {
        this.showToast('录音过短或声音太轻，未保存');
      }
      return;
    }

    const ctx = this.getAbilityContext();
    if (ctx === undefined) {
      this.showToast('当前环境无法访问麦克风');
      return;
    }
    const started = await sharedSoundEngine.startRecording(ctx);
    if (!started) {
      this.showToast('未获得麦克风权限，请在系统设置中允许录音权限');
    }
  }

  private async handleCancelRecording(): Promise<void> {
    await sharedSoundEngine.cancelRecording();
    this.showToast('已取消本次录音');
  }

  private async handleClearCache(): Promise<void> {
    const freedKb = await sharedSoundEngine.clearBakedCache();
    if (freedKb > 0) {
      this.showToast(`已清理过期烘焙缓存 ${freedKb} KB`);
    } else {
      this.showToast('缓存已处于最精简状态，无需清理');
    }
  }

  private confirmResetSegments(): void {
    try {
      this.getUIContext().getPromptAction().showDialog({
        title: '恢复全部分段默认切点',
        message: '将把所有音源的起止切点、淡化时长与单发/长按模式恢复为初始默认值（不会删除自建录音/导入音频）。',
        buttons: [
          { text: '取消', color: '#888888' },
          { text: '确认恢复', color: '#E8541A' }
        ]
      }).then((res) => {
        if (res.index === 1) {
          sharedSoundEngine.resetAllSegmentsToDefault();
          this.showToast('已恢复全部音源默认切点');
        }
      }).catch(() => {});
    } catch (_e) {
      sharedSoundEngine.resetAllSegmentsToDefault();
      this.showToast('已恢复全部音源默认切点');
    }
  }

  private confirmResetStageConfig(): void {
    try {
      this.getUIContext().getPromptAction().showDialog({
        title: '重置舞台手势与自建预设',
        message: '将清除所有自建舞台预设，并将轻点/长按绑定恢复为「老吴经典」默认配置。',
        buttons: [
          { text: '取消', color: '#888888' },
          { text: '确认重置', color: '#E84026' }
        ]
      }).then((res) => {
        if (res.index === 1) {
          sharedSoundEngine.resetStageConfigToDefault();
          this.showToast('已恢复舞台默认手势与预设');
        }
      }).catch(() => {});
    } catch (_e) {
      sharedSoundEngine.resetStageConfigToDefault();
      this.showToast('已恢复舞台默认手势与预设');
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scroll() {
        Column({ space: 14 }) {
          // 分组一：声学调音台
          Column({ space: 12 }) {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
                .fontSize(17)
                .fontColor([$r('app.color.brand_accent_orange')])
              Text($r('app.string.tuning_panel_title'))
                .fontSize($r('app.float.font_title_md'))
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text(this.ratePresetLabel)
                .fontSize($r('app.float.font_caption'))
                .fontColor($r('app.color.brand_accent_orange'))
                .fontFeature('"tnum" on')
                .enableAutoSpacing(true)
            }
            .width('100%')

            Row({ space: 8 }) {
              this.SpeedPresetChip('0.75x 沧桑水牛', 0.75)
              this.SpeedPresetChip('1.0x 原声', 1.0)
              this.SpeedPresetChip('1.35x 机关枪', 1.35)
            }
            .width('100%')

            Column({ space: 4 }) {
              Row() {
                Text('精细倍速 / 变调')
                  .fontSize($r('app.float.font_caption'))
                  .fontColor($r('app.color.text_secondary'))
                Blank()
                Text(`${this.settings.playbackRate.toFixed(2)}x`)
                  .fontSize($r('app.float.font_caption'))
                  .fontColor($r('app.color.text_primary'))
                  .fontFeature('"tnum" on')
              }
              .width('100%')

              Slider({
                value: this.settings.playbackRate,
                min: 0.5,
                max: 2.0,
                step: 0.05
              })
                .selectedColor($r('app.color.brand_primary'))
                .trackColor($r('app.color.slider_track'))
                .onChange((v: number) => {
                  this.settings.playbackRate = Number(v.toFixed(2));
                  sharedSoundEngine.onPlaybackRateChanged();
                })
            }
            .width('100%')

            Column({ space: 4 }) {
              Row() {
                Text('主输出音量')
                  .fontSize($r('app.float.font_caption'))
                  .fontColor($r('app.color.text_secondary'))
                Blank()
                Text(`${Math.round(this.settings.masterVolume * 100)}%`)
                  .fontSize($r('app.float.font_caption'))
                  .fontColor($r('app.color.brand_accent_cyan'))
                  .fontFeature('"tnum" on')
              }
              .width('100%')

              Slider({
                value: Math.round(this.settings.masterVolume * 100),
                min: 10,
                max: 100,
                step: 5
              })
                .selectedColor($r('app.color.brand_accent_cyan'))
                .trackColor($r('app.color.slider_track'))
                .onChange((v: number) => {
                  this.settings.masterVolume = Number((v / 100).toFixed(2));
                })
            }
            .width('100%')

            Row() {
              Column({ space: 2 }) {
                Text('自然防机械微扰')
                  .fontSize($r('app.float.font_body'))
                  .fontColor($r('app.color.text_primary'))
                Text('每次触发加入 ±2.5% 随机音高抖动，更贴近真猫')
                  .fontSize($r('app.float.font_micro'))
                  .fontColor($r('app.color.text_secondary'))
                  .enableAutoSpacing(true)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.settings.naturalJitter })
                .selectedColor($r('app.color.brand_primary'))
                .onChange((isOn: boolean) => {
                  this.settings.naturalJitter = isOn;
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding($r('app.float.card_padding'))
          .backgroundColor($r('app.color.surface_card'))
          .borderRadius($r('app.float.radius_lg'))
          .border({ width: 0.8, color: $r('app.color.border_subtle') })
          .visualEffect(LightEffectCache.featherBorder(this.settings.immersiveLightEnabled))

          // 分组二：外观模式与沉浸光感
          Column({ space: 14 }) {
            Text('外观与沉浸光感')
              .fontSize($r('app.float.font_title_md'))
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .width('100%')

            Column({ space: 8 }) {
              Text('深浅色外观')
                .fontSize($r('app.float.font_caption'))
                .fontColor($r('app.color.text_secondary'))
                .width('100%')

              Row({ space: 8 }) {
                this.ColorModeChip('跟随系统', 'auto')
                this.ColorModeChip('浅色雪域', 'light')
                this.ColorModeChip('深色暗夜', 'dark')
              }
              .width('100%')
            }
            .width('100%')

            Row() {
              Column({ space: 2 }) {
                Text('点光源沉浸光感')
                  .fontSize($r('app.float.font_body'))
                  .fontColor($r('app.color.text_primary'))
                Text('开启后按压音板会实时照亮相邻卡片琉璃边框')
                  .fontSize($r('app.float.font_micro'))
                  .fontColor($r('app.color.text_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.settings.immersiveLightEnabled })
                .selectedColor($r('app.color.brand_primary'))
                .onChange((isOn: boolean) => {
                  this.settings.immersiveLightEnabled = isOn;
                })
            }
            .width('100%')

            Row() {
              Column({ space: 2 }) {
                Text('线性马达触感反馈')
                  .fontSize($r('app.float.font_body'))
                  .fontColor($r('app.color.text_primary'))
                Text('哈气与蓄力连击时联动震动反馈')
                  .fontSize($r('app.float.font_micro'))
                  .fontColor($r('app.color.text_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.settings.hapticEnabled })
                .selectedColor($r('app.color.brand_primary'))
                .onChange((isOn: boolean) => {
                  this.settings.hapticEnabled = isOn;
                })
            }
            .width('100%')

            Column({ space: 8 }) {
              Text('沉浸舞台轻点 / 长按预设')
                .fontSize($r('app.float.font_caption'))
                .fontColor($r('app.color.text_secondary'))
                .width('100%')

              Flex({ wrap: FlexWrap.Wrap }) {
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
                      .margin({ right: 8, bottom: 8 })
                      .borderRadius($r('app.float.radius_lg'))
                      .border({
                        width: 0.8,
                        color: this.stageState.activeStagePresetId === obj.item.id ? '#36FFE0C2' : $r('app.color.border_subtle')
                      })
                      .onClick(() => {
                        sharedSoundEngine.applyStagePreset(obj.item);
                        this.showToast(`已切换舞台预设：${obj.item.name}`);
                      })
                  })
                  .key((item: StageGesturePreset) => item.id)
              }
              .width('100%')
            }
            .width('100%')
          }
          .width('100%')
          .padding($r('app.float.card_padding'))
          .backgroundColor($r('app.color.surface_card'))
          .borderRadius($r('app.float.radius_lg'))
          .border({ width: 0.8, color: $r('app.color.border_subtle') })
          .visualEffect(LightEffectCache.featherBorder(this.settings.immersiveLightEnabled))

          // 分组三：完整音源库与数据管理
          Column({ space: 12 }) {
            Row() {
              Text('音源库与数据管理')
                .fontSize($r('app.float.font_title_md'))
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text(`已微调 ${this.customSegmentCount} 段`)
                .fontSize($r('app.float.font_micro'))
                .fontColor($r('app.color.brand_accent_cyan'))
                .fontFeature('"tnum" on')
                .enableAutoSpacing(true)
            }
            .width('100%')

            // 存储与音库总览三联指标卡
            Row({ space: 8 }) {
              this.StorageMetricTile('内置原声', `${this.builtinAssetCount} 段`)
              this.StorageMetricTile('自建音源', `${this.stageState.customAssetCount} 段`)
              this.StorageMetricTile('数据占用', this.totalStorageLabel)
            }
            .width('100%')

            // 核心录入操作：真实文件导入 + 真实麦克风录音
            Row({ space: 10 }) {
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.folder_fill'))
                    .fontSize(16)
                    .fontColor(['#FFFFFF'])
                  Text(this.isImporting ? '导入中…' : $r('app.string.btn_import_audio'))
                    .fontSize($r('app.float.font_body'))
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FFFFFF')
                }
              }
              .layoutWeight(1)
              .height(42)
              .backgroundColor($r('app.color.brand_primary'))
              .enabled(!this.isImporting && !this.stageState.isRecording)
              .onClick(() => {
                this.handleImportAudio();
              })

              Button({ type: ButtonType.Capsule }) {
                Row({ space: 6 }) {
                  SymbolGlyph(this.stageState.isRecording ? $r('sys.symbol.stop_circle_fill') : $r('sys.symbol.mic_fill'))
                    .fontSize(16)
                    .fontColor([this.stageState.isRecording ? '#FFFFFF' : $r('app.color.text_primary')])
                  Text(this.stageState.isRecording ? '停止并入库' : $r('app.string.btn_record_audio'))
                    .fontSize($r('app.float.font_body'))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.stageState.isRecording ? '#FFFFFF' : $r('app.color.text_primary'))
                }
              }
              .layoutWeight(1)
              .height(42)
              .backgroundColor(
                this.stageState.isRecording
                  ? $r('app.color.status_danger')
                  : $r('app.color.surface_card_elevated')
              )
              .border({
                width: 0.8,
                color: this.stageState.isRecording ? '#44FFFFFF' : $r('app.color.border_subtle')
              })
              .onClick(() => {
                this.handleToggleRecording();
              })
            }
            .width('100%')

            // 现场录音实时电平工作条（录音时平滑原地展开）
            if (this.stageState.isRecording) {
              Column({ space: 10 }) {
                Row({ space: 8 }) {
                  Column()
                    .width(8)
                    .height(8)
                    .borderRadius(4)
                    .backgroundColor($r('app.color.status_danger'))
                  Text(`正在采集 ${(this.stageState.recordingDurationMs / 1000).toFixed(1)}s / 15.0s`)
                    .fontSize($r('app.float.font_caption'))
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_primary'))
                    .fontFeature('"tnum" on')
                    .enableAutoSpacing(true)
                  Blank()
                  Text('取消')
                    .fontSize($r('app.float.font_caption'))
                    .fontColor($r('app.color.text_secondary'))
                    .responseRegion({ x: -10, y: -10, width: 48, height: 40 })
                    .accessibilityRole(AccessibilityRoleType.BUTTON)
                    .accessibilityText('取消当前录音')
                    .onClick(() => {
                      this.handleCancelRecording();
                    })
                }
                .width('100%')

                // 12 柱实时麦克风采集电平波
                Row({ space: 4 }) {
                  ForEach(REC_METER_WEIGHTS, (weight: number, idx: number) => {
                    Column()
                      .layoutWeight(1)
                      .height(Math.max(5, Math.round((0.12 + this.stageState.recordingLevel * 0.88) * weight * 30)))
                      .backgroundColor($r('app.color.status_danger'))
                      .borderRadius(3)
                      .animation({ duration: 90, curve: Curve.EaseOut })
                  }, (_w: number, idx: number) => `rec_bar_${idx}`)
                }
                .width('100%')
                .height(32)
                .alignItems(VerticalAlign.Center)
                .padding({ left: 8, right: 8 })
                .backgroundColor($r('app.color.surface_waveform_well'))
                .borderRadius($r('app.float.radius_sm'))
              }
              .width('100%')
              .padding(12)
              .backgroundColor($r('app.color.chip_tap_active_bottom'))
              .borderRadius($r('app.float.radius_md'))
              .border({ width: 0.8, color: $r('app.color.status_danger') })
              .transition(
                TransitionEffect.OPACITY
                  .combine(TransitionEffect.translate({ y: -6 }))
                  .animation({ curve: curves.springMotion(0.36, 0.88) })
              )
            }

            // 自建音源管理列表（试听 / 一键绑定轻点 / 删除）
            if (this.userCustomAssets.length > 0) {
              Column({ space: 8 }) {
                Row() {
                  Text(`我的自建音源 (${this.userCustomAssets.length})`)
                    .fontSize($r('app.float.font_caption'))
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.text_secondary'))
                    .fontFeature('"tnum" on')
                    .enableAutoSpacing(true)
                  Blank()
                  Text('已自动同步至音库与舞台')
                    .fontSize($r('app.float.font_micro'))
                    .fontColor($r('app.color.text_tertiary'))
                }
                .width('100%')

                Repeat<SoundAssetItem>(this.userCustomAssets)
                  .each((obj: RepeatItem<SoundAssetItem>) => {
                    Row({ space: 8 }) {
                      Text(obj.item.tag)
                        .fontSize($r('app.float.font_micro'))
                        .fontWeight(FontWeight.Bold)
                        .fontColor('#FFFFFF')
                        .backgroundColor(obj.item.accentColor)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius($r('app.float.radius_xs'))

                      Column({ space: 2 }) {
                        Text(obj.item.name)
                          .fontSize($r('app.float.font_body'))
                          .fontWeight(FontWeight.Bold)
                          .fontColor($r('app.color.text_primary'))
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(`${(obj.item.effectiveDurationMs / 1000).toFixed(2)}s · ${obj.item.isDirectEncoded ? '直通解码' : '支持波形分段'}`)
                          .fontSize($r('app.float.font_micro'))
                          .fontColor($r('app.color.text_secondary'))
                          .fontFeature('"tnum" on')
                          .enableAutoSpacing(true)
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)

                      // 试听按钮（40vp 触控热区）
                      Row() {
                        SymbolGlyph($r('sys.symbol.play_fill'))
                          .fontSize(14)
                          .fontColor([$r('app.color.brand_primary')])
                      }
                      .width(32)
                      .height(32)
                      .justifyContent(FlexAlign.Center)
                      .alignItems(VerticalAlign.Center)
                      .backgroundColor($r('app.color.chip_orange_bg'))
                      .borderRadius($r('app.float.radius_sm'))
                      .responseRegion({ x: -4, y: -4, width: 40, height: 40 })
                      .accessibilityRole(AccessibilityRoleType.BUTTON)
                      .accessibilityText(`试听 ${obj.item.name}`)
                      .onClick(() => {
                        sharedSoundEngine.playPadOnce(obj.item);
                      })

                      // 设为舞台轻点按钮
                      Row() {
                        Text('轻点')
                          .fontSize($r('app.float.font_micro'))
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.text_primary'))
                      }
                      .height(32)
                      .padding({ left: 8, right: 8 })
                      .justifyContent(FlexAlign.Center)
                      .backgroundColor($r('app.color.surface_inset'))
                      .borderRadius($r('app.float.radius_sm'))
                      .responseRegion({ x: -4, y: -4, width: 48, height: 40 })
                      .accessibilityRole(AccessibilityRoleType.BUTTON)
                      .accessibilityText(`将 ${obj.item.name} 设为舞台轻点音效`)
                      .onClick(() => {
                        sharedSoundEngine.setStageSlotSound('tap', obj.item.id);
                        this.showToast(`已将「${obj.item.name}」设为舞台轻点音效`);
                      })

                      // 删除自建音源按钮（40vp 触控热区）
                      Row() {
                        SymbolGlyph($r('sys.symbol.trash'))
                          .fontSize(14)
                          .fontColor([$r('app.color.status_danger')])
                      }
                      .width(32)
                      .height(32)
                      .justifyContent(FlexAlign.Center)
                      .alignItems(VerticalAlign.Center)
                      .backgroundColor($r('app.color.surface_inset'))
                      .borderRadius($r('app.float.radius_sm'))
                      .responseRegion({ x: -4, y: -4, width: 40, height: 40 })
                      .accessibilityRole(AccessibilityRoleType.BUTTON)
                      .accessibilityText(`删除自建音源 ${obj.item.name}`)
                      .onClick(() => {
                        const targetName = obj.item.name;
                        sharedSoundEngine.deleteCustomAsset(obj.item.id).then((ok: boolean) => {
                          if (ok) {
                            this.showToast(`已删除「${targetName}」`);
                          }
                        });
                      })
                    }
                    .width('100%')
                    .padding({ left: 10, right: 8, top: 8, bottom: 8 })
                    .backgroundColor($r('app.color.surface_card_elevated'))
                    .borderRadius($r('app.float.radius_md'))
                    .border({ width: 0.8, color: $r('app.color.border_subtle') })
                  })
                  .key((item: SoundAssetItem) => `mgr_${item.id}`)
              }
              .width('100%')
              .padding({ top: 4 })
            } else {
              Text('支持导入 WAV / MP3 / M4A 本地音频，或点击「现场录音」采集自家猫咪哈气声（最长 15 秒，自动降噪裁剪与音量归一化）')
                .fontSize($r('app.float.font_micro'))
                .fontColor($r('app.color.text_tertiary'))
                .lineHeight(18)
                .enableAutoSpacing(true)
                .width('100%')
            }

            // 数据维护操作行：清理缓存 + 重置分段 + 重置舞台预设
            Button({ type: ButtonType.Capsule }) {
              Row({ space: 6 }) {
                SymbolGlyph($r('sys.symbol.clean'))
                  .fontSize(15)
                  .fontColor([$r('app.color.brand_accent_cyan')])
                Text(`清理音频烘焙缓存 (${this.stageState.cacheSizeKb} KB)`)
                  .fontSize($r('app.float.font_caption'))
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.brand_accent_cyan'))
                  .fontFeature('"tnum" on')
                  .enableAutoSpacing(true)
              }
            }
            .width('100%')
            .height(40)
            .backgroundColor($r('app.color.chip_cyan_bg'))
            .border({ width: 0.8, color: '#334DD6E8' })
            .onClick(() => {
              this.handleClearCache();
            })

            Row({ space: 10 }) {
              Button({ type: ButtonType.Capsule }) {
                Row({ space: 5 }) {
                  SymbolGlyph($r('sys.symbol.arrow_counterclockwise'))
                    .fontSize(14)
                    .fontColor([$r('app.color.status_warning')])
                  Text('恢复默认切点')
                    .fontSize($r('app.float.font_caption'))
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.status_warning'))
                }
              }
              .layoutWeight(1)
              .height(40)
              .backgroundColor($r('app.color.chip_warning_bg'))
              .border({ width: 0.8, color: '#33F2B84B' })
              .onClick(() => {
                this.confirmResetSegments();
              })

              Button({ type: ButtonType.Capsule }) {
                Row({ space: 5 }) {
                  SymbolGlyph($r('sys.symbol.trash'))
                    .fontSize(14)
                    .fontColor([$r('app.color.status_danger')])
                  Text('重置舞台预设')
                    .fontSize($r('app.float.font_caption'))
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.status_danger'))
                }
              }
              .layoutWeight(1)
              .height(40)
              .backgroundColor($r('app.color.chip_tap_active_bottom'))
              .border({ width: 0.8, color: '#33E84026' })
              .onClick(() => {
                this.confirmResetStageConfig();
              })
            }
            .width('100%')
          }
          .width('100%')
          .padding($r('app.float.card_padding'))
          .backgroundColor($r('app.color.surface_card'))
          .borderRadius($r('app.float.radius_lg'))
          .border({ width: 0.8, color: $r('app.color.border_subtle') })
          .visualEffect(LightEffectCache.featherBorder(this.settings.immersiveLightEnabled))
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 112 })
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

  @Builder
  StorageMetricTile(label: string, value: string) {
    Column({ space: 3 }) {
      Text(value)
        .fontSize($r('app.float.font_body'))
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .fontFeature('"tnum" on')
        .enableAutoSpacing(true)
      Text(label)
        .fontSize($r('app.float.font_micro'))
        .fontColor($r('app.color.text_secondary'))
    }
    .layoutWeight(1)
    .padding({ top: 9, bottom: 9, left: 6, right: 6 })
    .backgroundColor($r('app.color.surface_inset'))
    .borderRadius($r('app.float.radius_md'))
    .border({ width: 0.8, color: $r('app.color.border_subtle') })
  }

  @Builder
  ColorModeChip(label: string, mode: AppColorMode) {
    Text(label)
      .layoutWeight(1)
      .height(40)
      .textAlign(TextAlign.Center)
      .fontSize($r('app.float.font_caption'))
      .fontWeight(this.settings.colorMode === mode ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.settings.colorMode === mode ? '#FFFFFF' : $r('app.color.text_secondary'))
      .linearGradient({
        angle: 135,
        colors: this.settings.colorMode === mode
          ? [['#FF8E3C', 0.0], ['#E84F1C', 1.0]]
          : [[$r('app.color.surface_pill_top'), 0.0], [$r('app.color.surface_pill_bottom'), 1.0]]
      })
      .borderRadius($r('app.float.radius_lg'))
      .border({
        width: 0.8,
        color: this.settings.colorMode === mode ? '#36FFE0C2' : $r('app.color.border_subtle')
      })
      .accessibilityRole(AccessibilityRoleType.BUTTON)
      .accessibilityText(`切换外观模式为${label}`)
      .onClick(() => {
        this.applyAppColorMode(mode);
      })
  }

  @Builder
  SpeedPresetChip(label: string, rate: number) {
    Text(label)
      .layoutWeight(1)
      .height(40)
      .textAlign(TextAlign.Center)
      .fontSize($r('app.float.font_micro'))
      .fontFeature('"tnum" on')
      .enableAutoSpacing(true)
      .fontWeight(Math.abs(this.settings.playbackRate - rate) < 0.03 ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(Math.abs(this.settings.playbackRate - rate) < 0.03 ? '#FFFFFF' : $r('app.color.text_secondary'))
      .linearGradient({
        angle: 135,
        colors: Math.abs(this.settings.playbackRate - rate) < 0.03
          ? [['#FF8E3C', 0.0], ['#E84F1C', 1.0]]
          : [[$r('app.color.surface_pill_top'), 0.0], [$r('app.color.surface_pill_bottom'), 1.0]]
      })
      .borderRadius($r('app.float.radius_lg'))
      .border({
        width: 0.8,
        color: Math.abs(this.settings.playbackRate - rate) < 0.03 ? '#36FFE0C2' : $r('app.color.border_subtle')
      })
      .onClick(() => {
        this.settings.playbackRate = rate;
        sharedSoundEngine.onPlaybackRateChanged();
        this.showToast(`已切换倍速：${rate.toFixed(2)}x`);
      })
  }
}
