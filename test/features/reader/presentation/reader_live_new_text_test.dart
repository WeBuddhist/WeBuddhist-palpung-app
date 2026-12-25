import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/library/data/offline/offline_text_saver.dart';
import 'package:flutter_pecha/features/library/data/offline/offline_text_store.dart';
import 'package:flutter_pecha/features/library/presentation/providers/library_providers.dart';
import 'package:flutter_pecha/features/library/presentation/providers/saved_text_revision_provider.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_fonts_provider.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_notifier.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_settings_providers.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_whole_text_provider.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_content/reader_content_part.dart';
import 'package:flutter_pecha/features/recitation/data/datasource/recitation_live_client.dart';
import 'package:flutter_pecha/features/recitation/presentation/providers/recitation_live_notifier.dart';
import 'package:flutter_pecha/features/texts/data/models/section.dart';
import 'package:flutter_pecha/features/texts/data/models/segment.dart';
import 'package:flutter_pecha/features/texts/data/models/text/reader_response.dart';
import 'package:flutter_pecha/features/texts/data/models/text/toc.dart';
import 'package:flutter_pecha/features/texts/data/models/text_detail.dart';
import 'package:flutter_pecha/features/texts/presentation/providers/texts_provider.dart';
import 'package:flutter_pecha/features/library/data/repositories/library_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../fakes/fake_local_storage.dart';
import '../fakes/fake_reader_settings_datasource.dart';

// The phone keeps a text from before the library changed it: the live
// recitation names verses the page does not have, so it says Live and stands
// still. The page must ask for the newer text and go to the live verse.

class _FakeChannel implements WebSocketChannel {
  final incoming = StreamController<dynamic>();

  @override
  Stream<dynamic> get stream => incoming.stream;

