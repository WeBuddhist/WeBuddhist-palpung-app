import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/analytics/analytics_providers.dart';
import 'package:flutter_pecha/core/analytics/no_op_analytics_service.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/connect/domain/entities/connect_feed_item.dart';
import 'package:flutter_pecha/features/connect/domain/entities/connect_post.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_post_like_actions.dart';
import 'package:flutter_pecha/features/connect/presentation/utils/connect_analytics.dart';
import 'package:flutter_pecha/features/connect/presentation/widgets/connect_feed_item_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth() : super(const AuthState(isLoggedIn: true, isGuest: false));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Likes that always go through, without a server.
class _LikeActions extends ConnectPostLikeActions {
  _LikeActions(super.ref);

  @override
  Future<ConnectPostLikeResult> toggleLike({
    required ConnectPost post,
    required bool wasLiked,
    required int optimisticLikeCount,
    required bool includeUnfollowed,
    String? groupId,
    required String surface,
  }) async => ConnectPostLikeResult.success(post);
}

ConnectFeedItem _post(String id) => ConnectFeedItem(
  type: ConnectFeedItemType.post,
  groupId: 'g',
  groupName: 'Group',
  post: ConnectPost(
    id: id,
    groupId: 'g',
    caption: id,
    status: 'PUBLISHED',
    creatorName: '',
    groupName: 'Group',
  ),
);

Future<void> _pumpRow(WidgetTester tester, ConnectFeedItem item) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        analyticsServiceProvider.overrideWithValue(
          const NoOpAnalyticsService(),
        ),
        authProvider.overrideWith((ref) => _Auth()),
        connectPostLikeActionsProvider.overrideWith(_LikeActions.new),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ConnectFeedItemView(
            item: item,
            includeUnfollowed: true,
            placement: const ConnectPostPlacement(
              surface: ConnectPostSurface.homePreview,
              position: 0,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('a row handed the next post does not keep the like of the last', (
    tester,
  ) async {
    await _pumpRow(tester, _post('a'));
    await tester.tap(find.byIcon(AppAssets.heart));
    await tester.pump();
    expect(find.byIcon(AppAssets.heartFill), findsOneWidget);

    // A row above went away, so this one now shows the post after it.
    await _pumpRow(tester, _post('b'));
    expect(find.byIcon(AppAssets.heartFill), findsNothing);
    expect(find.byIcon(AppAssets.heart), findsOneWidget);

    // Lets the card's view timer run out.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  });
}
