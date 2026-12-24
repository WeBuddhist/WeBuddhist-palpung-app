import 'package:flutter_pecha/core/analytics/analytics_events.dart';
import 'package:flutter_pecha/features/reader/presentation/utils/reader_analytics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/analytics/recording_analytics_service.dart';

void main() {
  group('ReaderAnalytics', () {
    late RecordingAnalyticsService service;
    late ReaderAnalytics analytics;

    setUp(() {
      service = RecordingAnalyticsService();
      analytics = ReaderAnalytics(service);
    });

    test('actionTapped names the bar action', () {
      analytics.actionTapped(action: ReaderAction.commentary, textId: 't1');

      expect(service.eventNames, [AnalyticsEvents.readerActionTapped]);
      expect(service.events.single.properties, {
        'action': 'commentary',
        'text_id': 't1',
      });
    });
  });
}
