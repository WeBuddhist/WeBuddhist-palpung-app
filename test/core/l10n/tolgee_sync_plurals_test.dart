import 'package:flutter_test/flutter_test.dart';

import '../../../tool/tolgee_sync.dart' show repairedPlurals;

void main() {
  String? repair(String message, {String locale = 'hi'}) =>
      repairedPlurals(locale, {'key': message})['key'];

  test('a "1" in the =1 and one branches becomes the count', () {
    expect(
      repair('{count, plural, =1 {1 दिन} other {{count} दिन}}'),
      '{count, plural, =1 {{count} दिन} other {{count} दिन}}',
    );
    expect(
      repair(
        '{count, plural, =1{අකුරු 1ක්} other{අකුරු {count}ක්}}',
        locale: 'si',
      ),
      '{count, plural, =1{අකුරු {count}ක්} other{අකුරු {count}ක්}}',
    );
    expect(
      repair('{n, plural, =1 {1 a} one {1 b} other {{n} c}}'),
      '{n, plural, =1 {{n} a} one {{n} b} other {{n} c}}',
    );
  });

  test('uses the plural argument and keeps other placeholders', () {
    expect(
      repair('{people, plural, =1 {1 से {count}} other {{people} से {count}}}'),
      '{people, plural, =1 {{people} से {count}} other {{people} से {count}}}',
    );
  });

  test('leaves messages that already read right', () {
    for (final message in [
      '{count, plural, =1 {{count} दिन} other {{count} दिन}}',
      '{count, plural, =0 {0 दिन} =1 {1 दिन} other {{count} दिन}}',
      '{count, plural, =1 {राउंड} other {1 {count}}}',
      '{count, plural, =1 {10 दिन} other {{count} दिन}}',
      '1 दिन',
    ]) {
      expect(repair(message), isNull, reason: message);
    }
  });

  test('leaves languages where 0 is not one', () {
    expect(
      repair('{count, plural, =1 {1 day} other {{count} days}}', locale: 'en'),
      isNull,
    );
  });
}
