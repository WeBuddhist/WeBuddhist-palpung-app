import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/analytics/media_analytics.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/cached_network_image_widget.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_post_link_utils.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_link_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_pages.dart';
import 'package:flutter_pecha/features/home/presentation/widgets/youtube_video_player.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One row under Videos: a recording of the room's, or a video link of the
/// event. [replay] is set when the room can play it.
class EventInfoVideo {
  const EventInfoVideo({required this.url, this.videoId, this.link, this.replay});

  final String url;

  /// Its YouTube id; null for a video hosted elsewhere.
  final String? videoId;

  /// Set for the event's own link, null for a recording.
  final GroupEventLink? link;
  final EventReplay? replay;
}

/// The recordings, then the event's video links, each video once. [inRoom]
/// has the links played in the room too: a player of their own would sound
/// over the stream. The stream that is on is not listed, as it is playing.
List<EventInfoVideo> eventInfoVideos(
  GroupEvent event, {
  List<EventReplay> replays = const [],
  bool inRoom = false,
}) {
  final seen = <String>{};
  if (inRoom && !GroupEventLiveUtils.hasEnded(event, DateTime.now())) {
    final live = GroupEventLiveUtils.videoIdOf(event);
    if (live != null && !replays.any((replay) => replay.videoId == live)) {
      seen.add(live);
    }
  }
  final videos = <EventInfoVideo>[
    for (final replay in replays)
      if (seen.add(replay.videoId))
        EventInfoVideo(
          url: replay.video.url,
          videoId: replay.videoId,
          replay: replay,
        ),
  ];
  for (final link in event.links) {
    final url = link.url.trim();
    if (url.isEmpty ||
        GroupEventLinkUtils.kindOf(link) != GroupEventLinkKind.video) {
      continue;
    }
    final videoId = ConnectPostLinkUtils.youtubeVideoId(url);
    if (!seen.add(videoId ?? url)) continue;
    final label = link.label?.trim() ?? '';
    videos.add(
      EventInfoVideo(
        url: url,
        videoId: videoId,
        link: link,
        replay:
            !inRoom || videoId == null
                ? null
                : EventReplay(
                  video: PlanVideoModel(
                    id: link.id,
                    url: url,
                    videoId: videoId,
                    title: label.isNotEmpty ? label : event.title,
                    displayOrder: link.displayOrder,
                  ),
                  dayNumber: replays.firstOrNull?.dayNumber ?? 1,
                  session: videos.length + 1,
                  videoId: videoId,
                ),
      ),
    );
  }
  return videos;
}

class EventInfoVideos extends StatelessWidget {
  const EventInfoVideos({
    super.key,
    required this.event,
    required this.videos,
    this.selected,
    this.onReplay,
  });

  final GroupEvent event;
  final List<EventInfoVideo> videos;

  /// The one playing in the room; carries a check.
  final EventReplay? selected;
  final ValueChanged<EventReplay>? onReplay;

  @override
  Widget build(BuildContext context) {
    return EventInfoCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (final video in videos)
            _VideoRow(
              event: event,
              video: video,
              isSelected:
                  selected != null && video.replay?.videoId == selected!.videoId,
              onReplay: onReplay,
            ),
        ],
      ),
    );
  }
}

class _VideoRow extends ConsumerWidget {
  const _VideoRow({
    required this.event,
    required this.video,
    required this.isSelected,
    required this.onReplay,
  });

  final GroupEvent event;
  final EventInfoVideo video;
  final bool isSelected;
  final ValueChanged<EventReplay>? onReplay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final link = video.link;
    final String title;
    final String subtitle;
    if (link == null) {
      title = EventReplays.label(
        context.l10n,
        Localizations.localeOf(context).languageCode,
        video.replay!,
      );
      subtitle = context.l10n.event_replay_recording;
    } else {
      final label = link.label?.trim() ?? '';
      final source = GroupEventLinkUtils.shortUrl(link.url);
      final provider = GroupEventLinkUtils.providerName(link) ?? source;
      title = label.isNotEmpty ? label : provider;
      subtitle = label.isNotEmpty ? provider : source;
    }
    return Semantics(
      button: true,
      selected: isSelected,
      child: InkWell(
        onTap: () => _open(context, ref),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 96,
                  height: 54,
                  child: _Thumbnail(event: event, videoId: video.videoId),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      strutStyle: context.tibetanStrutStyle(14, compact: true),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      strutStyle: context.tibetanStrutStyle(12, compact: true),
                      style: TextStyle(
                        fontSize: 12,
                        color:
                            isDark
                                ? AppColors.textTertiaryDark
                                : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 8),
                const Icon(AppAssets.check, size: 16),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context, WidgetRef ref) {
    final link = video.link;
    if (link != null) {
      ref
          .read(groupEventAnalyticsProvider)
          .eventLinkOpened(
            eventId: event.id,
            groupId: event.groupId,
            kind: GroupEventLinkKind.video,
          );
    }
    final replay = video.replay;
    final play = onReplay;
    if (replay != null && play != null) {
      play(replay);
      return;
    }
    if (video.videoId == null) {
      openEventLink(video.url);
      return;
    }
    ref
        .read(mediaAnalyticsProvider)
        .videoOpened(
          surface: VideoSurface.event,
          videoUrl: video.url,
          eventId: event.id,
        );
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: 'video-player'),
        builder:
            (_) => YoutubeVideoPlayer(
              videoUrl: video.url,
              title: link?.label?.trim() ?? '',
            ),
      ),
    );
  }
}

/// YouTube's own still, or the event's image for a video hosted elsewhere.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.event, required this.videoId});

  final GroupEvent event;
  final String? videoId;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blank = ColoredBox(
      color: isDark ? AppColors.surfaceVariantDark : AppColors.grey100,
    );
    final id = videoId;
    final image = event.image;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (id != null)
          CachedNetworkImageWidget(
            imageUrl: ConnectPostLinkUtils.youtubeThumbnailUrl(id),
            fit: BoxFit.cover,
            placeholder: blank,
            errorWidget: blank,
          )
        else if (image != null && !image.isEmpty)
          ResponsiveCoverImage(image: image, fit: BoxFit.cover)
        else
          blank,
        Center(
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.82),
            ),
            child: const Icon(
              AppAssets.play,
              color: AppColors.primaryDark,
              size: 14,
            ),
          ),
        ),
      ],
    );
  }
}
