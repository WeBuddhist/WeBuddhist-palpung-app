import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/widgets/error_state_widget.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/connect/data/datasource/connect_remote_datasource.dart';
import 'package:flutter_pecha/features/connect/data/repositories/connect_repository_impl.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_signal_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/widgets/connect_event_card.dart';
import 'package:flutter_pecha/features/group_profile/data/models/group_event_model.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_events_page.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/home/presentation/screens/group_events_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' hide State;

import '../../../../helpers/fake_screen_cache_store.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Language extends StateNotifier<String>
    implements ContentLanguageNotifier {
  _Language() : super('en');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Remote extends ConnectRemoteDatasource {
  _Remote(this.events) : super(dio: Dio());

  final List<Map<String, dynamic>> events;
  final asked = <({bool public, String? format})>[];

  @override
  Future<Map<String, dynamic>> fetchConnectEventsJson({
    required bool includeUnfollowed,
    required String language,
    int skip = 0,
    int limit = 20,
    String? eventFormat,
  }) async {
    asked.add((public: includeUnfollowed, format: eventFormat));
    return {
      'events': events.skip(skip).take(limit).toList(),
      'skip': skip,
      'limit': limit,
      'total': events.length,
    };
  }
}

/// The pages after the first come through the space repository.
class _NextPages extends Fake implements GroupProfileRepositoryInterface {
  _NextPages(this.remote);

  final _Remote remote;
  Failure? failure;

  @override
  Future<Either<Failure, GroupEventsPage>> getConnectEvents({
    required bool includeUnfollowed,
    required String language,
    int skip = 0,
    int limit = 20,
    String? eventFormat,
  }) async {
    final json = await remote.fetchConnectEventsJson(
      includeUnfollowed: includeUnfollowed,
      language: language,
      skip: skip,
      limit: limit,
      eventFormat: eventFormat,
    );
    if (failure case final failure?) return Left(failure);
    return Right(
      GroupEventsPageModel.fromJson(json, language: language).toEntity(),
    );
  }
}

Map<String, dynamic> _event(String id, int from, int to) => {
  'id': id,
  'space_id': 'g',
  'start_date':
      DateTime.now().toUtc().add(Duration(days: from)).toIso8601String(),
  'end_date': DateTime.now().toUtc().add(Duration(days: to)).toIso8601String(),
};

void main() {
  late _Remote remote;
  Failure? nextPageFails;

  setUp(() => nextPageFails = null);

  Future<void> pump(WidgetTester tester, AuthState auth) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => _Auth(auth)),
          contentLanguageProvider.overrideWith((ref) => _Language()),
          connectRepositoryProvider.overrideWithValue(
            ConnectRepositoryImpl(
              remote: remote,
              store: FakeScreenCacheStore(),
            ),
          ),
          groupProfileRepositoryProvider.overrideWithValue(
            _NextPages(remote)..failure = nextPageFails,
          ),
          myFeedSignalsProvider.overrideWith((ref) {}),
          featuredEventsSignalProvider.overrideWith((ref) {}),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: GroupEventsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('lists ongoing, then upcoming events, and no ended one', (
    tester,
  ) async {
    remote = _Remote([
      _event('ended', -5, -1),
      _event('on1', -3, 1),
      _event('on2', -1, 1),
      _event('soon', 2, 3),
    ]);
    await pump(tester, const AuthState(isLoggedIn: true));

    expect(remote.asked, [(public: false, format: null)]);
    expect(
      [
        for (final card in tester.widgetList<ConnectEventCard>(
          find.byType(ConnectEventCard),
        ))
          card.event.id,
      ],
      ['on1', 'on2', 'soon'],
    );
    expect(
      tester.getTopLeft(find.text('Ongoing')).dy,
      lessThan(tester.getTopLeft(find.byType(ConnectEventCard).first).dy),
    );
    final upcoming = tester.getTopLeft(find.text('Upcoming')).dy;
    expect(
      upcoming,
      greaterThan(tester.getTopLeft(find.byType(ConnectEventCard).at(1)).dy),
    );
    expect(
      upcoming,
      lessThan(tester.getTopLeft(find.byType(ConnectEventCard).at(2)).dy),
    );
  });

  testWidgets('pages past ended events that leave the list short', (
    tester,
  ) async {
    remote = _Remote([
      for (var i = 0; i < 45; i++) _event('ended$i', -5, -1),
      _event('soon', 2, 3),
    ]);
    await pump(tester, const AuthState(isLoggedIn: true));
    expect(find.text('No upcoming events'), findsNothing);
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
    expect(remote.asked, hasLength(3));
    expect(find.byType(ConnectEventCard), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
  });

  testWidgets('a next page that fails is not asked for without end', (
    tester,
  ) async {
    nextPageFails = const NetworkFailure('offline');
    remote = _Remote([for (var i = 0; i < 45; i++) _event('ended$i', -5, -1)]);
    await pump(tester, const AuthState(isLoggedIn: true));
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
    expect(remote.asked, hasLength(2));
    expect(find.byType(ErrorStateWidget), findsOneWidget);
  });

  testWidgets('only upcoming events have the one heading', (tester) async {
    remote = _Remote([_event('soon', 2, 3)]);
    await pump(tester, const AuthState(isLoggedIn: true));
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Ongoing'), findsNothing);
  });

  testWidgets('guests see the public events, by format too', (tester) async {
    remote = _Remote([_event('soon', 2, 3)]);
    await pump(tester, const AuthState(isLoggedIn: true, isGuest: true));
    expect(find.byType(ConnectEventCard), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'Online'));
    await tester.pumpAndSettle();
    expect(remote.asked, [
      (public: true, format: null),
      (public: true, format: 'online'),
    ]);
  });

  testWidgets('without any, a guest reads nothing about spaces of theirs', (
    tester,
  ) async {
    remote = _Remote([_event('ended', -5, -1)]);
    await pump(tester, const AuthState(isLoggedIn: false));
    expect(find.text('No upcoming events'), findsOneWidget);
    expect(find.textContaining('Your spaces'), findsNothing);
  });
}
