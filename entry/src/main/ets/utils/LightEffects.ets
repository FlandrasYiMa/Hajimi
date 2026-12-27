import { hdsEffect } from '@kit.UIDesignKit';

/**
 * 静态沉浸光感效果缓存池（实机精致微光校准版）
 * 严格控制点光源 intensity=1.4~1.8、height=200、bloom=0，并仅照亮 BORDER，
 * 呈现高级克制的琉璃折射边框光晕，绝不遮挡正文或过曝发白。
 */
export class LightEffectCache {
  private static featherBorderEffect: VisualEffect | undefined = undefined;
  private static borderOnlyEffect: VisualEffect | undefined = undefined;
  private static emptyEffect: VisualEffect | undefined = undefined;
  private static emitterCache: Map<string, VisualEffect> = new Map<string, VisualEffect>();

  static none(): VisualEffect {
    if (LightEffectCache.emptyEffect === undefined) {
      LightEffectCache.emptyEffect = new hdsEffect.HdsEffectBuilder().buildEffect();
    }
    return LightEffectCache.emptyEffect;
  }

  static featherBorder(enabled: boolean): VisualEffect {
    if (!enabled) {
      return LightEffectCache.none();
    }
    if (LightEffectCache.featherBorderEffect === undefined) {
      LightEffectCache.featherBorderEffect = new hdsEffect.HdsEffectBuilder()
        .pointLight({
          illuminatedType: hdsEffect.PointLightIlluminatedType.DEFAULT_FEATHERING_BORDER
        })
        .buildEffect();
    }
    return LightEffectCache.featherBorderEffect;
  }

  static borderOnly(enabled: boolean): VisualEffect {
    if (!enabled) {
      return LightEffectCache.none();
    }
    if (LightEffectCache.borderOnlyEffect === undefined) {
      LightEffectCache.borderOnlyEffect = new hdsEffect.HdsEffectBuilder()
        .pointLight({
          illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER
        })
        .buildEffect();
    }
    return LightEffectCache.borderOnlyEffect;
  }

  static activeEmitter(color: string, intensity: number, enabled: boolean): VisualEffect {
    if (!enabled) {
      return LightEffectCache.none();
    }
    const safeIntensity = Math.max(0.8, Math.min(1.8, intensity));
    const key = `${color}_${safeIntensity.toFixed(1)}`;
    let cached = LightEffectCache.emitterCache.get(key);
    if (cached === undefined) {
      cached = new hdsEffect.HdsEffectBuilder()
        .pointLight({
          illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER,
          options: {
            color: color,
            intensity: safeIntensity,
            height: 200,
            bloom: 0
          }
        })
        .buildEffect();
      LightEffectCache.emitterCache.set(key, cached);
    }
    return cached;
  }
}
