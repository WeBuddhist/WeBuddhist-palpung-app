import 'package:flutter_pecha/core/platform/web_phone_frame.dart';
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

    test('calls any other environment the dev server', () {
      expect(
        WebPhoneFrame.tabTitle('WeBuddhist', 'development'),
        'WeBuddhist preview · dev server',
      );
    });
  });
}
