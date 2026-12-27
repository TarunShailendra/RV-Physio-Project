import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract final class PatientFeedback {
  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static void selection() {
    if (_supported) unawaited(HapticFeedback.selectionClick());
  }

  static void success() {
    if (_supported) unawaited(HapticFeedback.successNotification());
  }
}
