import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_notifier.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/localization/cupertino_localizations_bo.dart';
import 'package:flutter_pecha/core/localization/material_localizations_bo.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/plans/data/models/response/user_plan_day_detail_response.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_subtasks_dto.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_tasks_dto.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/user_plans_provider.dart';
import 'package:flutter_pecha/features/community_home/domain/simple_practice.dart';
import 'package:flutter_pecha/features/community_home/presentation/simple_practice_providers.dart';
import 'package:flutter_pecha/features/community_home/presentation/community_home_section.dart';
import 'package:flutter_pecha/features/community_home/presentation/practice_today.dart';
import 'package:flutter_pecha/features/community_home/presentation/simple_widgets.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/connect/domain/entities/discover_groups_page.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_profile.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' hide State;

import '../reader/fakes/fake_local_storage.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _signedIn = AuthState(isLoggedIn: true, isLoading: false);

GroupProfile _space({
  bool isFollowing = false,
  GroupJoinRequestStatus? request,
}) => GroupProfile(
  id: 'space',
  slug: 'space',
  groupType: GroupType.community,
  isPublic: false,
  title: 'Our community',
  isFollowing: isFollowing,
  myJoinRequestStatus: request,
);

UserPlanDayDetailResponse _day({List<bool> done = const [false, false]}) =>
    UserPlanDayDetailResponse(
      id: 'd',
      dayNumber: 3,
      isCompleted: done.isNotEmpty && done.every((d) => d),
      tasks: [
        for (final (i, isDone) in done.indexed)
          UserTasksDto(
            id: 't$i',
            title: 't$i',
            estimatedTime: null,
            displayOrder: i,
            isCompleted: isDone,
            subTasks: [
              UserSubtasksDto(
                id: 's$i',
                isCompleted: isDone,
                contentType: 'TEXT',
                content: 'text',
              ),
            ],
          ),
      ],
    );

final _practice = SimplePractice(
  planId: 'p',
  title: 'སངས་རྒྱས་ནང་ནས་རྙེད་པ།',
  startDate: DateTime(2026, 5, 10),
  totalDays: 30,
);

