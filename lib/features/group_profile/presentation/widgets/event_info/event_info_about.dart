import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/l10n/intl_format_locale.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/utils/tibetan_numerals.dart';
import 'package:flutter_pecha/core/widgets/network_circle_avatar.dart';
import 'package:flutter_pecha/core/widgets/verified_tick.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/connect/presentation/widgets/connect_expandable_caption.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_accumulator_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_post_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_link_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_time_format.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_pages.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_inline_markdown_view.dart';
import 'package:flutter_pecha/shared/utils/helper_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:markdown/markdown.dart' as md;

/// An event's About: its space, when and where, what it is, and rows to what
/// it holds. A row with nothing behind it does not show.
class EventInfoAbout extends ConsumerWidget {
  const EventInfoAbout({
    super.key,
    required this.event,
    required this.videoCount,
    required this.onOpen,
    required this.onLeave,
  });

  final GroupEvent event;
  final int videoCount;
  final ValueChanged<EventInfoPage> onOpen;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final description = event.description?.trim() ?? '';
    // Group admins manage the event whether or not they attend it.
    final canManage =
        ref
            .watch(groupMyPermissionProvider(event.groupId))
            .valueOrNull
            ?.isGroupAdmin ??
        false;
    final canLeave = event.isJoined && !event.isOverAt(DateTime.now());

    final cards = [
      if (Brand.featureSpaces) _SpaceCard(event: event),
      _WhenWhereCard(event: event),
      if (description.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: _Description(text: description),
        ),
      EventInfoCard(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            if (event.allAccumulations.isNotEmpty)
              _Row(
                leading: Image.asset(
                  AppAssets.homeMalaIcon,
                  width: 22,
                  height: 22,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
                label: l10n.connect_event_tab_accumulations,
                trailing: _AccumulatedCount(event: event),
                onTap: () => onOpen(EventInfoPage.accumulations),
              ),
            if (videoCount > 0)
              _Row(
                icon: AppAssets.youtube,
                label: l10n.connect_event_tab_videos,
                trailing: _Count(videoCount),
                onTap: () => onOpen(EventInfoPage.videos),
              ),
            if (eventInfoLinks(event).isNotEmpty)
              _Row(
                icon: AppAssets.link,
                label: l10n.group_links_title,
                onTap: () => onOpen(EventInfoPage.links),
              ),
            Builder(
              builder:
                  (context) => _Row(
                    icon: AppAssets.share,
                    label: l10n.event_info_share,
                    opens: false,
                    onTap: () => shareGroupEvent(context, event.id),
                  ),
            ),
          ],
        ),
      ),
      if (canManage || canLeave)
        EventInfoCard(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              if (canManage)
                _Row(
                  icon: AppAssets.sliders,
                  label: l10n.group_event_manage,
                  onTap: () => manageGroupEvent(context, event),
                ),
              if (canLeave)
                _Row(
                  icon: AppAssets.signOut,
                  label: l10n.connect_event_leave,
                  color: AppColors.danger,
                  opens: false,
                  onTap: onLeave,
                ),
            ],
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final card in cards)
          // The space card can be empty, and then takes no gap.
          card is _SpaceCard
              ? card
              : Padding(
                padding: EdgeInsets.only(bottom: card == cards.last ? 0 : 12),
                child: card,
              ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.onTap,
    this.icon,
    this.leading,
    this.trailing,
    this.color,
    this.opens = true,
  });

  final IconData? icon;

  /// Replaces [icon] when set.
  final Widget? leading;
  final String label;
  final Widget? trailing;
  final Color? color;

  /// Whether it goes on to something, and has the arrow for it.
  final bool opens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                leading ?? Icon(icon, size: 22, color: color),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    strutStyle: context.tibetanStrutStyle(16, compact: true),
                    style: TextStyle(fontSize: 16, color: color),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  // Some languages have a word for "K".
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 112),
                    child: trailing,
                  ),
                ],
                if (opens) ...[
                  const SizedBox(width: 14),
                  Icon(
                    AppAssets.caretRight,
                    size: 18,
                    color: isDark ? AppColors.grey500 : AppColors.grey600,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "1.2K", in the reader's digits.
class _Count extends StatelessWidget {
  const _Count(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = NumberFormat.compact(
      locale: intlFormatLocaleOf(context),
    ).format(count);
    return Text(
      context.isTibetanLocale ? toTibetanDigits(text) : text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 14,
        color: isDark ? AppColors.textTertiaryDark : AppColors.textSecondary,
      ),
    );
  }
}

/// What the event has accumulated so far: the count people add to, or the
/// first one when an admin records them all. Nothing until it is known.
class _AccumulatedCount extends ConsumerWidget {
  const _AccumulatedCount({required this.event});

  final GroupEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accumulations = event.allAccumulations;
    final main = accumulations.primary ?? accumulations.first;
    final total = ref
        .watch(groupAccumulatorDetailProvider(main.groupAccumulatorId))
        .valueOrNull
        ?.fold((_) => null, (detail) => detail.totalCount);
    return total == null ? const SizedBox.shrink() : _Count(total);
  }
}

