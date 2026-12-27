import { curves } from '@kit.ArkUI';
import { CatMood, StageStatusState } from '../model/SoundModels';
import { LightEffectCache } from '../utils/LightEffects';

function moodAccentColor(mood: CatMood): string {
  if (mood === 'hiss') {
    return '#FF3B5C';
  }
  if (mood === 'loop') {
    return '#FF8A2B';
  }
  if (mood === 'attack') {
    return '#7C5CFF';
  }
  return '#6366F1';
}

function moodHaloColor(mood: CatMood): string {
  if (mood === 'hiss') {
    return '#77FF3B5C';
  }
  if (mood === 'loop') {
    return '#66FF8A2B';
  }
  if (mood === 'attack') {
    return '#667C5CFF';
  }
  return '#386366F1';
}

/**
 * 精细化哈气动效 + 一镜到底原地压缩变形互动猫咪主舞台：
 * - 待机生命感：轻柔呼吸起伏 + 随机自然眨眼 + 偶尔抖耳；
 * - 起音 / 蓄力循环：随连击数逐级压低飞机耳、节拍点头、脉冲充能波纹与递增微颤；
 * - 哈气爆发：挤压→前冲拉伸弹簧物理、微震颤、双层声波冲击环、两侧气流弧线、
 *   口部喷气微雾、胡须炸开、竖瞳骤缩、双排尖牙与卷舌联动；
 * - 单一持久组件树：展开态 ↔ 82vp 压缩条一镜到底无缝变形，所有微动效双态完整同步。
 */
@ComponentV2
export struct HeroCatStage {
  @Require @Param stageState: StageStatusState;
  @Param lightEnabled: boolean = true;
  @Param compact: boolean = false;
  @Param expandedHeight: number = 368;
  @Param tapLabel: string = '哈气纯享爆发';
  @Param holdLoopLabel: string = '哦~内个内个';
  @Event onTapHiss: () => void = () => {};
  @Event onHoldStart: () => void = () => {};
  @Event onHoldEnd: (cancelled: boolean) => void = () => {};

  @Local isPressed: boolean = false;
  @Local cardWidth: number = 340;

  // --- 精细微动效状态 ---
  @Local breathUp: boolean = false;
  @Local isBlinking: boolean = false;
  @Local earTwitchSide: number = 0; // -1 左耳轻抖, 1 右耳轻抖, 0 静止

  // 挤压拉伸与震颤物理通道
  @Local squashX: number = 1.0;
  @Local squashY: number = 1.0;
  @Local headOffsetX: number = 0;
  @Local headOffsetY: number = 0;
  @Local headShakeAngle: number = 0;
  @Local jawBounce: number = 0;

  // 双层声波冲击环 & 哈气气流脉冲
  @Local ring1Scale: number = 0.72;
  @Local ring1Opacity: number = 0;
  @Local ring2Scale: number = 0.72;
  @Local ring2Opacity: number = 0;
  @Local puffProgress: number = 0; // 0 -> 1 气流与口部哈气雾气外喷进度
  @Local puffOpacity: number = 0;

  private holdTriggered: boolean = false;
  private holdTimer: number = -1;
  private breathInterval: number = -1;
  private idleActionTimer: number = -1;
  private activeTimers: Set<number> = new Set<number>();
  private lastBurstAt: number = 0;

  @Computed
  get adaptiveRatio(): number {
    return Math.max(0.68, Math.min(1.0, this.expandedHeight / 368));
  }

  @Computed
  get chargeLevel(): number {
    if (this.stageState.mood !== 'loop' && this.stageState.mood !== 'attack') {
      return 0;
    }
    return Math.min(1.0, this.stageState.nangCount / 10);
  }

  aboutToAppear(): void {
    this.startIdleLifeLoop();
  }

  aboutToDisappear(): void {
    this.clearHoldTimer();
    this.clearAllAnimTimers();
  }

  private scheduleAnimTimer(fn: () => void, delayMs: number): void {
    const id = setTimeout(() => {
      this.activeTimers.delete(id);
      fn();
    }, delayMs);
    this.activeTimers.add(id);
  }

  private clearAllAnimTimers(): void {
    if (this.breathInterval !== -1) {
      clearInterval(this.breathInterval);
      this.breathInterval = -1;
    }
    if (this.idleActionTimer !== -1) {
      clearTimeout(this.idleActionTimer);
      this.idleActionTimer = -1;
    }
    this.activeTimers.forEach((id: number) => {
      clearTimeout(id);
    });
    this.activeTimers.clear();
  }

  private clearHoldTimer(): void {
    if (this.holdTimer !== -1) {
      clearTimeout(this.holdTimer);
      this.holdTimer = -1;
    }
  }

  /**
   * 待机呼吸 + 随机自然眨眼 + 偶尔轻抖耳朵，赋予角色生命感
   */
  private startIdleLifeLoop(): void {
    if (this.breathInterval !== -1) {
      clearInterval(this.breathInterval);
    }
    this.breathInterval = setInterval(() => {
      if (this.stageState.mood === 'idle' && !this.isPressed) {
        this.breathUp = !this.breathUp;
      }
    }, 1700);

    const scheduleNextIdleQuirk = (): void => {
      const waitMs = 2600 + Math.floor(Math.random() * 2600);
      this.idleActionTimer = setTimeout(() => {
        if (this.stageState.mood === 'idle' && !this.isPressed) {
          // 72% 概率自然眨眼，28% 概率轻抖单耳
          if (Math.random() < 0.72) {
            this.isBlinking = true;
            this.scheduleAnimTimer(() => {
              this.isBlinking = false;
            }, 135);
          } else {
            this.earTwitchSide = Math.random() < 0.5 ? -1 : 1;
            this.scheduleAnimTimer(() => {
              this.earTwitchSide = 0;
            }, 170);
          }
        }
        scheduleNextIdleQuirk();
      }, waitMs);
    };
    scheduleNextIdleQuirk();
  }