void main() {
  late AuthState auth;
  late List<GroupProfile> joined;
  late Either<Failure, GroupProfile> profile;
  late UserPlanDayDetailResponse day;
  late DateTime now;
  late int reads;
  late Object? problem;

  setUp(() {
    auth = _signedIn;
    joined = [_space()];
    profile = Right(_space());
    day = _day();
    now = DateTime(2026, 5, 12);
    reads = 0;
    problem = null;
  });

  Future<AppLocalizations> show(
    WidgetTester tester, {
    Widget? screen,
    String language = 'en',
    double phoneTextScale = 1,
    Size size = const Size(390, 844),
    List<SimplePractice>? practices,
  }) async {
    // Each call starts afresh, with its own providers.
    await tester.pumpWidget(const SizedBox());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = phoneTextScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder:
              (_, _) =>
                  screen ??
                  const Scaffold(
                    body: SingleChildScrollView(child: CommunityHomeSection()),
                  ),
        ),
      ],
      errorBuilder: (_, state) => Text('opened ${state.uri}'),
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
          authProvider.overrideWith((ref) => _Auth(auth)),
          myGroupsProvider.overrideWith(
            () => ScreenCacheNotifier.fixed(
              DiscoverGroupsPage(
                groups: joined,
                skip: 0,
                limit: 20,
                total: joined.length,
              ),
            ),
          ),
          groupProfileProvider.overrideWith(
            () => AutoDisposeScreenCacheFamilyNotifier.fixed(profile),
          ),
          simpleSpaceIdProvider.overrideWithValue('space'),
          simpleClockProvider.overrideWithValue(() => now),
          simplePracticesProvider.overrideWith((ref) async {
            ref.watch(simpleTodayProvider);
            reads++;
            if (problem case final problem?) throw problem;
            return practices ?? [_practice];
          }),
          userPlanDayContentFutureProvider.overrideWith(
            () => AutoDisposeScreenCacheFamilyNotifier.fixed(Right(day)),
          ),
          userPlanDaysCompletionStatusProvider.overrideWith(
            () => AutoDisposeScreenCacheFamilyNotifier.fixed(
              const Right({1: true}),
            ),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: Locale(language),
          supportedLocales: const [Locale('en'), Locale('bo')],
          localizationsDelegates: const [
            MaterialLocalizationsBo.delegate,
            CupertinoLocalizationsBo.delegate,
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    return lookupAppLocalizations(Locale(language));
  }

  group('who sees what', () {
    testWidgets('a guest signs in', (tester) async {
      for (final guest in [
        const AuthState(isLoggedIn: true, isLoading: false, isGuest: true),
        _signedIn.copyWith(isGuestAccount: true),
      ]) {
        auth = guest;
        final l10n = await show(tester);
        expect(find.text(l10n.simple_practice_start), findsNothing);
        expect(reads, 0);
        await tester.tap(find.text(l10n.sign_in));
        await tester.pump();
        expect(find.byType(LoginDrawer), findsOneWidget);
      }
    });

    testWidgets('someone not in it asks to join on its page', (tester) async {
      joined = [];
      final l10n = await show(tester);
      expect(find.text('Our community'), findsOneWidget);
      expect(reads, 0);
      await tester.tap(find.text(l10n.group_join_request_title));
      await tester.pumpAndSettle();
      expect(find.textContaining('home_community'), findsOneWidget);
    });

    testWidgets('someone who asked waits', (tester) async {
      joined = [];
      profile = Right(_space(request: GroupJoinRequestStatus.pending));
      final l10n = await show(tester);
      expect(find.text(l10n.group_join_request_waiting_title), findsOneWidget);
      expect(find.text(l10n.group_join_request_title), findsNothing);
      expect(reads, 0);
    });

    testWidgets('a member of more spaces than one page lists', (tester) async {
      joined = [];
      profile = Right(_space(isFollowing: true));
      final l10n = await show(tester);
      expect(find.text(l10n.simple_practice_start), findsOneWidget);
    });

    testWidgets('a space that does not load never asks to join', (
      tester,
    ) async {
      joined = [];
      profile = const Left(NotFoundFailure('no'));
      final l10n = await show(tester);
      expect(find.text(l10n.simple_practice_load_failed), findsOneWidget);
      expect(find.text(l10n.retry), findsOneWidget);
      expect(find.text(l10n.group_join_request_title), findsNothing);
      expect(find.text(Brand.appName), findsOneWidget);
    });
  });

  group("today's practice", () {
    testWidgets('shows the day and START', (tester) async {
      final l10n = await show(tester);
      expect(find.text('Our community'), findsOneWidget);
      expect(find.text(l10n.simple_practice_day('3', '30')), findsOneWidget);
      expect(find.text(l10n.simple_practice_start), findsOneWidget);
      expect(find.text(l10n.simple_practice_more), findsNothing);
    });

    testWidgets('begun, finished and empty days', (tester) async {
      day = _day(done: [true, false]);
      final l10n = await show(tester);
      expect(find.text(l10n.simple_practice_continue), findsOneWidget);

      day = _day(done: [true, true]);
      await show(tester);
      expect(find.text(l10n.simple_practice_done), findsOneWidget);
      expect(find.text(l10n.simple_practice_again), findsOneWidget);

      day = _day(done: []);
      await show(tester);
      expect(find.text(l10n.simple_practice_nothing), findsOneWidget);
    });

    testWidgets('before the start, and after the end', (tester) async {
      now = DateTime(2026, 5, 1);
      final l10n = await show(tester);
      expect(
        find.text(l10n.simple_practice_starts_on('10 May 2026')),
        findsOneWidget,
      );
      expect(find.text(l10n.simple_practice_earlier), findsNothing);

      now = DateTime(2026, 7);
      await show(tester);
      expect(find.text(l10n.simple_practice_over), findsOneWidget);
      expect(find.text(l10n.simple_practice_earlier), findsOneWidget);
    });

    testWidgets('a space with no practice says so', (tester) async {
      final l10n = await show(tester, practices: const []);
      expect(find.text(l10n.simple_practice_empty), findsOneWidget);
    });

    testWidgets('the others are one tap away', (tester) async {
      final other = SimplePractice(
        planId: 'q',
        title: 'Evening',
        startDate: DateTime(2026, 5, 11),
        totalDays: 7,
      );
      final l10n = await show(tester, practices: [_practice, other]);
      final more = find.text(l10n.simple_practice_more);
      await tester.ensureVisible(more);
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Evening'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.simple_practice_day('2', '7')), findsOneWidget);
    });

    testWidgets('Retry reads it again', (tester) async {
      problem = Exception('offline');
      final l10n = await show(tester);
      expect(find.text(l10n.simple_practice_load_failed), findsOneWidget);
      problem = null;
      await tester.tap(find.text(l10n.retry));
      await tester.pumpAndSettle();
      expect(find.text(l10n.simple_practice_start), findsOneWidget);
    });

    testWidgets('left open overnight, it moves to the new day', (tester) async {
      final l10n = await show(tester);
      now = DateTime(2026, 5, 13);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(reads, 2);
      expect(find.text(l10n.simple_practice_day('4', '30')), findsOneWidget);
    });

    testWidgets('every button is large enough to press', (tester) async {
      await show(tester, practices: [_practice, _practice]);
      final targets = [
        ...tester.widgetList(find.byType(SimpleRow)),
        ...tester.widgetList(find.byType(SimpleButton)),
      ];
      expect(targets, hasLength(4));
      for (final target in targets) {
        expect(
          tester.getSize(find.byWidget(target)).height,
          greaterThanOrEqualTo(56),
        );
      }
    });
  });

  // An overflow fails a test by itself.
  for (final language in ['en', 'bo']) {
    testWidgets(
      'everything fits a small phone at the largest text ($language)',
      (tester) async {
        Future<void> fits({Widget? screen}) async {
          await show(
            tester,
            screen: screen,
            language: language,
            phoneTextScale: 3,
            size: const Size(320, 568),
            practices: [_practice, _practice],
          );
          expect(tester.takeException(), isNull);
        }

        await fits();
        await fits(screen: EarlierDaysScreen(practice: _practice, lastDay: 12));
        await fits(screen: MorePracticesScreen(practices: [_practice]));
        day = _day(done: [true, true]);
        await fits();
        problem = Exception('offline');
        await fits();
        joined = [];
        await fits();
        profile = Right(_space(request: GroupJoinRequestStatus.pending));
        await fits();
        profile = const Left(NotFoundFailure('no'));
        await fits();
        auth = _signedIn.copyWith(isGuestAccount: true);
        await fits();
      },
    );
  }
}
