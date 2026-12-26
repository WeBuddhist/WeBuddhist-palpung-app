import 'package:flutter/material.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_entry.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_list_tile.dart';

/// An event in a list, with its space on top. Tapping it goes straight into an
/// event the person has joined.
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
        enterGroupEvent(context, event.id, source: source);
      },
    );
  }
}
