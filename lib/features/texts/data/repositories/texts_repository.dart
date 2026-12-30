import 'dart:async';
import 'dart:convert';

import 'package:fpdart/fpdart.dart';
import 'package:flutter_pecha/core/cache/cache_config.dart';
import 'package:flutter_pecha/core/cache/cache_service.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_key.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_source.dart';
import 'package:flutter_pecha/core/cache/screen_cache/screen_cache_store.dart';
import 'package:flutter_pecha/core/error/exception_mapper.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/features/texts/data/datasource/text_remote_datasource.dart';
import 'package:flutter_pecha/features/texts/data/models/search/multilingual_search_response.dart';
import 'package:flutter_pecha/features/texts/data/models/text/reader_response.dart';
import 'package:flutter_pecha/features/texts/data/models/text/text_outline.dart';

class TextsRepository {
  final TextRemoteDatasource remoteDatasource;
  final ScreenCacheStore store;
  final AppLogger _logger = AppLogger('TextsRepository');

  TextsRepository({required this.remoteDatasource, required this.store});

  /// Stored page first with a background revalidation; otherwise the network.
  /// [forceRefresh] waits for the server page (pull-to-refresh).
  Future<Either<Failure, ReaderResponse>> fetchTextDetails({
    required String textId,
    String? contentId,
    String? versionId,
    String? segmentId,
    String? direction,
    String? language,
    int? size,
    bool forceRefresh = false,
  }) async {
    final source = _pageSource(
      textId: textId,
      contentId: contentId,
      versionId: versionId,
      segmentId: segmentId,
      direction: direction,
      language: language,
      size: size,
    );
    if (!forceRefresh) {
      var cached = source.read();
      if (cached == null) {
        // Pages saved by the previous app version keep opening offline.
        cached = _legacyPage(
          textId: textId,
          contentId: contentId,
          versionId: versionId,
          segmentId: segmentId,
          direction: direction,
          language: language,
          size: size,
        );
        if (cached != null) {
          unawaited(
            store
                .save(source.key, jsonEncode(cached.toJson()))
                .catchError((Object _) => false),
          );
        }
      }
      if (cached != null) {
        _refreshLater(source);
        return Right(cached);
      }
    }
    return source.refresh();
  }

  Future<void> _refreshes = Future.value();

  /// Refreshes stored copies one at a time, after the screen has them: a
  /// collection opens dozens at once, and encoding them all again together
  /// would hold the app up just as its page slides in.
  ///
  /// A copy already waiting its turn is not queued again: reading it twice
  /// would otherwise download it twice, one after the other.
  void _refreshLater(ScreenCacheSource<Object> source) {
    if (!_refreshing.add(source.key)) return;
    _refreshes = _refreshes.then((_) async {
      try {
        await source.refresh();
      } finally {
        _refreshing.remove(source.key);
      }
    });
  }

  final Set<String> _refreshing = {};

  ReaderResponse? _legacyPage({
    required String textId,
    String? contentId,
    String? versionId,
    String? segmentId,
    String? direction,
    String? language,
    int? size,
  }) {
    try {
      final cache = CacheService.instance;
      final keys = [
        CacheKeys.textDetails(
          textId: textId,
          contentId: contentId,
          versionId: versionId,
          segmentId: segmentId,
          direction: direction,
          language: language,
          size: size,
        ),
        CacheKeys.textDetailsPrevious(
          textId: textId,
          contentId: contentId,
          versionId: versionId,
          segmentId: segmentId,
          direction: direction,
          language: language,
          size: size,
        ),
      ];
      for (final key in keys) {
        final page = cache
            .get<ReaderResponse>(
              key: key,
              box: cache.textContentBox,
              fromJson: ReaderResponse.fromJson,
              ignoreExpiry: true,
            )
            .data;
        if (page != null) return page;
      }
    } catch (e) {
      _logger.debug('Legacy text cache unavailable: $e');
    }
    return null;
  }

