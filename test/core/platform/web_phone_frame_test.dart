import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/platform/web_phone_frame.dart';
import 'package:flutter_pecha/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WebPhoneFrame.tabTitle', () {
    test('names the server of each web preview', () {
      expect(
        WebPhoneFrame.tabTitle('WeBuddhist', 'staging'),
        'WeBuddhist preview · test server',
      );
      expect(
        WebPhoneFrame.tabTitle('WeBuddhist', 'production'),
        'WeBuddhist preview · prod server',
      );
    });

    test('is the name only once the web app is out for members', () {
      expect(
        WebPhoneFrame.tabTitle('Palpung Academy', 'production', launched: true),
        'Palpung Academy',
      );
      // Never hides that a build is on the testing server.
      expect(
        WebPhoneFrame.tabTitle('Palpung Academy', 'staging', launched: true),
        'Palpung Academy preview · test server',
      );
    });

    test('calls any other environment the dev server', () {
      expect(
        WebPhoneFrame.tabTitle('WeBuddhist', 'development'),
        'WeBuddhist preview · dev server',
      );
    });
  });

  test('a phone fills its screen, a computer shows the phone frame', () {
    expect(WebPhoneFrame.isPhone(const Size(375, 667)), isTrue);
    expect(WebPhoneFrame.isPhone(const Size(440, 956)), isTrue);
    expect(WebPhoneFrame.isPhone(const Size(1280, 800)), isFalse);
  });

  test('pages have no back swipe of their own in a browser', () {
    // Safari has one already; two would go back twice.
    final builders = webPageTransitions(isWeb: true)!.builders;
    expect(
      builders[TargetPlatform.iOS],
      isA<FadeUpwardsPageTransitionsBuilder>(),
    );
    expect(webPageTransitions(isWeb: false), isNull);
  });
}
