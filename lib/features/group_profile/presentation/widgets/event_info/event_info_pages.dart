import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_event_filter_utils.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_link_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_accumulations_panel.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_actions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What a row of an event's About opens.
enum EventInfoPage {
  accumulations,
  videos,
  links;

  String title(AppLocalizations l10n) => switch (this) {
    accumulations => l10n.connect_event_tab_accumulations,
    videos => l10n.connect_event_tab_videos,
    links => l10n.group_links_title,
  };
}

class EventInfoCard extends StatelessWidget {
  const EventInfoCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? AppColors.cardBackgroundDark : AppColors.surfaceWhite,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding:
            padding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: child,
      ),
    );
  }
}

class EventInfoAccumulations extends StatelessWidget {
  const EventInfoAccumulations({super.key, required this.event});

  final GroupEvent event;

  @override
  Widget build(BuildContext context) {
    return EventInfoCard(
      padding: const EdgeInsets.all(14),
      child: EventAccumulationsPanel(
        accumulations: event.allAccumulations,
        showFormat: isGroupEventHybrid(event),
        groupTitle: event.groupName,
        isAttending: event.isJoined,
        isDark: Theme.of(context).brightness == Brightness.dark,
      ),
    );
  }
}

/// The event's links besides its videos: meeting rooms and web pages.
List<GroupEventLink> eventInfoLinks(GroupEvent event) => [
  for (final link in event.links)
    if (link.url.trim().isNotEmpty &&
        GroupEventLinkUtils.kindOf(link) != GroupEventLinkKind.video)
      link,
];

class EventInfoLinks extends StatelessWidget {
  const EventInfoLinks({super.key, required this.event});

  final GroupEvent event;

  @override
  Widget build(BuildContext context) {
    return EventInfoCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (final link in eventInfoLinks(event))
            _LinkRow(event: event, link: link),
        ],
      ),
    );
  }
}

/// A meeting room by its provider's logo, or a camera; a globe for the rest.
class _LinkRow extends ConsumerWidget {
  const _LinkRow({required this.event, required this.link});

  final GroupEvent event;
  final GroupEventLink link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kind = GroupEventLinkUtils.kindOf(link);
    final brandIcon = _brandIcon();
    final url = GroupEventLinkUtils.shortUrl(link.url);
    final label = GroupEventLinkUtils.displayLabel(link, fallbackLabel: url);
    return InkWell(
      onTap: () {
        ref
            .read(groupEventAnalyticsProvider)
            .eventLinkOpened(
              eventId: event.id,
              groupId: event.groupId,
              kind: kind,
            );
        openEventLink(link.url);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              child:
                  brandIcon == null
                      ? Icon(
                        kind == GroupEventLinkKind.meeting
                            ? AppAssets.videoCamera
                            : AppAssets.globe,
                        size: 22,
                      )
                      : Image.asset(brandIcon, width: 20, height: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    strutStyle: context.tibetanStrutStyle(16, compact: true),
                    style: const TextStyle(fontSize: 16),
                  ),
                  if (label != url)
                    Text(
                      url,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? AppColors.blueDark : AppColors.blue,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _brandIcon() {
    final provider = GroupEventLinkUtils.providerName(link) ?? link.type;
    return switch (provider.toLowerCase()) {
      'google meet' || 'google-meet' || 'meet' => AppAssets.googleMeetIcon,
      'zoom' => AppAssets.zoomIcon,
      _ => null,
    };
  }
}
