import 'dart:convert';
import 'dart:io';

import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_store.dart';
import 'package:flutter_pecha/core/di/core_providers.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/library/data/offline/offline_text_store.dart';
import 'package:flutter_pecha/features/library/presentation/providers/library_providers.dart';
import 'package:flutter_pecha/features/library/presentation/providers/saved_text_revision_provider.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/reader/data/models/reader_state.dart';
import 'package:flutter_pecha/features/reader/data/models/secondary_reader_state.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_notifier.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_secondary_content_provider.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_settings_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../library/library_test_server.dart';
import '../../fakes/fake_local_storage.dart';
import '../../fakes/fake_reader_settings_datasource.dart';

// A text sent to the library again gets new verse ids. A phone that keeps the
// text from before must notice, fetch it, and put it on the open page: with
// the real store, saver, library repository and page cache.

const _verses = 60;

String _slice(String content, Uri uri) => content.substring(
  int.parse(uri.queryParameters['span_start']!),
  int.parse(uri.queryParameters['span_end']!),
);

/// Edition e1 of t1 with verses `<ids>1`.. and its translation e2 of t2 with
/// verses `b1`.., paired verse by verse.
class _Library {
  String ids = 'old';
  bool down = false;

  late final server = LibraryTestServer({
    '/v2/editions/e1': (_) => jsonBody({'id': 'e1', 'text_id': 't1'}),
    '/v2/texts/t1':
        (_) => jsonBody(textJson('t1', editions: ['e1'], translations: ['t2'])),
    '/v2/editions/e1/segmentation/segments':
        (_) =>
            down
                ? jsonBody({'detail': 'down'}, statusCode: 500)
                : jsonBody(pageJson(_segments(ids))),
    '/v2/editions/e1/content': (uri) => jsonBody(_slice('abc' * _verses, uri)),
    '/v2/editions/e1/yigchungs': (_) => jsonBody([]),
    '/v2/editions/e1/table-of-contents': (_) => jsonBody([]),
    '/v2/editions/e2': (_) => jsonBody({'id': 'e2', 'text_id': 't2'}),
    '/v2/texts/t2':
        (_) => jsonBody(
          textJson('t2', language: 'en', translationOf: 't1', editions: ['e2']),
        ),
    '/v2/editions/e2/segmentation/segments':
        (_) => jsonBody(pageJson(_segments('b'))),
    '/v2/editions/e2/content': (uri) => jsonBody(_slice('ABC' * _verses, uri)),
    '/v2/editions/e2/yigchungs': (_) => jsonBody([]),
    '/v2/editions/e2/table-of-contents': (_) => jsonBody([]),
    '/v2/editions/e2/alignments/e1':
        (_) => jsonBody(
          pageJson([
            for (var n = 1; n <= _verses; n++) alignmentJson('b$n', '$ids$n'),
          ]),
        ),
  });

