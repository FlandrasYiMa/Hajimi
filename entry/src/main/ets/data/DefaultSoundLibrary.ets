import {
  CategoryTab,
  ComboPreset,
  ComboStep,
  HoldLoopOption,
  SoundAssetItem,
  StageGesturePreset
} from '../model/SoundModels';

export const CATEGORY_TABS: CategoryTab[] = [
  { id: 'all', label: '全部' },
  { id: 'laowu', label: '老吴洗脑' },
  { id: 'hiss', label: '哈气纯享' },
  { id: 'growl', label: '挑衅低吼' },
  { id: 'kitten', label: '猪叫整活' },
  { id: 'custom', label: '自建音源' }
];

export const HOLD_LOOP_OPTIONS: HoldLoopOption[] = [
  { soundId: 'neige_loop', label: '哦~内个内个', onomatopoeia: '内个内个内个…' },
  { soundId: 'nigao_loop', label: '奥~你高你高', onomatopoeia: '你高你高你高…' },
  { soundId: 'le_a_ei_loop', label: '了了了了了嘞', onomatopoeia: '了了了了了嘞…' },
  { soundId: 'a_ei_loop', label: '啊～诶～啊～诶～', onomatopoeia: '啊～诶～啊～诶～' },
  { soundId: 'guolai_loop', label: '你过来过来', onomatopoeia: '你过来过来过来…' }
];

export function createDefaultStagePresets(): StageGesturePreset[] {
  return [
    {
      id: 'stage_laowu_classic',
      name: '老吴经典',
      tapSoundId: 'hiss_pure_burst',
      holdAttackSoundId: 'wao_laowu_attack',
      holdLoopSoundId: 'neige_loop',
      holdReleaseSoundId: 'hiss_pure_burst'
    },
    {
      id: 'stage_buffalo_rage',
      name: '水牛骂街',
      tapSoundId: 'buffalo_laowu',
      holdAttackSoundId: 'buffalo_laowu',
      holdLoopSoundId: 'nigao_loop',
      holdReleaseSoundId: 'hiss_double'
    },
    {
      id: 'stage_le_ghost',
      name: '了了嘞鬼畜',
      tapSoundId: 'hiss_double',
      holdAttackSoundId: '',
      holdLoopSoundId: 'le_a_ei_loop',
      holdReleaseSoundId: 'hiss_pure_burst'
    },
    {
      id: 'stage_pig_fun',
      name: '猪叫整活',
      tapSoundId: 'chew_crunch',
      holdAttackSoundId: 'pig_chew',
      holdLoopSoundId: 'guolai_loop',
      holdReleaseSoundId: 'chew_crunch'
    }
  ];
}

