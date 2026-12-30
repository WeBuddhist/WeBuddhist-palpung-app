import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_pecha/core/config/router/web_history.dart';
import 'package:flutter_pecha/features/home/presentation/screens/main_navigation_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  late List<MethodCall> toBrowser;
  late ProviderContainer container;
  late GoRouter router;
  late BuildContext home;

  GoRouter makeRouter() => GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder:
            (_, _) => Builder(
              builder: (context) {
                home = context;
                return const Scaffold(body: Text('home'));
              },
            ),
        routes: [
          GoRoute(
            path: 'group/:id',
            builder:
                (_, s) =>
                    Scaffold(body: Text('group ${s.pathParameters['id']}')),
          ),
        ],
      ),
      GoRoute(
        path: '/plan-text/:id',
        builder: (_, state) => Scaffold(body: Text('practice ${state.extra}')),
      ),
      GoRoute(path: '/login', builder: (_, _) => const Text('login')),
    ],
  );

  Future<void> start(WidgetTester tester, {String at = ''}) async {
    toBrowser = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      (call) async {
        toBrowser.add(call);
        return null;
      },
    );
    router = makeRouter();
    addTearDown(router.dispose);
    final config = Provider(
      (ref) => webRouterConfig(ref, router, Uri.parse('https://app.test/#$at')),
    );
    container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder:
              (_, ref, _) =>
                  MaterialApp.router(routerConfig: ref.watch(config)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// What the browser's Back sends.
  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  String address() =>
      (toBrowser
                  .where((c) => c.method == 'routeInformationUpdated')
                  .last
                  .arguments
              as Map)['uri']
          .toString();

  testWidgets('Back closes the sheet, then the page, and stops at Home', (
    tester,
  ) async {
    await start(tester);
    router.push('/plan-text/1', extra: const Object());
    await tester.pumpAndSettle();
    router.pushReplacement('/plan-text/2', extra: 'second');
    await tester.pumpAndSettle();
    showModalBottomSheet<void>(
      context: tester.element(find.text('practice second')),
      builder: (_) => const Text('sheet'),
    );
    await tester.pumpAndSettle();
    expect(find.text('sheet'), findsOneWidget);

    await back(tester);
    expect(find.text('sheet'), findsNothing);
    expect(find.text('practice second'), findsOneWidget);
    await back(tester);
    expect(find.text('home'), findsOneWidget);
    await back(tester);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('Back closes a page opened without the router', (tester) async {
    await start(tester);
    Navigator.of(
      home,
    ).push(MaterialPageRoute<void>(builder: (_) => const Text('earlier days')));
    await tester.pumpAndSettle();
    await back(tester);
    expect(find.text('home'), findsOneWidget);
    expect(find.text('earlier days'), findsNothing);
  });

  testWidgets('Back on another tab goes to the Home tab', (tester) async {
    await start(tester);
    container.read(mainNavigationIndexProvider.notifier).state =
        MainTab.connect.index;
    await back(tester);
    expect(container.read(mainNavigationIndexProvider), MainTab.home.index);
  });

  testWidgets('the browser keeps one entry for the whole app', (tester) async {
    await start(tester);
    router.push('/home/group/1');
    await tester.pumpAndSettle();
    expect(
      toBrowser.where((c) => c.method == 'selectMultiEntryHistory'),
      isEmpty,
    );
    expect(
      toBrowser.where((c) => c.method == 'selectSingleEntryHistory'),
      hasLength(1),
    );
    for (final c in toBrowser.where(
      (c) => c.method == 'routeInformationUpdated',
    )) {
      expect((c.arguments as Map)['replace'], isTrue);
    }
  });

  testWidgets('a reload comes back to the tab and the page', (tester) async {
    await start(tester);
    container.read(mainNavigationIndexProvider.notifier).state =
        MainTab.connect.index;
    router.push('/home/group/abc-1?from=home');
    await tester.pumpAndSettle();
    final left = address();
    expect(Uri.parse(left).queryParameters, {
      'tab': 'connect',
      'open': '/home/group/abc-1',
    });

    await tester.pumpWidget(const SizedBox());
    await start(tester, at: Uri.decodeComponent(left));
    expect(find.text('group abc-1'), findsOneWidget);
    expect(container.read(mainNavigationIndexProvider), MainTab.connect.index);
    await back(tester);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a practice does not start again by itself', (tester) async {
    await start(tester);
    router.push('/plan-text/1', extra: 'x');
    await tester.pumpAndSettle();
    expect(address(), '/home');
  });

  testWidgets('nothing is reopened after signing out', (tester) async {
    await start(tester);
    router.push('/home/group/1');
    await tester.pumpAndSettle();
    router.go('/login');
    await tester.pumpAndSettle();
    expect(address(), '/login');
    expect(WebStart.parse(Uri.parse('https://a.b/#/login')), isNull);
  });

  test('an address made by someone else opens nothing unexpected', () {
    for (final page in [
      '/delete-account',
      '/plan-text/1',
      'https://x.y',
      '//x',
    ]) {
      expect(
        WebStart.parse(Uri.parse('https://a.b/#/home?open=$page'))?.page,
        isNull,
        reason: page,
      );
    }
    expect(WebStart.parse(Uri.parse('https://a.b/#/home?tab=no'))?.tab, isNull);
    expect(WebStart.parse(Uri.parse('https://a.b/')), isNull);
  });
}
