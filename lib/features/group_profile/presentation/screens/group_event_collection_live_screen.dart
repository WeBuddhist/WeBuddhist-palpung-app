import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';

/// The room of an event without a plan: its recitation collection, if it has
/// one, and its stream. There are no days to show, so finishing the text
/// leaves the page.
class GroupEventCollectionLiveScreen extends StatelessWidget {
  const GroupEventCollectionLiveScreen({
    super.key,
    required this.event,
    required this.online,
    this.navigationContext,
    this.readOnly = false,
    this.joined = false,
    this.initialTab,
    this.onLeft,
  });

  final GroupEvent event;

  /// Followed online: the room starts with the video.
  final bool online;

  /// Opens on the collection item the reader starts with; null for an event
  /// with a stream and nothing to read.
  final NavigationContext? navigationContext;

  /// See [EventRoom.readOnly] and [EventRoom.joined].
  final bool readOnly;
  final bool joined;
  final EventRoomTab? initialTab;

  /// See [EventRoom.onLeft].
  final VoidCallback? onLeft;

  @override
  Widget build(BuildContext context) {
    final navigationContext = this.navigationContext;
    final item = navigationContext?.currentItem;
    return EventRoom(
      eventId: event.id,
      title: event.title,
      event: event,
      online: online,
      readOnly: readOnly,
      joined: joined,
      initialTab: initialTab,
      onLeft: onLeft,
      cover: ResponsiveCoverImage(image: event.image, fit: BoxFit.cover),
      replaysOf:
          (latest, liveVideoIds) => _replays(latest ?? event, liveVideoIds),
      text:
          navigationContext == null || item == null
              ? null
              : EventRoomText(item: item, context: navigationContext),
    );
  }

  /// A collection has no days, so its recordings are the event's own
  /// YouTube links, minus the streams that are live right now.
  static List<EventReplay> _replays(
    GroupEvent event,
    Iterable<String> liveVideoIds,
  ) => EventReplays.of(
    [
      for (final link in event.youtube)
        if (link.url.trim().isNotEmpty)
          PlanVideoModel(
            id: link.id,
            url: link.url.trim(),
            videoId: '',
            title: link.label,
            displayOrder: link.displayOrder,
          ),
    ],
    dayNumber: 1,
    excludeVideoIds: liveVideoIds,
  );
}
