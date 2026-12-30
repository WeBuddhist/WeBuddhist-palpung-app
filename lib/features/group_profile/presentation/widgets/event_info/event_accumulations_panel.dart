import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/l10n/intl_format_locale.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/error_state_widget.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_accumulator.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_accumulator_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/add_offline_chants_dialog.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_accumulator_member_lists.dart';
import 'package:flutter_pecha/features/mala/presentation/providers/group_accumulation_counts_provider.dart';
import 'package:flutter_pecha/features/mala/presentation/providers/mala_providers.dart';
import 'package:flutter_pecha/features/mala/presentation/providers/mala_sync_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// An event's accumulations: progress, leaderboard / own count, and a way to
/// log recitations done with the livestream or offline.
class EventAccumulationsPanel extends ConsumerStatefulWidget {
  /// Sorted by display order. The primary one (see
  /// [GroupEventAccumulations.primary]) owns the leaderboard, contributions
  /// and logging; without one the tab shows progress only.
  final List<GroupEventAccumulation> accumulations;

  /// Hybrid events label each row with the attendance mode that feeds it.
  final bool showFormat;
  final String? groupTitle;

  /// Contributing waits for the event to be joined: until then the button
  /// stays greyed, whatever the accumulator membership.
  final bool isAttending;
  final bool isDark;

  const EventAccumulationsPanel({
    super.key,
    required this.accumulations,
    required this.showFormat,
    required this.groupTitle,
    required this.isAttending,
    required this.isDark,
  });

  @override
  ConsumerState<EventAccumulationsPanel> createState() =>
      _EventAccumulationsPanelState();
}