  static List<Map<String, dynamic>> _segments(String ids) => [
    for (var n = 1; n <= _verses; n++)
      segmentJson('$ids$n', '$n', [
        [(n - 1) * 3, n * 3],
      ]),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Directory files;
  late DateTime now;
  late _Library library;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('reader_new_text');
    files = await Directory('${dir.path}/texts').create();
    Hive.init('${dir.path}/hive');
    await Hive.openBox<String>(ScreenCacheStore.boxName);
    now = DateTime.now();
    library = _Library();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  /// One run of the app: its memory goes when it is closed, its files stay.
  ProviderContainer run() {
    final container = ProviderContainer(
      overrides: [
        libraryDioProvider.overrideWithValue(library.server.dio()),
        offlineTextStoreProvider.overrideWithValue(
          OfflineTextStore(directory: () async => files, clock: () => now),
        ),
        localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
        readerSettingsRemoteDatasourceProvider.overrideWithValue(
          FakeReaderSettingsDatasource(languages: const [], versions: const {}),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  const live = ReaderParams(
    textId: 'e1',
    navigationContext: NavigationContext(
      source: NavigationSource.plan,
      eventId: 'ev1',
      planTextItems: [],
    ),
  );
  const plain = ReaderParams(textId: 'e1');

  Future<void> until(bool Function() done, String what) async {
    final clock = Stopwatch()..start();
    while (!done()) {
      if (clock.elapsed > const Duration(seconds: 10)) fail('never: $what');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> idle() =>
      Future<void>.delayed(const Duration(milliseconds: 300));

  ReaderState read(ProviderContainer c, ReaderParams p) =>
      c.read(readerNotifierProvider(p));

  Future<void> open(ProviderContainer c, ReaderParams p) async {
    c.listen(readerNotifierProvider(p), (_, __) {});
    await until(
      () => read(c, p).status == ReaderStatus.loaded,
      'the text loads',
    );
  }

  /// Keeps the old version on the phone some time [ago], then changes the
  /// library's.
  Future<void> keepOldThenChange(
    ReaderParams p, {
    Duration ago = const Duration(hours: 1),
  }) async {
    now = DateTime.now().subtract(ago);
    final before = run();
    await open(before, p);
    final store = before.read(offlineTextStoreProvider);
    await until(() => store.entry('e1') != null, 'the text is kept');
    await idle();
    before.dispose();
    library.ids = 'new';
    now = DateTime.now();
  }

  bool shows(ProviderContainer c, ReaderParams p, String id) =>
      read(c, p).content!.containsSegment(id);

  for (final (name, params) in [('live', live), ('plain', plain)]) {
    test('$name: opened an hour later, the page takes the new text', () async {
      await keepOldThenChange(params);
        final c = run();
      final seen = <ReaderStatus>{};
      c.listen(readerNotifierProvider(params), (_, s) {
        if (s.content != null) seen.add(s.status);
      });
      await open(c, params);
      expect(shows(c, params, 'old1'), isTrue, reason: 'opens from the phone');
      await until(() => shows(c, params, 'new1'), 'the new text shows');
      expect(shows(c, params, 'old1'), isFalse);
      expect(seen, {ReaderStatus.loaded}, reason: 'swapped with no spinner');

      // And it stays: opened again in this run and in the next.
      final next = run();
      await open(next, params);
      expect(shows(next, params, 'new1'), isTrue);
    });
  }

  test('live: the old text stays when the library cannot be reached', () async {
    await keepOldThenChange(live);
    library.down = true;
    final c = run();
    await open(c, live);
    await idle();
    expect(shows(c, live, 'old1'), isTrue);
    expect(read(c, live).status, ReaderStatus.loaded);
  });

  test('live: a verse it does not have is looked for at once', () async {
    await keepOldThenChange(live, ago: const Duration(minutes: 5));
    final c = run();
    await open(c, live);
    await idle();
    expect(shows(c, live, 'old1'), isTrue, reason: 'checked 5 minutes ago');

    await c.read(readerNotifierProvider(live).notifier).checkForNewText();
    expect(shows(c, live, 'new1'), isTrue);

    // Asked again within the minute, the library is left alone.
    const segments = '/v2/editions/e1/segmentation/segments';
    final asked = library.server.count(segments);
    await c.read(readerNotifierProvider(live).notifier).checkForNewText();
    expect(library.server.count(segments), asked);
  });

  test('a copy kept by an app that did not check verses is checked at the '
      'first open after the update', () async {
    await keepOldThenChange(live, ago: const Duration(minutes: 5));
    // The index as 2.60 and 2.61 wrote it.
    final index = File('${files.path}/index.json');
    final entries = (jsonDecode(await index.readAsString()) as List)
        .cast<Map<String, dynamic>>();
    for (final entry in entries) {
      expect(entry.remove('lines_checked'), isNotNull);
    }
    await index.writeAsString(jsonEncode(entries));

    final c = run();
    await open(c, live);
    await until(() => shows(c, live, 'new1'), 'the new text shows');
  });

  test('a page saved from the old text gives way to the newer copy', () async {
    // Left by 2.60: the copy was replaced, the saved page was not.
    await keepOldThenChange(live);
    final box = Hive.box<String>(ScreenCacheStore.boxName);
    final pages = {for (final k in box.keys) k: box.get(k)!};
    final c = run();
    await open(c, live);
    await until(() => shows(c, live, 'new1'), 'the new text shows');
    await idle();
    c.dispose();
    await box.clear();
    await box.putAll(pages);

    final next = run();
    await open(next, live);
    expect(shows(next, live, 'old1'), isTrue);
    await until(() => shows(next, live, 'new1'), 'the new text shows');
  });

  test('plain: further in, it stays at its verse and pages on', () async {
    await keepOldThenChange(plain);
    const at30 = ReaderParams(textId: 'e1', segmentId: 'old30');
    final c = run();
    await open(c, at30);
    await until(() => shows(c, at30, 'new30'), 'the new text shows');
    final range = read(c, at30).content!.segmentNumberRange!;
    expect(range.$1, lessThanOrEqualTo(30));
    expect(range.$1, greaterThan(1));
    await c.read(readerNotifierProvider(at30).notifier).loadNextPage();
    expect(read(c, at30).content!.segmentNumberRange!.$2, greaterThan(range.$2));
  });

  test('the translation keeps its lines beside the new verses', () async {
    const key = SecondaryReaderKey(textId: 'e1', versionId: 'e2');
    now = DateTime.now().subtract(const Duration(hours: 1));
    final before = run();
    await open(before, live);
    before.listen(secondaryReaderProvider(key), (_, __) {});
    final kept = before.read(offlineTextStoreProvider);
    await until(
      () => kept.entry('e1') != null && kept.entry('e2') != null,
      'both are kept',
    );
    await idle();
    before.dispose();
    library.ids = 'new';
    now = DateTime.now();

    final c = run();
    await open(c, live);
    c.listen(secondaryReaderProvider(key), (_, __) {});
    await until(() => shows(c, live, 'new1'), 'the new text shows');
    await idle();
    final lines = c.read(secondaryReaderProvider(key)).contentBySegmentNumber;
    expect(lines, hasLength(_verses));
    expect(lines[30], contains('ABC'));
    // The pairs on the phone are the new verses' too.
    final store = c.read(offlineTextStoreProvider);
    final pairs = await store.alignment('e2', 'e1');
    expect((pairs!.first['target_segment'] as Map)['id'], 'new1');
  });

  ReaderParams day(String ids) => ReaderParams(
    textId: 'e1',
    segmentIds: ['${ids}10', '${ids}11', '${ids}12'],
    navigationContext: live.navigationContext,
  );

  test('a plan day naming the new verses finds them', () async {
    await keepOldThenChange(day('old'), ago: const Duration(minutes: 5));
    final c = run();
    await open(c, day('new'));
    await idle();
    expect(shows(c, day('new'), 'new11'), isFalse);
    await c.read(readerNotifierProvider(day('new')).notifier).checkForNewText();
    expect(shows(c, day('new'), 'new11'), isTrue);
  });

  test('a plan day still naming the old verses keeps them', () async {
    await keepOldThenChange(day('old'));
    final c = run();
    await open(c, day('old'));
    await until(
      () => c.read(savedTextRevisionProvider('e1')) > 0,
      'the new text is kept',
    );
    await idle();
    expect(shows(c, day('old'), 'old11'), isTrue);
    expect(read(c, day('old')).status, ReaderStatus.loaded);
  });

  test('the verse open on the page stays open', () async {
    await keepOldThenChange(live);
    final c = run();
    await open(c, live);
    final notifier = c.read(readerNotifierProvider(live).notifier);
    final verse = read(c, live).content!.getSegmentById('old20')!.segment!;
    notifier.selectSegment(verse);
    notifier.openCommentary('old20');
    await until(() => shows(c, live, 'new1'), 'the new text shows');
    expect(read(c, live).selectedSegment!.segmentId, 'new20');
    expect(read(c, live).commentarySegmentId, 'new20');
    expect(read(c, live).translationSegmentId, isNull);
  });
}
