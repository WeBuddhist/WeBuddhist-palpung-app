import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_notifier.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_pecha/features/home/presentation/providers/streak_provider.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/home_header.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Right;

class _Guest extends StateNotifier<AuthState> implements AuthNotifier {
  _Guest() : super(const AuthState(isLoggedIn: true, isGuest: true));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _now = StateProvider<DateTime>((ref) => DateTime(2026, 12, 28, 23, 59));

void main() {
  late ProviderContainer container;

  Future<void> pump(WidgetTester tester, {double textScale = 1}) async {
    // The test font is wide: room for the greeting on one line, as on a phone.
    tester.view.physicalSize = const Size(600, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [
        authProvider.overrideWith((ref) => _Guest()),
        streakFutureProvider.overrideWith(
          () => ScreenCacheNotifier.fixed(const Right(3)),
        ),
        homeClockProvider.overrideWith((ref) => ref.watch(_now)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!,
              ),
          home: Builder(
            builder:
                (context) => Scaffold(
                  appBar: HomeTabAppBar(
                    toolbarHeight: HomeTabAppBar.toolbarHeightFor(
                      context: context,
                      firstName: null,
                    ),
                    firstName: null,
                  ),
                ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows the date under the greeting, and the next day\'s after '
      'midnight', (tester) async {
    await pump(tester);
    final date = find.text('Monday, December 28');
    expect(date, findsOneWidget);
    expect(
      tester.getTopLeft(date).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.text('Hello,')).dy),
    );

    container.read(_now.notifier).state = DateTime(2026, 12, 29);
    await tester.pump();
    expect(find.text('Tuesday, December 29'), findsOneWidget);
  });

  testWidgets('fits in large text', (tester) async {
    await pump(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.text('Monday, December 28')).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom),
    );
  });
}