  @override
  late final WebSocketSink sink = _FakeSink();

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeSink implements WebSocketSink {
  @override
  void add(dynamic data) {}

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

const _sessionInfo =
    '{"type":"session_info","event_id":"ev1","is_operator":false}';


/// A phone whose kept copies have the verses `old-Z-1`.. until the saver
/// checks them, and the library's `new-Z-1`.. from then on. Text Y is not
/// changed: it has `old-Y-1`.. in both.
class _Phone extends OfflineTextStore {
  final Set<String> replaced = {};

  String idsOf(String id) => '${replaced.contains(id) ? 'new' : 'old'}-$id';

  @override
  Future<OfflineText?> read(String editionId) async => OfflineText(
    editionId: editionId,
    edition: const {},
    text: const {},
    segments: [
      for (var n = 1; n <= 321; n++) {'id': '${idsOf(editionId)}-$n'},
    ],
    contentStart: 0,
    content: '',
  );

  @override
  OfflineTextEntry? entry(String editionId) => null;

  @override
  void hold(String editionId) {}

  @override
  void release(String editionId) {}
}

class _Saver implements OfflineTextSaver {
  _Saver(this.phone, this.onReplacedText);

  final _Phone phone;
  final Future<void> Function(String editionId) onReplacedText;
  final List<String> checks = [];

  /// Checks made only when one is due.
  int opens = 0;

  /// Whether the library can be reached.
  bool online = true;

  @override
  Duration get recheckLinesAfter => const Duration(hours: 1);

  @override
  Future<void> keep(
    String editionId, {
    String? pairedWith,
    bool recheckNow = false,
  }) async {
    if (!recheckNow) {
      opens++;
      return;
    }
    checks.add(editionId);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!online || editionId != 'Z' || !phone.replaced.add('Z')) return;
    await onReplacedText(editionId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repository implements LibraryRepository {
  @override
  void forgetTexts() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ReaderResponse _text(String textId, String ids) => ReaderResponse(
  textDetail: TextDetail(
    id: textId,
    title: 'Text $textId',
    language: 'en',
    type: 'text',
    groupId: '',
    isPublished: true,
    createdDate: '',
    updatedDate: '',
    publishedDate: '',
    publishedBy: '',
  ),
  content: Toc(
    id: textId,
    textId: textId,
    sections: [
      Section(
        id: textId,
        sectionNumber: 1,
        segments: [
          for (var n = 1; n <= 321; n++)
            Segment(
              segmentId: '$ids-$n',
              segmentNumber: n,
              content: '$textId verse $n. ${'Om tare tuttare ture soha. ' * 4}',
            ),
        ],
        sections: const [],
      ),
    ],
  ),
  size: readerWholeTextSize,
  paginationDirection: 'next',
  currentSegmentPosition: 1,
  lastSegmentPosition: 321,
  totalSegments: 321,
);

Future<void> _settle(WidgetTester tester, {void Function()? onFrame}) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 150));
    onFrame?.call();
  }
}

/// Where the line holding [text] shows: its middle as a fraction of the
/// list's height. Null while no list shows, -1 when that line is off screen.
double? _shownAt(WidgetTester tester, String text) {
  final list = find.byType(ScrollablePositionedList);
  if (list.evaluate().isEmpty) return null;
  final shown = tester.widget<AnimatedOpacity>(
    find.ancestor(of: list, matching: find.byType(AnimatedOpacity)).first,
  );
  if (shown.opacity == 0) return null;
  final line = find.textContaining(text);
  if (line.evaluate().isEmpty) return -1;
  final area = tester.getRect(list);
  final middle = tester.getRect(line.first).center.dy;
  if (middle < area.top || middle > area.bottom) return -1;
  return (middle - area.top) / area.height;
}



void main() {
  late _FakeChannel channel;
  late RecitationLiveNotifier live;
  late _Phone phone;
  late _Saver saver;
  late ProviderContainer container;

  Future<void> open(
    WidgetTester tester, {
    bool online = true,
    List<String> texts = const ['Z'],
  }) async {
    final item = PlanTextItem.sources(
      sources: [
        for (final id in texts) PlanSourceRef(textId: id, language: 'en'),
      ],
      title: 'Day 1',
      language: 'en',
    );
    channel = _FakeChannel();
    phone = _Phone();
    live = RecitationLiveNotifier(
      eventId: 'ev1',
      restBaseUrl: 'https://api.example.com/api/v1',
      getToken: () async => 'tok',
      clientFactory: () => RecitationLiveClient(connect: (_) => channel),
      observeLifecycle: false,
    );
    container = ProviderContainer(
      overrides: [
        localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
        readerSettingsRemoteDatasourceProvider.overrideWithValue(
          FakeReaderSettingsDatasource(
            languages: const [],
            versions: const {'en': []},
          ),
        ),
        offlineTextStoreProvider.overrideWithValue(phone),
        libraryRepositoryProvider.overrideWithValue(_Repository()),
        offlineTextSaverProvider.overrideWith(
          (ref) =>
              saver = _Saver(
                phone,
                (id) => ref.read(savedTextChangedProvider)(id),
              )..online = online,
        ),
        textDetailsFutureProvider.overrideWith((ref, params) async {
          ref.watch(savedTextRevisionProvider(params.textId));
          return Right<Failure, ReaderResponse>(
            _text(params.textId, phone.idsOf(params.textId)),
          );
        }),
        recitationLiveProvider.overrideWith((ref, id) => live),
        readerPendingFontsProvider.overrideWithValue(() async {}),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ReaderContentPart(
              sources: [
                for (final id in texts)
                  ReaderParams(
                    textId: id,
                    sourceLanguage: 'en',
                    navigationContext: NavigationContext(
                      source: NavigationSource.plan,
                      planId: 'plan',
                      dayNumber: 1,
                      planTextItems: [item],
                      currentTextIndex: 0,
                      eventId: 'ev1',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await _settle(tester);
    channel.incoming.add(_sessionInfo);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(minutes: 2));
  }

  String at(int verse, int revision, {String text = 'Z'}) {
    final ids = text == 'Z' ? 'new-Z' : 'old-$text';
    return '{"type":"position","event_id":"ev1","text_id":"$text",'
        '"segment_id":"$ids-$verse","revision":$revision,"round_number":1}';
  }

  testWidgets('goes to the live verse once the newer text is in', (
    tester,
  ) async {
    await open(tester);
    channel.incoming.add(at(90, 1));
    await _settle(tester);
    await _settle(tester);
    expect(saver.checks, ['Z']);
    expect(_shownAt(tester, 'Z verse 90.'), greaterThan(0));
    expect(live.state.outOfSync, isFalse);
    expect(live.state.isFollowing, isTrue);

    // And follows from there.
    channel.incoming.add(at(120, 2));
    await _settle(tester);
    expect(_shownAt(tester, 'Z verse 120.'), greaterThan(0));
    expect(saver.checks, ['Z']);
    await close(tester);
  });

  testWidgets('keeps the text it has when there is no newer one', (
    tester,
  ) async {
    await open(tester, online: false);
    for (var move = 0; move < 5; move++) {
      channel.incoming.add(at(90 + move, 1 + move));
      await _settle(tester);
    }
    expect(_shownAt(tester, 'Z verse 1.'), greaterThan(0));
    expect(live.state.outOfSync, isTrue);
    expect(live.state.isFollowing, isTrue);
    expect(saver.checks, ['Z'], reason: 'asked once a minute, not at every move');
    await close(tester);
  });

  testWidgets('an open live page is checked every hour', (tester) async {
    await open(tester);
    expect(saver.checks, isEmpty);
    await tester.pump(const Duration(hours: 1));
    await _settle(tester);
    expect(saver.checks, ['Z']);
    expect(phone.replaced, {'Z'});
    channel.incoming.add(at(90, 1));
    await _settle(tester);
    expect(_shownAt(tester, 'Z verse 90.'), greaterThan(0));
    await close(tester);
  });

  testWidgets('of two texts only the changed one is swapped', (tester) async {
    await open(tester, texts: ['Y', 'Z']);
    channel.incoming.add(at(300, 1, text: 'Y'));
    await _settle(tester);
    await _settle(tester);
    expect(_shownAt(tester, 'Y verse 300.'), greaterThan(0));
    expect(saver.checks, isEmpty);

    // The room goes on to the text that was changed.
    channel.incoming.add(at(40, 2));
    for (var i = 0; i < 4; i++) {
      await _settle(tester);
    }
    // A text entered shows its heading first, then the verses the room moves to.
    channel.incoming.add(at(41, 3));
    await _settle(tester);
    expect(_shownAt(tester, 'Z verse 41.'), greaterThan(0));
    expect(live.state.outOfSync, isFalse);
    expect(phone.replaced, {'Z'});

    // And back.
    channel.incoming.add(at(310, 4, text: 'Y'));
    for (var i = 0; i < 4; i++) {
      await _settle(tester);
    }
    channel.incoming.add(at(311, 5, text: 'Y'));
    await _settle(tester);
    expect(_shownAt(tester, 'Y verse 311.'), greaterThan(0));
    await close(tester);
  });

  testWidgets('someone reading on their own is not moved', (tester) async {
    await open(tester);
    channel.incoming.add(
      '{"type":"position","event_id":"ev1","text_id":"Z",'
      '"segment_id":"old-Z-1","revision":1,"round_number":1}',
    );
    await _settle(tester);
    await _settle(tester);
    final list = find.byType(ScrollablePositionedList);
    await tester.drag(list, const Offset(0, -1500));
    await _settle(tester);
    expect(live.state.isFollowing, isFalse);
    String topVerse() {
      final area = tester.getRect(list);
      final shown = [
        for (final e in find.textContaining('Z verse ').evaluate())
          if (tester.getRect(find.byWidget(e.widget).first).top >= area.top)
            (
              tester.getRect(find.byWidget(e.widget).first).top,
              RegExp(r'verse \d+').firstMatch(
                (e.widget as dynamic).toString(),
              )?[0],
            ),
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      return shown.firstWhere((v) => v.$2 != null).$2!;
    }

    final before = topVerse();
    expect(before, isNot('verse 1'));
    await tester.pump(const Duration(hours: 1));
    await _settle(tester);
    expect(phone.replaced, {'Z'});
    expect(topVerse(), before);
    expect(live.state.isFollowing, isFalse);
    await close(tester);
  });

  testWidgets('checked when the app comes back to the front', (tester) async {
    await open(tester);
    final before = saver.opens;
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await _settle(tester);
    expect(saver.opens, before + 1);
    await close(tester);
  });
}
