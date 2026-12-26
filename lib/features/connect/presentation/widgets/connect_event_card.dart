import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_list_tile.dart';
import 'package:go_router/go_router.dart';

/// An event in a list, with its space on top. Tapping it opens the event.
class ConnectEventCard extends StatelessWidget {
  const ConnectEventCard({
    super.key,
    required this.event,
    this.source = 'connect',
    this.onOpened,
  });

  final GroupEvent event;

  /// Where the card is, carried on `group_event_viewed`.
  final String source;

  /// Called on tap, before the event opens, so the list can track the tap.
  final VoidCallback? onOpened;

  @override
  Widget build(BuildContext context) {
    return GroupEventListTile(
      event: event,
      showGroup: true,
      onTap: () {
        onOpened?.call();
        context.push(AppRoutes.groupEventPath(event.id, source: source));
      },
    );
  }
}
