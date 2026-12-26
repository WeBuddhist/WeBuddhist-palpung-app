import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/error_state_widget.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_about.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_pages.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_participants.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_videos.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _InfoTab { about, participants }

/// What an event is: its title over the tabs About and "70 participants".
/// Fills the height it is given and scrolls as one, so it is a page's body
/// as well as the content of [showEventInfoSheet].
class EventInfoView extends ConsumerStatefulWidget {
  const EventInfoView({
    super.key,
    required this.eventId,
    this.event,
    this.replays = const [],
    this.selectedReplay,
    this.onReplay,
    this.onLeft,
    this.onPageChanged,
    this.header,
    this.scrollController,
  });

  final String eventId;

  /// The event as already known, shown until its detail has loaded.
  final GroupEvent? event;

  /// The recordings of the room it opened from, listed under Videos when
  /// [onReplay] can play them there.
  final List<EventReplay> replays;

  /// The one of [replays] that is playing.
  final EventReplay? selectedReplay;
  final ValueChanged<EventReplay>? onReplay;

  /// Runs once the person has left the event.
  final VoidCallback? onLeft;

  /// Tells whether a page of a row, as Videos, is open over About. Back then
  /// closes that page, which a [PopScope] around this one hears of too.
  final ValueChanged<bool>? onPageChanged;

  /// Above the title, and scrolling away with the content: a page's cover.
  final Widget? header;

  /// The sheet's own, when in one.
  final ScrollController? scrollController;

  @override
  ConsumerState<EventInfoView> createState() => _EventInfoViewState();
}

class _EventInfoViewState extends ConsumerState<EventInfoView> {
  ScrollController? _own;
  _InfoTab _tab = _InfoTab.about;

  /// What a row of About opened, over the tabs; null for the tabs.
  EventInfoPage? _page;
  bool _isLeaving = false;

  ScrollController get _scroll =>
      widget.scrollController ?? (_own ??= ScrollController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  void _show({_InfoTab? tab, EventInfoPage? page}) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    final hadPage = _page != null;
    setState(() {
      _tab = tab ?? _tab;
      _page = page;
    });
    if (hadPage != (page != null)) widget.onPageChanged?.call(page != null);
  }

  Future<void> _leave(GroupEvent event) async {
    if (_isLeaving) return;
    _isLeaving = true;
    final left = await confirmLeaveGroupEvent(
      context,
      event: event,
      onFailed: _showError,
    );
    _isLeaving = false;
    if (left && mounted) widget.onLeft?.call();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(groupEventDetailProvider(widget.eventId));
    final loaded = detail.valueOrNull;
    final event = loaded?.fold((_) => null, (event) => event) ?? widget.event;
    final header = widget.header;

    return PopScope(
      canPop: _page == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _page != null) _show();
      },
      child: CustomScrollView(
        controller: _scroll,
        // Also when it all fits: the sheet is dragged by its content.
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (header != null) SliverToBoxAdapter(child: header),
          if (event != null)
            ..._content(context, event)
          else
            SliverFillRemaining(
              hasScrollBody: false,
              child:
                  detail.hasError || loaded != null
                      ? ErrorStateWidget(
                        error:
                            loaded?.fold<Object?>((f) => f, (_) => null) ??
                            detail.error ??
                            const UnknownFailure(''),
                        onRetry:
                            () => ref.invalidate(
                              groupEventDetailProvider(widget.eventId),
                            ),
                      )
                      : const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  List<Widget> _content(BuildContext context, GroupEvent event) {
    // Watched here, not only in its tab: the tab says how many there are.
    final participants = ref.watch(groupEventParticipantsProvider(event.id));
    final videos = eventInfoVideos(
      event,
      replays: widget.onReplay == null ? const [] : widget.replays,
      inRoom: widget.onReplay != null,
    );
    final page = _page;
    return [
      PinnedHeaderSliver(
        child: ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child:
              page != null
                  ? _PageHeader(
                    title: page.title(context.l10n),
                    onBack: () => _show(),
                  )
                  : _TabsHeader(
                    title: event.title,
                    participants: _participantsLabel(
                      context.l10n,
                      event,
                      participants,
                    ),
                    selected: _tab,
                    onSelected: (tab) => _show(tab: tab),
                  ),
        ),
      ),
      if (page != null)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            eventScrollBottomPadding(context),
          ),
          sliver: SliverToBoxAdapter(
            child: switch (page) {
              EventInfoPage.accumulations => EventInfoAccumulations(
                event: event,
              ),
              EventInfoPage.videos => EventInfoVideos(
                event: event,
                videos: videos,
                selected: widget.selectedReplay,
                onReplay: widget.onReplay,
              ),
              EventInfoPage.links => EventInfoLinks(event: event),
            },
          ),
        )
      else if (_tab == _InfoTab.about)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            eventScrollBottomPadding(context),
          ),
          sliver: SliverToBoxAdapter(
            child: EventInfoAbout(
              event: event,
              videoCount: videos.length,
              onOpen: (page) => _show(page: page),
              onLeave: () => _leave(event),
            ),
          ),
        )
      else
        EventInfoParticipants(eventId: event.id, scrollController: _scroll),
    ];
  }

  /// "70 participants", or "70 attended" once over. The list has the newest
  /// count; until it is in, the event's own is shown.
  String _participantsLabel(
    AppLocalizations l10n,
    GroupEvent event,
    GroupEventParticipantsState participants,
  ) {
    final known =
        participants.participants.isNotEmpty ||
        (!participants.isLoading && participants.error == null);
    final count = known ? participants.total : event.participantCount;
    return event.isOverAt(DateTime.now())
        ? l10n.connect_event_participants_attended(count)
        : l10n.connect_event_participants_attending(count);
  }
}

