import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/cached_network_image_widget.dart';
import 'package:flutter_pecha/core/widgets/dashed_rounded_border_painter.dart';
import 'package:flutter_pecha/core/widgets/error_state_widget.dart';
import 'package:flutter_pecha/core/widgets/minute_builder.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event_cms_item.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_event_composer_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_more_events_provider.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_draft_menu_sheet.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_entry.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_sections.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_list_tile.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_profile_nested_tab_scroll_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_profile_tab_skeleton.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_pecha/core/widgets/screen_cache_builder.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_events_page.dart';

class GroupProfileEventsTab extends ConsumerWidget {
  final String groupId;
  final bool isDark;
  final double? lineHeight;
  final String pageStorageKey;

  /// True when the signed-in user may create events in this group; the list
  /// then comes from the CMS so drafts show too.
  final bool canCreate;
  final VoidCallback onCreateEvent;
  final ValueChanged<GroupEventCmsItem> onEditDraft;
  final ValueChanged<GroupEventCmsItem> onDeleteDraft;

  const GroupProfileEventsTab({
    super.key,
    required this.groupId,
    required this.isDark,
    required this.pageStorageKey,
    required this.canCreate,
    required this.onCreateEvent,
    required this.onEditDraft,
    required this.onDeleteDraft,
    this.lineHeight,
  });

  /// How far from the end older events start to load.
  static const _loadMoreThreshold = 200.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (canCreate) return _buildAdminList(context, ref);

    final eventsAsync = ref.watch(groupEventsProvider(groupId));

