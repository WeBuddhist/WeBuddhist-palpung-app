import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';

/// What an event room's Text tab opens: today's chant.
class EventRoomText {
  const EventRoomText({
    required this.item,
    required this.context,
    this.languages = const [],
  });

  final PlanTextItem item;
  final NavigationContext context;

  /// Languages to look for other editions of the text the room is on, when
  /// none of the items is that very edition.
  final List<String> languages;

  /// The same day opened on another of its texts, or null when [index] is
  /// not one of them. [segmentId] defaults to the text's first verse.
  EventRoomText? at(int index, {String? segmentId}) {
    final items = context.planTextItems;
    if (items == null || index < 0 || index >= items.length) return null;
    return EventRoomText(
      item: items[index],
      // Built rather than copied: a copy cannot clear the verse to open at.
      context: NavigationContext(
        source: context.source,
        planId: context.planId,
        dayNumber: context.dayNumber,
        targetSegmentId: segmentId ?? items[index].firstSegmentId,
        planTextItems: items,
        currentTextIndex: index,
        dayAudioUrl: context.dayAudioUrl,
        eventId: context.eventId,
      ),
      languages: languages,
    );
  }
}

/// The languages a finished event's recordings can be watched in.
class EventRoomLanguages {
  const EventRoomLanguages({
    required this.selected,
    required this.available,
    required this.onChanged,
  });

  final String selected;
  final List<String> available;
  final ValueChanged<String> onChanged;
}

/// An event room's Plan tab: a plan's days and the selected day's tasks.
class EventRoomDay {
  const EventRoomDay({required this.controller, required this.builder});

  /// Hosts a task opened from the list, in the tab itself.
  final PlanEmbeddedController controller;

  /// The list. `openText` shows the Text tab, for a tap on today's chant.
  final Widget Function(BuildContext context, VoidCallback openText) builder;
}

/// Under the day strip on a day without tasks.
class EventRoomEmptyDay extends StatelessWidget {
  const EventRoomEmptyDay({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: Text(
          context.l10n.event_room_day_empty,
          strutStyle: context.tibetanStrutStyle(14),
          style: TextStyle(
            fontSize: 14,
            color:
                isDark ? AppColors.textTertiaryDark : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
