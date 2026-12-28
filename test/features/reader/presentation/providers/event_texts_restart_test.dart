import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_store.dart';
import 'package:flutter_pecha/core/di/core_providers.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/library/data/offline/offline_text_store.dart';
import 'package:flutter_pecha/features/library/presentation/providers/library_providers.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/reader/data/models/reader_state.dart';
import 'package:flutter_pecha/features/reader/data/models/secondary_reader_state.dart';
import 'package:flutter_pecha/features/reader/domain/layout/reader_layout_context.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_context_layout_provider.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_notifier.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_secondary_content_provider.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_stored_transliteration_provider.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_settings_providers.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_whole_text_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../library/library_test_server.dart';
import '../../fakes/fake_local_storage.dart';

// An event's texts are downloaded once: the app closed and opened again reads
// them from the phone, those fetched ahead and never opened too (issue
// #1467). With the real store, saver, library repository and page cache.

const _count = 4;

/// Texts t0..t3, each with its edition e<i> (verses `<ids><i>-1`..), its
/// stored transliteration r<i> and its English translation d<i> of u<i>.
class _Library {
  String license = 'public';
  String ids = 's';
  String transliterated = 'ABCDEFGHI';
  String transliterationIds = 'r';

  /// No connection: every request fails as it does in airplane mode.
  bool offline = false;

  /// The library takes every request and never answers.
  bool stalled = false;

  Map<String, dynamic> _transliteration(int i) => {
    'id': 'r$i',
    'text_id': 't$i',
    'type': 'transliteration',
    'script': 'Latn',
    'phonetics_for': 'en',
    'transliteration_of': {'edition_id': 'e$i', 'stale': false},
  };

  late final server = LibraryTestServer({
    for (var i = 0; i < _count; i++) ...{
      '/v2/editions/e$i':
          (_) => jsonBody({
            'id': 'e$i',
            'text_id': 't$i',
            'transliterations': ['r$i'],
          }),
      '/v2/texts/t$i':
          (_) => jsonBody({
            ...textJson('t$i', editions: ['e$i'], translations: ['u$i']),
            'license': license,
          }),
      '/v2/editions/e$i/segmentation/segments':
          (_) => jsonBody(pageJson(threeVerses('$ids$i-'))),
      '/v2/editions/e$i/content': (_) => jsonBody('abcdefghi'),
      '/v2/editions/e$i/yigchungs': (_) => jsonBody([]),
      '/v2/editions/e$i/table-of-contents': (_) => jsonBody([]),
      '/v2/editions/e$i/transliterations':
          (_) => jsonBody([_transliteration(i)]),
      '/v2/editions/r$i': (_) => jsonBody(_transliteration(i)),
      '/v2/editions/r$i/segmentation/segments':
          (_) => jsonBody(pageJson(threeVerses('$transliterationIds$i-'))),
      '/v2/editions/r$i/content': (_) => jsonBody(transliterated),
      '/v2/editions/d$i': (_) => jsonBody({'id': 'd$i', 'text_id': 'u$i'}),
      '/v2/texts/u$i':
          (_) => jsonBody({
            ...textJson(
              'u$i',
              language: 'en',
              translationOf: 't$i',
              editions: ['d$i'],
            ),
            'license': license,
          }),
      '/v2/editions/d$i/segmentation/segments':
          (_) => jsonBody(pageJson(threeVerses('d$i-'))),
      '/v2/editions/d$i/content': (_) => jsonBody('123456789'),
      '/v2/editions/d$i/yigchungs': (_) => jsonBody([]),
      '/v2/editions/d$i/table-of-contents': (_) => jsonBody([]),
      '/v2/editions/d$i/alignments/e$i':
          (_) => jsonBody(
            pageJson([
              for (var n = 1; n <= 3; n++) alignmentJson('d$i-$n', '$ids$i-$n'),
            ]),
          ),
    },
  });

