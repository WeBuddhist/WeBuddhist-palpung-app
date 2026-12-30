import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_providers.dart';
import 'package:flutter_pecha/core/di/core_providers.dart';
import 'package:flutter_pecha/features/library/data/datasource/library_remote_datasource.dart';
import 'package:flutter_pecha/features/library/data/models/library_recording.dart';
import 'package:flutter_pecha/features/library/data/offline/offline_library_datasource.dart';
import 'package:flutter_pecha/features/library/data/offline/offline_text_saver.dart';
import 'package:flutter_pecha/features/library/data/offline/offline_text_store.dart';
import 'package:flutter_pecha/features/library/data/repositories/library_repository.dart';
import 'package:flutter_pecha/features/library/presentation/providers/saved_text_revision_provider.dart';
import 'package:flutter_pecha/features/texts/data/repositories/texts_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final libraryRemoteDatasourceProvider = Provider<LibraryRemoteDatasource>((
  ref,
) {
  return LibraryRemoteDatasource(dio: ref.watch(libraryDioProvider));
});

/// Texts opened in the reader or fetched ahead for an event, kept whole on
/// the phone (issues #1376 and #1467).
final offlineTextStoreProvider = Provider<OfflineTextStore>((ref) {
  return OfflineTextStore();
});

/// Keeps each of those texts on the phone, in the background.
final offlineTextSaverProvider = Provider<OfflineTextSaver>((ref) {
  return OfflineTextSaver(
    remote: ref.watch(libraryRemoteDatasourceProvider),
    freshRemote: LibraryRemoteDatasource(
      dio: ref.watch(libraryDioProvider),
      fresh: true,
    ),
    store: ref.watch(offlineTextStoreProvider),
    onReplaced: (editionId) => ref.read(savedTextChangedProvider)(editionId),
  );
});

/// Call with an edition once the phone's copy of it is a newer version:
/// drops what was read of the old one, in memory and in saved pages, then
/// tells the readers showing it ([savedTextRevisionProvider]).
final savedTextChangedProvider = Provider<Future<void> Function(String)>((
  ref,
) {
  return (editionId) async {
    final textId = ref.read(offlineTextStoreProvider).entry(editionId)?.textId;
    final ids = {editionId, if (textId != null && textId.isNotEmpty) textId};
    ref.read(libraryRepositoryProvider).forgetTexts();
    // Pages saved from the version just replaced would mix old and new.
    await ref
        .read(screenCacheStoreProvider)
        .removeWhere(
          (key) => ids.any((id) => TextsRepository.isPageOf(key, id)),
        );
    for (final id in ids) {
      ref.read(savedTextRevisionProvider(id).notifier).state++;
    }
  };
});

/// One instance per app so text, edition and segment lookups stay memoized.
/// Kept texts are read from the phone; the rest from the network.
final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  return LibraryRepository(
    datasource: OfflineLibraryDatasource(
      dio: ref.watch(libraryDioProvider),
      store: ref.watch(offlineTextStoreProvider),
    ),
  );
});

/// Recordings of one chant (edition id), those that follow it first.
/// Memoized by the repository; dropped here once nothing listens.
final chantRecordingsProvider = FutureProvider.autoDispose
    .family<List<LibraryRecording>, String>((ref, editionId) {
      return ref.watch(libraryRepositoryProvider).getChantRecordings(editionId);
    });
