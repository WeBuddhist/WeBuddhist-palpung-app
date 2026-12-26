import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/avatar_fallback.dart';
import 'package:flutter_pecha/core/widgets/cached_network_image_widget.dart';
import 'package:flutter_pecha/core/widgets/error_state_widget.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/event_info/event_info_actions.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_profile_tab_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Who takes part, a page at a time as [scrollController] nears the end. A
/// sliver of the scroll view that controller moves. The server gives the
/// list to anyone, joined, guest or signed out.
class EventInfoParticipants extends ConsumerStatefulWidget {
  const EventInfoParticipants({
    super.key,
    required this.eventId,
    required this.scrollController,
  });

  final String eventId;
  final ScrollController scrollController;

  @override
  ConsumerState<EventInfoParticipants> createState() =>
      _EventInfoParticipantsState();
}

class _EventInfoParticipantsState extends ConsumerState<EventInfoParticipants> {
  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_loadIfNearEnd);
  }

  @override
  void didUpdateWidget(EventInfoParticipants oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController == widget.scrollController) return;
    oldWidget.scrollController.removeListener(_loadIfNearEnd);
    widget.scrollController.addListener(_loadIfNearEnd);
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_loadIfNearEnd);
    super.dispose();
  }

  GroupEventParticipantsNotifier get _notifier =>
      ref.read(groupEventParticipantsProvider(widget.eventId).notifier);

  void _loadIfNearEnd() {
    if (!mounted || !widget.scrollController.hasClients) return;
    // After an error only "Try again" loads, not every scroll.
    if (ref.read(groupEventParticipantsProvider(widget.eventId)).error !=
        null) {
      return;
    }
    final position = widget.scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      _notifier.loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(groupEventParticipantsProvider(widget.eventId));
    final people = state.participants;

    if (people.isEmpty) {
      final Widget child;
      if (state.isLoading) {
        child = const GroupProfileTabSkeleton.box(
          variant: GroupProfileTabSkeletonVariant.member,
        );
      } else if (state.error != null) {
        child = ErrorStateWidget(
          error: state.error!,
          onRetry: () => _notifier.retry(),
        );
      } else {
        child = const _NoParticipants();
      }
      return SliverToBoxAdapter(child: child);
    }

    // A page that does not fill the height leaves nothing to scroll.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadIfNearEnd());
    final hasFooter = state.isLoadingMore || state.error != null;
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, eventScrollBottomPadding(context)),
      sliver: SliverList.builder(
        itemCount: people.length + (hasFooter ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < people.length) {
            return EventInfoParticipantTile(participant: people[index]);
          }
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child:
                  state.isLoadingMore
                      ? const CircularProgressIndicator()
                      : TextButton(
                        onPressed: () => _notifier.loadMore(),
                        child: Text(context.l10n.tryAgain),
                      ),
            ),
          );
        },
      ),
    );
  }
}

class _NoParticipants extends StatelessWidget {
  const _NoParticipants();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Text(
        context.l10n.connect_event_participants_empty,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: isDark ? AppColors.textTertiaryDark : AppColors.textSecondary,
        ),
      ),
    );
  }
}

/// A participant's picture and name, and whether they come or follow online.
class EventInfoParticipantTile extends StatelessWidget {
  const EventInfoParticipantTile({super.key, required this.participant});

  final GroupEventParticipant participant;

  static const double _avatarSize = 40;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final fallback = AvatarFallback(
      isDark: isDark,
      size: _avatarSize,
      iconSize: 22,
    );
    final avatarUrl = participant.avatarUrl;
    final attends = switch (participant.participationType) {
      GroupEventParticipationType.online => l10n.connect_online,
      GroupEventParticipationType.offline =>
        l10n.connect_events_filter_in_person,
      null => null,
    };

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.cardBorderDark : AppColors.grey100,
          ),
        ),
      ),
      child: Row(
        children: [
          ClipOval(
            child:
                avatarUrl != null && avatarUrl.isNotEmpty
                    ? CachedNetworkImageWidget(
                      imageUrl: avatarUrl,
                      width: _avatarSize,
                      height: _avatarSize,
                      fit: BoxFit.cover,
                      errorWidget: fallback,
                    )
                    : fallback,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              participant.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              strutStyle: context.tibetanStrutStyle(14, compact: true),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          if (attends != null) ...[
            const SizedBox(width: 12),
            // In large text it must not take the row from the name.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.36,
              ),
              child: Text(
                attends,
                textAlign: TextAlign.end,
                strutStyle: context.tibetanStrutStyle(13, compact: true),
                style: TextStyle(
                  fontSize: 13,
                  color:
                      isDark
                          ? AppColors.textTertiaryDark
                          : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
