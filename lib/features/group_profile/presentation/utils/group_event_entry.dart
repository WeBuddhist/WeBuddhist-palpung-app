import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/di/core_providers.dart';
import 'package:flutter_pecha/features/recitation/data/datasource/recitation_live_client.dart';
import 'package:flutter_pecha/features/recitation/data/datasource/recitation_live_peek.dart';
import 'package:flutter_pecha/features/recitation/data/models/recitation_live_position.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Route extra that has the event page go straight on into the event when
/// the person has joined it. The event then takes the page's place, so Back
/// returns to where it was tapped. Anyone else stays on the page, to join.
class EnterGroupEvent {
  const EnterGroupEvent();
}

/// Opens [eventId] at the person's last view, or its page when they have not
/// joined it. [source] names the entry point for `group_event_viewed`.
void enterGroupEvent(
  BuildContext context,
  String eventId, {
  required String source,
}) {
  context.push(
    AppRoutes.groupEventPath(eventId, source: source),
    extra: const EnterGroupEvent(),
  );
}

/// Where the live recitation of [eventId] is now, or null when it has not
/// started or cannot be asked.
Future<RecitationLivePosition?> currentLivePosition(
  WidgetRef ref,
  String eventId,
) async {
  // Read before the await: the event page may close meanwhile, and its ref
  // throws once disposed.
  final authService = ref.read(authServiceProvider);
  final baseUrl = ref.read(apiConfigProvider).baseUrl;
  final String? token;
  try {
    token = await authService.getValidAccessToken();
  } catch (_) {
    return null;
  }
  if (token == null || token.isEmpty) return null;

  final uri = RecitationLiveClient.liveUri(
    restBaseUrl: baseUrl,
    token: token,
    eventId: eventId,
  );
  return peekRecitationLivePosition(client: RecitationLiveClient(), uri: uri);
}