  @Monitor('stageState.mood')
  onMoodChanged(): void {
    const mood = this.stageState.mood;
    if (mood === 'hiss') {
      this.isBlinking = false;
      this.triggerHissBurstAnimation();
    } else if (mood === 'attack') {
      this.isBlinking = false;
      this.triggerAttackPrepAnimation();
    } else if (mood === 'loop') {
      this.isBlinking = false;
      this.triggerLoopBeatPulse(1);
    } else {
      // 回到待机柔和归位
      this.squashX = 1.0;
      this.squashY = 1.0;
      this.headOffsetX = 0;
      this.headOffsetY = 0;
      this.headShakeAngle = 0;
      this.jawBounce = 0;
    }
  }

  @Monitor('stageState.nangCount')
  onNangCountChanged(): void {
    const count = this.stageState.nangCount;
    if (count > 0 && this.stageState.mood === 'loop') {
      this.triggerLoopBeatPulse(count);
    }
  }

  /**
   * 起音蓄力预压（轻微下蹲缩头准备发力）
   */
  private triggerAttackPrepAnimation(): void {
    this.squashX = 1.05;
    this.squashY = 0.94;
    this.headOffsetY = 3;
    this.headShakeAngle = -2.2;
    this.triggerSingleRing(1);
    this.scheduleAnimTimer(() => {
      if (this.stageState.mood === 'attack') {
        this.squashX = 1.02;
        this.squashY = 0.98;
        this.headOffsetY = 0;
        this.headShakeAngle = 1.6;
      }
    }, 110);
  }

  /**
   * 无限循环蓄力节拍脉冲：随连击递增震幅、嘴部微弹与波纹节奏
   */
  private triggerLoopBeatPulse(count: number): void {
    const amp: number = 1.8 + Math.min(2.8, count * 0.3);
    const dir: number = count % 2 === 0 ? 1 : -1;
    this.squashX = 1.05 + Math.min(0.04, count * 0.005);
    this.squashY = 0.95 - Math.min(0.03, count * 0.004);
    this.headOffsetX = dir * amp;
    this.headOffsetY = 2.5;
    this.headShakeAngle = dir * (1.5 + Math.min(2.5, count * 0.28));
    this.jawBounce = 5;

    if (count % 2 === 1) {
      this.triggerSingleRing(1);
    } else {
      this.triggerSingleRing(2);
    }

    this.scheduleAnimTimer(() => {
      if (this.stageState.mood === 'loop') {
        this.squashX = 0.99;
        this.squashY = 1.03;
        this.headOffsetX = -dir * (amp * 0.45);
        this.headOffsetY = -1.5;
        this.headShakeAngle = -dir * 1.1;
        this.jawBounce = 0;
      }
    }, 105);
  }

  /**
   * 哈气爆发全套编排：
   * 1) 60ms 预压蓄力 -> 前冲拉伸 + 高频怒震颤；
   * 2) 错峰双层声波冲击环外扩消散；
   * 3) 两侧气流加速线 + 口部白雾喷射！
   */
  private triggerHissBurstAnimation(): void {
    const now = Date.now();
    if (now - this.lastBurstAt < 80) {
      return;
    }
    this.lastBurstAt = now;

    // 1. 瞬间预压挤压（Anticipation）
    this.squashX = 1.11;
    this.squashY = 0.90;
    this.headOffsetY = 4;
    this.headOffsetX = 0;
    this.headShakeAngle = 0;
    this.jawBounce = 6;

    // 2. 触发双层声波冲击环 + 气流喷射
    this.triggerSingleRing(1);
    this.scheduleAnimTimer(() => {
      this.triggerSingleRing(2);
    }, 95);
    this.triggerAirPuff();

    // 3. 爆发前冲拉伸 + 高频左右怒震颤（Hiss Recoil Shake）
    this.scheduleAnimTimer(() => {
      this.squashX = 1.04;
      this.squashY = 1.10;
      this.headOffsetY = -5;
      this.headOffsetX = -5;
      this.headShakeAngle = -3.8;
    }, 55);

    this.scheduleAnimTimer(() => {
      this.headOffsetX = 5;
      this.headShakeAngle = 3.6;
      this.jawBounce = 3;
    }, 115);

    this.scheduleAnimTimer(() => {
      this.squashX = 1.02;
      this.squashY = 1.05;
      this.headOffsetX = -3.5;
      this.headShakeAngle = -2.4;
    }, 175);

    this.scheduleAnimTimer(() => {
      this.headOffsetX = 2.5;
      this.headShakeAngle = 1.8;
      this.jawBounce = 0;
    }, 235);

    this.scheduleAnimTimer(() => {
      this.squashX = 1.0;
      this.squashY = 1.0;
      this.headOffsetX = 0;
      this.headOffsetY = 0;
      this.headShakeAngle = 0;
    }, 310);
  }

  private triggerSingleRing(which: number): void {
    if (which === 1) {
      this.ring1Scale = 0.72;
      this.ring1Opacity = 0.85;
      this.scheduleAnimTimer(() => {
        this.ring1Scale = 1.44;
        this.ring1Opacity = 0;
      }, 32);
    } else {
      this.ring2Scale = 0.76;
      this.ring2Opacity = 0.72;
      this.scheduleAnimTimer(() => {
        this.ring2Scale = 1.54;
        this.ring2Opacity = 0;
      }, 32);
    }
  }

  private triggerAirPuff(): void {
    this.puffProgress = 0;
    this.puffOpacity = 0.92;
    this.scheduleAnimTimer(() => {
      this.puffProgress = 1;
      this.puffOpacity = 0;
    }, 32);
  }

  private getEarRotateLeft(mood: CatMood): number {
    if (mood === 'hiss') {
      return -96;
    }
    if (mood === 'loop') {
      return -56 - Math.round(this.chargeLevel * 24);
    }
    if (mood === 'attack') {
      return -34;
    }
    return this.earTwitchSide === -1 ? -14 : 0;
  }

  private getEarRotateRight(mood: CatMood): number {
    if (mood === 'hiss') {
      return 96;
    }
    if (mood === 'loop') {
      return 56 + Math.round(this.chargeLevel * 24);
    }
    if (mood === 'attack') {
      return 34;
    }
    return this.earTwitchSide === 1 ? 14 : 0;
  }

