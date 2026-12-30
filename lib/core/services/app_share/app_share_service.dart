library;

import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/services/share_url/share_url_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppShareService {
  AppShareService({required ShareUrlService shareUrlService})
    : _shareUrlService = shareUrlService;

  final ShareUrlService _shareUrlService;

  /// [localizedMessage] with the link to this app, when it has one.
  Future<String> buildShareMessage(
    String localizedMessage, {
    String url = Brand.shareUrl,
  }) async {
    if (url.isEmpty) return localizedMessage;
    final link = await _shareUrlService.shorten(url);
    return '$localizedMessage\n\n$link';
  }
}

final appShareServiceProvider = Provider<AppShareService>((ref) {
  return AppShareService(shareUrlService: ref.watch(shareUrlServiceProvider));
});
