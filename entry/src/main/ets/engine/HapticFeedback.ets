import { vibrator } from '@kit.SensorServiceKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0001;

export class HapticFeedback {
  static pulse(durationMs: number, enabled: boolean): void {
    if (!enabled) {
      return;
    }
    try {
      vibrator.startVibration(
        {
          type: 'time',
          duration: durationMs
        },
        {
          id: 0,
          usage: 'media'
        }
      ).catch(() => {
        // 模拟器或无马达设备自动忽略
      });
    } catch (err) {
      hilog.debug(DOMAIN, 'HapticFeedback', 'Vibration unavailable: %{public}s', JSON.stringify(err));
    }
  }
}
