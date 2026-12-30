import 'dart:convert';

import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/storage/preferences_service.dart';
import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _logger = AppLogger('BlockedPeople');

/// Whether Report and Block show (`BRAND_FEATURE_COMMENT_SAFETY`).
final commentSafetyEnabledProvider = Provider<bool>(
  (ref) => Brand.featureCommentSafety,
);

/// Names a comment's author. Post comments carry only an email and verse
/// comments only a user ID, so someone is blocked in each place separately.
String? authorKey({String? userId, String? email}) {
  final id = userId?.trim() ?? '';
  if (id.isNotEmpty) return 'id:$id';
  final address = email?.trim().toLowerCase() ?? '';
  return address.isEmpty ? null : 'email:$address';
}

/// The people this member blocked, name by [authorKey]. Kept on this phone,
/// for each account apart: the backend has no blocking.
class BlockedPeopleNotifier extends StateNotifier<Map<String, String>> {
  BlockedPeopleNotifier(this._storage, this._storageKey) : super(const {}) {
    _loaded = _load();
  }

  final SharedPreferencesService _storage;
  final String _storageKey;
  late final Future<void> _loaded;

  Future<void> _load() async {
    try {
      final stored = await _storage.get<String>(_storageKey);
      if (stored == null || !mounted) return;
      state = {
        ...(jsonDecode(stored) as Map<String, dynamic>).cast<String, String>(),
        ...state,
      };
    } catch (e) {
      _logger.warning('Could not read the blocked people: $e');
    }
  }

  Future<void> block(String key, String name) =>
      _change((people) => people[key] = name);

  Future<void> unblock(String key) => _change((people) => people.remove(key));

  Future<void> _change(void Function(Map<String, String> people) edit) async {
    // Changing before the stored list is read would write over it.
    await _loaded;
    if (!mounted) return;
    final people = {...state};
    edit(people);
    state = people;
    await _storage.set<String>(_storageKey, jsonEncode(people));
  }
}

final blockedPeopleProvider =
    StateNotifierProvider<BlockedPeopleNotifier, Map<String, String>>((ref) {
      final userId = ref.watch(userProvider.select((s) => s.user?.id)) ?? '';
      return BlockedPeopleNotifier(
        SharedPreferencesService.instance,
        'blocked_people_$userId',
      );
    });

/// Whose comments to leave out: nobody's while the feature is off.
final hiddenAuthorsProvider = Provider<Map<String, String>>(
  (ref) =>
      ref.watch(commentSafetyEnabledProvider)
          ? ref.watch(blockedPeopleProvider)
          : const {},
);

/// [items] without those by blocked people, and without the replies under
/// them.
List<T> withoutBlocked<T>(
  List<T> items, {
  required Map<String, String> blocked,
  required String Function(T) idOf,
  required String? Function(T) parentIdOf,
  required String? Function(T) authorOf,
}) {
  if (blocked.isEmpty) return items;
  final hidden = {
    for (final item in items)
      if (blocked.containsKey(authorOf(item))) idOf(item),
  };
  if (hidden.isEmpty) return items;
  // A reply can come before what it answers.
  for (var grew = true; grew;) {
    grew = false;
    for (final item in items) {
      if (hidden.contains(parentIdOf(item)) && hidden.add(idOf(item))) {
        grew = true;
      }
    }
  }
  return [
    for (final item in items)
      if (!hidden.contains(idOf(item))) item,
  ];
}
