import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

extension ShellPush on BuildContext {
  /// Pushes a page that lives inside the tab shell (`HomeShellScaffold`).
  ///
  /// Does nothing when a page above the shell is already opening. Two taps can
  /// land before the next frame, and go_router would then put the shell in the
  /// tree a second time: its navigator's GlobalKey is used twice, and every
  /// screen after that is an error until the app is restarted.
  void pushInShell(String location) {
    final router = GoRouter.of(this);
    final matches = router.routerDelegate.currentConfiguration.matches;
    final shellIsCovered =
        matches.any((match) => match is ShellRouteMatch) &&
        matches.last is! ShellRouteMatch;
    if (shellIsCovered) return;
    router.push(location);
  }
}