/// The space that runs the event, and the way to it.
class _SpaceCard extends ConsumerWidget {
  const _SpaceCard({required this.event});

  final GroupEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final space = ref
        .watch(groupProfileProvider(event.groupId))
        .valueOrNull
        ?.fold((_) => null, (profile) => profile);
    // Blank profile fields fall through to the event's own copy.
    String firstNonEmpty(String? a, String? b) {
      final first = a?.trim() ?? '';
      return first.isNotEmpty ? first : (b?.trim() ?? '');
    }

    final name = firstNonEmpty(space?.title, event.groupName);
    if (name.isEmpty) return const SizedBox.shrink();
    final iconColor = isDark ? AppColors.grey500 : AppColors.grey600;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: EventInfoCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: () => _open(context, ref),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                NetworkCircleAvatar(
                  imageUrl: firstNonEmpty(
                    space?.avatarUrl,
                    event.groupAvatarUrl,
                  ),
                  radius: 20,
                  backgroundColor:
                      isDark ? AppColors.surfaceVariantDark : AppColors.grey100,
                  child: Icon(
                    AppAssets.usersThree,
                    size: 20,
                    color: iconColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SpaceNameWithTick(
                    name: name,
                    isVerified: space?.isVerified ?? event.groupIsVerified,
                    maxLines: 2,
                    strutStyle: context.tibetanStrutStyle(16, compact: true),
                    style: const TextStyle(
                      fontSize: 16,
                      height: 20 / 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Icon(AppAssets.caretRight, size: 18, color: iconColor),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context, WidgetRef ref) {
    // Signed out, only the event itself is open (#1274): a space needs a
    // session, so sign in first rather than land on login.
    final auth = ref.read(authProvider);
    if (!auth.isLoggedIn && !auth.isGuest) {
      LoginDrawer.showOver(context, feature: 'event_space');
      return;
    }
    context.push(
      AppRoutes.groupProfilePath(
        event.groupId,
        source: GroupViewSource.eventPage,
      ),
    );
  }
}

/// When and where: the dates, and the hours in the reader's own time zone; a
/// repeating event's next session. The place, and whether one can follow it
/// online, which opens the meeting room when there is one.
class _WhenWhereCard extends ConsumerWidget {
  const _WhenWhereCard({required this.event});

  final GroupEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondary =
        isDark ? AppColors.textTertiaryDark : AppColors.textSecondary;
    final (:dates, :hours) = eventInfoWhen(
      event,
      intlFormatLocaleOf(context),
      now: DateTime.now(),
    );

    final isOnline = isGroupEventOnline(event);
    final how =
        isGroupEventHybrid(event)
            ? l10n.connect_in_person_and_online
            : isOnline
            ? l10n.connect_online
            : l10n.connect_events_filter_in_person;
    final place = isOnline ? '' : event.location?.name.trim() ?? '';
    final meeting =
        event.links
            .where(
              (link) =>
                  link.url.trim().isNotEmpty &&
                  GroupEventLinkUtils.kindOf(link) ==
                      GroupEventLinkKind.meeting,
            )
            .firstOrNull;

    TableRow row(String label, List<Widget> lines, {bool last = false}) {
      return TableRow(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 60),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: _Line(label, color: secondary),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: lines,
            ),
          ),
        ],
      );
    }

    final repeats = _repeats(context);
    final where = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (place.isNotEmpty) _Line(place, isMain: true),
        _Line(
          how,
          isMain: place.isEmpty,
          color:
              meeting != null
                  ? (isDark ? AppColors.blueDark : AppColors.blue)
                  : place.isEmpty
                  ? null
                  : secondary,
        ),
      ],
    );
    return EventInfoCard(
      child: Table(
        columnWidths: const {
          0: IntrinsicColumnWidth(),
          1: FlexColumnWidth(),
        },
        children: [
          row(l10n.event_info_when, [
            _Line(dates ?? l10n.connect_event_date_tba, isMain: true),
            if (hours != null)
              _Line('$hours, ${l10n.event_info_your_time}', color: secondary),
            if (repeats != null) _Line(repeats, color: secondary),
          ]),
          row(l10n.event_info_where, [
            if (meeting == null)
              where
            else
              Semantics(
                link: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    ref
                        .read(groupEventAnalyticsProvider)
                        .eventLinkOpened(
                          eventId: event.id,
                          groupId: event.groupId,
                          kind: GroupEventLinkKind.meeting,
                        );
                    openEventLink(meeting.url);
                  },
                  child: where,
                ),
              ),
          ], last: true),
        ],
      ),
    );
  }

  String? _repeats(BuildContext context) {
    final recurrence = event.recurrence;
    final anchor = event.nextStart?.toLocal();
    if (!event.isRecurring || recurrence == null || anchor == null) return null;

    final l10n = context.l10n;
    final locale = intlFormatLocaleOf(context);
    return switch (recurrence.frequency.toUpperCase()) {
      'DAILY' => l10n.connect_event_every_day,
      'WEEKLY' => l10n.connect_event_every_weekday(
        DateFormat.EEEE(locale).format(anchor),
      ),
      'MONTHLY' => l10n.connect_event_every_month,
      'YEARLY' => l10n.connect_event_every_date(
        DateFormat('d MMM', locale).format(anchor),
      ),
      _ => null,
    };
  }
}