  private getEarScale(mood: CatMood): number {
    if (mood === 'hiss') {
      return 0.60;
    }
    if (mood === 'loop') {
      return 0.86 - this.chargeLevel * 0.14;
    }
    if (mood === 'attack') {
      return 0.94;
    }
    return 1.0;
  }

  private getEarOffsetX(mood: CatMood): number {
    if (mood === 'hiss') {
      return 28;
    }
    if (mood === 'loop') {
      return Math.round(40 - this.chargeLevel * 8);
    }
    if (mood === 'attack') {
      return 42;
    }
    return 40;
  }

  private getEarOffsetY(mood: CatMood): number {
    if (mood === 'hiss') {
      return -2;
    }
    if (mood === 'loop') {
      return Math.round(-22 + this.chargeLevel * 12);
    }
    if (mood === 'attack') {
      return -32;
    }
    return -44;
  }

  private getMouthHeight(mood: CatMood): number {
    if (mood === 'hiss') {
      return 36 + this.jawBounce;
    }
    if (mood === 'loop') {
      return 24 + this.jawBounce;
    }
    if (mood === 'attack') {
      return 16;
    }
    return 6;
  }

  private getMouthWidth(mood: CatMood): number {
    if (mood === 'hiss') {
      return 48;
    }
    if (mood === 'loop') {
      return 34 + Math.round(this.chargeLevel * 5);
    }
    if (mood === 'attack') {
      return 26;
    }
    return 18;
  }

  private getHeadScaleX(): number {
    const moodBase = this.stageState.mood === 'hiss'
      ? 1.06
      : (this.stageState.mood === 'loop' ? 1.02 + this.chargeLevel * 0.03 : (this.breathUp ? 1.018 : 1.0));
    return moodBase * this.squashX;
  }

  private getHeadScaleY(): number {
    const moodBase = this.stageState.mood === 'hiss'
      ? 1.06
      : (this.stageState.mood === 'loop' ? 1.02 + this.chargeLevel * 0.03 : (this.breathUp ? 1.022 : 1.0));
    return moodBase * this.squashY;
  }

  private getWhiskerAngleOffset(mood: CatMood): number {
    if (mood === 'hiss') {
      return 14;
    }
    if (mood === 'loop') {
      return 8 + Math.round(this.chargeLevel * 5);
    }
    if (mood === 'attack') {
      return 5;
    }
    return 0;
  }

