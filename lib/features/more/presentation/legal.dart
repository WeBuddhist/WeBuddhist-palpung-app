import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_pecha/core/utils/url_opener.dart';
import 'package:flutter_pecha/features/more/presentation/privacy_policy_screen.dart';
import 'package:flutter_pecha/features/more/presentation/terms_of_service_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/config/router/shell_push.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:go_router/go_router.dart';

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key});

  static const String routeName = '/legal';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(AppAssets.arrowLeft),
          onPressed: () => context.pop(),
        ),
        elevation: 0,
        title: Text(
          l10n.legal_title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          children: [
            _buildLegalRow(
              context,
              icon: AppAssets.fileText,
              title: l10n.legal_terms_of_service,
              onTap:
                  () => _open(
                    context,
                    AppRoutes.termsOfService,
                    TermsOfServiceScreen.pageUrl,
                  ),
            ),
            _buildLegalRow(
              context,
              icon: AppAssets.fileText,
              title: l10n.legal_privacy_policy,
              onTap:
                  () => _open(
                    context,
                    AppRoutes.privacyPolicy,
                    PrivacyPolicyScreen.pageUrl,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  /// In the app on a phone. A browser cannot show another page inside the
  /// app, so there it opens in a new tab.
  void _open(BuildContext context, String route, String url) {
    if (kIsWeb) {
      unawaited(openUrl(url));
    } else {
      context.pushInShell(route);
    }
  }

  Widget _buildLegalRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            Icon(
              icon,
              size: 24,
              color: Theme.of(context).textTheme.bodyLarge?.color,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.bodyLarge),
            ),
            Icon(
              AppAssets.arrowSquareOut,
              size: 24,
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ],
        ),
      ),
    );
  }
}
