import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/connect/presentation/widgets/connect_event_card.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('the whole card goes straight into the event, and says so to '
      'its list; the space row does not', (tester) async {
    final opened = <String>[];
    var tracked = 0;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder:
              (_, _) => Scaffold(
                body: ConnectEventCard(
                  event: const GroupEvent(
                    id: 'e1',
                    groupId: 'g1',
                    groupName: 'Sakya',
                    title: 'Tara Puja',
                  ),
                  source: 'home_events',
                  onOpened: () => tracked++,
                ),
              ),
        ),
        GoRoute(
          path: '/home/:kind/:id',
          builder: (_, state) {
            opened.add('${state.uri} ${state.extra is EnterGroupEvent}');
            return const SizedBox();
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tara Puja'));
    await tester.pumpAndSettle();
    expect(opened.single, '/home/events/e1?from=home_events true');
    expect(tracked, 1);

    router.pop();
    await tester.pumpAndSettle();
    opened.clear();
    await tester.tap(find.text('Sakya'));
    await tester.pumpAndSettle();
    expect(opened.last, '/home/group/g1?from=event_card false');
    expect(tracked, 1);
  });
}
