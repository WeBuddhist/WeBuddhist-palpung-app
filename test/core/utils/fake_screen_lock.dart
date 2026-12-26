import 'package:flutter_test/flutter_test.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
// ignore: depend_on_referenced_packages
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

/// Stands in for the phone's screen setting: [staysOn] is what the app last
/// asked for.
class FakeScreenLock extends WakelockPlusPlatformInterface {
  /// Every request, in order: true to keep the screen on.
  final requests = <bool>[];

  bool get staysOn => requests.isNotEmpty && requests.last;

  /// Installed for the rest of the test.
  static FakeScreenLock install() {
    final before = wakelockPlusPlatformInstance;
    final fake = FakeScreenLock();
    wakelockPlusPlatformInstance = fake;
    addTearDown(() => wakelockPlusPlatformInstance = before);
    return fake;
  }

  @override
  Future<void> toggle({required bool enable}) async => requests.add(enable);

  @override
  Future<bool> get enabled async => staysOn;
}
