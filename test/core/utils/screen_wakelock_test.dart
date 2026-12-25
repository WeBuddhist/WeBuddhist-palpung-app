import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/core/utils/screen_wakelock.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_screen_lock.dart';

void main() {
  testWidgets('stays on until the last page lets go', (tester) async {
    final screen = FakeScreenLock.install();
    final event = Object();
    final reel = Object();

    ScreenWakelock.hold(event);
    ScreenWakelock.hold(reel);
    ScreenWakelock.hold(reel);
    ScreenWakelock.release(reel);
    expect(screen.staysOn, isTrue, reason: 'the event is still open');

    ScreenWakelock.release(event);
    expect(screen.requests, [true, false]);

    // Letting go twice, or without holding, asks for nothing.
    ScreenWakelock.release(event);
    ScreenWakelock.release(Object());
    expect(screen.requests, [true, false]);
  });

  testWidgets('is asked for again when the app comes back', (tester) async {
    final screen = FakeScreenLock.install();
    void leaveAndComeBack() {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
    }

    final event = Object();
    ScreenWakelock.hold(event);
    leaveAndComeBack();
    expect(screen.requests, [true, true]);

    ScreenWakelock.release(event);
    leaveAndComeBack();
    expect(screen.requests, [true, true, false]);
  });
}
