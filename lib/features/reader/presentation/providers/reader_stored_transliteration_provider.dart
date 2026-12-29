import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/features/library/data/models/library_edition.dart';
import 'package:flutter_pecha/features/library/data/offline/offline_text_saver.dart';
import 'package:flutter_pecha/features/library/data/offline/offline_text_store.dart';
import 'package:flutter_pecha/features/library/presentation/providers/library_providers.dart';
import 'package:flutter_pecha/features/library/presentation/providers/saved_text_revision_provider.dart';
import 'package:flutter_pecha/features/reader/domain/transliteration/stored_transliteration.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_settings_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _logger = AppLogger('StoredTransliteration');

/// How long after a failed request for a text's stored transliterations the
/// reader asks again; doubled after each failure in a row, up to
/// [readerStoredRetryMaxDelay].
const Duration readerStoredRetryDelay = Duration(seconds: 3);
const Duration readerStoredRetryMaxDelay = Duration(seconds: 48);

/// Failures in a row of one request, kept across its retries.
class _Failures {
  int count = 0;
}

final _failuresProvider = Provider.autoDispose.family<_Failures, String>(
  (ref, _) => _Failures(),
);

/// Runs [load] for the provider behind [ref], and after a failure asks again.
///
/// The reader holds these providers for as long as it is open, and a text
/// with stored transliterations is not transliterated on the phone. A
/// failed request left as it is would keep the reader on the text as
/// written until they reopened it; one dropped connection would do it.
Future<T> _retrying<T>(Ref ref, String id, Future<T> Function() load) async {
  final failures = ref.watch(_failuresProvider(id));
  try {
    final value = await load();
    failures.count = 0;
    return value;
  } catch (_) {
    final delay = readerStoredRetryDelay * (1 << math.min(failures.count, 4));
    failures.count++;
    final timer = Timer(
      delay > readerStoredRetryMaxDelay ? readerStoredRetryMaxDelay : delay,
      ref.invalidateSelf,
    );
    ref.onDispose(timer.cancel);
    rethrow;
  }
}

/// The transliterations the library stores for the edition shown as the
/// original; empty for the many texts that have none, which the reader then
/// shows through the on-phone scripts as before.
///
/// A text that has any is never transliterated on the phone: the Languages
/// sheet lists these in place of the converter's scripts.
final readerStoredTransliterationsProvider = FutureProvider.autoDispose
    .family<List<StoredTransliteration>, String>((ref, editionId) {
      ref.watch(savedTextRevisionProvider(editionId));
      final source = transliterationsSource(ref, editionId);
      final stored = source.read();
      if (stored != null) {
        // Shown at once; a list that changed since is read again, and a
        // refresh that failed is asked again like any other request here.
        final failures = ref.watch(_failuresProvider('list:$editionId'));
        Timer? retry;
        var disposed = false;
        ref.onDispose(() {
          disposed = true;
          retry?.cancel();
        });
        unawaited(
          source.refresh().then((result) {
            if (disposed) return;
            result.fold(
              (_) {
                final delay =
                    readerStoredRetryDelay * (1 << math.min(failures.count, 4));
                failures.count++;
                retry = Timer(
                  delay > readerStoredRetryMaxDelay
                      ? readerStoredRetryMaxDelay
                      : delay,
                  ref.invalidateSelf,
                );
              },
              (list) {
                failures.count = 0;
                if (!listEquals(list, stored)) ref.invalidateSelf();
              },
            );
          }),
        );
        return stored;
      }
      return _retrying(
        ref,
        'list:$editionId',
        () async => (await source.refresh()).fold(
          (failure) => throw Exception(failure.message),
          (list) => list,
        ),
      );
    });

/// One stored transliteration of one edition.
typedef ReaderStoredLinesKey = ({String editionId, String transliterationId});

/// The lines of a stored transliteration, as HTML by the segment id of the
/// verse each one renders. A verse without an entry has no transliteration
/// (a yig-chung instruction) and stays as written.
///
/// While a request has failed there are no lines and every verse stays as
/// written; it is asked again by itself, and at once when the reader picks
/// that transliteration again in the Languages sheet.
final readerStoredTransliterationLinesProvider = FutureProvider.autoDispose
    .family<Map<String, String>, ReaderStoredLinesKey>((ref, key) {
      // The lines are found by verse id: a newer version has others.
      ref.watch(savedTextRevisionProvider(key.editionId));
      ref.watch(savedTextRevisionProvider(key.transliterationId));
      final keep = _keeper(ref, key);
      final datasource = ref.watch(readerSettingsRemoteDatasourceProvider);
      return _retrying(
        ref,
        'lines:${key.editionId}>${key.transliterationId}',
        () async {
          final lines = await datasource.fetchTransliterationLines(
            textId: key.editionId,
            transliterationId: key.transliterationId,
          );
          keep();
          return lines;
        },
      );
    });

/// Keeps [key]'s transliteration on the phone, in the background, as the text
/// it renders is, and holds it there while the provider behind [ref] lives: it
/// then shows at once after a restart, and offline.
///
/// The two change together, so one last compared with the library before its
/// text was fetched is compared again at once, and then only when it is due.
void Function() _keeper(Ref ref, ReaderStoredLinesKey key) {
  final transliterationId = key.transliterationId;
  try {
    // Read now: the provider may be gone once its lines are in.
    final saver = ref.read(offlineTextSaverProvider);
    final store = ref.read(offlineTextStoreProvider)..hold(transliterationId);
    ref.onDispose(() => store.release(transliterationId));
    return () => unawaited(_keep(saver, store, key));
  } catch (e) {
    _logger.warning('$transliterationId not kept for offline reading', e);
    return () {};
  }
}

Future<void> _keep(
  OfflineTextSaver saver,
  OfflineTextStore store,
  ReaderStoredLinesKey key,
) async {
  final kept = await store.read(key.transliterationId);
  // An older link names the text, which is kept under its edition's id.
  final editionId =
      kept == null
          ? null
          : LibraryEdition.fromJson(kept.edition).transliterationOf?.editionId;
  final textFetched = store.entry(editionId ?? key.editionId)?.lastChecked;
  final compared = store.entry(key.transliterationId)?.linesChecked;
  final isBehind =
      compared != null && textFetched != null && compared.isBefore(textFetched);
  await saver.keep(key.transliterationId, recheckNow: isBehind);
}
