import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/reader/data/models/reader_state.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_notifier.dart';
import 'package:flutter_pecha/features/texts/data/models/section.dart';
import 'package:flutter_pecha/features/texts/data/models/segment.dart';
import 'package:flutter_pecha/features/texts/data/models/text/reader_response.dart';
import 'package:flutter_pecha/features/texts/data/models/text/toc.dart';
import 'package:flutter_pecha/features/texts/data/models/text_detail.dart';
import 'package:flutter_pecha/features/texts/presentation/providers/texts_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import '../../core/analytics/recording_analytics_service.dart';
import 'fakes/fake_local_storage.dart';

ReaderResponse _page() => ReaderResponse(
  textDetail: TextDetail(
    id: 'v1',
    title: 'Heart Sutra',
    language: 'bo',
    type: 'text',
    groupId: 'g1',
    isPublished: true,
    createdDate: '',
    updatedDate: '',
    publishedDate: '',
    publishedBy: '',
  ),
  content: Toc(
    id: 'toc',
    textId: 't1',
    sections: [
      Section(
        id: 's1',
        sectionNumber: 1,
        segments: const [
          Segment(segmentId: 'a', segmentNumber: 1, content: 'a'),
          Segment(segmentId: 'b', segmentNumber: 2, content: 'b'),
        ],
        sections: [
          Section(
            id: 's2',
            sectionNumber: 2,
            segments: const [
              Segment(segmentId: 'c', segmentNumber: 3, content: 'c'),
            ],
          ),
        ],
      ),
    ],
  ),
  size: 3,
  paginationDirection: 'next',
  currentSegmentPosition: 3,
  totalSegments: 12,
);

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RecordingAnalyticsService service;
  late ProviderContainer container;
  const params = ReaderParams(
    textId: 't1',
    navigationContext: NavigationContext(
      source: NavigationSource.recitationList,
    ),
  );

  setUp(() {
    service = RecordingAnalyticsService();
    container = ProviderContainer(
      overrides: [
        localStorageServiceProvider.overrideWithValue(FakeLocalStorage()),
        analyticsServiceProvider.overrideWithValue(service),
        textDetailsFutureProvider.overrideWith((ref, params) => right(_page())),
      ],
    );
  });

  // One page can hold many texts, so an event per text opened, loaded or read
  // used up the month's PostHog allowance (#1429).
  test('opening, reading and closing a text sends no analytics', () async {
    final sub = container.listen(readerNotifierProvider(params), (_, __) {});
    addTearDown(sub.close);
    await _settle();
    expect(
      container.read(readerNotifierProvider(params)).status,
      ReaderStatus.loaded,
    );

    final notifier = container.read(readerNotifierProvider(params).notifier);
    const a = Segment(segmentId: 'a', segmentNumber: 1, content: 'a');
    const b = Segment(segmentId: 'b', segmentNumber: 2, content: 'b');
    notifier.toggleSegmentSelection(a);
    notifier.openFirstResourceTab(
      'a',
      hasCommentaries: true,
      hasVersions: true,
      hasVideos: false,
      hasRootText: false,
    );
    notifier.openResourceTab('a', ReaderResourceTab.versions);
    notifier.toggleSegmentSelection(b);
    final binding = TestWidgetsFlutterBinding.instance;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    container.dispose();

    expect(service.eventNames, isEmpty);
  });
}
