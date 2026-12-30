import 'dart:async';

import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _logger = AppLogger('RecentlyOpenedEvents');

/// The ids of the events the person opened, the latest first, kept on the
/// phone. Home orders its live events by it.
class RecentlyOpenedEvents extends Notifier<List<String>> {
  static const storageKey = 'recently_opened_events';
  static const _kept = 50;

  late Future<void> _loading;

  @override
  List<String> build() {
    _loading = _load(ref.watch(localStorageServiceProvider));
    return const [];
  }

  Future<void> _load(LocalStorageService storage) async {
    try {
      final stored = await storage.get<String>(storageKey);
      if (stored == null || stored.isEmpty) return;
      // One opened meanwhile is later than all of these.
      state = _latestFirst([...state, ...stored.split(',')]);
    } catch (e) {
      _logger.warning('Recently opened events not read: $e');
    }
  }

  /// [eventId] is open now.
  Future<void> opened(String eventId) async {
    state = _latestFirst([eventId, ...state]);
    // Not over those of earlier visits before they are read.
    await _loading;
    try {
      await ref
          .read(localStorageServiceProvider)
          .set<String>(storageKey, state.join(','));
    } catch (e) {
      _logger.warning('Recently opened events not kept: $e');
    }
  }

  static List<String> _latestFirst(List<String> ids) =>
      ids.toSet().take(_kept).toList();
}

final recentlyOpenedEventsProvider =
    NotifierProvider<RecentlyOpenedEvents, List<String>>(
      RecentlyOpenedEvents.new,
    );
