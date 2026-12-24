import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room_parts.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_tasks_model.dart';
import 'package:flutter_pecha/features/plans/data/models/user/user_tasks_dto.dart';
import 'package:flutter_pecha/features/plans/domain/subtask_navigation.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/plan_days_providers.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/live_tracked_plan_text.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/plan_group_collections.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _logger = AppLogger('EventRoomDayText');

/// A plan day as [EventRoomDayText] needs it, from either plan model.
class EventRoomDayTasks {
  EventRoomDayTasks.ofUser(
    List<UserTasksDto> tasks, {
    required this.audioUrl,
    required bool withCompletion,
  }) : collectionIds = PlanSubtaskNavigation.groupCollectionIdsForUserTasks(
         tasks,
       ),
       collectionTaskIds = {
         for (final task in tasks)
           if (task.subTasks.any((s) => s.groupCollectionId != null)) task.id,
       },
       contents = [
         for (final task in tasks)
           [
             for (final s in task.subTasks)
               _content(
                 type: s.contentType,
                 referenceId: s.groupCollectionId ?? s.groupAccumulationId,
                 textId: s.sourceTextId,
                 segmentIds: s.segmentIds,
                 content: s.content,
               ),
           ].join('\n'),
       ],
       itemsOf =
           ((collections) => PlanSubtaskNavigation.fromUserTasks(
             tasks,
             withCompletion: withCompletion,
             collections: collections,
           ));

  EventRoomDayTasks.ofPlan(List<PlanTasksModel> tasks, {required this.audioUrl})
    : collectionIds = PlanSubtaskNavigation.groupCollectionIdsForPlanTasks(
        tasks,
      ),
      collectionTaskIds = {
        for (final task in tasks)
          if (task.subtasks.any((s) => s.groupCollectionId != null)) task.id,
      },
      contents = [
        for (final task in tasks)
          [
            for (final s in task.subtasks)
              _content(
                type: s.contentType,
                referenceId: s.groupCollectionId ?? s.groupAccumulationId,
                textId: s.sourceTextId,
                segmentIds: s.segmentIds,
                content: s.content,
              ),
          ].join('\n'),
      ],
      itemsOf =
          ((collections) => PlanSubtaskNavigation.fromPlanTasks(
            tasks,
            collections: collections,
          ));

  final String? audioUrl;
  final Set<String> collectionIds;
  final Set<String> collectionTaskIds;

  /// What each task holds, to tell whether two days are the same.
  final List<String> contents;
  final List<PlanTextItem> Function(PlanGroupCollections collections) itemsOf;

  static String _content({
    required String type,
    required String? referenceId,
    required String? textId,
    required List<String>? segmentIds,
    required String? content,
  }) => [
    type.trim().toUpperCase(),
    // A text or a collection is what it points at; its copy of the words,
    // if any, may differ by day.
    if (referenceId != null)
      referenceId
    else if (textId != null && textId.isNotEmpty) ...[
      textId,
      ...?segmentIds,
    ] else
      content ?? '',
  ].join('|');
}

/// The item the event chants, among a day's [items]: the one marked live in
/// Studio, else marked with a red dot in its title, else a collection (the
/// way events carry their prayers), else the first text.
int eventChantIndex(
  List<PlanTextItem> items, {
  Set<String> collectionTaskIds = const {},
}) {
  final rules = <bool Function(PlanTextItem)>[
    (item) => item.isLive,
    (item) => item.title.contains('🔴'),
    (item) => collectionTaskIds.contains(item.taskId),
    (_) => true,
  ];
  for (final rule in rules) {
    final index = items.indexWhere(rule);
    if (index >= 0) return index;
  }
  return -1;
}

