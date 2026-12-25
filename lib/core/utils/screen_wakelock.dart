import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the phone from locking its screen by itself while a page needs it
/// on: a playing reel, or the inside of an event.
///
/// Each page holds it as long as it needs it, then lets go; the screen may
/// sleep again once no page holds it. Every page goes through here, so one
/// letting go never turns the screen off under another.
abstract final class ScreenWakelock {
  static final _holders = <Object>{};
  static AppLifecycleListener? _onResume;

  static void hold(Object holder) {
    if (!_holders.add(holder) || _holders.length > 1) return;
    _set(true);
    // The system may drop it while the app is away.
    _onResume = AppLifecycleListener(onResume: () => _set(true));
  }

  static void release(Object holder) {
    if (!_holders.remove(holder) || _holders.isNotEmpty) return;
    _onResume?.dispose();
    _onResume = null;
    _set(false);
  }

  static void _set(bool on) {
    // A device that can't do it (or a build made before the plugin was
    // added) just keeps its normal screen timeout.
    unawaited(WakelockPlus.toggle(enable: on).catchError((Object _) {}));
  }
}