  ScreenCacheSource<ReaderResponse> _pageSource({
    required String textId,
    String? contentId,
    String? versionId,
    String? segmentId,
    String? direction,
    String? language,
    int? size,
  }) {
    final key = ScreenCacheKey.public(
      'text_details',
      language: language ?? 'default',
      version: 8,
      params: [
        textId,
        contentId ?? '',
        versionId ?? '',
        segmentId ?? '',
        direction ?? '',
        '${size ?? ''}',
      ],
    );
    return ScreenCacheSource(
      store: store,
      key: key,
      fetchJson: () async {
        final result = await remoteDatasource.fetchTextDetails(
          textId: textId,
          contentId: contentId,
          versionId: versionId,
          segmentId: segmentId,
          direction: direction,
          language: language,
          size: size,
        );
        // A page without its marks never replaces a stored one that has them.
        if (result.isPartial) {
          final saved = _savedPage(key);
          if (saved != null && !saved.isPartial) return saved.toJson();
        }
        return result.toJson();
      },
      fromJson: (json) => ReaderResponse.fromJson(json as Map<String, dynamic>),
      failureMessage: 'Failed to load text content',
    );
  }

  /// What is stored of a text itself, by the screen name in its key.
  static const _textScreens = {
    'text_details',
    'text_outline',
    'reader_transliterations',
  };

  /// Whether [key] is a stored reader page, table of contents or list of
  /// transliterations of [editionId], read as the text or as its
  /// translation layer: once a newer version of the edition
  /// is kept, such pages would mix old verses with new.
  static bool isPageOf(String key, String editionId) {
    final parts = key.split(':');
    // `v1:p:<lang>:text_details:v8:<textId>:<contentId>:<versionId>:...`
    // `v1:p:all:text_outline:<textId>:<versionId>`
    return parts.length > 4 &&
        _textScreens.contains(parts[3]) &&
        parts.skip(4).contains(editionId);
  }

  ReaderResponse? _savedPage(String key) {
    final raw = store.read(key);
    if (raw == null) return null;
    try {
      return ReaderResponse.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (e) {
      _logger.warning('Stored page $key is unreadable', e);
      return null;
    }
  }

  Future<Either<Failure, MultilingualSearchResponse>> multilingualSearchRepository({
    required String query,
    String? language,
    String? textId,
  }) async {
    try {
      final result = await remoteDatasource.multilingualSearch(
        query: query,
        language: language,
        textId: textId,
      );
      return Right(result);
    } catch (e) {
      return Left(ExceptionMapper.map(e, context: 'Failed to perform multilingual search'));
    }
  }

  /// See [TextRemoteDatasource.alignSegment]. A failed lookup counts as no
  /// counterpart, so callers treat it like a missing verse.
  Future<String?> alignSegment({
    required String segmentId,
    required String sourceTextId,
    required String targetTextId,
  }) async {
    try {
      return await remoteDatasource.alignSegment(
        segmentId: segmentId,
        sourceTextId: sourceTextId,
        targetTextId: targetTextId,
      );
    } catch (e) {
      _logger.warning('Aligning segment $segmentId failed', e);
      return null;
    }
  }

  /// See [TextRemoteDatasource.fetchOutline]. The stored one first, with a
  /// refresh behind it for the next opening, so a text opens with its
  /// sections named and counted. A failed fetch counts as no table of
  /// contents: the reader falls back to the headings it has loaded.
  Future<TextOutline> fetchOutline({
    required String textId,
    String? versionId,
  }) async {
    final source = ScreenCacheSource<TextOutline>(
      store: store,
      key: ScreenCacheKey.public(
        'text_outline',
        language: 'all',
        params: [textId, versionId ?? ''],
      ),
      fetchJson: () async {
        final outline = await remoteDatasource.fetchOutline(
          textId: textId,
          versionId: versionId,
        );
        return outline.toJson();
      },
      fromJson: (json) => TextOutline.fromJson(json as Map<String, dynamic>),
      failureMessage: 'Failed to load table of contents',
    );
    final cached = source.read();
    if (cached != null) {
      _refreshLater(source);
      return cached;
    }
    final result = await source.refresh();
    return result.fold((failure) {
      _logger.warning('Table of contents for $textId failed', failure);
      return const TextOutline.empty();
    }, (outline) => outline);
  }
}
