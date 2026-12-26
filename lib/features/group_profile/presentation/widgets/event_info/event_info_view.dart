import 'package:flutter/material.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What an event is: its title over the tabs About and "70 participants".
/// Fills the height it is given and scrolls as one, so it is a page's body
/// as well as the content of [showEventInfoSheet].
class EventInfoView extends ConsumerStatefulWidget {
  const EventInfoView({
    super.key,
    required this.eventId,
    this.event,
    this.replays = const [],
    this.selectedReplay,
    this.onReplay,
    this.onLeft,
    this.header,
    this.scrollController,
  });

  final String eventId;

  /// The event as already known, shown until its detail has loaded.
  final GroupEvent? event;

  /// The recordings of the room it opened from, listed under Videos when
  /// [onReplay] can play them there.
  final List<EventReplay> replays;

  /// The one of [replays] that is playing.
  final EventReplay? selectedReplay;
  final ValueChanged<EventReplay>? onReplay;

  /// Runs once the person has left the event.
  final VoidCallback? onLeft;

  /// Above the title, and scrolling away with the content: a page's cover.
  final Widget? header;

  /// The sheet's own, when in one.
  final ScrollController? scrollController;

  @override
  ConsumerState<EventInfoView> createState() => _EventInfoViewState();
}

class _EventInfoViewState extends ConsumerState<EventInfoView> {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// [EventInfoView] in a sheet over the event, which plays on under it.
/// Picking a recording, or leaving the event, closes the sheet first.
Future<void> showEventInfoSheet(
  BuildContext context, {
  required String eventId,
  GroupEvent? event,
  List<EventReplay> replays = const [],
  EventReplay? selectedReplay,
  ValueChanged<EventReplay>? onReplay,
  VoidCallback? onLeft,
}) async {}