/// The event's dates and hours in the reader's time zone: "25 Dec – 3 Jan
/// 2027" and "8 am – 5 pm". A repeating event has those of its next session.
/// Null for what is not set.
({String? dates, String? hours}) eventInfoWhen(
  GroupEvent event,
  String locale, {
  required DateTime now,
}) {
  final start = event.nextStart?.toLocal();
  if (start == null) return (dates: null, hours: null);

  var end = event.endDate?.toLocal();
  final first = event.startDate?.toLocal();
  if (event.isRecurring && end != null && first != null) {
    // The dates are the first session's; the next is as long.
    end = start.add(end.difference(first));
  }
  if (end != null && !end.isAfter(start)) end = null;

  final String dates;
  if (end == null || DateUtils.isSameDay(start, end)) {
    dates = DateFormat(
      start.year == now.year ? 'd MMM' : 'd MMM y',
      locale,
    ).format(start);
  } else if (end.year == start.year + 1 && end.difference(start).inDays < 300) {
    // Over New Year the last day's year says it all.
    dates =
        '${DateFormat('d MMM', locale).format(start)} – '
        '${DateFormat('d MMM y', locale).format(end)}';
  } else {
    dates = formatGroupEventDayRange(start, end, locale, separator: ' – ');
  }
  final from = formatGroupEventTime(start, locale);
  return (
    dates: dates,
    hours: end == null ? from : '$from – ${formatGroupEventTime(end, locale)}',
  );
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.isMain = false, this.color});

  final String text;
  final bool isMain;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      strutStyle: context.tibetanStrutStyle(14, compact: true),
      style: TextStyle(
        fontSize: 14,
        height: context.isTibetanLocale ? null : 20 / 14,
        fontWeight: isMain ? FontWeight.w500 : FontWeight.w400,
        color: color,
      ),
    );
  }
}

/// The first lines of the event's description, and all of it on "more". It
/// is markdown, so its links and lists show once it is open, or when it is
/// short enough to show whole.
class _Description extends StatefulWidget {
  const _Description({required this.text});

  final String text;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  static const double _fontSize = 15;
  static const _closedLines = 3;

  bool _isOpen = false;
  late String _plain = _plainOf(widget.text);

  @override
  void didUpdateWidget(_Description oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _plain = _plainOf(widget.text);
  }

  /// The words alone, for the closed text: no marks, one line break between
  /// paragraphs.
  static String _plainOf(String markdown) {
    final nodes = md.Document(encodeHtml: false).parse(markdown);
    return nodes
        .map((node) => node.textContent.trim())
        .where((text) => text.isNotEmpty)
        .join('\n')
        .replaceAll(RegExp(r'<[^>]+>'), '');
  }

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final style = DefaultTextStyle.of(context).style.merge(
      TextStyle(
        fontSize: _fontSize,
        height: getLineHeight(language),
      ),
    );
    final whole = PlanInlineMarkdownView(
      content: widget.text,
      fontSize: _fontSize,
    );
    if (_isOpen) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          whole,
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _isOpen = false),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                context.l10n.less,
                style: style.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: _plain, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: _closedLines,
        )..layout(maxWidth: constraints.maxWidth);
        final isShort = !painter.didExceedMaxLines;
        painter.dispose();
        if (isShort) return whole;
        return ConnectExpandableCaption(
          text: _plain,
          expanded: false,
          maxLines: _closedLines,
          style: style,
          onToggle: () => setState(() => _isOpen = true),
        );
      },
    );
  }
}