  /**
   * 精细化猫咪面容与哈气粒子特效（单一持久 210x210 容器，一镜到底双态共享）
   */
  @Builder
  CatAvatarFull() {
    Stack({ alignContent: Alignment.Center }) {
      // 0A. 外层柔和情绪呼吸光晕
      Column()
        .width(210)
        .height(210)
        .borderRadius(105)
        .radialGradient({
          center: ['50%', '50%'],
          radius: '50%',
          colors: [
            [moodHaloColor(this.stageState.mood), 0.0],
            ['#00000000', 1.0]
          ]
        })
        .scale({
          x: 0.94 + this.stageState.intensity * 0.18 + this.chargeLevel * 0.08,
          y: 0.94 + this.stageState.intensity * 0.18 + this.chargeLevel * 0.08
        })
        .animation({ duration: 220, curve: Curve.EaseOut })

      // 0B. 双层外扩声波冲击环（哈气爆发 & 蓄力节拍脉冲）
      Column()
        .width(172)
        .height(172)
        .borderRadius(86)
        .border({
          width: this.ring1Opacity > 0.2 ? 2.5 : 1,
          color: moodAccentColor(this.stageState.mood === 'idle' ? 'hiss' : this.stageState.mood)
        })
        .scale({ x: this.ring1Scale, y: this.ring1Scale })
        .opacity(this.ring1Opacity)
        .animation({
          duration: this.ring1Opacity > 0.5 ? 0 : 440,
          curve: Curve.FastOutSlowIn
        })

      Column()
        .width(172)
        .height(172)
        .borderRadius(86)
        .border({
          width: 1.8,
          color: moodAccentColor(this.stageState.mood === 'idle' ? 'hiss' : this.stageState.mood)
        })
        .scale({ x: this.ring2Scale, y: this.ring2Scale })
        .opacity(this.ring2Opacity)
        .animation({
          duration: this.ring2Opacity > 0.5 ? 0 : 480,
          curve: Curve.FastOutSlowIn
        })

      // 0C. 哈气爆发两侧气流冲击线（6 道定向声压短弧，随爆发瞬间向外喷射）
      Stack({ alignContent: Alignment.Center }) {
        // 左侧 3 道气流短线
        Column().width(18).height(3).borderRadius(2).backgroundColor('#FF6B81')
          .translate({ x: -58 - this.puffProgress * 34, y: -18 - this.puffProgress * 12 })
          .rotate({ angle: 16 })
        Column().width(22).height(3.5).borderRadius(2).backgroundColor('#FF9F43')
          .translate({ x: -62 - this.puffProgress * 40, y: 4 })
        Column().width(16).height(3).borderRadius(2).backgroundColor('#FF6B81')
          .translate({ x: -56 - this.puffProgress * 32, y: 24 + this.puffProgress * 10 })
          .rotate({ angle: -18 })

        // 右侧 3 道气流短线
        Column().width(18).height(3).borderRadius(2).backgroundColor('#FF6B81')
          .translate({ x: 58 + this.puffProgress * 34, y: -18 - this.puffProgress * 12 })
          .rotate({ angle: -16 })
        Column().width(22).height(3.5).borderRadius(2).backgroundColor('#FF9F43')
          .translate({ x: 62 + this.puffProgress * 40, y: 4 })
        Column().width(16).height(3).borderRadius(2).backgroundColor('#FF6B81')
          .translate({ x: 56 + this.puffProgress * 32, y: 24 + this.puffProgress * 10 })
          .rotate({ angle: 18 })
      }
      .width(210)
      .height(210)
      .opacity(this.puffOpacity)
      .animation({
        duration: this.puffOpacity > 0.5 ? 0 : 340,
        curve: Curve.FastOutSlowIn
      })

      // 1. 舞台圆环背板
      Column()
        .width(176)
        .height(176)
        .borderRadius(88)
        .backgroundColor($r('app.color.surface_avatar_ring_bg'))
        .border({
          width: this.stageState.mood === 'idle' && !this.isPressed ? 1.5 : 2.5,
          color: this.stageState.mood === 'idle' && !this.isPressed
            ? $r('app.color.border_glass_highlight')
            : moodAccentColor(this.stageState.mood)
        })
        .shadow({
          radius: this.stageState.mood === 'idle' ? 14 : 26,
          color: moodHaloColor(this.stageState.mood),
          offsetX: 0,
          offsetY: 0
        })

      // 2. 纯正「圆头耄耋」橘白八字开脸猫头（干净圆润大馒头脸 + 真三角尖猫耳压平藏圆头 + 大圆猫眼 + 小巧精致猫鼻猫嘴）
      Stack({ alignContent: Alignment.Center }) {
        // 2.1 左尖三角猫耳（哈气时向下内收折进圆头后方，呈现出极致纯粹的“无耳圆头”轮廓！）
        Stack({ alignContent: Alignment.Center }) {
          Polygon({ width: 48, height: 50 })
            .points([[8, 3], [45, 22], [13, 47]])
            .fill('#E99C54')
            .stroke('#D48038')
            .strokeWidth(1.5)
            .strokeLineJoin(LineJoinStyle.Round)
          Polygon({ width: 48, height: 50 })
            .points([[14, 13], [36, 24], [18, 39]])
            .fill('#F9BDC6')
            .strokeLineJoin(LineJoinStyle.Round)
        }
        .offset({
          x: -this.getEarOffsetX(this.stageState.mood),
          y: this.getEarOffsetY(this.stageState.mood)
        })
        .scale({
          x: this.getEarScale(this.stageState.mood),
          y: this.getEarScale(this.stageState.mood)
        })
        .rotate({ angle: this.getEarRotateLeft(this.stageState.mood) })
        .animation({ curve: curves.springMotion(0.24, 0.56) })

        // 2.2 右尖三角猫耳
        Stack({ alignContent: Alignment.Center }) {
          Polygon({ width: 48, height: 50 })
            .points([[40, 3], [3, 22], [35, 47]])
            .fill('#E99C54')
            .stroke('#D48038')
            .strokeWidth(1.5)
            .strokeLineJoin(LineJoinStyle.Round)
          Polygon({ width: 48, height: 50 })
            .points([[34, 13], [12, 24], [30, 39]])
            .fill('#F9BDC6')
            .strokeLineJoin(LineJoinStyle.Round)
        }
        .offset({
          x: this.getEarOffsetX(this.stageState.mood),
          y: this.getEarOffsetY(this.stageState.mood)
        })
        .scale({
          x: this.getEarScale(this.stageState.mood),
          y: this.getEarScale(this.stageState.mood)
        })
        .rotate({ angle: this.getEarRotateRight(this.stageState.mood) })
        .animation({ curve: curves.springMotion(0.24, 0.56) })

        // 2.3 标志性「圆头」大馒头轮廓（干净奶白底 + 精准裁切橘白“八字开脸”花色，彻底去除老虎粗条纹！）
        Stack({ alignContent: Alignment.Center }) {
          // 柔和暖奶白圆脸底色
          Column()
            .width('100%')
            .height('100%')
            .linearGradient({
              angle: 180,
              colors: [['#FFFDF9', 0.0], ['#FAF2E8', 0.68], ['#EDE0D1', 1.0]]
            })

          // 左侧柔橘“八字”头顶毛片（自然斜掠过眉眼外侧）
          Column()
            .width(96)
            .height(92)
            .borderRadius(48)
            .linearGradient({
              angle: 145,
              colors: [['#F5B36E', 0.0], ['#E69244', 0.7], ['#D47B30', 1.0]]
            })
            .offset({ x: -42, y: -40 })

          // 右侧柔橘“八字”头顶毛片
          Column()
            .width(96)
            .height(92)
            .borderRadius(48)
            .linearGradient({
              angle: 215,
              colors: [['#F5B36E', 0.0], ['#E69244', 0.7], ['#D47B30', 1.0]]
            })
            .offset({ x: 42, y: -40 })

          // 头顶柔和连接毛帽（保留额心经典小倒三角白毛，地道橘白猫！）
          Column()
            .width(64)
            .height(34)
            .borderRadius(20)
            .linearGradient({
              angle: 180,
              colors: [['#F4AF68', 0.0], ['#E59448', 1.0]]
            })
            .offset({ y: -54 })

          // 极轻柔的 3 笔橘猫浅色额毛细纹（淡雅自然，绝不显凶悍虎纹）
          Row({ space: 6 }) {
            Column().width(3).height(10).borderRadius(2).backgroundColor('#BD6926').opacity(0.35)
            Column().width(3.5).height(13).borderRadius(2).backgroundColor('#BD6926').opacity(0.42)
            Column().width(3).height(10).borderRadius(2).backgroundColor('#BD6926').opacity(0.35)
          }
          .offset({ y: -49 })

          // 下腮自然柔白立体阴影
          Column()
            .width(142)
            .height(26)
            .radialGradient({
              center: ['50%', '100%'],
              radius: '65%',
              colors: [['#248C5E3C', 0.0], ['#008C5E3C', 1.0]]
            })
            .offset({ y: 54 })
        }
        .width(144)
        .height(126)
        .borderRadius({ topLeft: 64, topRight: 64, bottomLeft: 70, bottomRight: 70 })
        .clip(true)
        .border({ width: 1.2, color: '#33B5733C' })
        .shadow({ radius: 10, color: '#26000000', offsetX: 0, offsetY: 4 })

        // 2.4 细腻纤细的 6 根猫胡须（1.2vp 极细半透须丝，哈气时微微前翘炸开）
        Stack({ alignContent: Alignment.Center }) {
          Column().width(24).height(1.3).borderRadius(1).backgroundColor('#8A6A52').opacity(0.55)
            .offset({ x: -64, y: 8 })
            .rotate({ angle: 8 + this.getWhiskerAngleOffset(this.stageState.mood) })
          Column().width(26).height(1.3).borderRadius(1).backgroundColor('#8A6A52').opacity(0.62)
            .offset({ x: -66, y: 15 })
            .rotate({ angle: -1 + this.getWhiskerAngleOffset(this.stageState.mood) * 0.6 })
          Column().width(21).height(1.2).borderRadius(1).backgroundColor('#8A6A52').opacity(0.48)
            .offset({ x: -62, y: 22 })
            .rotate({ angle: -10 + this.getWhiskerAngleOffset(this.stageState.mood) * 0.4 })

          Column().width(24).height(1.3).borderRadius(1).backgroundColor('#8A6A52').opacity(0.55)
            .offset({ x: 64, y: 8 })
            .rotate({ angle: -8 - this.getWhiskerAngleOffset(this.stageState.mood) })
          Column().width(26).height(1.3).borderRadius(1).backgroundColor('#8A6A52').opacity(0.62)
            .offset({ x: 66, y: 15 })
            .rotate({ angle: 1 - this.getWhiskerAngleOffset(this.stageState.mood) * 0.6 })
          Column().width(21).height(1.2).borderRadius(1).backgroundColor('#8A6A52').opacity(0.48)
            .offset({ x: 62, y: 22 })
            .rotate({ angle: 10 - this.getWhiskerAngleOffset(this.stageState.mood) * 0.4 })
        }
        .animation({ curve: curves.springMotion(0.26, 0.65) })

        // 2.5 猫咪灵魂大圆眼（大占面比灵动水润猫眼：待机圆瞳无辜“盯——”，哈气瞬间竖瞳眯眼变凶！）
        Row({ space: 22 }) {
          // 左眼
          Stack({ alignContent: Alignment.Center }) {
            Stack({ alignContent: Alignment.Center }) {
              // 精致柔细猫眼廓
              Column()
                .width(34)
                .height(33)
                .borderRadius(17)
                .backgroundColor('#3D2314')
              // 清澈暖琥珀大圆虹膜
              Column()
                .width(31)
                .height(30)
                .borderRadius(16)
                .radialGradient({
                  center: ['50%', '46%'],
                  radius: '58%',
                  colors: [
                    ['#FFF1A8', 0.0],
                    ['#F0C84C', 0.62],
                    ['#C28B20', 1.0]
                  ]
                })
              // 猫眼瞳孔（待机超圆润大瞳孔 18x20 -> 循环收缩 11x22 -> 哈气锐利竖瞳 6x24）
              Column()
                .width(this.stageState.mood === 'hiss' ? 6 : (this.stageState.mood === 'loop' ? 11 : 18))
                .height(this.stageState.mood === 'hiss' ? 24 : (this.stageState.mood === 'loop' ? 22 : 20))
                .borderRadius(10)
                .backgroundColor('#141218')
                .animation({ duration: 110, curve: Curve.FastOutSlowIn })
              // 水润双高光点（赋予真猫玻璃珠眼神光）
              Column().width(7).height(7).borderRadius(3.5).backgroundColor('#FFFFFF').offset({ x: -5.5, y: -5.5 })
              Column().width(3).height(3).borderRadius(1.5).backgroundColor('#DDFFFFFF').offset({ x: 5, y: 5 })
            }
            .scale({ x: 1.0, y: this.isBlinking ? 0.08 : 1.0 })
            .animation({ duration: 90, curve: Curve.EaseInOut })

            // 仅在蓄力/哈气时落下的柔橘斜压上眼睑（待机完全隐去保持大圆眼，哈气瞬间秒变耄耋凶眼！）
            Column()
              .width(36)
              .height(12)
              .backgroundColor('#E8994E')
              .border({ width: { bottom: 2.2 }, color: '#4A2612' })
              .borderRadius({ topLeft: 10, topRight: 10, bottomLeft: 2, bottomRight: 2 })
              .offset({ y: this.stageState.mood === 'hiss' ? -11 : -13 })
              .rotate({ angle: this.stageState.mood === 'hiss' ? 20 : 14 })
              .opacity(this.stageState.mood === 'idle' ? 0 : 1)
              .animation({ curve: curves.springMotion(0.26, 0.70) })
          }
          .width(34)
          .height(34)

          // 右眼
          Stack({ alignContent: Alignment.Center }) {
            Stack({ alignContent: Alignment.Center }) {
              Column()
                .width(34)
                .height(33)
                .borderRadius(17)
                .backgroundColor('#3D2314')
              Column()
                .width(31)
                .height(30)
                .borderRadius(16)
                .radialGradient({
                  center: ['50%', '46%'],
                  radius: '58%',
                  colors: [
                    ['#FFF1A8', 0.0],
                    ['#F0C84C', 0.62],
                    ['#C28B20', 1.0]
                  ]
                })
              Column()
                .width(this.stageState.mood === 'hiss' ? 6 : (this.stageState.mood === 'loop' ? 11 : 18))
                .height(this.stageState.mood === 'hiss' ? 24 : (this.stageState.mood === 'loop' ? 22 : 20))
                .borderRadius(10)
                .backgroundColor('#141218')
                .animation({ duration: 110, curve: Curve.FastOutSlowIn })
              Column().width(7).height(7).borderRadius(3.5).backgroundColor('#FFFFFF').offset({ x: -5.5, y: -5.5 })
              Column().width(3).height(3).borderRadius(1.5).backgroundColor('#DDFFFFFF').offset({ x: 5, y: 5 })
            }
            .scale({ x: 1.0, y: this.isBlinking ? 0.08 : 1.0 })
            .animation({ duration: 90, curve: Curve.EaseInOut })

            Column()
              .width(36)
              .height(12)
              .backgroundColor('#E8994E')
              .border({ width: { bottom: 2.2 }, color: '#4A2612' })
              .borderRadius({ topLeft: 10, topRight: 10, bottomLeft: 2, bottomRight: 2 })
              .offset({ y: this.stageState.mood === 'hiss' ? -11 : -13 })
              .rotate({ angle: this.stageState.mood === 'hiss' ? -20 : -14 })
              .opacity(this.stageState.mood === 'idle' ? 0 : 1)
              .animation({ curve: curves.springMotion(0.26, 0.70) })
          }
          .width(34)
          .height(34)
        }
        .offset({ y: -8 })

        // 柔和粉颊微晕（紧贴大圆眼下方，显萌态）
        Row({ space: 74 }) {
          Column().width(18).height(9).borderRadius(5).backgroundColor('#FDA4AF')
            .opacity(this.stageState.mood === 'idle' ? 0.36 : 0.62)
          Column().width(18).height(9).borderRadius(5).backgroundColor('#FDA4AF')
            .opacity(this.stageState.mood === 'idle' ? 0.36 : 0.62)
        }
        .offset({ y: 12 })
        .animation({ duration: 160, curve: Curve.EaseOut })

        // 2.6 小巧粉嫩倒三角猫鼻头（精致紧凑居于两眼下缘之间，真猫比例！）
        Polygon({ width: 12, height: 8 })
          .points([[1, 1], [11, 1], [6, 7]])
          .fill('#F4889E')
          .stroke('#D96B82')
          .strokeWidth(1)
          .strokeLineJoin(LineJoinStyle.Round)
          .offset({ y: this.stageState.mood === 'hiss' ? 7 : 10 })
          .animation({ duration: 100, curve: Curve.EaseOut })

        // 2.7 精致小巧「:3」猫嘴（待机）vs 哈气大张粉口 + 真实尖三角猫牙！
        // 待机精致小 ω 猫嘴
        Row({ space: 0 }) {
          Column()
            .width(10)
            .height(6)
            .border({ width: { bottom: 1.8, right: 1.1 }, color: '#6E422C' })
            .borderRadius({ bottomRight: 6, bottomLeft: 5 })
          Column()
            .width(10)
            .height(6)
            .border({ width: { bottom: 1.8, left: 1.1 }, color: '#6E422C' })
            .borderRadius({ bottomLeft: 6, bottomRight: 5 })
        }
        .offset({ y: 18 })
        .opacity(this.stageState.mood === 'idle' ? 0.92 : 0)
        .animation({ duration: 80, curve: Curve.EaseOut })

        // 哈气 / 蓄力张嘴层（使用真三角 Polygon 尖牙！）
        Stack({ alignContent: Alignment.Top }) {
          Stack({ alignContent: Alignment.Bottom }) {
            Column()
              .width(this.getMouthWidth(this.stageState.mood))
              .height(this.getMouthHeight(this.stageState.mood))
              .linearGradient({
                angle: 180,
                colors: [['#7A1826', 0.0], ['#A8283C', 1.0]]
              })
              .border({ width: 1, color: '#5E121D' })
              .borderRadius(18)
              .animation({ curve: curves.springMotion(0.22, 0.64) })

            // 粉嫩卷曲小猫舌
            Column()
              .width(this.stageState.mood === 'hiss' ? 28 : 18)
              .height(this.stageState.mood === 'hiss' ? 14 : 8)
              .linearGradient({
                angle: 180,
                colors: [['#FF859B', 0.0], ['#EC5370', 1.0]]
              })
              .borderRadius({ topLeft: 10, topRight: 10, bottomLeft: 12, bottomRight: 12 })
              .margin({ bottom: 2 })
              .opacity(this.stageState.mood === 'hiss' || this.stageState.mood === 'loop' ? 0.96 : 0)
              .animation({ duration: 110, curve: Curve.EaseOut })

            // 下排迷你三角小猫牙
            Row({ space: 12 }) {
              Polygon({ width: 6, height: 6 })
                .points([[3, 0], [6, 6], [0, 6]])
                .fill('#FFF8F8')
              Polygon({ width: 6, height: 6 })
                .points([[3, 0], [6, 6], [0, 6]])
                .fill('#FFF8F8')
            }
            .margin({ bottom: 1 })
            .opacity(this.stageState.mood === 'hiss' ? 0.95 : 0)
            .animation({ duration: 90, curve: Curve.EaseOut })
          }

          // 上排标志性针尖三角白猫牙
          Row({ space: this.stageState.mood === 'hiss' ? 20 : 12 }) {
            Polygon({ width: 8, height: 11 })
              .points([[0, 0], [8, 0], [4, 11]])
              .fill('#FFFFFF')
            Polygon({ width: 8, height: 11 })
              .points([[0, 0], [8, 0], [4, 11]])
              .fill('#FFFFFF')
          }
          .offset({ y: 1 })
          .opacity(this.stageState.mood === 'hiss' || this.stageState.mood === 'loop' ? 1 : 0)
          .scale({
            x: 1.0,
            y: this.stageState.mood === 'hiss' || this.stageState.mood === 'loop' ? 1.0 : 0.2
          })
          .animation({ curve: curves.springMotion(0.24, 0.62) })
        }
        .offset({ y: 22 })
        .opacity(this.stageState.mood === 'idle' ? 0 : 1)
        .animation({ duration: 85, curve: Curve.EaseOut })

        // 口部瞬间喷出的哈气气流雾粒（暖珊微透色，浅色/深色模式下皆清晰可见）
        Row({ space: 10 }) {
          Column().width(9).height(9).borderRadius(5).backgroundColor('#BBFF8E72')
            .translate({ x: -this.puffProgress * 16, y: this.puffProgress * 18 })
          Column().width(13).height(11).borderRadius(6).backgroundColor('#CCFF6B5C')
            .translate({ x: 0, y: this.puffProgress * 26 })
          Column().width(9).height(9).borderRadius(5).backgroundColor('#BBFF8E72')
            .translate({ x: this.puffProgress * 16, y: this.puffProgress * 18 })
        }
        .offset({ y: 44 })
        .scale({ x: 0.55 + this.puffProgress * 0.75, y: 0.55 + this.puffProgress * 0.75 })
        .opacity(this.puffOpacity * 0.75)
        .animation({
          duration: this.puffOpacity > 0.5 ? 0 : 320,
          curve: Curve.EaseOut
        })
      }
      .width(210)
      .height(210)
      .scale({ x: this.getHeadScaleX(), y: this.getHeadScaleY() })
      .translate({
        x: this.headOffsetX,
        y: this.headOffsetY + (this.stageState.mood === 'idle' && this.breathUp ? -2.5 : 0)
      })
      .rotate({ angle: this.headShakeAngle })
      .animation({
        duration: this.stageState.mood === 'idle' ? 1500 : 75,
        curve: this.stageState.mood === 'idle' ? Curve.EaseInOut : Curve.FastOutSlowIn
      })
    }
    .width(210)
    .height(210)
  }

