import 'dart:async';

import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_practice.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_whole_text_provider.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Fetches ahead every text of every one of [event]'s chant collections,
/// whole, as its reader reads them: the reader then opens from memory, and
/// the room moving between texts needs no network. Best effort: what is
/// missing is fetched when the reader opens.
///
/// Takes the container, not a ref: it goes on after the page that joined the
/// event is gone.
Future<void> fetchEventCollectionsAhead(
  ProviderContainer container,
  GroupEvent event,
) async {
  if (!readerLiveWholeCollection) return;
  final auth = container.read(authProvider);
  if (auth.isGuest || !auth.isLoggedIn) return;
  final List<GroupRecitationCollection> collections;
  try {
    (:collections, missing: _) = await loadEventCollections(container, event);
  } catch (_) {
    // Fetched when the reader opens instead.
    return;
  }
  await container.read(readerWholeTextDownloadsProvider).prefetchCollection([
    for (final collection in collections)
      for (final item in collection.items)
        (textId: item.textId, language: item.language),
  ]);
}

/// [event]'s chant collections, in order, but those that have no text or do
/// not load. `missing` says that some did not load and may the next time: not
/// one that is gone, or not for this person.
Future<({List<GroupRecitationCollection> collections, bool missing})>
loadEventCollections(
  ProviderContainer container,
  GroupEvent event,
) async {
  var missing = false;
  final loaded = await Future.wait([
    for (final collectionId in event.practiceCollectionIds)
      () async {
        // The detail provider is autoDispose; hold it while it loads.
        final detail = container.listen(
          groupRecitationCollectionDetailProvider(
            GroupRecitationCollectionKey(
              groupId: event.groupId,
              collectionId: collectionId,
            ),
          ).future,
          (_, _) {},
        );
        try {
          final either = await detail.read();
          return either.fold((failure) {
            final refused =
                failure is NotFoundFailure || failure is AuthorizationFailure;
            if (!refused) missing = true;
            return null;
          }, (collection) => collection);
        } catch (_) {
          missing = true;
          return null;
        } finally {
          detail.close();
        }
      }(),
  ]);
  final collections = [
    for (final collection in loaded)
      if (collection != null && collection.items.isNotEmpty) collection,
  ];
  return (collections: collections, missing: missing);
}
