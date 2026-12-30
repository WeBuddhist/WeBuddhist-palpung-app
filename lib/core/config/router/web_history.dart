import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_pecha/core/config/router/app_router.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/config/router/launch_navigation.dart';
import 'package:flutter_pecha/features/home/presentation/screens/main_navigation_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// What the app's `MaterialApp.router` runs on: the router itself on phones,
/// and on the web the router with the browser's Back and reload made to work
/// as in an app.
final appRouterConfigProvider = Provider<RouterConfig<Object>>((ref) {
  final router = ref.watch(appRouterProvider);
  return kIsWeb ? webRouterConfig(ref, router, Uri.base) : router;
});

/// In a browser:
///
/// - **Back** (the button, or the swipe from the edge on an iPhone) does what
///   the app's own Back does: it closes what is on top, a sheet or dialog
///   included, then the page. go_router keeps an entry in the browser's history
///   for each step instead. Going back through those builds pages without what
///   they were opened with, and knows nothing of sheets and of pages opened
///   with `Navigator.push`.
/// - **Reload** (an iPhone also reloads by itself a page that was in the
///   background) comes back to the tab, and to the page if its address is
///   enough to open it ([reopenablePath]). [startedAt] is the address the app
///   started at.
@visibleForTesting
RouterConfig<Object> webRouterConfig(Ref ref, GoRouter router, Uri startedAt) {
  int tab() => ref.read(mainNavigationIndexProvider);
  final provider = WebRouteInformationProvider(
    router.routeInformationProvider,
    address:
        () => webAddress(router.routerDelegate.currentConfiguration, tab()),
  );
  // Tabs are not routes: a change of tab has to be noted here.
  ref.listen(mainNavigationIndexProvider, (_, _) => provider.noteAddress());

  final start = WebStart.parse(startedAt);
  if (start != null) {
    // Not while the first frame builds.
    unawaited(
      Future<void>(() {
        runWhenOffSplash(router, () {
          // Signed out, or still in onboarding: that comes first.
          final base = router.routerDelegate.currentConfiguration.uri.path;
          if (base != AppRoutes.home) return;
          // After the change that took the splash away has gone through: the
          // start of a session picks the Home tab (userSessionBootstrap).
          scheduleMicrotask(() {
            final index = start.tab;
            if (index != null) {
              ref.read(mainNavigationIndexProvider.notifier).state = index;
            }
            final page = start.page;
            if (page != null) router.push(page);
          });
        });
      }),
    );
  }

  return RouterConfig<Object>(
    routeInformationProvider: provider,
    routeInformationParser: router.routeInformationParser,
    routerDelegate: router.routerDelegate,
    backButtonDispatcher: WebBackButtonDispatcher(
      onNothingToClose: () {
        ref.read(mainNavigationIndexProvider.notifier).state =
            MainTab.home.index;
      },
    ),
  );
}

/// go_router's provider, without its entries in the browser's history: the
/// browser has one entry for the whole app, and reports Back as Back.
class WebRouteInformationProvider extends RouteInformationProvider {
  WebRouteInformationProvider(this._inner, {required this.address});

  final GoRouteInformationProvider _inner;

  /// What the address bar should say now.
  final Uri Function() address;

  bool _singleEntry = false;
  Uri? _noted;

  @override
  RouteInformation get value => _inner.value;

  @override
  void addListener(VoidCallback listener) => _inner.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _inner.removeListener(listener);

  // Not passed on: [_inner] would make a history entry of it.
  @override
  void routerReportsNewRouteInformation(
    RouteInformation routeInformation, {
    RouteInformationReportingType type = RouteInformationReportingType.none,
  }) => noteAddress();

  void noteAddress() {
    if (!_singleEntry) {
      _singleEntry = true;
      SystemNavigator.selectSingleEntryHistory();
    }
    final uri = address();
    if (uri == _noted) return;
    _noted = uri;
    SystemNavigator.routeInformationUpdated(uri: uri, replace: true);
  }
}

/// Back in a browser never leaves the app. With nothing left to close it goes
/// to the Home tab, as on Android.
class WebBackButtonDispatcher extends RootBackButtonDispatcher {
  WebBackButtonDispatcher({required this.onNothingToClose});

  final VoidCallback onNothingToClose;

  @override
  Future<bool> didPopRoute() async {
    if (!await super.didPopRoute()) onNothingToClose();
    return true;
  }
}

/// The address bar's text for [open]: `/home?tab=connect&open=/home/group/1`.
@visibleForTesting
Uri webAddress(RouteMatchList open, int tab) {
  final base = open.isEmpty ? AppRoutes.home : open.uri.path;
  if (base != AppRoutes.home) return Uri(path: base);
  final page = _pageOnTop(open.matches);
  final query = {
    if (tab != MainTab.home.index) 'tab': MainTab.values[tab].name,
    if (page != null && reopenablePath(page)) 'open': page,
  };
  return Uri(path: base, queryParameters: query.isEmpty ? null : query);
}

String? _pageOnTop(List<RouteMatchBase> matches) => switch (matches
    .lastOrNull) {
  final ImperativeRouteMatch pushed => pushed.matches.uri.path,
  final ShellRouteMatch shell => _pageOnTop(shell.matches),
  _ => null,
};

/// Whether the page at [path] opens from its address alone, and may open by
/// itself. A practice does not: it would start again from its first text.
@visibleForTesting
bool reopenablePath(String path) => _reopenable.any((r) => r.hasMatch(path));

final _reopenable = [
  RegExp(r'^/home/(group|events|posts|series)/[\w-]+$'),
  RegExp(r'^/home/(calendar|settings|group-events|community-feed)$'),
  RegExp(r'^/groups/[\w-]+/chat$'),
  RegExp(r'^/(chats|notifications|about|legal)$'),
  RegExp(r'^/practice/(my-practices|bookmarks)$'),
];

/// Where the app was, read back from the address [webAddress] wrote.
@visibleForTesting
class WebStart {
  const WebStart({this.tab, this.page});

  final int? tab;
  final String? page;

  static WebStart? parse(Uri browserAddress) {
    final address = Uri.tryParse(browserAddress.fragment);
    if (address == null || address.path != AppRoutes.home) return null;
    final tab = address.queryParameters['tab'];
    final page = address.queryParameters['open'];
    return WebStart(
      tab: MainTab.values.where((t) => t.name == tab).firstOrNull?.index,
      page: page != null && reopenablePath(page) ? page : null,
    );
  }
}
