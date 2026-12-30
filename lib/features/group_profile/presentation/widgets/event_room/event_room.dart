import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/l10n/intl_format_locale.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/utils/screen_wakelock.dart';
import 'package:flutter_pecha/core/widgets/hide_on_scroll_down.dart';
import 'package:flutter_pecha/core/widgets/live_indicators.dart';
import 'package:flutter_pecha/core/widgets/skeletons/skeletons.dart';
import 'package:flutter_pecha/core/widgets/slide_away_header.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/group_chat/domain/prayer_room_scope.dart';
import 'package:flutter_pecha/features/group_chat/presentation/providers/prayer_requests_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/event_last_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_status.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room_parts.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_room/event_room_tab_pill.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_back_to_live_pill.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_player.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_prayer_requests_tab.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_stream_refresher.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/live_tracked_plan_text.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_panel.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_app_bar/reader_font_size_button.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_app_bar/reader_languages_button.dart';
import 'package:flutter_pecha/features/recitation/presentation/providers/recitation_live_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

export 'event_room_parts.dart';

enum _LiveStatus { loading, live, none, failed }

enum EventRoomTab { text, day, requests }

/// Inside an event, in person or online: one page to follow it by its text,
/// its video or its sound, picked at the top, with today's chant, the plan's
/// days and the prayer requests in tabs under it, to tap or to swipe between.
/// A tab or a segment shows only when the event has something for it.
///
/// Reading starts on the text. Video and sound start on the prayer requests,
/// or on the text once the event is over.
///
/// It opens on what the person last picked for the event, or as
/// [eventStartMode] says. Picking the video or the sound of a hybrid event
/// joined in person makes them an online attendee; going back to the text
/// does not undo that. Someone who has not joined only looks: see [joined].
///
/// The phone does not lock its screen by itself while the room is open: a
/// chant or a teaching is followed for hours without a touch.
class EventRoom extends ConsumerStatefulWidget {
  const EventRoom({
    super.key,
    required this.eventId,
    required this.title,
    required this.online,
    required this.cover,
    required this.replaysOf,
    this.event,
    this.text,
    this.textLoading = false,
    this.day,
    this.dayHasBegun,
    this.recordingLanguages,
    this.readOnly = false,
    this.joined = false,
    this.initialTab,
    this.onLeft,
  });

  final String eventId;

  /// Shown until the event itself has loaded.
  final String title;

  /// Follows it from elsewhere: joined online, or looking around. In person a
  /// live video has no sound until it is asked for, since the hall already
  /// has it. It stays as it was when the room opened.
  final bool online;

  /// Behind the countdown to the start.
  final Widget cover;

  /// The recordings on offer besides the live streams passed in; null while
  /// they are still loading. [event] is the event as last loaded.
  final List<EventReplay>? Function(
    GroupEvent? event,
    Iterable<String> liveVideoIds,
  )
  replaysOf;

  /// The event as the page that opened the room knew it.
  final GroupEvent? event;

  /// Today's chant, or null when there is none.
  final EventRoomText? text;
  final bool textLoading;
  final EventRoomDay? day;

  /// Whether what the room shows can already have been recorded. Defaults
  /// to the event having started.
  final bool Function(GroupEvent? event)? dayHasBegun;

  /// The languages of a plan day's recordings, for a finished event. Without
  /// days the recordings are the event's links, in its stream languages.
  final EventRoomLanguages? recordingLanguages;

  /// A finished event looked back on: nothing is joined or remembered.
  final bool readOnly;

  /// Whether the person has joined the event. Someone who has not may follow
  /// it all the same, but that never joins them, nothing is remembered, and
  /// the prayer requests, which the server keeps to those who joined, do not
  /// show. It can change while the room is open.
  final bool joined;

  /// The tab to open on, when the event has it; the mode's own without one.
  final EventRoomTab? initialTab;

  /// The person left the event from its info. They stay in the room, which
  /// [joined] then tells apart.
  final VoidCallback? onLeft;

  @override
  ConsumerState<EventRoom> createState() => _EventRoomState();
}

