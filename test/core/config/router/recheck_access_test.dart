import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/router/missing_page_data.dart';
import 'package:flutter_pecha/core/config/router/recheck_access.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// Something JSON cannot hold, like a practice handed to its page.
class _Practice {
  const _Practice(this.text);
  final String text;
}

void main() {
  late bool signedIn;

  GoRouter router({Listenable? refresh}) => GoRouter(
    initialLocation: '/home',
    refreshListenable: refresh,
    redirect:
        (_, state) => !signedIn && state.fullPath != '/login' ? '/login' : null,
    errorBuilder: (_, _) => const MissingPageData(),
    routes: [
      GoRoute(path: '/home', builder: (_, _) => const Text('home')),
      GoRoute(path: '/login', builder: (_, _) => const Text('login')),
      GoRoute(
        path: '/practice',
        builder:
            (_, state) => switch (state.extra) {
              final _Practice p => Scaffold(body: Text(p.text)),
              _ => const MissingPageData(),
            },
      ),
    ],
  );

  setUp(() => signedIn = true);

  Future<void> open(WidgetTester tester, GoRouter r, {Object? extra}) async {
    addTearDown(r.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: r));
    await tester.pumpAndSettle();
    r.push('/practice', extra: extra);
    await tester.pumpAndSettle();
  }

  testWidgets('an open practice stays when the sign-in state changes', (
    tester,
  ) async {
    final r = router();
    await open(tester, r, extra: const _Practice('the prayer'));
    expect(find.text('the prayer'), findsOneWidget);

    for (var i = 0; i < 3; i++) {
      r.recheckAccess();
      await tester.pumpAndSettle();
      expect(find.text('the prayer'), findsOneWidget);
    }
    r.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('what opened the practice still hears when it closes', (
    tester,
  ) async {
    final r = router();
    addTearDown(r.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: r));
    await tester.pumpAndSettle();
    String? result;
    r
        .push<String>('/practice', extra: const _Practice('the prayer'))
        .then((v) => result = v);
    await tester.pumpAndSettle();
    r.recheckAccess();
    await tester.pumpAndSettle();
    r.pop('done');
    await tester.pumpAndSettle();
    expect(result, 'done');
  });

  testWidgets('signing out still leads to login', (tester) async {
    final r = router();
    await open(tester, r, extra: const _Practice('the prayer'));
    signedIn = false;
    r.recheckAccess();
    await tester.pumpAndSettle();
    expect(find.text('login'), findsOneWidget);
    expect(find.text('the prayer'), findsNothing);
  });

  testWidgets('refreshListenable would lose the practice', (tester) async {
    final change = ChangeNotifier();
    addTearDown(change.dispose);
    final r = router(refresh: change);
    await open(tester, r, extra: const _Practice('the prayer'));
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    change.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('the prayer'), findsNothing);
  });

  testWidgets('a page without its data closes, back to the one before', (
    tester,
  ) async {
    final r = router();
    await open(tester, r);
    expect(find.text('home'), findsOneWidget);
    expect(find.byType(MissingPageData), findsNothing);
  });

  testWidgets('an unknown address goes Home', (tester) async {
    final r = router();
    addTearDown(r.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: r));
    r.go('/nowhere');
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });
}
