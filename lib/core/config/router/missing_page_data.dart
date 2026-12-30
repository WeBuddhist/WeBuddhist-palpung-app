import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:go_router/go_router.dart';

/// Stands in for a page that cannot be shown: what it needs was not handed to
/// it, or its address is unknown. Closes itself, back to the page before it,
/// or to Home when there is none.
class MissingPageData extends StatefulWidget {
  const MissingPageData({super.key});

  @override
  State<MissingPageData> createState() => _MissingPageDataState();
}

class _MissingPageDataState extends State<MissingPageData> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A page opened over this one meanwhile is not the one to close.
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      final router = GoRouter.of(context);
      router.canPop() ? router.pop() : router.go(AppRoutes.home);
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}
