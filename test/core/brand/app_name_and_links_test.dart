import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/l10n/tolgee/tolgee_localizations_delegate.dart';
import 'package:flutter_pecha/core/services/app_share/app_share_service.dart';
import 'package:flutter_pecha/core/services/share_url/share_url_service.dart';
import 'package:flutter_pecha/core/services/upgrade/app_upgrade_service.dart';
import 'package:flutter_pecha/features/feedback/presentation/utils/help_reply_note.dart';
import 'package:flutter_test/flutter_test.dart';

class _SameUrl extends Fake implements ShareUrlService {
  @override
  Future<String> shorten(String longUrl) async => longUrl;
}

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test("an app's store pages and share link are its own", () {
    const community = Brand.id != 'webuddhist';
    for (final url in [Brand.playStoreUrl, AppUpgradeService.storeUrl]) {
      if (url.contains('play.google.com')) {
        expect(url, endsWith('?id=${Brand.packageName}'));
      }
    }
    if (community) {
      expect(Brand.shareUrl, isNot(contains('webuddhist.com')));
      expect(Brand.appStoreUrl, isNot(contains('webuddhist')));
    }
  });

  test('sharing the app adds its link, or none before it is listed', () async {
    final service = AppShareService(shareUrlService: _SameUrl());
    expect(
      await service.buildShareMessage('Try this', url: 'https://a.example'),
      'Try this\n\nhttps://a.example',
    );
    expect(await service.buildShareMessage('Try this', url: ''), 'Try this');
  });

  test('messages name this app, not WeBuddhist', () {
    expect(
      Brand.nameInText(
        'share_plan_subject',
        en.share_plan_subject,
        name: 'Palpung Academy',
      ),
      'Join me on Palpung Academy',
    );
    expect(
      tolgeeAppLocalizationsFor(const Locale('en')).share_plan_subject,
      'Join me on ${Brand.appName}',
    );
  });

  test('the shared account keeps its name, and so do names people wrote', () {
    expect(
      Brand.nameInText(
        'delete_account_confirm_message',
        en.delete_account_confirm_message,
        name: 'Palpung Academy',
      ),
      contains('WeBuddhist account'),
    );
    expect(
      tolgeeAppLocalizationsFor(
        const Locale('en'),
      ).series_share_message('WeBuddhist basics', 'https://a.example'),
      contains('WeBuddhist basics'),
    );
  });

  test('Help says where a reply comes, and promises none it cannot send', () {
    expect(helpReplyNote(en, hasChat: true), en.help_contact_footer);
    final silent = helpReplyNote(en, hasChat: false, email: '');
    expect(silent, isNot(contains('Chats')));
    expect(silent, isNot(contains('reply')));
    expect(
      helpReplyNote(en, hasChat: false, email: 'help@a.example'),
      endsWith('If you need a reply, write to help@a.example.'),
    );
    expect(helpSentNote(en, email: ''), isNot(contains('Chats')));
  });
}
