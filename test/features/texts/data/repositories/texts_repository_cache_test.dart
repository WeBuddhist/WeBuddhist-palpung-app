import 'dart:async';
import 'dart:convert';

import 'package:flutter_pecha/core/error/exceptions.dart';
import 'package:flutter_pecha/features/texts/data/datasource/text_remote_datasource.dart';
import 'package:flutter_pecha/features/texts/data/models/search/multilingual_search_response.dart';
import 'package:flutter_pecha/features/texts/data/models/section.dart';
import 'package:flutter_pecha/features/texts/data/models/segment.dart';
import 'package:flutter_pecha/features/texts/data/models/text/reader_response.dart';
import 'package:flutter_pecha/features/texts/data/models/text/text_outline.dart';
import 'package:flutter_pecha/features/texts/data/models/text/toc.dart';
import 'package:flutter_pecha/features/texts/data/models/text_detail.dart';
import 'package:flutter_pecha/features/texts/data/repositories/texts_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/fake_screen_cache_store.dart';

class _FakeRemote implements TextRemoteDatasource {
  ReaderResponse? page;
  Exception? error;
  int calls = 0;
  TextOutline? outline;

  /// Holds every page back until completed.
  Completer<void>? gate;

  @override
  Future<ReaderResponse> fetchTextDetails({
    required String textId,
    String? contentId,
    String? versionId,
    String? segmentId,
    String? direction,
    String? language,
    int? size,
  }) async {
    calls++;
    await gate?.future;
    if (error != null) throw error!;
    return page!;
  }

  @override
  Future<MultilingualSearchResponse> multilingualSearch({
    required String query,
    String? language,
    String? textId,
  }) => throw UnimplementedError();

  @override
  Future<String?> alignSegment({
    required String segmentId,
    required String sourceTextId,
    required String targetTextId,
  }) async => null;

  @override
  Future<TextOutline> fetchOutline({
    required String textId,
    String? versionId,
  }) async {
    if (error != null) throw error!;
    return outline!;
  }
}

ReaderResponse _page(String content, {bool partial = false}) {
  return ReaderResponse(
    textDetail: TextDetail(
      id: 'E1',
      title: 'Title',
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
      id: 'E1',
      textId: 'T1',
      sections: [
        Section(
          id: 'E1',
          sectionNumber: 1,
          segments: [
            Segment(segmentId: 'E1-1', segmentNumber: 1, content: content),
          ],
          sections: const [],
        ),
      ],
    ),
    size: 20,
    paginationDirection: 'next',
    currentSegmentPosition: 1,
    lastSegmentPosition: 1,
    totalSegments: 1,
    isPartial: partial,
  );
}

String? _content(ReaderResponse r) =>
    r.content.sections.first.segments.first.content;