/// Finds today's chant for a plan page inside an event, and whether its days
/// have anything else to show.
mixin EventRoomDayText<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  /// Today's chant once found; null while loading, or when there is none.
  EventRoomText? roomText;

  /// True until the day is known to have a chant or not.
  bool roomTextLoading = true;

  /// False while every day is, or may be, only the same one chant: a list
  /// of days would add nothing to the text itself.
  bool roomShowsDays = true;

  /// The task [roomText] opens, for a tap on it in the day's list.
  String? get roomTextTaskId => roomText?.item.taskId;

  bool _started = false;

  /// Longer plans are not looked through; their days simply show.
  static const _maxDaysCompared = 31;

  /// Called once it is certain that the days are not shown, so the chant can
  /// be marked done here: there is no list to tick it in.
  void onRoomDaysHidden(EventRoomText text) {}

  /// Call from build with the day the room opened on: null [day] while it
  /// loads, or, with [settled], when it is locked or failed.
  void prepareRoomText(
    EventRoomDayTasks? day, {
    required bool settled,
    required String planId,
    required int dayNumber,
    required int totalDays,
    required String planLanguage,
    required String? eventId,
    String? liveTextId,
    String? liveSegmentId,
  }) {
    if (_started) return;
    if (day == null) {
      roomTextLoading = !settled;
      return;
    }
    _started = true;
    roomTextLoading = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      EventRoomText? text;
      try {
        final collections = await loadPlanGroupCollections(
          ref,
          day.collectionIds,
        );
        if (!mounted) return;
        final all = day.itemsOf(collections);
        final items = [
          for (final item in all)
            if (item.isSourceReference) item,
        ];
        text = await _textOf(
          items,
          collectionTaskIds: day.collectionTaskIds,
          planId: planId,
          dayNumber: dayNumber,
          dayAudioUrl: day.audioUrl,
          eventId: eventId,
          languages: [ref.read(contentLanguageProvider), planLanguage],
          liveTextId: liveTextId,
          liveSegmentId: liveSegmentId,
        );
      } catch (e, st) {
        // The page goes on without the text: its tabs wait for this.
        _logger.error('Could not find the chant of day $dayNumber', e, st);
      }
      if (!mounted) return;
      final onlyChant =
          text != null &&
          day.contents.length == 1 &&
          text.item.taskId != null &&
          totalDays <= _maxDaysCompared;
      setState(() {
        roomText = text;
        roomTextLoading = false;
        roomShowsDays = !onlyChant;
      });
      if (!onlyChant) return;
      final same = await _everyDayHolds(
        day.contents.single,
        planId: planId,
        from: dayNumber,
        totalDays: totalDays,
      );
      if (!mounted) return;
      if (same) {
        onRoomDaysHidden(text);
      } else {
        setState(() => roomShowsDays = true);
      }
    });
  }

  Future<EventRoomText?> _textOf(
    List<PlanTextItem> items, {
    required Set<String> collectionTaskIds,
    required String planId,
    required int dayNumber,
    required String? dayAudioUrl,
    required String? eventId,
    required List<String> languages,
    required String? liveTextId,
    required String? liveSegmentId,
  }) async {
    NavigationContext contextAt(int index, String? segmentId) =>
        NavigationContext(
          source: NavigationSource.plan,
          planId: planId,
          dayNumber: dayNumber,
          targetSegmentId: segmentId,
          planTextItems: items,
          currentTextIndex: index,
          dayAudioUrl: dayAudioUrl,
          eventId: eventId,
        );

    if (liveTextId != null && liveTextId.isNotEmpty) {
      return liveTrackedPlanText(
        ref: ref,
        items: items,
        liveTextId: liveTextId,
        liveSegmentId: liveSegmentId,
        eventId: eventId,
        languages: languages,
        contextAt: contextAt,
      );
    }
    final index = eventChantIndex(items, collectionTaskIds: collectionTaskIds);
    if (index < 0) return null;
    return EventRoomText(
      item: items[index],
      context: contextAt(index, items[index].firstSegmentId),
      languages: languages,
    );
  }

  /// Whether every other day holds [content] and nothing else. Looks at one
  /// day at a time and stops at the first that differs or cannot be read.
  Future<bool> _everyDayHolds(
    String content, {
    required String planId,
    required int from,
    required int totalDays,
  }) async {
    for (var offset = 1; offset < totalDays; offset++) {
      final number = (from - 1 + offset) % totalDays + 1;
      final request = ref.listenManual(
        planDayContentFutureProvider(
          PlanDaysParams(planId: planId, dayNumber: number),
        ).future,
        (_, _) {},
      );
      try {
        final day = (await request.read()).fold((_) => null, (day) => day);
        final tasks = day?.tasks;
        if (!mounted || tasks == null) return false;
        final contents =
            EventRoomDayTasks.ofPlan(tasks, audioUrl: null).contents;
        if (contents.length != 1 || contents.single != content) return false;
      } catch (_) {
        return false;
      } finally {
        request.close();
      }
    }
    return true;
  }
}
