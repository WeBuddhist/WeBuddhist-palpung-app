import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/features/comment_safety/blocked_people.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Everyone this member blocked, each with Unblock.
class BlockedPeopleScreen extends ConsumerWidget {
  const BlockedPeopleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(blockedPeopleProvider);
    final text = Theme.of(context).textTheme.bodyLarge;
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.blocked_people_title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          children: [
            if (people.isEmpty)
              Text(context.l10n.blocked_people_empty, style: text),
            for (final MapEntry(key: author, value: name) in people.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(name, style: text)),
                    const SizedBox(width: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 56),
                      ),
                      onPressed:
                          () => ref
                              .read(blockedPeopleProvider.notifier)
                              .unblock(author),
                      child: Text(context.l10n.blocked_people_unblock),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