  Dio dio() {
    final dio = Dio(BaseOptions(baseUrl: 'https://library.test'));
    dio.httpClientAdapter = FakeHttpAdapter((options) {
      if (offline) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        );
      }
      if (stalled) return Completer<ResponseBody>().future;
      return server.handle(options);
    });
    return dio;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Directory files;
  late DateTime now;
  late _Library library;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('event_texts_restart');
    files = await Directory('${dir.path}/texts').create();
    Hive.init('${dir.path}/hive');
    await Hive.openBox<String>(ScreenCacheStore.boxName);
    now = DateTime.now();
    library = _Library();
  });

  tearDown(() async {
    await Hive.close();
    // A check still under way can write while this deletes.
    for (var i = 0; i < 20 && dir.existsSync(); i++) {
      try {
        await dir.delete(recursive: true);
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  /// One run of the app: its memory goes when it is closed, its files stay.
  ProviderContainer run({
    Future<Directory> Function()? directory,
    int maxBytes = 1 << 20,
  }) {
    final container = ProviderContainer(
      overrides: [
        libraryDioProvider.overrideWithValue(library.dio()),
        offlineTextStoreProvider.overrideWithValue(
          OfflineTextStore(
            directory: directory ?? () async => files,
            maxBytes: maxBytes,
            clock: () => now,
          ),
        ),
        localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<void> until(bool Function() done, String what) async {
    final clock = Stopwatch()..start();
    while (!done()) {
      if (clock.elapsed > const Duration(seconds: 10)) fail('never: $what');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> idle() =>
      Future<void>.delayed(const Duration(milliseconds: 300));

  final listed = [
    for (var i = 0; i < _count; i++) (textId: 'e$i', language: 'bo'),
  ];
  final originals = [for (final text in listed) text.textId];

  ReaderParams live(String textId, {String? language = 'bo'}) => ReaderParams(
    textId: textId,
    sourceLanguage: language,
    navigationContext: NavigationContext(
      source: NavigationSource.groupRecitationCollection,
      planTextItems: const [],
      collectionId: 'c1',
      eventId: 'ev1',
      language: language,
    ),
  );

  Future<void> fetchAhead(
    ProviderContainer c, [
    List<({String textId, String? language})>? texts,
  ]) => c
      .read(readerWholeTextDownloadsProvider)
      .prefetchCollection(texts ?? listed);

  Future<void> untilKept(ProviderContainer c, List<String> editions) {
    final store = c.read(offlineTextStoreProvider);
    return until(
      () => editions.every((id) => store.entry(id) != null),
      '$editions kept',
    );
  }

  Future<ReaderState> open(ProviderContainer c, ReaderParams p) async {
    c.listen(readerNotifierProvider(p), (_, __) {});
    await until(
      () => c.read(readerNotifierProvider(p)).status == ReaderStatus.loaded,
      '${p.textId} loads',
    );
    return c.read(readerNotifierProvider(p));
  }

  /// Closes the app once it is quiet, and forgets the requests made so far.
  Future<void> close(ProviderContainer c) async {
    await idle();
    c.dispose();
    library.server.requests.clear();
  }

  /// Drops the saved pages, as the page cache does with its oldest: only the
  /// texts kept whole are left.
  Future<void> dropPages() =>
      Hive.box<String>(ScreenCacheStore.boxName).clear();

  /// Requests for a text itself, not for the lists of versions.
  List<String> downloads() => [
    for (final uri in library.server.requests)
      if (uri.path.endsWith('/content') || uri.path.endsWith('/segments'))
        uri.path,
  ];

  test('texts fetched ahead and never opened are not downloaded again '
      'after a restart', () async {
    final before = run();
    await fetchAhead(before);
    await untilKept(before, originals);
    await close(before);

    final after = run();
    await fetchAhead(after);
    for (final id in originals) {
      final page = await open(after, live(id));
      expect(page.content!.containsSegment('s${id.substring(1)}-3'), isTrue);
    }
    await idle();
    // Their transliterations (r0..) are only read once they are shown.
    expect(downloads().where((path) => !path.contains('/r')), isEmpty);
  });

  test('texts fetched ahead open with no connection after a restart', () async {
    final before = run();
    await fetchAhead(before);
    await untilKept(before, originals);
    await close(before);
    await dropPages();
    library.offline = true;

    final after = run();
    for (final id in originals) {
      final page = await open(after, live(id));
      expect(page.content!.containsSegment('s${id.substring(1)}-1'), isTrue);
    }
  });

  for (final license in ['public', 'unknown']) {
    test('a text opened before opens again at once, its sections named, while '
        'the library does not answer ($license licence)', () async {
      library.license = license;
      library.server.routes['/v2/editions/e0/table-of-contents'] =
          (_) => jsonBody([
            {
              'id': 'toc',
              'sections': [
                {
                  'id': 'c1',
                  'title': {'bo': 'First'},
                  'span': {'start': 0, 'end': 6},
                },
                {
                  'id': 'c2',
                  'title': {'bo': 'Second'},
                  'span': {'start': 6, 'end': 9},
                },
              ],
            },
          ]);
      final before = run();
      await open(before, live('e0'));
      await close(before);
      library.stalled = true;

      final after = run();
      final clock = Stopwatch()..start();
      final page = await open(after, live('e0'));
      // Without an open licence the lines of its transliteration are not on
      // the phone: they are waited for, but for no longer than a second.
      expect(
        clock.elapsed,
        lessThan(Duration(seconds: license == 'public' ? 1 : 2)),
      );
      expect(page.content!.containsSegment('s0-3'), isTrue);
      // Known when the page is first drawn, so nothing changes after.
      final outline = after.read(readerOutlineProvider('e0')).valueOrNull;
      expect(outline?.sections.map((s) => s.titles['bo']), ['First', 'Second']);
      final stored = after.read(readerStoredTransliterationsProvider('e0'));
      expect(stored.valueOrNull?.single.editionId, 'r0');
    });
  }

  test('a table of contents of a text replaced since is read anew', () async {
    final before = run();
    await open(before, live('e0'));
    await idle();
    bool isStored() => Hive.box<String>(
      ScreenCacheStore.boxName,
    ).keys.any((key) => '$key'.contains(':text_outline:e0'));
    expect(isStored(), isTrue);
    before.listen(readerOutlineProvider('e1'), (_, __) {});
    await idle();
    await before.read(savedTextChangedProvider)('e1');
    expect(isStored(), isTrue);
    await before
        .read(readerNotifierProvider(live('e0')).notifier)
        .jumpToStart();
    library.offline = true;
    await before.read(savedTextChangedProvider)('e0');
    expect(isStored(), isFalse);
  });

  test('the translation an event shows comes ahead with its text', () async {
    final before = run();
    await fetchAhead(before);
    await untilKept(before, [...originals, 'd0', 'd1', 'd2', 'd3']);
    await close(before);
    library.stalled = true;

    // As the page asks for it.
    final after = run();
    await open(after, live('e0'));
    const key = SecondaryReaderKey(textId: 'e0', versionId: 'd0');
    after.listen(secondaryReaderProvider(key), (_, __) {});
    await until(
      () => !after.read(secondaryReaderProvider(key)).isLoading,
      'the translation shows',
    );
    final lines = after.read(secondaryReaderProvider(key));
    expect(lines.contentBySegmentNumber[2], contains('456'));
  });

  test('no translation comes ahead once switched off in events', () async {
    final c = run();
    final layout = c.read(
      readerContextLayoutProvider(ReaderLayoutContext.event).notifier,
    );
    await layout.loaded;
    layout.setTranslationOn(false);
    await fetchAhead(c);
    await untilKept(c, originals);
    await idle();
    expect(c.read(offlineTextStoreProvider).entry('d0'), isNull);
  });

  test('a list of languages that already failed is not waited on', () async {
    final c = run();
    final languages = readerLanguagesProvider('e0');
    library.offline = true;
    final sheet = c.listen(languages, (_, __) {});
    await until(() => sheet.read().hasError, 'the languages fail');
    library.offline = false;

    await fetchAhead(c);
    await untilKept(c, originals);
    sheet.close();
    // Nothing fetched ahead still holds the list.
    await until(() => !c.exists(languages), 'the list is let go');
  });

  test('a translation fetched ahead is kept with its pairs', () async {
    final before = run();
    await fetchAhead(before, [(textId: 'd0', language: 'en')]);
    await untilKept(before, ['e0', 'd0']);
    await close(before);
    await dropPages();
    library.offline = true;

    final after = run();
    final pairs = await after
        .read(offlineTextStoreProvider)
        .alignment('d0', 'e0');
    expect(pairs, hasLength(3));
    await open(after, live('d0', language: 'en'));
    const key = SecondaryReaderKey(textId: 'e0', versionId: 'd0');
    after.listen(secondaryReaderProvider(key), (_, __) {});
    await until(
      () => !after.read(secondaryReaderProvider(key)).isLoading,
      'the translation shows',
    );
    final lines = after.read(secondaryReaderProvider(key));
    expect(lines.contentBySegmentNumber[2], contains('456'));
  });

  test('a text that fails to come ahead leaves the others kept', () async {
    library.server.routes['/v2/editions/e1/content'] =
        (_) => jsonBody({'detail': 'down'}, statusCode: 500);
    final c = run();
    await fetchAhead(c);
    await untilKept(c, ['e0', 'e2', 'e3']);
    await idle();
    expect(c.read(offlineTextStoreProvider).entry('e1'), isNull);
  });

  test('a newer version replaces a text fetched ahead', () async {
    now = DateTime.now().subtract(const Duration(hours: 1));
    final before = run();
    await fetchAhead(before);
    await untilKept(before, originals);
    await close(before);
    library.ids = 'new';
    now = DateTime.now();

    final after = run();
    await fetchAhead(after);
    final store = after.read(offlineTextStoreProvider);
    await until(() => store.entry('e0')?.lastChecked == now, 'e0 is replaced');
    await idle();
    final page = await open(after, live('e0'));
    expect(page.content!.containsSegment('new0-1'), isTrue);
    expect(page.content!.containsSegment('s0-1'), isFalse);
  });

  test('without storage the texts are read from the network', () async {
    final c = run(directory: () async => throw const FileSystemException());
    await fetchAhead(c);
    final page = await open(c, live('e0'));
    expect(page.content!.containsSegment('s0-1'), isTrue);
  });

  test('a text without an open licence is still not kept', () async {
    library.license = 'unknown';
    final c = run();
    await fetchAhead(c);
    await open(c, live('e0'));
    c.listen(
      readerStoredTransliterationLinesProvider((
        editionId: 'e0',
        transliterationId: 'r0',
      )),
      (_, __) {},
    );
    await idle();
    await idle();
    expect(c.read(offlineTextStoreProvider).entries, isEmpty);
    expect(files.listSync().where((f) => f.path.endsWith('.gz')), isEmpty);
  });

  group('the transliteration shown', () {
    const lines = (editionId: 'e0', transliterationId: 'r0');

    Future<Map<String, String>> show(ProviderContainer c) async {
      c.listen(readerStoredTransliterationsProvider('e0'), (_, __) {});
      c.listen(readerStoredTransliterationLinesProvider(lines), (_, __) {});
      final options = await c.read(
        readerStoredTransliterationsProvider('e0').future,
      );
      expect(options.single.editionId, 'r0');
      return c.read(readerStoredTransliterationLinesProvider(lines).future);
    }

    Future<void> showOnce() async {
      final before = run();
      await open(before, live('e0'));
      expect(await show(before), {'s0-1': 'ABC', 's0-2': 'DEF', 's0-3': 'GHI'});
      await untilKept(before, ['e0', 'r0']);
      await close(before);
    }

    test('is not downloaded again after a restart', () async {
      await showOnce();
      final after = run();
      await open(after, live('e0'));
      expect(await show(after), containsPair('s0-2', 'DEF'));
      await idle();
      expect(downloads(), isEmpty);
      expect(library.server.count('/v2/editions/e0/transliterations'), 0);
    });

    test('shows with no connection', () async {
      await showOnce();
      library.offline = true;
      final after = run();
      await open(after, live('e0'));
      expect(await show(after), containsPair('s0-2', 'DEF'));
    });

    test('stays on the phone while shown, however full it gets', () async {
      await showOnce();
      final sizes = OfflineTextStore(directory: () async => files);
      await sizes.init();
      final after = run(maxBytes: sizes.totalBytes + 10);
      await open(after, live('e0'));
      await show(after);
      await idle();
      now = now.add(const Duration(minutes: 1));
      await fetchAhead(after);
      await until(
        () => library.server.count('/v2/editions/e3/yigchungs') > 1,
        'the others are saved',
      );
      await idle();
      expect(after.read(offlineTextStoreProvider).entry('r0'), isNotNull);
    });

    test('gives way to a newer one', () async {
      now = DateTime.now().subtract(const Duration(days: 1));
      await showOnce();
      library.transliterated = 'JKLMNOPQR';
      now = DateTime.now().add(const Duration(minutes: 1));

      final after = run();
      expect(await show(after), containsPair('s0-1', 'ABC'));
      await until(
        () =>
            after
                .read(readerStoredTransliterationLinesProvider(lines))
                .valueOrNull?['s0-1'] ==
            'JKL',
        'the newer lines show',
      );
    });

    // Older links name the text (t0), not its edition, and no language.
    for (final id in ['e0', 't0']) {
      test(
        'is checked at once when its text is replaced, opened as $id',
        () async {
          final page = live(id, language: id == 'e0' ? 'bo' : null);
          final lines = (editionId: id, transliterationId: 'r0');
          await showOnce();
          final after = run();
          await open(after, page);
          after.listen(
            readerStoredTransliterationLinesProvider(lines),
            (_, __) {},
          );
          await after.read(
            readerStoredTransliterationLinesProvider(lines).future,
          );
          await idle();

          // Kept minutes ago: neither is due for a check on its own.
          now = now.add(const Duration(minutes: 5));
          library
            ..ids = 'new'
            ..transliterationIds = 'q'
            ..transliterated = 'JKLMNOPQR';
          await after
              .read(readerNotifierProvider(page).notifier)
              .checkForNewText();
          await until(
            () =>
                after
                    .read(readerStoredTransliterationLinesProvider(lines))
                    .valueOrNull?['new0-1'] ==
                'JKL',
            'the lines of the new text show',
          );
          await idle();

          // Once compared with the new text's, it waits its hour again, however
          // often the text is reopened.
          const segments = '/v2/editions/r0/segmentation/segments';
          final asked = library.server.count(segments);
          for (var i = 0; i < 3; i++) {
            now = now.add(const Duration(minutes: 1));
            after.invalidate(readerStoredTransliterationLinesProvider(lines));
            await after.read(
              readerStoredTransliterationLinesProvider(lines).future,
            );
            await idle();
          }
          expect(library.server.count(segments), asked);
        },
      );
    }
  });
}
