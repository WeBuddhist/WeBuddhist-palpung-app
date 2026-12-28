import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/l10n/intl_format_locale.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/theme/font_config.dart';
import 'package:flutter_pecha/core/widgets/minute_builder.dart';
import 'package:flutter_pecha/core/widgets/network_circle_avatar.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/core/widgets/verified_tick.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/connect/presentation/widgets/connect_feed_card_header.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_status.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_time_format.dart';
import 'package:flutter_pecha/shared/utils/helper_functions.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// An event as a card, shared by Home, the event lists and feeds, and a
/// space's Events tab: the space on top, as on posts, then the cover beside
/// the title, where the event is in time, its date and its place.
///
/// The space row is one button, which opens the space; all below it is
/// another, [onTap]. The card brings 12 above the space row and 10 below the
/// cover: 16 more between two cards makes the 38 of the design.
class GroupEventListTile extends StatelessWidget {
  const GroupEventListTile({
    super.key,
    required this.event,
    required this.showGroup,
    this.onTap,
  });

  final GroupEvent event;

  /// False where the page already is the event's own space.
  final bool showGroup;
  final VoidCallback? onTap;

  /// The cover's side and corners, which Today's practice on Home shares.
  static const imageSize = 112.0;
  static const imageRadius = 12.0;

  @override
  Widget build(BuildContext context) {
    final groupName = event.groupName?.trim() ?? '';
    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showGroup && groupName.isNotEmpty)
            _SpaceRow(event: event, name: groupName),
          MinuteBuilder(builder: _buildEvent),
        ],
      ),
    );
  }

  Widget _buildEvent(BuildContext context, DateTime now) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimary;
    final secondaryColor =
        isDark ? AppColors.textTertiaryDark : AppColors.textSecondary;
    final title =
        event.title.trim().isNotEmpty
            ? event.title.trim()
            : context.l10n.connect_event_fallback_title;
    final hasEnded = event.phaseAt(now) == GroupEventPhase.ended;
    final status = groupEventStatusLabel(context.l10n, event, now);
    final date = hasEnded ? null : formatDateLabel(context, event, now: now);
    final place =
        hasEnded || isGroupEventOnline(event)
            ? ''
            : event.location?.name.trim() ?? '';

    // Those of the recording it leads to; a multi-day event has one a session.
    final plays =
        hasEnded ? GroupEventLiveUtils.streamLinkOf(event)?.viewCount : null;
    final playsLabel =
        plays == null
            ? null
            : groupEventPlaysLabel(
              context.l10n,
              plays,
              intlFormatLocaleOf(context),
            );

    return Semantics(
      container: true,
      button: true,
      label: [
        title,
        if (status != null) status,
        if (playsLabel != null) playsLabel,
        if (date != null) date,
        if (place.isNotEmpty) place,
      ].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildCover(isDark),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text(
                      withTibetanLineBreakOpportunities(title),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: coverCardLineHeight(context, title),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (status != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        status,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: hasEnded ? secondaryColor : primaryColor,
                          height: coverCardLineHeight(context, status),
                        ),
                      ),
                    ],
                    if (playsLabel != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            AppAssets.playOutline,
                            size: 14,
                            color: secondaryColor,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              playsLabel,
                              style: TextStyle(
                                fontSize: 14,
                                color: secondaryColor,
                                height: coverCardLineHeight(
                                  context,
                                  playsLabel,
                                ),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (date != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        date,
                        style: TextStyle(
                          fontSize: 14,
                          color: secondaryColor,
                          height: coverCardLineHeight(context, date),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (place.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _PlaceChip(name: place, isDark: isDark),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCover(bool isDark) {
    final image = event.image;
    return ClipRRect(
      borderRadius: BorderRadius.circular(imageRadius),
      child: SizedBox.square(
        dimension: imageSize,
        child:
            image != null && !image.isEmpty
                ? ResponsiveCoverImage(image: image, fit: BoxFit.cover)
                : ColoredBox(
                  color:
                      isDark ? AppColors.surfaceVariantDark : AppColors.grey100,
                  child: Icon(
                    AppAssets.calendarDots,
                    size: 32,
                    color: isDark ? AppColors.grey500 : AppColors.grey600,
                  ),
                ),
      ),
    );
  }

  /// "12 Mar · 7:00 pm", "12 Mar - 15 Mar 2026" for a multi-day event
  /// ("25 Dec - 3 Jan 2027" when only its end is in another year), or
  /// "8 Nov 2026 · 5:30 pm" for the next session of a repeating event.
  /// Single-day labels still drop the year when it is this year.
  static String? formatDateLabel(
    BuildContext context,
    GroupEvent event, {
    DateTime? now,
  }) {
    final currentYear = (now ?? DateTime.now()).toLocal().year;
    final locale = intlFormatLocaleOf(context);
    if (event.isRecurring) {
      final upcoming = (event.occurrenceDate ?? event.startDate)?.toLocal();
      if (upcoming == null) return null;
      final day = DateFormat('d MMM y', locale).format(upcoming);
      final time = clockTimeFormat(locale).format(upcoming).toLowerCase();
      return '$day · $time';
    }

    final start = event.startDate?.toLocal();
    if (start == null) return null;

    final time = clockTimeFormat(locale).format(start).toLowerCase();
    final end = event.endDate?.toLocal();
    final lastDay = end == null ? start : lastDayOfRange(start, end);
    if (!DateUtils.isSameDay(start, lastDay)) {
      return formatGroupEventDayRange(
        start,
        lastDay,
        locale,
        currentYear: currentYear,
      );
    }
    final dayPattern = start.year == currentYear ? 'd MMM' : 'd MMM y';
    return '${DateFormat(dayPattern, locale).format(start)} · $time';
  }
}

final _tibetanScript = RegExp(r'[\u0F00-\u0FFF]');

/// The height of [text]'s lines beside a cover, on event cards and on Home's
/// practices: the app's Tibetan height in Tibetan. In other languages the lines sit
/// close, as in the design, but a Tibetan name keeps room for its stacks.
double coverCardLineHeight(BuildContext context, String text) {
  if (context.isTibetanLocale) return AppFontConfig.tibetanContentLineHeight;
  return _tibetanScript.hasMatch(text)
      ? AppFontConfig.tibetanCompactLineHeight
      : 1.25;
}

/// The space's logo, name and tick, drawn as on a post
/// ([ConnectFeedCardHeader]). Opens the space.
class _SpaceRow extends StatelessWidget {
  const _SpaceRow({required this.event, required this.name});

  final GroupEvent event;
  final String name;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          NetworkCircleAvatar(
            imageUrl: event.groupAvatarUrl,
            radius: ConnectFeedCardHeader.avatarRadius,
            backgroundColor:
                isDark ? AppColors.surfaceVariantDark : AppColors.grey100,
            child: Icon(
              AppAssets.usersThree,
              size: 18,
              color:
                  isDark ? AppColors.textTertiaryDark : AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SpaceNameWithTick(
              name: name,
              isVerified: event.groupIsVerified,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    // Without spaces the row is not a link.
    final groupId = event.groupId.trim();
    if (!Brand.featureSpaces || groupId.isEmpty) return row;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap:
              () => context.push(
                AppRoutes.groupProfilePath(
                  groupId,
                  source: GroupViewSource.eventCard,
                ),
              ),
          child: row,
        ),
      ),
    );
  }
}

class _PlaceChip extends StatelessWidget {
  const _PlaceChip({required this.name, required this.isDark});

  final String name;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final color =
        isDark ? AppColors.eventInPersonChipDark : AppColors.eventInPersonChip;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppAssets.mapPin, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              name,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: color,
                height: coverCardLineHeight(context, name),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
