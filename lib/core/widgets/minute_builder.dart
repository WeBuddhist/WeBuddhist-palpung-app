import 'dart:async';

import 'package:flutter/widgets.dart';

/// Rebuilds [builder] every minute with the time, for labels such as "Starts
/// in 5 minutes" that would go stale on an open screen. All of them share one
/// timer, which only runs while at least one is on screen.
class MinuteBuilder extends StatelessWidget {
  const MinuteBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, DateTime now) builder;

  /// Lets a test set the time.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static final _minutes = _MinuteTicker();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _minutes,
      builder: (context, _) => builder(context, clock()),
    );
  }
}

class _MinuteTicker extends ChangeNotifier {
  Timer? _timer;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _timer ??= Timer.periodic(
      const Duration(minutes: 1),
      (_) => notifyListeners(),
    );
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (hasListeners) return;
    _timer?.cancel();
    _timer = null;
  }
}
