import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room_parts.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_settings_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Index of the plan item for [liveTextId].
///
/// An exact text id wins. Otherwise the first source text whose id is in
/// [editionIds] — other editions of the same work, such as the English text
/// of a Tibetan recitation.
int planItemIndexForLiveEditions({
  required List<PlanTextItem> items,
  required String liveTextId,
  Set<String> editionIds = const {},
}) {
  if (liveTextId.isEmpty) return -1;
  final exact = items.indexWhere((item) => item.hasSourceText(liveTextId));
  if (exact >= 0) return exact;
  if (editionIds.isEmpty) return -1;
  return items.indexWhere(
    (item) => item.sources.any((s) => editionIds.contains(s.textId)),
  );
}

/// Editions of [liveTextId] in [languages], from the library version list.
Future<Set<String>> liveTextEditionIds(
  WidgetRef ref,
  String liveTextId,
  List<String> languages,
) async {
  final ids = <String>{};
  final seen = <String>{};
  for (final language in languages) {
    final code = language.trim();
    if (code.isEmpty || !seen.add(code)) continue;
    try {
      final versions = await ref.read(
        readerVersionsProvider(
          ReaderLanguageQuery(textId: liveTextId, language: code),
        ).future,
      );
      for (final version in versions) {
        if (version.id.isNotEmpty) ids.add(version.id);
      }
    } catch (_) {}
  }
  return ids;
}

/// The plan item live tracking is on. The live segment is used when the
/// plan item is that same edition; another language keeps the task's own
/// first segment and live follow aligns the verse. [contextAt] opens the
/// day on one of [items].
///
/// When the live text is not in this day (another day's text, or a flexible
/// plan whose day differs from the event's), it is the text on its own, still
/// following the live recitation, without the day's sequence.
Future<EventRoomText> liveTrackedPlanText({
  required WidgetRef ref,
  required List<PlanTextItem> items,
  required String liveTextId,
  required String? liveSegmentId,
  required String? eventId,
  required List<String> languages,
  required NavigationContext Function(int index, String? segmentId) contextAt,
}) async {
  final liveSegment = liveSegmentId != null && liveSegmentId.isNotEmpty
      ? liveSegmentId
      : null;
  var index = planItemIndexForLiveEditions(
    items: items,
    liveTextId: liveTextId,
  );
  if (index < 0) {
    index = planItemIndexForLiveEditions(
      items: items,
      liveTextId: liveTextId,
      editionIds: await liveTextEditionIds(ref, liveTextId, languages),
    );
  }
  if (index < 0) {
    return EventRoomText(
      item: PlanTextItem.sourceReference(textId: liveTextId, title: ''),
      context: NavigationContext(
        source: NavigationSource.normal,
        targetSegmentId: liveSegment,
        eventId: eventId,
      ),
      languages: languages,
    );
  }
  final target = items[index];
  return EventRoomText(
    item: target,
    context: contextAt(
      index,
      target.textId == liveTextId && liveSegment != null
          ? liveSegment
          : target.firstSegmentId,
    ),
    languages: languages,
  );
}
