import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_providers.dart';
import 'package:flutter_pecha/features/reader/domain/transliteration/stored_transliteration.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_settings_providers.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_stored_transliteration_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/fake_screen_cache_store.dart';
import '../../fakes/fake_reader_settings_datasource.dart';

class _Settings extends FakeReaderSettingsDatasource {
  _Settings() : super(languages: const [], versions: const {});

  int failures = 0;
  int requests = 0;

  @override
  Future<List<StoredTransliteration>> fetchTransliterations({
    required String textId,
  }) async {
    requests++;
    if (failures > 0) {
      failures--;
      throw Exception('offline');
    }
    return super.fetchTransliterations(textId: textId);
  }
}

void main() {
  const added = StoredTransliteration(
    editionId: 'T-en',
    script: 'Latn',
    audience: 'en',
  );
  final list = readerStoredTransliterationsProvider('T');

  testWidgets('a list on the phone whose refresh failed is asked for again', (
    tester,
  ) async {
    final settings = _Settings();
    final container = ProviderContainer(
      overrides: [
        readerSettingsRemoteDatasourceProvider.overrideWithValue(settings),
        screenCacheStoreProvider.overrideWithValue(FakeScreenCacheStore()),
      ],
    );
    addTearDown(container.dispose);

    // The phone keeps "none", as the library had it then.
    expect(await container.read(list.future), isEmpty);
    await tester.pump();
    container.invalidate(list);

    // The library has one since; the reader opens as the connection drops.
    settings
      ..transliterations['T'] = const [added]
      ..failures = 1
      ..requests = 0;
    final sub = container.listen(list, (_, __) {});
    addTearDown(sub.close);
    await tester.pump();
    expect(container.read(list).valueOrNull, isEmpty);
    expect(settings.requests, 1);

    await tester.pump(readerStoredRetryDelay);
    await tester.pump();
    await tester.pump();
    expect(settings.requests, greaterThanOrEqualTo(2));
    expect(container.read(list).valueOrNull, const [added]);

    // Settled: nothing more is asked.
    final settled = settings.requests;
    await tester.pump(readerStoredRetryMaxDelay);
    expect(settings.requests, settled);
  });
}
