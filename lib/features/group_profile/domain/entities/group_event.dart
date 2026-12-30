import 'package:flutter_pecha/core/utils/event_live_window.dart';
import 'package:flutter_pecha/shared/domain/value_objects/responsive_image.dart';
import 'package:flutter_pecha/shared/domain/visible_name.dart';

class GroupEventLink {
  final String id;
  final String type;
  final String url;
  final String? label;
  final String? language;
  final int displayOrder;

  /// How often YouTube says this video was played, up to an hour old. Null
  /// when it does not say, which is not zero. Each video's own number: YouTube
  /// does not allow it to be added up, or joined with our own counts.
  final int? viewCount;

  /// Whether this video was streaming live when the server answered; null
  /// when it does not say.
  final bool? liveNow;

  const GroupEventLink({
    required this.id,
    required this.type,
    required this.url,
    this.label,
    this.language,
    this.displayOrder = 0,
    this.viewCount,
    this.liveNow,
  });
}

/// How one person attends: `participation_type` from the API.
enum GroupEventParticipationType {
  online('online'),
  offline('offline');

  const GroupEventParticipationType(this.apiValue);

  final String apiValue;

  static GroupEventParticipationType? fromApi(String? value) =>
      values.where((type) => type.apiValue == value).firstOrNull;
}

class GroupEventParticipant {
  final String userId;
  final DateTime? createdAt;
  final String? username;
  final String? fullname;
  final String? avatarUrl;
  final GroupEventParticipationType? participationType;

  /// The name the user picked in Edit profile (`display_name`).
  final String? userDisplayName;

  const GroupEventParticipant({
    required this.userId,
    this.createdAt,
    this.username,
    this.fullname,
    this.avatarUrl,
    this.participationType,
    this.userDisplayName,
  });

  /// Name shown in the UI: the display name, then the full name, then the
  /// username.
  String get displayName => visibleUserName(
    displayName: userDisplayName,
    fullname: fullname,
    username: username,
    fallback: 'Participant',
  );
}

class GroupEventLocation {
  final String id;
  final String groupId;
  final String name;
  final double? latitude;
  final double? longitude;

  const GroupEventLocation({
    required this.id,
    required this.groupId,
    required this.name,
    this.latitude,
    this.longitude,
  });
}

/// Plan, series, accumulator or recitation collection attached to an event.
class GroupEventPracticeRef {
  final String id;
  final String name;
  final String? imageUrl;

  const GroupEventPracticeRef({
    required this.id,
    required this.name,
    this.imageUrl,
  });
}

/// One accumulation on an event; the format says which attendance mode feeds it.
class GroupEventAccumulation {
  final String id;
  final String groupAccumulatorId;
  final GroupEventParticipationType? format;

  /// `count_mode` from the API: "manual_in_person" (an admin records the
  /// counts) or "offline_participants" (attendees log them in the app).
  final String? countMode;
  final int displayOrder;
  final GroupEventPracticeRef? groupAccumulator;

  const GroupEventAccumulation({
    required this.id,
    required this.groupAccumulatorId,
    this.format,
    this.countMode,
    this.displayOrder = 0,
    this.groupAccumulator,
  });

  static const manualInPersonCountMode = 'manual_in_person';

  /// True when an admin records this accumulation's counts day by day;
  /// older rows without a mode fall back to the in-person format.
  bool get isAdminCounted => countMode == null
      ? format == GroupEventParticipationType.offline
      : countMode == manualInPersonCountMode;

  String get title => groupAccumulator?.name.trim() ?? '';
}

/// Rules for an event's accumulations, sorted by display order.
extension GroupEventAccumulations on List<GroupEventAccumulation> {
  /// The accumulation that owns the leaderboard and takes logged counts: the
  /// first online one, else the first without a format (legacy single
  /// accumulator). Null when every accumulation is in-person, which shows
  /// progress only.
  GroupEventAccumulation? get primary =>
      where(
        (item) => item.format == GroupEventParticipationType.online,
      ).firstOrNull ??
      where((item) => item.format == null).firstOrNull;