  build() {
    // 外层薄包装只负责按压反馈（90ms 干脆微缩），与内层一镜到底弹簧变形互不干扰
    Column() {
      // 单一持久变形舞台卡片：368vp ↔ 82vp、圆角 32vp ↔ 20vp 连续插值
      Stack({ alignContent: Alignment.Top }) {
        // 层 1：顶部状态药丸（展开态位于 y=14，压缩态轻轻上浮淡出，不销毁节点）
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            Column()
              .width(7)
              .height(7)
              .borderRadius(4)
              .backgroundColor(moodAccentColor(this.stageState.mood))
            Text(this.stageState.activeTitle)
              .fontSize($r('app.float.font_caption'))
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
              .enableAutoSpacing(true)
          }
          .padding({ left: 12, right: 12, top: 5, bottom: 5 })
          .backgroundColor($r('app.color.surface_card_elevated'))
          .borderRadius($r('app.float.radius_md'))
          .border({ width: 0.8, color: $r('app.color.border_subtle') })

          if (this.stageState.nangCount > 0) {
            Text(`连击 ×${this.stageState.nangCount}`)
              .fontSize($r('app.float.font_caption'))
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .fontFeature('"tnum" on')
              .enableAutoSpacing(true)
              .backgroundColor(moodAccentColor(this.stageState.mood))
              .padding({ left: 11, right: 11, top: 5, bottom: 5 })
              .borderRadius($r('app.float.radius_md'))
              .scale({
                x: this.jawBounce > 0 ? 1.12 : 1.0,
                y: this.jawBounce > 0 ? 1.12 : 1.0
              })
              .animation({ curve: curves.springMotion(0.24, 0.65) })
          }
        }
        .justifyContent(FlexAlign.Center)
        .translate({ y: this.compact ? -14 : 14 })
        .scale({ x: this.compact ? 0.85 : 1.0, y: this.compact ? 0.85 : 1.0 })
        .opacity(this.compact ? 0 : 1)
        .animation({ curve: curves.springMotion(0.42, 0.88) })
        .hitTestBehavior(HitTestMode.None)

        // 层 2：唯一持久的互动橘猫（支持多窗口/分屏自适应比例 + 一镜到底缩小到 58vp 左侧头像）
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.Center }) {
            this.CatAvatarFull()
          }
          .width(210)
          .height(210)
          .scale({
            x: this.compact ? 0.33 : this.adaptiveRatio,
            y: this.compact ? 0.33 : this.adaptiveRatio,
            centerX: '50%',
            centerY: '50%'
          })
          .animation({ curve: curves.springMotion(0.42, 0.88) })
        }
        .width(210)
        .height(210)
        .translate({
          x: this.compact ? (41 - this.cardWidth / 2) : 0,
          y: this.compact ? -64 : Math.round(41 * this.adaptiveRatio - (1 - this.adaptiveRatio) * 38)
        })
        .animation({ curve: curves.springMotion(0.42, 0.88) })
        .hitTestBehavior(HitTestMode.None)

        // 层 3A：展开态居中文字块（随舞台压缩沿同一路径上移缩小淡出，展开态完整无省略）
        Column({ space: 5 }) {
          Text(this.stageState.bubbleText)
            .fontSize(this.stageState.mood === 'hiss' ? 21 : 18)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .enableAutoSpacing(true)
            .textAlign(TextAlign.Center)
            .lineHeight(25)
            .width('100%')

          Text(
            this.isPressed
              ? (this.holdTriggered ? '松手即可触发收尾音效' : '继续按住开启无限蓄力循环')
              : (this.stageState.lastComboSummary.length > 0
                ? this.stageState.lastComboSummary
                : `轻点「${this.tapLabel}」 · 长按「${this.holdLoopLabel}」`)
          )
            .fontSize($r('app.float.font_caption'))
            .fontColor($r('app.color.text_secondary'))
            .enableAutoSpacing(true)
            .textAlign(TextAlign.Center)
            .lineHeight(17)
            .width('100%')
        }
        .width('100%')
        .padding({ left: 18, right: 18 })
        .translate({
          x: this.compact ? 34 : 0,
          y: this.compact ? 14 : Math.round(this.expandedHeight - 120)
        })
        .scale({
          x: this.compact ? 0.78 : 1.0,
          y: this.compact ? 0.78 : 1.0
        })
        .opacity(this.compact ? 0 : 1)
        .animation({ curve: curves.springMotion(0.42, 0.88) })
        .hitTestBehavior(HitTestMode.None)

        // 层 3B：压缩态左侧对齐文字块（与层 3A 共享空间轨迹无缝交叉过渡至猫咪右侧 x=82）
        Column({ space: 3 }) {
          Row({ space: 6 }) {
            Column()
              .width(6)
              .height(6)
              .borderRadius(3)
              .backgroundColor(moodAccentColor(this.stageState.mood))
            Text(this.stageState.bubbleText)
              .fontSize($r('app.float.font_body'))
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .enableAutoSpacing(true)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.stageState.nangCount > 0) {
              Text(`×${this.stageState.nangCount}`)
                .fontSize($r('app.float.font_micro'))
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
                .fontFeature('"tnum" on')
                .backgroundColor(moodAccentColor(this.stageState.mood))
                .padding({ left: 7, right: 7, top: 1, bottom: 1 })
                .borderRadius($r('app.float.radius_sm'))
            }
          }
          .width('100%')

          Text(
            this.isPressed
              ? (this.holdTriggered ? '松手触发收尾音效' : '继续按住开启长按循环')
              : '点按 / 长按猫咪可实时试听当前搭配'
          )
            .fontSize($r('app.float.font_micro'))
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .width('100%')
        .padding({ left: 82, right: 14 })
        .alignItems(HorizontalAlign.Start)
        .translate({
          x: this.compact ? 0 : -34,
          y: this.compact ? 11 : Math.round(this.expandedHeight - 122)
        })
        .scale({
          x: this.compact ? 1.0 : 1.12,
          y: this.compact ? 1.0 : 1.12
        })
        .opacity(this.compact ? 1 : 0)
        .animation({ curve: curves.springMotion(0.42, 0.88) })
        .hitTestBehavior(HitTestMode.None)

        // 层 4：唯一持久的 10 段流体动态声波条（单柱平滑插值，深浅双态清晰）
        Row({ space: this.compact ? 3 : 5 }) {
          ForEach(this.stageState.bars, (heightVal: number, index: number) => {
            Column()
              .layoutWeight(1)
              .height(
                this.compact
                  ? Math.max(3, Math.round(heightVal * 0.14))
                  : Math.max(6, Math.round(heightVal * 0.30))
              )
              .linearGradient({
                angle: 180,
                colors: [
                  [moodAccentColor(this.stageState.mood), 0.0],
                  ['#88FF8E47', 1.0]
                ]
              })
              .borderRadius(4)
              .opacity(this.stageState.mood === 'idle' ? 0.38 : 0.95)
              .animation({ duration: 110, curve: Curve.EaseOut })
          }, (_item: number, index: number) => `morph_bar_${index}`)
        }
        .width(this.compact ? Math.max(120, this.cardWidth - 96) : 130)
        .height(this.compact ? 14 : 30)
        .alignItems(this.compact ? VerticalAlign.Bottom : VerticalAlign.Center)
        .translate({
          x: this.compact ? 34 : 0,
          y: this.compact ? 55 : Math.round(this.expandedHeight - 44)
        })
        .animation({ curve: curves.springMotion(0.42, 0.88) })
        .hitTestBehavior(HitTestMode.None)
        .accessibilityLevel('no')
      }
      .width('100%')
      .height(this.compact ? 82 : this.expandedHeight)
      .clip(true)
      .backgroundColor(
        this.isPressed
          ? $r('app.color.surface_hero_card_pressed')
          : $r('app.color.surface_hero_card')
      )
      .borderRadius(this.compact ? $r('app.float.radius_lg') : $r('app.float.radius_xl'))
      .border({
        width: this.isPressed || this.stageState.mood !== 'idle' ? 1.2 : 0.8,
        color: this.isPressed || this.stageState.mood !== 'idle'
          ? moodAccentColor(this.stageState.mood === 'idle' ? 'hiss' : this.stageState.mood)
          : $r('app.color.border_subtle')
      })
      .shadow({
        radius: this.isPressed ? 22 : 14,
        color: this.isPressed
          ? moodHaloColor(this.stageState.mood === 'idle' ? 'hiss' : this.stageState.mood)
          : $r('app.color.shadow_ambient'),
        offsetX: 0,
        offsetY: this.isPressed ? 2 : 5
      })
      .visualEffect(
        this.isPressed
          ? LightEffectCache.activeEmitter(
            moodAccentColor(this.stageState.mood === 'idle' ? 'hiss' : this.stageState.mood),
            1.6,
            this.lightEnabled
          )
          : LightEffectCache.featherBorder(this.lightEnabled)
      )
      .animation({ curve: curves.springMotion(0.42, 0.88) })
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        const w = Number(newArea.width);
        if (w > 120 && Math.abs(w - this.cardWidth) > 0.5) {
          this.cardWidth = w;
        }
      })
    }
    .width('100%')
    .scale({ x: this.isPressed ? 0.975 : 1.0, y: this.isPressed ? 0.975 : 1.0 })
    .animation({ duration: 90, curve: Curve.EaseOut })
    .accessibilityRole(AccessibilityRoleType.BUTTON)
    .accessibilityText('互动哈气大猫咪舞台')
    .accessibilityDescription('轻点播放自定义轻点音效，长按触发自定义循环并在松手时触发收尾')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.holdTriggered = false;
        this.isPressed = true;
        this.isBlinking = false;
        this.clearHoldTimer();
        this.holdTimer = setTimeout(() => {
          if (this.isPressed) {
            this.holdTriggered = true;
            this.onHoldStart();
          }
        }, 170);
      } else if (event.type === TouchType.Up) {
        this.clearHoldTimer();
        this.isPressed = false;
        if (this.holdTriggered) {
          this.holdTriggered = false;
          this.onHoldEnd(false);
        } else {
          this.onTapHiss();
          this.triggerHissBurstAnimation();
        }
      } else if (event.type === TouchType.Cancel) {
        this.clearHoldTimer();
        this.isPressed = false;
        if (this.holdTriggered) {
          this.holdTriggered = false;
          this.onHoldEnd(true);
        }
      }
    })
  }
}

