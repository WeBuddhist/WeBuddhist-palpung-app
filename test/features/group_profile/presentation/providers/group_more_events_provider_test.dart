import 'dart:async';

import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_events_page.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_more_events_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

/// The space's events on the server, newest first.
class _Server {
  _Server(int count) {
    ids = [for (var i = count; i > 0; i--) 'e$i'];
  }

  late List<String> ids;
  bool isDown = false;
  Completer<void>? gate;
  final requests = <(int, int)>[];

  GroupEventsPage page(int skip, int limit) => GroupEventsPage(
    events: [
      for (final id in ids.skip(skip).take(limit))
        GroupEvent(id: id, groupId: 'g1'),
    ],
    total: ids.length,
    skip: skip,
    limit: limit,
  );

  Future<Either<Failure, GroupEventsPage>> fetch(int skip, int limit) async {
    requests.add((skip, limit));
    final answer = page(skip, limit);
    await gate?.future;
    return isDown ? const Left(NetworkFailure('down')) : Right(answer);
  }
}

void main() {
  late _Server server;
  late GroupMoreEventsNotifier notifier;

  void start(int count) {
    server = _Server(count);
    notifier = GroupMoreEventsNotifier(server.fetch);
    addTearDown(notifier.dispose);
    notifier.setFirstPage(server.page(0, 20));
  }

  // The state as a list would read it.
  GroupMoreEventsState state() => notifier.state;
  List<String> ids() => [for (final event in state().events) event.id];

  test('one page: nothing more to ask for', () async {
    start(20);
    expect(state().hasMore, isFalse);
    await notifier.loadMore();
    expect(server.requests, isEmpty);
  });

  test('pages follow the first, to the last event', () async {
    start(45);
    await notifier.loadMore();
    expect(ids(), server.ids.sublist(20, 40));
    expect(state().hasMore, isTrue);

    await notifier.loadMore();
    expect(ids(), server.ids.sublist(20));
    expect(state().hasMore, isFalse);

    await notifier.loadMore();
    expect(server.requests, [(20, 20), (40, 20)]);
  });

  test('one request at a time', () async {
    start(60);
    server.gate = Completer();
    final first = notifier.loadMore();
    await notifier.loadMore();
    expect(state().isLoading, isTrue);
    server.gate!.complete();
    await first;
    expect(server.requests, hasLength(1));
  });

  test('a failed page keeps the rest and waits for Retry', () async {
    start(60);
    await notifier.loadMore();
    server.isDown = true;
    await notifier.loadMore();
    expect(state().hasFailed, isTrue);
    expect(ids(), hasLength(20));

    // Scrolling on does not ask over and over.
    await notifier.loadMore();
    expect(server.requests, hasLength(2));

    server.isDown = false;
    await notifier.retry();
    expect(state().hasFailed, isFalse);
    expect(ids(), server.ids.sublist(20));
  });

  test('a new first page leaves no gap after it', () async {
    start(45);
    await notifier.loadMore();
    final before = ids();

    server.ids = ['new', ...server.ids];
    server.gate = Completer();
    notifier.setFirstPage(server.page(0, 20));
    expect(ids(), before, reason: 'the list does not shrink under the reader');
    server.gate!.complete();
    await pumpEventQueue();
    expect(ids(), server.ids.sublist(20, 40));
    expect(state().hasMore, isTrue);
  });

  test('a page asked for before the first one changed is dropped', () async {
    start(45);
    server.gate = Completer();
    final stale = notifier.loadMore();
    server.ids = ['new', ...server.ids];
    notifier.setFirstPage(server.page(0, 20));
    server.gate!.complete();
    await stale;
    expect(ids(), isEmpty);
    expect(state().isLoading, isFalse);

    await notifier.loadMore();
    expect(ids(), server.ids.sublist(20, 40));
  });

  test('a list that now fits on one page drops the rest', () async {
    start(45);
    await notifier.loadMore();
    server.ids = server.ids.take(10).toList();
    notifier.setFirstPage(server.page(0, 20));
    expect(ids(), isEmpty);
    expect(state().hasMore, isFalse);
  });

  test('an empty page ends the list, whatever the total says', () async {
    server = _Server(20);
    notifier = GroupMoreEventsNotifier(server.fetch);
    addTearDown(notifier.dispose);
    notifier.setFirstPage(
      GroupEventsPage(events: server.page(0, 20).events, total: 99),
    );
    await notifier.loadMore();
    expect(state().hasMore, isFalse);
  });
}
