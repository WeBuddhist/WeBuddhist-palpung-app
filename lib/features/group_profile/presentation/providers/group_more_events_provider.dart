import 'dart:math' as math;

import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_events_page.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

/// A space's events after the first page, which [groupEventsProvider] keeps
/// and stores: older ended ones, loaded as the reader scrolls.
class GroupMoreEventsState {
  const GroupMoreEventsState({
    this.events = const [],
    this.isLoading = false,
    this.hasMore = false,
    this.hasFailed = false,
  });

  final List<GroupEvent> events;
  final bool isLoading;
  final bool hasMore;

  /// The last page did not load; [GroupMoreEventsNotifier.retry] asks again.
  final bool hasFailed;
}

typedef GroupMoreEventsFetch =
    Future<Either<Failure, GroupEventsPage>> Function(int skip, int limit);

class GroupMoreEventsNotifier extends StateNotifier<GroupMoreEventsState> {
  GroupMoreEventsNotifier(this._fetch) : super(const GroupMoreEventsState());

  final GroupMoreEventsFetch _fetch;

  static const _pageSize = 20;

  /// The backend's largest page.
  static const _maxPageSize = 100;

  int _firstPageLength = 0;
  int _generation = 0;

  /// A new first page can push events over to the next one, so what was
  /// loaded after the old one is read again. It stays on screen meanwhile.
  void setFirstPage(GroupEventsPage page) {
    _generation++;
    _firstPageLength = page.events.length;
    final loaded = state.events;
    if (loaded.isEmpty || !page.hasMore) {
      state = GroupMoreEventsState(hasMore: page.hasMore);
      return;
    }
    _load(shown: loaded, kept: const [], count: loaded.length);
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.hasFailed || !state.hasMore) return;
    await _load(shown: state.events, kept: state.events, count: _pageSize);
  }

  Future<void> retry() async {
    if (!state.hasFailed) return;
    await _load(shown: state.events, kept: state.events, count: _pageSize);
  }

  /// Reads the [count] events after [kept] and adds them, over several
  /// requests when they are more than the backend's page. [shown] stays on
  /// screen until then.
  Future<void> _load({
    required List<GroupEvent> shown,
    required List<GroupEvent> kept,
    required int count,
  }) async {
    final generation = _generation;
    state = GroupMoreEventsState(events: shown, isLoading: true, hasMore: true);
    final events = [...kept];
    final wanted = kept.length + count;
    var hasMore = true;
    var hasFailed = false;
    while (hasMore && !hasFailed && events.length < wanted) {
      final result = await _fetch(
        _firstPageLength + events.length,
        math.min(wanted - events.length, _maxPageSize),
      );
      if (!mounted || generation != _generation) return;
      result.fold((_) => hasFailed = true, (page) {
        events.addAll(page.events);
        // An empty page ends the list, whatever the total says.
        hasMore = page.hasMore && page.events.isNotEmpty;
      });
    }
    state = GroupMoreEventsState(
      events: events,
      hasMore: hasMore,
      hasFailed: hasFailed,
    );
  }
}

final groupMoreEventsProvider = StateNotifierProvider.autoDispose
    .family<GroupMoreEventsNotifier, GroupMoreEventsState, String>((
      ref,
      groupId,
    ) {
      final notifier = GroupMoreEventsNotifier(
        (skip, limit) => ref
            .read(groupProfileRepositoryProvider)
            .getMoreGroupEvents(
              groupId,
              language: ref.read(contentLanguageProvider),
              skip: skip,
              limit: limit,
            ),
      );
      ref.listen(groupEventsProvider(groupId), (_, next) {
        if (next.isLoading) return;
        next.valueOrNull?.fold((_) {}, notifier.setFirstPage);
      }, fireImmediately: true);
      return notifier;
    });