class _TabsHeader extends StatelessWidget {
  const _TabsHeader({
    required this.title,
    required this.participants,
    required this.selected,
    required this.onSelected,
  });

  final String title;
  final String participants;
  final _InfoTab selected;
  final ValueChanged<_InfoTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final name = title.trim();
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.cardBorderDark : AppColors.grey100,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Semantics(
              header: true,
              child: Text(
                name.isNotEmpty ? name : l10n.connect_event_fallback_title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                strutStyle: context.tibetanStrutStyle(18, compact: true),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                _TabButton(
                  label: l10n.connect_event_tab_about,
                  selected: selected == _InfoTab.about,
                  onTap: () => onSelected(_InfoTab.about),
                ),
                const SizedBox(width: 24),
                _TabButton(
                  label: participants,
                  selected: selected == _InfoTab.participants,
                  onTap: () => onSelected(_InfoTab.participants),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color =
        selected
            ? (isDark ? AppColors.textPrimaryDark : AppColors.textPrimary)
            : (isDark ? AppColors.textTertiaryDark : AppColors.textSecondary);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 2,
                color: selected ? color : Colors.transparent,
              ),
            ),
          ),
          child: Text(
            label,
            strutStyle: context.tibetanStrutStyle(14, compact: true),
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

/// Over what a row of About opened: back to About, and what it is.
class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 4),
        IconButton(
          icon: const Icon(AppAssets.arrowLeft),
          tooltip: context.l10n.back,
          onPressed: onBack,
        ),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              strutStyle: context.tibetanStrutStyle(18, compact: true),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(width: 20),
      ],
    );
  }
}

/// The recordings a room has on offer, and the one that is playing.
typedef EventInfoReplays = ({List<EventReplay> all, EventReplay? selected});

/// [EventInfoView] in a sheet over the event, which plays on under it, and
/// whose recordings the sheet lists as [replays] has them at the time.
/// Picking a recording, or leaving the event, closes the sheet first.
Future<void> showEventInfoSheet(
  BuildContext context, {
  required String eventId,
  GroupEvent? event,
  ValueListenable<EventInfoReplays>? replays,
  ValueChanged<EventReplay>? onReplay,
  VoidCallback? onLeft,
}) {
  EventInfoReplays current() => replays?.value ?? (all: const [], selected: null);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder:
        (sheetContext) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.88,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          snap: true,
          builder: (context, scrollController) {
            // A messenger of its own: the page's would show under the sheet.
            return ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: ScaffoldMessenger(
                child: Scaffold(
                  resizeToAvoidBottomInset: false,
                  body: Column(
                    children: [
                      const _DragHandle(),
                      Expanded(
                        child: ListenableBuilder(
                          listenable: Listenable.merge([replays]),
                          builder:
                              (context, _) => EventInfoView(
                                eventId: eventId,
                                event: event,
                                replays: current().all,
                                selectedReplay: current().selected,
                                scrollController: scrollController,
                                onReplay:
                                    onReplay == null
                                        ? null
                                        : (replay) {
                                          Navigator.of(sheetContext).pop();
                                          onReplay(replay);
                                        },
                                onLeft: () {
                                  Navigator.of(sheetContext).pop();
                                  onLeft?.call();
                                },
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
  );
}

class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        margin: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