export function createDefaultSoundAssets(): SoundAssetItem[] {
  return [
    new SoundAssetItem(
      'wao_laowu_attack',
      '哇袄!!嗷~老吴~',
      '招牌起音 · 傲慢挑衅名场面',
      '起音',
      '老吴三段式主音源',
      'attack',
      'laowu',
      '#7C5CFF',
      'attack',
      '哇袄！！嗷~老吴~',
      'oneshot',
      'laowu/wao_laowu_attack.wav',
      2897,
      0,
      2897,
      30,
      [37, 65, 72, 65, 68, 98, 98, 77, 47, 34, 50, 49, 48, 43, 51, 48, 34, 33, 35, 31]
    ),
    new SoundAssetItem(
      'neige_loop',
      '哦~内个内个内个',
      '按住无缝无限循环 · 魔性洗脑',
      '可长按',
      '老吴三段式主音源',
      'loop',
      'laowu',
      '#FF8A2B',
      'loop',
      '哦~内个内个内个…',
      'hold_loop',
      'laowu/neige_loop.wav',
      4150,
      680,
      3650,
      40,
      [73, 87, 98, 90, 92, 81, 77, 65, 84, 65, 81, 69, 73, 71, 58, 70, 55, 70, 53, 51]
    ),
    new SoundAssetItem(
      'hiss_pure_burst',
      '哈气纯享爆发',
      '巅峰炸毛 · 瞬间高频喷气',
      '爆发',
      '老吴三段式主音源',
      'release',
      'hiss',
      '#FF3B5C',
      'hiss',
      '哈————！！',
      'oneshot',
      'hiss/hiss_pure_burst.wav',
      1294,
      0,
      1294,
      25,
      [19, 26, 29, 25, 31, 30, 27, 32, 32, 55, 98, 82, 48, 50, 41, 42, 36, 30, 24, 19]
    ),
    new SoundAssetItem(
      'buffalo_laowu',
      '超低音水牛老吴',
      '100% 浑厚低沉 · 压迫感拉满',
      '超低音',
      '超低音水牛老吴',
      'oneshot',
      'laowu',
      '#6366F1',
      'attack',
      '老——吴——',
      'oneshot',
      'laowu/buffalo_laowu.wav',
      1598,
      100,
      1450,
      20,
      [20, 29, 44, 68, 79, 88, 95, 97, 98, 92, 94, 91, 70, 56, 41, 32, 30, 28, 26, 21]
    ),
    new SoundAssetItem(
      'nigao_loop',
      '奥~你高你高你高',
      '按住无限连击 · 高能骂街',
      '可长按',
      '魔性洗脑连击包',
      'loop',
      'laowu',
      '#FB923C',
      'loop',
      '奥~你高你高你高…',
      'hold_loop',
      'laowu/nigao_loop.wav',
      4545,
      720,
      3900,
      40,
      [62, 90, 95, 98, 96, 85, 92, 95, 64, 79, 75, 68, 73, 75, 68, 68, 58, 69, 66, 58]
    ),
    new SoundAssetItem(
      'hiss_double',
      '应激哈气二连喷',
      '哈气纯享版 · 连续两发警告',
      '二连喷',
      '哈气纯享暴躁包',
      'oneshot',
      'hiss',
      '#F43F5E',
      'hiss',
      '嘶！哈——！',
      'oneshot',
      'hiss/hiss_double.wav',
      2349,
      80,
      2200,
      20,
      [21, 57, 68, 72, 82, 88, 53, 20, 16, 14, 14, 17, 31, 56, 76, 98, 95, 76, 48, 24]
    ),
    new SoundAssetItem(
      'hiss_warning',
      '持续预警哈气',
      '按住持续低沉嘶吼 · 蓄势待发',
      '可长按',
      '哈气纯享暴躁包',
      'loop',
      'hiss',
      '#EF4444',
      'hiss',
      '嘶————哈…',
      'hold_loop',
      'hiss/hiss_warning.wav',
      2803,
      260,
      2500,
      35,
      [52, 61, 59, 67, 58, 61, 76, 89, 98, 74, 68, 84, 92, 80, 92, 83, 70, 67, 77, 71]
    ),
    new SoundAssetItem(
      'guolai_loop',
      '你过来过来过来',
      '按住节奏挑衅 · 勾手招惹',
      '可长按',
      '挑衅低吼警告包',
      'loop',
      'growl',
      '#22D3EE',
      'loop',
      '你过来过来过来～',
      'hold_loop',
      'growl/guolai_loop.wav',
      3999,
      360,
      3640,
      40,
      [80, 69, 69, 83, 88, 62, 97, 94, 78, 84, 78, 77, 79, 98, 72, 96, 87, 79, 93, 72]
    ),
    new SoundAssetItem(
      'le_a_ei_loop',
      '了了了了了嘞',
      '按住洗脑鬼畜 · 高频连珠炮',
      '可长按',
      '魔性洗脑连击包',
      'loop',
      'laowu',
      '#A855F7',
      'loop',
      '了了了了了嘞！',
      'hold_loop',
      'laowu/le_a_ei_loop.wav',
      4197,
      300,
      3800,
      35,
      [56, 67, 81, 76, 71, 72, 75, 60, 57, 67, 50, 62, 98, 77, 47, 53, 39, 31, 29, 32]
    ),
    new SoundAssetItem(
      'a_ei_loop',
      '啊～诶～啊～诶～',
      '按住魔性交替 · 阴阳怪气',
      '可长按',
      '魔性洗脑连击包',
      'loop',
      'laowu',
      '#C084FC',
      'loop',
      '啊～诶～啊～诶～',
      'hold_loop',
      'laowu/a_ei_loop.wav',
      3203,
      220,
      2950,
      35,
      [66, 98, 89, 87, 87, 77, 74, 74, 65, 55, 49, 48, 40, 32, 37, 35, 34, 33, 31, 27]
    ),
    new SoundAssetItem(
      'pig_chew',
      '啊你个 + 猪叫',
      '抽象名场面 · 突然猪叫',
      '整活',
      '猪叫嚼嚼整活包',
      'oneshot',
      'kitten',
      '#F59E0B',
      'attack',
      '啊你个你个（猪叫）',
      'oneshot',
      'kitten/pig_chew.wav',
      3100,
      120,
      2900,
      20,
      [73, 98, 53, 23, 30, 34, 25, 59, 36, 41, 60, 28, 38, 51, 37, 37, 63, 41, 36, 39]
    ),
    new SoundAssetItem(
      'chew_crunch',
      '突袭猪叫 / 嚼嚼嚼',
      '短促整活收尾 · 干饭嚼嚼',
      '嚼嚼嚼',
      '猪叫嚼嚼整活包',
      'oneshot',
      'kitten',
      '#EAB308',
      'attack',
      '（嚼嚼嚼）哼！',
      'oneshot',
      'kitten/chew_crunch.wav',
      1049,
      40,
      980,
      15,
      [14, 37, 54, 79, 98, 87, 47, 33, 27, 28, 26, 33, 33, 26, 21, 23, 41, 39, 22, 21]
    )
  ];
}

