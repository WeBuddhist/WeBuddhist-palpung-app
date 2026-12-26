import 'dart:async';

import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _logger = AppLogger('EventLastView');

/// How the person last chose to follow each event (text, video or audio),
/// kept on the phone: Continue opens the event that way.
class EventLastView {
  EventLastView(this._storage);

  final LocalStorageService _storage;
  final Map<String, GroupEventMode> _known = {};

  static String _key(String eventId) => 'event_last_view:$eventId';

  /// Reads the choice for [eventId], for [of] to have it when the event
  /// opens. A failed read counts as none.
  Future<void> load(String eventId) async {
    if (_known.containsKey(eventId)) return;
    try {
      final name = await _storage.get<String>(_key(eventId));
      final mode = GroupEventMode.values.asNameMap()[name];
      if (mode != null) _known.putIfAbsent(eventId, () => mode);
    } catch (e) {
      _logger.warning('Last view of $eventId not read: $e');
    }
  }

  /// The choice for [eventId], or null when none was made or [load] has not
  /// read it.
  GroupEventMode? of(String eventId) => _known[eventId];

  void save(String eventId, GroupEventMode mode) {
    _known[eventId] = mode;
    unawaited(_storage.set<String>(_key(eventId), mode.name));
  }

  void forget(String eventId) {
    _known.remove(eventId);
    unawaited(_storage.remove(_key(eventId)));
  }
}

final eventLastViewProvider = Provider<EventLastView>(
  (ref) => EventLastView(ref.watch(localStorageServiceProvider)),
);

/// What an event opens on: [last], what the person last chose, or else the
/// text, and the video for someone joined [online].
///
/// Until it has begun there is nothing to follow yet: the countdown shows in
/// the video's place over the prayer requests, or the text where the event
/// has no video or no requests. Someone who has not [joined] has no requests,
/// and gets the countdown over the text.
GroupEventMode eventStartMode({
  required GroupEvent? event,
  required bool online,
  required GroupEventMode? last,
  required DateTime now,
  bool joined = true,
}) {
  if (last != null) return last;
  final start = event?.startDate;
  if (event != null && start != null && now.isBefore(start)) {
    final streams = isGroupEventHybrid(event) || isGroupEventOnline(event);
    // Someone who has not joined sees first when it starts.
    return streams &&
            (!joined || event.chatEnabled && Brand.featurePrayerRequests)
        ? GroupEventMode.video
        : GroupEventMode.text;
  }
  return online ? GroupEventMode.video : GroupEventMode.text;
}
