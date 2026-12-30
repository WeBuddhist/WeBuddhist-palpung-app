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
/// the event joins them once it is open, as its own Join does. With [live],
/// they come from its live stream: see [EventEntry.live].
void enterGroupEvent(
  BuildContext context,
  String eventId, {
  required String source,
  bool join = false,
  bool live = false,
}) {
  context.push(
    AppRoutes.groupEventPath(eventId, source: source),
    extra: join || live ? EventEntry(join: join, live: live) : null,
  );
}

/// Sent along as the route's `extra`, not in its address: a link must never
/// join anyone.
class EventEntry {
  const EventEntry({this.join = false, this.live = false});

  final bool join;

  /// It opens on the stream, for whoever joined it in person too, unless they
  /// last chose another way to follow it.
  final bool live;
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
