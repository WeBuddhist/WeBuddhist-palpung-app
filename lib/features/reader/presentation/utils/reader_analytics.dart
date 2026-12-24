import 'package:flutter_pecha/core/analytics/analytics_events.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/analytics/analytics_service.dart';
import 'package:flutter_pecha/core/analytics/analytics_tracking.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A reader setting, carried as `setting` on `reader_setting_changed`.
enum ReaderSetting {
  originalSize,
  translationSize,
  spacing,
  verseNumbers,
  background,
  font,
  translation,
  original;

  String get key => switch (this) {
    ReaderSetting.originalSize => 'original_size',
    ReaderSetting.translationSize => 'translation_size',
    ReaderSetting.verseNumbers => 'verse_numbers',
    _ => name,
  };
}

/// A segment action bar button, carried on `reader_action_tapped`.
enum ReaderAction { copy, bookmark, share, commentary, version, video }

/// Product analytics for the reader: one method per tracked event, so the
/// event names and their property keys live in one place. Every call fires
/// and forgets; callers fire after the thing happened, never optimistically.
///
/// Opening and reading a text are not tracked: a page of many texts sent
/// several events for each, which used up the PostHog allowance (#1429).
class ReaderAnalytics {
  const ReaderAnalytics(this._analytics);

  final AnalyticsService _analytics;

  /// A reader setting the user changed. [value] is left out when it has no
  /// simple form (a font choice).
  void settingChanged({required ReaderSetting setting, Object? value}) {
    _analytics.trackInBackground(AnalyticsEvents.readerSettingChanged, {
      AnalyticsProperties.setting: setting.key,
      if (value != null) AnalyticsProperties.value: value,
    });
  }

  /// One live-recitation visit, sent when its socket closes: how long the
  /// reader followed the operator, and how often following paused and
  /// resumed.
  void recitationLiveFollowed({
    required String eventId,
    required Duration following,
    required int pausedCount,
    required int resumedCount,
  }) {
    _analytics.trackInBackground(AnalyticsEvents.recitationLiveFollowed, {
      AnalyticsProperties.eventId: eventId,
      AnalyticsProperties.followingS: following.inSeconds,
      AnalyticsProperties.pausedCount: pausedCount,
      AnalyticsProperties.resumedCount: resumedCount,
    });
  }

  void actionTapped({required ReaderAction action, required String textId}) {
    _analytics.trackInBackground(AnalyticsEvents.readerActionTapped, {
      AnalyticsProperties.action: action.name,
      AnalyticsProperties.textId: textId,
    });
  }
}

final readerAnalyticsProvider = Provider<ReaderAnalytics>((ref) {
  return ReaderAnalytics(ref.watch(analyticsServiceProvider));
});
