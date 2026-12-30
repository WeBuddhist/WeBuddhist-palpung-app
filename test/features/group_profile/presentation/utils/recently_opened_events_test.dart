import 'package:flutter_pecha/core/utils/local_storage_service.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/recently_opened_events.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../reader/fakes/fake_local_storage.dart';

void main() {
  late FakeLocalStorage storage;

  ProviderContainer start() {
    final container = ProviderContainer(
      overrides: [localStorageServiceProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() => storage = FakeLocalStorage());

  test('the latest opened comes first, once, on the next start too', () async {
    final events = start().read(recentlyOpenedEventsProvider.notifier);
    for (final id in ['a', 'b', 'a']) {
      await events.opened(id);
    }

    final next = start()..read(recentlyOpenedEventsProvider);
    await pumpEventQueue();
    expect(next.read(recentlyOpenedEventsProvider), ['a', 'b']);
  });

  test('one opened before the earlier ones are read keeps them', () async {
    storage.values[RecentlyOpenedEvents.storageKey] = 'a,b';
    final container = start();
    await container.read(recentlyOpenedEventsProvider.notifier).opened('c');

    expect(container.read(recentlyOpenedEventsProvider), ['c', 'a', 'b']);
    expect(storage.values[RecentlyOpenedEvents.storageKey], 'c,a,b');
  });
}
