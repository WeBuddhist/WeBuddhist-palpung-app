import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/widgets/network_circle_avatar.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/community_home/presentation/practice_today.dart';
import 'package:flutter_pecha/features/community_home/presentation/simple_practice_providers.dart';
import 'package:flutter_pecha/features/community_home/presentation/simple_widgets.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_providers.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_space_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_profile.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_analytics.dart';
import 'package:flutter_pecha/features/home/presentation/utils/home_analytics.dart';
import 'package:flutter_pecha/features/plans/presentation/providers/user_plans_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Where someone stands with the community of this app.
enum CommunityStanding { loading, guest, member, waiting, notMember, unknown }

final communityStandingProvider = Provider.autoDispose<CommunityStanding>((
  ref,
) {
  if (!ref.watch(authProvider.select((a) => a.hasFullAccount))) {
    return CommunityStanding.guest;
  }

  final spaceId = ref.watch(simpleSpaceIdProvider);
  final joined = ref.watch(joinedSpacesProvider);
  if (joined.spaces.any((s) => s.id == spaceId)) {
    return CommunityStanding.member;
  }
  final profile = ref.watch(groupProfileProvider(spaceId));
  final space = profile.valueOrNull?.toNullable();
  // The list of joined spaces stops at one page; the space itself also says.
  if (space != null &&
      space.isFollowing &&
      !ref.watch(pendingUnjoinedGroupIdsProvider).contains(spaceId)) {
    return CommunityStanding.member;
  }
  if (joined.isLoading || (profile.isLoading && !profile.hasValue)) {
    return CommunityStanding.loading;
  }
  // Never ask a member to join because their spaces could not be read.
  if (space == null || !ref.watch(myGroupsProvider).hasValue) {
    return CommunityStanding.unknown;
  }
  return space.myJoinRequestStatus == GroupJoinRequestStatus.pending
      ? CommunityStanding.waiting
      : CommunityStanding.notMember;
});

/// Reads the community and its practice again.
Future<void> refreshCommunityHome(WidgetRef ref) async {
  final spaceId = ref.read(simpleSpaceIdProvider);
  final isMember =
      ref.read(communityStandingProvider) == CommunityStanding.member;
  ref.invalidate(groupProfileProvider(spaceId));
  ref.invalidate(myGroupsProvider);
  if (!isMember) return;
  ref.invalidate(userPlanDayContentFutureProvider);
  ref.invalidate(simplePracticesProvider);
  await ref
      .read(simplePracticesProvider.future)
      .then<void>((_) {}, onError: (_) {});
}

/// The top of Home in a community's own app (`BRAND_FEATURE_COMMUNITY_HOME`):
/// the community, and today's practice with one large button.
class CommunityHomeSection extends ConsumerStatefulWidget {
  const CommunityHomeSection({super.key});

  @override
  ConsumerState<CommunityHomeSection> createState() =>
      _CommunityHomeSectionState();
}

class _CommunityHomeSectionState extends ConsumerState<CommunityHomeSection>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Providers may not change while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _moveToToday();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _moveToToday();
  }

  /// A new day shows its own practice.
  void _moveToToday() {
    final today = DateUtils.dateOnly(ref.read(simpleClockProvider)());
    if (ref.read(simpleTodayProvider) == today) return;
    ref.read(simpleTodayProvider.notifier).state = today;
  }

  void _openCommunity() {
    ref
        .read(homeAnalyticsProvider)
        .cardTapped(section: HomeSection.community, targetId: 'space');
    context.push(
      AppRoutes.groupProfilePath(
        ref.read(simpleSpaceIdProvider),
        source: GroupViewSource.homeCommunity,
      ),
    );
  }

  void _refresh() => unawaited(refreshCommunityHome(ref));

  @override
  Widget build(BuildContext context) {
    final standing = ref.watch(communityStandingProvider);
    return SimpleTextScale(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CommunityRow(onTap: _openCommunity),
            const SizedBox(height: 12),
            ..._content(context, standing),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, CommunityStanding standing) {
    final l10n = context.l10n;
    return switch (standing) {
      CommunityStanding.loading => const [_Loading()],
      CommunityStanding.guest => [
        SimpleButton(
          label: l10n.sign_in,
          icon: AppAssets.signIn,
          onPressed:
              () => LoginDrawer.show(
                context,
                ref,
                feature: 'community',
                offersGuest: false,
              ),
        ),
      ],
      CommunityStanding.notMember => [
        SimpleButton(
          label: l10n.group_join_request_title,
          onPressed: _openCommunity,
        ),
      ],
      CommunityStanding.waiting => [
        SimpleCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.group_join_request_waiting_title,
                style: SimpleText.heading(context),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.group_join_request_waiting_message,
                style: SimpleText.secondary(context),
              ),
            ],
          ),
        ),
      ],
      CommunityStanding.unknown => [_problem()],
      CommunityStanding.member => _practice(context),
    };
  }

  Widget _problem() => SimpleCard(
    padding: const EdgeInsets.all(20),
    child: PracticeRetry(onRetry: _refresh),
  );

  List<Widget> _practice(BuildContext context) {
    final l10n = context.l10n;
    final practices = ref.watch(simplePracticesProvider);
    return practices.when(
      // Trying again after an error shows that it is trying.
      skipLoadingOnRefresh: practices.hasValue,
      loading: () => const [_Loading()],
      error: (_, _) => [_problem()],
      data:
          (practices) =>
              practices.isEmpty
                  ? [
                    SimpleCard(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        l10n.simple_practice_empty,
                        style: SimpleText.heading(context),
                      ),
                    ),
                  ]
                  : [
                    PracticeToday(practice: practices.first),
                    if (practices.length > 1) ...[
                      const SizedBox(height: 12),
                      SimpleRowsCard(
                        rows: [
                          SimpleRow(
                            label: l10n.simple_practice_more,
                            icon: AppAssets.list,
                            onTap:
                                () => pushPage(
                                  context,
                                  MorePracticesScreen(
                                    practices: practices.sublist(1),
                                  ),
                                ),
                          ),
                        ],
                      ),
                    ],
                  ],
    );
  }
}

/// The community's picture and name. Opens its page once it is known; until
/// then the app's own name stands in.
class _CommunityRow extends ConsumerWidget {
  const _CommunityRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final space =
        ref
            .watch(groupProfileProvider(ref.watch(simpleSpaceIdProvider)))
            .valueOrNull
            ?.toNullable();
    final title = space?.title ?? '';
    final name = title.isEmpty ? Brand.appName : title;
    return SimpleRowsCard(
      rows: [
        SimpleRow(
          label: name,
          leading: NetworkCircleAvatar(
            imageUrl: space?.avatarUrl,
            radius: 24,
            backgroundColor:
                Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Text(
              name.characters.first.toUpperCase(),
              textScaler: TextScaler.noScaling,
              style: SimpleText.heading(context),
            ),
          ),
          onTap: space == null ? null : onTap,
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const SimpleCard(
    child: SizedBox(
      height: 240,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
}
