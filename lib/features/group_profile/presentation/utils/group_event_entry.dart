import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/di/core_providers.dart';
import 'package:flutter_pecha/features/recitation/data/datasource/recitation_live_client.dart';
import 'package:flutter_pecha/features/recitation/data/datasource/recitation_live_peek.dart';
import 'package:flutter_pecha/features/recitation/data/models/recitation_live_position.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Opens [eventId]: the event itself, or what it is about when there is
/// nothing to read or watch in it. [source] names the entry point for
/// `group_event_viewed`. With [join], the person pressed Join on the way in:
/// the event joins them once it is open, as its own Join does.
void enterGroupEvent(
  BuildContext context,
  String eventId, {
  required String source,
  bool join = false,
}) {
  context.push(
    AppRoutes.groupEventPath(eventId, source: source),
    extra: join ? const JoinEventOnOpen() : null,
  );
}

/// Sent along as the route's `extra`, not in its address: a link must never
/// join anyone.
class JoinEventOnOpen {
  const JoinEventOnOpen();
}

/// Where the live recitation of [eventId] is now, or null when it has not
/// started or cannot be asked.
Future<RecitationLivePosition?> currentLivePosition(
  ProviderContainer container,
  String eventId,
) async {
  final baseUrl = container.read(apiConfigProvider).baseUrl;
  final String? token;
  try {
    token = await container.read(authServiceProvider).getValidAccessToken();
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