class _EventAccumulationsPanelState
    extends ConsumerState<EventAccumulationsPanel> {
  bool _showContributions = false;
  bool _isJoining = false;

  @override
  Widget build(BuildContext context) {
    final primary = widget.accumulations.primary;
    // All in-person: no live counts to log, so no leaderboard or button.
    if (primary == null) {
      return _AccumulationRows(
        accumulations: widget.accumulations,
        formatLabel: (accumulation) => _formatLabel(context, accumulation),
        isDark: widget.isDark,
      );
    }

    final primaryId = primary.groupAccumulatorId;
    final detailAsync = ref.watch(groupAccumulatorDetailProvider(primaryId));
    void retry() => ref.invalidate(groupAccumulatorDetailProvider(primaryId));

    return detailAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => ErrorStateWidget(error: error, onRetry: retry),
      data: (either) => either.fold(
        (failure) => ErrorStateWidget(error: failure, onRetry: retry),
        (detail) => _buildDetail(context, detail),
      ),
    );
  }

  Widget _buildDetail(BuildContext context, GroupAccumulatorDetail detail) {
    final isDark = widget.isDark;
    final localJoinedIds = ref.watch(
      groupAccumulatorJoinCacheProvider(detail.groupId),
    );
    final hasJoined = accumulatorHasJoined(
      detail,
      localJoinedIds: localJoinedIds,
    );
    final primaryColor = isDark
        ? AppColors.textPrimaryDark
        : AppColors.textPrimary;
    final secondaryColor = isDark
        ? AppColors.textTertiaryDark
        : AppColors.textSecondary;
    // Keep the counts notifier alive while the panel is visible so an offline
    // add is not racing its own dispose during sync.
    if (detail.presetAccumulatorId.isNotEmpty) {
      ref.watch(groupAccumulationCountsProvider(detail.presetAccumulatorId));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AccumulationRows(
          accumulations: widget.accumulations,
          primaryDetail: detail,
          formatLabel: (accumulation) => _formatLabel(context, accumulation),
          isDark: isDark,
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: _EventSubTabButton(
                label: context.l10n.group_accumulator_leaderboard,
                selected: !_showContributions,
                isDark: isDark,
                onTap: () => setState(() => _showContributions = false),
              ),
            ),
            Expanded(
              child: _EventSubTabButton(
                label: context.l10n.group_accumulator_my_contributions,
                selected: _showContributions,
                isDark: isDark,
                onTap: () => setState(() => _showContributions = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_showContributions) ...[
          GroupAccumulatorMyContributionsList(
            detail: detail,
            isDark: isDark,
            embedded: true,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: hasJoined && widget.isAttending
                ? OutlinedButton.icon(
                    onPressed: () => _addRecitations(detail),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 50),
                      backgroundColor: isDark
                          ? AppColors.surfaceVariantDark
                          : AppColors.grey100,
                      foregroundColor: primaryColor,
                      side: BorderSide(
                        color: isDark ? AppColors.grey800 : AppColors.grey300,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    icon: const Icon(AppAssets.plusCircle, size: 20),
                    label: Text(
                      context.l10n.connect_event_add_recitations,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                : ElevatedButton(
                    onPressed: !widget.isAttending || _isJoining
                        ? null
                        : () => _join(detail),
                    style: ElevatedButton.styleFrom(
                      elevation: 0,
                      minimumSize: const Size(0, 50),
                      backgroundColor: isDark
                          ? AppColors.surfaceWhite
                          : AppColors.textPrimary,
                      foregroundColor: isDark
                          ? AppColors.textPrimary
                          : AppColors.surfaceWhite,
                      disabledBackgroundColor: isDark
                          ? AppColors.surfaceVariantDark
                          : AppColors.grey100,
                      disabledForegroundColor: secondaryColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    child: _isJoining
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            context.l10n.group_join_to_contribute,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
          ),
        ] else
          GroupAccumulatorLeaderboardList(
            accumulatorId: detail.id,
            isDark: isDark,
            embedded: true,
          ),
      ],
    );
  }

  String? _formatLabel(
    BuildContext context,
    GroupEventAccumulation accumulation,
  ) {
    if (!widget.showFormat) return null;
    return switch (accumulation.format) {
      GroupEventParticipationType.online =>
        context.l10n.connect_event_accumulation_online,
      GroupEventParticipationType.offline =>
        context.l10n.connect_event_accumulation_in_person,
      null => null,
    };
  }

  /// [feature] names the action that needed login, for `login_prompt_shown`.
  bool _requireLogin({required String feature}) {
    final authState = ref.read(authProvider);
    if (authState.isGuest || !authState.isLoggedIn) {
      LoginDrawer.show(context, ref, feature: feature);
      return false;
    }
    return true;
  }

  Future<void> _join(GroupAccumulatorDetail detail) async {
    if (!_requireLogin(feature: 'group_accumulator_join')) return;

    setState(() => _isJoining = true);
    final ok = await joinGroupAccumulator(
      container: ProviderScope.containerOf(context, listen: false),
      accumulatorId: detail.id,
      groupId: detail.groupId,
      source: 'event_page',
    );
    if (!mounted) return;
    setState(() => _isJoining = false);

    if (ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.group_accumulator_join_error),
        backgroundColor: Colors.red,
      ),
    );
  }

  /// Counts go through the mala pipeline so they sync like in-app taps. The
  /// local total is seeded from a fresh server count first, since the sync
  /// posts an absolute total and the screen snapshot may be stale.
  Future<void> _addRecitations(GroupAccumulatorDetail detail) async {
    if (!_requireLogin(feature: 'group_accumulator_add_recitations')) return;
    final presetId = detail.presetAccumulatorId;
    if (presetId.isEmpty) return;

    final l10n = context.l10n;
    final count = await showAddOfflineChantsDialog(
      context,
      title: l10n.connect_event_add_recitations,
      message: l10n.connect_event_add_recitations_message,
    );
    if (count == null || count <= 0 || !mounted) return;

    final countsNotifier = ref.read(
      groupAccumulationCountsProvider(presetId).notifier,
    );
    final serverTotal = await _fetchServerTotal(detail, countsNotifier);
    if (!mounted) return;
    await countsNotifier.mergeFromServerCounts({detail.id: serverTotal});
    if (!mounted) return;
    countsNotifier.addCount(
      groupAccumulatorId: detail.id,
      groups: const [],
      count: count,
    );
    try {
      await ref
          .read(malaSyncManagerProvider)
          .flushAndSettle(SyncReason.roundComplete);
    } catch (_) {}
    if (!mounted) return;
    refreshGroupAccumulatorData(
      ProviderScope.containerOf(context, listen: false),
      accumulatorId: detail.id,
      groupId: detail.groupId,
    );
  }

  /// Falls back to the greatest known total so a failed fetch never seeds a
  /// lower count than what was already recorded.
  Future<int> _fetchServerTotal(
    GroupAccumulatorDetail detail,
    GroupAccumulationCountsNotifier countsNotifier,
  ) async {
    final result = await ref
        .read(groupAccumulatorRepositoryProvider)
        .getGroupAccumulator(
          detail.id,
          language: ref.read(contentLanguageProvider),
        );
    return result.fold(
      (_) => math.max(
        detail.user?.totalCount ?? 0,
        countsNotifier.countFor(detail.id),
      ),
      (fresh) => fresh.user?.totalCount ?? 0,
    );
  }
}

/// The event's accumulations as progress rows, in
/// [GroupEventAccumulations.displayRows] order. The primary row draws from
/// [primaryDetail], which the panel already loaded for the leaderboard.
class _AccumulationRows extends StatelessWidget {
  final List<GroupEventAccumulation> accumulations;
  final GroupAccumulatorDetail? primaryDetail;
  final String? Function(GroupEventAccumulation) formatLabel;
  final bool isDark;

  const _AccumulationRows({
    required this.accumulations,
    required this.formatLabel,
    required this.isDark,
    this.primaryDetail,
  });

  @override
  Widget build(BuildContext context) {
    final primary = accumulations.primary;
    final detail = primaryDetail;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, accumulation)
            in accumulations.displayRows.indexed) ...[
          if (index > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Divider(
                height: 1,
                thickness: 1,
                color: isDark ? AppColors.cardBorderDark : AppColors.grey300,
              ),
            ),
          if (detail != null && identical(accumulation, primary))
            _AccumulationProgress(
              title: detail.title,
              formatLabel: formatLabel(accumulation),
              accumulator: detail,
              isDark: isDark,
            )
          else
            _SecondaryAccumulationRow(
              accumulation: accumulation,
              formatLabel: formatLabel(accumulation),
              isDark: isDark,
            ),
        ],
      ],
    );
  }
}