void main() {
  late FakeScreenCacheStore store;
  late _FakeRemote remote;
  late TextsRepository repo;

  setUp(() {
    store = FakeScreenCacheStore();
    remote = _FakeRemote();
    repo = TextsRepository(remoteDatasource: remote, store: store);
  });

  test('first load fetches and stores the page', () async {
    remote.page = _page('a');
    final result = await repo.fetchTextDetails(textId: 'E1', language: 'en');
    expect(result.map(_content).toNullable(), 'a');
    expect(store.entries.values.single, jsonEncode(_page('a').toJson()));
  });

  test('a stored page returns at once and refreshes in the background',
      () async {
    remote.page = _page('a');
    await repo.fetchTextDetails(textId: 'E1', language: 'en');
    remote.page = _page('b');

    final result = await repo.fetchTextDetails(textId: 'E1', language: 'en');
    expect(result.map(_content).toNullable(), 'a');
    await pumpEventQueue();
    expect(remote.calls, 2);
    expect(store.entries.values.single, jsonEncode(_page('b').toJson()));
  });

  test('a partial page never replaces a stored complete one', () async {
    remote.page = _page('a');
    await repo.fetchTextDetails(textId: 'E1', language: 'en');
    remote.page = _page('b', partial: true);

    final result = await repo.fetchTextDetails(
      textId: 'E1',
      language: 'en',
      forceRefresh: true,
    );
    expect(result.map(_content).toNullable(), 'a');
    expect(store.entries.values.single, jsonEncode(_page('a').toJson()));
  });

  test('offline with a stored page still opens it', () async {
    remote.page = _page('a');
    await repo.fetchTextDetails(textId: 'E1', language: 'en');
    remote.error = const NetworkException('offline');

    final result = await repo.fetchTextDetails(textId: 'E1', language: 'en');
    expect(result.map(_content).toNullable(), 'a');
  });

  group('table of contents', () {
    TextOutline outline(String title) => TextOutline(
      language: 'bo',
      sections: [
        TextOutlineSection(
          id: 'c1',
          depth: 0,
          titles: {'bo': title},
          segmentId: 'E1-1',
          number: 1,
          endNumber: 4,
          opensText: true,
        ),
        TextOutlineSection(
          id: 'c2',
          parentId: 'c1',
          depth: 1,
          titles: const {'bo': 'nested'},
          segmentId: 'E1-2',
          number: 2,
          endNumber: 4,
        ),
      ],
    );

    test('the stored one comes at once, refreshed for the next time', () async {
      remote.outline = outline('a');
      await repo.fetchOutline(textId: 'E1');
      remote.outline = outline('b');

      final stored = await repo.fetchOutline(textId: 'E1');
      expect(jsonEncode(stored.toJson()), jsonEncode(outline('a').toJson()));
      expect(stored.sections.first.opensText, isTrue);
      expect(stored.sections.last.parentId, 'c1');
      await pumpEventQueue();
      final next = await repo.fetchOutline(textId: 'E1');
      expect(next.sections.first.titles, {'bo': 'b'});
    });

    test('a translation has its own', () async {
      remote.outline = outline('a');
      await repo.fetchOutline(textId: 'E1');
      remote.outline = outline('b');
      final other = await repo.fetchOutline(textId: 'E1', versionId: 'E2');
      expect(other.sections.first.titles, {'bo': 'b'});
    });

    test('a failed one counts as none and is not stored', () async {
      remote.error = const NetworkException('offline');
      expect((await repo.fetchOutline(textId: 'E1')).isEmpty, isTrue);
      remote
        ..error = null
        ..outline = outline('a');
      expect((await repo.fetchOutline(textId: 'E1')).isEmpty, isFalse);
    });

    test('goes with its text once that is replaced', () async {
      remote
        ..outline = outline('a')
        ..page = _page('a');
      await repo.fetchTextDetails(textId: 'E1', versionId: 'E2');
      await repo.fetchOutline(textId: 'E1', versionId: 'E2');
      expect(store.entries, hasLength(2));
      for (final key in store.entries.keys) {
        expect(TextsRepository.isPageOf(key, 'E1'), isTrue);
        expect(TextsRepository.isPageOf(key, 'E2'), isTrue);
        expect(TextsRepository.isPageOf(key, 'E3'), isFalse);
      }
    });
  });

  test('stored pages are refreshed one at a time', () async {
    remote.page = _page('a');
    for (final id in ['E1', 'E2', 'E3']) {
      await repo.fetchTextDetails(textId: id);
    }
    remote
      ..calls = 0
      ..gate = Completer<void>();
    for (final id in ['E1', 'E2', 'E3']) {
      final page = await repo.fetchTextDetails(textId: id);
      expect(page.isRight(), isTrue);
    }
    await pumpEventQueue();
    expect(remote.calls, 1);
    remote.gate!.complete();
    await pumpEventQueue();
    expect(remote.calls, 3);
  });

  test('a stored page read again while it waits is refreshed once', () async {
    remote.page = _page('a');
    await repo.fetchTextDetails(textId: 'E1');
    remote
      ..calls = 0
      ..gate = Completer<void>();
    for (var i = 0; i < 3; i++) {
      await repo.fetchTextDetails(textId: 'E1');
    }
    remote.gate!.complete();
    await pumpEventQueue();
    expect(remote.calls, 1);

    // Once that refresh is done, a later read refreshes it again.
    await repo.fetchTextDetails(textId: 'E1');
    await pumpEventQueue();
    expect(remote.calls, 2);
  });
}
