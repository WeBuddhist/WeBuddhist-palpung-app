import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_notifier.dart';
import 'package:flutter_pecha/features/group_profile/domain/repositories/group_profile_repository.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_days_model.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_subtasks_model.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_tasks_model.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plan_days_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_room_day_text.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' hide State;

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

class _Page extends ConsumerStatefulWidget {
  const _Page({required this.tasks, required this.totalDays});

  /// Null when the day is locked or failed.
  final List<PlanTasksModel>? tasks;
  final int totalDays;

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
      totalDays: widget.totalDays,
      planLanguage: 'en',
      eventId: 'e1',
    );
    return const SizedBox();
  }
}

Future<_PageState> _pump(
  WidgetTester tester,
  List<PlanTasksModel>? tasks, {
  Map<int, List<PlanTasksModel>> others = const {},
  Map<int, List<PlanVideoModel>> videos = const {},
  int? totalDays,
  List<int>? asked,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
        groupProfileRepositoryProvider.overrideWithValue(
          _BrokenGroupRepository(),
        ),
        planDayContentFutureProvider.overrideWith(
          () => AutoDisposeScreenCacheFamilyNotifier((ref, params, bind) async {
            asked?.add(params.dayNumber);
            final day = others[params.dayNumber];
            return day == null
                ? const Left(NetworkFailure('test'))
                : Right(
                  PlanDaysModel(
                    id: 'd${params.dayNumber}',
                    dayNumber: params.dayNumber,
                    tasks: day,
                    videos: videos[params.dayNumber] ?? const [],
                  ),
                );
          }),
        ),
      ],
      child: _Page(tasks: tasks, totalDays: totalDays ?? others.length + 1),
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

  testWidgets('a day of several tasks opens its chant and shows its days', (
    tester,
  ) async {
    final page = await _pump(tester, [
      _wordsTask('w'),
      _chantTask('c', 'tara'),
    ], totalDays: 5);
    expect(page.roomTextLoading, isFalse);
    expect(page.roomText?.item.textId, 'tara');
    expect(page.roomTextTaskId, 'c');
    expect(page.roomText?.context.eventId, 'e1');
    expect(page.roomText?.context.isLiveRecitation, isTrue);
    expect(page.roomShowsDays, isTrue);
  });

  testWidgets('a day without a text has none', (tester) async {
    final page = await _pump(tester, [_wordsTask('w')], totalDays: 1);
    expect(page.roomTextLoading, isFalse);
    expect(page.roomText, isNull);
    expect(page.roomShowsDays, isTrue);
  });

  testWidgets('a locked day has none and still shows its days', (tester) async {
    final page = await _pump(tester, null, totalDays: 3);
    expect(page.roomTextLoading, isFalse);
    expect(page.roomText, isNull);
    expect(page.roomShowsDays, isTrue);
  });

  testWidgets('a chant that fails to load does not hold the page back', (
    tester,
  ) async {
    final page = await _pump(tester, [_collectionTask('c')], totalDays: 3);
    expect(page.roomTextLoading, isFalse);
    expect(page.roomText, isNull);
    expect(page.roomShowsDays, isTrue);
  });

  testWidgets('the same chant every day needs no list of days', (tester) async {
    final page = await _pump(
      tester,
      [_chantTask('c1', 'tara')],
      others: {
        2: [_chantTask('c2', 'tara')],
        3: [_chantTask('c3', 'tara')],
      },
    );
    expect(page.roomShowsDays, isFalse);
  });

  testWidgets('recordings on another day bring the days back', (tester) async {
    final page = await _pump(
      tester,
      [_chantTask('c1', 'tara')],
      others: {
        2: [_chantTask('c2', 'tara')],
        3: [_chantTask('c3', 'tara')],
      },
      videos: {
        3: [
          PlanVideoModel(
            id: 'v3',
            url: 'https://youtu.be/BNDTusn8TO8',
            videoId: 'BNDTusn8TO8',
            displayOrder: 0,
          ),
        ],
      },
    );
    expect(page.roomShowsDays, isTrue);
  });

  testWidgets('one day that differs brings the days back, asking no further', (
    tester,
  ) async {
    final asked = <int>[];
    final page = await _pump(
      tester,
      [_chantTask('c1', 'tara')],
      others: {
        2: [_chantTask('c2', 'manjushri')],
        3: [_chantTask('c3', 'tara')],
      },
      asked: asked,
    );
    expect(page.roomShowsDays, isTrue);
    expect(asked, [2]);
  });

  testWidgets('a day that cannot be read brings the days back', (tester) async {
    final page = await _pump(tester, [_chantTask('c1', 'tara')], totalDays: 2);
    expect(page.roomShowsDays, isTrue);
  });
}
