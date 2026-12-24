import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps an event's stream link and language list current while [child]
/// shows, whether or not the stream itself is on screen: someone following
/// by the text learns of a stream that starts late too.
class GroupEventStreamRefresher extends ConsumerStatefulWidget {
  const GroupEventStreamRefresher({
    super.key,
    required this.eventId,
    required this.language,
    required this.child,
    this.enabled = true,
    this.showsStream = true,
  });

  final String eventId;
  final String language;
  final Widget child;

  /// False for an event that does not stream: there is no link to wait for.
  final bool enabled;

  /// False once the event is over: its link stays on the event, but the
  /// stream is a recording by then.
  final bool showsStream;

  @override
  ConsumerState<GroupEventStreamRefresher> createState() =>
      _GroupEventStreamRefresherState();
}

class _GroupEventStreamRefresherState
    extends ConsumerState<GroupEventStreamRefresher> {
  // The stream link is often attached after the start time, so keep asking
  // while the event is on.
  static const _retryInterval = Duration(seconds: 30);

  // A language can be added, or a new session's link take over, while a
  // stream plays.
  static const _languagesInterval = Duration(minutes: 2);

  /// Whether the event had a stream when last loaded, in any language: the
  /// old one keeps playing while another language loads.
  bool _hasStream = false;
  DateTime? _startsAt;
  DateTime? _endsAt;
  Timer? _retry;

  /// Refreshes the stream link and the language list while a stream plays.
  Timer? _languagesRefresh;
  Duration? _languagesRefreshIn;

  /// Fires at the start, when the retry window opens.
  Timer? _startCheck;
  DateTime? _startCheckAt;

  GroupEventLanguageKey get _key => (
    eventId: widget.eventId,
    language: widget.language,
  );

  @override
  void dispose() {
    _retry?.cancel();
    _languagesRefresh?.cancel();
    _startCheck?.cancel();
    super.dispose();
  }

  /// Polls the link in the stream language and the event's language list
  /// together: before the start neither has a link yet, and a stream only
  /// in another language is found through the list.
  void _refresh() {
    if (!mounted) return;
    ref.invalidate(groupEventInLanguageProvider(_key));
    ref.invalidate(groupEventAllLanguagesProvider(widget.eventId));
  }

  /// Whether the stream link can still turn up at [now]: from the start until
  /// the event ends. Outside that window a poll only costs requests — an
  /// event that ended last month is never going to get a link.
  bool _inLiveWindow(DateTime now) {
    final start = _startsAt;
    if (start == null || now.isBefore(start)) return false;
    return now.isBefore(_endsAt ?? start.add(GroupEventLiveUtils.liveGrace));
  }

  void _syncRetry({required bool waiting}) {
    if (!waiting) {
      _retry?.cancel();
      _retry = null;
      return;
    }
    _retry ??= Timer.periodic(_retryInterval, (_) {
      // Stop on our own once the window closes; nothing else rebuilds us.
      if (_inLiveWindow(DateTime.now())) {
        _refresh();
      } else {
        _syncRetry(waiting: false);
      }
    });
  }

  /// Keeps the stream link and the language list current while a stream
  /// plays, when [_syncRetry] is not polling: a multi-day event adds a link
  /// for each session, and the newest one takes over (the player swaps to
  /// it). Sooner while the list is not known: without it there is no
  /// language menu.
  void _syncLanguagesRefresh({required bool playing, required bool known}) {
    if (!playing) {
      _languagesRefresh?.cancel();
      _languagesRefresh = null;
      _languagesRefreshIn = null;
      return;
    }
    final interval = known ? _languagesInterval : _retryInterval;
    if (_languagesRefreshIn == interval) return;
    _languagesRefresh?.cancel();
    _languagesRefreshIn = interval;
    _languagesRefresh = Timer.periodic(interval, (_) {
      if (_inLiveWindow(DateTime.now())) {
        _refresh();
      } else {
        _syncLanguagesRefresh(playing: false, known: known);
      }
    });
  }

  void _syncStartCheck({required bool waiting}) {
    final start = _startsAt;
    if (!waiting || start == null || !DateTime.now().isBefore(start)) {
      _startCheck?.cancel();
      _startCheck = null;
      _startCheckAt = null;
      return;
    }
    if (_startCheckAt == start) return;
    _startCheck?.cancel();
    _startCheckAt = start;
    _startCheck = Timer(start.difference(DateTime.now()), () {
      _startCheck = null;
      _startCheckAt = null;
      _refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final eventAsync = ref.watch(groupEventInLanguageProvider(_key));
    eventAsync.valueOrNull?.fold((_) => _hasStream = false, (event) {
      _hasStream = GroupEventLiveUtils.videoIdOf(event) != null;
      _startsAt = event.startDate;
      _endsAt = GroupEventLiveUtils.liveEndOf(event);
    });
    final languages = ref.watch(
      groupEventStreamLanguagesProvider(widget.eventId),
    );
    final playing = widget.showsStream && _hasStream;
    final fetching =
        (eventAsync.isLoading && !eventAsync.hasValue) ||
        (!playing && languages.isLoading && !languages.hasValue);
    // Keep asking for the stream link while a replay plays: once it turns
    // up, the page returns to the live stream on its own.
    final waiting = widget.enabled && !playing && !fetching;
    _syncStartCheck(waiting: waiting);
    final inLiveWindow = _inLiveWindow(DateTime.now());
    _syncRetry(waiting: waiting && inLiveWindow);
    _syncLanguagesRefresh(
      playing: playing && inLiveWindow,
      known: languages.hasValue,
    );
    return widget.child;
  }
}