  /// Top-to-bottom rows for the accumulations tab: display order reversed,
  /// with [primary] moved last so it sits right above its leaderboard.
  List<GroupEventAccumulation> get displayRows {
    final main = primary;
    return [
      ...reversed.where((item) => !identical(item, main)),
      if (main != null) main,
    ];
  }
}

class GroupEventRecurrence {
  /// "DAILY", "WEEKLY", "MONTHLY" or "YEARLY".
  final String frequency;
  final String? dateSystem;
  final int? month;
  final int? day;
  final int? durationDays;

  const GroupEventRecurrence({
    required this.frequency,
    this.dateSystem,
    this.month,
    this.day,
    this.durationDays,
  });
}

/// Where an event is in its dates. See [GroupEvent.phaseAt].
enum GroupEventPhase { upcoming, ongoing, ended }

class GroupEvent {
  final String id;
  final String groupId;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isOneDay;
  final bool featured;
  final bool isRecurring;
  final GroupEventRecurrence? recurrence;
  final DateTime? occurrenceDate;
  final String title;
  final String? description;
  final String? language;
  final ResponsiveImage? image;
  final int participantCount;
  final bool isJoined;
  final List<GroupEventLink> links;
  final List<GroupEventLink> youtube;
  final String? planId;
  final String? seriesId;
  final String? accumulatorId;
  final String? groupAccumulatorId;
  final String? mantraId;
  final String? timerId;
  final String? groupRecitationCollectionId;
  final GroupEventPracticeRef? plan;
  final GroupEventPracticeRef? series;
  final GroupEventPracticeRef? accumulator;
  final GroupEventPracticeRef? groupAccumulator;
  final List<GroupEventAccumulation> accumulations;
  final GroupEventPracticeRef? groupRecitationCollection;

  /// Every chant collection of the event, in the order to show; empty when
  /// only the first is known. See [practiceCollectionIds].
  final List<GroupEventPracticeRef> groupRecitationCollections;
  final String? groupName;
  final String? groupAvatarUrl;

  /// The space is verified by WeBuddhist: shows the blue tick by its name.
  final bool groupIsVerified;
  final String? locationId;
  final GroupEventLocation? location;

  /// `event_format` from the API: "online", "offline" or "hybrid".
  final String? eventFormat;

  /// IANA zone of [startTime] and [endTime], such as "Asia/Kolkata".
  final String? timezone;

  /// Daily window as "HH:mm" in [timezone]; null means all day.
  final String? startTime;
  final String? endTime;

  /// The caller's own choice; null when not joined or still undecided.
  final GroupEventParticipationType? myParticipationType;

  /// Whether the event's chat room (prayer requests) is switched on.
  final bool chatEnabled;

  /// Null until the room is created on first use.
  final String? chatRoomId;

  /// Live prayer requests in the event's room; 0 until the room exists.
  final int prayerRequestCount;

  /// Whether the event is on air right now, as the server knows it when it
  /// answers; null when it cannot tell. See [isOnAirAt].
  final bool? liveNow;

  /// The tradition code (`pali`, `tibetan`, `chinese`) of the space that
  /// runs the event, or null when it has none. Sent by the v2 event list and
  /// detail.
  final String? traditionCode;

  /// The language the event is mainly held in, as a backend code (`BO`), or
  /// null when its space has not set one.
  final String? mainLanguage;

  /// The event's title in each language it has one, by backend code (`EN`,
  /// `ZH-HANS`): the languages the event is in. Only complete when the event
  /// was asked for in every language; otherwise the one language it came in.
  final Map<String, String> titles;

