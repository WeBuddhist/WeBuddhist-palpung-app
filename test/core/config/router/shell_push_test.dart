import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/more/presentation/legal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// A router shaped like the app's: the tabs and Legal in a shell, an event on
/// the root navigator above it.
GoRouter _router() {
  final root = GlobalKey<NavigatorState>(debugLabel: 'root');
  final shell = GlobalKey<NavigatorState>(debugLabel: 'shell');
  return GoRouter(
    navigatorKey: root,
    initialLocation: '/home',
    routes: [
      ShellRoute(
        navigatorKey: shell,
        builder: (context, state, child) => Scaffold(body: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => const Text('home'),
            routes: [
              GoRoute(
                path: 'event',
                parentNavigatorKey: root,
                builder: (context, state) => const Scaffold(body: Text('event')),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.legal,
            builder: (context, state) => const LegalScreen(),
          ),
          GoRoute(
            path: AppRoutes.termsOfService,
            builder: (context, state) => const Text('terms'),
          ),
        ],
      ),
    ],
  );
}

void main() {
  Future<GoRouter> openLegal(WidgetTester tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    router.push(AppRoutes.legal);
    await tester.pumpAndSettle();
    return router;
  }

  final termsRow = find.byType(InkWell).first;

  testWidgets('a page inside the tab shell opens on a tap', (tester) async {
    await openLegal(tester);
    await tester.tap(termsRow);
    await tester.pumpAndSettle();
    expect(find.text('terms'), findsOneWidget);
  });

  // Two taps can land before the next frame: two fingers, or a quick double
  // tap while the app is busy. The first opens a page above the shell; the
  // second used to put the shell in the tree twice, and every screen after
  // that was an error until a restart.
  testWidgets('a second tap before the first page shows does not break the '
      'app', (tester) async {
    final router = await openLegal(tester);
    router.push('/home/event');
    await tester.tap(termsRow);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('event'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(LegalScreen), findsOneWidget);
    await tester.tap(termsRow);
    await tester.pumpAndSettle();
    expect(find.text('terms'), findsOneWidget);
  });
}
