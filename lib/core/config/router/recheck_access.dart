import 'package:go_router/go_router.dart';

extension RecheckAccess on GoRouter {
  /// Applies the route guard again, after a change of who is signed in.
  ///
  /// Use this, not [refresh] or `refreshListenable`: go_router then builds the
  /// open pages again from the copy it saved for the browser, which leaves out
  /// what they were opened with (`extra`). A practice text then showed Home,
  /// and a plan an error. This hands the open pages back as they are; only a
  /// redirect replaces them.
  void recheckAccess() {
    final open = routerDelegate.currentConfiguration;
    // Nothing on screen yet: the first location goes through the guard anyway.
    if (open.isEmpty) return;
    restore(open);
  }
}
