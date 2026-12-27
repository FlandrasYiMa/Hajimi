import { CatMood, StageStatusState } from '../model/SoundModels';

/**
 * 全屏动态情绪氛围光幕（Ambient Aurora Light，深浅双色自适应版）
 * - 浅色模式：以华为雪域灰 #F1F3F5 为底，叠以宇宙蓝/暖橘轻柔漫射微光，保证状态栏与文字高可读；
 * - 深色模式：以纯黑 #000000 为底，随猫咪情绪与音频能量呼吸漫射，为悬浮沉浸材质提供折射光源。
 */
@ComponentV2
export struct AmbientLightBackdrop {
  @Require @Param stageState: StageStatusState;

  private getTopOrbColor(mood: CatMood): ResourceColor {
    if (mood === 'hiss') {
      return '#66E84026';
    }
    if (mood === 'loop') {
      return '#5CE86A26';
    }
    if (mood === 'attack') {
      return '#55644CE6';
    }
    return $r('app.color.ambient_idle_top');
  }

  private getBottomOrbColor(mood: CatMood): ResourceColor {
    if (mood === 'hiss') {
      return '#55FF6B2C';
    }
    if (mood === 'loop') {
      return '#50E84026';
    }
    if (mood === 'attack') {
      return '#4822B8CF';
    }
    return $r('app.color.ambient_idle_bottom');
  }

  private getOrbScale(mood: CatMood): number {
    if (mood === 'hiss') {
      return 1.2;
    }
    if (mood === 'loop') {
      return 1.12;
    }
    if (mood === 'attack') {
      return 1.06;
    }
    return 0.96;
  }

  build() {
    Stack() {
      // 深浅自适应基础背景（浅色雪域灰 / 深色纯净暗夜，保障状态栏一体化与高可读性）
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [
            [$r('app.color.page_bg'), 0.0],
            [$r('app.color.page_bg_mid'), 0.52],
            [$r('app.color.page_bg'), 1.0]
          ]
        })

      // 居中偏上情绪柔和漫射光晕（左右对称分布，避免状态栏左右对比度割裂，符合标准 2.2.6）
      Column()
        .width(360)
        .height(360)
        .borderRadius(180)
        .radialGradient({
          center: ['50%', '50%'],
          radius: '50%',
          colors: [
            [this.getTopOrbColor(this.stageState.mood), 0.0],
            ['#00000000', 1.0]
          ]
        })
        .position({ x: '8%', y: -60 })
        .scale({ x: this.getOrbScale(this.stageState.mood), y: this.getOrbScale(this.stageState.mood) })
        .opacity(0.5 + this.stageState.intensity * 0.42)
        .animation({ duration: 360, curve: Curve.EaseInOut })

      // 底部互补暖光晕（为悬浮 HdsTabs 提供柔和色彩透射）
      Column()
        .width(320)
        .height(320)
        .borderRadius(160)
        .radialGradient({
          center: ['50%', '50%'],
          radius: '50%',
          colors: [
            [this.getBottomOrbColor(this.stageState.mood), 0.0],
            ['#00000000', 1.0]
          ]
        })
        .position({ x: '36%', y: '64%' })
        .scale({ x: this.getOrbScale(this.stageState.mood), y: this.getOrbScale(this.stageState.mood) })
        .opacity(0.45 + this.stageState.intensity * 0.38)
        .animation({ duration: 420, curve: Curve.EaseInOut })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
    .accessibilityLevel('no')
  }
}
