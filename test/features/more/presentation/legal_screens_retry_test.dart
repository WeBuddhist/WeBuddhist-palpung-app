import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/more/presentation/privacy_policy_screen.dart';
import 'package:flutter_pecha/features/more/presentation/terms_of_service_screen.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

/// A web view that counts its page loads and never finishes one.
class _FakeWebViewPlatform extends WebViewPlatform
    with MockPlatformInterfaceMixin {
  final loads = <Uri>[];

  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => _FakeController(params, loads);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => _FakeDelegate();

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _FakeWidget(params);
}

class _FakeController extends PlatformWebViewController
    with MockPlatformInterfaceMixin {
  _FakeController(super.params, this.loads) : super.implementation();

  final List<Uri> loads;

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}

  @override
  Future<void> setBackgroundColor(Color color) async {}

  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      loads.add(params.uri);
}

class _FakeDelegate
    with MockPlatformInterfaceMixin
    implements PlatformNavigationDelegate {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _FakeWidget extends PlatformWebViewWidget
    with MockPlatformInterfaceMixin {
  _FakeWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  for (final (name, screen) in [
    ('Terms of service', const TermsOfServiceScreen()),
    ('Privacy policy', const PrivacyPolicyScreen()),
  ]) {
    testWidgets('$name loads again on Retry after it failed', (tester) async {
      final platform = _FakeWebViewPlatform();
      final before = WebViewPlatform.instance;
      WebViewPlatform.instance = platform;
      addTearDown(() {
        if (before != null) WebViewPlatform.instance = before;
      });

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: screen,
        ),
      );
      expect(platform.loads, hasLength(1));

      // The page does not load in time.
      await tester.pump(const Duration(seconds: 31));
      await tester.tap(find.widgetWithText(ElevatedButton, 'Retry'));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(platform.loads, hasLength(2));
      expect(platform.loads.last, platform.loads.first);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  }
}
