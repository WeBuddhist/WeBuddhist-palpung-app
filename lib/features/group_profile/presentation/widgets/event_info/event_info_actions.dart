import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/analytics/share_analytics.dart';
import 'package:flutter_pecha/core/deep_linking/deep_link_url_builder.dart';
import 'package:flutter_pecha/core/error/user_error_text.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/services/share_url/share_url_service.dart';
import 'package:flutter_pecha/core/widgets/destructive_confirmation_dialog.dart';
import 'package:flutter_pecha/features/connect/presentation/providers/connect_signal_providers.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_accumulator_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/screens/group_event_manage_screen.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/event_last_view.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/shared/utils/helper_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Reads the event again wherever it shows, after joining or leaving it.
///
/// Takes the app's [ProviderContainer], as the person can have left the
/// screen by then.
void refreshGroupEvent(ProviderContainer container, GroupEvent event) {
  container.invalidate(groupEventDetailProvider(event.id));
  container.read(groupEventParticipantsProvider(event.id).notifier).refresh();
  if (event.groupId.isNotEmpty) {
    container.invalidate(groupEventsProvider(event.groupId));
  }
  // Home and the event lists under the page: a row has Continue only while
  // its event says the person is in.
  refreshEventListsIfShown(container);
}

/// Asks, then leaves the event; true once left. The dialog keeps its spinner
/// until the server answers. Leaving drops the RSVP and the event's chat
/// room; the series enrollment and accumulator membership stay, as the API
/// leaves them.
Future<bool> confirmLeaveGroupEvent(
  BuildContext context, {
  required GroupEvent event,
  required ValueChanged<String> onFailed,
}) async {
  final l10n = context.l10n;
  final container = ProviderScope.containerOf(context, listen: false);
  final title = event.title.trim().isNotEmpty
      ? event.title.trim()
      : l10n.connect_event_fallback_title;
  String? error;
  final left = await showDestructiveConfirmationDialog(
    context,
    title: l10n.connect_event_leave_confirm_title,
    message: l10n.connect_event_leave_confirm_message(title),
    confirmLabel: l10n.connect_event_leave,
    onConfirmed: () async {
      final result = await container
          .read(groupProfileRepositoryProvider)
          .leaveGroupEvent(event.id);
      return result.fold((failure) {
        error = actionErrorText(l10n, failure);
        return false;
      }, (_) => true);
    },
  );
  if (left != true) {
    final message = error;
    if (message != null && context.mounted) onFailed(message);
    return false;
  }

  container.read(eventLastViewProvider).forget(event.id);
  container
      .read(groupEventAnalyticsProvider)
      .eventLeft(
        eventId: event.id,
        groupId: event.groupId,
        planId: event.planId,
        seriesId: event.seriesId,
      );
  refreshGroupEvent(container, event);
  return true;
}

/// The organizers' page of the event. Edits and in-person counts change what
/// the event shows, so it is read again after.
Future<void> manageGroupEvent(BuildContext context, GroupEvent event) async {
  final container = ProviderScope.containerOf(context, listen: false);
  await GroupEventManageScreen.show(context, event: event);
  container.invalidate(groupEventDetailProvider(event.id));
  for (final accumulation in event.allAccumulations) {
    container.invalidate(
      groupAccumulatorDetailProvider(accumulation.groupAccumulatorId),
    );
  }
}

Future<void> shareGroupEvent(BuildContext context, String eventId) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final shareUrl = await container
      .read(shareUrlServiceProvider)
      .shorten(DeepLinkUrlBuilder.eventLink(eventId: eventId).toString());
  if (!context.mounted) return;

  final result = await SharePlus.instance.share(
    ShareParams(
      text: shareUrl,
      sharePositionOrigin: getSharePositionOrigin(context: context),
    ),
  );
  if (!ShareAnalytics.wasUsed(result)) return;
  // Read at share time: sharing works before the event loads, and the load
  // usually lands while the share sheet is open.
  final groupId = container.exists(groupEventDetailProvider(eventId))
      ? container
            .read(groupEventDetailProvider(eventId))
            .valueOrNull
            ?.fold((_) => null, (event) => event.groupId)
      : null;
  container
      .read(shareAnalyticsProvider)
      .contentShared(
        surface: ShareSurface.event,
        targetId: eventId,
        groupId: groupId,
      );
}

Future<void> openEventLink(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Space under the last control: the usual 32px gap, plus whatever is
/// actually covering the bottom of the screen.
///
/// The page safe area skips the bottom. On some Android builds the 3-button
/// bar (Back, Home, Recents) is not in [MediaQueryData.padding], so the last
/// button ends up behind it. [MediaQueryData.viewPadding] and the gesture
/// inset still describe that bar. When none of them are reported, leave room
/// for a 48px bar anyway.
double eventScrollBottomPadding(BuildContext context) {
  final media = MediaQuery.of(context);
  var inset = media.viewPadding.bottom;
  if (media.padding.bottom > inset) inset = media.padding.bottom;
  if (media.systemGestureInsets.bottom > inset) {
    inset = media.systemGestureInsets.bottom;
  }
  if (inset == 0 && Theme.of(context).platform == TargetPlatform.android) {
    inset = 48;
  }
  return 32 + inset;
}
