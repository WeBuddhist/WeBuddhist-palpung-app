import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/tolgee_sync.dart' show tolgeeSyncLanguageTags;

Set<String> _keys(String locale) {
  final arb =
      jsonDecode(File('lib/core/l10n/app_$locale.arb').readAsStringSync())
          as Map<String, dynamic>;
  return {
    for (final entry in arb.entries)
      if (!entry.key.startsWith('@') && '${entry.value}'.trim().isNotEmpty)
        entry.key,
  };
}

void main() {
  final english = _keys('en');
  for (final locale in tolgeeSyncLanguageTags.keys) {
    test('$locale: every text of the app is translated', () {
      expect(
        english.difference(_keys(locale)),
        isEmpty,
        reason:
            'Add these keys to app_$locale.arb in the same change that adds '
            'them to app_en.arb. See docs/tolgee.md.',
      );
    });
  }
}
