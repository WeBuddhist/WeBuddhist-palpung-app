import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_source.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_practice.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_subtasks_model.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_tasks_model.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_subtasks_dto.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_tasks_dto.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_room_day_text.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/fake_screen_cache_store.dart';
import '../../../reader/fakes/fake_local_storage.dart';

PlanTasksModel _chantTask(String id, String textId, {String title = 'Chant'}) =>
    PlanTasksModel(
      id: id,
      title: title,
      subtasks: [
        PlanSubtasksModel(
          id: '$id-s',
          contentType: 'SOURCE_REFERENCE',
          sourceTextId: textId,
          segmentIds: ['$textId-1'],
        ),
      ],
    );

PlanTasksModel _wordsTask(String id) => PlanTasksModel(
  id: id,
  title: 'Words',
  subtasks: [
    PlanSubtasksModel(id: '$id-s', contentType: 'TEXT', content: 'Welcome'),
  ],
);

PlanTasksModel _collectionTask(String id) => PlanTasksModel(
  id: id,
  title: 'Set',
  subtasks: [
    PlanSubtasksModel(
      id: '$id-s',
      contentType: 'GROUP_COLLECTION',
      referenceId: 'set-1',
    ),
  ],
);

/// Every call throws.
class _BrokenGroupRepository implements GroupProfileRepositoryInterface {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('broken');
}

/// Collections that load once [answer] is given.
class _SlowGroupRepository extends Fake
    implements GroupProfileRepositoryInterface {
  final answer = Completer<void>();

  @override
  ScreenCacheSource<GroupRecitationCollection> recitationCollectionDetailSource({
    required String collectionId,
  }) => ScreenCacheSource(
    store: FakeScreenCacheStore(),
    key: collectionId,
    fetchJson: () async {
      await answer.future;
      return {'id': collectionId};
    },
    fromJson:
        (_) => const GroupRecitationCollection(
          id: 'set-1',
          groupId: 'g1',
          name: 'Set',
          items: [],
        ),
    failureMessage: 'failed',
  );
}

/// A plan of the person's own, which counts while they are in the event.
class _OwnDay extends ConsumerStatefulWidget {
  const _OwnDay({required this.open, required this.joined});

  final PlanEmbeddedController open;
  final bool joined;

  @override
  ConsumerState<_OwnDay> createState() => _OwnDayState();
}

class _OwnDayState extends ConsumerState<_OwnDay> with EventRoomDayText {
  static UserTasksDto _task(String id, String type, String reference) =>
      UserTasksDto(
        id: id,
        title: id,
        estimatedTime: null,
        displayOrder: 1,
        isCompleted: false,
        subTasks: [
          UserSubtasksDto(
            id: '$id-s',
            isCompleted: false,
            contentType: type,
            content: '',
            sourceTextId: type == 'SOURCE_REFERENCE' ? reference : null,
            referenceId: type == 'SOURCE_REFERENCE' ? null : reference,
          ),
        ],
      );

  @override
  void didUpdateWidget(_OwnDay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.joined != widget.joined) {
      changeOpenTask(widget.open, counts: widget.joined);
    }
  }

  @override
  Widget build(BuildContext context) {
    takeOverOpenTask(
      widget.open,
      EventRoomDayTasks.ofUser(
        [
          _task('t', 'SOURCE_REFERENCE', 'tara'),
          _task('c', 'GROUP_COLLECTION', 'set-1'),
        ],
        audioUrl: null,
        withCompletion: widget.joined,
      ),
      dayNumber: 1,
    );
    return const SizedBox();
  }
}

class _Page extends ConsumerStatefulWidget {
  const _Page({required this.tasks});

  /// Null when the day is locked or failed.
  final List<PlanTasksModel>? tasks;

  @override
  ConsumerState<_Page> createState() => _PageState();
}

class _PageState extends ConsumerState<_Page> with EventRoomDayText {
  @override
  Widget build(BuildContext context) {
    final tasks = widget.tasks;
    prepareRoomText(
      tasks == null ? null : EventRoomDayTasks.ofPlan(tasks, audioUrl: null),
      settled: true,
      planId: 'p1',
      dayNumber: 1,
      planLanguage: 'en',
      eventId: 'e1',
    );
    return const SizedBox();
  }
}

Future<_PageState> _pump(
  WidgetTester tester,
  List<PlanTasksModel>? tasks,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
        groupProfileRepositoryProvider.overrideWithValue(
          _BrokenGroupRepository(),
        ),
      ],
      child: _Page(tasks: tasks),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  return tester.state<_PageState>(find.byType(_Page));
}

void main() {
  group('eventChantIndex', () {
    PlanTextItem item(String title, {String taskId = 't'}) =>
        PlanTextItem.sourceReference(
          textId: title,
          title: title,
          taskId: taskId,
        );

    test('a red dot in the title comes before the first text', () {
      expect(eventChantIndex([item('Refuge'), item('Tara 🔴')]), 1);
    });

    test('then a collection, then the first text', () {
      final items = [item('Refuge', taskId: 'a'), item('Set', taskId: 'b')];
      expect(eventChantIndex(items, collectionTaskIds: {'b'}), 1);
      expect(eventChantIndex(items), 0);
      expect(eventChantIndex(const []), -1);
    });
  });

  testWidgets('a day of several tasks opens its chant', (tester) async {
    final page = await _pump(tester, [
      _wordsTask('w'),
      _chantTask('c', 'tara'),
    ]);
    expect(page.roomTextLoading, isFalse);
    expect(page.roomText?.item.textId, 'tara');
    expect(page.roomTextTaskId, 'c');
    expect(page.roomText?.context.eventId, 'e1');
    expect(page.roomText?.context.isLiveRecitation, isTrue);
  });

  testWidgets('a day without a text has none', (tester) async {
    final page = await _pump(tester, [_wordsTask('w')]);
    expect(page.roomTextLoading, isFalse);
    expect(page.roomText, isNull);
  });

  testWidgets('a locked day has none', (tester) async {
    final page = await _pump(tester, null);
    expect(page.roomTextLoading, isFalse);
    expect(page.roomText, isNull);
  });

  testWidgets('a chant that fails to load does not hold the page back', (
    tester,
  ) async {
    final page = await _pump(tester, [_collectionTask('c')]);
    expect(page.roomTextLoading, isFalse);
    expect(page.roomText, isNull);
  });

  for (final leaves in [false, true]) {
    testWidgets('an open task '
        '${leaves ? 'left meanwhile counts nothing' : 'counts'} once what '
        'its page waited for has loaded', (tester) async {
      final repository = _SlowGroupRepository();
      final open = PlanEmbeddedController();
      addTearDown(open.dispose);
      final item = PlanTextItem.sourceReference(
        textId: 'tara',
        title: 't',
        taskId: 't',
      );
      unawaited(
        open.open<void>(
          item,
          NavigationContext(
            source: NavigationSource.plan,
            planId: 'p1',
            dayNumber: 1,
            planTextItems: [item],
            currentTextIndex: 0,
          ),
        ),
      );
      Future<void> pump({required bool joined}) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              groupProfileRepositoryProvider.overrideWithValue(repository),
            ],
            child: _OwnDay(open: open, joined: joined),
          ),
        );
        await tester.pump();
      }

      await pump(joined: true);
      expect(open.item!.subtaskIds, isEmpty);
      if (leaves) await pump(joined: false);
      repository.answer.complete();
      await tester.pump();
      await tester.pump();
      expect(open.item!.subtaskIds, leaves ? isEmpty : ['t-s']);
    });
  }
}