class _AccumulationProgress extends StatelessWidget {
  final String title;
  final String? formatLabel;

  /// Null while the counts are still loading.
  final GroupAccumulator? accumulator;
  final bool isDark;

  const _AccumulationProgress({
    required this.title,
    required this.formatLabel,
    required this.accumulator,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = isDark
        ? AppColors.textPrimaryDark
        : AppColors.textPrimary;
    final secondaryColor = isDark
        ? AppColors.textTertiaryDark
        : AppColors.textSecondary;
    final countStyle = TextStyle(fontSize: 13, color: secondaryColor);
    final numberFormat = NumberFormat.decimalPattern(
      intlFormatLocaleOf(context),
    );
    final counts = accumulator;
    final label = formatLabel;
    final progressText = counts == null
        ? ''
        : '${numberFormat.format(counts.totalCount ?? 0)} / ${numberFormat.format(counts.targetCount)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: primaryColor,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (label != null) ...[
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(label, style: countStyle),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: Text(progressText, style: countStyle)),
            Text(
              counts == null ? '' : '${counts.progressPercent}%',
              style: countStyle,
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: counts?.progressFraction ?? 0,
            minHeight: 6,
            backgroundColor: isDark
                ? AppColors.cardBorderDark
                : AppColors.grey300,
            color: AppColors.primary,
          ),
        ),
      ],
    );
  }
}

/// Progress only; counts are logged against the primary accumulation.
class _SecondaryAccumulationRow extends ConsumerWidget {
  final GroupEventAccumulation accumulation;
  final String? formatLabel;
  final bool isDark;

  const _SecondaryAccumulationRow({
    required this.accumulation,
    required this.formatLabel,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref
        .watch(groupAccumulatorDetailProvider(accumulation.groupAccumulatorId))
        .valueOrNull
        ?.fold((_) => null, (detail) => detail);
    return _AccumulationProgress(
      title: detail?.title ?? accumulation.groupAccumulator?.name ?? '',
      formatLabel: formatLabel,
      accumulator: detail,
      isDark: isDark,
    );
  }
}

class _EventSubTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _EventSubTabButton({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = isDark
        ? AppColors.textPrimaryDark
        : AppColors.textPrimary;
    final inactiveColor = isDark
        ? AppColors.textTertiaryDark
        : AppColors.textSecondary;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? activeColor : inactiveColor,
              ),
            ),
          ),
          Container(
            height: 2,
            color: selected
                ? activeColor
                : (isDark ? AppColors.cardBorderDark : AppColors.grey300),
          ),
        ],
      ),
    );
  }
}
