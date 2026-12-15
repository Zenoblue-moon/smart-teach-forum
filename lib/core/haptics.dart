import 'package:flutter/services.dart';

/// 震动强度。系统只给几档固定常量，这里按体感由轻到重排成三档：
/// 轻（滚轮刻度感）、标准（轻触）、强（重按）。
enum HapticsLevel { light, medium, strong }

extension HapticsLevelX on HapticsLevel {
  String get label {
    switch (this) {
      case HapticsLevel.light:
        return '轻';
      case HapticsLevel.medium:
        return '标准';
      case HapticsLevel.strong:
        return '强';
    }
  }

  /// 当前档位对应的一次系统震动。
  Future<void> fire() {
    switch (this) {
      case HapticsLevel.light:
        return HapticFeedback.selectionClick();
      case HapticsLevel.medium:
        return HapticFeedback.lightImpact();
      case HapticsLevel.strong:
        return HapticFeedback.heavyImpact();
    }
  }
}

/// 震动调用统一入口：把「开关 + 档位」放在一处判断，
/// 免得每个调用点各自写死某一档。
class Haptics {
  Haptics._();

  static Future<void> play({
    required bool enabled,
    required HapticsLevel level,
  }) {
    if (!enabled) return Future<void>.value();
    return level.fire();
  }
}