class _EventRoomState extends ConsumerState<EventRoom>
    with TickerProviderStateMixin {
  /// Holds the Text tab's reader. It stays mounted under the other tabs, so
  /// it keeps its place and the event's recitation socket.
  final _text = PlanEmbeddedController(hostShowsHeader: true);
  bool _didOpenText = false;
  bool _leaving = false;

  /// The way of following picked on the switch, and the tab picked under
  /// it; null for the mode's own. What shows falls back to what the event has.
  late GroupEventMode _mode;
  late EventRoomTab? _tab = widget.initialTab;

  /// The pages under the tabs, made anew when the event gains or loses one.
  TabController? _pages;
  List<EventRoomTab> _pageTabs = const [];

  /// Whether the live following was last set for the text mode; null until
  /// it was set at all.
  bool? _followsLive;

  /// Someone in the hall asked for the video, or its sound.
  bool _unmuted = false;

  /// Whether the person counts as an online attendee, or is being made one.
  late bool _attendsOnline;

  /// Joined in person, but came from the live stream, so the room opened on
  /// it. They stay an in-person attendee until they pick a way to follow it
  /// here themselves.
  late bool _onlyLandedOnStream;

  /// Whether what the person does here is theirs to keep: their way of
  /// following, and attending online.
  bool get _takesPart => widget.joined && !widget.readOnly;

  /// Today's chant. The last one stays while another page of the room, which
  /// took over on joining, looks for its own: the reader keeps its place.
  EventRoomText? _keptText;
  EventRoomText? get _roomText =>
      widget.text ?? (widget.textLoading ? _keptText : null);
  bool get _textLoading => widget.textLoading && _roomText == null;

  /// Builds again when the event starts or stops being on, for whoever is
  /// here at the time.
  late final Timer _hours;
  (bool, bool)? _shownHours;

  /// The text the operator is on was looked for once, as the room opened.
  bool _didPlaceByLive = false;

  /// Where the requests list was, for coming back to its tab.
  double _requestsOffset = 0;

  /// The language the viewer wants: the content language, until they pick
  /// one. Kept apart from [_liveLanguage] so a move to another language lasts
  /// only while the event does not stream in this one.
  late String _preferredLanguage;

  /// The language the stream is shown in, settled on each build.
  late String _liveLanguage;

  /// Languages the event streams in, as last known; null until then.
  List<String>? _streamLanguages;

  /// YouTube ids of the streams seen live, by language. They keep the page
  /// live and stay out of the recordings until their own language says
  /// the link is gone.
  final Map<String, String> _liveStreams = {};

  /// Recording picked from the event's info; null plays the live stream.
  /// It keeps playing across day changes until another is picked.
  EventReplay? _replay;

  /// The day's own first session, played once the stream is over. Kept while
  /// the next day loads so tapping through days does not swap the layout.
  EventReplay? _autoReplay;

  /// What the event's info lists under Videos.
  final _infoReplays = ValueNotifier<EventInfoReplays>((
    all: const [],
    selected: null,
  ));

  /// Height of the slim top row (#1378, design F).
  static const double _barHeight = 40;
  static const double _tabsHeight = 44;

  @override
  void initState() {
    super.initState();
    ScreenWakelock.hold(this);
    _keptText = widget.text;
    _onlyLandedOnStream =
        _takesPart &&
        widget.online &&
        _eventAsOpened()?.myParticipationType ==
            GroupEventParticipationType.offline;
    _attendsOnline = widget.joined && widget.online && !_onlyLandedOnStream;
    _mode = _startMode();
    // Picked the last time, sound and all.
    _unmuted =
        _takesPart &&
        _mode != GroupEventMode.text &&
        ref.read(eventLastViewProvider).of(widget.eventId) != null;
    _preferredLanguage = GroupEventLiveUtils.initialLanguage(
      ref.read(contentLanguageProvider),
    );
    _liveLanguage = _preferredLanguage;
    _text.addListener(_onHostChanged);
    widget.day?.controller.addListener(_onDayChanged);
    _hours = Timer.periodic(const Duration(seconds: 10), (_) => _checkHours());
  }

  @override
  void didUpdateWidget(EventRoom oldWidget) {
    super.didUpdateWidget(oldWidget);
    final before = oldWidget.day?.controller;
    final now = widget.day?.controller;
    if (before != now) {
      before?.removeListener(_onDayChanged);
      now?.addListener(_onDayChanged);
    }
    if (oldWidget.joined != widget.joined) {
      // Attends in person until they follow the video. The prayer requests,
      // now there, must not take the page from the tab they are on.
      _attendsOnline = false;
      _onlyLandedOnStream = false;
      _tab ??= _shownTab;
    }
    final text = widget.text;
    if (text != null) {
      if (!identical(oldWidget.text?.context, text.context)) _handOver(text);
      _keptText = text;
    }
  }

  /// Gives the open reader [text] in the place of the same one opened before
  /// joining, or leaving, so that what it finishes counts, or stops to.
  void _handOver(EventRoomText text) {
    // Not while the tree builds: the reader listens to it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final open = _text.navigationContext;
      if (!mounted || open == null || widget.text != text) return;
      final index = open.currentTextIndex ?? -1;
      final next = text.at(index)?.item;
      if (next == null ||
          !listEquals(_textIdsOf(_text.item!), _textIdsOf(next))) {
        return;
      }
      _text.handOver(
        next,
        text.context.copyWith(
          currentTextIndex: index,
          targetSegmentId: open.targetSegmentId,
        ),
      );
    });
  }

  static List<String> _textIdsOf(PlanTextItem item) => [
    for (final source in item.sources) source.textId,
  ];

  @override
  void dispose() {
    ScreenWakelock.release(this);
    widget.day?.controller.removeListener(_onDayChanged);
    _text.removeListener(_onHostChanged);
    _text.dispose();
    _pages?.dispose();
    _infoReplays.dispose();
    _hours.cancel();
    super.dispose();
  }

  /// The event as the page that opened the room had it, if it did.
  GroupEvent? _eventAsOpened() {
    final detail = groupEventDetailProvider(widget.eventId);
    return widget.event ??
        (ref.exists(detail)
            ? ref.read(detail).valueOrNull?.fold((_) => null, (event) => event)
            : null);
  }

  GroupEventMode _startMode() {
    // Looked back on: the recording when there is one, else the text.
    if (widget.readOnly) {
      return widget.online ? GroupEventMode.video : GroupEventMode.text;
    }
    return eventStartMode(
      event: _eventAsOpened(),
      online: widget.online,
      last:
          widget.joined
              ? ref.read(eventLastViewProvider).of(widget.eventId)
              : null,
      now: DateTime.now(),
      joined: widget.joined,
    );
  }

  // ── How the person attends ─────────────────────────────────────────────

  /// Counts someone who joined a hybrid event in person as online, once they
  /// follow its video or sound. Tried again the next time when it fails.
  /// Never for someone who has not joined: this would join them.
  Future<void> _attendOnline() async {
    final event = _event(listen: false);
    if (!_takesPart || _attendsOnline || event == null) return;
    if (!isGroupEventHybrid(event)) return;
    _attendsOnline = true;
    final container = ProviderScope.containerOf(context, listen: false);
    const online = GroupEventParticipationType.online;
    final result = await container
        .read(groupProfileRepositoryProvider)
        .joinGroupEvent(event.id, participationType: online);
    result.fold((_) => _attendsOnline = false, (_) {
      container
          .read(groupEventAnalyticsProvider)
          .eventParticipationChanged(
            eventId: event.id,
            groupId: event.groupId,
            participation: online,
          );
      container.invalidate(groupEventDetailProvider(event.id));
      container.invalidate(groupEventParticipantsProvider(event.id));
      if (event.groupId.isNotEmpty) {
        container.invalidate(groupEventsProvider(event.groupId));
      }
    });
  }

  /// Someone who waited for the start under the countdown attends online
  /// once the stream is on. Before that they only looked.
  void _attendOnceLive(GroupEvent? event, {required bool watching}) {
    if (event == null || _attendsOnline || !_takesPart) return;
    if (_onlyLandedOnStream) return;
    if (!watching || !event.isLiveAt(DateTime.now())) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_attendOnline());
    });
  }

  /// Where the event is in its hours: whether it has started at all, and
  /// whether it is on.
  static (bool, bool) _hoursOf(GroupEvent? event) {
    final now = DateTime.now();
    final start = event?.startDate;
    return (
      start == null || !now.isBefore(start),
      event?.isLiveAt(now) ?? false,
    );
  }

  void _checkHours() {
    if (_shownHours != _hoursOf(_event(listen: false))) setState(() {});
  }

  void _onHostChanged() {
    if (mounted) setState(() {});
  }

  void _onDayChanged() {
    if (!mounted) return;
    setState(() {
      // A text arriving late must not take the page from an open task.
      if (widget.day?.controller.isOpen ?? false) _tab ??= EventRoomTab.day;
    });
  }

  // ── The text ───────────────────────────────────────────────────────────

  /// Opens the text the first time its tab shows, not before: someone who
  /// came for the video may never read it.
  void _openTextWhenShown(EventRoomTab? tab) {
    if (_didOpenText || tab != EventRoomTab.text) return;
    _didOpenText = true;
    // Not while the tree builds: opening changes the live provider.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openText();
    });
  }

  void _openText() {
    final text = _roomText;
    if (text == null || _text.isOpen) return;
    _didOpenText = true;
    // Before the reader mounts, so it does not start by jumping to the live
    // verse of a page that is not following.
    _syncFollowing(_shownMode ?? _mode);
    unawaited(
      _text.open<void>(text.item, text.context).then((_) => _onTextClosed()),
    );
    unawaited(_placeByLive(ref.read(recitationLiveProvider(widget.eventId))));
  }

  /// Finish on the last page: on to the day's other tasks, or out when the
  /// text was all there is.
  void _onTextClosed() {
    if (!mounted) return;
    if (widget.day != null) {
      setState(() => _tab = EventRoomTab.day);
    } else {
      _leave();
    }
  }

  /// Opens the text the operator is on, once, when the room says so as the
  /// page opens, or as it starts to follow. Later moves are the reader's to
  /// follow, and someone not following is not moved.
  Future<void> _placeByLive(RecitationLiveState live) async {
    final position = live.position;
    final text = _roomText;
    if (_didPlaceByLive || position == null || text == null) return;
    if (!_text.isOpen || !live.isFollowing) return;
    _didPlaceByLive = true;
    final items = text.context.planTextItems ?? const [];
    if (items.length < 2) return;
    var index = planItemIndexForLiveEditions(
      items: items,
      liveTextId: position.textId,
    );
    if (index < 0) {
      final generation = _text.generation;
      final editions = await liveTextEditionIds(
        ref,
        position.textId,
        text.languages,
      );
      if (!mounted || _text.generation != generation) return;
      if (!ref.read(recitationLiveProvider(widget.eventId)).isFollowing) {
        _didPlaceByLive = false;
        return;
      }
      index = planItemIndexForLiveEditions(
        items: items,
        liveTextId: position.textId,
        editionIds: editions,
      );
    }
    if (index == _text.navigationContext?.currentTextIndex) return;
    final target = text.at(
      index,
      segmentId:
          index >= 0 && items[index].hasSourceText(position.textId)
              ? position.segmentId
              : null,
    );
    if (target == null || !_text.isOpen) return;
    _text.replace(target.item, target.context);
  }

  /// Only the text mode follows the recitation: with the stream on, the page
  /// under it stays where the reader left it.
  void _syncFollowing(GroupEventMode mode) {
    final follow = mode == GroupEventMode.text;
    if (_followsLive == follow) return;
    final provider = recitationLiveProvider(widget.eventId);
    final live = ref.read(provider);
    final notifier = ref.read(provider.notifier);
    if (!follow) {
      notifier.stopFollowing();
    } else if (_followsLive != null || live.isOff) {
      // Off from the start: left on the video a moment ago, and back before
      // the connection was let go.
      notifier.resumeFollowing();
    }
    _followsLive = follow;
  }

  // ── The stream ─────────────────────────────────────────────────────────

  GroupEventLanguageKey get _liveKey => (
    eventId: widget.eventId,
    language: _liveLanguage,
  );

  /// The event as last fetched in the stream language, or as the page that
  /// opened the room knew it. Watched from build; [listen] false reads it
  /// once from a tap handler.
  GroupEvent? _event({bool listen = true}) {
    final provider = groupEventInLanguageProvider(_liveKey);
    final async = listen ? ref.watch(provider) : ref.read(provider);
    return async.valueOrNull?.fold((_) => null, (event) => event) ??
        widget.event;
  }

  /// Whether the live stream, if any, is known, so it can be told apart
  /// from the recordings.
  bool _knowsStream(_LiveStatus live) =>
      live != _LiveStatus.loading && live != _LiveStatus.failed;

  /// Sticky per language once a stream was seen, so a language without one
  /// keeps the switch reachable. A failed request is `failed`, never
  /// `none`, so a network blip cannot hide an active stream. Only a
  /// successful answer with no stream, in a language that had one, lets
  /// the page leave the live state: that stream really is over. The link
  /// stays on the event after it ends, so an event already over when the
  /// page opens has no live stream; its link is one of the recordings.
  _LiveStatus _liveStatus() {
    _settleLanguage();
    final eventAsync = ref.watch(groupEventInLanguageProvider(_liveKey));
    final either = eventAsync.valueOrNull;
    if (either == null) {
      if (_liveStreams.isNotEmpty) return _LiveStatus.live;
      return eventAsync.hasError ? _LiveStatus.failed : _LiveStatus.loading;
    }
    final status = either.fold(
      (failure) =>
          failure is NotFoundFailure ? _LiveStatus.none : _LiveStatus.failed,
      (event) {
        final videoId = GroupEventLiveUtils.videoIdOf(event);
        if (videoId == null) return _LiveStatus.none;
        // One seen live earlier in this visit keeps playing past the end
        // rather than restarting as a replay mid-session.
        if (_liveStreams.isEmpty &&
            GroupEventLiveUtils.hasEnded(event, DateTime.now())) {
          return _LiveStatus.none;
        }
        _liveStreams[_liveLanguage] = videoId;
        return _LiveStatus.live;
      },
    );
    if (status == _LiveStatus.none) _liveStreams.remove(_liveLanguage);
    // A stream seen under a language the event does not have was the
    // backend's English fallback, or its link is gone: nothing asks in that
    // language again, so it would keep the page live for good.
    final languages = _streamLanguages;
    if (languages != null && status != _LiveStatus.failed) {
      _liveStreams.removeWhere(
        (code, _) => code != _liveLanguage && !languages.contains(code),
      );
    }
    if (_liveStreams.isNotEmpty) return _LiveStatus.live;
    // No stream in this language, but another may have one: wait for the list
    // rather than start a recording in its place.
    if (status == _LiveStatus.none && languages == null && _languagesLoading) {
      return _LiveStatus.loading;
    }
    return status;
  }

  /// The event with its videos in every language, once it has loaded.
  GroupEvent? _eventInAllLanguages() => ref
      .watch(groupEventAllLanguagesProvider(widget.eventId))
      .valueOrNull
      ?.fold((_) => null, (event) => event);

  /// Under the video of an event that is over: "Ended 7 weeks ago · 340
  /// plays", the plays being those of the video on screen.
  String _endedLabel(GroupEvent event, EventReplay? replay) {
    final videoId = replay?.videoId ?? _liveStreams[_liveLanguage];
    final inAllLanguages = _eventInAllLanguages();
    final plays =
        videoId == null
            ? null
            : GroupEventLiveUtils.viewCountOf(event, videoId) ??
                (inAllLanguages == null
                    ? null
                    : GroupEventLiveUtils.viewCountOf(inAllLanguages, videoId));
    return [
      groupEventStatusLabel(context.l10n, event, DateTime.now()) ?? '',
      if (plays != null)
        groupEventPlaysLabel(context.l10n, plays, intlFormatLocaleOf(context)),
    ].join(' · ');
  }

  /// Whether the event's languages are being asked for, as opposed to having
  /// failed.
  bool get _languagesLoading =>
      ref.watch(groupEventStreamLanguagesProvider(widget.eventId)).isLoading;

  /// Settles [_liveLanguage] on a language the event streams in. Runs on
  /// every build, whether or not a stream was found: the backend falls back
  /// to English only, so an event without English has no stream in any other
  /// missing language. A failed refresh keeps the languages last known.
  void _settleLanguage() {
    _streamLanguages =
        ref
            .watch(groupEventStreamLanguagesProvider(widget.eventId))
            .valueOrNull ??
        _streamLanguages;
    _liveLanguage = GroupEventLiveUtils.pickLanguage(
      _streamLanguages ?? const [],
      _preferredLanguage,
    );
  }

  /// The languages on offer at the top: the stream's while it is on, the
  /// recordings' once the event is over.
  EventRoomLanguages? _languages(_LiveStatus live) {
    if (live != _LiveStatus.live) {
      if (!widget.readOnly) return null;
      if (widget.day != null) {
        final recorded = widget.recordingLanguages;
        if (recorded == null) return null;
        return EventRoomLanguages(
          selected: recorded.selected,
          available: recorded.available,
          onChanged: (language) {
            // One picked from the menu is in the language left behind.
            setState(() => _replay = null);
            recorded.onChanged(language);
          },
        );
      }
    }
    return EventRoomLanguages(
      selected: _liveLanguage,
      available: _streamLanguages ?? const [],
      onChanged:
          (language) => setState(() {
            _preferredLanguage = language;
            if (widget.readOnly) _replay = null;
          }),
    );
  }

  void _retryLiveEvent() {
    ref.invalidate(groupEventInLanguageProvider(_liveKey));
    ref.invalidate(groupEventAllLanguagesProvider(widget.eventId));
  }

  /// What the event is and who takes part, over the page: the stream plays on.
  /// The recordings are on offer once the live one can be told from them.
  void _openInfo(GroupEvent? event) {
    showEventInfoSheet(
      context,
      eventId: widget.eventId,
      event: event,
      replays: _infoReplays,
      onReplay: _openReplay,
      onLeft: widget.onLeft,
    );
  }

  void _openReplay(EventReplay replay) {
    if (!mounted) return;
    // Picked while reading: on to the video.
    if (_shownMode == GroupEventMode.text) _selectMode(GroupEventMode.video);
    setState(() => _replay = replay);
    ref
        .read(groupEventAnalyticsProvider)
        .eventReplayOpened(
          eventId: widget.eventId,
          groupId: _event(listen: false)?.groupId ?? '',
          dayNumber: replay.dayNumber,
          session: replay.session,
          videoId: replay.videoId,
        );
  }

  /// Keeps the open info's list as the room's: a stream that ends while it is
  /// open becomes a recording, and another day's recordings may load.
  void _showInInfo(List<EventReplay> replays, EventReplay? selected) {
    bool isShown() =>
        _infoReplays.value.selected == selected &&
        listEquals(_infoReplays.value.all, replays);
    if (isShown()) return;
    // Not while the tree builds: the sheet listens to it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _infoReplays.value = (all: replays, selected: selected);
    });
  }

  bool _hasBegun(GroupEvent? event) {
    final rule = widget.dayHasBegun;
    if (rule != null) return rule(event);
    final start = event?.startDate;
    return start == null || !DateTime.now().isBefore(start);
  }

  /// Whether a stream can be expected: joined online, or an event that has
  /// an online side.
  bool _mayStream(GroupEvent? event) =>
      widget.online ||
      (event != null &&
          (isGroupEventHybrid(event) || isGroupEventOnline(event)));

  /// Whether there is something to listen to: the stream, once the event has
  /// started, or a recording. Before that there is only the countdown.
  bool _hasSound(_LiveStatus live, GroupEvent? event, EventReplay? replay) {
    if (replay != null) return true;
    final (started, _) = _hoursOf(event);
    if (!started) return false;
    // Not known yet counts, for the switch not to grow once it is.
    return live != _LiveStatus.none;
  }

  /// Whether [mode] follows what happens now: the stream, or the text as it
  /// is recited. Not a recording, nor anything outside the event's hours.
  bool _isLive(
    GroupEventMode mode, {
    required _LiveStatus live,
    required GroupEvent? event,
    required EventReplay? replay,
  }) {
    final (_, on) = _hoursOf(event);
    if (!on) return false;
    if (mode != GroupEventMode.text) {
      return live == _LiveStatus.live && replay == null;
    }
    return live == _LiveStatus.live ||
        _roomText != null &&
            ref.watch(
              recitationLiveProvider(
                widget.eventId,
              ).select((state) => state.hasPosition),
            );
  }

  /// Whether there is, or may still be, something to watch or listen to.
  bool _hasStream(
    _LiveStatus live,
    GroupEvent? event,
    List<EventReplay>? replays,
  ) {
    if (live == _LiveStatus.live || _replay != null || _autoReplay != null) {
      return true;
    }
    // Not known yet: only someone who came for the video sees its place.
    if (!_knowsStream(live) || replays == null) {
      return widget.online || _mode != GroupEventMode.text;
    }
    if (replays.isNotEmpty) return true;
    // The link often comes minutes before, or after, the start: until the
    // event is over, one that streams keeps its countdown.
    return event != null &&
        _mayStream(event) &&
        !GroupEventLiveUtils.hasEnded(event, DateTime.now());
  }

  // ── What shows ─────────────────────────────────────────────────────────

  /// The mode on screen as of the last build.
  GroupEventMode? _shownMode;

  /// The tab on screen as of the last build.
  EventRoomTab? _shownTab;

  void _selectMode(GroupEventMode mode) {
    final wasReading = (_shownMode ?? _mode) == GroupEventMode.text;
    final isReading = mode == GroupEventMode.text;
    setState(() {
      _mode = mode;
      // Listening is asking for the sound; so is the video, for whoever can
      // follow the event from elsewhere.
      if (mode == GroupEventMode.audio ||
          mode == GroupEventMode.video && _mayStream(_event(listen: false))) {
        _unmuted = true;
      }
      // Between reading and the stream, on to that mode's own tab; but the
      // stream does not close a task someone has open.
      final taskOpen = widget.day?.controller.isOpen ?? false;
      if (isReading || (wasReading && !taskOpen)) _tab = null;
    });
    if (_takesPart) {
      ref.read(eventLastViewProvider).save(widget.eventId, mode);
    }
    _onlyLandedOnStream = false;
    if (!isReading) unawaited(_attendOnline());
    // Finished and closed earlier in this visit: it opens again.
    if (isReading) _openText();
  }

  void _selectTab(EventRoomTab tab) {
    setState(() => _tab = tab);
    if (tab == EventRoomTab.text) _openText();
  }

  /// The tab a mode starts on: the text to read, the prayer requests with
  /// the video or the sound. Those are closed after the event, so a finished
  /// one starts on the text. Null while that is not known yet, so no other
  /// tab shows only to be left again.
  EventRoomTab? _startTab(
    GroupEventMode mode,
    List<EventRoomTab> tabs, {
    required bool requestsUnknown,
  }) {
    if (mode != GroupEventMode.text && !widget.readOnly) {
      if (tabs.contains(EventRoomTab.requests)) return EventRoomTab.requests;
      if (requestsUnknown) return null;
    }
    return _textLoading ? null : tabs.firstOrNull;
  }

  // ── The pages ──────────────────────────────────────────────────────────

  /// Has the pages match [tabs] and move to [tab]; [jump] without a slide.
  TabController _syncPages(
    List<EventRoomTab> tabs,
    EventRoomTab tab, {
    required bool jump,
  }) {
    final index = tabs.indexOf(tab);
    final before = _pages;
    if (before != null && listEquals(_pageTabs, tabs)) {
      if (before.index != index) {
        // Not while the tree builds: the pages listen to it.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _pages != before || before.index == index) return;
          before.animateTo(index, duration: jump ? Duration.zero : null);
        });
      }
      return before;
    }
    final pages = TabController(
      length: tabs.length,
      initialIndex: index,
      animationDuration: _slide,
      vsync: this,
    );
    pages.addListener(_onPageChanged);
    pages.animation!.addListener(_onSwipe);
    _pages = pages;
    _pageTabs = tabs;
    if (before != null) {
      // The pages still use it for this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
    }
    return pages;
  }

  /// A swipe came to rest on another page.
  void _onPageChanged() {
    final pages = _pages;
    if (!mounted || pages == null || pages.indexIsChanging) return;
    final tab = _pageTabs[pages.index];
    if (tab != _shownTab) _selectTab(tab);
  }

  /// The text opens as soon as a swipe brings its page in, not once there.
  void _onSwipe() {
    final pages = _pages;
    if (!mounted || pages == null || pages.indexIsChanging) return;
    if (_shownTab == EventRoomTab.text || pages.offset == 0) return;
    final index = _pageTabs.indexOf(EventRoomTab.text);
    if (index < 0 || (pages.animation!.value - index).abs() >= 0.95) return;
    _openText();
  }

  Future<void> _leave() async {
    if (!mounted || _leaving) return;
    _leaving = true;
    // Asks the page's own PopScope, which sends someone signed out to login.
    final left = await Navigator.maybePop(context);
    if (!mounted) return;
    // Opened via deep link with no route beneath: go home.
    if (!left) context.go(AppRoutes.home);
    _leaving = !(ModalRoute.of(context)?.isCurrent ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final live = _liveStatus();
    final event = _event();
    _shownHours = _hoursOf(event);
    // Until the event has loaded, nothing says which video is the live
    // stream, so the menu waits rather than offer it as a replay.
    final replays =
        _knowsStream(live)
            ? widget.replaysOf(event, _liveStreams.values)
            : const <EventReplay>[];
    // Live wins while it is on; a recording is then opt-in from the menu.
    // Once the stream is gone, a past day plays its own first session, and
    // so does today after the event has begun. Before it begins the
    // countdown keeps the slot; recordings wait in the menu.
    if (live != _LiveStatus.none) {
      _autoReplay = null;
    } else if (replays != null) {
      _autoReplay =
          replays.isNotEmpty && _hasBegun(event) ? replays.first : null;
    }
    final replay = _replay ?? _autoReplay;

    final day = widget.day;
    final tabs = [
      if (_roomText != null) EventRoomTab.text,
      if (day != null && !_textLoading) EventRoomTab.day,
      // After the event too, to read them and pray. The server keeps them to
      // those who joined.
      if (Brand.featurePrayerRequests &&
          (event?.chatEnabled ?? false) &&
          widget.joined)
        EventRoomTab.requests,
    ];
    final hasStream = _hasStream(live, event, replays);
    final hasReading = _textLoading || _roomText != null || day != null;
    final modes = [
      if (hasReading || !hasStream) GroupEventMode.text,
      if (hasStream) GroupEventMode.video,
      if (hasStream && _hasSound(live, event, replay)) GroupEventMode.audio,
    ];
    final mode =
        modes.contains(_mode)
            ? _mode
            // The sound is still to come: its countdown is the video's.
            : _mode == GroupEventMode.audio && hasStream
            ? GroupEventMode.video
            : modes.first;
    final tab =
        tabs.contains(_tab)
            ? _tab
            : _startTab(
              mode,
              tabs,
              requestsUnknown:
                  widget.joined &&
                  event == null &&
                  live == _LiveStatus.loading &&
                  Brand.featurePrayerRequests,
            );
    _showInInfo(
      replays ?? const [],
      mode == GroupEventMode.text ? null : replay,
    );
    final modeChanged = _shownMode != null && _shownMode != mode;
    _shownMode = mode;
    _shownTab = tab;
    _openTextWhenShown(tab);
    _attendOnceLive(
      event,
      watching:
          mode != GroupEventMode.text &&
          live == _LiveStatus.live &&
          replay == null,
    );

    if (_roomText != null) {
      final provider = recitationLiveProvider(widget.eventId);
      ref.listen(provider, (_, next) => unawaited(_placeByLive(next)));
      if (_didOpenText && _followsLive != (mode == GroupEventMode.text)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _syncFollowing(_shownMode ?? _mode);
        });
      }
    }

    final dayTaskOpen =
        tab == EventRoomTab.day && (day?.controller.isOpen ?? false);
    // A commentary / versions panel needs the room: the video drops to
    // sound until it closes.
    final panelOpen =
        (tab == EventRoomTab.text && _text.isPanelOpen) ||
        (dayTaskOpen && day!.controller.isPanelOpen);
    final audioOnly = mode == GroupEventMode.audio || panelOpen;

    return PopScope(
      canPop: !dayTaskOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) day?.controller.close();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: GroupEventStreamRefresher(
            eventId: widget.eventId,
            language: _liveLanguage,
            enabled: _mayStream(event),
            showsStream: live != _LiveStatus.none,
            // The bar and the tabs slide away while what is under them scrolls
            // down, and come back on the way up or at a tap.
            child: HideOnScrollDown(
              view: (mode, tab, dayTaskOpen),
              showOnTap: true,
              builder:
                  (context, hidden) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SlideAwayHeader(
                        visible: !hidden,
                        duration: _slide,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: _buildBar(
                            event,
                            live: live,
                            replay: replay,
                            modes: modes,
                            mode:
                                mode != GroupEventMode.text &&
                                        audioOnly &&
                                        modes.contains(GroupEventMode.audio)
                                    ? GroupEventMode.audio
                                    : mode,
                            onBack:
                                dayTaskOpen ? day!.controller.close : _leave,
                          ),
                        ),
                      ),
                      if (mode != GroupEventMode.text)
                        _buildStage(
                          event,
                          live: live,
                          replay: replay,
                          audioOnly: audioOnly,
                        ),
                      // An open task has its own close bar in the tabs' place, and
                      // one plan alone needs no tab.
                      if ((tabs.isNotEmpty || _textLoading) &&
                          !dayTaskOpen &&
                          !(tabs.length == 1 && tab == EventRoomTab.day))
                        SlideAwayHeader(
                          visible: !hidden,
                          duration: _slide,
                          // Empty until the text is in, so no tab shows alone only
                          // to be moved over by the others.
                          child:
                              _textLoading
                                  ? const SizedBox(height: _tabsHeight)
                                  : _buildTabs(event, tabs, tab, mode: mode),
                        ),
                      Expanded(
                        child: _buildBody(
                          tabs,
                          tab,
                          dayTaskOpen: dayTaskOpen,
                          jump: modeChanged,
                        ),
                      ),
                    ],
                  ),
            ),
          ),
        ),
      ),
    );
  }

  static const _slide = Duration(milliseconds: 250);

  Widget _buildBar(
    GroupEvent? event, {
    required _LiveStatus live,
    required EventReplay? replay,
    required List<GroupEventMode> modes,
    required GroupEventMode mode,
    required VoidCallback onBack,
  }) {
    final backButton = SizedBox(
      width: kToolbarHeight,
      child: IconButton(
        icon: const Icon(AppAssets.arrowLeft),
        tooltip: context.l10n.back,
        onPressed: onBack,
      ),
    );
    final streaming = mode != GroupEventMode.text;
    final languages = _languages(live);
    return AppBar(
      primary: false,
      toolbarHeight: _barHeight,
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      elevation: 0,
      title: GroupEventLiveBar(
        height: _barHeight,
        start: [backButton],
        toggle:
            // Nothing to switch between.
            modes.length < 2
                ? const SizedBox.shrink()
                : GroupEventModeSwitch(
                  modes: modes,
                  mode: mode,
                  live: _isLive(mode, live: live, event: event, replay: replay),
                  onChanged: _selectMode,
                ),
        end: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (streaming &&
                languages != null &&
                languages.available.length > 1)
              Flexible(
                child: GroupEventLanguageDropdown(
                  language: languages.selected,
                  languages: languages.available,
                  onChanged: languages.onChanged,
                ),
              ),
            IconButton(
              icon: const Icon(AppAssets.about),
              tooltip: context.l10n.event_info_button,
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              padding: EdgeInsets.zero,
              onPressed: () => _openInfo(event),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStage(
    GroupEvent? event, {
    required _LiveStatus live,
    required EventReplay? replay,
    required bool audioOnly,
  }) {
    final title = event?.title.trim() ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupEventLiveHeader(
          eventId: widget.eventId,
          language: _liveLanguage,
          audioOnly: audioOnly,
          fallbackTitle: title.isNotEmpty ? title : widget.title,
          showsStream: live != _LiveStatus.none,
          // The hall has the sound of what is on now, not of a recording.
          muted: !widget.online && !_unmuted && replay == null,
          onUnmute: () => setState(() => _unmuted = true),
          replay:
              replay == null
                  ? null
                  : GroupEventReplay(
                    videoId: replay.videoId,
                    title: EventReplays.label(
                      context.l10n,
                      Localizations.localeOf(context).languageCode,
                      replay,
                    ),
                  ),
          notStartedBackground: widget.cover,
        ),
        if (event != null &&
            event.phaseAt(DateTime.now()) == GroupEventPhase.ended)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              _endedLabel(event, replay),
              strutStyle: context.tibetanStrutStyle(13, compact: true),
              style: TextStyle(
                fontSize: 13,
                color:
                    Theme.of(context).brightness == Brightness.dark
                        ? AppColors.textTertiaryDark
                        : AppColors.textSecondary,
              ),
            ),
          ),
        // Only a picked recording can go back; with no stream the day's
        // own session plays and there is no "live".
        if (_replay != null && live == _LiveStatus.live)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: GroupEventBackToLivePill(
                onTap: () => setState(() => _replay = null),
              ),
            ),
          ),
        if (live == _LiveStatus.failed)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.something_went_wrong,
                    style: TextStyle(color: Colors.red[600]),
                  ),
                ),
                const SizedBox(width: 12),
                TextButton(
                  onPressed: _retryLiveEvent,
                  child: Text(context.l10n.retry),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildTabs(
    GroupEvent? event,
    List<EventRoomTab> tabs,
    EventRoomTab? selected, {
    required GroupEventMode mode,
  }) {
    final l10n = context.l10n;
    // Adding or deleting a request moves the room's live count; the event's
    // own is only where it starts.
    final requests =
        tabs.contains(EventRoomTab.requests)
            ? ref.watch(
                  prayerRequestCountProvider(
                    PrayerRoomScope.event(widget.eventId),
                  ),
                ) ??
                event?.prayerRequestCount ??
                0
            : 0;
    // Only the text mode follows the recitation; under the video or the sound
    // the text stays where the reader left it.
    final live =
        mode == GroupEventMode.text &&
        tabs.contains(EventRoomTab.text) &&
        ref.watch(
          recitationLiveProvider(widget.eventId).select((s) => s.hasPosition),
        );
    return SizedBox(
      height: _tabsHeight,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final (index, tab) in tabs.indexed) ...[
                    if (index > 0) const SizedBox(width: 8),
                    switch (tab) {
                      EventRoomTab.text => EventRoomTabPill(
                        label: l10n.event_live_tab_text,
                        selected: tab == selected,
                        onTap: () => _selectTab(tab),
                        trailing: live ? const LiveDot(size: 6) : null,
                      ),
                      EventRoomTab.day => EventRoomTabPill(
                        label: l10n.event_room_plan,
                        selected: tab == selected,
                        onTap: () => _selectTab(tab),
                      ),
                      EventRoomTab.requests => EventRoomTabPill(
                        label: l10n.event_prayer_requests,
                        // Its name is too long to share the row.
                        icon: tabs.length > 1 ? AppAssets.handsPraying : null,
                        count: requests,
                        selected: tab == selected,
                        onTap: () => _selectTab(tab),
                      ),
                    },
                  ],
                ],
              ),
            ),
          ),
          if (selected == EventRoomTab.text && _text.isOpen) ...[
            ReaderFontSizeButton(
              onPressed: () => _text.headerActions?.openFontSize(),
            ),
            ReaderLanguagesButton(
              onPressed: () => _text.headerActions?.openLanguages(),
            ),
            const SizedBox(width: 4),
          ],
        ],
      ),
    );
  }

  Widget _buildBody(
    List<EventRoomTab> tabs,
    EventRoomTab? tab, {
    required bool dayTaskOpen,
    required bool jump,
  }) {
    if (tab == null) {
      // Nothing under the stream, or not known yet.
      if (tabs.isEmpty && !_textLoading) return const SizedBox.shrink();
      return const SingleChildScrollView(
        physics: NeverScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: DayContentSkeleton(),
      );
    }
    final pages = _syncPages(tabs, tab, jump: jump);
    return TabBarView(
      controller: pages,
      // An open task has swipes of its own, and no tabs above it.
      physics: dayTaskOpen ? const NeverScrollableScrollPhysics() : null,
      children: [
        for (final (index, tab) in tabs.indexed)
          // The text and the days stay mounted under the other tabs and keep
          // their place. The requests do not: leaving them is what marks them
          // as seen.
          tab == EventRoomTab.requests
              ? KeyedSubtree(key: ValueKey(tab), child: _buildRequests())
              : _KeptTab(
                key: ValueKey(tab),
                position: pages.animation!,
                index: index,
                child: tab == EventRoomTab.text ? _buildText() : _buildDay(),
              ),
      ],
    );
  }

  Widget _buildText() => PlanEmbeddedScope(
    controller: _text,
    child: PlanEmbeddedPanel(controller: _text),
  );

  Widget _buildDay() {
    final day = widget.day!;
    return PlanEmbeddedScope(
      controller: day.controller,
      child:
          day.controller.isOpen
              ? PlanEmbeddedPanel(controller: day.controller)
              : Builder(
                builder:
                    (context) => day.builder(
                      context,
                      () => _selectTab(EventRoomTab.text),
                    ),
              ),
    );
  }

  Widget _buildRequests() => NotificationListener<ScrollUpdateNotification>(
    onNotification: (notification) {
      // The list itself, not a row's own scrolling.
      if (notification.depth == 0 &&
          notification.metrics.axis == Axis.vertical) {
        _requestsOffset = notification.metrics.pixels;
      }
      return false;
    },
    child: GroupEventPrayerRequestsTab(
      eventId: widget.eventId,
      // Shown with the stream, or asked for.
      source: _tab == null ? 'event_room_start' : 'event_room_tab',
      initialScrollOffset: _requestsOffset,
    ),
  );
}

/// A page that stays alive while another shows, taking no focus or frames
/// once it is out of view.
class _KeptTab extends StatefulWidget {
  const _KeptTab({
    super.key,
    required this.position,
    required this.index,
    required this.child,
  });

  /// Where the pages are, in tabs from the first.
  final Animation<double> position;
  final int index;
  final Widget child;

  @override
  State<_KeptTab> createState() => _KeptTabState();
}

class _KeptTabState extends State<_KeptTab> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return AnimatedBuilder(
      animation: widget.position,
      builder: (context, child) {
        final inView = (widget.position.value - widget.index).abs() < 1;
        return TickerMode(
          enabled: inView,
          child: ExcludeFocus(excluding: !inView, child: child!),
        );
      },
      child: widget.child,
    );
  }
}
