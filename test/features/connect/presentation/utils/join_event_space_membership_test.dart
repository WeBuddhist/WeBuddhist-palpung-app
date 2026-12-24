import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_source.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/error/exceptions.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/connect/domain/entities/discover_groups_page.dart';
import 'package:flutter_pecha/features/connect/domain/entities/space_sort.dart';
import 'package:flutter_pecha/features/connect/domain/repositories/connect_repository.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_attendance_utils.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_profile.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/onboarding/application/event_join.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../helpers/fake_screen_cache_store.dart';

class _SignedInAuth extends StateNotifier<AuthState> implements AuthNotifier {
  _SignedInAuth() : super(const AuthState(isLoggedIn: true));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FixedContentLanguage extends StateNotifier<String>
    implements ContentLanguageNotifier {
  _FixedContentLanguage() : super('en');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A server the user is not a member on until a join succeeds. A private
/// space refuses the direct join, as the real one does.
class _FakeProfileRepository extends Fake
    implements GroupProfileRepositoryInterface {
  _FakeProfileRepository({this.isPrivate = false});

  final bool isPrivate;
  bool isMember = false;
  final joinedEvents = <String>[];

  @override
  bool? readStoredFollowStatus(String groupId, GroupType groupType) => null;

  @override
  Future<void> saveFollowStatus(
    String groupId,
    GroupType groupType,
    bool isFollowing,
  ) async {}

  @override
  Future<Either<Failure, bool>> checkFollowStatus(
    String groupId,
    GroupType groupType,
  ) async => Right(isMember);

  @override
  Future<Either<Failure, void>> followGroup(
    String groupId,
    GroupType groupType,
  ) async {
    if (isPrivate) return const Left(ServerFailure('private'));
    isMember = true;
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> joinGroupEvent(
    String eventId, {
    GroupEventParticipationType? participationType,
  }) async {
    joinedEvents.add(eventId);
    return const Right(null);
  }
}

class _FakeConnectRepository extends Fake implements ConnectRepository {
  ScreenCacheSource<DiscoverGroupsPage> _offline(String key) =>
      ScreenCacheSource(
        store: FakeScreenCacheStore(),
        key: key,
        fetchJson: () async => throw const NetworkException('test'),
        fromJson: (_) => const DiscoverGroupsPage(
          groups: [],
          skip: 0,
          limit: 20,
          total: 0,
        ),
        failureMessage: 'test',
      );

  @override
  ScreenCacheSource<DiscoverGroupsPage> discoverGroupsFirstPage({
    required String language,
    required int limit,
    required SpaceSort sort,
  }) => _offline('test:discover_groups');

  @override
  ScreenCacheSource<DiscoverGroupsPage>? myGroupsSource({
    required String language,
  }) => _offline('test:my_groups');
}

const _event = GroupEvent(id: 'event-1', groupId: 'group-1', title: 'Puja');

/// The key the space page watches for its Join button.
const _pageKey = GroupFollowKey(
  groupId: 'group-1',
  groupType: GroupType.community,
);

void main() {
  /// The app with the space page open below the event page.
  Future<ProviderContainer> openSpace(_FakeProfileRepository repository) async {
    final container = ProviderContainer(
      overrides: [
        authProvider.overrideWith((ref) => _SignedInAuth()),
        contentLanguageProvider.overrideWith((ref) => _FixedContentLanguage()),
        connectRepositoryProvider.overrideWithValue(_FakeConnectRepository()),
        groupProfileRepositoryProvider.overrideWithValue(repository),
        groupProfileProvider.overrideWith(
          () => GroupProfileNotifier.fixed(
            Right(
              GroupProfile(
                id: 'group-1',
                title: 'Space',
                isPublic: !repository.isPrivate,
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(groupFollowProvider(_pageKey), (_, _) {});
    await pumpEventQueue();
    expect(
      lastConfirmedGroupMembership(
        container.read(groupFollowProvider(_pageKey)),
      ),
      isFalse,
    );
    return container;
  }

  bool pageShowsMember(ProviderContainer container) =>
      lastConfirmedGroupMembership(
        container.read(groupFollowProvider(_pageKey)),
      );

  test('joining an event shows its open space page as joined', () async {
    final repository = _FakeProfileRepository();
    final container = await openSpace(repository);

    final result = await joinGroupEventEnsuringGroupMembership(
      container: container,
      event: _event,
    );
    await pumpEventQueue();

    expect(result.isRight(), isTrue);
    expect(repository.joinedEvents, ['event-1']);
    expect(pageShowsMember(container), isTrue);
    expect(container.read(pendingJoinedGroupsProvider).map((g) => g.id), [
      'group-1',
    ]);
  });

  test('so does joining it from onboarding or a link', () async {
    final container = await openSpace(_FakeProfileRepository());

    final result = await joinEventAndItsSpace(container, _event);
    await pumpEventQueue();

    expect(result.isRight(), isTrue);
    expect(pageShowsMember(container), isTrue);
  });

  test('a private space that refuses the join stays not joined', () async {
    final repository = _FakeProfileRepository(isPrivate: true);
    final container = await openSpace(repository);

    final result = await joinGroupEventEnsuringGroupMembership(
      container: container,
      event: _event,
    );
    await pumpEventQueue();

    expect(result.isLeft(), isTrue);
    expect(repository.joinedEvents, isEmpty);
    expect(pageShowsMember(container), isFalse);
    expect(container.read(pendingJoinedGroupsProvider), isEmpty);
  });
}
