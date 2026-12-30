import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Web only: in a computer's browser, shows the app at phone size (390×844)
/// in the middle of the window, so it lays out like a phone however wide the
/// window is. Browser-driving AI agents can't resize the window themselves.
/// In a phone's browser ([isPhone]) the app fills the screen.
class WebPhoneFrame extends StatelessWidget {
  const WebPhoneFrame({super.key, required this.child});

  static const Size phoneSize = Size(390, 844);

  /// The browser tab's title. It names the server, so testers can tell
  /// preview.webuddhist.com (testing server) from prod-preview.webuddhist.com
  /// (prod server). [environment] is the `.env` file's `ENVIRONMENT`.
  ///
  /// A web app that is out for members ([launched]) shows its name only. Build
  /// it with `--dart-define=WEB_LAUNCHED=true`.
  static String tabTitle(
    String appName,
    String environment, {
    bool launched = const bool.fromEnvironment('WEB_LAUNCHED'),
  }) {
    if (launched && environment == 'production') return appName;
    final String server = switch (environment) {
      'production' => 'prod',
      'staging' => 'test',
      _ => 'dev',
    };
    return '$appName preview · $server server';
  }

  /// Wider than any phone held upright, narrower than any tablet.
  static bool isPhone(Size window) => window.width < 600;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    if (isPhone(media.size)) return child;
    final Size size = Size(
      math.min(phoneSize.width, media.size.width),
      math.min(phoneSize.height, media.size.height),
    );
    return ColoredBox(
      color: const Color(0xFF1F1F1F),
      child: Center(
        child: SizedBox.fromSize(
          size: size,
          child: MediaQuery(
            data: media.copyWith(size: size),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}
