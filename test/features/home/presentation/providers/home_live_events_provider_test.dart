import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_space_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_profile.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/home/presentation/providers/home_live_events_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  void set(AuthState next) => state = next;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Language extends StateNotifier<String>
    implements ContentLanguageNotifier {
  _Language() : super('en');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repository extends Fake implements GroupProfileRepositoryInterface {
  _Repository(this.answer);

  Either<Failure, List<GroupEvent>> answer;

  @override
  Future<Either<Failure, List<GroupEvent>>> getLiveEvents({
    required String language,
    DateTime? now,
  }) async => answer;
}

const _offline = Left<Failure, List<GroupEvent>>(NetworkFailure('offline'));

void main() {
  group('myLiveEvents', () {
    test('keeps events of joined spaces and events the user joined', () {
      const events = [
        GroupEvent(id: 'mine', groupId: 'joined'),
        GroupEvent(id: 'other', groupId: 'stranger'),
        GroupEvent(id: 'attending', groupId: 'stranger', isJoined: true),
        GroupEvent(id: 'also-mine', groupId: 'joined-too'),
      ];
      final kept = myLiveEvents(
        events,
        joinedSpaceIds: {'joined', 'joined-too'},
      );
      expect(kept.map((event) => event.id), ['mine', 'attending', 'also-mine']);
    });

    test('keeps only joined events when the user is in no space', () {
      const events = [
        GroupEvent(id: 'a', groupId: 'g1'),
        GroupEvent(id: 'b', groupId: 'g2', isJoined: true),
      ];
      expect(myLiveEvents(events, joinedSpaceIds: const {}).single.id, 'b');
    });
  });

  test('ownEventsFirst keeps each part in its order', () {
    const events = [
      GroupEvent(id: 'a', groupId: 'g1'),
      GroupEvent(id: 'b', groupId: 'mine'),
      GroupEvent(id: 'c', groupId: 'g2'),
      GroupEvent(id: 'd', groupId: 'g3', isJoined: true),
    ];
    expect(
      ownEventsFirst(events, joinedSpaceIds: {'mine'}).map((e) => e.id),
      ['b', 'd', 'a', 'c'],
    );
  });

  group('todayLiveEventsProvider', () {
    // Off its hours by the schedule, on air by the server.
    final overrun = GroupEvent(
      id: 'overrun',
      groupId: 'g',
      endDate: DateTime.now().subtract(const Duration(hours: 1)),
      liveNow: true,
    );
    const onSchedule = GroupEvent(id: 'on', groupId: 'g', liveNow: true);

    late _Repository repository;
    late _Auth auth;

    ProviderContainer containerWith(AuthState state) {
      auth = _Auth(state);
      final container = ProviderContainer(
        overrides: [
          authProvider.overrideWith((ref) => auth),
          contentLanguageProvider.overrideWith((ref) => _Language()),
          groupProfileRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      container.listen(todayLiveEventsProvider, (_, _) {});
      return container;
    }

    Future<List<String>> read(ProviderContainer container) async => [
      for (final event in await container.read(todayLiveEventsProvider.future))
        event.id,
    ];

    setUp(() => repository = _Repository(Right([overrun, onSchedule])));

    test('is read for guests and signed-out people too', () async {
      for (final state in const [
        AuthState(isLoggedIn: true, isGuest: true),
        AuthState(isLoggedIn: false),
      ]) {
        expect(await read(containerWith(state)), ['overrun', 'on']);
      }
    });

    test('a failed read keeps what is on by its schedule', () async {
      final container = containerWith(const AuthState(isLoggedIn: true));
      await read(container);

      repository.answer = _offline;
      container.invalidate(todayLiveEventsProvider);

      expect(await read(container), ['on']);
    });

    test('a failed first read gives none', () async {
      repository.answer = _offline;
      final container = containerWith(const AuthState(isLoggedIn: true));
      expect(await read(container), isEmpty);
    });

    test('a failed read keeps nothing read for another session', () async {
      final container = containerWith(const AuthState(isLoggedIn: true));
      await read(container);

      repository.answer = _offline;
      auth.set(const AuthState(isLoggedIn: false));

      expect(await read(container), isEmpty);
    });
  });

  group('homeOwnLiveNowProvider', () {
    bool ownWith(List<GroupEvent> events, {List<String> joined = const []}) {
      final container = ProviderContainer(
        overrides: [
          todayLiveEventsProvider.overrideWith((ref) => events),
          joinedSpacesProvider.overrideWith(
            (ref) => JoinedSpaces(
              spaces: [for (final id in joined) GroupProfile(id: id)],
              isLoading: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container.read(homeOwnLiveNowProvider);
    }

    test('is true for a joined event or one of a joined space', () {
      const joined = GroupEvent(id: 'a', groupId: 'g1', isJoined: true);
      const other = GroupEvent(id: 'b', groupId: 'g2');
      expect(ownWith([other, joined]), isTrue);
      expect(ownWith([other], joined: ['g2']), isTrue);
    });

    test('is false when only others\' events are live, or mine is over', () {
      const other = GroupEvent(id: 'b', groupId: 'g2');
      const over = GroupEvent(
        id: 'a',
        groupId: 'g1',
        isJoined: true,
        liveNow: false,
      );
      expect(ownWith([other, over], joined: ['g3']), isFalse);
      expect(ownWith(const []), isFalse);
    });
  });

  group('homeLiveNowProvider', () {
    ProviderContainer containerWith(AsyncValue<List<GroupEvent>> events) {
      final container = ProviderContainer(
        overrides: [homeLiveEventsProvider.overrideWith((ref) => events)],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('is empty while the events load', () {
      final container = containerWith(const AsyncValue.loading());
      expect(container.read(homeLiveNowProvider), isEmpty);
    });

    test('keeps only the sessions that are on now', () {
      final container = containerWith(
        AsyncValue.data([
          const GroupEvent(id: 'on', groupId: 'g1'),
          GroupEvent(
            id: 'over',
            groupId: 'g1',
            endDate: DateTime.now().subtract(const Duration(days: 1)),
          ),
        ]),
      );
      expect(container.read(homeLiveNowProvider).map((event) => event.id), [
        'on',
      ]);
    });

    test('the server knows better than the schedule', () {
      final container = containerWith(
        AsyncValue.data([
          GroupEvent(
            id: 'runs-over',
            groupId: 'g1',
            endDate: DateTime.now().subtract(const Duration(hours: 1)),
            liveNow: true,
          ),
          const GroupEvent(id: 'not-begun', groupId: 'g1', liveNow: false),
        ]),
      );
      expect(container.read(homeLiveNowProvider).single.id, 'runs-over');
    });
  });

  group('homeLiveSettledProvider', () {
    bool settledWith(
      AsyncValue<List<GroupEvent>> events, {
      bool spacesLoading = false,
    }) {
      final container = ProviderContainer(
        overrides: [
          homeLiveEventsProvider.overrideWith((ref) => events),
          joinedSpacesProvider.overrideWith(
            (ref) => JoinedSpaces(spaces: const [], isLoading: spacesLoading),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container.read(homeLiveSettledProvider);
    }

    test('is not settled while the events load', () {
      expect(settledWith(const AsyncValue.loading()), isFalse);
    });

    test('is not settled while the joined spaces load', () {
      expect(
        settledWith(const AsyncValue.data([]), spacesLoading: true),
        isFalse,
      );
    });

    test('is settled once both are known, or the events failed', () {
      expect(settledWith(const AsyncValue.data([])), isTrue);
      expect(
        settledWith(AsyncValue.error(Exception('x'), StackTrace.empty)),
        isTrue,
      );
    });

    test('stays settled while the events load again', () {
      expect(
        settledWith(
          const AsyncLoading<List<GroupEvent>>().copyWithPrevious(
            const AsyncData([]),
          ),
        ),
        isTrue,
      );
    });
  });
}