  const GroupEvent({
    required this.id,
    required this.groupId,
    this.startDate,
    this.endDate,
    this.isOneDay = false,
    this.featured = false,
    this.isRecurring = false,
    this.recurrence,
    this.occurrenceDate,
    this.title = '',
    this.description,
    this.language,
    this.image,
    this.participantCount = 0,
    this.isJoined = false,
    this.links = const [],
    this.youtube = const [],
    this.planId,
    this.seriesId,
    this.accumulatorId,
    this.groupAccumulatorId,
    this.mantraId,
    this.timerId,
    this.groupRecitationCollectionId,
    this.plan,
    this.series,
    this.accumulator,
    this.groupAccumulator,
    this.accumulations = const [],
    this.groupRecitationCollection,
    this.groupRecitationCollections = const [],
    this.groupName,
    this.groupAvatarUrl,
    this.groupIsVerified = false,
    this.locationId,
    this.location,
    this.eventFormat,
    this.timezone,
    this.startTime,
    this.endTime,
    this.myParticipationType,
    this.chatEnabled = false,
    this.chatRoomId,
    this.prayerRequestCount = 0,
    this.liveNow,
    this.traditionCode,
    this.mainLanguage,
    this.titles = const {},
  });

  /// True while [now] is inside the event's dates and its daily window.
  bool isLiveAt(DateTime now) => isEventLiveAt(
    now: now,
    startDate: startDate,
    endDate: endDate,
    timezone: timezone,
    startTime: startTime,
    endTime: endTime,
  );

  /// Whether the event is really live at [now]: what the server says, as a
  /// stream can start late or run over, else its schedule. Only for an event
  /// just read, as [liveNow] does not age.
  bool isOnAirAt(DateTime now) => liveNow ?? isLiveAt(now);

  /// When the event starts: the next session of a repeating one.
  DateTime? get nextStart =>
      isRecurring ? occurrenceDate ?? startDate : startDate;

  /// Where the event is in its dates at [now], whatever the hour of the day:
  /// a ten-day event is ongoing between two sessions too. A repeating event
  /// whose known session is over is upcoming, as another follows.
  GroupEventPhase phaseAt(DateTime now) {
    final start = nextStart;
    if (start == null || now.isBefore(start)) return GroupEventPhase.upcoming;
    if (!isRecurring) {
      return isOverAt(now) ? GroupEventPhase.ended : GroupEventPhase.ongoing;
    }
    final first = startDate;
    final firstEnd = endDate;
    if (first == null || firstEnd == null) return GroupEventPhase.upcoming;
    final end = start.add(firstEnd.difference(first));
    return now.isAfter(end)
        ? GroupEventPhase.upcoming
        : GroupEventPhase.ongoing;
  }

  /// True once the event's last day is over at [now]. Never for one without
  /// dates, or a repeating one: its dates are its first session's.
  bool isOverAt(DateTime now) {
    final end = isRecurring ? null : endDate ?? startDate;
    return end != null && end.toUtc().isBefore(now.toUtc());
  }

  /// A plan, a series or a recitation collection marks the event as a puja
  /// to enter.
  bool get hasPuja =>
      plan != null || series != null || practiceCollectionIds.isNotEmpty;

  /// The recitation collections the event's practice opens in the reader, in
  /// order, all on one page. Empty when a plan or series is attached: those
  /// win, so an event that has both keeps opening its plan.
  List<String> get practiceCollectionIds {
    if (plan != null || series != null) return const [];
    if (planId != null || seriesId != null) return const [];
    final ids = groupRecitationCollections.isNotEmpty
        ? groupRecitationCollections.map((collection) => collection.id)
        : [groupRecitationCollection?.id ?? groupRecitationCollectionId ?? ''];
    return {
      for (final id in ids)
        if (id.trim().isNotEmpty) id.trim(),
    }.toList();
  }

  List<GroupEventAccumulation> get allAccumulations {
    if (accumulations.isNotEmpty) return accumulations;
    final legacy = groupAccumulator;
    if (legacy == null) return const [];
    return [
      GroupEventAccumulation(
        id: '',
        groupAccumulatorId: legacy.id,
        groupAccumulator: legacy,
      ),
    ];
  }

  /// See [GroupEventAccumulations.primary].
  GroupEventAccumulation? get primaryAccumulation => allAccumulations.primary;
}

class GroupEventParticipantsPage {
  final List<GroupEventParticipant> participants;
  final int skip;
  final int limit;
  final int total;

  const GroupEventParticipantsPage({
    required this.participants,
    this.skip = 0,
    this.limit = 20,
    this.total = 0,
  });

  bool get hasMore => skip + participants.length < total;
}