export function createDefaultComboPresets(): ComboPreset[] {
  return [
    {
      id: 'preset_laowu_classic',
      name: '老吴内个绝杀三连',
      description: '哇袄嗷老吴起手 → 哦~内个内个连击 → 哈气纯享爆发收尾',
      steps: [
        new ComboStep('s1', 'wao_laowu_attack', '哇袄!!嗷~老吴~', '#7C5CFF', 'attack', '哇袄！！嗷~老吴~', false, 1, 80, 1.0),
        new ComboStep('s2', 'neige_loop', '哦~内个内个内个', '#FF8A2B', 'loop', '哦~内个内个内个…', false, 2, 40, 1.1),
        new ComboStep('s3', 'hiss_pure_burst', '哈气纯享爆发', '#FF3B5C', 'hiss', '哈————！！', false, 1, 160, 1.0)
      ]
    },
    {
      id: 'preset_buffalo_nigao',
      name: '水牛老吴接你高骂街',
      description: '超低音水牛老吴压场 → 停顿 0.3s → 奥~你高你高 → 哈气二连喷',
      steps: [
        new ComboStep('b1', 'buffalo_laowu', '超低音水牛老吴', '#6366F1', 'attack', '老——吴——', false, 1, 100, 0.95),
        new ComboStep('b2', 'pause', '短暂蓄力停顿', '#64748B', 'idle', '……', true, 1, 300, 1.0),
        new ComboStep('b3', 'nigao_loop', '奥~你高你高你高', '#FB923C', 'loop', '奥~你高你高你高…', false, 1, 50, 1.15),
        new ComboStep('b4', 'hiss_double', '应激哈气二连喷', '#F43F5E', 'hiss', '嘶！哈——！', false, 1, 150, 1.0)
      ]
    },
    {
      id: 'preset_le_a_ei',
      name: '了了嘞啊诶鬼畜连招',
      description: '了了了了嘞 + 啊～诶～无缝鬼畜交替，最后接一发炸毛哈气',
      steps: [
        new ComboStep('l1', 'le_a_ei_loop', '了了了了了嘞', '#A855F7', 'loop', '了了了了了嘞！', false, 1, 40, 1.1),
        new ComboStep('l2', 'a_ei_loop', '啊～诶～啊～诶～', '#C084FC', 'loop', '啊～诶～啊～诶～', false, 1, 40, 1.1),
        new ComboStep('l3', 'hiss_pure_burst', '哈气纯享爆发', '#FF3B5C', 'hiss', '哈————！！', false, 2, 120, 1.05)
      ]
    },
    {
      id: 'preset_pig_chew_fun',
      name: '你过来猪叫嚼嚼整活',
      description: '你过来挑衅 → 啊你个突然猪叫 → 清脆嚼嚼嚼反差收尾',
      steps: [
        new ComboStep('p1', 'guolai_loop', '你过来过来过来', '#22D3EE', 'loop', '你过来过来过来～', false, 1, 100, 1.05),
        new ComboStep('p2', 'pig_chew', '啊你个 + 猪叫', '#F59E0B', 'attack', '啊你个你个（猪叫）', false, 1, 120, 1.0),
        new ComboStep('p3', 'chew_crunch', '突袭猪叫 / 嚼嚼嚼', '#EAB308', 'attack', '（嚼嚼嚼）哼！', false, 2, 160, 1.0)
      ]
    }
  ];
}