/**
 * 极简迷你状态栏（用于「音库与分段」顶部）
 */
@ComponentV2
export struct MiniCatStatusBar {
  @Require @Param stageState: StageStatusState;
  @Param lightEnabled: boolean = true;

  build() {
    Row({ space: 10 }) {
      Column()
        .width(10)
        .height(10)
        .borderRadius(5)
        .backgroundColor(moodAccentColor(this.stageState.mood))
        .scale({
          x: this.stageState.mood === 'idle' ? 1.0 : 1.25,
          y: this.stageState.mood === 'idle' ? 1.0 : 1.25
        })
        .animation({ curve: curves.springMotion(0.3, 0.7) })

      Column({ space: 2 }) {
        Text(this.stageState.bubbleText)
          .fontSize($r('app.float.font_body'))
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .enableAutoSpacing(true)
        Text(this.stageState.activeTitle)
          .fontSize($r('app.float.font_micro'))
          .fontColor($r('app.color.text_secondary'))
          .enableAutoSpacing(true)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.stageState.nangCount > 0) {
        Text(`×${this.stageState.nangCount}`)
          .fontSize($r('app.float.font_micro'))
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .fontFeature('"tnum" on')
          .backgroundColor(moodAccentColor(this.stageState.mood))
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .borderRadius($r('app.float.radius_sm'))
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .backgroundColor($r('app.color.surface_card'))
    .borderRadius($r('app.float.radius_md'))
    .border({
      width: 0.8,
      color: this.stageState.mood === 'idle' ? $r('app.color.border_subtle') : moodAccentColor(this.stageState.mood)
    })
    .visualEffect(LightEffectCache.featherBorder(this.lightEnabled))
  }
}
