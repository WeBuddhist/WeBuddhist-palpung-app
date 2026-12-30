import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';

/// Where a reply to Help & contact comes, shown under the form. Replies
/// arrive in Chats, so an app without Chat names its own address, or
/// promises no reply when it has none.
String helpReplyNote(
  AppLocalizations l10n, {
  bool hasChat = Brand.featureChat,
  String email = Brand.supportEmail,
}) =>
    hasChat
        ? l10n.help_contact_footer
        : _withEmail(l10n, l10n.help_contact_footer_no_chat, email);

/// The same once the message is sent, in an app without Chat.
String helpSentNote(
  AppLocalizations l10n, {
  String email = Brand.supportEmail,
}) => _withEmail(l10n, l10n.help_contact_sent_body_no_chat, email);

String _withEmail(AppLocalizations l10n, String text, String email) =>
    email.isEmpty ? text : '$text ${l10n.help_contact_reply_email(email)}';
