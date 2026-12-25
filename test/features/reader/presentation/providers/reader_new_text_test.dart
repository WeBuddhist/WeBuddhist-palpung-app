import 'dart:async';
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
import 'package:flutter_pecha/features/reader/data/models/reader_slot_config.dart';
import 'package:flutter_pecha/features/reader/domain/new_text_check_pace.dart';
import 'package:flutter_pecha/features/reader/domain/transliteration/stored_transliteration.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_dual_settings_provider.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_notifier.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_secondary_content_provider.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_settings_providers.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_stored_transliteration_provider.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/features/texts/data/models/text/reader_response.dart';
import 'package:flutter_pecha/features/texts/domain/usecases/text_content_usecases.dart';
import 'package:flutter_pecha/features/texts/presentation/providers/use_case_providers.dart';
import 'package:fpdart/fpdart.dart' show Either;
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

  /// The translation's verse ids and its words.
  String translationIds = 'b';
  String words = 'ABC';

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
        (_) => jsonBody(pageJson(_segments(translationIds))),
    '/v2/editions/e2/content': (uri) => jsonBody(_slice(words * _verses, uri)),
    '/v2/editions/e2/yigchungs': (_) => jsonBody([]),
    '/v2/editions/e2/table-of-contents': (_) => jsonBody([]),
    '/v2/editions/e2/alignments/e1':
        (_) => jsonBody(
          pageJson([
            for (var n = 1; n <= _verses; n++) alignmentJson('$translationIds$n', '$ids$n'),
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

/// Texts as ever, but a page [slow] names takes a while.
class _SlowPage extends GetTextDetailsUseCase {
  _SlowPage(super.repository, this.slow);

  final bool Function(GetTextDetailsParams) slow;

  @override
  Future<Either<Failure, ReaderResponse>> call(
    GetTextDetailsParams params,
  ) async {
    if (slow(params)) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    return super.call(params);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Directory files;
  late DateTime now;
  late _Library library;
  late FakeReaderSettingsDatasource settings;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('reader_new_text');
    files = await Directory('${dir.path}/texts').create();
    Hive.init('${dir.path}/hive');
    await Hive.openBox<String>(ScreenCacheStore.boxName);
    now = DateTime.now();
    library = _Library();
    settings = FakeReaderSettingsDatasource(
      languages: const [],
      versions: const {},
    );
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
  ProviderContainer run({List<Override> overrides = const []}) {
    final container = ProviderContainer(
      overrides: [
        ...overrides,
        libraryDioProvider.overrideWithValue(library.server.dio()),
        offlineTextStoreProvider.overrideWithValue(
          OfflineTextStore(directory: () async => files, clock: () => now),
        ),
        localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
        readerSettingsRemoteDatasourceProvider.overrideWithValue(settings),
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

  test('live: a check knows no answer from nothing new', () async {
    Future<NewTextCheck> check() async {
      final c = run();
      await open(c, live);
      await idle();
      return c.read(readerNotifierProvider(live).notifier).checkForNewText();
    }

    await keepOldThenChange(live, ago: const Duration(minutes: 5));
    library.down = true;
    expect(await check(), NewTextCheck.noAnswer);
    library.down = false;
    expect(await check(), NewTextCheck.newer);
    now = now.add(const Duration(minutes: 1));
    expect(await check(), NewTextCheck.same);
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
    var oldShown = false;
    next.listen(readerNotifierProvider(live), (_, state) {
      if (state.content?.containsSegment('old1') ?? false) oldShown = true;
    });
    await open(next, live);
    await until(() => shows(next, live, 'new1'), 'the new text shows');
    expect(oldShown, isTrue, reason: 'opened from the saved page');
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

  const translation = SecondaryReaderKey(textId: 'e1', versionId: 'e2');

  /// Both texts kept an hour ago, and the page open on them again.
  Future<ProviderContainer> openBoth(void Function() change) async {
    now = DateTime.now().subtract(const Duration(hours: 1));
    final before = run();
    await open(before, live);
    before.listen(secondaryReaderProvider(translation), (_, __) {});
    final kept = before.read(offlineTextStoreProvider);
    await until(
      () => kept.entry('e1') != null && kept.entry('e2') != null,
      'both are kept',
    );
    await idle();
    before.dispose();
    change();
    now = DateTime.now();
    final c = run();
    await open(c, live);
    c.listen(secondaryReaderProvider(translation), (_, __) {});
    return c;
  }

  String? line(ProviderContainer c, int verse) =>
      c.read(secondaryReaderProvider(translation)).contentBySegmentNumber[verse];

  test('a translation changed on its own is swapped too', () async {
    final c = await openBoth(() {
      library.translationIds = 'n';
      library.words = 'XYZ';
    });
    await until(
      () => line(c, 30)?.contains('XYZ') ?? false,
      'the new translation shows',
    );
    expect(shows(c, live, 'old1'), isTrue);
  });

  test('original and translation changed together are both swapped', () async {
    final c = await openBoth(() {
      library.ids = 'new';
      library.translationIds = 'n';
      library.words = 'XYZ';
    });
    await until(
      () => shows(c, live, 'new1') && (line(c, 30)?.contains('XYZ') ?? false),
      'both new versions show',
    );
    expect(c.read(secondaryReaderProvider(translation)).isLoading, isFalse);
  });

  test('a translation still loading when the original changes arrives', () async {
    await keepOldThenChange(plain);
    final gate = library.server.gates['/v2/editions/e2/content'] = Completer();
    final c = run();
    await open(c, plain);
    c.listen(secondaryReaderProvider(translation), (_, __) {});
    await until(() => shows(c, plain, 'new1'), 'the new text shows');
    gate.complete();
    await until(
      () => line(c, 1)?.contains('ABC') ?? false,
      'the translation shows',
    );
    expect(c.read(secondaryReaderProvider(translation)).isLoading, isFalse);
  });

  test('plain: a page asked for before the swap is not merged in', () async {
    await keepOldThenChange(plain);
    const at30 = ReaderParams(textId: 'e1', segmentId: 'old30');
    final c = run(
      overrides: [
        getTextDetailsUseCaseProvider.overrideWith(
          (ref) => _SlowPage(
            ref.watch(textsRepositoryProvider),
            (p) => p.segmentId?.startsWith('old') ?? false,
          ),
        ),
      ],
    );
    // Heard before the page hears it: the old text's next page is asked for
    // just ahead of the swap, and comes in after it.
    var asked = 0;
    c.listen(savedTextRevisionProvider('e1'), (_, __) {
      asked++;
      unawaited(
        c.read(readerNotifierProvider(at30).notifier).loadNextPage(),
      );
    });
    await open(c, at30);
    final notifier = c.read(readerNotifierProvider(at30).notifier);
    await until(() => shows(c, at30, 'new30'), 'the new text shows');
    await idle();
    expect(asked, 1);
    final state = read(c, at30);
    expect(state.isLoadingNext, isFalse);
    final numbers = [
      for (final item in state.content!.items)
        if (item.segment != null) item.segment!.segmentNumber,
    ];
    expect(numbers.first, greaterThan(1));
    expect(numbers, [
      for (var n = 0; n < numbers.length; n++) numbers.first + n,
    ]);
    expect(await notifier.loadNextPage(), isTrue);
  });

  test('another version picked during the swap is the one shown', () async {
    await keepOldThenChange(plain);
    var changed = false;
    var waiting = false;
    final c = run(
      overrides: [
        getTextDetailsUseCaseProvider.overrideWith(
          (ref) => _SlowPage(ref.watch(textsRepositoryProvider), (p) {
            if (!changed || p.textId != 'e1') return false;
            return waiting = true;
          }),
        ),
      ],
    );
    c.listen(savedTextRevisionProvider('e1'), (_, __) => changed = true);
    await open(c, plain);
    await until(() => waiting, 'the new text is asked for');
    var leftBehindShown = false;
    c.listen(readerNotifierProvider(plain), (_, state) {
      if (state.content?.containsSegment('new1') ?? false) {
        leftBehindShown = true;
      }
    });
    c
        .read(readerDualSettingsProvider(plain.settingsScope).notifier)
        .replacePrimary(
          const ReaderSlotConfig(
            languageCode: 'en',
            languageLabel: 'English',
            versionId: 'e2',
          ),
        );
    await until(
      () => read(c, plain).content?.containsSegment('b1') ?? false,
      'the picked version shows',
    );
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(shows(c, plain, 'b1'), isTrue);
    expect(leftBehindShown, isFalse);
    expect(
      await c.read(readerNotifierProvider(plain).notifier).loadNextPage(),
      isTrue,
    );
  });

  test('a stored transliteration goes on the new verses', () async {
    settings.transliterations['e1'] = const [
      StoredTransliteration(
        editionId: 'tr',
        script: 'Latn',
        audience: 'en',
      ),
    ];
    void lines(String ids) => settings.transliterationLines['tr'] = {
      for (var n = 1; n <= _verses; n++) '$ids$n': 'om $n',
    };
    lines('old');
    await keepOldThenChange(live);
    final c = run();
    const key = (editionId: 'e1', transliterationId: 'tr');
    c.listen(readerStoredTransliterationLinesProvider(key), (_, __) {});
    await open(c, live);
    lines('new');
    await until(() => shows(c, live, 'new1'), 'the new text shows');
    await idle();
    expect(
      c.read(readerStoredTransliterationLinesProvider(key)).value,
      containsPair('new30', 'om 30'),
    );
  });
}
