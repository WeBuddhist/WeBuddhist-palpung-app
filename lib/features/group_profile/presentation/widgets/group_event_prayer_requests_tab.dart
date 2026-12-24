import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/group_chat/domain/prayer_room_scope.dart';
import 'package:flutter_pecha/features/group_chat/presentation/widgets/prayer_requests_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The event's prayer requests in the page itself. Without an account they
/// cannot load, so an invitation to sign in stands in their place.
class GroupEventPrayerRequestsTab extends ConsumerWidget {
  const GroupEventPrayerRequestsTab({
    super.key,
    required this.eventId,
    this.source,
    this.initialScrollOffset = 0,
  });

  final String eventId;

  /// What showed the requests, for `prayer_requests_opened`.
  final String? source;

  /// Where the list starts; see [PrayerRequestsSheet.initialScrollOffset].
  final double initialScrollOffset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canOpen = ref.watch(
      authProvider.select((auth) => auth.isLoggedIn && !auth.isGuest),
    );
    if (!canOpen) return const _SignInPrompt();
    return PrayerRequestsSheet.embedded(
      key: ValueKey(eventId),
      scope: PrayerRoomScope.event(eventId),
      source: source,
      initialScrollOffset: initialScrollOffset,
    );
  }
}

class _SignInPrompt extends ConsumerWidget {
  const _SignInPrompt();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.l10n.event_prayer_sign_in_hint,
              textAlign: TextAlign.center,
              strutStyle: context.tibetanStrutStyle(14),
              style: TextStyle(
                fontSize: 14,
                color:
                    isDark
                        ? AppColors.textTertiaryDark
                        : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed:
                  () => LoginDrawer.show(
                    context,
                    ref,
                    feature: 'prayer_requests',
                  ),
              child: Text(context.l10n.sign_in),
            ),
          ],
        ),
      ),
    );
  }
}