    return ScreenCacheBuilder<GroupEventsPage>(
      value: eventsAsync,
      skeleton: GroupProfileTabSkeleton(
        pageStorageKey: pageStorageKey,
        variant: GroupProfileTabSkeletonVariant.event,
      ),
      onRetry: () => ref.invalidate(groupEventsProvider(groupId)),
      error:
          (error, onRetry) => GroupProfileNestedTabScrollView.centered(
            pageStorageKey: pageStorageKey,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: ErrorStateWidget(
                error: error,
                customMessage: context.l10n.group_events_load_error,
                onRetry: onRetry,
              ),
            ),
          ),
      data: (page) {
        if (page.events.isEmpty) {
          return GroupProfileNestedTabScrollView.centered(
            pageStorageKey: pageStorageKey,
            child: _EmptyEvents(
              isDark: isDark,
              lineHeight: lineHeight,
              canCreate: false,
              onCreateEvent: onCreateEvent,
            ),
          );
        }

        final more = ref.watch(groupMoreEventsProvider(groupId));
        final notifier = ref.read(groupMoreEventsProvider(groupId).notifier);

        return NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            if (notification.metrics.pixels >=
                notification.metrics.maxScrollExtent - _loadMoreThreshold) {
              notifier.loadMore();
            }
            return false;
          },
          child: GroupProfileNestedTabScrollView(
            pageStorageKey: pageStorageKey,
            slivers: [
              _EventSections(
                events: [...page.events, ...more.events],
                groupId: groupId,
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 32),
                  child: _MoreEvents(state: more, onRetry: notifier.retry),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A space's events under Ongoing, Upcoming and Ended. An event moves to the
/// next one by itself as its time comes.
class _EventSections extends StatelessWidget {
  const _EventSections({required this.events, required this.groupId});

  final List<GroupEvent> events;
  final String groupId;

  @override
  Widget build(BuildContext context) {
    return MinuteBuilder(
      builder: (context, now) {
        final rows = [
          for (final section in groupEventSections(events, now)) ...[
            (heading: section.phase, event: null, isFirst: false),
            for (final (index, event) in section.events.indexed)
              (heading: null, event: event, isFirst: index == 0),
          ],
        ];
        return SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final (:heading, :event, :isFirst) = rows[index];
            if (heading != null) return _SectionHeading(phase: heading);
            return Padding(
              key: ValueKey(event!.id),
              padding: EdgeInsets.only(top: isFirst ? 0 : 8),
              child: GroupEventListTile(
                event: event,
                showGroup: event.groupId != groupId,
                onTap:
                    () => enterGroupEvent(
                      context,
                      event.id,
                      source: 'group_page',
                    ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.phase});

  final GroupEventPhase phase;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Semantics(
        header: true,
        child: Text(
          switch (phase) {
            GroupEventPhase.ongoing => l10n.events_section_ongoing,
            GroupEventPhase.upcoming => l10n.events_section_upcoming,
            GroupEventPhase.ended => l10n.connect_ended,
          },
          strutStyle: context.tibetanStrutStyle(16, compact: true),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Under the list: a spinner while older events load, or Retry when they
/// did not.
class _MoreEvents extends StatelessWidget {
  const _MoreEvents({required this.state, required this.onRetry});

  final GroupMoreEventsState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (!state.isLoading && !state.hasFailed) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Center(
        child:
            state.isLoading
                ? const CircularProgressIndicator()
                : TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                  ),
                  child: Text(
                    context.l10n.retry,
                    strutStyle: context.tibetanStrutStyle(14, compact: true),
                  ),
                ),
      ),
    );
  }
}

extension on GroupProfileEventsTab {
  Widget _buildAdminList(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(groupCmsEventsProvider(groupId));
    final l10n = context.l10n;

    return itemsAsync.when(
      skipLoadingOnReload: true,
      loading:
          () => GroupProfileTabSkeleton(
            pageStorageKey: pageStorageKey,
            variant: GroupProfileTabSkeletonVariant.event,
          ),
      error:
          (error, _) => GroupProfileNestedTabScrollView.centered(
            pageStorageKey: pageStorageKey,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: ErrorStateWidget(
                error: error,
                customMessage: l10n.group_events_load_error,
                onRetry: () => ref.invalidate(groupCmsEventsProvider(groupId)),
              ),
            ),
          ),
      data: (items) {
        final drafts = items.where((item) => item.isDraft).toList();
        final live = items.where((item) => !item.isDraft).toList();
        if (drafts.isEmpty && live.isEmpty) {
          return GroupProfileNestedTabScrollView.centered(
            pageStorageKey: pageStorageKey,
            child: _EmptyEvents(
              isDark: isDark,
              lineHeight: lineHeight,
              canCreate: true,
              onCreateEvent: onCreateEvent,
            ),
          );
        }

        return Stack(
          children: [
            GroupProfileNestedTabScrollView(
              pageStorageKey: pageStorageKey,
              slivers: [
                if (drafts.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    sliver: SliverList.list(
                      children: [
                        Text(
                          l10n.group_event_drafts_section.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color:
                                isDark
                                    ? AppColors.textTertiaryDark
                                    : AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final draft in drafts)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _DraftCard(
                              item: draft,
                              isDark: isDark,
                              onEdit: () => onEditDraft(draft),
                              onDelete: () => onDeleteDraft(draft),
                            ),
                          ),
                      ],
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 96),
                  sliver: _EventSections(
                    events: [for (final item in live) item.event],
                    groupId: groupId,
                  ),
                ),
              ],
            ),
            Positioned(
              right: 16,
              bottom: 24,
              child: _CreateEventFab(isDark: isDark, onTap: onCreateEvent),
            ),
          ],
        );
      },
    );
  }
}

/// A dashed card for an unpublished event, with its "…" menu.
class _DraftCard extends StatelessWidget {
  const _DraftCard({
    required this.item,
    required this.isDark,
    required this.onEdit,
    required this.onDelete,
  });

  final GroupEventCmsItem item;
  final bool isDark;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  Future<void> _openMenu(BuildContext context, String title) async {
    final action = await GroupEventDraftMenuSheet.show(context, title: title);
    switch (action) {
      case GroupEventDraftAction.continueEditing:
        onEdit();
      case GroupEventDraftAction.delete:
        onDelete();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final event = item.event;
    final title =
        event.title.trim().isNotEmpty
            ? event.title.trim()
            : l10n.group_event_draft_untitled;
    final secondaryColor =
        isDark ? AppColors.textTertiaryDark : AppColors.textSecondary;
    final imageUrl = event.image?.displayUrl;

    return CustomPaint(
      painter: DashedRoundedBorderPainter(
        color: isDark ? AppColors.cardBorderDark : AppColors.grey400,
        radius: 12,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child:
                        imageUrl == null || imageUrl.isEmpty
                            ? ColoredBox(
                              color:
                                  isDark
                                      ? AppColors.surfaceVariantDark
                                      : AppColors.grey100,
                              child: Icon(
                                AppAssets.image,
                                color:
                                    isDark
                                        ? AppColors.grey500
                                        : AppColors.grey600,
                              ),
                            )
                            : CachedNetworkImageWidget(
                              imageUrl: imageUrl,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                            ),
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
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.group_event_draft_label,
                        style: TextStyle(fontSize: 13, color: secondaryColor),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _openMenu(context, title),
                  tooltip: l10n.group_event_draft_label,
                  icon: Icon(AppAssets.dotsThree, color: secondaryColor),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyEvents extends StatelessWidget {
  const _EmptyEvents({
    required this.isDark,
    required this.lineHeight,
    required this.canCreate,
    required this.onCreateEvent,
  });

  final bool isDark;
  final double? lineHeight;
  final bool canCreate;
  final VoidCallback onCreateEvent;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final titleColor =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimary;
    final secondaryColor =
        isDark ? AppColors.textTertiaryDark : AppColors.textSecondary;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.group_events_empty,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: titleColor,
                height: lineHeight,
              ),
            ),
            if (canCreate) ...[
              const SizedBox(height: 6),
              Text(
                l10n.group_events_empty_message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: secondaryColor,
                  height: lineHeight,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: onCreateEvent,
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      isDark ? AppColors.surfaceWhite : AppColors.textPrimary,
                  foregroundColor:
                      isDark ? AppColors.textPrimary : AppColors.surfaceWhite,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  shape: const StadiumBorder(),
                  elevation: 0,
                ),
                child: Text(
                  l10n.group_event_create_button,
                  strutStyle: context.tibetanStrutStyle(15),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CreateEventFab extends StatelessWidget {
  const _CreateEventFab({required this.isDark, required this.onTap});

  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isDark ? AppColors.surfaceWhite : AppColors.textPrimary,
      shape: const CircleBorder(),
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: 0.3),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Tooltip(
          message: context.l10n.group_event_new_title,
          child: SizedBox(
            width: 56,
            height: 56,
            child: Icon(
              AppAssets.plus,
              size: 26,
              color: isDark ? AppColors.textPrimary : AppColors.surfaceWhite,
            ),
          ),
        ),
      ),
    );
  }
}
